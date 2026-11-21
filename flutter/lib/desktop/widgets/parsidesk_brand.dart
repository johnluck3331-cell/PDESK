import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

// Design tokens for the ParsiDesk interface. New surfaces should take spacing,
// radii, control heights and type from this ladder instead of local numbers.
class PdTokens {
  // Radii: 6 (chips), 10 (small controls), 12 (buttons/inputs), 14 (cards),
  // 22 (hero/peer cards), 999 (pills).
  static const double radiusXs = MyTheme.radiusXs;
  static const double radiusSmall = MyTheme.radiusSmall;
  static const double radiusControl = MyTheme.radiusControl;
  static const double radius = MyTheme.radiusCard;
  static const double radiusLarge = MyTheme.radiusLarge;
  static const double radiusPill = 999;

  // Spacing scale.
  static const double space2 = 2;
  static const double space4 = 4;
  static const double space6 = 6;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space32 = 32;

  // Control heights.
  static const double controlHeightSmall = MyTheme.controlHeightSmall;
  static const double controlHeight = MyTheme.controlHeight;
  static const double controlHeightLarge = 48;

  // The Pardis palette is the only theme whose primary is teal; reading it
  // from the active theme avoids an FFI option lookup in every card build.
  static bool isPardis(BuildContext c) =>
      Theme.of(c).colorScheme.primary == const Color(0xFF12807A);

  static double cardRadius(BuildContext c) =>
      isPardis(c) ? radiusLarge : radius;

  static Color surface(BuildContext c) =>
      _dark(c) ? const Color(0xFF171B23) : Colors.white;
  static Color subtle(BuildContext c) => _dark(c)
      ? const Color(0xFF1F2530)
      : isPardis(c)
          ? const Color(0xFFEFECE4)
          : const Color(0xFFF1F5F9);
  static Color border(BuildContext c) => _dark(c)
      ? const Color(0xFF262C38)
      : isPardis(c)
          ? const Color(0xFFE2DED3)
          : const Color(0xFFE5E9F0);
  static Color muted(BuildContext c) => _dark(c)
      ? const Color(0xFF9AA4B5)
      : isPardis(c)
          ? const Color(0xFF5F7078)
          : const Color(0xFF64748B);
  static Color accent(BuildContext c) => _dark(c)
      ? const Color(0xFF5B8DEF)
      : isPardis(c)
          ? const Color(0xFF12807A)
          : MyTheme.accent;
  static Color success(BuildContext c) =>
      _dark(c) ? const Color(0xFF34D399) : const Color(0xFF12805C);
  static Color warning(BuildContext c) =>
      _dark(c) ? const Color(0xFFFBBF24) : const Color(0xFFB7791F);
  static Color danger(BuildContext c) =>
      _dark(c) ? const Color(0xFFF87171) : const Color(0xFFC0392B);

  // Type scale. 20/16/14/12 covers page titles, section titles, body and
  // captions; everything else is a deliberate variant of one of these.
  static TextStyle pageTitle(BuildContext c) => TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      color: Theme.of(c).textTheme.titleLarge?.color);
  static TextStyle sectionTitle(BuildContext c) => TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: Theme.of(c).textTheme.titleLarge?.color);
  static TextStyle body(BuildContext c) => TextStyle(
      fontSize: 14,
      height: 1.5,
      color: Theme.of(c).textTheme.bodyMedium?.color);
  static TextStyle bodyMuted(BuildContext c) =>
      body(c).copyWith(color: muted(c));
  static TextStyle caption(BuildContext c) =>
      TextStyle(fontSize: 12, height: 1.4, color: muted(c));
  static TextStyle label(BuildContext c) => TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: muted(c));
}

// Rounded neutral surface used for the ID, password and brand blocks.
class PdCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  const PdCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.fromLTRB(PdTokens.space16,
          PdTokens.space12, PdTokens.space12, PdTokens.space12),
      this.margin = const EdgeInsets.fromLTRB(PdTokens.space16,
          PdTokens.space8, PdTokens.space16, PdTokens.space8)});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
        border: Border.all(color: PdTokens.border(context)),
        boxShadow: PdTokens.isPardis(context)
            ? const [
                BoxShadow(
                    color: Color(0x1214232A),
                    blurRadius: 24,
                    offset: Offset(0, 8))
              ]
            : null,
      ),
      child: child,
    );
  }
}

// ParsiDesk symbol and name, with a subtle "by ParsiPol" attribution.
class ParsiDeskHeader extends StatelessWidget {
  const ParsiDeskHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    final text = Theme.of(context).textTheme.titleLarge?.color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                  dark
                      ? 'assets/parsidesk-symbol-dark.png'
                      : MyTheme.isPardis
                          ? 'assets/parsidesk-symbol-pardis.png'
                          : 'assets/parsidesk-symbol.png',
                  width: 34,
                  height: 34,
                  filterQuality: FilterQuality.medium),
              const SizedBox(width: 10),
              Text('ParsiDesk',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: text)),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => launchUrl(Uri.parse('https://parsipol.com')),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                      dark
                          ? 'assets/parsipol-symbol-dark.png'
                          : 'assets/parsipol-symbol.png',
                      width: 14,
                      height: 14),
                  const SizedBox(width: 6),
                  Text(translate('Made by Parsipol'),
                      style: TextStyle(
                          fontSize: 12, color: PdTokens.muted(context))),
                ],
              ),
            ),
          ),
          InkWell(
            onTap: () =>
                launchUrl(Uri.parse('https://desk.parsipol.com/#guide')),
            child: Text(translate('Usage guide'),
                style: TextStyle(
                    fontSize: 12,
                    color: PdTokens.accent(context),
                    fontWeight: FontWeight.w500)),
          ).marginOnly(top: 2),
        ],
      ),
    );
  }
}

// Small ParsiPol mark for the bottom corner of the main window.
class ParsiPolCornerMark extends StatelessWidget {
  const ParsiPolCornerMark({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    return InkWell(
      onTap: () => launchUrl(Uri.parse('https://parsipol.com')),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            Image.asset(
                dark
                    ? 'assets/parsipol-symbol-dark.png'
                    : 'assets/parsipol-symbol.png',
                width: 18,
                height: 18),
            const SizedBox(width: 6),
            Text('ParsiPol',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: dark
                        ? const Color(0xFFF5F7FA)
                        : const Color(0xFF10243F))),
          ],
        ),
      ),
    );
  }
}
