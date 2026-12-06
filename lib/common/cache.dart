import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:file/file.dart' as file;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' show join;

import 'future.dart';

class IconCacheFileSystem implements FileSystem {
  IconCacheFileSystem({
    required Future<String> Function() supportPath,
    required Future<String> Function() temporaryPath,
  }) : _directory = ResolveOnce(() => _open(supportPath, temporaryPath));

  final ResolveOnce<file.Directory> _directory;

  static Future<file.Directory> _open(
    Future<String> Function() supportPath,
    Future<String> Function() temporaryPath,
  ) async {
    const fs = LocalFileSystem();
    final directory = fs.directory(join(await supportPath(), 'target_icons'));
    if (await directory.exists()) return directory;

    try {
      final legacy = fs.directory(
        join(await temporaryPath(), DefaultCacheManager.key),
      );
      if (await legacy.exists()) {
        await directory.parent.create(recursive: true);
        return await legacy.rename(directory.path);
      }
    } on FileSystemException {
      // The old temporary directory may have been purged during the move.
    }
    return directory.create(recursive: true);
  }

  @override
  Future<file.File> createFile(String name) async {
    final directory = await _directory.value;
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory.childFile(name);
  }
}

/// Keeps icon responses valid for at least [minCacheDuration] even when a host
/// (such as raw.githubusercontent.com) sends a short `Cache-Control: max-age`.
/// Explicit user refreshes bypass the floor via `Cache-Control: no-cache`,
/// append a cache-busting query when safe, and for jsDelivr GitHub URLs purge
/// the jsDelivr edge and prefer the corresponding GitHub raw URL so branch
/// updates are visible immediately.
class IconFileService extends FileService {
  IconFileService({
    FileService? inner,
    this.minCacheDuration = const Duration(days: 7),
    this.requestTimeout = const Duration(seconds: 20),
    this.purgeTimeout = const Duration(seconds: 5),
  }) : _inner = inner ?? HttpFileService();

  final FileService _inner;
  final Duration minCacheDuration;
  final Duration requestTimeout;
  final Duration purgeTimeout;

  @override
  int get concurrentFetches => _inner.concurrentFetches;

  @override
  set concurrentFetches(int value) {
    _inner.concurrentFetches = value;
  }

  static bool _isFreshRequest(Map<String, String>? headers) {
    if (headers == null || headers.isEmpty) {
      return false;
    }
    for (final entry in headers.entries) {
      final key = entry.key.toLowerCase();
      final value = entry.value.toLowerCase();
      if (key == 'cache-control' &&
          (value.contains('no-cache') || value.contains('no-store'))) {
        return true;
      }
      if (key == 'pragma' && value.contains('no-cache')) {
        return true;
      }
    }
    return false;
  }

  static Map<String, String> _freshHeaders(Map<String, String> headers) {
    return {
      ...headers,
      'Cache-Control': 'no-cache, no-store, max-age=0',
      'Pragma': 'no-cache',
    };
  }

