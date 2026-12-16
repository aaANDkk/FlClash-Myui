import 'dart:async';
import 'dart:io';

import 'package:fl_clash/core/desktop/privilege.dart' show windows;
import 'package:fl_clash/plugins/app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:rust_api/rust_api.dart' as rust_api;

import 'constant.dart';
import 'system.dart';

abstract interface class AutostartEntry {
  Future<bool> isEnabled();

  Future<bool> setEnabled(bool enabled);
}

class _SystemAutostartEntry implements AutostartEntry {
  const _SystemAutostartEntry();

  @override
  Future<bool> isEnabled() {
    if (system.isWindows) {
      return windows?.hasTask(appName) ?? Future.value(false);
    }
    return AutoLaunch.isAutostartEnabled(
      id: appName,
      executable: Platform.resolvedExecutable,
    );
  }

  Future<void> _clearLegacyWindowsRunEntry() async {
    try {
      await AutoLaunch.setAutostart(
        id: appName,
        displayName: appName,
        executable: Platform.resolvedExecutable,
        enabled: false,
      );
    } catch (_) {}
  }

  @override
  Future<bool> setEnabled(bool enabled) async {
    if (system.isWindows) {
      if (enabled) {
        final registered = await windows?.registerTask(appName) ?? false;
        if (registered) {
          // Remove any legacy HKCU\...\Run entry so upgrading from registry
          // autostart never launches FlClash twice at logon.
          await _clearLegacyWindowsRunEntry();
        }
        return registered;
      }
      await _clearLegacyWindowsRunEntry();
      if (await windows?.hasTask(appName) ?? false) {
        return await windows?.unregisterTask(appName) ?? false;
      }
      return true;
    }
    return AutoLaunch.setAutostart(
      id: appName,
      displayName: appName,
      executable: Platform.resolvedExecutable,
      enabled: enabled,
    );
  }
}

class AndroidAutostartEntry implements AutostartEntry {
  const AndroidAutostartEntry();

  @override
  Future<bool> isEnabled() => _guarded(() => App().isBootRestoreEnabled());

  @override
  Future<bool> setEnabled(bool enabled) =>
      _guarded(() => App().setBootRestore(enabled));

  Future<bool> _guarded(Future<bool> Function() call) async {
    try {
      return await call();
    } on PlatformException {
      return false;
    }
  }
}

class AutoLaunch {
  static AutoLaunch? _instance;

  AutoLaunch._internal();

  factory AutoLaunch() {
    _instance ??= AutoLaunch._internal();
    return _instance!;
  }

  @visibleForTesting
  static AutostartEntry entry = system.isAndroid
      ? const AndroidAutostartEntry()
      : const _SystemAutostartEntry();

  @visibleForTesting
  static Future<bool> Function({required String id, required String executable})
  isAutostartEnabled = rust_api.isAutostartEnabled;

  @visibleForTesting
  static Future<bool> Function({
    required String id,
    required String displayName,
    required String executable,
    required bool enabled,
  })
  setAutostart = rust_api.setAutostart;

  Future<bool> get isEnable => entry.isEnabled();

  Future<bool> enable() => entry.setEnabled(true);

  Future<bool> disable() => entry.setEnabled(false);

  Future<void> _update = Future.value();

  /// The bridge runs each call on its own worker, so an update waits for the
  /// write of the one before it rather than reading the entry around it.
  Future<void> updateStatus(bool isAutoLaunch) {
    if (kDebugMode) {
      return Future.value();
    }
    final update = _update.then((_) => _apply(isAutoLaunch));
    _update = update.then<void>((_) {}, onError: (Object _) {});
    return update;
  }

  Future<void> _apply(bool isAutoLaunch) async {
    if (await isEnable == isAutoLaunch) return;
    await entry.setEnabled(isAutoLaunch);
  }
}

final autoLaunch = (system.isDesktop || system.isAndroid) && !safeModeBuild
    ? AutoLaunch()
    : null;
