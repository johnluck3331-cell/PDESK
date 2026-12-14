import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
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

const _features = {
  'support_queue': true,
  'history': true,
  'online': true,
  'staff_profiles': true,
  'support_requests': true,
  'staff_approval': true,
};

http.Response _reply(Map<String, dynamic> data, [int status = 200]) =>
    http.Response(jsonEncode(data), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

Widget _host(Widget child, {bool rtl = false, double scale = 1}) => MaterialApp(
      theme: MyTheme.pardisTheme,
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: child),
          ),
        ),
      ),
    );

void _resetAuth() {
  HelpApi.token = null;
  HelpApi.adminName = null;
  StaffAuth.loggedIn.value = false;
  StaffAuth.username = '';
  StaffAuth.fullName = '';
  StaffAuth.role = '';
  StaffAuth.mode = 'staff';
  StaffAuth.labId = '';
  StaffAuth.labName = '';
  StaffAuth.helpToken = '';
  StaffAuth.helpAdminName = '';
}

void main() {
  setUp(() {
    _resetAuth();
    platformFFI.setBindingForTesting(_Binding());
    StaffAuth.loggedIn.value = true;
    StaffAuth.username = 'alice';
    StaffAuth.fullName = 'Alice Support';
    HelpApi.token = 'test-staff-token';
    HelpApi.adminName = 'alice';
  });
  tearDown(_resetAuth);

  testWidgets(
      'Staff tab shows team KPIs, per-staff detail page, labs breakdown, and self-only profile editor',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    String aliceTitle = 'Senior Support';
    Map<String, dynamic>? lastSavedProfile;

    Map<String, dynamic> overviewPayload() => {
          'ok': true,
          'range': '30d',
          'me': 'alice',
          'team_summary': {
            'total_staff': 2,
            'online_staff': 1,
            'total_tickets': 15,
            'solved_tickets': 14,
            'open_tickets': 1,
            'total_duration_sec': 14400,
            'total_labs': 6,
          },
          'staff': [
            {
              'username': 'alice',
              'full_name': 'Alice Support',
              'role': 'Support',
              'online': true,
              'is_me': true,
              'profile': {
                'display_title': aliceTitle,
                'specialty': 'Network & Printers',
                'phone_ext': '104',
                'shift': '08:00 - 17:00',
                'bio': 'Helping labs',
                'avatar': '',
                'updated_at': '',
              },
              'stats': {
                'tickets_total': 10,
                'tickets_solved': 9,
                'tickets_open': 1,
                'tickets_from_queue': 7,
                'tickets_direct': 3,
                'total_duration_sec': 10800,
                'labs_count': 4,
              },
            },
            {
              'username': 'bob',
              'full_name': 'Bob Network',
              'role': 'Network',
              'online': false,
              'is_me': false,
              'profile': {
                'display_title': 'Network Specialist',
                'specialty': 'Servers',
                'phone_ext': '108',
                'shift': '',
                'bio': '',
                'avatar': '',
                'updated_at': '',
              },
              'stats': {
                'tickets_total': 5,
                'tickets_solved': 5,
                'tickets_open': 0,
                'tickets_from_queue': 5,
                'tickets_direct': 0,
                'total_duration_sec': 3600,
                'labs_count': 2,
              },
            },
          ],
        };

    Map<String, dynamic> detailPayload(String u) => {
          'ok': true,
          'range': '30d',
          'staff': {
            'username': u,
            'full_name': u == 'alice' ? 'Alice Support' : 'Bob Network',
            'role': 'Support',
            'online': u == 'alice',
            'is_me': u == 'alice',
            'profile': {
              'display_title': u == 'alice' ? aliceTitle : 'Network Specialist',
              'specialty': u == 'alice' ? 'Network & Printers' : 'Servers',
              'phone_ext': u == 'alice' ? '104' : '108',
              'shift': '08:00 - 17:00',
              'bio': u == 'alice' ? 'Helping labs' : '',
              'avatar': '',
              'updated_at': '',
            },
          },
          'stats': {
            'tickets_total': 10,
            'tickets_solved': 9,
            'tickets_open': 1,
            'tickets_from_queue': 7,
            'tickets_direct': 3,
            'total_duration_sec': 10800,
            'avg_duration_sec': 1200,
            'labs_count': 2,
            'with_note_count': 6,
          },
          'labs': [
            {
              'lab_id': 101,
              'lab_name': 'Pars Lab Tehran',
              'peer_id': '123456789',
              'sessions_count': 4,
              'solved_count': 4,
              'open_count': 0,
              'total_duration_sec': 7200,
              'last_at': '2026-12-13T10:00:00Z',
            },
          ],
          'daily_hours': [
            {'day_iso': '2026-12-07T00:00:00Z', 'duration_sec': 0, 'tickets': 0},
            {'day_iso': '2026-12-08T00:00:00Z', 'duration_sec': 1800, 'tickets': 2},
            {'day_iso': '2026-12-09T00:00:00Z', 'duration_sec': 0, 'tickets': 0},
            {'day_iso': '2026-12-10T00:00:00Z', 'duration_sec': 3600, 'tickets': 3},
            {'day_iso': '2026-12-11T00:00:00Z', 'duration_sec': 1200, 'tickets': 1},
            {'day_iso': '2026-12-12T00:00:00Z', 'duration_sec': 2400, 'tickets': 2},
            {'day_iso': '2026-12-13T00:00:00Z', 'duration_sec': 1800, 'tickets': 2},
          ],
          'sessions': [
            {
              'hid': 99,
              'id': '123456789',
              'name': 'Reception PC',
              'lab_id': 101,
              'lab_name': 'Pars Lab Tehran',
              'accepted_by': u,
              'accepted_at': '2026-12-13T10:00:00Z',
              'duration_sec': 1800,
              'admin_note': 'Printer driver fixed',
              'open': false,
            },
          ],
          'more': false,
        };

    await http.runWithClient(() async {
      try {
        await tester.pumpWidget(_host(NetworkAdminPanel(
          dashboard: true,
          onOpenConnections: () {},
        )));
        await tester.pumpAndSettle();

        expect(find.byType(ChoiceChip), findsNWidgets(4));
        expect(find.text('Staff'), findsOneWidget);

        await tester.tap(find.text('Staff'));
        await tester.pumpAndSettle();

        expect(find.text('Alice Support'), findsWidgets);
        expect(find.text('Bob Network'), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);

        // Open colleague's detail page -> Edit profile must NOT appear
        await tester.tap(find.text('Bob Network'));
        await tester.pumpAndSettle();
        expect(find.text('Pars Lab Tehran'), findsOneWidget);
        expect(find.text('Last 7 days activity'), findsOneWidget);
        expect(find.text('Edit profile'), findsNothing);

        // Go back and open own detail page -> Edit profile MUST appear
        await tester.tap(find.text('Back to staff'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Alice Support').last);
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsOneWidget);

        // Switch to Ticket log sub-tab
        await tester.tap(find.textContaining('Ticket log'));
        await tester.pumpAndSettle();
        expect(find.text('Printer driver fixed'), findsOneWidget);

        // Open Edit profile dialog and save new title
        await tester.tap(find.text('Edit profile'));
        await tester.pumpAndSettle();
        final titleField = find.widgetWithText(TextField, 'Senior Support');
        await tester.enterText(titleField, 'Lead Support');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(lastSavedProfile?['display_title'], 'Lead Support');
        expect(find.textContaining('Lead Support'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }, () => MockClient((request) async {
          switch (request.url.path) {
            case '/help/api/features':
              return _reply({'ok': true, 'features': _features});
            case '/help/api/list':
              return _reply({'ok': true, 'requests': []});
            case '/help/api/staff/overview':
              return _reply(overviewPayload());
            case '/help/api/staff/detail':
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              return _reply(detailPayload(body['username'] as String));
            case '/help/api/staff/profile':
              lastSavedProfile =
                  jsonDecode(request.body) as Map<String, dynamic>;
              aliceTitle =
                  (lastSavedProfile!['display_title'] as String?) ?? aliceTitle;
              return _reply({
                'ok': true,
                'profile': {
                  'display_title': aliceTitle,
                  'specialty': 'Network & Printers',
                  'phone_ext': '104',
                  'shift': '08:00 - 17:00',
                  'bio': 'Helping labs',
                  'avatar': '',
                  'updated_at': '2026-12-13T12:00:00Z',
                },
              });
            default:
              return _reply({'ok': false}, 404);
          }
        }));
  });

  testWidgets('Staff tab renders cleanly in narrow RTL at 1.3x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      try {
        await tester.pumpWidget(_host(
          NetworkAdminPanel(dashboard: true, onOpenConnections: () {}),
          rtl: true,
          scale: 1.3,
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Staff'));
        await tester.pumpAndSettle();
        expect(find.text('Alice Support'), findsWidgets);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }, () => MockClient((request) async {
          switch (request.url.path) {
            case '/help/api/features':
              return _reply({'ok': true, 'features': _features});
            case '/help/api/list':
              return _reply({'ok': true, 'requests': []});
            case '/help/api/staff/overview':
              return _reply({
                'ok': true,
                'range': '30d',
                'me': 'alice',
                'team_summary': {
                  'total_staff': 1,
                  'online_staff': 1,
                  'total_tickets': 2,
                  'solved_tickets': 2,
                  'open_tickets': 0,
                  'total_duration_sec': 3600,
                  'total_labs': 1,
                },
                'staff': [
                  {
                    'username': 'alice',
                    'full_name': 'Alice Support',
                    'role': 'Support',
                    'online': true,
                    'is_me': true,
                    'profile': {'display_title': 'Support', 'avatar': ''},
                    'stats': {
                      'tickets_total': 2,
                      'tickets_solved': 2,
                      'tickets_open': 0,
                      'total_duration_sec': 3600,
                      'labs_count': 1,
                    },
                  },
                ],
              });
            default:
              return _reply({'ok': false}, 404);
          }
        }));
  });
}