  static String? _cacheBustedUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    return '$url?_r=${DateTime.now().millisecondsSinceEpoch}';
  }

  static bool _isJsDelivrCdnHost(String host) {
    final lower = host.toLowerCase();
    return lower.endsWith('.jsdelivr.net') && lower != 'purge.jsdelivr.net';
  }

  /// Extracts a jsDelivr purge endpoint and, for `/gh/owner/repo@ref/path`
  /// URLs, the equivalent `raw.githubusercontent.com` URL so forced refreshes
  /// do not stay stuck behind jsDelivr's 12-hour `@branch` cache.
  static ({String purgeUrl, String? githubRawUrl})? _jsDelivrRefreshTargets(
    String url,
  ) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        !_isJsDelivrCdnHost(uri.host)) {
      return null;
    }
    final schemeEnd = url.indexOf('://');
    if (schemeEnd == -1) {
      return null;
    }
    final pathStart = url.indexOf('/', schemeEnd + 3);
    if (pathStart == -1) {
      return null;
    }
    final queryStart = url.indexOf('?', pathStart);
    final fragmentStart = url.indexOf('#', pathStart);
    var pathEnd = url.length;
    if (queryStart != -1 && queryStart < pathEnd) {
      pathEnd = queryStart;
    }
    if (fragmentStart != -1 && fragmentStart < pathEnd) {
      pathEnd = fragmentStart;
    }
    final rawPath = url.substring(pathStart, pathEnd);
    if (rawPath.length <= 1) {
      return null;
    }
    final purgeUrl = 'https://purge.jsdelivr.net$rawPath';
    String? githubRawUrl;
    if (rawPath.startsWith('/gh/')) {
      final rest = rawPath.substring(4);
      final ownerEnd = rest.indexOf('/');
      if (ownerEnd > 0) {
        final repoEnd = rest.indexOf('/', ownerEnd + 1);
        if (repoEnd > ownerEnd + 1 && repoEnd + 1 < rest.length) {
          final owner = rest.substring(0, ownerEnd);
          final repoAndRef = rest.substring(ownerEnd + 1, repoEnd);
          final filePath = rest.substring(repoEnd + 1);
          final atIndex = repoAndRef.indexOf('@');
          if (atIndex > 0 && atIndex + 1 < repoAndRef.length) {
            final repo = repoAndRef.substring(0, atIndex);
            final ref = repoAndRef.substring(atIndex + 1);
            githubRawUrl =
                'https://raw.githubusercontent.com/$owner/$repo/$ref/$filePath';
          }
        }
      }
    }
    return (purgeUrl: purgeUrl, githubRawUrl: githubRawUrl);
  }

  static void _discardResponse(FileServiceResponse response) {
    unawaited(response.content.drain<void>().catchError((Object _) {}));
  }

  Future<FileServiceResponse> _fetch(
    String url, {
    Map<String, String>? headers,
  }) {
    return _inner.get(url, headers: headers).timeout(requestTimeout);
  }

  Future<void> _purgeJsDelivr(String purgeUrl) async {
    try {
      final response = await _inner.get(purgeUrl).timeout(purgeTimeout);
      _discardResponse(response);
    } catch (_) {
      // Purge is best-effort and must never fail an icon refresh.
    }
  }

  Future<FileServiceResponse> _fetchFresh(
    String url,
    Map<String, String> freshHeaders,
  ) async {
    final bustedUrl = _cacheBustedUrl(url);
    if (bustedUrl != null) {
      final response = await _fetch(bustedUrl, headers: freshHeaders);
      if (response.statusCode < 400 || response.statusCode >= 500) {
        return response;
      }
      _discardResponse(response);
    }
    return _fetch(url, headers: freshHeaders);
  }

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    if (!_isFreshRequest(headers)) {
      final response = await _fetch(url, headers: headers);
      return _MinCacheFileServiceResponse(response, minCacheDuration);
    }

    final freshHeaders = _freshHeaders(headers!);
    final jsDelivr = _jsDelivrRefreshTargets(url);
    if (jsDelivr != null) {
      final purgeFuture = _purgeJsDelivr(jsDelivr.purgeUrl);
      final rawUrl = jsDelivr.githubRawUrl;
      if (rawUrl != null) {
        try {
          final rawResponse = await _fetchFresh(rawUrl, freshHeaders);
          if (rawResponse.statusCode >= 200 && rawResponse.statusCode < 300) {
            unawaited(purgeFuture);
            // Keep the GitHub raw override valid for minCacheDuration (7 days >>
            // jsDelivr's 12h @branch TTL) so background resume after 5 minutes
            // does not revalidate against jsDelivr and overwrite with stale v1.
            return _MinCacheFileServiceResponse(rawResponse, minCacheDuration);
          }
          _discardResponse(rawResponse);
        } catch (_) {
          // Fall back to jsDelivr if GitHub raw is unreachable.
        }
      }
      await purgeFuture;
    }

    return _fetchFresh(url, freshHeaders);
  }
}

class _MinCacheFileServiceResponse implements FileServiceResponse {
  _MinCacheFileServiceResponse(this._inner, this._minCacheDuration);

  final FileServiceResponse _inner;
  final Duration _minCacheDuration;

  @override
  Stream<List<int>> get content => _inner.content;

  @override
  int? get contentLength => _inner.contentLength;

  @override
  int get statusCode => _inner.statusCode;

  @override
  DateTime get validTill {
    final inner = _inner.validTill;
    final floor = DateTime.now().add(_minCacheDuration);
    return inner.isAfter(floor) ? inner : floor;
  }

  @override
  String? get eTag => _inner.eTag;

  @override
  String get fileExtension => _inner.fileExtension;
}

extension CacheManagerExt on CacheManager {
  Stream<FileInfo> getFileStreamV2(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) {
    key ??= url;
    final streamController = StreamController<FileInfo>();
    _pushFileToStream(streamController, url, key, headers);
    return streamController.stream;
  }

  Future<void> _pushFileToStream(
    StreamController<dynamic> streamController,
    String url,
    String? key,
    Map<String, String>? headers,
  ) async {
    key ??= url;
    FileInfo? cacheFile;
    try {
      cacheFile = await getFileFromCache(key);
      if (cacheFile != null) {
        streamController.add(cacheFile);
      }
    } on Object catch (e) {
      cacheLogger.log(
        'CacheManager: Failed to load cached file for $url with error:\n$e',
        CacheManagerLogLevel.debug,
      );
    }
    if (cacheFile == null || cacheFile.validTill.isBefore(DateTime.now())) {
      try {
        final res = (await downloadFile(url, key: key, authHeaders: headers));
        streamController.add(res);
      } on Object catch (e) {
        cacheLogger.log(
          'CacheManager: Failed to download file from $url with error:\n$e',
          CacheManagerLogLevel.debug,
        );
      }
    }
    unawaited(streamController.close());
  }
}
