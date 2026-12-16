# Setting Changes

A changed setting takes one of three paths. The path depends on who reads the setting and when it reads it, not on
which page edits it. Choose the path when you add a setting or move one.

| Path    | Who reads the setting                       | Watched provider                       | Acts                          | Effect                                     |
|---------|---------------------------------------------|----------------------------------------|-------------------------------|--------------------------------------------|
| Update  | Core, and it can change it in place          | `updateParamsProvider`                 | `CoreManager`, automatically  | Patches the running config, no reload      |
| Apply   | Core, only when it parses a config          | `setupPatchProvider`                   | `CoreManager`, automatically  | Rebuilds the profile and reloads the Core  |
| Restart | Android service, when it starts             | `vpnOptionsProvider`                   | `VpnManager` asks the user    | One `restart` command to the service       |

Update and apply run on their own, debounced. A restart never does: rebuilding the tunnel cuts every connection
through it, so `VpnManager` only shows a notifier and the user taps its restart action. A setting that only Flutter
reads takes no path.

## Update

`CoreManager` hands each change of `updateParamsProvider` to `SetupAction.updateConfigDebounce`. `updateConfig` then sends
`configPatchOf(PatchClashConfig, ...)` to the Core's `config.patch`. It writes the fields into the
running config and calls the runtime setter for each one, or rebinds the inbounds. Nothing is re-parsed.

The update path carries these fields:

- From `PatchClashConfig`: `mode`, `log-level`, `mixed-port`, `allow-lan`, `find-process-mode`, `external-controller`,
  `secret`, `geo-auto-update`, `geo-update-interval`, `geox-url`, and the `tun` keys of `Tun.coreJson`: `enable`,
  `device`, `stack`, and `auto-route`, always on.
- From `PatchClashConfig`, only while picked in `generalOverrideKeys`: `ipv6`, `tcp-concurrent` and `unified-delay`.
  Unpicked, they go as null and the Core leaves the profile's value running.
- `AppSettingProps.trafficStatistics`, which sends `find-process-mode` as `always` while on and leaves the saved
  mode as picked.
- `NetworkProps.authentication`, and `coreOptionsProvider`'s `CoreOptions`, sent as `options`:
  `PatchClashConfig.testUrl`, `AppSettingProps.checkCertificate` as `skip-cert-verify`, and `Mitm.capture` as
  `mitm-capture`, which `setupOnly` resets and `coreJson` leaves out of the `mitm` section.
  `SetupParams.options` carries the same object, so a Core holds them from its first config.

On desktop, the Core rebuilds the TUN from the patched `tun`. Enabling TUN may need authorization first. When
`requestAdmin` gets it newly granted, `updateConfig` restarts the Core instead of patching it. On Android,
the Core skips TUN, so a `tun` update reaches the VPN only through a restart.

To move a setting onto this path:

1. Add it to `ConfigPatch` (`lib/core/api/core_api.dart`) and `configPatchOf` (`lib/core/api/mapping.dart`), and to
   `ConfigPatchParams` in `concord/crates/proto/src/types/config.rs`, and apply it in the Core's `config_patch`.
2. Reset it in `PatchClashConfig.setupOnly`. If you skip this, every change also reloads the profile. The
   `PatchClashConfig.setupOnly` test in `test/models/config_test.dart` fails until its fixture changes the field and
   `setupOnly` resets it.
3. Keep writing it in `_makeRealProfileTask`, so a full apply hands the Core the same value. A general override is
   written there through `generalOverrideJson` and sent by `configPatchOf` only while picked, so both paths leave an
   unpicked one to the profile. `external-controller` and `secret` are the exception: a hosted Core takes them,
   with the host credential, only from its host and warns about any it finds in a config, so the task writes them
   empty. Every apply carries them as `config.apply`'s `host` (`HostSettings`), `SharedState` keeps the same
   object so a native start on Android applies them too, and a resume that applies nothing patches them in.

Prefer update whenever the Core has a setter for the setting, because an apply reloads the whole config.

## Apply

