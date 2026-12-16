part of '../action.dart';

typedef BuiltProfile = ({
  String? via,
  String yaml,
  String md5,
  ConfigCounts counts,
  SetupBase? base,
  int ignoredInbounds,
});

class _SetupProfileBuilder {
  _SetupProfileBuilder(this._readRef, this._core);

  final Ref Function() _readRef;
  final CoreController Function() _core;
  ({String digest, Set<String> names})? _outboundNames;

  Ref get _ref => _readRef();

  Future<BuiltProfile> build({
    required SetupState setupState,
    required ConfigInputs inputs,
  }) async {
    final core = _core();
    final profileId = setupState.profileId;
    final defaultUA = globalState.packageInfo.ua;
    final isCustom = setupState.profileType == ProfileType.custom;
    final scriptContent = isCustom ? null : await setupState.script?.content;
    final full =
        inputs.tailscale.enable &&
        setupState.overrides.tailscaleDialerProxy != null;
    if (full &&
        !isCustom &&
        (setupState.script != null && scriptContent == null ||
            _ref.read(profileProvider(profileId))?.scriptId !=
                setupState.script?.id)) {
      throw StateError('Missing profile script');
    }
    final hasScript = scriptContent?.isNotEmpty == true;
    final profileBase = profileId != null && !isCustom && !hasScript && !full
        ? await core.getProfileBase(profileId)
        : null;
    Map<String, dynamic> rawConfig = isCustom
        ? {
            'proxies': appProxiesPayload(
              setupState.appProxies,
              dialers: setupState.proxyDialers,
              groups: setupState.proxyGroups,
            ),
          }
        : profileBase?.base.config ??
              (profileId == null
                  ? {}
                  : await core.readConfig(profileId, requiredContent: full));
    final proxyGroups = isCustom ? setupState.proxyGroups : <ProxyGroup>[];
    final rules = isCustom ? setupState.rules : <Rule>[];
    var ignoredInbounds = 0;
    if (setupState.profileType == ProfileType.url) {
      (config: rawConfig, :ignoredInbounds) = sanitizeSubscriptionConfig(
        rawConfig,
        trustInbounds: setupState.trustInbounds,
      );
    }
    if (hasScript) {
      rawConfig = await handleEvaluate(scriptContent!, rawConfig);
    }
    final directory = await appPath.profilesPath;
    final hasCustomExit =
        setupState.addedRules.any((rule) => rule.customExit) ||
        setupState.mitmModules.any((module) => module.policies.isNotEmpty);
    final injected = await _resolveInjectedProviders(
      setupState,
      proxyGroups: proxyGroups,
      rules: rules,
    );
    final res = await makeRealProfileTask(
      MakeRealProfileState(
        rules: rules,
        proxyGroups: proxyGroups,
        injectedProxyProviders: injected.proxies,
        injectedRuleProviders: injected.rules,
        profilesPath: directory,
        profileId: profileId,
        rawConfig: rawConfig,
        realPatchConfig: inputs.patchConfig,
        overrides: setupState.overrides,
        bypassPrivateRoute: inputs.bypassPrivateRoute,
        appendSystemDns: inputs.appendSystemDns,
        addedRules: setupState.addedRules,
        defaultUA: defaultUA,
        authentication: inputs.authentication.credentials,
        exitTargets: setupState.exitTargets,
        outboundNames: switch ((profileId, profileBase)) {
          (final id?, final base?) when hasCustomExit => await _outboundNamesOf(
            core,
            id,
            base.base.digest,
          ),
          _ => null,
        },
        defaultExitTarget: profileBase == null
            ? null
            : lastMatchTarget(profileBase.base.matchRules),
        safeMode: _ref.read(safeModeProvider),
        mitmModules: setupState.mitmModules,
        tailscale: await inputs.tailscale.withDefaultHostname(
          () => _ref.read(tailnetDefaultHostnameProvider.future),
        ),
        keepOverlay: profileBase != null,
      ),
    );
    final base = profileBase?.base;
    return (
      yaml: res.yaml,
      via: res.via,
      md5: base == null ? res.md5 : '${res.md5}${base.digest}'.toMd5(),
      counts: (
        groups: res.counts.groups + (base?.proxyGroups ?? 0),
        proxies: res.counts.proxies + (base?.proxies ?? 0),
        rules: res.counts.rules + (base?.rules ?? 0),
      ),
      base: profileBase == null
          ? null
          : SetupBase(path: profileBase.path, overlay: res.overlay ?? const {}),
      ignoredInbounds: ignoredInbounds,
    );
  }

  Future<Set<String>> _outboundNamesOf(
    CoreController core,
    int profileId,
    String digest,
  ) async {
    final cached = _outboundNames;
    if (cached != null && cached.digest == digest) {
      return cached.names;
    }
    final outbounds = await core.getProfileOutbounds(profileId);
    final names = outboundNamesOf(outbounds);
    _outboundNames = (digest: digest, names: names);
    return names;
  }

  /// Only what the custom profile actually references is injected, so an
  /// app-level provider costs nothing in the profiles that never name it.
  Future<({Map<String, dynamic> proxies, Map<String, dynamic> rules})>
  _resolveInjectedProviders(
    SetupState setupState, {
    required List<ProxyGroup> proxyGroups,
    required List<Rule> rules,
  }) async {
    final usedProxyProviders = <String>{
      for (final proxyGroup in proxyGroups) ...?proxyGroup.use,
    };
    final usedRuleProviders = <String>{
      for (final rule in rules) ...rule.ruleSets,
      if (setupState.profileType == ProfileType.custom)
        ...setupState.overrides.ruleSets,
    };
    if (usedProxyProviders.isEmpty && usedRuleProviders.isEmpty) {
      return (
        proxies: const <String, dynamic>{},
        rules: const <String, dynamic>{},
      );
    }
    final options = setupState.overrides.proxyProviders;
    final proxies = <String, dynamic>{};
    for (final entry in setupState.profileProviders.entries) {
      if (!usedProxyProviders.contains(entry.key)) {
        continue;
      }
      proxies[entry.key] = {
        'type': 'file',
        'path': await appPath.getProfilePath(entry.value.toString()),
        ...?options[entry.key]?.definition,
      };
    }
    final clashProvidersAction = _ref.read(
      clashProvidersActionProvider.notifier,
    );
    final ruleProviders = <String, dynamic>{};
    for (final provider in setupState.clashProviders) {
      if (!usedRuleProviders.contains(provider.label)) {
        continue;
      }
      final prepared = await clashProvidersAction.prepare(provider);
      ruleProviders[prepared.label] = prepared.definition(await prepared.path);
    }
    return (proxies: proxies, rules: ruleProviders);
  }
}
