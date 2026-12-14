import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart' show translate;
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';

/// Page title block shared by full-window pages (settings and tools).
class PdPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;

  const PdPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const <Widget>[],
    this.padding = const EdgeInsets.fromLTRB(
        PdTokens.space20, PdTokens.space16, PdTokens.space16, PdTokens.space8),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: PdTokens.space8),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(translate(title), style: PdTokens.pageTitle(context)),
                if (subtitle != null) ...[
                  const SizedBox(height: PdTokens.space2),
                  Text(translate(subtitle!), style: PdTokens.caption(context)),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Row(mainAxisSize: MainAxisSize.min, children: actions),
        ],
      ),
    );
  }
}

/// Neutral surface with a title row, used for settings sections and panels.
/// Children stay flush-left because rows bring their own indentation.
class PdSectionCard extends StatelessWidget {
  final String? title;
  final List<Widget> trailing;
  final List<Widget> children;
  final double? width;
  final EdgeInsetsGeometry margin;
  final EdgeInsets titlePadding;
  final double contentRightPadding;
  final bool dense;

  const PdSectionCard({
    super.key,
    this.title,
    this.trailing = const <Widget>[],
    required this.children,
    this.width,
    this.margin = const EdgeInsets.fromLTRB(
        PdTokens.space16, PdTokens.space12, PdTokens.space16, PdTokens.space12),
    this.titlePadding = const EdgeInsets.fromLTRB(
        PdTokens.space16, PdTokens.space12, PdTokens.space12, PdTokens.space4),
    this.contentRightPadding = PdTokens.space16,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final pardis = PdTokens.isPardis(context);
    return Container(
      width: width,
      margin: margin,
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
        border: Border.all(color: PdTokens.border(context)),
        boxShadow: pardis
            ? [
                BoxShadow(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0x3D050A0C)
                        : const Color(0x1214232A),
                    blurRadius: 24,
                    offset: const Offset(0, 8))
              ]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: titlePadding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(translate(title!),
                        style: PdTokens.sectionTitle(context)),
                  ),
                  ...trailing,
                ],
              ),
            ),
          if (children.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                  right: contentRightPadding,
                  bottom: dense ? PdTokens.space8 : PdTokens.space12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final child in children)
                    Padding(
                      padding: EdgeInsets.only(
                          top: dense ? PdTokens.space2 : PdTokens.space4),
                      child: child,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Copyright / licence notice for About screens. The message is typeset in
/// Shabnam (the app face) with generous Persian line height; the optional
/// licence body stays selectable below a hairline.
class PdLicenseNotice extends StatelessWidget {
  final String message;
  final String? licenseText;

  const PdLicenseNotice({
    super.key,
    required this.message,
    this.licenseText,
  });

  @override
  Widget build(BuildContext context) {
    final dir = Directionality.of(context);
    final accent = PdTokens.accent(context);
    final textColor = Theme.of(context).textTheme.bodyMedium?.color;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(PdTokens.space16, PdTokens.space12,
          PdTokens.space16, PdTokens.space12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            accent.withOpacity(0.06), PdTokens.surface(context)),
        borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: SelectionArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              textDirection: dir,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.copyright_rounded, size: 15, color: accent),
                ),
                const SizedBox(width: PdTokens.space8),
                Expanded(
                  child: Text(
                    translate(message),
                    textDirection: dir,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontFamily: 'Shabnam',
                      fontFamilyFallback: const ['Vazirmatn'],
                      fontSize: 13,
                      height: 1.9,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
            if (licenseText != null && licenseText!.isNotEmpty) ...[
              const SizedBox(height: PdTokens.space12),
              Divider(height: 1, color: accent.withOpacity(0.14)),
              const SizedBox(height: PdTokens.space8),
              Text(
                licenseText!,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 9,
                  height: 1.4,
                  color: PdTokens.muted(context).withOpacity(0.7),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Centred empty state for peer lists and other collection views.
class PdEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? subtitle;
  final String? actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;

  const PdEmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.subtitle,
    this.actionLabel,
    this.actionIcon = Icons.add_rounded,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final pardis = PdTokens.isPardis(context);
    final accent = PdTokens.accent(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(PdTokens.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: pardis ? 64 : 56,
              height: pardis ? 64 : 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: pardis
                    ? accent.withOpacity(0.10)
                    : PdTokens.subtle(context),
                shape: BoxShape.circle,
                border: pardis
                    ? Border.all(color: accent.withOpacity(0.22))
                    : null,
              ),
              child: Icon(
                icon,
                size: pardis ? 28 : 26,
                color: pardis ? accent : PdTokens.muted(context),
              ),
            ),
            const SizedBox(height: PdTokens.space12),
            Text(
              translate(message),
              textAlign: TextAlign.center,
              style: pardis
                  ? PdTokens.sectionTitle(context)
                  : PdTokens.bodyMuted(context),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  translate(subtitle!),
                  textAlign: TextAlign.center,
                  style: PdTokens.caption(context),
                ),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: PdTokens.space12),
              TextButton.icon(
                onPressed: onAction,
                icon: Icon(actionIcon, size: 18),
                label: Text(translate(actionLabel!)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
