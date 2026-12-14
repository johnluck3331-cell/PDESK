import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/admin_ops.dart';
import 'package:flutter_hbb/common/widgets/help_history.dart';
import 'package:flutter_hbb/common/widgets/lab_pane.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _TestBinding extends Fake implements RustdeskImpl {
  final localOptions = <String, String>{};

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
  Future<String> mainGetMyId({dynamic hint}) async => '77361522';
}

void main() {
  late _TestBinding binding;

  setUp(() {
    binding = _TestBinding();
    platformFFI.setBindingForTesting(binding);
  });

  tearDown(() {
    HelpApi.token = null;
    HelpApi.adminName = null;
    HelpApi.isGodAdmin = false;
    StaffAuth.username = '';
    StaffAuth.fullName = '';
    StaffAuth.role = '';
    StaffAuth.mode = 'staff';
    StaffAuth.labId = '';
    StaffAuth.labName = '';
    StaffAuth.helpToken = '';
    StaffAuth.helpAdminName = '';
    StaffAuth.isGodAdmin = false;
    StaffAuth.loggedIn.value = false;
    stateGlobal.videoConnCount.value = 0;
  });

  group('Ticket category pills', () {
    test('toggleTicketCategoryPrefix adds, replaces, and removes tags', () {
      expect(
        toggleTicketCategoryPrefix('', 'Printer / Label'),
        '[Printer / Label] ',
      );
      expect(
        toggleTicketCategoryPrefix('Paper jam', 'Printer / Label'),
        '[Printer / Label] Paper jam',
      );
      expect(
        toggleTicketCategoryPrefix(
            '[Printer / Label] Paper jam', 'Network & Server'),
        '[Network & Server] Paper jam',
      );
      expect(
        toggleTicketCategoryPrefix(
            '[Network & Server] Paper jam', 'Network & Server'),
        'Paper jam',
      );
    });

    testWidgets('showHistoryEntryDialog shows category pills only when editable',
        (tester) async {
      final item = {
        'hid': 10,
        'id': '123456789',
        'name': 'Lab PC',
        'ip': '10.0.0.5',
        'accepted_by': 'alice',
        'accepted_at': '2026-12-14T10:00:00Z',
        'ended_at': '2026-12-14T10:05:00Z',
        'duration_sec': 300,
        'admin_note': '',
      };

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () =>
                  showHistoryEntryDialog(context, item, justEnded: true),
              child: const Text('Open'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Printer / Label'), findsOneWidget);
      await tester.tap(find.text('Printer / Label'));
      await tester.pump();
      final tf = tester.widget<TextField>(find.byType(TextField));
      expect(tf.controller?.text, '[Printer / Label] ');

      // Close and open readOnly
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () =>
                  showHistoryEntryDialog(context, item, readOnly: true),
              child: const Text('OpenRO'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('OpenRO'));
      await tester.pumpAndSettle();
      expect(find.text('Printer / Label'), findsNothing);
    });
  });

  group('Lab copy support info & live refresh', () {
    test('formatLabSupportInfo formats all non-empty fields', () {
      final text = formatLabSupportInfo(
        labName: 'Mashhad Lab',
        labId: '0024',
        peerId: '77361522',
        password: '7iwk9r',
      );
      expect(text, contains('Mashhad Lab'));
      expect(text, contains('0024'));
      expect(text, contains('77 361 522'));
      expect(text, contains('7iwk9r'));
    });

    testWidgets(
        'LabNamePane shows Copy support info and refreshes when videoConnCount drops 1 -> 0',
        (tester) async {
      StaffAuth.mode = 'lab';
      StaffAuth.labId = '24';
      StaffAuth.labName = 'Mashhad Lab';
      var statsCalls = 0;

      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: LabNamePane()),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Copy support info'), findsOneWidget);
        expect(statsCalls, 1);

        // Simulate active support connection then disconnect
        stateGlobal.videoConnCount.value = 1;
        await tester.pump();
        stateGlobal.videoConnCount.value = 0;
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pumpAndSettle();

        expect(statsCalls, 2);
      }, () => MockClient((req) async {
            if (req.url.path.endsWith('/lab/stats')) {
              statsCalls++;
              return http.Response(
                jsonEncode({
                  'ok': true,
                  'sessions_count': statsCalls,
                  'total_duration_sec': 600 * statsCalls,
                  'sessions_30d': statsCalls,
                  'last_support_at': '2026-12-14T10:00:00Z',
                }),
                200,
              );
            }
            return http.Response('not found', 404);
          }));
    });
  });

  group('PdAnnouncementBanner', () {
    testWidgets('shows banner and hides on dismiss, collapses silently on 404',
        (tester) async {
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: PdAnnouncementBanner(role: 'lab')),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Server update tonight'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Server update tonight'), findsNothing);

        // 404 collapses silently
        await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: PdAnnouncementBanner(role: 'staff')),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Server update tonight'), findsNothing);
      }, () => MockClient((req) async {
            if (req.url.path.endsWith('/announcement/lab')) {
              return http.Response(
                jsonEncode({
                  'ok': true,
                  'announcement': {
                    'message': 'Server update tonight',
                    'audience': 'lab',
                    'level': 'warning',
                    'updated_at': '2026-12-14T12:00:00Z',
                  },
                }),
                200,
              );
            }
            return http.Response('not found', 404);
          }));
    });
  });

  group('NetworkAdminPanel Super/God Admin controls', () {
    MockClient buildAdminMock({bool isGod = false}) {
      return MockClient((req) async {
        final p = req.url.path;
        if (p.endsWith('/features')) {
          return http.Response(
            jsonEncode({
              'ok': true,
              'is_god_admin': isGod,
              'features': {
                'support_queue': true,
                'history': true,
                'online': true,
                'staff_profiles': true,
              },
            }),
            200,
          );
        }
        if (p.endsWith('/list')) {
          return http.Response(jsonEncode({'ok': true, 'requests': []}), 200);
        }
        return http.Response('not found', 404);
      });
    }

    testWidgets(
        'shows System health & Announcement for Super Admin & God Admin, hides for ordinary staff',
        (tester) async {
      // 1) Ordinary staff
      HelpApi.token = 'tok-alice';
      HelpApi.adminName = 'alice';
      HelpApi.isGodAdmin = false;
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: NetworkAdminPanel(dashboard: true)),
        ));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.notifications_active_outlined), findsOneWidget);
        expect(find.byIcon(Icons.monitor_heart_outlined), findsNothing);
        expect(find.byIcon(Icons.campaign_rounded), findsNothing);
      }, () => buildAdminMock(isGod: false));

      // 2) Super Admin (m.ghiasi)
      await tester.pumpWidget(const SizedBox.shrink());
      HelpApi.adminName = 'm.ghiasi';
      HelpApi.isGodAdmin = false;
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: NetworkAdminPanel(dashboard: true)),
        ));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.monitor_heart_outlined), findsOneWidget);
        expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
      }, () => buildAdminMock(isGod: false));

      // 3) God Admin (karamian)
      await tester.pumpWidget(const SizedBox.shrink());
      HelpApi.adminName = 'karamian';
      HelpApi.isGodAdmin = true;
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: NetworkAdminPanel(dashboard: true)),
        ));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.monitor_heart_outlined), findsOneWidget);
        expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
      }, () => buildAdminMock(isGod: true));
    });

    testWidgets(
        'NetworkAdminPanel renders cleanly at 360px narrow RTL dark mode for Super Admin',
        (tester) async {
      HelpApi.token = 'tok-super';
      HelpApi.adminName = 'm.ghiasi';
      HelpApi.isGodAdmin = false;
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          theme: MyTheme.pardisDarkTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SizedBox(
                width: 360,
                height: 700,
                child: NetworkAdminPanel(dashboard: true),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.monitor_heart_outlined), findsOneWidget);
        expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => buildAdminMock(isGod: false));
    });
  });

  group('About page & v1.7 changelog (Light & Dark RTL)', () {
    testWidgets(
        'ParsiDeskAboutView renders cleanly in Light and Dark RTL with curated v1.7 highlights and no God Admin mention',
        (tester) async {
      for (final theme in [MyTheme.pardisTheme, MyTheme.pardisDarkTheme]) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ParsiDeskAboutView(
                license: 'GPL-3.0',
                buildDate: '2026-12-14',
                fingerprint: 'abc123def456',
                myId: '77361522',
                version: '1.7.0',
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.text('v1.7'), findsOneWidget);
        expect(find.text('77 361 522'), findsOneWidget);
        for (final item in kParsiDeskWhatsNew) {
          expect(find.text(item.$2), findsOneWidget);
          expect(item.$2.toLowerCase(), isNot(contains('god')));
        }
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
        'System health and Announcement dialogs render cleanly in Dark theme',
        (tester) async {
      HelpApi.token = 'tok-super';
      HelpApi.adminName = 'm.ghiasi';
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          theme: MyTheme.pardisDarkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showSystemHealthDialog(context),
                    child: const Text('Health'),
                  ),
                  ElevatedButton(
                    onPressed: () => showAnnouncementManagerDialog(context),
                    child: const Text('Announce'),
                  ),
                ],
              ),
            ),
          ),
        ));

        await tester.tap(find.text('Health'));
        await tester.pumpAndSettle();
        expect(find.text('OK (42 ms)'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Announce'));
        await tester.pumpAndSettle();
        expect(find.text('Publish announcement'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => MockClient((req) async {
            if (req.url.path.endsWith('/system/health')) {
              return http.Response(
                jsonEncode({
                  'ok': true,
                  'db_size_bytes': 2097152,
                  'history_count': 120,
                  'queue_waiting': 2,
                  'queue_claimed': 1,
                  'online_staff': 5,
                  'online_labs': 14,
                  'soap_ok': true,
                  'soap_ms': 42,
                }),
                200,
              );
            }
            if (req.url.path.endsWith('/announcement/manage')) {
              return http.Response(
                jsonEncode({'ok': true, 'announcement': null}),
                200,
              );
            }
            return http.Response('not found', 404);
          }));
    });
  });
}
