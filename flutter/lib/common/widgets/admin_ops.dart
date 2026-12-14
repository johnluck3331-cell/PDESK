import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const String _kDismissedAnnouncementOpt = 'dismissed-announcement-at';

/// Dismissible live announcement banner for staff ('staff') or labs ('lab').
/// Silently renders [SizedBox.shrink] on 404/network errors or empty responses.
class PdAnnouncementBanner extends StatefulWidget {
  final String role;
  const PdAnnouncementBanner({super.key, required this.role});

  @override
  State<PdAnnouncementBanner> createState() => PdAnnouncementBannerState();
}

class PdAnnouncementBannerState extends State<PdAnnouncementBanner> {
  Map<String, dynamic>? _announcement;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    unawaited(reload());
  }

  Future<void> reload() async {
    try {
      final ann = await HelpApi.getAnnouncement(role: widget.role);
      if (!mounted) return;
      if (ann == null || (ann['message']?.toString().trim().isEmpty ?? true)) {
        setState(() {
          _announcement = null;
          _dismissed = false;
        });
        return;
      }
      String dismissedAt = '';
      try {
        dismissedAt =
            bind.mainGetLocalOption(key: _kDismissedAnnouncementOpt);
      } catch (_) {}
      final updatedAt = ann['updated_at']?.toString() ?? '';
      if (!mounted) return;
      setState(() {
        _announcement = ann;
        _dismissed = updatedAt.isNotEmpty && dismissedAt == updatedAt;
      });
    } catch (_) {
      if (mounted && _announcement != null) {
        setState(() => _announcement = null);
      }
    }
  }

  Future<void> _dismiss() async {
    final updatedAt = _announcement?['updated_at']?.toString() ?? '';
    setState(() => _dismissed = true);
    if (updatedAt.isNotEmpty) {
      try {
        await bind.mainSetLocalOption(
            key: _kDismissedAnnouncementOpt, value: updatedAt);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final ann = _announcement;
    if (ann == null || _dismissed) return const SizedBox.shrink();
    final msg = ann['message']?.toString().trim() ?? '';
    if (msg.isEmpty) return const SizedBox.shrink();
    final isWarning = (ann['level']?.toString() ?? 'info') == 'warning';
    final accent =
        isWarning ? PdTokens.warning(context) : PdTokens.accent(context);
    final bg = accent.withOpacity(isWarning ? 0.12 : 0.10);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withOpacity(0.32)),
        ),
        child: Row(
          children: [
            Icon(
              isWarning ? Icons.warning_amber_rounded : Icons.campaign_rounded,
              size: 18,
              color: accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: PdTokens.body(context).color,
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              onPressed: _dismiss,
              icon: Icon(Icons.close_rounded,
                  size: 16, color: PdTokens.muted(context)),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              splashRadius: 16,
              tooltip: translate('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showSystemHealthDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => const _SystemHealthDialog(),
  );
}

class _SystemHealthDialog extends StatefulWidget {
  const _SystemHealthDialog();

  @override
  State<_SystemHealthDialog> createState() => _SystemHealthDialogState();
}

class _SystemHealthDialogState extends State<_SystemHealthDialog> {
  Map<String, dynamic>? _data;
  int? _apiMs;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final sw = Stopwatch()..start();
    try {
      final res = await HelpApi.systemHealth();
      sw.stop();
      if (!mounted) return;
      if (res == null) {
        setState(() {
          _loading = false;
          _error = translate('Connection failed');
        });
        return;
      }
      setState(() {
        _data = res;
        _apiMs = sw.elapsedMilliseconds;
        _loading = false;
      });
    } catch (e) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Widget _metricTile(BuildContext context, IconData icon, String label,
      String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PdTokens.border(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                      fontSize: 11.5, color: PdTokens.muted(context)),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PdTokens.body(context).color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final soapOk = d?['soap_ok'] == true;
    final soapMs = (d?['soap_ms'] as num?)?.toInt() ?? 0;
    final dbBytes = (d?['db_size_bytes'] as num?)?.toInt() ?? 0;
    final dbMb = (dbBytes / (1024 * 1024)).toStringAsFixed(2);
    final waiting = (d?['queue_waiting'] as num?)?.toInt() ?? 0;
    final claimed = (d?['queue_claimed'] as num?)?.toInt() ?? 0;
    final onlineStaff = (d?['online_staff'] as num?)?.toInt() ?? 0;
    final onlineLabs = (d?['online_labs'] as num?)?.toInt() ?? 0;
    final histCount = (d?['history_count'] as num?)?.toInt() ?? 0;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.monitor_heart_outlined,
              size: 20, color: PdTokens.accent(context)),
          const SizedBox(width: 8),
          Expanded(child: Text(translate('System health'))),
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            tooltip: translate('Refresh'),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : _error != null
                ? Text(_error!,
                    style: TextStyle(color: PdTokens.danger(context)))
                : SingleChildScrollView(
                    child: LayoutBuilder(builder: (context, constraints) {
                      final tiles = [
                        _metricTile(
                          context,
                          Icons.cloud_done_outlined,
                          translate('SOAP directory'),
                          soapOk ? 'OK (${soapMs} ms)' : 'Error',
                          soapOk
                              ? PdTokens.success(context)
                              : PdTokens.danger(context),
                        ),
                        _metricTile(
                          context,
                          Icons.speed_rounded,
                          'API RTT',
                          '${_apiMs ?? 0} ms',
                          PdTokens.accent(context),
                        ),
                        _metricTile(
                          context,
                          Icons.support_agent_rounded,
                          translate('Online staff'),
                          '$onlineStaff',
                          PdTokens.success(context),
                        ),
                        _metricTile(
                          context,
                          Icons.science_outlined,
                          translate('Labs'),
                          '$onlineLabs',
                          PdTokens.accent(context),
                        ),
                        _metricTile(
                          context,
                          Icons.inbox_rounded,
                          translate('Active queue'),
                          '$waiting / $claimed',
                          PdTokens.warning(context),
                        ),
                        _metricTile(
                          context,
                          Icons.history_rounded,
                          translate('Total sessions'),
                          '$histCount',
                          PdTokens.accent(context),
                        ),
                      ];
                      final dbTile = _metricTile(
                        context,
                        Icons.storage_rounded,
                        translate('Database size'),
                        '$dbMb MB',
                        PdTokens.muted(context),
                      );
                      if (constraints.maxWidth < 360) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final t in tiles) ...[
                              t,
                              const SizedBox(height: 8),
                            ],
                            dbTile,
                          ],
                        );
                      }
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < tiles.length; i += 2) ...[
                            Row(
                              children: [
                                Expanded(child: tiles[i]),
                                const SizedBox(width: 8),
                                Expanded(child: tiles[i + 1]),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          dbTile,
                        ],
                      );
                    }),
                  ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(translate('Close')),
        ),
      ],
    );
  }
}

