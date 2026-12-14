// Staff directory, per-staff performance detail page, and self-service profile editor.

import 'dart:convert';
import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/jalali.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/common/widgets/help_history.dart';
import 'package:flutter_hbb/common/widgets/network_help.dart';
import 'package:flutter_hbb/common/widgets/pd_components.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:image/image.dart' as img;

const int _kMaxAvatarBytes = 32 * 1024;
final Map<String, Uint8List> _avatarCache = {};

Uint8List? _decodeAvatarB64(String cacheKey, String b64) {
  if (b64.isEmpty) return null;
  final cached = _avatarCache[cacheKey];
  if (cached != null) return cached;
  try {
    final bytes = base64Decode(b64);
    if (bytes.isEmpty) return null;
    if (_avatarCache.length > 120) _avatarCache.clear();
    _avatarCache[cacheKey] = bytes;
    return bytes;
  } catch (_) {
    return null;
  }
}

/// Center-crops [rawBytes] to a 160x160 square JPEG under 32 KB and returns base64.
String? prepareAvatarBytes(Uint8List rawBytes) {
  try {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final square = img.copyResizeCropSquare(
      decoded,
      size: 160,
      interpolation: img.Interpolation.average,
    );
    for (final q in const [80, 65, 50, 35]) {
      final encoded = img.encodeJpg(square, quality: q);
      if (encoded.length <= _kMaxAvatarBytes) {
        return base64Encode(encoded);
      }
    }
    return null;
  } catch (_) {
    return null;
  }
}

String formatHoursSummary(BuildContext context, int seconds) {
  if (seconds <= 0) return '0';
  return formatDuration(context, seconds);
}

