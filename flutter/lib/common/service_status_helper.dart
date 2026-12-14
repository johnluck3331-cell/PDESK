import 'dart:async';
import 'dart:io';

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

const String kLocalOptionAutoConnectService = 'auto-connect-service';

class ServiceAutoConnectGuard {
  static const int _unhealthyThreshold = 3;
  static const Duration _retryCooldown = Duration(seconds: 15);
  static bool Function()? portableOrUpgradeOverride;

  int _unhealthyTicks = 0;
  DateTime? _lastRetryAt;

  static void resetForTesting() {
    portableOrUpgradeOverride = null;
  }

  /// True when running from the self-extracting Setup/portable wrapper or as a
  /// newer binary while an older version is installed on Windows. In that state
  /// touching `stop-service` on Windows would invoke `install_service()` on the
  /// old installed executable, killing this installer window and relaunching
  /// the old version.
  static bool isPortableOrUpgradeSession() {
    if (portableOrUpgradeOverride != null) {
      return portableOrUpgradeOverride!();
    }
    if (isWeb) return false;
    if ((Platform.environment['RUSTDESK_APPNAME'] ?? '').isNotEmpty) {
      return true;
    }
    if (isWindows) {
      try {
        if (bind.mainIsInstalledLowerVersion()) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  static bool isEnabled() {
    try {
      return bind.mainGetLocalOption(key: kLocalOptionAutoConnectService) !=
          'N';
    } catch (_) {
      return true;
    }
  }

  static Future<void> setEnabled(bool enabled) async {
    await bind.mainSetLocalOption(
        key: kLocalOptionAutoConnectService, value: enabled ? 'Y' : 'N');
    if (enabled) {
      await enforceOnStartup();
    }
  }

  static Future<void> enforceOnStartup() async {
    if (!isEnabled() || isWeb || isPortableOrUpgradeSession()) return;
    try {
      if (bind.isOutgoingOnly()) return;
      if (bind.mainGetOptionSync(key: kOptionStopService) == 'Y') {
        await bind.mainSetOption(key: kOptionStopService, value: '');
      }
    } catch (_) {}
  }

  bool shouldRetry({
    required bool stopped,
    required SvcStatus status,
    DateTime? now,
  }) {
    if (!isEnabled() || isWeb || isPortableOrUpgradeSession()) {
      _unhealthyTicks = 0;
      return false;
    }
    try {
      if (bind.isOutgoingOnly()) {
        _unhealthyTicks = 0;
        return false;
      }
    } catch (_) {}

    // Only invoke start_service when the service is actually stopped
    // (stop-service == 'Y'). When !stopped and status is notReady/connecting,
    // Rust's RendezvousMediator reconnects automatically without triggering
    // install_service() (which elevates, kills, and relaunches the app).
    if (!stopped) {
      _unhealthyTicks = 0;
      return false;
    }

    _unhealthyTicks++;
    if (_unhealthyTicks < _unhealthyThreshold) {
      return false;
    }
    final current = now ?? DateTime.now();
    if (_lastRetryAt != null &&
        current.difference(_lastRetryAt!) < _retryCooldown) {
      return false;
    }
    _lastRetryAt = current;
    _unhealthyTicks = 0;
    return true;
  }
}

class ParsipolServerPing {
  static const String serverHost = 'desk.parsipol.com';
  static const int serverPort = 21116;

  static final RxnInt latencyMs = RxnInt();
  static bool _measured = false;
  static bool _inFlight = false;
  static Future<int?> Function()? probeOverride;

  static void resetForTesting() {
    _measured = false;
    _inFlight = false;
    latencyMs.value = null;
    probeOverride = null;
  }

  static Future<void> measureOnceOnReady() async {
    if (_measured || _inFlight || isWeb) return;
    if (probeOverride == null &&
        Platform.environment.containsKey('FLUTTER_TEST')) {
      _measured = true;
      return;
    }
    _inFlight = true;
    try {
      final probe = probeOverride ?? _defaultProbe;
      final ms = await probe();
      if (ms != null && ms >= 0) {
        latencyMs.value = ms < 1 ? 1 : ms;
      }
    } catch (_) {
    } finally {
      _measured = true;
      _inFlight = false;
    }
  }

  static Future<int?> _defaultProbe() async {
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        serverHost,
        serverPort,
        timeout: const Duration(seconds: 4),
      );
      sw.stop();
      socket.destroy();
      return sw.elapsedMilliseconds;
    } catch (_) {
      final httpSw = Stopwatch()..start();
      try {
        final resp = await http
            .get(Uri.parse('https://$serverHost/help/api/ping'))
            .timeout(const Duration(seconds: 4));
        httpSw.stop();
        if (resp.statusCode == 200) {
          return httpSw.elapsedMilliseconds;
        }
      } catch (_) {}
      return null;
    }
  }
}
