import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/mitm_module_file.dart';
import 'package:fl_clash/common/mitm_network.dart';
import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/common/string.dart';
import 'package:fl_clash/common/yaml.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';

part 'task_mesh.dart';

Future<T> decodeJSONTask<T>(String data) async {
  return compute<String, T>(_decodeJSON, data);
}

Future<T> _decodeJSON<T>(String content) async {
  return json.decode(content);
}

Future<String> encodeYamlTask<T>(T data) async {
  return compute<T, String>(_encodeYaml, data);
}

Future<String> _encodeYaml<T>(T content) async {
  return yaml.encode(content);
}

/// Throws [FormatException] when the file is not UTF-8.
Future<String?> readTextFileTask(String path) {
  return compute(_readTextFile, path);
}

String? _readTextFile(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    return null;
  }
  return utf8.decode(file.readAsBytesSync());
}

Future<ClashConfig> clashConfigTask(Map<String, dynamic> data) async {
  return compute<Map<String, dynamic>, ClashConfig>(_buildClashConfig, data);
}

ClashConfig _buildClashConfig(Map<String, dynamic> configMap) {
  return ClashConfig.fromJson(configMap);
}

typedef ConfigCounts = ({int groups, int proxies, int rules});

typedef RealProfile = ({
  String? via,
  String yaml,
  String md5,
  ConfigCounts counts,
  Map<String, dynamic>? overlay,
});

/// Counts what the Core was handed, not what the profile file declares.
ConfigCounts configCountsOf(Map<Object?, Object?> config) {
  int lengthOf(Object? value) => value is List ? value.length : 0;
  return (
    groups: lengthOf(config['proxy-groups']),
    proxies: lengthOf(config['proxies']),
    rules: lengthOf(config['rules']),
  );
}

String? lastMatchTarget(List<String> rules) =>
    matchTargetOf(rules.map(Rule.parse));

String? matchTargetOf(Iterable<Rule> rules) {
  for (final rule in rules.toList().reversed) {
    if (rule.ruleAction == RuleAction.MATCH) {
      final target = rule.ruleTarget;
      if (target != null && target.isNotEmpty) {
        return target;
      }
    }
  }
  return null;
}

Set<String> outboundNamesOf(Map<dynamic, dynamic> config) => {
  for (final key in const ['proxies', 'proxy-groups'])
    if (config[key] case final List<dynamic> items)
      for (final item in items)
        if (item case {'name': final String name}) name,
};

/// mihomo sends DIRECT what no rule matches, MATCH included.
String Function(String exit) exitTargetResolver({
  required Map<String, String> targets,
  required Set<String> outbounds,
  required String? fallback,
}) {
  bool usable(String? target) =>
      target != null &&
      (RuleTarget.ruleTargets.contains(target) || outbounds.contains(target));
  return (exit) {
    final mapped = targets[exit];
    if (usable(mapped)) {
      return mapped!;
    }
    if (outbounds.contains(exit)) {
      return exit;
    }
    return fallback ?? RuleTarget.DIRECT.value;
  };
}

typedef TransparentPorts = ({bool redir, bool tproxy});

/// Where the Core can open each port: redir needs the original-destination
/// lookup, tproxy needs IP_TRANSPARENT.
TransparentPorts transparentPortsOf(String os) =>
    (redir: os != 'windows', tproxy: os == 'linux' || os == 'android');

final transparentPorts = transparentPortsOf(Platform.operatingSystem);

Map<String, dynamic> inboundConfigOf(
  PatchClashConfig config, {
  required List<String> authentication,
  TransparentPorts? transparent,
}) => {
  'mixed-port': config.mixedPort,
  'port': config.port,
  'socks-port': config.socksPort,
  'redir-port': (transparent ?? transparentPorts).redir ? config.redirPort : 0,
  'tproxy-port': (transparent ?? transparentPorts).tproxy
      ? config.tproxyPort
      : 0,
  'allow-lan': config.allowLan,
  // A profile's skip-auth-prefixes could exempt loopback from authentication.
  'authentication': authentication,
  'skip-auth-prefixes': const <String>[],
};

/// Turns off what a profile can do to the host beyond routing: inbound ports
/// of its own, its DNS listener, firewall rules and the system clock.
void _disableHostEffects(Map config) {
  _disableInbounds(config);
  _disableSystemEffects(config);
  final dns = config['dns'];
  if (dns is Map && dns.containsKey('listen')) {
    config['dns'] = {...Map<String, dynamic>.from(dns), 'listen': ''};
  }
}

