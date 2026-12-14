import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/lab_pane.dart';
import 'package:flutter_hbb/common/widgets/staff_login.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
}

void main() {
  setUp(() {
    platformFFI.setBindingForTesting(_Binding());
  });

  testWidgets('StaffLoginPage lab PIN boxes accept digits and Escape goes back',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: const StaffLoginPage(),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Labs'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Enter your 4-digit Lab ID'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '025');
    await tester.pump();
    expect(find.text('0'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Parsipol staff'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PdAccountPill shows identity and triggers Settings/Logout menu',
      (tester) async {
    var openedSettings = false;
    var loggedOut = false;

    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: Scaffold(
        body: SizedBox(
          width: 280,
          child: PdAccountPill(
            title: 'علی رضایی',
            subtitle: 'Support',
            isLab: false,
            onOpenSettings: () => openedSettings = true,
            onLogout: () => loggedOut = true,
          ),
        ),
      ),
    ));

    expect(find.text('علی رضایی'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);

    await tester.tap(find.text('علی رضایی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(openedSettings, isTrue);

    await tester.tap(find.text('علی رضایی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LabNamePane renders cleanly in Pardis RTL on narrow screens',
      (tester) async {
    tester.view.physicalSize = const Size(380, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prevName = StaffAuth.labName;
    final prevId = StaffAuth.labId;
    addTearDown(() {
      StaffAuth.labName = prevName;
      StaffAuth.labId = prevId;
    });
    StaffAuth.labName = 'آزمایشگاه پاتوبیولوژی پارسه تهران';
    StaffAuth.labId = '0021';

    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: LabNamePane()),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('آزمایشگاه پاتوبیولوژی پارسه تهران'), findsOneWidget);
    expect(find.text('0021'), findsOneWidget);
    expect(find.byType(PdCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
