import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/jalali.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/admin_ops.dart';
import 'package:flutter_hbb/common/widgets/help_history.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';

/// Formats a compact, ready-to-paste support block for lab staff.
String formatLabSupportInfo({
  required String labName,
  required String labId,
  required String peerId,
  required String password,
}) {
  final lines = <String>[];
  if (labName.trim().isNotEmpty) {
    lines.add('${translate('Lab')}: ${labName.trim()}');
  }
  if (labId.trim().isNotEmpty) {
    lines.add('${translate('Lab ID')}: ${labId.trim()}');
  }
  final cleanId = peerId.replaceAll(RegExp(r'\s+'), '');
  if (cleanId.isNotEmpty) {
    lines.add('${translate('ID')}: ${formatID(cleanId)}');
  }
  if (password.trim().isNotEmpty) {
    lines.add('${translate('Password')}: ${password.trim()}');
  }
  return lines.join('\n');
}

// Home pane for lab devices: the lab name is the hero, set in Shabnam.
// Lab devices only receive support connections, so there is no remote-ID box.
class LabNamePane extends StatefulWidget {
  const LabNamePane({super.key});

  @override
  State<LabNamePane> createState() => _LabNamePaneState();
}

class _LabNamePaneState extends State<LabNamePane> {
  Map<String, dynamic>? _stats;
  bool _loading = false;
  String _loadedLabId = '';
  Worker? _connWorker;
  Timer? _refreshTimer;
  int _prevConnCount = 0;

  @override
  void initState() {
    super.initState();
    _prevConnCount = stateGlobal.videoConnCount.value;
    _connWorker = ever<int>(stateGlobal.videoConnCount, (count) {
      if (_prevConnCount > 0 && count == 0) {
        _refreshTimer?.cancel();
        _refreshTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) _loadStats();
        });
      }
      _prevConnCount = count;
    });
    _loadStats();
  }

  @override
  void dispose() {
    _connWorker?.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _copySupportInfo() async {
    String peerId = gFFI.serverModel.serverId.text;
    if (peerId.trim().isEmpty) {
      try {
        peerId = await bind.mainGetMyId();
      } catch (_) {}
    }
    final pw = gFFI.serverModel.serverPasswd.text;
    final text = formatLabSupportInfo(
      labName: StaffAuth.labName,
      labId: StaffAuth.labId,
      peerId: peerId,
      password: pw,
    );
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showToast(translate('Support info copied'));
  }

  Future<void> _loadStats() async {
    final labId = StaffAuth.labId.trim();
    if (labId.isEmpty || _loading) return;
    _loadedLabId = labId;
    _loading = true;
    String? peerId;
    try {
      peerId = await bind.mainGetMyId();
    } catch (_) {}
    final r = await HelpApi.labStats(labId, peerId: peerId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _stats = r.ok ? r.data : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (StaffAuth.labId.trim().isNotEmpty &&
        StaffAuth.labId.trim() != _loadedLabId &&
        !_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadStats();
      });
    }
    final accent = PdTokens.accent(context);
    final muted = PdTokens.muted(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pardis = PdTokens.isPardis(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const PdAnnouncementBanner(role: 'lab'),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withOpacity(0.10),
          ),
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [
                        const Color(0xFF2BB5AC),
                        const Color(0xFF127A74),
                      ]
                    : pardis
                        ? [
                            const Color(0xFF159A93),
                            const Color(0xFF0E6B66)
                          ]
                        : [
                            accent,
                            Color.lerp(accent, Colors.black, 0.22)!
                          ],
              ),
              boxShadow: [
                BoxShadow(
                    color: accent.withOpacity(0.28),
                    blurRadius: 22,
                    offset: const Offset(0, 8))
              ],
            ),
            child: const Icon(Icons.science_rounded,
                size: 32, color: Colors.white),
          ),
        ),
        const SizedBox(height: 20),
        Text(translate('Lab device'),
            style: TextStyle(
                fontFamily: MyTheme.appFontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: muted)),
        const SizedBox(height: 8),
        Text(
          StaffAuth.labName.isNotEmpty ? StaffAuth.labName : StaffAuth.labId,
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: TextStyle(
              fontFamily: MyTheme.appFontFamily,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              height: 1.5,
              color: Theme.of(context).textTheme.titleLarge?.color),
        ),
        const SizedBox(height: 12),
        Container(
          width: 72,
          height: 4,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            gradient: LinearGradient(
                colors: pardis
                    ? const [Color(0xFF12807A), Color(0xFFB8925A)]
                    : [accent, accent.withOpacity(0.25)]),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: accent.withOpacity(0.25)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(translate('Lab ID'),
                    style: TextStyle(
                        fontFamily: MyTheme.appFontFamily, fontSize: 12.5, color: muted)),
                const SizedBox(width: 8),
                Text(StaffAuth.labId,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: accent)),
              ]),
            ),
            OutlinedButton.icon(
              onPressed: _copySupportInfo,
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withOpacity(0.32)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              icon: const Icon(Icons.copy_all_rounded, size: 16),
              label: Text(
                translate('Copy support info'),
                style: const TextStyle(
                  fontFamily: MyTheme.appFontFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _stats == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: _LabSupportSummaryCard(
                    stats: _stats!,
                    onRefresh: _loading ? null : _loadStats,
                  ),
                ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: PdTokens.subtle(context),
            borderRadius: BorderRadius.circular(PdTokens.radiusControl),
            border: Border.all(color: PdTokens.border(context)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.info_outline_rounded, size: 18, color: muted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    translate('This device only receives support connections'),
                    style: TextStyle(
                        fontFamily: MyTheme.appFontFamily,
                        fontSize: 13,
                        height: 1.7,
                        color: muted)),
              ),
            ],
          ),
        ),
      ],
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: pardis
              ? PdCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
                  margin: EdgeInsets.zero,
                  child: content,
                )
              : content,
        ),
      ),
    );
  }
}