void _turnOff(Map config, String key, Object value) {
  if (config.containsKey(key)) {
    config[key] = value;
  }
}

int _disableInbounds(Map config) {
  int entries(Object? value) => value is List ? value.length : 0;
  int url(Object? value) => value is String && value.isNotEmpty ? 1 : 0;

  final tuic = config['tuic-server'];
  final count =
      entries(config['listeners']) +
      entries(config['tunnels']) +
      url(config['ss-config']) +
      url(config['vmess-config']) +
      (tuic is Map && tuic['enable'] == true ? 1 : 0);
  _turnOff(config, 'listeners', <Object>[]);
  _turnOff(config, 'tunnels', <Object>[]);
  _turnOff(config, 'ss-config', '');
  _turnOff(config, 'vmess-config', '');
  _turnOff(config, 'tuic-server', {'enable': false});
  return count;
}

void _disableSystemEffects(Map config) {
  _turnOff(config, 'iptables', {'enable': false});
  final ntp = config['ntp'];
  final writeToSystem = NtpOverrideKey.writeToSystem.path;
  if (ntp is Map && ntp.containsKey(writeToSystem)) {
    config['ntp'] = {...Map<String, dynamic>.from(ntp), writeToSystem: false};
  }
}

({Map<String, dynamic> config, int ignoredInbounds}) sanitizeSubscriptionConfig(
  Map<String, dynamic> rawConfig, {
  required bool trustInbounds,
}) {
  final sanitized = Map<String, dynamic>.from(rawConfig);
  final ignoredInbounds = trustInbounds ? 0 : _disableInbounds(sanitized);
  _disableSystemEffects(sanitized);
  final tls = sanitized['tls'];
  if (tls is Map) {
    final nextTls = Map<String, dynamic>.from(tls)
      ..remove('custom-certificates')
      ..remove('custom-certifactes');
    if (nextTls.isEmpty) {
      sanitized.remove('tls');
    } else {
      sanitized['tls'] = nextTls;
    }
  }
  return (config: sanitized, ignoredInbounds: ignoredInbounds);
}

Future<RealProfile> makeRealProfileTask(MakeRealProfileState data) async {
  return compute<MakeRealProfileState, RealProfile>(_makeRealProfileTask, data);
}

void _applyControlAndInbound(
  Map<dynamic, dynamic> rawConfig,
  MakeRealProfileState data,
  String os,
) {
  final realPatchConfig = data.realPatchConfig;
  // A hosted Core opens the controller only from config.patch and warns about
  // a profile that sets it, so these only clear the profile's own values.
  rawConfig['external-controller'] = '';
  rawConfig['secret'] = '';
  // mihomo serves the unix and pipe controllers without a secret, and the unix
  // one unlinks whatever sits at its path before opening it to everyone.
  rawConfig['external-controller-tls'] = '';
  rawConfig['external-controller-unix'] = '';
  rawConfig['external-controller-pipe'] = '';
  final iptables = rawConfig['iptables'];
  if (iptables is Map) {
    final inboundInterface = iptables['inbound-interface'];
    if (inboundInterface is String &&
        (RegExp(r'\s').hasMatch(inboundInterface) ||
            inboundInterface.startsWith('-'))) {
      rawConfig['iptables'] = {'enable': false};
    }
  }
  rawConfig['external-ui'] = '';
  // Android shows neither row, yet its Core binds and marks every dial with
  // them, so values restored from a desktop backup would fail each dial there.
  final outboundRows = os != 'android';
  switch (outboundRows
      ? realPatchConfig.interfaceNameMode
      : InterfaceNameMode.clear) {
    case InterfaceNameMode.clear:
      rawConfig['interface-name'] = '';
    case InterfaceNameMode.follow:
      break;
    case InterfaceNameMode.custom:
      rawConfig['interface-name'] = realPatchConfig.interfaceName;
  }
  rawConfig['external-ui-url'] = '';
  rawConfig.addAll(realPatchConfig.generalOverrideJson);
  rawConfig['log-level'] = realPatchConfig.logLevel.name;
  rawConfig['keep-alive-interval'] = realPatchConfig.keepAliveInterval;
  rawConfig['keep-alive-idle'] = realPatchConfig.keepAliveIdle;
  rawConfig['disable-keep-alive'] = realPatchConfig.disableKeepAlive;
  rawConfig['routing-mark'] = outboundRows ? realPatchConfig.routingMark : 0;
  rawConfig.addAll(
    inboundConfigOf(
      realPatchConfig,
      authentication: data.authentication,
      transparent: transparentPortsOf(os),
    ),
  );
  rawConfig['find-process-mode'] = realPatchConfig.findProcessMode.name;
  rawConfig['mode'] = realPatchConfig.mode.name;
}

