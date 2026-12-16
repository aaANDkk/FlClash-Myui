part of '../action.dart';

/// What a reader outside the run intent may know of it. [request] and
/// [confirmedStart] only tell two moments apart.
typedef _RunMark = ({
  Object? request,
  DateTime? confirmedStart,
  bool settled,
  bool idle,
});

/// How one platform carries the run intent to its Core.
abstract class _RunDispatch {
  _RunDispatch(this._setup, this._ref);

  final SetupAction _setup;
  final Ref _ref;

  /// Whether a Core restart ends the run, leaving the fresh Core to be told of it.
  bool get endsWithCore;

  /// The command that asks, if the platform numbers them, and since when the
  /// run to keep has run, in milliseconds: 0 for one yet to start, null for none.
  (int?, Future<int?>) restore(bool autoRun);

  void claim(_RunRequest run);

  /// Null where the platform offers no start of its own.
  ServiceClaim? take();

  /// Null when the platform holds no claim for [run] to take back.
  Future<bool>? rollback(_RunRequest run);

  Future<void> send(
    _RunRequest run, {
    bool policy = false,
    bool preload = false,
  });
}

final class _DesktopRun extends _RunDispatch {
  _DesktopRun(super._setup, super._ref);

  @override
  bool get endsWithCore => true;

  @override
  (int?, Future<int?>) restore(bool autoRun) =>
      (null, _setup.restoreService(autoRun));

  @override
  void claim(_RunRequest run) {}

  @override
  ServiceClaim? take() => null;

  @override
  Future<bool>? rollback(_RunRequest run) => null;

  @override
  Future<void> send(
    _RunRequest run, {
    bool policy = false,
    bool preload = false,
  }) async {
    if (!_setup._isCurrent(run) || _ref.read(safeModeProvider)) return;
    final suspended = _ref.read(suspendProvider);
    bool wanted() =>
        _setup._isCurrent(run) &&
        (!run.running || _ref.read(suspendProvider) == suspended);
    if (run.running && suspended && !policy) return;
    Future<void> deliver() => _setup._listenerScheduler.run(() async {
      if (!wanted()) return;
      final listen = run.running && !suspended;
      await _setup.setListening(listen);
      if (listen) {
        run.phase = _DispatchPhase.sent;
      } else if (!run.running) {
        run.phase = _DispatchPhase.stopped;
      }
      _setup._confirm(listen ? clock.now() : null, show: wanted());
    });
    if (policy || preload) return deliver();
    return _setup._acrossRestart(deliver);
  }
}

final class _AndroidRun extends _RunDispatch {
  _AndroidRun(super._setup, super._ref, this._service);

  final Service _service;
  StreamSubscription<ServiceObservation>? _subscription;
  int? _lastFailure;

  void observe() {
    if (_subscription != null) return;
    Timer? reconnect;
    Future<void> listen() async {
      if (_subscription case final previous?) await previous.cancel();
      reconnect = null;
      if (!_ref.mounted) return;
      _subscription = _service.observe().listen(
        (value) {
          if (reconnect == null) _acceptObservation(value);
        },
        onError: (Object error) => _service.onUncertainDelivery?.call(),
        onDone: () => _service.onUncertainDelivery?.call(),
        cancelOnError: true,
      );
    }

    _service.onUncertainDelivery = () {
      if (!_ref.mounted) return;
      reconnect ??= Timer(const Duration(milliseconds: 250), listen);
      _ref.read(androidServiceViewProvider.notifier).display(null);
    };
    _ref.onDispose(() {
      _service.onUncertainDelivery = null;
      reconnect?.cancel();
      unawaited(_subscription?.cancel());
    });
    unawaited(listen());
  }

  void _acceptObservation(ServiceObservation next) {
    if (!_ref.mounted) return;
    final previous = _ref.read(androidServiceViewProvider).last;
    if (next.seq <= (previous?.seq ?? -1) || next.seen < _service.minimumSeen) {
      return;
    }
    _ref.read(androidServiceViewProvider.notifier).display(next);
    if (previous?.run != next.run) {
      _setup._clock.restoreStartTime(next.actual?.startedAt);
      _setup._clock.setRunning(next.run != null);
    }
    if (!next.wanted && previous?.wanted == true) {
      debouncer.cancel(FunctionTag.applyProfile);
      _setup._pendingForceApply = false;
    }
    final failed = next.failedOperation;
    if (next.failure != null && failed != null) {
      unawaited(
        _setup._listenerScheduler.run(() async {
          if (!_ref.mounted ||
              _lastFailure == next.intent ||
              next.seen < _service.minimumSeen ||
              _ref.read(androidServiceViewProvider).last?.intent !=
                  next.intent ||
              _setup._operationOwner(failed, next.failedControl) == null) {
            return;
          }
          _lastFailure = next.intent;
          dialogs.showBanner(next.failure!.label, level: BannerLevel.error);
        }),
      );
    }
  }

