import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/plugins/service.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'api/core_api.dart';
import 'api/core_client.dart';
import 'api/frame_channel.dart';
import 'api/rpc_core_api.dart';
import 'backend.dart';
import 'desktop/model.dart';
import 'error_message.dart';

class CoreLib extends CoreBackend {
  static CoreLib? _instance;

  final Service _service;

  @override
  final CoreApi api;

  final StreamController<String> _crashController =
      StreamController<String>.broadcast();
  late final StreamSubscription<ChannelEvent> _sessionEvents;
  bool _connected = false;
  Future<CoreLifecycleResult>? _closeOperation;
  Future<void> _lastOperation = Future<void>.value();
  int _lifecycleRevision = 0;

  bool get _closed => _closeOperation != null;

  @visibleForTesting
  CoreLib.scoped(this._service, {CoreApi? api})
    : api = api ?? RpcCoreApi(CoreClient(_service.frames)) {
    _watchSession();
  }

  @override
  Stream<String> get crashes => _crashController.stream;

  void _watchSession() {
    _sessionEvents = _service.frames.events.listen((event) {
      if (event is ChannelDisconnected && _connected && !_closed) {
        _crashController.add(
          coreSessionLostMessage(event.error, currentAppLocalizations),
        );
      }
    });
  }

  factory CoreLib() => _instance ??= CoreLib.scoped(service!);

  /// Runs one transition at a time, so a close waits for a start in flight to
  /// give back what it had already opened.
  Future<CoreLifecycleResult> _enqueue(
    Future<CoreLifecycleResult> Function(int revision) transition,
  ) {
    final revision = ++_lifecycleRevision;
    final result = _lastOperation.then((_) => transition(revision));
    _lastOperation = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<CoreLifecycleResult> _requestRun(
    Future<CoreLifecycleResult> Function(int revision) transition,
  ) => _closed
      ? Future.error(StateError('Core lifecycle is closed'))
      : _enqueue(transition);

  @override
  Future<CoreLifecycleResult> start() => _requestRun(_start);

  Future<CoreLifecycleResult> _start(int revision) async {
    if (_connected) {
      return CoreLifecycleResult(
        revision: revision,
        outcome: CoreLifecycleOutcome.coalesced,
      );
    }
    if (_closed) {
      return _superseded(revision);
    }
    final initializationError = await _service.init();
    if (initializationError.isNotEmpty) {
      throw StateError(initializationError);
    }
    if (_closed) {
      return _superseded(revision);
    }
    _service.frames.connect();
    _connected = true;
    final String syncError;
    try {
      await globalState.container.read(vpnOptionsProvider.future);
      syncError = await _service.syncState(
        globalState.container.read(sharedStateProvider),
      );
    } catch (_) {
      _disconnect();
      rethrow;
    }
    if (syncError.isNotEmpty) {
      _disconnect();
      throw StateError(syncError);
    }
    if (_closed) {
      return _superseded(revision);
    }
    return CoreLifecycleResult(
      revision: revision,
      outcome: CoreLifecycleOutcome.applied,
    );
  }

  void _disconnect() {
    _connected = false;
    _service.frames.disconnect();
  }

  CoreLifecycleResult _superseded(int revision) => CoreLifecycleResult(
    revision: revision,
    outcome: CoreLifecycleOutcome.superseded,
  );

  @override
  int get lifecycleRevision => _lifecycleRevision;

  @override
  Future<CoreLifecycleResult> restart() => _requestRun((revision) async {
    await _stop(revision);
    return _start(revision);
  });

  Future<CoreLifecycleResult> _stop(int revision) async {
    if (!_connected) {
      return CoreLifecycleResult(
        revision: revision,
        outcome: CoreLifecycleOutcome.coalesced,
      );
    }
    _disconnect();
    return CoreLifecycleResult(
      revision: revision,
      outcome: CoreLifecycleOutcome.applied,
    );
  }

  @override
  Future<CoreLifecycleResult> close() {
    return _closeOperation ??= _close();
  }

  Future<CoreLifecycleResult> _close() async {
    try {
      return await _enqueue(_stop);
    } finally {
      await _sessionEvents.cancel();
      await _crashController.close();
    }
  }

  Service get androidService => _service;
}

CoreLib? get coreLib => system.isAndroid ? CoreLib() : null;
