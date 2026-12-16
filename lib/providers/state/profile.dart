part of '../state.dart';

@riverpod
ProfilesState profilesState(Ref ref) {
  final currentProfileId = ref.watch(currentProfileIdProvider);
  final profiles = ref.watch(profilesProvider);
  return ProfilesState(profiles: profiles, currentProfileId: currentProfileId);
}

@riverpod
Profile? currentProfile(Ref ref) {
  final profileId = ref.watch(currentProfileIdProvider);
  return ref.watch(
    profilesProvider.select((state) => state.getProfile(profileId)),
  );
}

@riverpod
Profile? profile(Ref ref, int? profileId) {
  return ref.watch(
    profilesProvider.select((state) => state.getProfile(profileId)),
  );
}

@riverpod
Future<ClashConfig> clashConfig(Ref ref, int profileId) async {
  final type = ref.read(profileProvider(profileId))?.type;
  if (type == ProfileType.custom) {
    return const ClashConfig();
  }
  final outbounds = await ref
      .read(coreHandlerProvider)
      .getProfileOutbounds(profileId);
  return clashConfigTask(outbounds);
}

@Riverpod(retry: _noRetry)
Future<TailnetProxies> tailnetTargets(Ref ref, int id) async {
  final (type, script, trust, _) = ref.watch(
    profileProvider(id).select(
      (p) => (p?.type, p?.scriptId, p?.trustInbounds, p?.lastUpdateDate),
    ),
  );
  if (type == ProfileType.custom) {
    final groups = ref.watch(proxyGroupsProvider(id)).requireValue;
    final proxies = ref.watch(customProxiesProvider).requireValue;
    final names = {for (final group in groups) ...?group.proxies};
    return tailnetProxiesOf({
      'proxy-groups': [
        for (final g in groups) {'name': g.name, 'type': g.type.name},
      ],
      'proxies': [
        for (final p in proxies)
          if (names.contains(p.name)) p.definition,
      ],
    });
  }
  final core = ref.read(coreHandlerProvider);
  if (script != null) {
    final content = await ref
        .watch(scriptsProvider)
        .requireValue
        .get(script)
        ?.content;
    if (content == null) throw StateError('Missing profile script');
    if (content.isNotEmpty) {
      final raw = await core.readConfig(id, requiredContent: true);
      final config = type == ProfileType.url
          ? sanitizeSubscriptionConfig(raw, trustInbounds: trust!).config
          : raw;
      return tailnetProxiesOf(await handleEvaluate(content, config));
    }
  }
  return tailnetProxiesOf(await core.getProfileOutbounds(id));
}

/// The groups a script leaves for a MATCH target; null without a script.
@Riverpod(retry: _noRetry)
Future<ClashConfig?> scriptOutbounds(Ref ref, int profileId) async {
  final scriptId = ref.watch(
    profileProvider(profileId).select(
      (state) => state?.type == ProfileType.custom ? null : state?.scriptId,
    ),
  );
  if (scriptId == null) {
    return null;
  }
  final script = await ref.watch(
    scriptsProvider.selectAsync(
      (scripts) => scripts.firstWhereOrNull((item) => item.id == scriptId),
    ),
  );
  final content = await script?.content;
  if (content == null || content.isEmpty) {
    return null;
  }
  final config = await ref.read(coreHandlerProvider).readConfig(profileId);
  return evaluateOutbounds(content, config);
}

@Riverpod(retry: _noRetry)
Future<String?> profileMatchTarget(Ref ref, int profileId) async {
  final (:type, updated: _) = ref.watch(
    profileProvider(
      profileId,
    ).select((state) => (type: state?.type, updated: state?.lastUpdateDate)),
  );
  if (type == null || type == ProfileType.custom) {
    return null;
  }
  final scripted = await ref.watch(scriptOutboundsProvider(profileId).future);
  if (scripted != null) {
    return matchTargetOf(scripted.rules);
  }
  return ref.read(coreHandlerProvider).getProfileMatchTarget(profileId);
}

/// What the user set over the profile: a custom profile's own settings over
/// the app's TUN overrides, or the app's overrides for any other profile.
@riverpod
ProfileOverrides profileOverrides(Ref ref, int? profileId) {
  final profile = ref.watch(profileProvider(profileId));
  return profile?.type == ProfileType.custom
      ? ref.watch(
          patchClashConfigProvider.select(
            (state) => profile!.overrides.overAppTun(
              state.tunOverride,
              state.tunOverrideKeys,
            ),
          ),
        )
      : ref.watch(
          patchClashConfigProvider.select(
            (state) => ProfileOverrides(
              tailscaleDialerProxy: profile?.overrides.tailscaleDialerProxy,
              dns: state.dns,
              dnsOverrideKeys: state.dnsOverrideKeys.intersection(
                DnsOverrideKey.normalProfileKeys,
              ),
              tun: state.tunOverride,
              tunOverrideKeys: state.tunOverrideKeys,
            ),
          ),
        );
}

