import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/lab_pane.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Binding extends Fake implements RustdeskImpl {
  final localOptions = <String, String>{};
  final options = <String, String>{};

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool mainIsInstalled({dynamic hint}) => false;

  @override
  bool isCustomClient({dynamic hint}) => false;

  @override
  Future<String> mainGetConnectStatus({dynamic hint}) async =>
      '{"status_num":-1,"video_conn_count":0}';

  @override
  Future<bool> mainIsUsingPublicServer({dynamic hint}) async => false;

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) =>
      localOptions[key] ?? '';

  @override
  String mainGetOptionSync({required String key, dynamic hint}) =>
      options[key] ?? '';

  @override
  Future<void> mainSetOption(
      {required String key, required String value, dynamic hint}) async {
    options[key] = value;
  }
}

void main() {
  test('remembered lab login enables the service and one-time-password modes',
      () async {
    final binding = _Binding();
    binding.localOptions.addAll({
      'staff-username': '0021',
      'staff-mode': 'lab',
      'staff-lab-id': '0021',
      'staff-lab-name': 'پارسه تهران',
    });
    binding.options.addAll({
      kOptionStopService: 'Y',
      kOptionVerificationMethod: 'use-permanent-password',
      kOptionApproveMode: 'click',
    });
    platformFFI.setBindingForTesting(binding);
    addTearDown(() {
      StaffAuth.username = '';
      StaffAuth.fullName = '';
      StaffAuth.role = '';
      StaffAuth.mode = 'staff';
      StaffAuth.labId = '';
      StaffAuth.labName = '';
      StaffAuth.helpToken = '';
      StaffAuth.helpAdminName = '';
      StaffAuth.loggedIn.value = false;
    });

    StaffAuth.load();
    await Future<void>.delayed(Duration.zero);

    expect(StaffAuth.isLab, isTrue);
    expect(binding.options[kOptionStopService], '');
    expect(binding.options[kOptionVerificationMethod], 'use-both-passwords');
    expect(binding.options[kOptionApproveMode], 'both');
  });

  testWidgets('lab service controls enable a stopped service without overflow',
      (tester) async {
    final binding = _Binding();
    binding.options[kOptionStopService] = 'Y';
    platformFFI.setBindingForTesting(binding);
    final stopped = true.obs;
    Get.put<RxBool>(stopped, tag: 'stop-service');
    addTearDown(() => Get.delete<RxBool>(tag: 'stop-service'));

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 260,
          child: OnlineStatusWidget(showServiceActions: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Service is not running'), findsOneWidget);
    expect(find.text('Start service'), findsOneWidget);

    await tester.tap(find.text('Start service'));
    await tester.pump();
    expect(binding.options[kOptionStopService], '');
    stopped.value = false;
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('not_ready_status'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(binding.options[kOptionStopService], '');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lab pane renders the Persian name and ID without an error pane',
      (tester) async {
    platformFFI.setBindingForTesting(_Binding());
    final previousName = StaffAuth.labName;
    final previousId = StaffAuth.labId;
    addTearDown(() {
      StaffAuth.labName = previousName;
      StaffAuth.labId = previousId;
    });
    StaffAuth.labName = 'پارسه تهران';
    StaffAuth.labId = '0021';

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: LabNamePane()),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('پارسه تهران'), findsOneWidget);
    expect(find.text('0021'), findsOneWidget);
    final name = tester.widget<Text>(find.text('پارسه تهران'));
    expect(name.textDirection, TextDirection.rtl);
    expect(name.style?.fontFamily, 'Vazirmatn');
  });

  testWidgets('lab pane shows Shabnam support summary when lab_stats is enabled',
      (tester) async {
    tester.view.physicalSize = const Size(380, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    platformFFI.setBindingForTesting(_Binding());
    final previousName = StaffAuth.labName;
    final previousId = StaffAuth.labId;
    addTearDown(() {
      StaffAuth.labName = previousName;
      StaffAuth.labId = previousId;
    });
    StaffAuth.labName = 'آزمایشگاه پارسه';
    StaffAuth.labId = '0021';

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: MyTheme.pardisTheme,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: LabNamePane()),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Parsipol support summary'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.text('Support sessions'), findsOneWidget);
      expect(find.text('Total support time'), findsOneWidget);
      final title = tester.widget<Text>(find.text('Parsipol support summary'));
      expect(title.style?.fontFamily, 'Vazirmatn');
      final count = tester.widget<Text>(find.text('14'));
      expect(count.style?.fontFamily, 'Vazirmatn');
      expect(tester.takeException(), isNull);
    }, () => MockClient((request) async {
          if (request.url.path == '/help/api/lab/stats') {
            return http.Response(
              jsonEncode({
                'ok': true,
                'lab_id': 21,
                'total_sessions': 14,
                'solved_sessions': 14,
                'total_duration_sec': 19800,
                'month_sessions': 5,
                'month_duration_sec': 5400,
                'last_support_at': '2026-12-13T10:00:00Z',
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{"ok":false}', 404);
        }));
  });

  testWidgets('lab pane hides support summary when disabled by super-admin',
      (tester) async {
    platformFFI.setBindingForTesting(_Binding());
    final previousName = StaffAuth.labName;
    final previousId = StaffAuth.labId;
    addTearDown(() {
      StaffAuth.labName = previousName;
      StaffAuth.labId = previousId;
    });
    StaffAuth.labName = 'آزمایشگاه پارسه';
    StaffAuth.labId = '0021';

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: MyTheme.pardisTheme,
        home: const Scaffold(body: LabNamePane()),
      ));
      await tester.pumpAndSettle();

      expect(find.text('آزمایشگاه پارسه'), findsOneWidget);
      expect(find.text('Parsipol support summary'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => MockClient((request) async {
          return http.Response('{"ok":false,"error":"disabled"}', 403);
        }));
  });

  testWidgets(
      'lab support summary renders full duration, date, and empty state without ellipsis',
      (tester) async {
    platformFFI.setBindingForTesting(_Binding());
    final previousName = StaffAuth.labName;
    final previousId = StaffAuth.labId;
    addTearDown(() {
      StaffAuth.labName = previousName;
      StaffAuth.labId = previousId;
    });
    StaffAuth.labName = 'پارسه تهران';
    StaffAuth.labId = '0021';

    final scenarios = [
      (
        size: const Size(900, 760),
        theme: MyTheme.pardisTheme,
        payload: {
          'ok': true,
          'lab_id': 21,
          'total_sessions': 27,
          'solved_sessions': 27,
          'total_duration_sec': 42540,
          'month_sessions': 22,
          'month_duration_sec': 30000,
          'last_support_at': '2026-12-14T10:00:00Z',
        },
        expectedValueSubstr: '49',
      ),
      (
        size: const Size(360, 760),
        theme: MyTheme.pardisDarkTheme,
        payload: {
          'ok': true,
          'lab_id': 21,
          'total_sessions': 0,
          'solved_sessions': 0,
          'total_duration_sec': 0,
          'month_sessions': 0,
          'month_duration_sec': 0,
          'last_support_at': null,
        },
        expectedValueSubstr: 'No sessions yet',
      ),
    ];

    for (final s in scenarios) {
      tester.view.physicalSize = s.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          theme: s.theme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: LabNamePane()),
          ),
        ));
        await tester.pumpAndSettle();

        final valWidget =
            tester.widget<Text>(find.textContaining(s.expectedValueSubstr));
        expect(valWidget.overflow, isNull);
        expect(valWidget.softWrap, isTrue);
        expect(tester.takeException(), isNull);
      }, () => MockClient((request) async {
            if (request.url.path == '/help/api/lab/stats') {
              return http.Response(
                jsonEncode(s.payload),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }
            return http.Response('{"ok":false}', 404);
          }));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
