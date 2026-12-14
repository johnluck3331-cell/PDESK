import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/service_status_helper.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _TestBinding extends Fake implements RustdeskImpl {
  final Map<String, String> localOptions = {};
  final Map<String, String> options = {};
  int statusNum = 1;
  bool installedLowerVersion = false;

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) =>
      localOptions[key] ?? '';

  @override
  Future<void> mainSetLocalOption(
      {required String key, required String value, dynamic hint}) async {
    localOptions[key] = value;
  }

  @override
  String mainGetOptionSync({required String key, dynamic hint}) =>
      options[key] ?? '';

  @override
  Future<void> mainSetOption(
      {required String key, required String value, dynamic hint}) async {
    options[key] = value;
  }

  @override
  Future<String> mainGetConnectStatus({dynamic hint}) async =>
      '{"status_num": $statusNum, "video_conn_count": 0}';

  @override
  Future<bool> mainIsUsingPublicServer({dynamic hint}) async => false;

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  bool mainIsInstalled({dynamic hint}) => false;

  @override
  bool mainIsInstalledLowerVersion({dynamic hint}) => installedLowerVersion;
}

void main() {
  late _TestBinding binding;

  setUp(() {
    binding = _TestBinding();
    platformFFI.setBindingForTesting(binding);
    ServiceAutoConnectGuard.resetForTesting();
    ParsipolServerPing.resetForTesting();
    stateGlobal.svcStatus.value = SvcStatus.notReady;
  });

  tearDown(() {
    ServiceAutoConnectGuard.resetForTesting();
    ParsipolServerPing.resetForTesting();
  });

  test('ServiceAutoConnectGuard is enabled by default and clears stop-service',
      () async {
    expect(ServiceAutoConnectGuard.isEnabled(), isTrue);
    binding.options[kOptionStopService] = 'Y';
    await ServiceAutoConnectGuard.enforceOnStartup();
    expect(binding.options[kOptionStopService], '');

    await ServiceAutoConnectGuard.setEnabled(false);
    expect(ServiceAutoConnectGuard.isEnabled(), isFalse);
    binding.options[kOptionStopService] = 'Y';
    await ServiceAutoConnectGuard.enforceOnStartup();
    expect(binding.options[kOptionStopService], 'Y');
  });

  test(
      'ServiceAutoConnectGuard retries only when stopped after 3 ticks with cooldown',
      () {
    final guard = ServiceAutoConnectGuard();
    final t0 = DateTime(2026, 12, 14, 12, 0, 0);

    // Never triggers install_service/relaunch when !stopped (e.g. temporarily offline).
    for (var i = 0; i < 6; i++) {
      expect(
          guard.shouldRetry(
              stopped: false,
              status: SvcStatus.notReady,
              now: t0.add(Duration(seconds: i))),
          isFalse);
    }

    // When stopped == true, retries after 3 ticks.
    expect(
        guard.shouldRetry(stopped: true, status: SvcStatus.notReady, now: t0),
        isFalse);
    expect(
        guard.shouldRetry(
            stopped: true,
            status: SvcStatus.notReady,
            now: t0.add(const Duration(seconds: 1))),
        isFalse);
    expect(
        guard.shouldRetry(
            stopped: true,
            status: SvcStatus.notReady,
            now: t0.add(const Duration(seconds: 2))),
        isTrue);

    // Cooldown prevents immediate retry even after 3 more ticks.
    for (var i = 3; i <= 6; i++) {
      expect(
          guard.shouldRetry(
              stopped: true,
              status: SvcStatus.notReady,
              now: t0.add(Duration(seconds: i))),
          isFalse);
    }

    // After 15s cooldown, retries again.
    expect(
        guard.shouldRetry(
            stopped: true,
            status: SvcStatus.notReady,
            now: t0.add(const Duration(seconds: 20))),
        isTrue);
  });

  test(
      'ServiceAutoConnectGuard does not touch stop-service during portable/upgrade installer sessions',
      () async {
    ServiceAutoConnectGuard.portableOrUpgradeOverride = () => true;
    binding.options[kOptionStopService] = 'Y';

    await ServiceAutoConnectGuard.enforceOnStartup();
    expect(binding.options[kOptionStopService], 'Y');

    final guard = ServiceAutoConnectGuard();
    final t0 = DateTime(2026, 12, 14, 12, 0, 0);
    for (var i = 0; i < 6; i++) {
      expect(
          guard.shouldRetry(
              stopped: true,
              status: SvcStatus.notReady,
              now: t0.add(Duration(seconds: i))),
          isFalse);
    }
  });

  test('ParsipolServerPing measures strictly once per session', () async {
    var calls = 0;
    ParsipolServerPing.probeOverride = () async {
      calls++;
      return 24;
    };

    await ParsipolServerPing.measureOnceOnReady();
    await ParsipolServerPing.measureOnceOnReady();
    await ParsipolServerPing.measureOnceOnReady();

    expect(calls, 1);
    expect(ParsipolServerPing.latencyMs.value, 24);
  });

  testWidgets(
      'OnlineStatusWidget shows Parsipol server badge and one-shot ping only when Ready',
      (tester) async {
    var probeCalls = 0;
    ParsipolServerPing.probeOverride = () async {
      probeCalls++;
      return 24;
    };
    final stopped = false.obs;
    Get.put<RxBool>(stopped, tag: 'stop-service');
    addTearDown(() => Get.delete<RxBool>(tag: 'stop-service'));

    binding.statusNum = 1;
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: const Scaffold(
        body: SizedBox(width: 640, child: OnlineStatusWidget()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('Powered by Parsipol dedicated server'), findsOneWidget);
    expect(find.text('24 ms'), findsOneWidget);
    expect(probeCalls, 1);

    // When service is not ready, hide the dedicated server badge and ping.
    binding.statusNum = -1;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Powered by Parsipol dedicated server'), findsNothing);
    expect(find.text('24 ms'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