String _initials(String fullName, String username) {
  final src = fullName.trim().isNotEmpty ? fullName.trim() : username.trim();
  if (src.isEmpty) return '?';
  final parts = src.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (parts.length >= 2) {
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
  return src.substring(0, math.min(2, src.length)).toUpperCase();
}

// ------------------------------------------------------------------ avatar

Color _staffBlue(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF60A5FA)
        : const Color(0xFF2563EB);

class StaffAvatar extends StatelessWidget {
  final String username;
  final String fullName;
  final String avatarB64;
  final String updatedAt;
  final double size;
  final bool? online;

  const StaffAvatar({
    super.key,
    required this.username,
    required this.fullName,
    this.avatarB64 = '',
    this.updatedAt = '',
    this.size = 44,
    this.online,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final bytes = _decodeAvatarB64(
        '$username|$updatedAt|${avatarB64.length}|${avatarB64.hashCode}',
        avatarB64);
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accent.withOpacity(0.13),
        border: Border.all(color: accent.withOpacity(0.26), width: 1.5),
        image: bytes != null
            ? DecorationImage(image: MemoryImage(bytes), fit: BoxFit.cover)
            : null,
      ),
      alignment: Alignment.center,
      child: bytes == null
          ? Text(
              _initials(fullName, username),
              style: TextStyle(
                color: accent,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
    if (online == null) return circle;
    final dotSize = math.max(10.0, size * 0.24);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          circle,
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: online!
                    ? PdTokens.success(context)
                    : PdTokens.muted(context).withOpacity(0.55),
                border: Border.all(color: PdTokens.surface(context), width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- directory tab

class StaffDirectoryView extends StatefulWidget {
  const StaffDirectoryView({super.key});

  @override
  State<StaffDirectoryView> createState() => StaffDirectoryViewState();
}

class StaffDirectoryViewState extends State<StaffDirectoryView> {
  final _search = TextEditingController();
  final _detailKey = GlobalKey<_StaffDetailViewState>();
  String _range = '30d';
  String _sort = 'hours'; // 'hours' | 'tickets' | 'online' | 'name'
  String? _selectedUsername;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _staff = [];
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    if (_selectedUsername != null) {
      await _detailKey.currentState?.reload();
    }
    await _loadOverview();
  }

  Future<void> _loadOverview() async {
    if (_loading) return;
    setState(() => _loading = true);
    final r = await HelpApi.staffOverview(range: _range);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = !r.ok;
      if (!r.ok) return;
      _summary = Map<String, dynamic>.from(r.data['team_summary'] as Map? ?? {});
      _staff = (r.data['staff'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    });
  }

  Map<String, dynamic>? _myEntry() {
    for (final s in _staff) {
      if (s['is_me'] == true) return s;
    }
    return null;
  }

  Future<void> _openMyProfile() async {
    final me = _myEntry();
    final saved = await showStaffProfileEditor(
      context,
      initialProfile: me?['profile'] is Map
          ? Map<String, dynamic>.from(me!['profile'] as Map)
          : null,
      fullName: (me?['full_name'] ?? StaffAuth.fullName) as String,
    );
    if (saved == true && mounted) {
      await reload();
    }
  }

  List<Map<String, dynamic>> _filteredStaff() {
    final q = _search.text.trim().toLowerCase();
    final list = _staff.where((s) {
      if (q.isEmpty) return true;
      final prof = s['profile'] is Map ? s['profile'] as Map : const {};
      final hay = [
        s['full_name'],
        s['username'],
        s['role'],
        prof['display_title'],
        prof['specialty'],
      ].whereType<String>().join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
    int numStat(Map<String, dynamic> s, String k) {
      final st = s['stats'];
      if (st is Map && st[k] is num) return (st[k] as num).toInt();
      return 0;
    }

    list.sort((a, b) {
      switch (_sort) {
        case 'tickets':
          final d = numStat(b, 'tickets_total') - numStat(a, 'tickets_total');
          if (d != 0) return d;
          return numStat(b, 'total_duration_sec') - numStat(a, 'total_duration_sec');
        case 'online':
          final ao = a['online'] == true ? 0 : 1;
          final bo = b['online'] == true ? 0 : 1;
          if (ao != bo) return ao - bo;
          return numStat(b, 'total_duration_sec') - numStat(a, 'total_duration_sec');
        case 'name':
          return ((a['full_name'] ?? '') as String)
              .toLowerCase()
              .compareTo(((b['full_name'] ?? '') as String).toLowerCase());
        default:
          final d = numStat(b, 'total_duration_sec') - numStat(a, 'total_duration_sec');
          if (d != 0) return d;
          return numStat(b, 'tickets_total') - numStat(a, 'tickets_total');
      }
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedUsername != null) {
      return _StaffDetailView(
        key: _detailKey,
        username: _selectedUsername!,
        initialRange: _range,
        onBack: () => setState(() => _selectedUsername = null),
        onProfileUpdated: _loadOverview,
      );
    }

    final muted = PdTokens.muted(context);
    final accent = PdTokens.accent(context);
    final visible = _filteredStaff();

    return RefreshIndicator(
      onRefresh: _loadOverview,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          _TeamKpiStrip(summary: _summary),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    hintText: translate('Search staff'),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
              ),
              for (final r in const [
                ('today', 'Today'),
                ('7d', '7 days'),
                ('30d', '30 days'),
                ('all', 'All'),
              ])
                _StaffPill(
                  label: translate(r.$2),
                  selected: _range == r.$1,
                  onTap: () {
                    if (_range != r.$1) {
                      setState(() => _range = r.$1);
                      _loadOverview();
                    }
                  },
                ),
              for (final s in const [
                ('hours', 'Hours'),
                ('tickets', 'Tickets'),
                ('online', 'Online'),
                ('name', 'Name'),
              ])
                _StaffPill(
                  label: translate(s.$2),
                  selected: _sort == s.$1,
                  subtle: true,
                  onTap: () => setState(() => _sort = s.$1),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withOpacity(0.4)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(PdTokens.radiusControl),
                  ),
                ),
                onPressed: _openMyProfile,
                icon: const Icon(Icons.person_outline_rounded, size: 16),
                label: Text(translate('My profile')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading && _staff.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_failed && _staff.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(translate('Cannot reach the server'),
                      style: TextStyle(color: muted)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                      onPressed: _loadOverview,
                      child: Text(translate('Retry'))),
                ]),
              ),
            )
          else if (visible.isEmpty)
            PdEmptyState(
              icon: Icons.badge_outlined,
              message: translate('No results'),
            )
          else
            LayoutBuilder(builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1040
                  ? 3
                  : constraints.maxWidth >= 640
                      ? 2
                      : 1;
              const gap = 10.0;
              final cardWidth =
                  (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final item in visible)
                    SizedBox(
                      width: cardWidth,
                      child: _StaffCard(
                        item: item,
                        onTap: () => setState(() =>
                            _selectedUsername = item['username'] as String),
                      ),
                    ),
                ],
              );
            }),
        ],
      ),
    );
  }
}

