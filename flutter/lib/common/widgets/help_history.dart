// Support history for the network-admin panel: session timing and the History section.

import 'dart:async';
import 'dart:math' as math;

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/jalali.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
import 'package:flutter_hbb/common/widgets/pd_components.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';

// ------------------------------------------------------------- session timing

class _Tracked {
  final int hid;
  final String peerId;
  final DateTime started = DateTime.now();
  bool seenOpen = false;
  final bool direct;
  _Tracked(this.hid, this.peerId, {this.direct = false});
}

/// Reports to the help server while a remote window opened from a ticket stays
/// open, and when it closes. If the app quits, the server closes the session
/// itself at the last report.
class HelpSessionTracker {
  static const _period = Duration(seconds: 5);
  static const _openGrace = Duration(seconds: 45);
  static final List<_Tracked> _active = [];
  static Timer? _timer;

  /// Set by the admin panel to offer a note when a session ends.
  static void Function(Map<String, dynamic> item)? onEnded;

  static bool isTrackingPeer(String peerId) =>
      _active.any((session) => session.peerId == peerId);

  static void start(int hid, String peerId, {bool direct = false}) {
    if (!isDesktop && !direct) return;
    if (_active.any((session) => session.hid == hid)) return;
    _active.add(_Tracked(hid, peerId, direct: direct));
    _timer ??= Timer.periodic(_period, (_) => _tick());
  }

  static Future<void> finish(int hid) async {
    _active.removeWhere((session) => session.hid == hid);
    final r = await HelpApi.historyEnd(hid);
    final item = r.data['item'];
    if (r.ok && item is Map) {
      final entry = Map<String, dynamic>.from(item);
      final handler = onEnded;
      if (handler != null) {
        handler(entry);
      } else {
        final context = globalKey.currentContext;
        if (context != null) {
          showHistoryEntryDialog(context, entry, justEnded: true);
        }
      }
    }
  }

  static Future<Set<String>> _openPeers() async {
    final peers = <String>{};
    for (final wid in await rustDeskWinManager.getAllSubWindowIds()) {
      try {
        final r = await DesktopMultiWindow.invokeMethod(
            wid, kWindowEventGetRemoteList, null);
        if (r is String) peers.addAll(r.split(',').where((e) => e.isNotEmpty));
      } catch (_) {}
    }
    return peers;
  }

  static Future<void> _tick() async {
    if (HelpApi.token == null || _active.isEmpty) {
      _active.clear();
      _timer?.cancel();
      _timer = null;
      return;
    }
    final open = _active.any((session) => !session.direct)
        ? await _openPeers()
        : <String>{};
    final alive = <int>[];
    final ended = <_Tracked>[];
    for (final s in _active) {
      if (s.direct) {
        alive.add(s.hid);
        continue;
      }
      if (open.contains(s.peerId)) {
        s.seenOpen = true;
        alive.add(s.hid);
      } else if (s.seenOpen ||
          DateTime.now().difference(s.started) > _openGrace) {
        ended.add(s);
      } else {
        alive.add(s.hid); // the window is still opening
      }
    }
    if (alive.isNotEmpty) await HelpApi.historyAlive(alive);
    for (final s in ended) {
      _active.remove(s);
      final r = await HelpApi.historyEnd(s.hid);
      final item = r.data['item'];
      if (r.ok && item is Map) onEnded?.call(Map<String, dynamic>.from(item));
    }
  }
}

// ------------------------------------------------------------------ helpers