`CoreManager` answers each change of `setupPatchProvider` with `applyProfileDebounce(silence: true)`. That call
rebuilds the profile YAML and hands it to the Core's `config.apply` through `setupConfig`.

`ConfigInputs` is everything the profile build takes from the settings. The build gets it as its argument,
`inputsApplied` compares it, and `setupPatchProvider` is it with what update carries reset, `authentication`
included. That leaves:

- `PatchClashConfig.setupOnly`: the config with every field that update carries reset to its default.
- `NetworkProps.appendSystemDns`.
- `Config.tailscale`. The task writes it as the whole `mesh` section, or removes the section while it is off, whatever
  the profile says, so only the app joins a network. A backup carries no auth key.
- `NetworkProps.bypassPrivateRoute` on desktop, where the task adds the private ranges to the TUN's final
  `route-exclude-address`.

A change to anything else in `PatchClashConfig` therefore reaches it. Today that is the DNS, TUN and general overrides
(`dns`, `dnsOverrideKeys`, `tunOverride`, `tunOverrideKeys`, `generalOverrideKeys`), `hosts`, the
extra inbound ports (`port`, `socks-port`, `redir-port`, `tproxy-port`), the dialer options (`keep-alive-*`,
`disable-keep-alive`, `interface-name`, its mode, `routing-mark`), `global-ua` and `mitm` but its `capture`, which the
task writes over the profile's own section. A new `PatchClashConfig` field written by `_makeRealProfileTask` lands here without further
work. A value the profile build takes from another settings object is added to `ConfigInputs`.

`applyProfileDebounce` waits for the changes to stop for at least 2 s, and no less than the last push to the Core
took, up to 10 s. The floor takes in a few switches flipped in a row and keeps a change made just before leaving a page
from reloading during the transition; the push time keeps a run of changes on a large profile from queuing one reload
right behind another. The push is timed from building the profile to the groups refreshed after it: a subscription
refresh or an authorization prompt before it waits on the network or the user, and an apply that sends nothing leaves
the time as it was. The ceiling covers a push held up by a rule-set download or a Core timeout, which every caller,
subscription updates and the start's catch-up apply included, would otherwise wait out. A setting therefore reaches the
Core a little after it is changed, not at once; until then the Core keeps running what it had.

A page waits for its own close to apply only behind a save or an apply-now button. The list editors
(`EditViewState`: Hosts, bypass domains, route addresses, DNS lists and policies, sniff ports) hand their entries back
through their save button alone, and leaving with unsaved entries asks first.

An apply without `force` sends nothing when the md5 of the generated YAML has not changed. A value that only
`SetupParams` carries never changes the YAML, so this path does not deliver it; `CoreOptions` reach a running Core
through the update path instead.

Profile content does not go through `setupPatchProvider`. `setupStateProvider` reads rules, groups and scripts from the
database once instead of watching them. Content is applied explicitly by whatever changes it:

- The profile's edit form, the custom profile editor, whose edits make a working profile only together, and the
  extension page call `autoApplyProfile` when they close. The extension page also shows an apply-now button while its
  profile is the current one and holds changes not applied yet, for applying them without leaving: changes made on
  the page, and whatever `inputsApplied` found unapplied when it opened.
- Subscription updates, scripts and app-level providers call `applyProfileDebounce`. The global added rules are the
  one content `CoreManager` watches, small enough to keep watched, so no writer has to remember the apply: any change
  to them calls `applyIfGlobalRulesUsed`, since only a profile with the standard extension takes them in.
- A profile switch runs `fullSetup`.
- A start applies again with `force` unless the last apply saw the same inputs (`inputsApplied`), the `CoreOptions`
  in `SetupParams` included.

## Restart

`VpnService.handleStart` builds the tunnel once from `VpnOptions` and never reads them again.
`ServiceController.start` uses `enable` to choose between `VpnService` and `ProxyService`.

