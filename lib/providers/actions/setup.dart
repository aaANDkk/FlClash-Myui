part of '../action.dart';

@Riverpod(keepAlive: true)
class SetupAction extends _$SetupAction
    with _SetupTunAuthorization, _SetupRestart, _SetupTailnet {
  @override
  CoreController get _core => ref.read(coreHandlerProvider);

  late final _profileBuilder = _SetupProfileBuilder(() => ref, () => _core);
  @override
  late final _applier = _SetupConfigApplier(
    ref: () => ref,
    core: () => _core,
    admit: _admit,
    admitsTun: _admitsTun,
    buildProfile: getProfile,
    recoverMissing: recoverMissingProfile,
  );
  @override
  final _setupScheduler = SerialTaskScheduler();
  final _listenerScheduler = SerialTaskScheduler();
  _RunRequest? _latestRunRequest;
  _RunRequest? _restoring;

  void observeService() {
    if (_dispatch case final _AndroidRun android) android.observe();
  }

  _RunRequest? _operationOwner(int operation, int? control) {
    final revision = control ?? operation;
    if (_restoring?.revision == revision) return _restoring;
    return _latestRunRequest?.revision == revision ? _latestRunRequest : null;
  }

  DateTime? _confirmedStart;
  _Preparation? _preparing;
  Future<void>? _initialRun;
  var _resumeOnRestart = false;
  var _pendingForceApply = false;
  var _switchDebouncePending = false;

  @override
  void build() {
    ref.onDispose(() => debouncer.cancel(FunctionTag.switchProfile));
  }

  /// Short debounce that coalesces rapid profile taps before pushing to Core,
  /// flushed immediately when navigating away or starting the VPN.
  @protected
  Duration get switchProfileDebounceDuration =>
      const Duration(milliseconds: 250);

  void switchProfileDebounce() {
    if (!ref.read(initProvider)) return;
    _switchDebouncePending = true;
    debouncer.cancel(FunctionTag.applyProfile);
    _pendingForceApply = false;
    ref.read(proxiesActionProvider.notifier).cancelDelayTests();
    debouncer.call(FunctionTag.switchProfile, () {
      _switchDebouncePending = false;
      unawaited(fullSetup());
    }, duration: switchProfileDebounceDuration);
  }

  /// Immediately runs a pending profile switch when the user navigates away
  /// from the profiles list or starts the VPN before the debounce fires.
  void flushPendingProfileSwitch() {
    if (!_switchDebouncePending) return;
    _switchDebouncePending = false;
    debouncer.cancel(FunctionTag.switchProfile);
    if (!ref.read(initProvider)) return;
    unawaited(fullSetup());
  }

  Future<bool> fullSetup() async {
    _switchDebouncePending = false;
    debouncer.cancel(FunctionTag.switchProfile);
    ref.read(proxiesActionProvider.notifier).cancelDelayTests();
    ref.read(delayDataSourceProvider.notifier).value = {};
    final setupResult = applyProfile(force: true);
    ref.read(logsProvider.notifier).value = FixedList(maxLogsLength);
    ref.read(requestsProvider.notifier).value = ConnectionLog(
      maxRequestsLength,
    );
    ref.read(dnsQueriesProvider.notifier).value = FixedList(
      maxDnsQueriesLength,
    );
    ref.read(dnsQueryCountProvider.notifier).value = 0;
    ref.read(requestCountProvider.notifier).value = 0;
    try {
      return await setupResult;
    } catch (e, s) {
      commonPrint.log('fullSetup ===> ${compactError(e)}, $s');
      return false;
    }
  }

  RunClock get _clock => ref.read(runClockProvider.notifier);

  void _setLocalRunning(bool running) {
    if (!running) {
      debouncer.cancel(FunctionTag.applyProfile);
      _pendingForceApply = false;
    }
    _clock.setRunning(running);
  }

  late final _RunDispatch _dispatch = switch (ref.read(safeModeProvider)
      ? null
      : _core.androidService) {
    final service? => _AndroidRun(this, ref, service),
    null => _DesktopRun(this, ref),
  };

  /// With no service to have kept a run, only auto-run asks for one.
  @protected
  Future<int?> restoreService(bool autoRun) => Future.value(autoRun ? 0 : null);

  @protected
  Future<void> setListening(bool on) =>
      on ? _core.api.startEngine() : _core.api.stopEngine();

  @override
  _RunMark get _runMark {
    final request = _latestRunRequest;
    if (_dispatch case _AndroidRun(:final _service)) {
      final view = ref.read(androidServiceViewProvider);
      final value = view.last;
      final ready =
          view.known &&
          value != null &&
          value.seen >= _service.minimumSeen &&
          request?.phase != _DispatchPhase.stop &&
          value.settled;
      return (
        request: (
          value?.intent,
          value?.run,
          _service.frames.generation,
          ref.read(coreStatusProvider),
          _service.minimumSeen,
          view.known,
        ),
        confirmedStart: value?.actual?.startedAt,
        settled: ready,
        idle: ready && !value.wanted,
      );
    }
    final start = _confirmedStart;
    final stopped = request == null || request.phase == _DispatchPhase.stopped;
    return (
      request: request,
      confirmedStart: start,
      settled: request != null && request.running
          ? request.phase == _DispatchPhase.sent && start != null
          : stopped,
      idle: !wantsRunning && start == null && stopped,
    );
  }

  Future<void> initStatus() async {
    observeService();
    if (_initialRun == null) await _restoreStatus();
    if (_initialRun == null) {
      await globalState.safeRun(() => applyProfile(force: true));
    }
    Future<void>? joined;
    while (!identical(joined, _initialRun)) {
      joined = _initialRun;
      await joined;
    }
  }

  Future<void> _restoreStatus() async {
    final previous = _latestRunRequest;
    final (revision, snapshot) = _dispatch.restore(
      ref.read(appSettingProvider).autoRun,
    );
    final original = _RunRequest(revision: revision);
    if (revision != null) _restoring = original;
    final int? time;
    try {
      time = await snapshot;
    } catch (_) {
      if (_restoring == original) _restoring = null;
      rethrow;
    }
    final accepted = await _listenerScheduler.run(() async {
      if (_restoring == original) _restoring = null;
      if (_latestRunRequest != previous ||
          _initialRun != null ||
          time == null ||
          _observedStop(original)) {
        return null;
      }
      _beginRun(original);
      final task = _prepare(original);
      if (time > 0 && _dispatch.endsWithCore) {
        _confirmedStart = DateTime.fromMillisecondsSinceEpoch(time);
        _showConfirmed();
      }
      return (task, time > 0 ? original : null);
    });
    if (accepted case (final task, final resume)) {
      await _initialize(task, resume: resume);
    }
  }

  bool get wantsRunning => ref.read(isStartProvider) || _resumeOnRestart;

  /// The lost session gets no stop; work begun for the old run stops counting.
  void onCoreLost() {
    if (!_dispatch.endsWithCore || !_clock.running) return;
    _resumeOnRestart = true;
    final lost = _latestRunRequest;
    _latestRunRequest = _RunRequest(phase: _DispatchPhase.sent);
    if (_preparing?.target == lost) _preparing?.target = _latestRunRequest;
    _confirmedStart = null;
    _setLocalRunning(false);
  }

  void resumeOnRestart() {
    if (_dispatch.endsWithCore) {
      _resumeOnRestart = true;
    } else {
      final run = _beginRun(_RunRequest());
      if (_preparing case final task?) task.target = run;
    }
  }

  Future<bool> takeServiceStart() => _listenerScheduler.run(() async {
    if (!ref.read(initProvider) && _preparing == null) return false;
    final previous = _latestRunRequest;
    final take = _dispatch.take();
    if (take == null || !await take.$2) return false;
    final accepted = _RunRequest(revision: take.$1);
    if (_latestRunRequest == previous) {
      if (_observedStop(accepted)) {
        accepted.phase = _DispatchPhase.stopped;
        _latestRunRequest = accepted;
        return true;
      }
      unawaited(globalState.safeRun(() => _run(accepted)));
    } else {
      if (_dispatch case _AndroidRun(:final _service)) {
        unawaited(globalState.safeRun(() => _service.cancel(take.$1)));
      }
      return false;
    }
    return true;
  });

  Future<bool> setRunning(bool running, {bool initialize = false}) {
    if (running) {
      flushPendingProfileSwitch();
    }
    if (running &&
        !initialize &&
        !ref.read(initProvider) &&
        _preparing == null) {
      return Future.value(true);
    }
    return _run(
      _RunRequest(phase: running ? _DispatchPhase.start : _DispatchPhase.stop),
      initialize: initialize,
    );
  }

  Future<bool> _run(_RunRequest request, {bool initialize = false}) {
    _beginRun(request);
    if (!request.running) return _stop(request);
    if (_preparing case final task?) {
      task.target = request;
      return Future.value(true);
    }
    if (initialize) return _initialize(_prepare(request));
    return _start(request);
  }

  _RunRequest _beginRun(_RunRequest run) {
    if (run.running && run.revision == null) _dispatch.claim(run);
    _restoring = null;
    _latestRunRequest = run;
    _resumeOnRestart = false;
    if (_dispatch.endsWithCore) _setLocalRunning(run.running);
    return run;
  }

  _Preparation _prepare(_RunRequest? run) {
    final task = _preparing = _Preparation(run);
    _initialRun = task.ended.future;
    return task;
  }

  Future<bool> _initialize(_Preparation task, {_RunRequest? resume}) async {
    var applied = false;
    try {
      if (resume != null) {
        final mark = await preferences.getAppliedConfigMark();
        if (_isCurrent(resume)) {
          _applier.recordConfig(switch (mark.md5) {
            final md5? => AppliedRunning(md5),
            null => const AppliedUnknown(),
          });
        }
      }
      applied = await _settleSetup(
        await _initializeStep(
          task,
          force: resume == null || !_isCurrent(resume),
        ),
      );
    } catch (error) {
      _reportStartFailure(task.target, error);
    }
    return _endStart(task, applied);
  }

  Future<SetupResult> _initializeStep(
    _Preparation task, {
    required bool force,
    CoreRestart? restart,
    _RestartStep step = _RestartStep.idle,
  }) => runSetup(
    force: force,
    preloadInvoke: () async {
      final run = await _listenerScheduler.run(() async {
        final handingOff = _preparing == task;
        if (handingOff) _preparing = null;
        if (_dispatch.endsWithCore && step == _RestartStep.fresh) {
          return wantsRunning ? _latestRunRequest : null;
        }
        if (!handingOff) return null;
        final target = task.target;
        if (target == null ||
            !_isCurrent(target) ||
            !target.running ||
            _observedStop(target)) {
          return null;
        }
        // A new preload takes the control number, never the earlier
        // preparation's mutable rollback target.
        if (!_dispatch.endsWithCore && target.phase == _DispatchPhase.sent) {
          final next = _RunRequest(
            phase: target.phase,
            revision: target.revision,
          )..terminalConsumed = target.terminalConsumed;
          task.target = _latestRunRequest = next;
          return next;
        }
        return target;
      });
      if (run != null) await _dispatch.send(run, preload: true);
    },
    restart: restart,
  );

  Future<bool> _start(_RunRequest request) async {
    try {
      await _dispatch.send(request);
    } catch (error) {
      if (!_isCurrent(request) && _isUnanswered(error)) return true;
      _rollbackRunning(request);
      rethrow;
    }
    final applied = await inputsApplied();
    if (_isCurrent(request) && !applied) {
      applyProfileDebounce(force: true, silence: true);
    }
    return true;
  }

  void _reportStartFailure(_RunRequest? request, Object error) {
    if (request != null && _isCurrent(request)) {
      dialogs.showBanner(
        userFacingErrorMessage(error, currentAppLocalizations),
        level: BannerLevel.error,
      );
    }
  }

  @override
  Future<bool> _endStart(_Preparation task, bool applied) async {
    try {
      final rollback = await _listenerScheduler.run(() async {
        if (_preparing == task) _preparing = null;
        final run = task.target;
        if (applied || run == null || !_isCurrent(run) || !run.running) {
          return null;
        }
        final reply = _dispatch.rollback(run);
        if (reply != null) {
          run.phase = _DispatchPhase.stop;
        }
        return reply == null ? null : (reply: reply, run: run);
      });
      final run = task.target;
      if (rollback != null) {
        try {
          if (await rollback.reply && _isCurrent(rollback.run)) {
            _consumeTerminal(rollback.run);
          }
        } finally {
          rollback.run.phase = _DispatchPhase.stopped;
        }
      } else if (!applied &&
          _dispatch.endsWithCore &&
          run != null &&
          _isCurrent(run)) {
        await globalState.safeRun(() => setRunning(false));
      }
    } finally {
      task.ended.complete();
    }
    return applied;
  }

  Future<bool> _stop(_RunRequest request) async {
    (Object, StackTrace)? unanswered;
    try {
      await _dispatch.send(request);
    } catch (error, stackTrace) {
      if (!_isUnanswered(error)) {
        _rollbackRunning(request);
        rethrow;
      }
      unanswered = (error, stackTrace);
    } finally {
      if (!_dispatch.endsWithCore) request.phase = _DispatchPhase.stopped;
    }
    if (!_isCurrent(request)) {
      return true;
    }
    _resetTraffic();
    // A silent Core is gone or hung; running again would proxy traffic to it.
    if (unanswered case (final error, final stackTrace)) {
      if (_dispatch.endsWithCore) _confirm(null);
      Error.throwWithStackTrace(error, stackTrace);
    }
    return true;
  }

  void _resetTraffic() {
    resetCoreTraffic();
    ref.read(trafficsProvider.notifier).clear();
    ref.read(totalTrafficProvider.notifier).value = const Traffic();
  }

  void _confirm(DateTime? start, {bool show = true}) {
    _confirmedStart = start;
    if (start != null && show) _showConfirmed();
  }

  Future<bool> resetTrafficOnServiceStop(int revision, [int? control]) =>
      _listenerScheduler.run(() async {
        final run = _operationOwner(revision, control);
        return run != null && _consumeTerminal(run);
      });

  bool _consumeTerminal(_RunRequest run) {
    if (run.terminalConsumed) return false;
    run.terminalConsumed = true;
    _resetTraffic();
    return true;
  }

  bool _isUnanswered(Object error) => isUnansweredCoreError(error);

  void syncSuspend() {
    debouncer.call(FunctionTag.suspend, () async {
      final latest = _latestRunRequest;
      if (latest == null || !latest.running) return;
      if (_dispatch.endsWithCore
          ? !ref.read(isStartProvider)
          : _observedStop(latest)) {
        return;
      }
      try {
        await _dispatch.send(latest, policy: true);
      } catch (error) {
        if (!_isUnanswered(error)) {
          rethrow;
        }
      }
    });
  }

  bool _observedStop(_RunRequest run) {
    if (run.revision == null) return false;
    final view = ref.read(androidServiceViewProvider);
    final observed = view.last;
    return observed != null &&
        observed.seen >= run.revision! &&
        !observed.wanted;
  }

  Future<void> restartVpn(VpnRestartTarget target) async {
    final dispatch = _dispatch;
    final run = _latestRunRequest;
    if (dispatch is! _AndroidRun || run == null) return;
    final restart = _VpnRestart(target, dispatch._service.frames.generation);
    final control = run.revision;
    final task = _preparing;
    if (task == null) await _initialRun;
    final send = await _listenerScheduler.run(() async {
      if (!_isCurrent(run) ||
          run.revision != control ||
          run.phase != _DispatchPhase.sent ||
          !dispatch.canRestart(run, restart)) {
        return false;
      }
      if (_preparing != task || task != null && task.target != run) {
        return false;
      }
      run.phase = restart;
      return task == null;
    });
    if (send) await dispatch.send(run);
  }

  void _rollbackRunning(_RunRequest request) {
    if (_dispatch.endsWithCore && _isCurrent(request)) {
      _showConfirmed();
    }
  }

  void _showConfirmed() {
    _clock.restoreStartTime(_confirmedStart);
    _setLocalRunning(_confirmedStart != null);
  }

  bool _isCurrent(_RunRequest request) => identical(_latestRunRequest, request);

  Future<void> updateConfigDebounce() async {
    ref.read(coreStateSyncProvider).patchScheduled();
    debouncer.call(FunctionTag.updateConfig, updateConfig);
  }

  @protected
  void resetCoreTraffic() {
    _core.api.resetTraffic();
  }

  /// Queued with applies, so one built before it cannot land after it.
  @visibleForTesting
  Future<void> updateConfig() async {
    await globalState.safeRun(() async {
      await _settleSetup(await _setupScheduler.run(_patchConfig));
    });
  }

  Future<SetupResult> _patchConfig() async {
    final DesktopCoreSession? session;
    switch (await _admit(null)) {
      case _Refused(:final result):
        return result;
      case _Admitted(session: final admitted):
        session = admitted;
    }
    final sync = ref.read(coreStateSyncProvider);
    final token = sync.patchStarted();
    final seq = await _core.updateConfig(
      configPatchOf(
        _applier.effectivePatchConfig(
          ref.read(patchClashConfigProvider),
          session,
        ),
        authentication: ref
            .read(networkSettingProvider)
            .authentication
            .credentials,
        hostCredential: ref.read(hostCredentialProvider),
        options: ref.read(coreOptionsProvider),
      ),
      generation: session?.connectionGeneration,
    );
    sync.patched(token, seq);
    return SetupResult.applied;
  }

  @protected
  Duration get minApplyDebounce => const Duration(seconds: 2);

  /// A push held up by a rule-set download or a Core timeout says little
  /// about the load, yet would hold back every apply after it.
  @protected
  Duration get maxApplyDebounce => const Duration(seconds: 10);

  @override
  void applyProfileDebounce({bool silence = false, bool force = false}) {
    _pendingForceApply |= force;
    debouncer.call(
      FunctionTag.applyProfile,
      (silence) {
        final force = _pendingForceApply;
        _pendingForceApply = false;
        applyProfile(silence: silence, force: force);
      },
      args: [silence],
      duration: Duration(
        microseconds: _applier.lastPushDuration.inMicroseconds.clamp(
          minApplyDebounce.inMicroseconds,
          maxApplyDebounce.inMicroseconds,
        ),
      ),
    );
  }

  void changeMode(Mode mode) {
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    if (mode == Mode.global) {
      ref
          .read(proxiesActionProvider.notifier)
          .updateCurrentGroupName(GroupName.GLOBAL.name);
    }
  }

  /// For leaving an editor: a profile whose inputs match the config the Core
  /// already runs is not rebuilt, which on a large profile takes a while.
  void autoApplyProfile() {
    runAfterFrame(() async {
      if (!await inputsApplied()) {
        await applyProfile();
      }
    });
  }

  void applyIfGlobalRulesUsed() {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || profile.type == ProfileType.custom) {
      return;
    }
    applyProfileDebounce(silence: true);
  }

  /// Whether the Core runs what the current profile and settings make now.
  Future<bool> inputsApplied() => _applier.inputsApplied();

  Future<void> loadConfigWarnings() => _applier.loadConfigWarnings();

  // False means building the profile, the config write, or the Core setup
  // step failed; a profile that fails to build is still pushed to the Core
  // as the empty config so it never keeps serving the previous one.
  // authorizeCore failures still throw.
  Future<bool> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    return _settleSetup(
      await runSetup(
        force: force,
        silence: silence,
        preloadInvoke: preloadInvoke,
      ),
    );
  }

  @protected
  Future<SetupResult> runSetup({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
    CoreRestart? restart,
  }) {
    return _setupScheduler.run(() {
      return _applier.apply(
        force: force,
        silence: silence,
        preloadInvoke: preloadInvoke,
        restart: restart,
        onUpdated: () async {
          await ref.read(proxiesActionProvider.notifier).reloadGroups();
          await ref.read(providersProvider.notifier).syncProviders();
        },
        onUnchanged: () =>
            ref.read(proxiesActionProvider.notifier).groupsListed(),
      );
    });
  }

  /// Out of the setup queue, which the restart's own apply needs.
  Future<bool> _settleSetup(SetupResult result) {
    return switch (result) {
      _Applied() => Future.value(true),
      _Failed() => Future.value(false),
      _FreshSessionNeeded(:final restarted) => restarted,
      _NoSession() => _joinRunning() ?? Future.value(false),
    };
  }

  @override
  void _prepareRestart(CoreRestart restart) {
    if (_preparing != null || _dispatch.endsWithCore) return;
    final latest = _latestRunRequest;
    final run =
        latest != null &&
            latest.running &&
            (wantsRunning || latest.phase == _DispatchPhase.start)
        ? latest
        : null;
    restart._run = _prepare(run);
  }

  @override
  Future<SetupResult> _applyAfterRestart(
    CoreRestart restart,
    _RestartStep step,
  ) async {
    var task = restart._run ?? _preparing;
    if (task == null &&
        step == _RestartStep.fresh &&
        wantsRunning &&
        _dispatch.endsWithCore) {
      task = restart._run = _prepare(_beginRun(_RunRequest()));
    }
    if (task == null) return runSetup(force: true, restart: restart);
    try {
      return await _initializeStep(
        task,
        force: true,
        restart: restart,
        step: step,
      );
    } catch (error) {
      _reportStartFailure(task.target, error);
      return SetupResult.failed;
    }
  }

  /// With a base, [BuiltProfile.yaml] is only the overlay the Core applies.
  Future<BuiltProfile> getProfile({
    required SetupState setupState,
    required ConfigInputs inputs,
  }) {
    return _profileBuilder.build(setupState: setupState, inputs: inputs);
  }

  Future<String> getProfileWithId(int profileId) async {
    try {
      final setupState = await ref.read(setupStateProvider(profileId).future);
      final res = await getProfile(
        setupState: setupState,
        inputs: ref.read(configInputsProvider),
      );
      return switch (res.base) {
        final base? => await _core.buildProfile(base),
        null => res.yaml,
      };
    } catch (e) {
      dialogs.showBanner(e.toString(), level: BannerLevel.error);
    }
    return '';
  }

  /// An empty profile list is left alone: it is the first-run state, and it is
  /// what the profile stream holds before its first emission.
  @visibleForTesting
  Profile? recoverMissingProfile() {
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) return null;
    final profiles = ref.read(profilesProvider);
    if (profiles.isEmpty) return null;
    final fallback = profiles.first;
    commonPrint.log(
      'profile $profileId is missing, falling back to ${fallback.id}',
      logLevel: LogLevel.warning,
    );
    ref.read(currentProfileIdProvider.notifier).value = fallback.id;
    return fallback;
  }
}
