import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ProviderUsageItem = ({
  String name,
  int used,
  int total,
  int remaining,
  DateTime? expireDate,
});

List<ProviderUsageItem> proxyProviderUsagesOf(
  List<ExternalProvider> providers,
) {
  final result = <ProviderUsageItem>[];
  for (final provider in providers) {
    if (!provider.isProxy) continue;
    final info = provider.subscriptionInfo;
    if (info == null || info.total <= 0) continue;
    final used = math.max(0, info.upload + info.download);
    final remaining = math.max(0, info.total - used);
    result.add((
      name: provider.name,
      used: used,
      total: info.total,
      remaining: remaining,
      expireDate: info.expireDate,
    ));
  }
  return result;
}

typedef ProfileProviderCacheState = ({
  int? syncedProfileId,
  Map<int, List<ProviderUsageItem>> byProfile,
});

/// Tracks which profile the Core's live [providersProvider] currently belongs
/// to and persists each profile's proxy-provider traffic snapshot so switching
/// to a YAML/custom profile never flashes stale providers or 3 grey stat tiles.
class ProfileProviderCacheNotifier extends Notifier<ProfileProviderCacheState> {
  var _mutated = false;

  @override
  ProfileProviderCacheState build() {
    _mutated = false;
    unawaited(_restore());
    return (syncedProfileId: null, byProfile: const {});
  }

  Future<void> _restore() async {
    try {
      final raw = await preferences.getProfileProviderUsages();
      if (_mutated || raw == null || raw.isEmpty) {
        return;
      }
      final decoded = json.decode(raw);
      if (decoded is! Map) {
        return;
      }
      final restored = <int, List<ProviderUsageItem>>{};
      for (final entry in decoded.entries) {
        final id = int.tryParse(entry.key.toString());
        final rawList = entry.value;
        if (id == null || rawList is! List) continue;
        final items = <ProviderUsageItem>[];
        for (final rawItem in rawList) {
          if (rawItem is! Map) continue;
          final name = rawItem['n'];
          final used = rawItem['u'];
          final total = rawItem['t'];
          final expireSec = rawItem['e'];
          if (name is! String || used is! int || total is! int || total <= 0) {
            continue;
          }
          final clampedUsed = math.max(0, used);
          items.add((
            name: name,
            used: clampedUsed,
            total: total,
            remaining: math.max(0, total - clampedUsed),
            expireDate: expireSec is int && expireSec > 0
                ? DateTime.fromMillisecondsSinceEpoch(expireSec * 1000)
                : null,
          ));
        }
        restored[id] = List.unmodifiable(items);
      }
      if (!_mutated && ref.mounted) {
        state = (
          syncedProfileId: state.syncedProfileId,
          byProfile: Map.unmodifiable(restored),
        );
      }
    } catch (error) {
      commonPrint.log('restore profile provider usages error $error');
    }
  }

  Future<void> _save(Map<int, List<ProviderUsageItem>> byProfile) async {
    try {
      final encoded = <String, List<Map<String, Object>>>{
        for (final entry in byProfile.entries)
          entry.key.toString(): [
            for (final item in entry.value)
              {
                'n': item.name,
                'u': item.used,
                't': item.total,
                if (item.expireDate case final expire?)
                  'e': expire.millisecondsSinceEpoch ~/ 1000,
              },
          ],
      };
      await preferences.setProfileProviderUsages(json.encode(encoded));
    } catch (error) {
      commonPrint.log('save profile provider usages error $error');
    }
  }

  void recordSynced(int profileId, List<ExternalProvider> providers) {
    _mutated = true;
    final usages = List<ProviderUsageItem>.unmodifiable(
      proxyProviderUsagesOf(providers),
    );
    final nextMap = Map<int, List<ProviderUsageItem>>.from(state.byProfile)
      ..[profileId] = usages;
    state = (
      syncedProfileId: profileId,
      byProfile: Map.unmodifiable(nextMap),
    );
    unawaited(_save(state.byProfile));
  }

  void updateCurrent(List<ExternalProvider> providers) {
    final profileId = state.syncedProfileId;
    if (profileId == null) return;
    recordSynced(profileId, providers);
  }

  void removeProfile(int profileId) {
    _mutated = true;
    final hadEntry = state.byProfile.containsKey(profileId);
    final wasSynced = state.syncedProfileId == profileId;
    if (!hadEntry && !wasSynced) return;
    final nextMap = Map<int, List<ProviderUsageItem>>.from(state.byProfile)
      ..remove(profileId);
    state = (
      syncedProfileId: wasSynced ? null : state.syncedProfileId,
      byProfile: Map.unmodifiable(nextMap),
    );
    if (hadEntry) {
      unawaited(_save(state.byProfile));
    }
  }
}

final profileProviderCacheProvider =
    NotifierProvider<ProfileProviderCacheNotifier, ProfileProviderCacheState>(
      ProfileProviderCacheNotifier.new,
    );