`vpnOptionsProvider` derives the options the service would start with now. The last service observation in
`androidServiceViewProvider` pairs the held run's ID with its actual options.
`vpnRouteAddressProvider` subtracts the route list in an isolate when the lists or `bypassPrivateRoute` change.
A start awaits the options before sync. The shared state keeps the previous options during computation.
Only a service observation changes the displayed running options and run clock.

`VpnManager` compares effective options on a settled, connected run. The banner rechecks the difference and run
on tap. The tap fixes the effective options, run and Core session. Direct delivery and preload check the same
target against both the synced and current options. A stale tap leaves preload to finish its own request.
The host checks the controller and RunId before replacing the native request. A new run gets its own start time.
A current successful restart receipt resets traffic unless a terminal report already did so.

| `VpnOptions` field     | Taken from                                                    | The service reads it                   |
|------------------------|---------------------------------------------------------------|----------------------------------------|
| `enable`               | `VpnProps.enable`, off in safe mode                           | always                                 |
| `ipv6`, `dnsHijacking` | `VpnProps`                                                    | with the VPN                           |
| `allowBypass`          | `VpnProps`                                                    | with the VPN                           |
| `accessControlProps`   | `VpnProps.accessControlProps`                                 | `enable`, `mode` and that mode's list  |
| `systemProxy`          | `VpnProps.systemProxy`, off under local auth or safe mode     | with the VPN                           |
| `port`                 | `PatchClashConfig.mixedPort`                                  | with `systemProxy`                     |
| `bypassDomain`         | `NetworkProps.bypassDomain`                                   | with `systemProxy`                     |
| `routeAddress`         | `Tun.routeAddress` and `bypassPrivateRoute`                   | with the VPN                           |
| `mtu`                  | `Tun`                                                         | with the VPN                           |
| `congestionController` | `Tun`                                                         | with the VPN                           |

The service never reads the access list's sort and filter fields. `effective` resets them, along with every field
the table does not mark as read, so changing them does not ask for a restart.

To add a VPN option:

1. Add it to Dart and Kotlin `VpnOptions` and to `vpnOptionsProvider`.
2. If the service reads it only under a condition, put that condition in `VpnOptions.effective`, which mirrors
   `ServiceController.start` and `VpnService.handleStart`.

The notice stays off while nothing runs, during on-demand suspension, in safe mode, and on desktop, where
`VpnManager` is not mounted. An unknown observation retains the last run for display but disables restart until
the service reports its state again.

## One Setting, Several Paths

Each path watches its own provider, so a single setting can take more than one of them:

- `mixedPort`: update moves the Core's listener; under the VPN system proxy, the restart notice follows.
- TUN switch and stack: update rebuilds the desktop TUN. On Android the update reaches no TUN, and the restart notice
  carries the stack.
- MTU, congestion control and routes: Android's rows take the restart path; on desktop they are TUN overrides, applied
  with the profile.
- `bypassPrivateRoute`: apply on desktop, restart on Android.
- Local authentication: update applies it to the inbounds. It also switches the VPN system proxy, which needs a
  restart.

## Choosing The Path

For a new or moved setting, answer each question. More than one answer can be yes.

1. Does the Android service read it when it starts? Then it belongs in `VpnOptions` and takes the restart path.
2. Does the Core read it, and can it change it in place? Then it belongs in `ConfigPatch` and takes the update path.
3. Does the Core read it only when it parses a config? Then write it into the generated config, and it takes the
   apply path.
4. Does only Flutter read it? Then it takes no path.

Tests that hold these rules:

- `test/models/config_test.dart` (`PatchClashConfig.setupOnly`, the general overrides and their migration).
- `test/common/task_general_override_test.dart` (only picked general overrides reach the generated config).
- `test/views/general_config_test.dart` (removing an override resets its value).
- `test/models/core_test.dart` (`VpnOptions.effective`).
- `test/providers/state_derived_test.dart` (the setup patch).
- `test/manager/core_manager_test.dart` (update against apply).
- `test/manager/vpn_manager_test.dart` (the restart notice).
- `test/providers/setup_action_test.dart` (running options, suspension, `restartVpn`, the apply debounce).
