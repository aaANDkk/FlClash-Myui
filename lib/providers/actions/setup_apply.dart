part of '../action.dart';

sealed class SetupResult {
  const SetupResult();

  static const applied = _Applied();
  static const failed = _Failed();
}

final class _Applied extends SetupResult {
  const _Applied();
}

final class _Failed extends SetupResult {
  const _Failed();
}

/// [restarted] was joined as the grant was made.
final class _FreshSessionNeeded extends SetupResult {
  final Future<bool> restarted;

  const _FreshSessionNeeded(this.restarted);
}

final class _NoSession extends SetupResult {
  const _NoSession();
}

sealed class _Admission {
  const _Admission();
}

final class _Admitted extends _Admission {
  final DesktopCoreSession? session;

  const _Admitted(this.session);
}

final class _Refused extends _Admission {
  final SetupResult result;

  const _Refused(this.result);
}

typedef _BuildProfileFn =
    Future<BuiltProfile> Function({
      required SetupState setupState,
      required ConfigInputs inputs,
    });

class _SetupConfigApplier {
  _SetupConfigApplier({
    required Ref Function() ref,
    required CoreController Function() core,
    required Future<_Admission> Function(CoreRestart? restart) admit,
    required bool Function(DesktopCoreSession? session) admitsTun,
    required _BuildProfileFn buildProfile,
    required Profile? Function() recoverMissing,
  }) : _readRef = ref,
       _core = core,
       _admit = admit,
       _admitsTun = admitsTun,
       _buildProfile = buildProfile,
       _recoverMissing = recoverMissing;

  final Ref Function() _readRef;
  final CoreController Function() _core;
  final Future<_Admission> Function(CoreRestart? restart) _admit;
  final bool Function(DesktopCoreSession? session) _admitsTun;
  final _BuildProfileFn _buildProfile;
  final Profile? Function() _recoverMissing;

  var lastPushDuration = Duration.zero;

  Ref get _ref => _readRef();

  // The selection reaches the Core through changeProxy and the host settings
  // through a patch, not through an apply.
  SetupParams get _appliedParams => _ref
      .read(setupParamsProvider)
      .copyWith(selectedMap: const {}, host: null);

  /// What [session] is to run; a write of it goes to that session only.
  PatchClashConfig effectivePatchConfig(
    PatchClashConfig config,
    DesktopCoreSession? session,
  ) => effectiveConfigOf(
    config,
    trafficStatistics:
        _ref.read(trafficStatsStoreProvider).value?.enable ?? false,
    tunAllowed: _admitsTun(session),
    safeMode: _ref.read(safeModeProvider),
  );

  ConfigInputs _effectiveInputs(DesktopCoreSession? session) {
    final inputs = _ref.read(configInputsProvider);
    return inputs.copyWith(
      patchConfig: effectivePatchConfig(inputs.patchConfig, session),
    );
  }

  Future<bool> inputsApplied() async {
    final applied = switch (globalState.appliedConfig) {
      AppliedRunning(:final built?) => built.inputs,
      _ => null,
    };
    if (applied == null) {
      return false;
    }
    final profileId = _ref.read(currentProfileIdProvider);
    final SetupState setupState;
    try {
      setupState = await _ref.read(setupStateProvider(profileId).future);
    } catch (_) {
      return false;
    }
    return applied ==
        (setupState, _effectiveInputs(_core().session), _appliedParams);
  }

  void _reportIgnoredInbounds(int? profileId, int count) {
    _ref
        .read(ignoredInboundsProvider.notifier)
        .value = profileId == null || count == 0
        ? null
        : (profileId: profileId, count: count);
  }

  Future<void> loadConfigWarnings() async {
    try {
      final warnings = await _core().getConfigWarnings();
      _ref.read(configWarningsStateProvider.notifier).report(warnings);
    } catch (error) {
      commonPrint.log(
        'config warnings unavailable: ${compactError(error)}',
        logLevel: coreFailureLogLevel(error),
      );
    }
  }

  /// An apply carries the host settings; a resume that applies nothing sends
  /// them too, for a Core that started from params saved before they did, and
  /// the options, which hand the CA trust a native start checked back to the
  /// app's own check.
  Future<void> _patchHostSettings(
    PatchClashConfig config,
    DesktopCoreSession? session,
  ) async {
    try {
      await _core().updateConfig(
        ConfigPatch(
          host: hostSettingsOf(
            config,
            credential: _ref.read(hostCredentialProvider),
            safeMode: _ref.read(safeModeProvider),
          ),
          options: coreOptionsArgOf(_ref.read(coreOptionsProvider)),
        ),
        generation: session?.connectionGeneration,
      );
    } catch (error) {
      commonPrint.log(
        'host settings: ${compactError(error)}',
        logLevel: coreFailureLogLevel(error),
      );
    }
  }

