import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/boot_record.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/future.dart';
import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/common/string.dart';
import 'package:fl_clash/common/system_dns.dart';
import 'package:fl_clash/common/task.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppliedConfigKind { none, emptyFallback, valid }

@immutable
class AppliedConfigMark {
  final AppliedConfigKind kind;
  final String? md5;

  const AppliedConfigMark.none() : kind = AppliedConfigKind.none, md5 = null;

  const AppliedConfigMark.emptyFallback()
    : kind = AppliedConfigKind.emptyFallback,
      md5 = null;

  const AppliedConfigMark.valid(String this.md5)
    : assert(md5 != ''),
      kind = AppliedConfigKind.valid;

  factory AppliedConfigMark.fromStored(String? raw) => switch (raw) {
    null => const AppliedConfigMark.none(),
    '' => const AppliedConfigMark.emptyFallback(),
    final md5 => AppliedConfigMark.valid(md5),
  };

  bool get isEmptyFallback => kind == AppliedConfigKind.emptyFallback;

  @override
  bool operator ==(Object other) =>
      other is AppliedConfigMark && other.kind == kind && other.md5 == md5;

  @override
  int get hashCode => Object.hash(kind, md5);

  @override
  String toString() => switch (kind) {
    AppliedConfigKind.none => 'AppliedConfigMark.none()',
    AppliedConfigKind.emptyFallback => 'AppliedConfigMark.emptyFallback()',
    AppliedConfigKind.valid => 'AppliedConfigMark.valid($md5)',
  };
}

class Preferences {
  static Preferences? _instance;
  var _store = ResolveOnce(_open);

  Future<bool> get isInit async => await _store.value != null;

  Preferences._internal();

  static Future<SharedPreferences?> _open() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  Future<void> rebind() async {
    _store = ResolveOnce(_open);
    await _store.value;
  }

  factory Preferences() {
    _instance ??= Preferences._internal();
    return _instance!;
  }

  Future<int> getVersion() async {
    final preferences = await _store.value;
    return preferences?.getInt('version') ?? 0;
  }

  Future<void> setVersion(int version) async {
    final preferences = await _store.value;
    await preferences?.setInt('version', version);
  }

  Future<int> getUpgradeVersion() async {
    final preferences = await _store.value;
    return preferences?.getInt('upgradeVersion') ?? 0;
  }

  Future<void> setUpgradeVersion(int version) async {
    final preferences = await _store.value;
    await preferences?.setInt('upgradeVersion', version);
  }

  Future<void> saveShareState(SharedState shareState) async {
    final preferences = await _store.value;
    await preferences?.setString('sharedState', json.encode(shareState));
  }

  /// The state of the config.yaml the Core last accepted, which is also what
  /// the Android service applies when it starts without Flutter.
  Future<AppliedConfigMark> getAppliedConfigMark() async {
    final preferences = await _store.value;
    return AppliedConfigMark.fromStored(
      preferences?.getString(appliedConfigMd5Key),
    );
  }

  Future<void> saveAppliedConfigMark(AppliedConfigMark mark) async {
    final preferences = await _store.value;
    final raw = switch (mark.kind) {
      AppliedConfigKind.none => null,
      AppliedConfigKind.emptyFallback => '',
      AppliedConfigKind.valid => mark.md5,
    };
    final saved = raw == null
        ? await preferences?.remove(appliedConfigMd5Key)
        : await preferences?.setString(appliedConfigMd5Key, raw);
    if (saved == false) {
      throw StateError('Could not save the applied config mark');
    }
  }

  /// Stored apart from the config, so a backup never carries it and a
  /// restored install makes its own.
  Future<String> getHostCredential() async {
    final preferences = await _store.value;
    final stored = preferences?.getString(hostCredentialKey);
    if (stored != null && stored.isNotEmpty) {
      return stored;
    }
    final created = '${generateRandomSecret(16)}:${generateRandomSecret(32)}';
    await preferences?.setString(hostCredentialKey, created);
    return created;
  }