bool _isPersian(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl;

String _latinNumbers(String text) => text.replaceAllMapped(RegExp(r'[۰-۹]'),
    (m) => (m.group(0)!.codeUnitAt(0) - 0x06f0).toString());

String formatDuration(BuildContext context, int? sec) {
  if (sec == null) return '—';
  const f = TehranFormat(false);
  final m = (sec + 30) ~/ 60;
  if (m < 1) return translate('Less than a minute');
  if (m < 60) return f.number('$m ${translate('min')}');
  return f.number(translate('{} h {} min')
      .replaceFirst('{}', '${m ~/ 60}')
      .replaceFirst('{}', '${m % 60}'));
}

Color waitColor(int? sec, [BuildContext? context]) {
  final m = (sec ?? 0) ~/ 60;
  if (context != null) {
    if (m >= 15) return PdTokens.danger(context);
    if (m >= 5) return PdTokens.warning(context);
    return PdTokens.accent(context);
  }
  if (m >= 15) return const Color(0xFFC0392B);
  if (m >= 5) return const Color(0xFFB7791F);
  return const Color(0xFF12807A);
}

// ------------------------------------------------------------- history view

class HelpHistoryView extends StatefulWidget {
  const HelpHistoryView({super.key});

  @override
  State<HelpHistoryView> createState() => HelpHistoryViewState();
}

class HelpHistoryViewState extends State<HelpHistoryView> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _stats = {};
  bool _more = false;
  bool _loading = false;
  bool _failed = false;
  String _filter = 'all'; // 'all' | 'open' | 'with_note' | 'needs_note'

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> reload() => _load(append: false);

  Future<void> _load({required bool append}) async {
    if (_loading) return;
    setState(() => _loading = true);
    final before = append && _items.isNotEmpty ? _items.last['hid'] as int : 0;
    final r = await HelpApi.historyList(q: _search.text.trim(), before: before);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = !r.ok;
      if (!r.ok) return;
      final items = (r.data['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _items = append ? [..._items, ...items] : items;
      _more = r.data['more'] == true;
      _stats = Map<String, dynamic>.from(r.data['stats'] as Map? ?? {});
    });
  }

  void _onSearch(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), reload);
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final saved = await showHistoryEntryDialog(context, item);
    if (saved != null && mounted) {
      setState(() => item['admin_note'] = saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = PdTokens.muted(context);
    final f = TehranFormat(_isPersian(context));

    final visible = _items.where((it) {
      final note = ((it['admin_note'] ?? '') as String).trim();
      switch (_filter) {
        case 'open':
          return it['open'] == true;
        case 'with_note':
          return note.isNotEmpty;
        case 'needs_note':
          return note.isEmpty;
        default:
          return true;
      }
    }).toList();

    // Entries grouped under one heading per Tehran day.
    final dayGroups = <(JalaliDate, DateTime, List<Map<String, dynamic>>)>[];
    for (final it in visible) {
      final at = parseServerTime(it['accepted_at']);
      if (at == null) continue;
      final d = f.jalaliDay(at);
      if (dayGroups.isEmpty || dayGroups.last.$1 != d) {
        dayGroups.add((d, at, [it]));
      } else {
        dayGroups.last.$3.add(it);
      }
    }
    final rows = <Widget>[];
    for (final group in dayGroups) {
      final at = group.$2;
      final dayItems = group.$3;
      rows.add(Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: PdTokens.subtle(context),
              borderRadius: BorderRadius.circular(PdTokens.radiusPill),
              border: Border.all(color: PdTokens.border(context)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_latinNumbers(f.dayTitle(at)),
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700, color: muted)),
              const SizedBox(width: 6),
              Text('(${dayItems.length})',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: PdTokens.accent(context),
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Divider(height: 1, color: PdTokens.border(context))),
        ]),
      ));
      for (final it in dayItems) {
        rows.add(_HistoryTile(item: it, onTap: () => _open(it)));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatsRow(stats: _stats),
        const SizedBox(height: 10),
        TextField(
          controller: _search,
          onChanged: _onSearch,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: translate('Clear'),
                    onPressed: () {
                      _search.clear();
                      _onSearch('');
                    },
                  ),
            hintText: translate('Search by name, ID, IP, admin or note'),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(PdTokens.radiusControl)),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final entry in const [
            ('all', 'All'),
            ('open', 'In progress'),
            ('with_note', 'With note'),
            ('needs_note', 'Needs note'),
          ])
            _HistoryFilterPill(
              label: translate(entry.$2),
              selected: _filter == entry.$1,
              onTap: () => setState(() => _filter = entry.$1),
            ),
        ]),
        const SizedBox(height: 4),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: _loading
                      ? const CircularProgressIndicator(strokeWidth: 2)
                      : PdEmptyState(
                          icon: _failed
                              ? Icons.cloud_off_rounded
                              : _items.isNotEmpty
                                  ? Icons.filter_list_off_rounded
                                  : Icons.history_rounded,
                          message: _failed
                              ? 'Cannot reach the server'
                              : _items.isNotEmpty
                                  ? 'No results'
                                  : 'No support sessions yet',
                        ))
              : RefreshIndicator(
                  color: PdTokens.accent(context),
                  onRefresh: reload,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 14),
                    children: [
                      ...rows,
                      if (_more)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: _loading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : OutlinedButton(
                                    onPressed: () => _load(append: true),
                                    child: Text(translate('Load more'))),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  final Map<String, dynamic> stats;
  const _StatsRow({required this.stats});

  @override
  Widget build(BuildContext context) {
    const f = TehranFormat(false);
    final numericRe = RegExp(r'^[\d\s,.:+\-—]+$');
    Widget tile(IconData icon, String label, String value, Color color) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: PdTokens.surface(context),
            borderRadius: BorderRadius.circular(PdTokens.radiusControl),
            border: Border.all(color: PdTokens.border(context)),
          ),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withOpacity(0.11),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value,
                      textDirection:
                          numericRe.hasMatch(value) ? TextDirection.ltr : null,
                      maxLines: 2,
                      softWrap: true,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                          fontFeatures: [FontFeature.tabularFigures()])),
                  Text(translate(label),
                      maxLines: 2,
                      softWrap: true,
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          color: PdTokens.muted(context))),
                ],
              ),
            ),
          ]),
        );
    final open = (stats['open'] as int?) ?? 0;
    final accent = PdTokens.accent(context);
    final success = PdTokens.success(context);
    final gold = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFD4AE74)
        : const Color(0xFFB8925A);
    final cards = [
      tile(Icons.today_rounded, 'Today', f.number(stats['today'] ?? 0), accent),
      tile(Icons.date_range_rounded, 'Last 30 days',
          f.number(stats['month'] ?? 0), success),
      tile(
          Icons.hourglass_bottom_rounded,
          'Average wait',
          formatDuration(context, stats['avg_wait_sec'] as int?),
          gold),
      tile(
          open > 0 ? Icons.play_circle_outline : Icons.timer_outlined,
          open > 0 ? 'Sessions in progress' : 'Average session',
          open > 0
              ? f.number(open)
              : formatDuration(context, stats['avg_duration_sec'] as int?),
          open > 0 ? success : accent),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth < 860 ? 2 : 4;
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final card in cards) SizedBox(width: width, child: card),
      ]);
    });
  }
}