  Future<Profile?> _refreshCurrentProfile() async {
    Profile? current() =>
        _ref.read(currentProfileProvider) ?? _recoverMissing();
    final profile = current();
    if (profile == null) return null;
    // A refresh failure is surfaced by safeRun; setup keeps the old profile.
    await globalState.safeRun(
      () => _ref.read(profilesActionProvider.notifier).restoreFile(profile),
    );
    // The profile may have been deleted or edited while its file downloaded.
    return current();
  }

  Future<void> _pushToCore({
    required Profile? profile,
    required BuiltProfile? realProfile,
    required SetupParams setupParams,
    required DesktopCoreSession? session,
    required Future<void> Function()? preloadInvoke,
    required FutureOr Function()? onUpdated,
  }) async {
    final yamlString = realProfile?.yaml ?? '';
    if (setupParams.base == null) {
      final configFilePath = await appPath.configFilePath;
      await File(configFilePath).writeAsStringAtomically(yamlString);
    }
    final profileId = profile?.id;
    if (profileId != null) {
      // A Core that ran elevated may have left these root-owned; it
      // reclaims them once it runs elevated again, so the config goes on.
      try {
        await appPath.ensureProviderDirs(profileId);
      } on FileSystemException catch (error) {
        commonPrint.log(
          'provider directories unavailable: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
      }
    }
    final sync = _ref.read(coreStateSyncProvider);
    var outcome = ApplyOutcome.failed;
    sync.applyStarted();
    try {
      await _core().setupConfig(
        params: setupParams,
        generation: session?.connectionGeneration,
        preloadInvoke: preloadInvoke,
        onApplied: () {
          outcome = realProfile == null
              ? ApplyOutcome.rejected
              : ApplyOutcome.applied;
        },
      );
    } on CoreMethodException catch (error) {
      if (error.kind != 'rejected') {
        rethrow;
      }
      outcome = ApplyOutcome.rejected;
      await loadConfigWarnings();
      _ref.invalidate(activeRulesProvider);
      recordConfig(const AppliedFallback());
      await globalState.safeRun(() => onUpdated?.call());
      throw MessageException(error.message);
    } finally {
      sync.applyEnded(profileId, outcome: outcome);
      if (realProfile == null && outcome == ApplyOutcome.rejected) {
        try {
          await preferences.saveAppliedConfigMark(
            const AppliedConfigMark.emptyFallback(),
          );
        } catch (error) {
          commonPrint.log(
            'save applied config mark: ${compactError(error)}',
            logLevel: LogLevel.warning,
          );
        }
      }
    }
  }

  void recordConfig(AppliedConfig value) {
    globalState.appliedConfig = value;
    _ref.invalidate(tailnetAppliedProvider);
  }

  Future<void> _markUnknown() async {
    // Go runs its proxyless default for a rejected config: nothing is known until the push succeeds.
    recordConfig(const AppliedUnknown());
    await preferences.saveAppliedConfigMark(const AppliedConfigMark.none());
    if (system.isAndroid) {
      await _ref.read(vpnOptionsProvider.future);
      await preferences.saveShareState(_ref.read(sharedStateProvider));
    }
  }

  Future<void> _recordApplied(
    AppliedConfig applied, {
    required FutureOr Function()? onUpdated,
  }) async {
    await loadConfigWarnings();
    recordConfig(applied);
    _ref.invalidate(activeRulesProvider);
    if (applied case AppliedRunning(:final md5)) {
      await preferences.saveAppliedConfigMark(AppliedConfigMark.valid(md5));
    }
    await onUpdated?.call();
  }

  Future<SetupResult> apply({
    bool force = false,
    bool silence = false,
    Future<void> Function()? preloadInvoke,
    FutureOr Function()? onUpdated,
    FutureOr Function()? onUnchanged,
    CoreRestart? restart,
  }) async {
    final profile = await _refreshCurrentProfile();
    commonPrint.log('setup ===> ${profile?.realLabel}');
    final DesktopCoreSession? session;
    switch (await _admit(restart)) {
      case _Refused(:final result):
        return result;
      case _Admitted(session: final admitted):
        session = admitted;
    }
    final pushWatch = Stopwatch()..start();
    final inputs = _effectiveInputs(session);
    // Recaptured so _start's catch can roll back after safeRun swallows it.
    (Object, StackTrace)? handoffFailure;
    // Rethrown once the progress ends, so it reaches the caller and not safeRun's banner.
    (Object, StackTrace)? prepareFailure;
    var setupFailed = false;
    var profileFailed = false;
    AppliedConfig? unchanged;
    await globalState.loadingRun(
      () async {
        SetupState? setupState;
        final realProfile = await globalState.safeRun(() async {
          final state = await _ref.read(setupStateProvider(profile?.id).future);
          setupState = state;
          final built = await _buildProfile(setupState: state, inputs: inputs);
          _reportIgnoredInbounds(state.profileId, built.ignoredInbounds);
          return built;
        }, title: 'build profile');
        profileFailed = realProfile == null;
        final SetupParams setupParams;
        final AppliedConfig onceApplied;
        try {
          setupParams = _ref
              .read(setupParamsProvider)
              .copyWith(base: realProfile?.base);
          onceApplied = switch ((setupState, realProfile)) {
            (final state?, final built?) => AppliedRunning(built.md5, (
              counts: built.counts,
              inputs: (state, inputs, _appliedParams),
            ), built.via),
            _ => const AppliedFallback(),
          };
          if (onceApplied case AppliedRunning(
            :final md5,
          ) when md5 == globalState.lastConfigMd5 && !force) {
            unchanged = onceApplied;
            return;
          }
          await _markUnknown();
        } catch (e, s) {
          prepareFailure = (e, s);
          return;
        }
        try {
          await _pushToCore(
            profile: profile,
            realProfile: realProfile,
            setupParams: setupParams,
            session: session,
            preloadInvoke: preloadInvoke,
            onUpdated: onUpdated,
          );
        } catch (e, s) {
          setupFailed = true;
          if (preloadInvoke != null) {
            handoffFailure = (e, s);
          }
          rethrow;
        }
        await _recordApplied(onceApplied, onUpdated: onUpdated);
      },
      silence: true,
      tag: !silence ? LoadingTag.proxies : null,
    );
    if (prepareFailure != null) {
      Error.throwWithStackTrace(prepareFailure!.$1, prepareFailure!.$2);
    }
    if (unchanged != null) {
      recordConfig(unchanged!);
      await preloadInvoke?.call();
      await loadConfigWarnings();
      await _patchHostSettings(inputs.patchConfig, session);
      await onUnchanged?.call();
      return SetupResult.applied;
    }
    lastPushDuration = pushWatch.elapsed;
    if (handoffFailure != null) {
      Error.throwWithStackTrace(handoffFailure!.$1, handoffFailure!.$2);
    }
    if (setupFailed || profileFailed) {
      return SetupResult.failed;
    }
    return SetupResult.applied;
  }
}

typedef TailnetPick = ({Profile profile, String? name, bool Function() valid});

mixin _SetupTailnet on _$SetupAction {
  _SetupConfigApplier get _applier;
  SerialTaskScheduler get _setupScheduler;
  _RunMark get _runMark;
  void applyProfileDebounce({bool silence, bool force});
  CoreController get _core;

  bool _accepts(TailnetPick pick) {
    final (:profile, :name, :valid) = pick;
    final row = ref.read(currentProfileProvider);
    if (!valid() ||
        row?.id != profile.id ||
        row?.overrides.tailscaleDialerProxy !=
            profile.overrides.tailscaleDialerProxy) {
      return false;
    }
    if (name == null) return true;
    final targets = ref.read(tailnetTargetsProvider(profile.id));
    return targets.value?.contains(name) == true;
  }

  Future<void> updateTailnet(
    Object Function(Tailscale) select,
    Tailscale Function(Tailscale) edit, {
    TailnetPick? pick,
    required Future<bool> Function(
      MeshState? state,
      bool disabling,
      bool identity,
    )
    confirm,
  }) async {
    final original = ref.read(tailscaleSettingProvider);
    final proposed = edit(original);
    if (pick == null && original == proposed) return;
    final asked = _runMark;
    final session = _core.session;
    if (proposed.enable &&
        (proposed.hostname.isEmpty ||
            appliedTailnet?.hostname.isEmpty == true)) {
      try {
        await ref.read(tailnetDefaultHostnameProvider.future);
      } catch (_) {
        // An unresolved default cannot establish that the two nodes are the same.
      }
    }
    ({
      Record registration,
      MeshState? phase,
      (String, String?)? boundNode,
      bool disabling,
      bool identity,
    })?
    approved;
    while (ref.mounted) {
      final question = await _setupScheduler.run(() async {
        final run = _runMark;
        if (!ref.mounted ||
            run.request != asked.request ||
            run.confirmedStart != asked.confirmedStart ||
            _core.session != session) {
          return null;
        }
        final current = ref.read(tailscaleSettingProvider);
        final boundToNetwork =
            original.enable ||
            current.enable ||
            proposed.exitNode != original.exitNode;
        if (select(current) != select(original) ||
            boundToNetwork && current.registration != original.registration) {
          return null;
        }
        if (pick != null && !_accepts(pick)) return null;
        final next = edit(current);
        final active =
            ref.read(coreStatusProvider) == CoreStatus.connected && run.settled
            ? appliedTailnet
            : null;
        final status = active?.enable == true
            ? ref.read(tailnetStatusProvider).current
            : null;
        final via = switch (globalState.appliedConfig) {
          AppliedRunning(:final via) when pick != null => via,
          _ => null,
        };
        final evidence = (
          registration: (active?.registration, current.registration, via),
          phase: status?.state,
          boundNode: status?.localNode ?? approved?.boundNode,
          disabling: !next.enable,
          identity: (active ?? current).registration != next.registration,
        );
        if (approved != null &&
            (approved.registration != evidence.registration ||
                approved.boundNode != null &&
                    approved.boundNode != evidence.boundNode)) {
          return null;
        }
        if ((current.enable || next.enable) &&
            !_unaffected(active, next, via != pick?.name) &&
            evidence != approved) {
          return evidence;
        }
        if (pick == null) {
          ref.read(tailscaleSettingProvider.notifier).value = next;
        } else {
          final profiles = ref.read(profilesProvider.notifier);
          profiles.updateProfile(
            pick.profile.id,
            (p) => p.copyWith(
              overrides: p.overrides.copyWith(tailscaleDialerProxy: pick.name),
            ),
          );
          if (current.enable) applyProfileDebounce(silence: true);
        }
        return null;
      });
      if (question == null) return;
      if (!await confirm(
        question.phase,
        question.disabling,
        question.identity,
      )) {
        return;
      }
      approved = question;
    }
  }

  bool _unaffected(Tailscale? active, Tailscale next, bool changedPath) {
    if (_runMark.idle && ref.read(initProvider)) return true;
    if (active == null) return false;
    if (!active.enable) return true;
    if (!next.enable || changedPath) return false;
    if (active.hostname.isNotEmpty && next.hostname.isNotEmpty) {
      return active == next;
    }
    final name = ref.read(tailnetDefaultHostnameProvider).asData?.value;
    if (name == null || name.isEmpty) return false;
    Tailscale resolve(Tailscale s) =>
        s.hostname.isEmpty ? s.copyWith(hostname: name) : s;
    return resolve(active) == resolve(next);
  }

  Future<bool> selectTailnetExit(MeshPeer? peer) async {
    final wanted = ref.read(tailscaleSettingProvider);
    final address = peer?.addrs.firstOrNull ?? '';
    final run = _runMark.request;
    final session = _core.session;
    final node = ref.read(tailnetStatusProvider).current?.localNode;
    late final ProviderSubscription<AsyncValue<MeshStatus?>> watch;
    watch = ref.listen(tailnetStatusProvider, (_, next) {
      if (next.current?.state != MeshState.running ||
          next.current?.localNode != node) {
        watch.close();
      }
    });
    bool eligible() {
      if (watch.closed ||
          run != _runMark.request ||
          _core.session != session ||
          ref.read(tailscaleSettingProvider) != wanted ||
          !ref.read(tailnetAppliedProvider)) {
        return false;
      }
      final status = watch.read().current;
      return status != null &&
          status.state == MeshState.running &&
          (peer == null ||
              address.isNotEmpty &&
                  status.peers.any(
                    (p) =>
                        p.id == peer.id &&
                        p.online &&
                        p.exitOption &&
                        p.addrs.contains(address),
                  ));
    }

    try {
      return await _setupScheduler.run(() async {
        if (!eligible()) return false;
        // A host taking over between the RPC and the next apply must push even the old YAML.
        await preferences.saveAppliedConfigMark(const AppliedConfigMark.none());
        if (!eligible()) return false;
        var uncertain = true;
        try {
          await ref.read(coreHandlerProvider).api.setExitNode(address);
          if (!eligible()) return false;
          ref
              .read(tailscaleSettingProvider.notifier)
              .update((current) => current.copyWith(exitNode: address));
          return true;
        } on CoreMethodException catch (error) {
          if (!isUnansweredCoreError(error) && error.code != 'cancelled') {
            uncertain = false;
            rethrow;
          }
          return false;
        } on TimeoutException {
          return false;
        } finally {
          if (ref.mounted && uncertain) {
            _applier.recordConfig(const AppliedUnknown());
            applyProfileDebounce(force: true, silence: true);
          }
        }
      });
    } finally {
      watch.close();
    }
  }
}