  Future<ConfigCounts?> getAppliedConfigCounts() async {
    final preferences = await _store.value;
    final jsonStr = preferences?.getString('appliedConfigCounts');
    if (jsonStr == null) return null;
    try {
      final map = json.decode(jsonStr) as Map<String, dynamic>;
      return (
        groups: map['groups'] as int? ?? 0,
        proxies: map['proxies'] as int? ?? 0,
        rules: map['rules'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAppliedConfigCounts(ConfigCounts? counts) async {
    final preferences = await _store.value;
    if (counts == null) {
      await preferences?.remove('appliedConfigCounts');
    } else {
      await preferences?.setString(
        'appliedConfigCounts',
        json.encode({
          'groups': counts.groups,
          'proxies': counts.proxies,
          'rules': counts.rules,
        }),
      );
    }
  }

  Future<Map<String, Object?>?> getConfigMap() async {
    try {
      final preferences = await _store.value;
      final configString = preferences?.getString(configKey);
      if (configString == null) return null;
      final Map<String, Object?>? configMap = json.decode(configString);
      return configMap;
    } catch (e) {
      commonPrint.log(
        'getConfigMap error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<Map<String, Object?>?> getClashConfigMap() async {
    try {
      final preferences = await _store.value;
      final clashConfigString = preferences?.getString(clashConfigKey);
      if (clashConfigString == null) return null;
      return json.decode(clashConfigString);
    } catch (e) {
      commonPrint.log(
        'getClashConfigMap error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> clearClashConfig() async {
    try {
      final preferences = await _store.value;
      await preferences?.remove(clashConfigKey);
      return;
    } catch (e) {
      commonPrint.log(
        'clearClashConfig error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return;
    }
  }

  Future<bool> saveConfig(Config config) async {
    final preferences = await _store.value;
    return preferences?.setString(configKey, json.encode(config)) ?? false;
  }

  Future<SystemDnsRecord?> getSystemDnsRecord() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(systemDnsRecordKey);
      if (raw == null) {
        return null;
      }
      return SystemDnsRecord.fromJson(json.decode(raw));
    } catch (e) {
      commonPrint.log(
        'getSystemDnsRecord error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> clearSystemDnsRecord() async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.remove(systemDnsRecordKey);
  }

  Future<BootRecord?> getBootRecord() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(bootRecordKey);
      if (raw == null) {
        return null;
      }
      return BootRecord.fromJson(json.decode(raw));
    } catch (e) {
      commonPrint.log(
        'getBootRecord error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveBootRecord(BootRecord record) async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.setString(bootRecordKey, json.encode(record));
  }

  Future<SharedPreferences?> get sharedPreferences => _store.value;

  Future<bool> getWakelockEnabled() async {
    final sharedPreferencesIns = await _store.value;
    return sharedPreferencesIns?.getBool(wakelockEnabledKey) ?? false;
  }

  Future<void> setWakelockEnabled(bool value) async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.setBool(wakelockEnabledKey, value);
  }

  Future<String?> getSpeedTestData() async =>
      (await _store.value)?.getString('speed_test_data');
  Future<void> setSpeedTestData(String data) async {
    await (await _store.value)?.setString('speed_test_data', data);
  }

  Future<String?> getTrafficStatsSettings() async =>
      (await _store.value)?.getString('traffic_stats_settings');
  Future<void> setTrafficStatsSettings(String data) async {
    await (await _store.value)?.setString('traffic_stats_settings', data);
  }

  Future<String?> getIconRules() async {
    final sharedPreferencesIns = await _store.value;
    return sharedPreferencesIns?.getString(iconRulesKey);
  }

  Future<void> setIconRules(String value) async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.setString(iconRulesKey, value);
  }

  Future<String?> getProfileIcons() async {
    final sharedPreferencesIns = await _store.value;
    return sharedPreferencesIns?.getString(profileIconsKey);
  }

  Future<void> setProfileIcons(String value) async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.setString(profileIconsKey, value);
  }

  Future<String?> getProfileProviderUsages() async {
    final sharedPreferencesIns = await _store.value;
    return sharedPreferencesIns?.getString('profile_provider_usages');
  }

  Future<void> setProfileProviderUsages(String value) async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.setString('profile_provider_usages', value);
  }

  Future<void> clearPreferences() async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.clear();
  }
}

final preferences = Preferences();
