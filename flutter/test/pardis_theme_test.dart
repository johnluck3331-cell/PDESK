import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/pardis_art.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;
}

void main() {
  testWidgets('pardisTheme provides Pardis extensions, input theme, and tokens',
      (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: Builder(builder: (context) {
        captured = context;
        return const Scaffold(body: SizedBox.shrink());
      }),
    ));

    final theme = Theme.of(captured);
    expect(PdTokens.isPardis(captured), isTrue);
    expect(theme.extension<TabbarTheme>(), same(TabbarTheme.pardis));
    expect(theme.extension<ColorThemeExtension>(),
        same(ColorThemeExtension.pardis));
    expect(theme.inputDecorationTheme.filled, isTrue);
    expect(theme.appBarTheme.backgroundColor, const Color(0xFFF6F4EE));
    expect(theme.bottomNavigationBarTheme.selectedItemColor,
        const Color(0xFF12807A));
  });

  testWidgets('ParsiDeskBottomArt renders cleanly without ShaderMask',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: const Scaffold(
        body: SizedBox(
          width: 800,
          height: 220,
          child: ParsiDeskBottomArt(),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byType(RepaintBoundary), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pardisDarkTheme provides dedicated Pardis dark tokens and extensions',
      (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisDarkTheme,
      home: Builder(builder: (context) {
        captured = context;
        return const Scaffold(
          body: Column(children: [
            PdCard(child: Text('Dark Card')),
            SizedBox(width: 600, height: 180, child: ParsiDeskBottomArt()),
          ]),
        );
      }),
    ));
    await tester.pump(const Duration(milliseconds: 50));

    final theme = Theme.of(captured);
    expect(theme.brightness, Brightness.dark);
    expect(PdTokens.isPardis(captured), isTrue);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF0D161A));
    expect(PdTokens.surface(captured), const Color(0xFF132026));
    expect(PdTokens.accent(captured), const Color(0xFF2BB5AC));
    expect(theme.colorScheme.secondary, const Color(0xFFD4AE74));
    expect(theme.extension<TabbarTheme>(), same(TabbarTheme.pardisDark));
    expect(theme.extension<ColorThemeExtension>(),
        same(ColorThemeExtension.pardisDark));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('only Pardis Light (default) and Pardis Dark modes are active', () {
    expect(MyTheme.isPardis, isTrue);
    expect(MyTheme.themeModeFromString('dark'), ThemeMode.dark);
    expect(MyTheme.themeModeFromString('light'), ThemeMode.light);
    expect(MyTheme.themeModeFromString('pardis'), ThemeMode.light);
    expect(MyTheme.themeModeFromString('system'), ThemeMode.light);
    expect(MyTheme.themeModeFromString(''), ThemeMode.light);
    expect(MyTheme.activeLightTheme.scaffoldBackgroundColor,
        const Color(0xFFF6F4EE));
    expect(MyTheme.activeDarkTheme.scaffoldBackgroundColor,
        const Color(0xFF0D161A));
  });

  testWidgets('PdThemeToggle switches between light and dark modes',
      (tester) async {
    platformFFI.setBindingForTesting(_Binding());
    bool? switchedToDark;
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisTheme,
      home: Scaffold(
        body: Center(
          child: PdThemeToggle(onChanged: (v) => switchedToDark = v),
        ),
      ),
    ));
    await tester.tap(find.byType(PdThemeToggle));
    await tester.pumpAndSettle();
    expect(switchedToDark, isTrue);

    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.pardisDarkTheme,
      home: Scaffold(
        body: Center(
          child: PdThemeToggle(onChanged: (v) => switchedToDark = v),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PdThemeToggle));
    await tester.pumpAndSettle();
    expect(switchedToDark, isFalse);
    expect(tester.takeException(), isNull);
  });
}