class _HistoryTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  const _HistoryTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final muted = PdTokens.muted(context);
    const f = TehranFormat(false);
    final at = parseServerTime(item['accepted_at']);
    final name = (item['name'] ?? '') as String;
    final open = item['open'] == true;
    final note = (item['admin_note'] ?? '') as String;
    final labName = (item['lab_name'] ?? '') as String;
    final labId = item['lab_id'] as int? ?? 0;
    final ipStr = ((item['ip'] ?? '') as String).trim();
    final idStr = ((item['id'] ?? '') as String).trim();
    final byStr = ((item['accepted_by'] ?? '') as String).trim();
    final meta = [
      if (ipStr.isNotEmpty) ipStr,
      if (idStr.isNotEmpty) formatID(idStr),
      if (byStr.isNotEmpty) byStr,
    ].join('  ·  ');
    final radius = BorderRadius.circular(PdTokens.radiusControl);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: PdTokens.surface(context),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: PdTokens.border(context)),
            ),
            child: Row(children: [
              Container(
                constraints: const BoxConstraints(minWidth: 52),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: PdTokens.subtle(context),
                  borderRadius: BorderRadius.circular(PdTokens.radiusXs),
                ),
                child: Text(at == null ? '' : f.time(at),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name.isEmpty ? item['id'] as String : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    if (meta.isNotEmpty)
                      Text(meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 12,
                              color: muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                    if (labName.isNotEmpty || labId > 0)
                      Text(
                          '${translate('Lab')}: $labName'
                          '${labId > 0 ? ' ($labId)' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: muted)),
                    if (note.isNotEmpty)
                      Text(note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: PdTokens.accent(context))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _Chip(
                text: open
                    ? translate('In progress')
                    : formatDuration(context, item['duration_sec'] as int?),
                color: open
                    ? PdTokens.success(context)
                    : PdTokens.accent(context),
                icon: open ? Icons.circle : Icons.timer_outlined,
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: translate(note.isEmpty ? 'Add note' : 'Note'),
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: note.isEmpty
                        ? PdTokens.subtle(context)
                        : PdTokens.accent(context).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(PdTokens.radiusXs),
                    border: Border.all(
                      color: note.isEmpty
                          ? PdTokens.border(context)
                          : PdTokens.accent(context).withOpacity(0.30),
                    ),
                  ),
                  child: Icon(
                      note.isEmpty
                          ? Icons.note_add_outlined
                          : Icons.sticky_note_2_rounded,
                      size: 16,
                      color: note.isEmpty ? muted : PdTokens.accent(context)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  const _Chip({required this.text, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: icon == Icons.circle ? 8 : 14, color: color),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  fontSize: 12, color: color, fontWeight: FontWeight.w600)),
        ]),
      );
}

// ---------------------------------------------------------- entry details

/// Quick one-tap ticket category translation keys for session-end notes.
const List<String> kTicketCategoryKeys = [
  'Printer / Label',
  'Network & Server',
  'Install & Update',
  'App Settings',
  'Training',
  'Other',
];

/// Toggles or replaces a `[Category]` prefix at the start of [current].
String toggleTicketCategoryPrefix(String current, String label) {
  final trimmed = current.trimLeft();
  final tag = '[$label]';
  if (trimmed.startsWith(tag)) {
    return trimmed.substring(tag.length).trimLeft();
  }
  final existing = RegExp(r'^\[[^\]]+\]\s*').firstMatch(trimmed);
  final body = existing != null ? trimmed.substring(existing.end) : trimmed;
  return body.isEmpty ? '$tag ' : '$tag $body';
}

/// Shows one support session and lets the admin edit its note.
/// Returns the saved note, or null when nothing was saved.
Future<String?> showHistoryEntryDialog(
    BuildContext context, Map<String, dynamic> item,
    {bool justEnded = false, bool readOnly = false}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _HistoryEntryDialog(
        item: item, justEnded: justEnded, readOnly: readOnly),
  );
}

