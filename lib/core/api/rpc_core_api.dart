import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

import 'core_api.dart';
import 'core_client.dart';
import 'dto.dart';
import 'errors.dart';

JsonMap _profile(String path) => {'path': path};

JsonMap _output(String? file) => file == null
    ? {}
    : {
        'output': {'file': file},
      };

JsonMap _object(Object? value) => value as JsonMap;

const _tailnet = {'network': 'tailscale'};

/// [CoreApi] over a JSON-RPC session.
final class RpcCoreApi implements CoreApi {
  final CoreClient client;

  RpcCoreApi(this.client);

  @override
  Future<Map<String, dynamic>?> readIpCache(String ip, {String? source}) =>
      _call(
        'ip.cacheGet',
        (data) => data == null ? null : _object(data),
        params: {'ip': ip, 'source': ?source},
        timeout: const Duration(seconds: 1),
      );

  @override
  Future<void> writeIpCache(String ip, JsonMap data, {String? source}) =>
      _command(
        'ip.cacheSet',
        params: {'ip': ip, 'source': ?source, 'data': data},
        timeout: const Duration(seconds: 5),
      );

  @override
  Future<String> ipCountry(String ip) =>
      _call('ip.country', (data) => data as String, params: {'ip': ip});

  @override
  Future<void> configureTrafficStats(
    TrafficStatsSettings settings, {
    required String profile,
    required int tzOffset,
    bool? screenOn,
    bool? suspended,
  }) => _command(
    'trafficStats.configure',
    params: {
      'enable': settings.enable,
      'detail': settings.detail,
      'retentionMonths': settings.retentionMonths,
      'tzOffset': tzOffset,
      'profile': profile,
      'screenOn': ?screenOn,
      'suspended': ?suspended,
    },
  );

  @override
  Future<TrafficStatsResult> getTrafficStats({
    required String start,
    required String end,
    int top = 50,
  }) => _call(
    'trafficStats.get',
    (data) => TrafficStatsResult.fromJson(_object(data)),
    params: {'start': start, 'end': end, 'top': top},
  );

  @override
  Future<void> clearTrafficStats() => _command('trafficStats.clear');

  @override
  Future<SpeedTestState> probeSpeedTest(
    SpeedTestSettings settings,
    String proxy,
    String id,
  ) => _call(
    'speedTest.probe',
    (data) => SpeedTestState.fromJson(_object(data)),
    params: settings.toParams(proxy, id),
    timeout: const Duration(seconds: 45),
  );

  @override
  Future<SpeedTestState> startSpeedTest(
    SpeedTestSettings settings,
    String proxy,
    String id,
  ) => _call(
    'speedTest.start',
    (data) => SpeedTestState.fromJson(_object(data)),
    params: settings.toParams(proxy, id),
  );

  @override
  Future<SpeedTestState> speedTestStatus(String id) => _call(
    'speedTest.status',
    (data) => SpeedTestState.fromJson(_object(data)),
    params: {'id': id},
  );

  @override
  Future<void> cancelSpeedTest(String id) =>
      _command('speedTest.cancel', params: {'id': id});

  @override
  Future<List<SpeedTestNode>> speedTestServers(
    String proxy,
    String search,
    String id,
  ) => _call(
    'speedTest.servers',
    (data) => [
      for (final item in data as List) SpeedTestNode.fromJson(_object(item)),
    ],
    params: {'proxy': proxy, 'search': search, 'id': id},
    timeout: const Duration(seconds: 25),
  );

  Future<T> _call<T>(
    String method,
    Decoder<T> decode, {
    Object? params,
    Duration? timeout,
    int? generation,
    Future<void>? abort,
  }) {
    return client.call<T>(
      method,
      params: params,
      decode: decode,
      timeout: timeout,
      generation: generation,
      abort: abort,
    );
  }

  Future<void> _command(String method, {Object? params, Duration? timeout}) =>
      _call<void>(method, (_) {}, params: params, timeout: timeout);

