import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
import 'package:flutter_hbb/common/widgets/parsidesk_update.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';

  @override
  String mainGetNewVersion({dynamic hint}) => '1.6.0';
}

http.Response _json(Map<String, dynamic> data, [int status = 200]) =>
    http.Response(jsonEncode(data), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  setUp(() {
    platformFFI.setBindingForTesting(_Binding());
    StaffAuth.loggedIn.value = true;
    StaffAuth.mode = 'staff';
    StaffAuth.username = 'alice';
    StaffAuth.fullName = 'Alice Staff';
    HelpApi.token = 'test-token';
    HelpApi.adminName = 'alice';
  });

  tearDown(() {
    HelpApi.token = null;
    HelpApi.adminName = null;
    StaffAuth.loggedIn.value = false;
  });

  testWidgets('ParsideskUpdateCard renders version badge cleanly in Pardis RTL',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(12),
            child: ParsideskUpdateCard(
                updateUrl: 'https://desk.parsipol.com/members/'),
          ),
        ),
      ),
    ));

    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('1.6.0'), findsOneWidget);
    expect(tester.widget<Text>(find.text('1.6.0')).textDirection,
        TextDirection.ltr);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Support Queue, Who is online, and History have pull-to-refresh',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      try {
        await tester.pumpWidget(MaterialApp(
          theme: MyTheme.pardisTheme,
          home: Scaffold(
            body: NetworkAdminPanel(
              dashboard: true,
              onOpenConnections: () {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(RefreshIndicator), findsOneWidget);

        await tester.tap(find.text('Who is online'));
        await tester.pumpAndSettle();
        expect(find.byType(RefreshIndicator), findsOneWidget);

        await tester.tap(find.text('Support history'));
        await tester.pumpAndSettle();
        expect(find.byType(RefreshIndicator), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }, () => MockClient((req) async {
          switch (req.url.path) {
            case '/help/api/features':
              return _json({
                'ok': true,
                'features': {
                  'support_queue': true,
                  'history': true,
                  'online': true,
                }
              });
            case '/help/api/list':
              return _json({
                'ok': true,
                'requests': [
                  {
                    'id': '123456789',
                    'name': 'Lab PC',
                    'status': 'waiting',
                    'ip': '192.0.2.10',
                    'waiting_sec': 120,
                  }
                ]
              });
            case '/help/api/presence':
              return _json({
                'ok': true,
                'staff': [
                  {'username': 'bob', 'full_name': 'Bob', 'online': true},
                ],
                'labs': [],
              });
            case '/help/api/history/list':
              return _json({
                'ok': true,
                'items': [
                  {
                    'hid': 1,
                    'id': '123456789',
                    'name': 'Lab PC',
                    'ip': '192.0.2.10',
                    'accepted_by': 'alice',
                    'accepted_at': '2026-11-12T10:00:00Z',
                    'duration_sec': 60,
                    'open': false,
                  }
                ],
                'more': false,
                'stats': {'today': 1, 'month': 1},
              });
            default:
              return _json({'ok': false}, 404);
          }
        }));
  });

  testWidgets('menuPositionFromOffset anchors RTL popup menus at cursor',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SizedBox.expand()),
      ),
    ));

    final rect = menuPositionFromOffset(
      tester.element(find.byType(Scaffold)),
      const Offset(260, 320),
    );
    expect(rect.left, 260);
    expect(rect.top, 320);
    expect(rect.right, 740);
    expect(rect.bottom, 380);
  });
}