  @override
  bool get endsWithCore => false;

  @override
  (int?, Future<int?>) restore(bool autoRun) =>
      _service.restore(autoRun: autoRun);

  @override
  void claim(_RunRequest run) {
    final (revision, taken) = _service.claimStart();
    unawaited(globalState.safeRun(() => taken));
    run.revision = revision;
  }

  @override
  ServiceClaim? take() => _service.take();

  @override
  Future<bool>? rollback(_RunRequest run) => switch (run.revision) {
    final revision? => _service.rollback(revision).$2,
    null => null,
  };

  bool canRestart(_RunRequest run, _VpnRestart restart) {
    final view = _ref.read(androidServiceViewProvider);
    final observed = view.last;
    return view.known &&
        observed != null &&
        observed.settled &&
        observed.seen >= _service.minimumSeen &&
        observed.wanted &&
        !observed.paused &&
        observed.owner == run.revision &&
        observed.run == restart.target.id &&
        _service.frames.generation == restart.session &&
        _ref.read(coreStatusProvider) == CoreStatus.connected &&
        !_ref.read(suspendProvider);
  }

  @override
  Future<void> send(
    _RunRequest run, {
    bool policy = false,
    bool preload = false,
  }) async {
    if (!_setup._isCurrent(run)) return;
    if (!run.running) {
      if (!policy && !preload && run.revision == null) await _service.stop().$2;
      return;
    }
    if (_ref.read(suspendProvider) || policy || preload) {
      final accepted = await _setup._listenerScheduler.run(() async {
        final suspended = _ref.read(suspendProvider);
        if (!_setup._isCurrent(run) ||
            !run.running ||
            _setup._observedStop(run) ||
            !suspended && _setup._preparing != null) {
          return false;
        }
        if (suspended && run.phase == _DispatchPhase.paused) return false;
        if (!suspended &&
            (run.phase == _DispatchPhase.start || run.phase is _VpnRestart)) {
          return !policy;
        }
        if (!suspended && policy && run.phase == _DispatchPhase.sent) {
          return false;
        }
        final (revision, taken) = suspended
            ? _service.pause(run.revision!)
            : _service.resume(run.revision!);
        if (!await taken) return false;
        if (!_setup._isCurrent(run) || !run.running) {
          if (!suspended) {
            unawaited(globalState.safeRun(() => _service.cancel(revision)));
          }
          return false;
        }
        run.revision = revision;
        run.phase = suspended ? _DispatchPhase.paused : _DispatchPhase.start;
        return !suspended;
      });
      if (!accepted) return;
    }
    final revision = run.revision!;
    final phase = run.phase;
    final restart = phase is _VpnRestart ? phase : null;
    bool current() =>
        _setup._isCurrent(run) && run.revision == revision && run.running;
    try {
      final SharedState state;
      try {
        await _ref.read(vpnOptionsProvider.future);
        if (!current() || _setup._observedStop(run)) return;
        state = _ref.read(sharedStateProvider);
        final refused = await _service.syncState(state);
        if (refused.isNotEmpty) throw StateError(refused);
      } catch (_) {
        if (run.revision != revision) return;
        if (current() && restart == null && !_setup._observedStop(run)) {
          await _service.cancel(revision);
        }
        rethrow;
      }
      if (!current() ||
          _setup._preparing?.target == run ||
          _setup._observedStop(run)) {
        return;
      }
      if (_ref.read(suspendProvider)) return await send(run);
      if (restart != null) {
        final reply = await _setup._listenerScheduler.run(() async {
          if (!current() || run.phase != restart) return null;
          run.phase = _DispatchPhase.sent;
          final options = restart.target.options;
          final requested = _ref.read(vpnOptionsProvider);
          final observed = _ref.read(androidServiceViewProvider).last;
          if (!canRestart(run, restart) ||
              requested.isLoading ||
              options != state.vpnOptions?.effective ||
              options != requested.value?.effective ||
              options == observed?.actual?.options.effective) {
            return null;
          }
          return _service.restart(revision, restart.target.id);
        });
        if (reply == null &&
            preload &&
            current() &&
            run.phase == _DispatchPhase.sent) {
          return await send(run, preload: true);
        }
        if (reply != null &&
            await reply.$2 &&
            current() &&
            !run.terminalConsumed) {
          _setup._resetTraffic();
        }
      } else {
        run.phase = _DispatchPhase.sent;
        await _service.start(revision);
      }
    } finally {
      if (restart != null && current() && run.phase == restart) {
        run.phase = _DispatchPhase.sent;
      }
    }
  }
}