Map<dynamic, dynamic> _applyTunConfig(
  Map<dynamic, dynamic> rawConfig,
  MakeRealProfileState data,
) {
  final realPatchConfig = data.realPatchConfig;
  final overrides = data.overrides;
  // auto-route is always on, so without auto-detect-interface the core sends
  // its own outbound back into the TUN unless interface-name binds it, and
  // interface-name wins over the detected interface anyway. A profile's own
  // dns-hijack may leave queries to other resolvers unhijacked, so only a
  // picked key replaces any:53.
  final tun = <dynamic, dynamic>{
    if (rawConfig['tun'] is Map) ...rawConfig['tun'] as Map,
    'dns-hijack': defaultDnsHijack,
    ...overrides.tun.overrideJson(overrides.tunOverrideKeys),
    ...realPatchConfig.tun.coreJson,
    'auto-detect-interface': true,
  };
  if (data.bypassPrivateRoute) {
    tun['route-exclude-address'] = [
      if (tun['route-exclude-address'] case final List routes) ...routes,
      ...privateRouteAddress,
    ];
  }
  rawConfig['tun'] = tun;
  return tun;
}

void _applySnifferAndMitm(
  Map<dynamic, dynamic> rawConfig,
  MakeRealProfileState data,
  Map<dynamic, dynamic> tun,
) {
  final realPatchConfig = data.realPatchConfig;
  rawConfig['geo-auto-update'] = realPatchConfig.geoAutoUpdate;
  rawConfig['geo-update-interval'] = realPatchConfig.geoUpdateInterval;
  final snifferOverride = data.overrides.sniffer.overrideJson(
    data.overrides.snifferOverrideKeys,
  );
  if (snifferOverride.isNotEmpty) {
    rawConfig['sniffer'] = mergeSnifferOverride(
      rawConfig['sniffer'] is Map
          ? Map<String, dynamic>.from(rawConfig['sniffer'] as Map)
          : <String, dynamic>{},
      snifferOverride,
    );
  }
  if (rawConfig['sniffer']?['sniff'] != null) {
    for (final value in (rawConfig['sniffer']?['sniff'] as Map).values) {
      if (value['ports'] != null && value['ports'] is List) {
        value['ports'] =
            value['ports']?.map((item) => item.toString()).toList() ?? [];
      }
    }
  }
  final modules = data.mitmModules;
  rawConfig['mitm'] = {
    ...realPatchConfig.mitm.coreJson(
      MitmRules(hostname: realPatchConfig.mitm.hostname),
    ),
    if (realPatchConfig.mitm.enable) ...{
      'modules': [
        for (final module in modules)
          {
            'name': module.name,
            'path': module.path,
            if (!module.enabled) 'enabled': false,
            if (module.arguments.isNotEmpty) 'arguments': module.arguments,
            if (module.attachments.isNotEmpty)
              'attachments': module.attachments,
          },
      ],
      'module-language': mitmModuleLanguage,
    },
  };
  MitmNetwork.merge(
    modules
        .where((module) => module.enabled)
        .map((module) => MitmNetwork.fromCoreJson(module.network)),
  ).applyToTun(tun);
}