@riverpod
Future<SetupState> setupState(Ref ref, int? profileId) async {
  final profile = ref.watch(profileProvider(profileId));
  final scriptId = profile?.scriptId;
  final profileLastUpdateDate = profile?.lastUpdateDate?.millisecondsSinceEpoch;
  final profileType = profile?.type ?? ProfileType.file;
  final overrides = ref.watch(profileOverridesProvider(profileId));
  final allProfileProviders = ref.watch(profileProvidersProvider);
  final mitmOn = ref.watch(
    patchClashConfigProvider.select((state) => state.mitm.enable),
  );
  final installedMitmModules = mitmOn
      ? ref.watch(mitmModulesProvider.future)
      : null;
  final mitmModules = ref.watch(enabledMitmModulesProvider.future);
  List<ProxyGroup> proxyGroups = [];
  List<Rule> rules = [];
  List<Rule> addedRules = [];
  List<ClashProvider> clashProviders = [];
  Map<String, int> profileProviders = const {};
  List<CustomProxy> appProxies = [];
  Map<int, String> proxyDialers = const {};
  Script? script;
  if (profileId != null) {
    if (profileType == ProfileType.custom) {
      final custom = await database.readApart(_customSetupReader(profileId));
      rules = custom.rules;
      proxyGroups = custom.proxyGroups;
      clashProviders = custom.clashProviders;
      profileProviders = allProfileProviders;
      appProxies = custom.appProxies;
      proxyDialers = custom.proxyDialers;
    } else {
      final normal = await database.readApart(
        _normalSetupReader(profileId, scriptId),
      );
      addedRules = normal.addedRules;
      script = normal.script;
    }
  }
  return SetupState(
    mitmModules: mitmModuleSourcesOf(
      await installedMitmModules ?? const [],
      await mitmModules,
    ),
    clashProviders: clashProviders,
    profileProviders: profileProviders,
    appProxies: appProxies,
    proxyDialers: proxyDialers,
    rules: rules,
    proxyGroups: proxyGroups,
    profileId: profileId,
    profileLastUpdateDate: profileLastUpdateDate,
    profileType: profileType,
    trustInbounds: profile?.trustInbounds ?? false,
    addedRules: addedRules,
    script: script,
    overrides: overrides,
    exitTargets: profile?.exitTargets ?? const {},
  );
}

/// Every installed module, so that the Core keeps the files of those off.
List<MitmModuleSource> mitmModuleSourcesOf(
  List<MitmModule> installed,
  List<({MitmModule module, MitmModuleDetails details})> read,
) {
  final reads = {for (final (:module, :details) in read) module.id: details};
  return [
    for (final module in installed)
      mitmModuleSourceOf(module, reads[module.id]?.read),
  ];
}

MitmModuleSource mitmModuleSourceOf(MitmModule module, MitmModuleRead? read) =>
    MitmModuleSource(
      name: '${module.id}',
      path: '$mitmModulesDirectoryName/${module.fileName}',
      arguments: module.arguments,
      attachments: mitmAttachments(module),
      enabled: read != null,
      policies: read?.namedPolicies ?? const {},
      network: read?.network ?? const {},
    );

typedef _CustomSetupRead = ({
  List<Rule> rules,
  List<ProxyGroup> proxyGroups,
  List<ClashProvider> clashProviders,
  List<CustomProxy> appProxies,
  Map<int, String> proxyDialers,
});

Future<_CustomSetupRead> Function(Database) _customSetupReader(int profileId) =>
    (db) async => (
      rules: await db.rulesDao.queryProfileRules(profileId).get(),
      proxyGroups: await db.proxyGroupsDao.query(profileId).get(),
      clashProviders: await db.clashProvidersDao.query().get(),
      appProxies: await db.customProxiesDao.query().get(),
      proxyDialers: {
        for (final dialer in await db.proxyDialersDao.query(profileId).get())
          dialer.proxyId: dialer.target,
      },
    );

Future<({List<Rule> addedRules, Script? script})> Function(Database)
_normalSetupReader(int profileId, int? scriptId) =>
    (db) async => (
      addedRules: await db.rulesDao.queryAddedRules(profileId).get(),
      script: scriptId == null
          ? null
          : await db.scriptsDao.get(scriptId).getSingleOrNull(),
    );

/// Subscription profiles double as proxy providers for custom profiles.
@riverpod
Map<String, int> profileProviders(Ref ref) {
  final profiles = ref.watch(profilesProvider);
  return {
    for (final profile in profiles)
      if (profile.type != ProfileType.custom) profile.realLabel: profile.id,
  };
}
