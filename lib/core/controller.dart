import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/plugins/service.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path/path.dart';

// The Fl-test bundle whose protobuf bytes were changed by CRLF normalization.
const _damagedGeoSiteLength = 4433785;
const _damagedGeoSiteSha256 =
    '9d0fe89bdf0667adcd3b80589ac53e06e46c90e67c503a0795c05929b2634915';

/// The lifecycle of the Core and its [api], with the few operations that
/// compose several calls or turn app models into API arguments.
extension type CoreController._(CoreBackend _backend) implements CoreBackend {
  static CoreController? _instance;

  factory CoreController() {
    return _instance ??= CoreController._(
      system.isAndroid ? coreLib! : coreService!,
    );
  }

  @visibleForTesting
  CoreController.scoped(this._backend);

  static Future<void> ensureHomeDir() async {
    final homePath = await appPath.homeDirPath;
    final homeDir = Directory(homePath);
    final isExists = await homeDir.exists();
    if (!isExists) {
      await homeDir.create(recursive: true);
    }
    await system.grantHomeDirAccess(homePath);
  }

  static Future<void> initGeo() async {
    final homePath = await appPath.homeDirPath;
    const geoFileNameList = [MMDB, GEOSITE];
    try {
      for (final geoFileName in geoFileNameList) {
        final geoFile = File(join(homePath, geoFileName));
        final isExists = await geoFile.exists();
        final replaceDamagedGeoSite =
            isExists &&
            geoFileName == GEOSITE &&
            await geoFile.length() == _damagedGeoSiteLength &&
            (await sha256.bind(geoFile.openRead()).first).toString() ==
                _damagedGeoSiteSha256;
        if (isExists && !replaceDamagedGeoSite) {
          continue;
        }
        final asset = 'assets/data/$geoFileName';
        // rootBundle inflates the asset on the platform thread, which Android
        // shares with the UI: the files stall frames for over 100 ms.
        if (app case final app?) {
          await app.extractAsset(asset, geoFile.path);
        } else {
          final data = await rootBundle.load(asset);
          await geoFile.writeAsBytesAtomically(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        }
        if (replaceDamagedGeoSite) {
          commonPrint.log('Repaired the legacy GeoSite cache');
        }
      }
    } catch (e) {
      commonPrint.log(
        'Failed to initialize geo data: $e',
        logLevel: LogLevel.error,
      );
      rethrow;
    }
  }

  Service? get androidService => switch (_backend) {
    final CoreLib lib => lib.androidService,
    _ => null,
  };

  Future<void> init(int version) async {
    await ensureHomeDir();
    await initGeo();
    await api.init(home: await appPath.homeDirPath, sdkInt: version);
  }

  /// An age-encrypted config is rewritten in place into its plaintext, and a
  /// share-link list into a config of its proxies.
  Future<String?> validateProfile(
    String path, [
    String ageSecretKey = '',
  ]) async {
    final file = File(path);
    if (await file.isAgeEncrypted) {
      if (ageSecretKey.isEmpty) {
        throw const AgeSecretKeyRequiredException();
      }
      final plain = await api.decryptConfig(path, ageSecretKey);
      await file.safeWriteAsString(plain.text ?? '');
    }
    final issue = await validateConfig(path);
    if (issue == null) {
      return null;
    }
    final List<Map<String, dynamic>> proxies;
    try {
      proxies = await api.convertSubscription(path);
    } on Exception {
      return issue;
    }
    if (proxies.isEmpty) {
      return issue;
    }
    await file.safeWriteAsString(await encodeYamlTask({'proxies': proxies}));
    return validateConfig(path);
  }

  /// Only whether the Core reads it as a config: scripts and overrides run on
  /// a saved profile before it applies, so whether it applies is the apply's.
  Future<String?> validateConfig(String path) async {
    try {
      await api.previewProfile(Recipe(source: path), document: true);
      return null;
    } on CoreMethodException catch (error) {
      if (error.kind != 'rejected') rethrow;
      return error.message;
    }
  }

  Future<Map<int, String>> validateProxies(List<Map<String, dynamic>> proxies) {
    if (proxies.isEmpty) {
      return Future.value(const {});
    }
    return api.validateProxies(proxies);
  }

  Future<Map<int, String>> validateFilters(List<String> filters) {
    if (filters.isEmpty) {
      return Future.value(const {});
    }
    return api.validateFilters(filters);
  }

  Future<List<String>> encodeShareLinks(List<Map<String, dynamic>> proxies) {
    if (proxies.isEmpty) {
      return Future.value(const []);
    }
    return api.encodeLinks(proxies);
  }

  Future<List<List<Map<String, dynamic>>>> decodeShareLinks(
    List<String> lines,
  ) {
    if (lines.isEmpty) {
      return Future.value(const []);
    }
    return api.decodeLinks(lines);
  }

  Future<String?> validateConfigWithData(List<int> data) async {
    final path = await appPath.coreTempFilePath;
    final file = File(path);
    try {
      await file.safeWriteAsBytes(data);
      return await validateConfig(path);
    } finally {
      await file.safeDelete();
    }
  }

  Future<List<ConfigWarning>> getConfigWarnings() async {
    final warnings = await api.lastWarnings();
    return warnings.map(warningOf).toList();
  }

  /// Throws what the apply threw. A preload that failed beside an apply that
  /// took is returned with its result, so the caller settles the apply first.
  Future<({ConfigApplyResult result, (Object, StackTrace)? preloadFailure})>
  setupConfig({
    required ApplyProfile profile,
    required Map<String, String> selection,
    required CoreOptions options,
    required HostSettings host,
    required TailscaleInbound tailscaleInbound,
    Future<void> Function()? preloadInvoke,
    int? generation,
  }) async {
    final apply = api.applyConfig(
      profile: profile,
      selection: selection,
      options: coreOptionsArgOf(options),
      host: host,
      tailscaleInbound: tailscaleInbound.toJson(),
      generation: generation,
    );
    try {
      final (result, _) = await (
        apply,
        preloadInvoke?.call() ?? Future<void>.value(),
      ).wait;
      return (result: result, preloadFailure: null);
    } on ParallelWaitError<Object?, (AsyncError?, AsyncError?)> catch (error) {
      final (applyError, preloadError) = error.errors;
      if (applyError == null) {
        final (result, _) = error.values as (ConfigApplyResult?, void);
        return (
          result: result!,
          preloadFailure: (preloadError!.error, preloadError.stackTrace),
        );
      }
      if (preloadError != null) {
        commonPrint.log(
          'preload failed alongside config apply: ${compactError(preloadError.error)}',
          logLevel: coreFailureLogLevel(preloadError.error),
        );
      }
      Error.throwWithStackTrace(applyError.error, applyError.stackTrace);
    }
  }

  Future<int> updateConfig(ConfigPatch patch, {int? generation}) =>
      api.patchConfig(patch, generation: generation);

  Future<ProfilePreview> previewProfile(
    Recipe recipe, {
    bool document = false,
  }) => api.previewProfile(recipe, document: document);
  Future<({Uint8List body, Map<String, List<String>> headers})>
  downloadProfileDirect({
    required String url,
    Map<String, String> headers = const {},
    bool skipCertVerify = false,
    Duration? timeout,
  }) => api.downloadProfileDirect(
    url: url,
    headers: headers,
    skipCertVerify: skipCertVerify,
    timeout: timeout,
  );
}

final coreController = CoreController();