class _TeamKpiStrip extends StatelessWidget {
  final Map<String, dynamic> summary;
  const _TeamKpiStrip({required this.summary});

  @override
  Widget build(BuildContext context) {
    final online = (summary['online_staff'] as num?)?.toInt() ?? 0;
    final totalStaff = (summary['total_staff'] as num?)?.toInt() ?? 0;
    final solved = (summary['solved_tickets'] as num?)?.toInt() ?? 0;
    final open = (summary['open_tickets'] as num?)?.toInt() ?? 0;
    final totalSec = (summary['total_duration_sec'] as num?)?.toInt() ?? 0;
    final labs = (summary['total_labs'] as num?)?.toInt() ?? 0;

    final cards = [
      (
        translate('Online staff'),
        '$online / $totalStaff',
        Icons.people_alt_outlined,
        PdTokens.success(context),
      ),
      (
        translate('Solved tickets'),
        open > 0 ? '$solved (+$open)' : '$solved',
        Icons.task_alt_rounded,
        PdTokens.accent(context),
      ),
      (
        translate('Support hours'),
        formatHoursSummary(context, totalSec),
        Icons.schedule_rounded,
        _staffBlue(context),
      ),
      (
        translate('Labs supported'),
        '$labs',
        Icons.science_outlined,
        PdTokens.warning(context),
      ),
    ];

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 720 ? 4 : 2;
      const gap = 8.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final card in cards)
            SizedBox(
              width: w,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: PdTokens.surface(context),
                  borderRadius:
                      BorderRadius.circular(PdTokens.cardRadius(context)),
                  border: Border.all(color: PdTokens.border(context)),
                ),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: card.$4.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(card.$3, size: 17, color: card.$4),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          card.$2,
                          maxLines: 2,
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          card.$1,
                          maxLines: 2,
                          softWrap: true,
                          style: TextStyle(
                              fontSize: 11,
                              height: 1.35,
                              color: PdTokens.muted(context)),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
        ],
      );
    });
  }
}

class _StaffCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  const _StaffCard({required this.item, required this.onTap});

  @override
  State<_StaffCard> createState() => _StaffCardState();
}