void _applyProviders(
  Map<dynamic, dynamic> rawConfig,
  MakeRealProfileState data,
) {
  final realPatchConfig = data.realPatchConfig;
  String providerFilePath(String type, String key) {
    return join(
      data.profilesPath,
      providersDirectoryName,
      data.profileId.toString(),
      type,
      key.toMd5(),
    );
  }

  void confineProviders(String section, String type) {
    final providers = rawConfig[section];
    if (providers is! Map) {
      return;
    }
    for (final name in providers.keys) {
      final provider = providers[name];
      if (provider is! Map || provider['type'] == 'inline') {
        continue;
      }
      // Two providers may share a URL and differ only by header.
      final url = provider['url'];
      final hasUrl = url is String && url.isNotEmpty;
      final path = providerFilePath(
        type,
        hasUrl ? '$name@$url' : '$section/$name',
      );
      if (hasUrl) {
        _migrateLegacyProviderFile(
          legacyPath: providerFilePath(type, url),
          newPath: path,
        );
      }
      provider['path'] = path;
    }
  }

  void injectUnconfinedProviders(
    String section,
    Map<String, dynamic> injected,
  ) {
    if (injected.isEmpty) {
      return;
    }
    final providers = rawConfig[section];
    rawConfig[section] = {
      ...injected,
      if (providers is Map) ...providers.cast<String, dynamic>(),
    };
  }

  if (rawConfig['profile'] == null) {
    rawConfig['profile'] = {};
  }
  confineProviders('proxy-providers', proxiesProviderDirectoryName);
  confineProviders('rule-providers', rulesProviderDirectoryName);
  injectUnconfinedProviders('proxy-providers', data.injectedProxyProviders);
  injectUnconfinedProviders('rule-providers', data.injectedRuleProviders);
  rawConfig['profile']['store-selected'] = false;
  rawConfig['geox-url'] = realPatchConfig.geoXUrl.raw;
  rawConfig['global-ua'] = realPatchConfig.globalUa ?? data.defaultUA;
  if (rawConfig['hosts'] == null) {
    rawConfig['hosts'] = {};
  }
  for (final host in realPatchConfig.hosts.entries) {
    rawConfig['hosts'][host.key] = host.value.splitByMultipleSeparators;
  }
}

void _applyDnsAndNtp(
  Map<dynamic, dynamic> rawConfig,
  MakeRealProfileState data,
) {
  final overrides = data.overrides;
  var rawDns = rawConfig['dns'] is Map
      ? Map<String, dynamic>.from(rawConfig['dns'] as Map)
      : <String, dynamic>{};
  final isEnableDns = rawDns['enable'] == true;
  if (!isEnableDns) {
    rawDns = mergeDnsOverride(
      rawDns,
      baselineDns.overrideJson(baselineDnsOverrideKeys),
    );
  }
  rawDns = mergeDnsOverride(
    rawDns,
    overrides.dns.overrideJson(overrides.dnsOverrideKeys),
  );
  rawConfig['dns'] = rawDns;
  final ntpOverride = overrides.ntp.overrideJson(overrides.ntpOverrideKeys);
  if (ntpOverride.isNotEmpty) {
    final rawNtp = rawConfig['ntp'] is Map
        ? Map<String, dynamic>.from(rawConfig['ntp'] as Map)
        : <String, dynamic>{};
    rawConfig['ntp'] = {...rawNtp, ...ntpOverride};
  }
  if (data.appendSystemDns) {
    rawConfig['dns']['append-system'] = true;
  }
}

void _applyRulesAndGroups(
  Map<dynamic, dynamic> rawConfig,
  MakeRealProfileState data,
) {
  Set<String> exitOutbounds() => {
    ...data.outboundNames ?? outboundNamesOf(rawConfig),
    if (data.tailscale.enable) tailscaleOutbound,
  };
  List<String> rules = [];
  if (data.rules.isEmpty) {
    if (rawConfig['rules'] != null) {
      rules = List<String>.from(rawConfig['rules']);
    }
    if (data.addedRules.isNotEmpty) {
      final exitTarget = exitTargetResolver(
        targets: data.exitTargets,
        outbounds: exitOutbounds(),
        fallback: data.defaultExitTarget ?? lastMatchTarget(rules),
      );
      final finalAddedRules = [
        for (final rule in data.addedRules)
          if (data.tailscale.enable ||
              rule.customExit ||
              rule.ruleTarget != tailscaleOutbound)
            (rule.customExit && rule.ruleTarget != null
                    ? rule.copyWith(ruleTarget: exitTarget(rule.ruleTarget!))
                    : rule)
                .rawValue,
      ];
      rules = [...finalAddedRules, ...rules];
    }
  } else {
    rules = data.rules.map((item) => item.rawValue).toList();
  }
  if (data.proxyGroups.isNotEmpty) {
    rawConfig['proxy-groups'] = data.proxyGroups
        .map((item) => item.definition)
        .toList();
  }
  final policies = <String>{
    for (final module in data.mitmModules) ...module.policies,
  };
  if (policies.isNotEmpty) {
    final exitTarget = exitTargetResolver(
      targets: data.exitTargets,
      outbounds: exitOutbounds(),
      fallback: data.defaultExitTarget ?? lastMatchTarget(rules),
    );
    (rawConfig['mitm'] as Map)['module-policy'] = {
      for (final policy in policies) policy: exitTarget(policy),
    };
  }
  rawConfig['rules'] = rules;
}