class _HistoryEntryDialog extends StatefulWidget {
  final Map<String, dynamic> item;
  final bool justEnded;
  final bool readOnly;
  const _HistoryEntryDialog(
      {required this.item, required this.justEnded, this.readOnly = false});

  @override
  State<_HistoryEntryDialog> createState() => _HistoryEntryDialogState();
}

class _HistoryEntryDialogState extends State<_HistoryEntryDialog> {
  late final _note =
      TextEditingController(text: (widget.item['admin_note'] ?? '') as String);
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final hid = widget.item['hid'];
    if (hid is! int) return;
    setState(() => _saving = true);
    final text = _note.text.trim();
    final r = await HelpApi.historyNote(hid, text);
    if (!mounted) return;
    setState(() => _saving = false);
    if (r.ok) {
      Navigator.pop(context, text);
    } else {
      showToast(translate('Failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.color?.withOpacity(0.65);
    const f = TehranFormat(false);
    String when(String key) {
      final t = parseServerTime(it[key]);
      return t == null ? '—' : f.dateTime(t);
    }

    final name = (it['name'] ?? '') as String;
    final requestNote = (it['request_note'] ?? '') as String;
    final noteBy = (it['note_by'] ?? '') as String;
    Widget row(String label, String value, {bool ltr = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 120,
                child: Text(translate(label),
                    style: TextStyle(fontSize: 13, color: muted))),
            Expanded(
                child: SelectableText(value,
                    textDirection: ltr ? TextDirection.ltr : null,
                    style: const TextStyle(fontSize: 13))),
          ]),
        );

    return AlertDialog(
      title: Row(children: [
        Icon(Icons.history_rounded, color: theme.primaryColor),
        const SizedBox(width: 8),
        Expanded(
            child: Text(widget.justEnded
                ? translate('Support session ended')
                : (name.isEmpty ? it['id'] as String : name))),
      ]),
      content: SizedBox(
        width: math.min(500.0, MediaQuery.sizeOf(context).width - 48),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PdTokens.subtle(context),
                  borderRadius: BorderRadius.circular(PdTokens.radiusControl),
                  border: Border.all(color: PdTokens.border(context)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.justEnded) row('Device name', name),
                    row('ID', '${it['id']}', ltr: true),
                    row('IP', '${it['ip']}', ltr: true),
                    if (((it['lab_name'] ?? '') as String).isNotEmpty)
                      row('Lab name', '${it['lab_name']}'),
                    if ((it['lab_id'] as int? ?? 0) > 0)
                      row('Lab ID', '${it['lab_id']}', ltr: true),
                    row('Requested at', when('requested_at'), ltr: true),
                    row('Accepted at', when('accepted_at'), ltr: true),
                    row(
                        'Ended at',
                        it['open'] == true
                            ? translate('In progress')
                            : when('ended_at'),
                        ltr: it['open'] != true),
                    row('Wait time',
                        formatDuration(context, it['wait_sec'] as int?)),
                    row('Session length',
                        formatDuration(context, it['duration_sec'] as int?)),
                    row('Accepted by', '${it['accepted_by']}', ltr: true),
                    if (requestNote.isNotEmpty) row('User note', requestNote),
                    if (it['had_shot'] == true)
                      row('Screenshot', translate('Sent with the request')),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (widget.readOnly)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius:
                        BorderRadius.circular(PdTokens.radiusControl),
                    border: Border.all(color: PdTokens.border(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(translate('Admin note'),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: muted)),
                      const SizedBox(height: 4),
                      SelectableText(
                        _note.text.trim().isEmpty ? '—' : _note.text.trim(),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  translate('Quick category'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final key in kTicketCategoryKeys)
                      Builder(builder: (context) {
                        final label = translate(key);
                        final selected =
                            _note.text.trimLeft().startsWith('[$label]');
                        return _HistoryFilterPill(
                          label: label,
                          selected: selected,
                          onTap: () {
                            final next =
                                toggleTicketCategoryPrefix(_note.text, label);
                            setState(() {
                              _note.value = TextEditingValue(
                                text: next,
                                selection: TextSelection.collapsed(
                                    offset: next.length),
                              );
                            });
                          },
                        );
                      }),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _note,
                  autofocus: widget.justEnded,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: translate('Admin note'),
                    hintText:
                        translate('What was the problem and how was it solved?'),
                    alignLabelWithHint: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (noteBy.isNotEmpty)
                Text(
                    '${translate('Last edited by')} $noteBy · ${when('note_at')}',
                    style: TextStyle(fontSize: 11, color: muted)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(translate(widget.justEnded ? 'Later' : 'Close'))),
        if (!widget.readOnly)
          ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(translate('Save note'))),
      ],
    );
  }
}


class _HistoryFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _HistoryFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final fill = PdTokens.accentFill(context);
    final radius = BorderRadius.circular(PdTokens.radiusPill);
    return Material(
      color: selected ? fill : PdTokens.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: selected ? fill : PdTokens.border(context)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        hoverColor: selected
            ? Colors.white.withOpacity(0.12)
            : accent.withOpacity(0.08),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected
                  ? Colors.white
                  : Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ),
      ),
    );
  }
}
