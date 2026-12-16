part of 'task.dart';

typedef TailnetProxies = ({
  Map<String, String> groups,
  Map<String, String> nodes,
});

extension TailnetTargets on TailnetProxies {
  bool contains(String name) =>
      groups.containsKey(name) || nodes.containsKey(name);
}

String? _applyMesh(Map raw, MakeRealProfileState data) {
  raw.remove('mesh');
  final ts = data.tailscale;
  if (!ts.enable) return null;
  final config = ts.coreJson();
  raw['mesh'] = {'tailscale': config};
  final name = data.overrides.tailscaleDialerProxy;
  if (name == null || !tailnetProxiesOf(raw).contains(name)) return null;
  config['dialer-proxy'] = name;
  return name;
}

TailnetProxies tailnetProxiesOf(Map raw) {
  const reserved = {
    tailscaleOutbound,
    'REJECT-NO-DROP',
    'REJECT-TINYGIF',
    'REJECT-IMG',
    'REJECT-DICT',
    'REJECT-ARRAY',
    'REJECT-200',
    'REJECT-VIDEO',
  };
  Map<String, String> names(String key, Set<String> builtins) => {
    for (final entry in raw[key] as List? ?? const [])
      if (entry case {'name': final String name, 'type': final String type})
        if (name.trim().isNotEmpty &&
            !reserved.contains(name) &&
            !builtins.contains(name))
          name: type,
  };
  return (
    groups: names('proxy-groups', RuleTarget.baseTargets),
    nodes: names('proxies', RuleTarget.ruleTargets),
  );
}
