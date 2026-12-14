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

  // Both Pardis Light (#12807A) and Pardis Dark (#2BB5AC) use Persian teal;
  // reading it from the active theme avoids an FFI option lookup in build().
  static bool isPardis(BuildContext c) {
    final p = Theme.of(c).colorScheme.primary;
    return p == const Color(0xFF12807A) || p == const Color(0xFF2BB5AC);
  }

  static double cardRadius(BuildContext c) =>
      isPardis(c) ? radiusLarge : radius;

  static Color surface(BuildContext c) =>
      _dark(c) ? const Color(0xFF132026) : Colors.white;
  static Color subtle(BuildContext c) => _dark(c)
      ? const Color(0xFF192A31)
      : isPardis(c)
          ? const Color(0xFFEFECE4)
          : const Color(0xFFF1F5F9);
  static Color border(BuildContext c) => _dark(c)
      ? const Color(0xFF233840)
      : isPardis(c)
          ? const Color(0xFFE2DED3)
          : const Color(0xFFE5E9F0);
  static Color muted(BuildContext c) => _dark(c)
      ? const Color(0xFF8FA6AE)
      : isPardis(c)
          ? const Color(0xFF5F7078)
          : const Color(0xFF64748B);
  static Color accent(BuildContext c) => _dark(c)
      ? const Color(0xFF2BB5AC)
      : isPardis(c)
          ? const Color(0xFF12807A)
          : MyTheme.accent;
  /// High-contrast solid teal fill for active pills/buttons carrying white text.
  static Color accentFill(BuildContext c) =>
      _dark(c) ? const Color(0xFF16958D) : accent(c);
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
            ? [
                BoxShadow(
                    color: _dark(context)
                        ? const Color(0x3D050A0C)
                        : const Color(0x1214232A),
                    blurRadius: 24,
                    offset: const Offset(0, 8))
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
                      : PdTokens.isPardis(context)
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
                        ? const Color(0xFFEAF1F2)
                        : const Color(0xFF10243F))),
          ],
        ),
      ),
    );
  }
}


/// Compact signed-in identity pill for the desktop sidebar, with quick
/// Settings and Logout actions.
class PdAccountPill extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isLab;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onLogout;

  const PdAccountPill({
    super.key,
    required this.title,
    this.subtitle = '',
    required this.isLab,
    this.onOpenSettings,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final muted = PdTokens.muted(context);
    final danger = PdTokens.danger(context);
    final hasMenu = onOpenSettings != null || onLogout != null;
    final body = Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(PdTokens.radiusControl),
        border: Border.all(color: PdTokens.border(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isLab ? Icons.science_rounded : Icons.support_agent_rounded,
              size: 18,
              color: accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    textDirection: isLab ? TextDirection.ltr : null,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
              ],
            ),
          ),
          if (hasMenu)
            Icon(Icons.unfold_more_rounded, size: 18, color: muted),
        ],
      ),
    );
    if (!hasMenu) return body;
    return PopupMenuButton<String>(
      tooltip: '',
      offset: const Offset(0, 48),
      onSelected: (value) {
        if (value == 'settings') {
          onOpenSettings?.call();
        } else if (value == 'logout') {
          onLogout?.call();
        }
      },
      itemBuilder: (_) => [
        if (onOpenSettings != null)
          PopupMenuItem<String>(
            value: 'settings',
            child: Row(children: [
              Icon(Icons.settings_outlined, size: 18, color: muted),
              const SizedBox(width: 10),
              Text(translate('Settings')),
            ]),
          ),
        if (onLogout != null)
          PopupMenuItem<String>(
            value: 'logout',
            child: Row(children: [
              Icon(Icons.logout_rounded, size: 18, color: danger),
              const SizedBox(width: 10),
              Text(translate('Logout'), style: TextStyle(color: danger)),
            ]),
          ),
      ],
      child: body,
    );
  }
}

/// Sleek animated Light/Dark pill switch for the ParsiDesk top window bar.
class PdThemeToggle extends StatefulWidget {
  final ValueChanged<bool>? onChanged;
  final bool compact;

  const PdThemeToggle({
    super.key,
    this.onChanged,
    this.compact = false,
  });

  @override
  State<PdThemeToggle> createState() => _PdThemeToggleState();
}

class _PdThemeToggleState extends State<PdThemeToggle> {
  bool _hovered = false;

  void _toggle(bool isDark) {
    final nextDark = !isDark;
    if (widget.onChanged != null) {
      widget.onChanged!(nextDark);
    } else {
      MyTheme.changeDarkMode(nextDark ? ThemeMode.dark : ThemeMode.light);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final w = widget.compact ? 46.0 : 50.0;
    final h = widget.compact ? 22.0 : 24.0;
    final thumbSize = widget.compact ? 16.0 : 18.0;
    final iconSize = widget.compact ? 11.5 : 12.5;

    final trackColor =
        isDark ? const Color(0xFF182A31) : const Color(0xFFEDE8DC);
    final borderColor = isDark
        ? (_hovered ? const Color(0xFF2BB5AC) : const Color(0xFF2B4650))
        : (_hovered ? const Color(0xFF12807A) : const Color(0xFFD7D0C0));
    final thumbColor = isDark ? const Color(0xFF2BB5AC) : Colors.white;
    final activeIconColor =
        isDark ? const Color(0xFF0D161A) : const Color(0xFFC68B2C);
    final inactiveIconColor =
        isDark ? const Color(0xFF6F8891) : const Color(0xFF8A979D);

    return Tooltip(
      message: translate(isDark ? 'Parsipol Theme' : 'Parsipol Dark Theme'),
      waitDuration: const Duration(milliseconds: 500),
      child: Semantics(
        button: true,
        toggled: isDark,
        label: translate(isDark ? 'Parsipol Theme' : 'Parsipol Dark Theme'),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggle(isDark),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: w,
              height: h,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 3.5),
                          child: Icon(
                            Icons.wb_sunny_rounded,
                            size: iconSize - 1,
                            color: isDark
                                ? inactiveIconColor
                                : Colors.transparent,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 3.5),
                          child: Icon(
                            Icons.dark_mode_rounded,
                            size: iconSize - 1,
                            color: isDark
                                ? Colors.transparent
                                : inactiveIconColor,
                          ),
                        ),
                      ],
                    ),
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment:
                          isDark ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        width: thumbSize,
                        height: thumbSize,
                        decoration: BoxDecoration(
                          color: thumbColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? const Color(0x40050A0C)
                                  : const Color(0x2214232A),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          isDark
                              ? Icons.dark_mode_rounded
                              : Icons.wb_sunny_rounded,
                          size: iconSize,
                          color: activeIconColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Curated ParsiDesk v1.7 changelog highlights shared by Desktop and Mobile About pages.
const List<(IconData, String)> kParsiDeskWhatsNew = [
  (
    Icons.dark_mode_rounded,
    'Dedicated Pardis dark theme with one-click light/dark toggle',
  ),
  (
    Icons.auto_awesome_rounded,
    'Redesigned interface with seamless switching between support and code connection',
  ),
  (
    Icons.badge_outlined,
    'Staff directory with profiles, solved tickets, hours spent, and lab breakdown',
  ),
  (
    Icons.science_outlined,
    'Live support summary and one-click support info copy on the lab home screen',
  ),
  (
    Icons.notifications_active_outlined,
    'One-tap ticket category tags and sound alerts for new support requests',
  ),
  (
    Icons.dns_outlined,
    'Automatic Parsipol dedicated server connection with live latency indicator',
  ),
  (
    Icons.campaign_rounded,
    'Live staff and lab announcements plus real-time system health monitoring',
  ),
];