class _StaffCardState extends State<_StaffCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final prof =
        item['profile'] is Map ? item['profile'] as Map : const <String, dynamic>{};
    final stats =
        item['stats'] is Map ? item['stats'] as Map : const <String, dynamic>{};
    final accent = PdTokens.accent(context);
    final muted = PdTokens.muted(context);
    final fullName = (item['full_name'] ?? item['username'] ?? '') as String;
    final username = (item['username'] ?? '') as String;
    final title = (prof['display_title'] ?? '') as String;
    final specialty = (prof['specialty'] ?? '') as String;
    final subtitle = title.isNotEmpty
        ? title
        : (specialty.isNotEmpty ? specialty : username);
    final online = item['online'] == true;
    final isMe = item['is_me'] == true;
    final solved = (stats['tickets_solved'] as num?)?.toInt() ?? 0;
    final open = (stats['tickets_open'] as num?)?.toInt() ?? 0;
    final durSec = (stats['total_duration_sec'] as num?)?.toInt() ?? 0;
    final labs = (stats['labs_count'] as num?)?.toInt() ?? 0;
    final radius = BorderRadius.circular(PdTokens.cardRadius(context));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: PdTokens.surface(context),
        borderRadius: radius,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: _hovered ? accent.withOpacity(0.5) : PdTokens.border(context),
              ),
              boxShadow: _hovered
                  ? [
                      BoxShadow(
                        color: accent.withOpacity(0.08),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  StaffAvatar(
                    username: username,
                    fullName: fullName,
                    avatarB64: (prof['avatar'] ?? '') as String,
                    updatedAt: (prof['updated_at'] ?? '') as String,
                    size: 46,
                    online: online,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(
                              fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: accent.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                translate('You'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ]),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: muted),
                ]),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _MetricChip(
                      icon: Icons.task_alt_rounded,
                      label: '$solved ${translate('Solved')}',
                      color: accent,
                    ),
                    if (open > 0)
                      _MetricChip(
                        icon: Icons.circle,
                        label: '$open ${translate('Open status')}',
                        color: PdTokens.success(context),
                      ),
                    _MetricChip(
                      icon: Icons.schedule_rounded,
                      label: formatHoursSummary(context, durSec),
                      color: _staffBlue(context),
                    ),
                    _MetricChip(
                      icon: Icons.science_outlined,
                      label: '$labs ${translate('Labs')}',
                      color: PdTokens.warning(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _MetricChip(
      {required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: icon == Icons.circle ? 7 : 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------- detail view

class _StaffDetailView extends StatefulWidget {
  final String username;
  final String initialRange;
  final VoidCallback onBack;
  final VoidCallback onProfileUpdated;

  const _StaffDetailView({
    super.key,
    required this.username,
    required this.initialRange,
    required this.onBack,
    required this.onProfileUpdated,
  });

  @override
  State<_StaffDetailView> createState() => _StaffDetailViewState();
}

class _StaffDetailViewState extends State<_StaffDetailView> {
  late String _range = widget.initialRange;
  int _subTab = 0; // 0 = Labs supported, 1 = Ticket log
  Map<String, dynamic>? _staff;
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _labs = [];
  List<Map<String, dynamic>> _daily = [];
  List<Map<String, dynamic>> _sessions = [];
  bool _more = false;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() => _load(append: false);

  Future<void> _load({required bool append}) async {
    if (_loading) return;
    setState(() => _loading = true);
    final before =
        append && _sessions.isNotEmpty ? _sessions.last['hid'] as int : 0;
    final r = await HelpApi.staffDetail(widget.username,
        range: _range, before: before);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = !r.ok;
      if (!r.ok) return;
      _staff = Map<String, dynamic>.from(r.data['staff'] as Map? ?? {});
      _stats = Map<String, dynamic>.from(r.data['stats'] as Map? ?? {});
      _labs = (r.data['labs'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _daily = (r.data['daily_hours'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final next = (r.data['sessions'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _sessions = append ? [..._sessions, ...next] : next;
      _more = r.data['more'] == true;
    });
  }

  Future<void> _editProfile() async {
    final s = _staff;
    if (s == null) return;
    final saved = await showStaffProfileEditor(
      context,
      initialProfile: s['profile'] is Map
          ? Map<String, dynamic>.from(s['profile'] as Map)
          : null,
      fullName: (s['full_name'] ?? s['username'] ?? '') as String,
    );
    if (saved == true && mounted) {
      await reload();
      widget.onProfileUpdated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final muted = PdTokens.muted(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: Text(translate('Back to staff')),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final r in const [
                  ('today', 'Today'),
                  ('7d', '7 days'),
                  ('30d', '30 days'),
                  ('all', 'All'),
                ])
                  _StaffPill(
                    label: translate(r.$2),
                    selected: _range == r.$1,
                    onTap: () {
                      if (_range != r.$1) {
                        setState(() => _range = r.$1);
                        reload();
                      }
                    },
                  ),
                IconButton(
                  tooltip: translate('Refresh'),
                  onPressed: _loading ? null : reload,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loading && _staff == null)
          const Expanded(
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (_failed && _staff == null)
          Expanded(
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(translate('Cannot reach the server'),
                    style: TextStyle(color: muted)),
                const SizedBox(height: 12),
                OutlinedButton(
                    onPressed: reload, child: Text(translate('Retry'))),
              ]),
            ),
          )
        else if (_staff != null)
          Expanded(
            child: RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  _buildProfileHero(context, accent, muted),
                  const SizedBox(height: 12),
                  _buildStatsRow(context, accent),
                  if (_daily.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _DailyActivityCard(daily: _daily),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _StaffPill(
                        label:
                            '${translate('Labs supported')} (${_labs.length})',
                        selected: _subTab == 0,
                        onTap: () => setState(() => _subTab = 0),
                      ),
                      _StaffPill(
                        label:
                            '${translate('Ticket log')} (${_stats['tickets_total'] ?? _sessions.length})',
                        selected: _subTab == 1,
                        onTap: () => setState(() => _subTab = 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_subTab == 0)
                    _buildLabsList(context, accent, muted)
                  else
                    _buildSessionsList(context, accent, muted),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProfileHero(BuildContext context, Color accent, Color muted) {
    final s = _staff!;
    final prof =
        s['profile'] is Map ? s['profile'] as Map : const <String, dynamic>{};
    final fullName = (s['full_name'] ?? s['username'] ?? '') as String;
    final username = (s['username'] ?? '') as String;
    final isMe = s['is_me'] == true;
    final online = s['online'] == true;
    final title = (prof['display_title'] ?? '') as String;
    final specialty = (prof['specialty'] ?? '') as String;
    final phoneExt = (prof['phone_ext'] ?? '') as String;
    final shift = (prof['shift'] ?? '') as String;
    final bio = (prof['bio'] ?? '') as String;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
        border: Border.all(color: PdTokens.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StaffAvatar(
              username: username,
              fullName: fullName,
              avatarB64: (prof['avatar'] ?? '') as String,
              updatedAt: (prof['updated_at'] ?? '') as String,
              size: 68,
              online: online,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        fullName,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (isMe)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                        ),
                        onPressed: _editProfile,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: Text(translate('Edit profile')),
                      ),
                  ]),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        username,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      if (title.isNotEmpty)
                        Text('· $title',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: accent)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: (online ? PdTokens.success(context) : muted)
                              .withOpacity(0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          translate(online ? 'Online' : 'Offline'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: online ? PdTokens.success(context) : muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (specialty.isNotEmpty ||
                      phoneExt.isNotEmpty ||
                      shift.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      if (specialty.isNotEmpty)
                        _MetaTag(
                            icon: Icons.build_outlined, label: specialty),
                      if (phoneExt.isNotEmpty)
                        _MetaTag(
                            icon: Icons.phone_outlined,
                            label: phoneExt,
                            ltr: true),
                      if (shift.isNotEmpty)
                        _MetaTag(
                            icon: Icons.access_time_rounded, label: shift),
                    ]),
                  ],
                ],
              ),
            ),
          ]),
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(PdTokens.radiusControl),
              ),
              child: Text(bio, style: const TextStyle(fontSize: 13, height: 1.5)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatsRow(BuildContext context, Color accent) {
    final solved = (_stats['tickets_solved'] as num?)?.toInt() ?? 0;
    final open = (_stats['tickets_open'] as num?)?.toInt() ?? 0;
    final fromQueue = (_stats['tickets_from_queue'] as num?)?.toInt() ?? 0;
    final direct = (_stats['tickets_direct'] as num?)?.toInt() ?? 0;
    final totalSec = (_stats['total_duration_sec'] as num?)?.toInt() ?? 0;
    final avgDur = (_stats['avg_duration_sec'] as num?)?.toInt();
    final labsCount = (_stats['labs_count'] as num?)?.toInt() ?? 0;
    final withNote = (_stats['with_note_count'] as num?)?.toInt() ?? 0;

    final items = [
      (
        translate('Solved tickets'),
        '$solved',
        '$fromQueue ${translate('Queue')} · $direct ${translate('Direct')}',
        accent,
      ),
      (
        translate('Open sessions'),
        '$open',
        open > 0 ? translate('Active now') : translate('None active'),
        PdTokens.success(context),
      ),
      (
        translate('Support hours'),
        formatHoursSummary(context, totalSec),
        avgDur != null
            ? '${translate('Avg')}: ${formatDuration(context, avgDur)}'
            : '—',
        _staffBlue(context),
      ),
      (
        translate('Labs supported'),
        '$labsCount',
        '$withNote ${translate('With note')}',
        PdTokens.warning(context),
      ),
    ];

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 680 ? 4 : 2;
      const gap = 8.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final it in items)
            SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PdTokens.surface(context),
                  borderRadius:
                      BorderRadius.circular(PdTokens.cardRadius(context)),
                  border: Border.all(color: PdTokens.border(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(it.$1,
                        maxLines: 2,
                        softWrap: true,
                        style: TextStyle(
                            fontSize: 11,
                            height: 1.35,
                            color: PdTokens.muted(context))),
                    const SizedBox(height: 4),
                    Text(
                      it.$2,
                      maxLines: 2,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: RegExp(r'^\d+$').hasMatch(it.$2) ? 17 : 15,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                        color: it.$4,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(it.$3,
                        maxLines: 2,
                        softWrap: true,
                        style: TextStyle(
                            fontSize: 11,
                            height: 1.35,
                            color: PdTokens.muted(context))),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildLabsList(BuildContext context, Color accent, Color muted) {
    if (_labs.isEmpty) {
      return PdEmptyState(
        icon: Icons.science_outlined,
        message: translate('No lab sessions in this period'),
      );
    }
    final f = TehranFormat(Directionality.of(context) == TextDirection.rtl);
    return Column(
      children: [
        for (final lab in _labs)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: PdTokens.surface(context),
              borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
              border: Border.all(color: PdTokens.border(context)),
            ),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.science_outlined, size: 18, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(
                          (lab['lab_name'] ?? lab['peer_id'] ?? '') as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (((lab['lab_id'] as num?)?.toInt() ?? 0) > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '#${lab['lab_id']}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                                fontSize: 11,
                                color: muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ]),
                          ),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 3),
                    Wrap(spacing: 10, runSpacing: 4, children: [
                      Text(
                        '${lab['sessions_count'] ?? 0} ${translate('Sessions')}',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      if (parseServerTime(lab['last_at']) != null)
                        Text(
                          f.dateTime(parseServerTime(lab['last_at'])!),
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _MetricChip(
                icon: Icons.schedule_rounded,
                label: formatHoursSummary(
                    context, (lab['total_duration_sec'] as num?)?.toInt() ?? 0),
                color: _staffBlue(context),
              ),
            ]),
          ),
      ],
    );
  }

  Widget _buildSessionsList(BuildContext context, Color accent, Color muted) {
    if (_sessions.isEmpty) {
      return PdEmptyState(
        icon: Icons.history_rounded,
        message: translate('No support sessions yet'),
      );
    }
    final f = TehranFormat(Directionality.of(context) == TextDirection.rtl);
    final canEdit = _staff?['is_me'] == true || HelpApi.isSuperAdmin;
    return Column(
      children: [
        for (final it in _sessions)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: PdTokens.surface(context),
              borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
              border: Border.all(color: PdTokens.border(context)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
              onTap: () async {
                final saved = await showHistoryEntryDialog(context, it,
                    readOnly: !canEdit);
                if (saved != null && mounted) {
                  setState(() => it['admin_note'] = saved);
                }
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ((it['lab_name'] ?? '') as String).isNotEmpty
                              ? it['lab_name'] as String
                              : ((it['name'] ?? '') as String).isNotEmpty
                                  ? it['name'] as String
                                  : (it['id'] ?? '') as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Wrap(spacing: 8, runSpacing: 4, children: [
                          if (parseServerTime(it['accepted_at']) != null)
                            Text(
                              f.dateTime(parseServerTime(it['accepted_at'])!),
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                          if (((it['admin_note'] ?? '') as String)
                              .trim()
                              .isNotEmpty)
                            Text(
                              (it['admin_note'] as String).trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: accent),
                            ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _MetricChip(
                    icon: it['open'] == true
                        ? Icons.circle
                        : Icons.schedule_rounded,
                    label: it['open'] == true
                        ? translate('Open status')
                        : formatDuration(
                            context, (it['duration_sec'] as num?)?.toInt()),
                    color: it['open'] == true
                        ? PdTokens.success(context)
                        : _staffBlue(context),
                  ),
                ]),
              ),
            ),
          ),
        if (_more)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton(
              onPressed: _loading ? null : () => _load(append: true),
              child: Text(translate('Load more')),
            ),
          ),
      ],
    );
  }
}

class _DailyActivityCard extends StatelessWidget {
  final List<Map<String, dynamic>> daily;
  const _DailyActivityCard({required this.daily});

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final muted = PdTokens.muted(context);
    final f = TehranFormat(Directionality.of(context) == TextDirection.rtl);
    final maxSec = daily.fold<int>(
        60,
        (m, e) => math.max(m, (e['duration_sec'] as num?)?.toInt() ?? 0));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PdTokens.surface(context),
        borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
        border: Border.all(color: PdTokens.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            translate('Last 7 days activity'),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 88,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in daily)
                  Expanded(
                    child: Builder(builder: (context) {
                      final sec = (d['duration_sec'] as num?)?.toInt() ?? 0;
                      final tickets = (d['tickets'] as num?)?.toInt() ?? 0;
                      final dt = parseServerTime(d['day_iso']);
                      final dayLabel = dt != null
                          ? '${f.jalaliDay(dt).day}'
                          : '';
                      final frac = sec <= 0 ? 0.06 : (sec / maxSec).clamp(0.12, 1.0);
                      return Tooltip(
                        message:
                            '${formatHoursSummary(context, sec)} · $tickets ${translate('Tickets')}',
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: frac,
                                  child: Container(
                                    width: 18,
                                    decoration: BoxDecoration(
                                      color: sec > 0
                                          ? accent
                                          : PdTokens.border(context),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              dayLabel,
                              style: TextStyle(
                                fontSize: 11,
                                color: muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool ltr;
  const _MetaTag({required this.icon, required this.label, this.ltr = false});

  @override
  Widget build(BuildContext context) {
    final muted = PdTokens.muted(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PdTokens.border(context)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: muted),
        const SizedBox(width: 5),
        Text(
          label,
          textDirection: ltr ? TextDirection.ltr : null,
          style: TextStyle(fontSize: 12, color: muted),
        ),
      ]),
    );
  }
}

class _StaffPill extends StatelessWidget {
  final String label;
  final bool selected;
  final bool subtle;
  final VoidCallback onTap;

  const _StaffPill({
    required this.label,
    required this.selected,
    this.subtle = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final fill = PdTokens.accentFill(context);
    final radius = BorderRadius.circular(PdTokens.radiusPill);
    final bg = selected
        ? (subtle ? accent.withOpacity(0.14) : fill)
        : PdTokens.surface(context);
    final fg = selected
        ? (subtle ? accent : Colors.white)
        : Theme.of(context).textTheme.bodyMedium?.color;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
            color: selected ? (subtle ? accent : fill) : PdTokens.border(context)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        hoverColor: (selected && !subtle)
            ? Colors.white.withOpacity(0.12)
            : accent.withOpacity(0.08),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: fg),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- profile editor

Future<bool?> showStaffProfileEditor(
  BuildContext context, {
  Map<String, dynamic>? initialProfile,
  String? fullName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _StaffProfileEditorDialog(
      initialProfile: initialProfile ?? const {},
      fullName: fullName ?? StaffAuth.fullName,
    ),
  );
}

class _StaffProfileEditorDialog extends StatefulWidget {
  final Map<String, dynamic> initialProfile;
  final String fullName;

  const _StaffProfileEditorDialog({
    required this.initialProfile,
    required this.fullName,
  });

  @override
  State<_StaffProfileEditorDialog> createState() =>
      _StaffProfileEditorDialogState();
}

class _StaffProfileEditorDialogState extends State<_StaffProfileEditorDialog> {
  late final _title = TextEditingController(
      text: (widget.initialProfile['display_title'] ?? '') as String);
  late final _specialty = TextEditingController(
      text: (widget.initialProfile['specialty'] ?? '') as String);
  late final _phone = TextEditingController(
      text: (widget.initialProfile['phone_ext'] ?? '') as String);
  late final _shift = TextEditingController(
      text: (widget.initialProfile['shift'] ?? '') as String);
  late final _bio = TextEditingController(
      text: (widget.initialProfile['bio'] ?? '') as String);

  late String _avatarB64 = (widget.initialProfile['avatar'] ?? '') as String;
  bool _avatarChanged = false;
  bool _removeAvatar = false;
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _title.dispose();
    _specialty.dispose();
    _phone.dispose();
    _shift.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;
      final file = res.files.first;
      Uint8List? raw = file.bytes;
      if (raw == null && file.path != null) {
        raw = await File(file.path!).readAsBytes();
      }
      if (raw == null) return;
      final encoded = prepareAvatarBytes(raw);
      if (!mounted) return;
      if (encoded == null) {
        setState(() => _error = translate('Image could not be processed'));
        return;
      }
      setState(() {
        _avatarB64 = encoded;
        _avatarChanged = true;
        _removeAvatar = false;
        _error = '';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = translate('Image could not be processed'));
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = '';
    });
    final body = <String, dynamic>{
      'display_title': _title.text.trim(),
      'specialty': _specialty.text.trim(),
      'phone_ext': _phone.text.trim(),
      'shift': _shift.text.trim(),
      'bio': _bio.text.trim(),
    };
    if (_removeAvatar) {
      body['remove_avatar'] = true;
    } else if (_avatarChanged && _avatarB64.isNotEmpty) {
      body['avatar'] = _avatarB64;
    }
    final r = await HelpApi.updateStaffProfile(body);
    if (!mounted) return;
    if (r.ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = translate('Changes could not be saved');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    final username = HelpApi.adminName ?? StaffAuth.username;

    return AlertDialog(
      title: Row(children: [
        Icon(Icons.account_circle_outlined, color: accent),
        const SizedBox(width: 8),
        Expanded(child: Text(translate('My profile'))),
      ]),
      content: SizedBox(
        width: math.min(480.0, MediaQuery.sizeOf(context).width - 48),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                StaffAvatar(
                  username: username,
                  fullName: widget.fullName,
                  avatarB64: _removeAvatar ? '' : _avatarB64,
                  updatedAt: _avatarChanged ? 'draft' : 'init',
                  size: 72,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _pickPhoto,
                      icon: const Icon(Icons.photo_camera_outlined, size: 16),
                      label: Text(translate('Choose photo')),
                    ),
                    if (_avatarB64.isNotEmpty && !_removeAvatar)
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                  _removeAvatar = true;
                                  _avatarChanged = false;
                                }),
                        child: Text(translate('Remove photo')),
                      ),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: translate('Job title'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _specialty,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: translate('Specialty'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phone,
                maxLength: 32,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: translate('Phone / extension'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _shift,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: translate('Work shift'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _bio,
                minLines: 2,
                maxLines: 4,
                maxLength: 300,
                decoration: InputDecoration(
                  labelText: translate('About me'),
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(_error,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(translate('Cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : Text(translate('Save')),
        ),
      ],
    );
  }
}