  Future<T?> _find<T>(
    String method,
    Decoder<T> decode, {
    Object? params,
  }) async {
    try {
      return await _call<T>(method, decode, params: params);
    } on CoreMethodException catch (error) {
      if (error.code == 'not_found') {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> init({required String home, int? sdkInt}) {
    return _command('core.init', params: {'home': home, 'sdkInt': ?sdkInt});
  }

  @override
  Future<void> releaseMemory() => _command('core.releaseMemory');

  @override
  Future<CoreStats> stats({StatsView? view}) => _call(
    'core.stats',
    (r) => CoreStats.fromJson(_object(r)),
    params: view == null ? null : {'view': view.name},
  );

  @override
  Future<CapabilitiesInfo> capabilities() =>
      _call('core.capabilities', (r) => CapabilitiesInfo.fromJson(_object(r)));

  @override
  Future<List<WarningInfo>> lastWarnings() =>
      _call('core.lastWarnings', (r) => warningsOf(_object(r)));

  @override
  Future<void> debugCrash() => _command('debug.crash');

  @override
  Future<EngineStatus> engineStatus() async {
    await client.ready();
    return client.snapshot(
      'engine.state',
      decode: (r) => EngineStatus.fromJson(_object(r)),
    );
  }

  @override
  Stream<EngineStatus> watchEngineStatus() {
    return client
        .watch<EngineStatus, EngineStatus>(
          'engine.state',
          decodeSnapshot: (r) => EngineStatus.fromJson(_object(r)),
          decodeEvent: EngineStatus.fromJson,
        )
        .expand((frame) => [?frame.snapshot, ...frame.events]);
  }

  @override
  Future<MeshStatus> tailnetStatus() => _call(
    'mesh.status',
    (r) => MeshStatus.fromJson(_object(r)),
    params: _tailnet,
  );

  @override
  Stream<MeshStatus> watchTailnet() {
    return client
        .watch<MeshStatus, MeshStatus>(
          'mesh.watch',
          params: _tailnet,
          decodeSnapshot: (r) => MeshStatus.fromJson(_object(r)),
          decodeEvent: MeshStatus.fromJson,
        )
        .expand((frame) => [?frame.snapshot, ...frame.events]);
  }

  @override
  Future<void> setExitNode(String exitNode) =>
      _command('mesh.setExitNode', params: {..._tailnet, 'exitNode': exitNode});

  @override
  Future<void> logoutTailnet() => _command('mesh.logout', params: _tailnet);

  @override
  Future<void> loginTailnet() => _command('mesh.login', params: _tailnet);

  @override
  Future<MeshPingResult> pingPeer(String addr, {required Duration timeout}) =>
      _call(
        'mesh.ping',
        (r) => MeshPingResult.fromJson(_object(r)),
        params: {
          ..._tailnet,
          'addr': addr,
          'timeoutMs': timeout.inMilliseconds,
        },
      );

  @override
  Future<void> startEngine() => _command('engine.start');

  @override
  Future<void> stopEngine() => _command('engine.stop');

  @override
  Future<List<WarningInfo>> applyConfig({
    String? profilePath,
    JsonMap? overlay,
    Map<String, String> selection = const {},
    required CoreOptionsArg options,
    JsonMap? host,
    int? generation,
  }) {
    return _call(
      'config.apply',
      (r) => warningsOf(_object(r)),
      generation: generation,
      params: {
        if (profilePath != null) 'profile': _profile(profilePath),
        'overlay': ?overlay,
        'selection': selection,
        'options': options.toJson(),
        'host': ?host,
      },
    );
  }

  @override
  Future<int> patchConfig(ConfigPatch patch, {int? generation}) => _call(
    'config.patch',
    (r) => _object(r)['seq'] as int,
    params: patch.toJson(),
    generation: generation,
  );

  @override
  Future<GeneralStateDto> general() =>
      _call('config.general', (r) => GeneralStateDto.fromJson(_object(r)));

  @override
  Future<List<IssueInfo>> validateConfig(String profilePath) => _call(
    'config.validate',
    (r) => issuesOf(_object(r)),
    params: {'profile': _profile(profilePath)},
  );

  @override
  Future<TextOutput> decryptConfig(
    String profilePath,
    String key, {
    String? outputFile,
  }) => _call(
    'config.decrypt',
    (r) => TextOutput.fromJson(_object(r)),
    params: {
      'profile': _profile(profilePath),
      'key': key,
      ..._output(outputFile),
    },
  );

  @override
  Future<ConfigReadOutput> readConfig(
    String profilePath, {
    String? outputFile,
  }) => _call(
    'config.read',
    (r) => ConfigReadOutput.fromJson(_object(r)),
    params: {'profile': _profile(profilePath), ..._output(outputFile)},
  );

  @override
  Future<ProfileInspect> inspectProfile(String profilePath) => _call(
    'profile.inspect',
    (r) => ProfileInspect.fromJson(_object(r)),
    params: {'profile': _profile(profilePath)},
  );

  @override
  Future<ProfileOutbounds> profileOutbounds(String profilePath) => _call(
    'profile.outbounds',
    (r) => ProfileOutbounds.fromJson(_object(r)),
    params: {'profile': _profile(profilePath)},
  );

  @override
  Future<TextOutput> buildProfile(
    String profilePath,
    JsonMap overlay, {
    String? outputFile,
  }) => _call(
    'profile.build',
    (r) => TextOutput.fromJson(_object(r)),
    params: {
      'profile': _profile(profilePath),
      'overlay': overlay,
      ..._output(outputFile),
    },
  );

  @override
  Future<void> clearEffect(int profileId) =>
      _command('profile.clearEffect', params: {'profileId': profileId});

  @override
  Stream<ProxyUpdate> watchProxies() {
    return client
        .watchEncoded<ProxyDelta>(
          'proxy.watch',
          decodeEvent: ProxyDelta.fromJson,
        )
        .expand(
          (frame) => [
            if (frame.snapshot case final snapshot?)
              _EncodedProxiesReset(snapshot),
            for (final delta in frame.events) ProxiesChanged(delta),
          ],
        );
  }

  @override
  Future<SelectResult> selectProxy(String group, String proxy) => _call(
    'proxy.select',
    (r) => (
      changed: _object(r)['changed'] as bool,
      seq: _object(r)['seq'] as int? ?? 0,
    ),
    params: {'group': group, 'proxy': proxy},
  );

  @override
  Future<JsonMap?> proxyDefinition(String name) => _find(
    'proxy.definition',
    (r) => _object(_object(r)['proxy']),
    params: {'name': name},
  );

  @override
  Future<DelayResult> testDelay(
    String proxy, {
    String? url,
    int? timeout,
    Future<void>? abort,
  }) => _call(
    'delay.test',
    (r) => DelayResult.fromJson(_object(r)),
    params: {'proxy': proxy, 'url': ?url, 'timeout': ?timeout},
    timeout: delayTestGuardDuration,
    abort: abort,
  );

  @override
  Future<Map<int, String>> validateProxies(List<JsonMap> proxies) => _call(
    'validate.proxies',
    (r) => indexedIssuesOf(_object(r)),
    params: {'proxies': proxies},
  );

  @override
  Future<Map<int, String>> validateFilters(List<String> filters) => _call(
    'validate.filters',
    (r) => indexedIssuesOf(_object(r)),
    params: {'filters': filters},
  );

  @override
  Future<List<JsonMap>> convertSubscription(String profilePath) => _call(
    'convert.subscription',
    (r) => [for (final item in _object(r)['proxies'] as List) _object(item)],
    params: {'profile': _profile(profilePath)},
  );

  @override
  Future<List<String>> encodeLinks(List<JsonMap> proxies) => _call(
    'convert.encodeLinks',
    (r) => [for (final item in _object(r)['links'] as List) item as String],
    params: {'proxies': proxies},
  );

  @override
  Future<List<List<JsonMap>>> decodeLinks(List<String> lines) => _call(
    'convert.decodeLinks',
    (r) => [
      for (final line in _object(r)['results'] as List)
        [for (final proxy in line as List) _object(proxy)],
    ],
    params: {'lines': lines},
  );

  @override
  Future<List<ProviderInfo>> providers() => _call(
    'provider.list',
    (r) => [
      for (final item in _object(r)['providers'] as List)
        ProviderInfo.fromJson(_object(item)),
    ],
  );

  @override
  Future<ProviderInfo?> provider(String name) => _find(
    'provider.get',
    (r) => ProviderInfo.fromJson(_object(r)),
    params: {'name': name},
  );

  @override
  Future<void> updateProvider(String name) =>
      _command('provider.update', params: {'name': name});

  @override
  Future<void> sideLoadProvider(String name, String data) =>
      _command('provider.sideLoad', params: {'name': name, 'data': data});

  @override
  Future<TextOutput> dumpRuleSet(String profilePath, {String? outputFile}) =>
      _call(
        'ruleSet.dump',
        (r) => TextOutput.fromJson(_object(r)),
        params: {'profile': _profile(profilePath), ..._output(outputFile)},
      );

  @override
  Future<Object?> ruleList() => _call('rule.list', (r) => _object(r));

  @override
  Future<RuleSetInfoDto> inspectRuleSet(String name, {String? url}) => _call(
    'ruleSet.inspect',
    (r) => RuleSetInfoDto.fromJson(_object(r)),
    params: {'name': name, 'url': ?url},
  );

  @override
  Future<void> updateGeo(String kind) =>
      _command('geo.update', params: {'type': kind});

  @override
  Stream<TrafficSample> watchTraffic({
    int? intervalMs,
    bool onlyProxy = false,
    bool changesOnly = false,
  }) {
    return client
        .watch<TrafficSample, TrafficSample>(
          'traffic.watch',
          params: {
            'intervalMs': ?intervalMs,
            'onlyProxy': onlyProxy,
            if (changesOnly) 'changesOnly': true,
          },
          decodeSnapshot: (r) => TrafficSample.fromJson(_object(r)),
          decodeEvent: TrafficSample.fromJson,
          maxBatchMs: 0,
        )
        .expand((frame) => [?frame.snapshot, ...frame.events]);
  }

  @override
  Future<void> resetTraffic() => _command('traffic.reset');

  @override
  int? get readySession => client.readyGeneration;

  @override
  Future<UsageBatch> takeUsage() => client.callReady(
    'usage.take',
    decode: (r) => UsageBatch.fromJson(_object(r)),
  );

  @override
  Future<void> ackUsage(int id) => _command('usage.ack', params: {'id': id});

  @override
  Future<void> stopUsage() => _command('usage.stop');

  @override
  Stream<ConnectionUpdate> watchConnections({
    int? maxBatchMs,
    bool counters = true,
  }) {
    return client
        .watch<ConnectionSnapshot, ConnectionDelta>(
          'connection.watch',
          params: {if (!counters) 'counters': false},
          decodeSnapshot: (r) => ConnectionSnapshot.fromJson(_object(r)),
          decodeEvent: ConnectionDelta.fromJson,
          maxBatchMs: maxBatchMs,
        )
        .expand(
          (frame) => [
            if (frame.snapshot case final snapshot?) ConnectionsReset(snapshot),
            for (final delta in frame.events) ConnectionsChanged(delta),
          ],
        );
  }

  @override
  Future<void> closeConnections({List<int>? ids}) => _command(
    'connection.close',
    params: ids == null ? {'all': true} : {'ids': ids},
  );

  @override
  Future<void> resetNetwork() => _command('network.reset');

  @override
  Future<void> updateNetwork({
    List<String>? dnsServers,
    bool interfaceChanged = false,
  }) => _command(
    'network.update',
    params: {'dnsServers': ?dnsServers, 'interfaceChanged': interfaceChanged},
  );

  @override
  Future<void> clearDnsCache() => _command('dns.clearCache');

  @override
  Stream<List<LogEntry>> watchLogs({LogLevel level = LogLevel.debug}) {
    return client
        .watch<Object?, LogEntry>(
          'log.watch',
          params: {'level': level.name},
          decodeEvent: LogEntry.fromJson,
        )
        .map((frame) => frame.events)
        .where((events) => events.isNotEmpty);
  }

  @override
  Stream<({List<DnsEntry> entries, int dropped})> watchDns() {
    return client
        .watch<Object?, DnsEntry>('dns.watch', decodeEvent: DnsEntry.fromJson)
        .where((frame) => frame.events.isNotEmpty || frame.dropped > 0)
        .map((frame) => (entries: frame.events, dropped: frame.dropped));
  }

  @override
  Stream<RouteStampDto> watchRoute() {
    return client
        .watch<RouteStampDto, RouteStampDto>(
          'route.watch',
          decodeSnapshot: (r) => RouteStampDto.fromJson(_object(r)),
          decodeEvent: RouteStampDto.fromJson,
        )
        .expand((frame) => [?frame.snapshot, ...frame.events]);
  }

  @override
  Stream<List<CoreEventDto>> watchEvents({
    bool delays = false,
    bool state = false,
  }) {
    return client
        .watch<Object?, CoreEventDto>(
          'events.watch',
          params: {'delays': delays, 'state': state},
          decodeEvent: CoreEventDto.fromJson,
        )
        .map(
          (frame) => [
            if (frame.resynced) const EventsResynced(),
            ...frame.events,
          ],
        )
        .where((events) => events.isNotEmpty);
  }

  @override
  Future<OutboundIp> outboundIp(
    String proxy,
    List<String> urls, {
    required int timeout,
    Duration? guard,
  }) => _call(
    'probe.outboundIp',
    (r) => OutboundIp.fromJson(_object(r)),
    params: {'proxy': proxy, 'urls': urls, 'timeout': timeout},
    timeout: guard,
  );

  @override
  Future<List<ServiceItem>> checkServices(
    String proxy,
    List<String> names, {
    required int timeout,
    Duration? guard,
  }) => _call(
    'probe.services',
    (r) => [
      for (final item in _object(r)['items'] as List)
        ServiceItem.fromJson(_object(item)),
    ],
    params: {'proxy': proxy, 'names': names, 'timeout': timeout},
    timeout: guard,
  );

  @override
  Future<JsonMap?> mitmCertificate() => _call(
    'mitm.certificate',
    (r) => _object(r)['certificate'] == null
        ? null
        : _object(_object(r)['certificate']),
  );

  @override
  Future<JsonMap> generateMitmCertificate() => _call(
    'mitm.generateCertificate',
    (r) => _object(_object(r)['certificate']),
  );

  @override
  Future<JsonMap> validateMitm(JsonMap config) =>
      _call('mitm.validate', (r) => _object(r), params: {'config': config});

  @override
  Future<String> issueMitmCertificate(String host) => _call(
    'mitm.issueCertificate',
    (r) => _object(r)['pem'] as String,
    params: {'host': host},
  );

  @override
  Future<Object?> runMitmScript(String name, {Duration? guard}) => _call(
    'mitm.runScript',
    _resultOrNull,
    params: {'name': name},
    timeout: guard,
  );

  @override
  Future<Object?> mitmExchanges(int connectionId) => _call(
    'mitm.exchanges',
    _resultOrNull,
    params: {'connection': connectionId},
  );

  @override
  Future<MitmQueryAnswer> mitmQuery({
    MitmFilter filter = const MitmFilter(),
    int? before,
    int? limit,
    int? since,
    bool facets = false,
    int? rateFrom,
  }) => _call(
    'mitm.query',
    (r) => MitmQueryAnswer.fromJson(_object(r)),
    params: {
      'filter': filter.toJson(),
      'before': ?before,
      'limit': ?limit,
      'since': ?since,
      if (facets) 'facets': true,
      'rateFrom': ?rateFrom,
    },
  );

  @override
  Future<Object?> mitmExchange(int id) =>
      _find<Object?>('mitm.exchange', _resultOrNull, params: {'id': id});

  @override
  Future<Object?> mitmBody(int id, {required bool response}) => _find<Object?>(
    'mitm.body',
    _resultOrNull,
    params: {'id': id, 'response': response},
  );

  @override
  Future<T> readMitmModule<T>(
    String text, {
    Map<String, String> arguments = const {},
    Map<String, String> attachments = const {},
    String language = '',
    required T Function(JsonMap answer) read,
  }) async {
    final mapped = await _call(
      'mitm.readModule',
      _carrying(read),
      params: {
        'text': text,
        'arguments': arguments,
        'attachments': attachments,
        'language': language,
      },
    );
    if (mapped.error case final error?) {
      return Future.error(error, mapped.stack);
    }
    return mapped.value as T;
  }

  /// Made outside an async body, whose frame the closure would carry; the
  /// stack goes back as text, which any isolate can send.
  static ({T? value, Object? error, StackTrace? stack}) Function(Object? result)
  _carrying<T>(T Function(JsonMap answer) read) => (result) {
    final answer = _object(result);
    try {
      return (value: read(answer), error: null, stack: null);
    } catch (error, stack) {
      return (
        value: null,
        error: error,
        stack: StackTrace.fromString('$stack'),
      );
    }
  };

  @override
  Future<JsonMap> mitmModuleStatus() =>
      _call('mitm.moduleStatus', (r) => _object(r));

  @override
  Future<void> fetchMitmModule({String? name}) =>
      _call('mitm.fetchModule', (_) {}, params: {'name': ?name});

  @override
  Future<({Uint8List body, Map<String, List<String>> headers})>
  downloadProfileDirect({
    required String url,
    Map<String, String> headers = const {},
    bool skipCertVerify = false,
    Duration? timeout,
  }) => _call(
    'profile.downloadDirect',
    (r) {
      final obj = _object(r);
      final rawHeaders = obj['headers'] as Map? ?? const {};
      final parsedHeaders = <String, List<String>>{
        for (final entry in rawHeaders.entries)
          entry.key.toString(): [
            for (final v in (entry.value as List? ?? const [])) v.toString(),
          ],
      };
      final bodyStr = obj['body'] as String? ?? '';
      return (
        body: bodyStr.isEmpty ? Uint8List(0) : base64Decode(bodyStr),
        headers: parsedHeaders,
      );
    },
    params: {
      'url': url,
      'headers': headers,
      'skipCertVerify': skipCertVerify,
      if (timeout != null) 'timeoutMs': timeout.inMilliseconds,
    },
    timeout: timeout == null ? null : timeout + const Duration(seconds: 5),
  );
}

Object? _resultOrNull(Object? result) => _object(result)['result'];

final class _EncodedProxiesReset extends ProxiesReset {
  final EncodedSnapshot _snapshot;

  _EncodedProxiesReset(this._snapshot);

  @override
  late final ProxyGroupsDto groups = ProxyGroupsDto.fromJson(
    _object(_snapshot.decode()),
  );
}