class _LabSupportSummaryCard extends StatelessWidget {
  final Map<String, dynamic> stats;
  final VoidCallback? onRefresh;

  const _LabSupportSummaryCard({required this.stats, this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final muted = PdTokens.muted(context);
    final gold = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFD4AE74)
        : const Color(0xFFB8925A);
    final totalSessions = (stats['total_sessions'] as num?)?.toInt() ?? 0;
    final monthSessions = (stats['month_sessions'] as num?)?.toInt() ?? 0;
    final totalSec = (stats['total_duration_sec'] as num?)?.toInt() ?? 0;
    final lastAt = parseServerTime(stats['last_support_at']);
    final f = TehranFormat(Directionality.of(context) == TextDirection.rtl);

    final sessionsCaption = monthSessions > 0
        ? '$monthSessions · ${translate('Last 30 days')}'
        : translate('Overall');
    final timeValue = totalSec > 0
        ? formatDuration(context, totalSec)
        : translate('No sessions yet');
    final timeCaption = lastAt != null
        ? '${translate('Last support')}: ${f.dayTitle(lastAt)}'
        : translate('Overall');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            accent.withOpacity(0.045), PdTokens.surface(context)),
        borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(Icons.support_agent_rounded, size: 15, color: accent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                translate('Parsipol support summary'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MyTheme.appFontFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: gold.withOpacity(0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                translate('Overall'),
                style: TextStyle(
                  fontFamily: MyTheme.appFontFamily,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: gold,
                ),
              ),
            ),
            if (onRefresh != null) ...[
              const SizedBox(width: 2),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onRefresh,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.refresh_rounded, size: 15, color: muted),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, c) {
            final stacked = c.maxWidth < 360;
            final tile1 = _LabStatTile(
              icon: Icons.handshake_outlined,
              tint: accent,
              label: translate('Support sessions'),
              value: '$totalSessions',
              caption: sessionsCaption,
              valueFontSize: 20,
            );
            final tile2 = _LabStatTile(
              icon: Icons.schedule_rounded,
              tint: gold,
              label: translate('Total support time'),
              value: timeValue,
              caption: timeCaption,
              valueFontSize: totalSec > 0 ? 15.5 : 13.5,
              mutedValue: totalSec <= 0,
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [tile1, const SizedBox(height: 8), tile2],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 4, child: tile1),
                  const SizedBox(width: 10),
                  Expanded(flex: 7, child: tile2),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _LabStatTile extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final String label;
  final String value;
  final String caption;
  final double valueFontSize;
  final bool mutedValue;

  const _LabStatTile({
    required this.icon,
    required this.tint,
    required this.label,
    required this.value,
    required this.caption,
    this.valueFontSize = 18,
    this.mutedValue = false,
  });

  @override
  Widget build(BuildContext context) {
    final muted = PdTokens.muted(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(PdTokens.radiusControl),
        border: Border.all(color: PdTokens.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 15, color: tint),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                softWrap: true,
                style: TextStyle(
                  fontFamily: MyTheme.appFontFamily,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: muted,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 2,
            softWrap: true,
            style: TextStyle(
              fontFamily: MyTheme.appFontFamily,
              fontSize: valueFontSize,
              fontWeight: mutedValue ? FontWeight.w600 : FontWeight.w700,
              height: 1.4,
              color: mutedValue ? muted : tint,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 2,
            softWrap: true,
            style: TextStyle(
              fontFamily: MyTheme.appFontFamily,
              fontSize: 11,
              height: 1.45,
              color: muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
