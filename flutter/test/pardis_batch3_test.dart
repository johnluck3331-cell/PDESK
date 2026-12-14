import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/help_history.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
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

  testWidgets('Who is online supports search and staff/lab filters',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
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

        await tester.tap(find.text('Who is online'));
        await tester.pumpAndSettle();

        expect(find.text('Bob Online'), findsOneWidget);
        expect(find.text('Parseh Lab'), findsOneWidget);

        await tester.tap(find.text('Labs').first);
        await tester.pumpAndSettle();
        expect(find.text('Parseh Lab'), findsOneWidget);
        expect(find.text('Bob Online'), findsNothing);

        await tester.tap(find.text('All').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'parseh');
        await tester.pumpAndSettle();
        expect(find.text('Parseh Lab'), findsOneWidget);
        expect(find.text('Bob Online'), findsNothing);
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
              return _json({'ok': true, 'requests': []});
            case '/help/api/presence':
              return _json({
                'ok': true,
                'staff': [
                  {'username': 'bob', 'full_name': 'Bob Online', 'online': true},
                ],
                'labs': [
                  {'id': 21, 'name': 'Parseh Lab', 'online': true},
                ],
              });
            default:
              return _json({'ok': false}, 404);
          }
        }));
  });

  testWidgets('HelpHistoryView quick filter pills filter sessions cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      try {
        await tester.pumpWidget(MaterialApp(
          theme: MyTheme.pardisTheme,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: HelpHistoryView(),
            ),
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.text('PC-Open'), findsOneWidget);
        expect(find.text('PC-Noted'), findsOneWidget);
        expect(find.text('PC-NoNote'), findsOneWidget);

        await tester.tap(find.text('With note'));
        await tester.pumpAndSettle();
        expect(find.text('PC-Noted'), findsOneWidget);
        expect(find.text('PC-NoNote'), findsNothing);

        await tester.tap(find.text('Needs note'));
        await tester.pumpAndSettle();
        expect(find.text('PC-Noted'), findsNothing);
        expect(find.text('PC-NoNote'), findsOneWidget);

        await tester.tap(find.text('In progress').first);
        await tester.pumpAndSettle();
        expect(find.text('PC-Open'), findsOneWidget);
        expect(find.text('PC-Noted'), findsNothing);

        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        expect(find.text('PC-Open'), findsOneWidget);
        expect(find.text('PC-Noted'), findsOneWidget);
        expect(find.text('PC-NoNote'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }, () => MockClient((req) async {
          if (req.url.path == '/help/api/history/list') {
            return _json({
              'ok': true,
              'items': [
                {
                  'hid': 1,
                  'id': '111111111',
                  'name': 'PC-Open',
                  'ip': '192.0.2.1',
                  'accepted_by': 'alice',
                  'accepted_at': '2026-11-12T10:00:00Z',
                  'open': true,
                  'admin_note': '',
                },
                {
                  'hid': 2,
                  'id': '222222222',
                  'name': 'PC-Noted',
                  'ip': '192.0.2.2',
                  'accepted_by': 'alice',
                  'accepted_at': '2026-11-12T09:00:00Z',
                  'duration_sec': 120,
                  'open': false,
                  'admin_note': 'Fixed DNS',
                },
                {
                  'hid': 3,
                  'id': '333333333',
                  'name': 'PC-NoNote',
                  'ip': '192.0.2.3',
                  'accepted_by': 'alice',
                  'accepted_at': '2026-11-12T08:00:00Z',
                  'duration_sec': 90,
                  'open': false,
                  'admin_note': '',
                },
              ],
              'more': false,
              'stats': {'today': 3, 'month': 3, 'open': 1},
            });
          }
          return _json({'ok': false}, 404);
        }));
  });

  testWidgets('showHistoryEntryDialog fits narrow RTL mobile screen',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showHistoryEntryDialog(context, {
                'hid': 1,
                'id': '123456789',
                'name': 'Lab PC',
                'ip': '192.0.2.10',
                'lab_name': 'پارسه',
                'lab_id': 21,
                'accepted_by': 'alice',
                'accepted_at': '2026-11-12T10:00:00Z',
                'duration_sec': 180,
                'open': false,
                'admin_note': 'OK',
              }),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Lab PC'), findsOneWidget);
    expect(find.text('123456789'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'HelpHistoryView omits empty IP dot, formats peer ID, and clears search',
      (tester) async {
    tester.view.physicalSize = const Size(760, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: MyTheme.pardisTheme,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: HelpHistoryView()),
        ),
      ));
      await tester.pumpAndSettle();

      // Empty IP should not produce a leading middle dot; ID is formatted.
      expect(find.text('479 300 597  ·  gh.habibzadeh'), findsOneWidget);
      // Numeric KPI stays LTR; text duration KPI does not force LTR.
      expect(tester.widget<Text>(find.text('225')).textDirection,
          TextDirection.ltr);
      expect(
          tester.widget<Text>(find.text('Less than a minute')).textDirection,
          isNull);

      // Search clear button appears when typing and clears the field.
      expect(find.byTooltip('Clear'), findsNothing);
      await tester.enterText(find.byType(TextField), 'paz1');
      await tester.pump();
      expect(find.byTooltip('Clear'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byTooltip('Clear'), findsNothing);
      expect(tester.takeException(), isNull);
    },
        () => MockClient((request) async {
              if (request.url.path == '/help/api/history/list') {
                return _json({
                  'ok': true,
                  'items': [
                    {
                      'hid': 10,
                      'id': '479300597',
                      'name': 'paz1',
                      'ip': '',
                      'accepted_by': 'gh.habibzadeh',
                      'accepted_at': '2026-11-12T10:00:00Z',
                      'duration_sec': 120,
                      'open': false,
                      'admin_note': '',
                    },
                  ],
                  'more': false,
                  'stats': {
                    'today': 225,
                    'month': 2704,
                    'open': 1,
                    'avg_wait_sec': 10,
                  },
                });
              }
              return _json({'ok': false}, 404);
            }));
  });
}