Future<RealProfile> _makeRealProfileTask(MakeRealProfileState data) async {
  final rawConfig = Map.from(data.rawConfig);
  final os = data.os ?? Platform.operatingSystem;
  _applyControlAndInbound(rawConfig, data, os);
  final tun = _applyTunConfig(rawConfig, data);
  _applySnifferAndMitm(rawConfig, data, tun);
  _applyProviders(rawConfig, data);
  _applyDnsAndNtp(rawConfig, data);
  if (data.safeMode) {
    _disableHostEffects(rawConfig);
  }
  _applyRulesAndGroups(rawConfig, data);
  final via = _applyMesh(rawConfig, data);
  final yaml = await _encodeYaml(Map<String, dynamic>.from(rawConfig));
  return (
    yaml: yaml,
    md5: yaml.toMd5(),
    via: via,
    counts: configCountsOf(rawConfig),
    overlay: data.keepOverlay ? Map<String, dynamic>.from(rawConfig) : null,
  );
}

typedef ShakingStoreArgs = ({
  Iterable<int> profileIds,
  Iterable<int> scriptIds,
  Iterable<String> providerFileNames,
});

Future<List<String>> shakingProfileTask(ShakingStoreArgs data) async {
  return compute<
    ({ShakingStoreArgs args, RootIsolateToken token}),
    List<String>
  >(_shakingProfileTask, (args: data, token: RootIsolateToken.instance!));
}

Future<List<String>> _shakingProfileTask(
  ({ShakingStoreArgs args, RootIsolateToken token}) data,
) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(data.token);
  return shakeOrphanFiles(
    profileIds: data.args.profileIds,
    scriptIds: data.args.scriptIds,
    providerFileNames: data.args.providerFileNames,
    profilesDirPath: await appPath.profilesPath,
    providersDirPath: await appPath.getProvidersRootPath(),
    providerCacheDirPath: await appPath.providerCacheRootPath,
    scriptsDirPath: await appPath.scriptsDirPath,
  );
}

@visibleForTesting
List<String> shakeOrphanFiles({
  required Iterable<int> profileIds,
  required Iterable<int> scriptIds,
  required Iterable<String> providerFileNames,
  required String profilesDirPath,
  required String providersDirPath,
  required String providerCacheDirPath,
  required String scriptsDirPath,
}) {
  final List<String> targets = [];
  void scanDirectory(
    Directory dir,
    bool Function(String baseName) isLive, {
    bool includeDirectories = false,
  }) {
    if (!dir.existsSync()) return;
    final entities = dir.listSync(recursive: false, followLinks: false);

    for (final entity in entities) {
      final selected =
          entity is File || (includeDirectories && entity is Directory);
      if (!selected) {
        continue;
      }
      if (!isLive(basenameWithoutExtension(entity.path))) {
        targets.add(entity.path);
      }
    }
  }

  bool Function(String) isLiveId(Iterable<int> ids) =>
      (baseName) => ids.contains(int.tryParse(baseName));

  scanDirectory(Directory(profilesDirPath), isLiveId(profileIds));
  scanDirectory(
    Directory(providersDirPath),
    isLiveId(profileIds),
    includeDirectories: true,
  );
  scanDirectory(
    Directory(join(providerCacheDirPath, rulesProviderDirectoryName)),
    providerFileNames.toSet().contains,
  );
  scanDirectory(Directory(scriptsDirPath), isLiveId(scriptIds));
  return targets;
}

// Best-effort: a legacy url shared by two providers, or any rename failure,
// just leaves the file to be re-downloaded under the new path.
void _migrateLegacyProviderFile({
  required String legacyPath,
  required String newPath,
}) {
  if (legacyPath == newPath || File(newPath).existsSync()) {
    return;
  }
  try {
    final legacyFile = File(legacyPath);
    if (legacyFile.existsSync()) {
      Directory(dirname(newPath)).createSync(recursive: true);
      legacyFile.renameSync(newPath);
    }
  } catch (_) {}
}

Future<String> encodeLogsTask(List<Log> data) async {
  return compute<List<Log>, String>(_encodeLogsTask, data);
}

Future<String> _encodeLogsTask(List<Log> data) async {
  final logsRaw = data.map((item) => item.toString());
  final logsRawString = logsRaw.join('\n');
  return logsRawString;
}