Future<bool?> showAnnouncementManagerDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => const _AnnouncementManagerDialog(),
  );
}

class _AnnouncementManagerDialog extends StatefulWidget {
  const _AnnouncementManagerDialog();

  @override
  State<_AnnouncementManagerDialog> createState() =>
      _AnnouncementManagerDialogState();
}

class _AnnouncementManagerDialogState
    extends State<_AnnouncementManagerDialog> {
  final _ctrl = TextEditingController();
  String _audience = 'all';
  String _level = 'info';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await HelpApi.manageAnnouncement();
      if (!mounted) return;
      final ann = r.ok ? r.data['announcement'] : null;
      if (ann is Map) {
        _ctrl.text = ann['message']?.toString() ?? '';
        _audience = ann['audience']?.toString() ?? 'all';
        _level = ann['level']?.toString() ?? 'info';
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save({bool clear = false}) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final r = await HelpApi.manageAnnouncement(
      post: true,
      message: clear ? '' : _ctrl.text.trim(),
      audience: _audience,
      level: _level,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (r.ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = translate('Changes could not be saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.campaign_rounded,
              size: 20, color: PdTokens.accent(context)),
          const SizedBox(width: 8),
          Expanded(child: Text(translate('Announcement'))),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _ctrl,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: InputDecoration(
                        labelText: translate('Announcement message'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(translate('Audience'),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PdTokens.muted(context))),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final opt in [
                          ('all', translate('Everyone')),
                          ('staff', translate('Staff only')),
                          ('lab', translate('Labs only')),
                        ])
                          ChoiceChip(
                            showCheckmark: false,
                            selectedColor: PdTokens.accentFill(context),
                            side: BorderSide(
                              color: _audience == opt.$1
                                  ? PdTokens.accentFill(context)
                                  : PdTokens.border(context),
                            ),
                            labelStyle: TextStyle(
                              fontFamily: MyTheme.appFontFamily,
                              fontWeight: FontWeight.w600,
                              color: _audience == opt.$1
                                  ? Colors.white
                                  : Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color,
                            ),
                            label: Text(opt.$2),
                            selected: _audience == opt.$1,
                            onSelected: (_) =>
                                setState(() => _audience = opt.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final lvl in [
                          ('info', translate('Info')),
                          ('warning', translate('Warning')),
                        ])
                          ChoiceChip(
                            showCheckmark: false,
                            selectedColor: PdTokens.accentFill(context),
                            side: BorderSide(
                              color: _level == lvl.$1
                                  ? PdTokens.accentFill(context)
                                  : PdTokens.border(context),
                            ),
                            labelStyle: TextStyle(
                              fontFamily: MyTheme.appFontFamily,
                              fontWeight: FontWeight.w600,
                              color: _level == lvl.$1
                                  ? Colors.white
                                  : Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color,
                            ),
                            label: Text(lvl.$2),
                            selected: _level == lvl.$1,
                            onSelected: (_) =>
                                setState(() => _level = lvl.$1),
                          ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 12,
                          color: PdTokens.danger(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(translate('Cancel')),
        ),
        TextButton(
          onPressed: _saving ? null : () => _save(clear: true),
          child: Text(
            translate('Clear announcement'),
            style: TextStyle(color: PdTokens.danger(context)),
          ),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(clear: false),
          child: Text(translate('Publish announcement')),
        ),
      ],
    );
  }
}
