import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'dau.dart';
import 'cloud.dart';
import 'coaching.dart';
import 'store.dart';
import 'targets.dart' show groundChip;
import 'theme.dart';
import 'today.dart' show Cta, thousands;
import 'ui.dart';
import 'visuals.dart';

/// Why a student needs the trainer now, most urgent first, in plain words. Empty = on track.
/// [d] is the student's summary, [at] when it was last published (they last opened Daur).
List<String> studentFlags(Map<String, dynamic> d, DateTime? at, DateTime now) {
  final out = <String>[];
  int n(String k) => (d[k] as num?)?.toInt() ?? 0;
  final lap = n('lap'), goal = n('goal');
  final idle = at == null
      ? 99
      : DateTime(
          now.year,
          now.month,
          now.day,
        ).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (idle >= 2)
    out.add(idle >= 99 ? tr('Never opened Daur') : tr('Not opened in {0} days', [idle]));
  final sessions = (d['sessions'] as List? ?? const []).cast<List>();
  if (lap >= 4) {
    if (sessions.isEmpty) {
      out.add(tr('No gym yet'));
    } else {
      final last = DateTime.parse(sessions.first[0] as String);
      final days = DateTime(
        now.year,
        now.month,
        now.day,
      ).difference(last).inDays;
      if (days >= 4) out.add(tr('No gym in {0} days', [days]));
    }
  }
  final kg = (d['kgWeek'] as num?)?.toDouble();
  if (kg != null) {
    if (goal == 0 && kg >= 0) out.add(tr('Weight not moving this week'));
    if (goal == 2 && kg <= 0) out.add(tr('Not gaining this week'));
    if (goal == 1 && kg.abs() > .5)
      out.add(kg > 0 ? tr('Weight creeping up') : tr('Losing when keeping'));
  }
  if (lap >= 7 && d['fullDays'] != null && n('fullDays') < 4)
    out.add(tr('Logged {0} of 7 days', [n('fullDays')]));
  if (d['day'] == dayKey(now)) {
    if (n('burnLeft') > 0)
      out.add(tr('{0} kcal over today', [thousands(n('burnLeft'))]));
    if (goal == 2 && n('eatLeft') > 0 && now.hour >= 20)
      out.add(tr('{0} kcal short today', [thousands(n('eatLeft'))]));
  }
  return out;
}

/// The one reason shown in clay: eating past the target.
bool isOver(String reason) => reason.endsWith(tr('kcal over today'));

typedef Progress = ({
  String name,
  String? photo,
  Map<String, dynamic> data,
  DateTime? at,
});

/// A trainer's students as a dashboard: who needs them first (with why), filters by goal, each
/// card this week's gym, weight pace and days logged; those on track in a short list under them. Tap a
/// student for their week.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({
    super.key,
    required this.store,
    this.standalone = false,
  });
  final Store store;
  final bool
  standalone; // the whole app (a trainer with no plan of their own), not a tab
  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _subs = <String, StreamSubscription<Progress?>>{};
  final _data = <String, Progress?>{};
  String _filter = 'all';

  /// One live subscription per student; added and dropped as the list changes.
  void _sync() {
    final owners = {for (final h in widget.store.helping) h['owner']!};
    for (final o in _subs.keys.where((o) => !owners.contains(o)).toList()) {
      _subs.remove(o)?.cancel();
      _data.remove(o);
    }
    for (final o in owners.where((o) => !_subs.containsKey(o))) {
      _subs[o] = Cloud.instance.progress(o).listen(
        (p) {
          if (mounted) setState(() => _data[o] = p);
        },
        onError: (_) {}, // no longer allowed: they stay "waiting"
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs.values) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, c]),
      builder: (context, _) {
        final s = widget.store;
        if (c.signedIn) _sync();
        final now = DateTime.now();
        final rows = [
          for (final h in s.helping)
            (
              h: h,
              p: _data[h['owner']],
              flags: _data[h['owner']] == null
                  ? <String>[]
                  : studentFlags(
                      _data[h['owner']]!.data,
                      _data[h['owner']]!.at,
                      now,
                    ),
            ),
        ];
        final need = rows.where((r) => r.flags.isNotEmpty).length;
        // the Sunday digest reads this count (reminders.dart)
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => s.noteStudents(need, rows.length),
        );
        bool keep(
          ({Map<String, String> h, Progress? p, List<String> flags}) r,
        ) => switch (_filter) {
          'need' => r.flags.isNotEmpty,
          'lose' || 'keep' || 'gain' =>
            ((r.p?.data['goal'] as num?)?.toInt() ?? 0) ==
                ['lose', 'keep', 'gain'].indexOf(_filter),
          _ => true,
        };
        final shown = rows.where(keep).toList()
          ..sort((a, b) {
            final f = b.flags.length.compareTo(a.flags.length);
            return f != 0
                ? f
                : (a.h['name'] ?? '').compareTo(b.h['name'] ?? '');
          });
        final needing = shown.where((r) => r.flags.isNotEmpty).toList(),
            fine = shown.where((r) => r.flags.isEmpty).toList();
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Row(
                  children: [
                    if (!widget.standalone) const BackArrow(),
                    Expanded(child: Text(tr('Students'), style: t.title())),
                  ],
                ),
                Text(
                  rows.isEmpty
                      ? tr('Add your first student with their code')
                      : need == 0
                      ? tr('All {0} on track', [rows.length])
                      : tr('{0} of {1} need you', [need, rows.length]),
                  style: t.sec(),
                ),
                const SizedBox(height: 14),
                if (!c.signedIn)
                  Intro(
                    icon: Icons.sports_outlined,
                    title: tr('All your students on one page'),
                    sub: tr('Sign in, then enter the code each student sends you'),
                    points: [
                      (
                        Icons.priority_high_rounded,
                        tr('Who needs you comes first, with why'),
                      ),
                      (
                        Icons.edit_outlined,
                        tr('Write their workout and diet chart'),
                      ),
                      (Icons.forum_outlined, tr('Notes and one-tap feedback')),
                    ],
                    actions: [
                      GoogleButton(
                        busy: c.busy,
                        onPressed: () => c.signInWithGoogle(),
                      ),
                    ],
                  )
                else ...[
                  if (rows.isNotEmpty)
                    // one line that scrolls sideways, so the students start higher up
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      child: Row(
                        children: [
                          for (final (k, label) in [
                            ('all', tr('All')),
                            ('need', tr('Needs me')),
                            ('lose', tr('Losing')),
                            ('keep', tr('Keeping')),
                            ('gain', tr('Gaining')),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: groundChip(
                                context,
                                label,
                                _filter == k,
                                () => setState(() => _filter = k),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (needing.isNotEmpty) ...[
                    SectionHead(tr('Needs you'), side: '${needing.length}'),
                    for (final (i, r) in needing.indexed)
                      SlideIn(
                        key: ValueKey(r.h['owner']),
                        i: i,
                        after: Duration.zero,
                        child: _StudentCard(
                          h: r.h,
                          p: r.p,
                          flags: r.flags,
                          store: s,
                        ),
                      ),
                  ],
                  if (fine.isNotEmpty) ...[
                    SectionHead(tr('On track'), side: '${fine.length}'),
                    SlideIn(
                      i: needing.length,
                      after: Duration.zero,
                      child: RowGroup(
                        indent: 72,
                        children: [
                          for (final r in fine)
                            _StudentRow(h: r.h, p: r.p, store: s),
                        ],
                      ),
                    ),
                  ],
                  if (shown.isEmpty && rows.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        tr('No one here'),
                        style: t.sec(),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (rows.isEmpty)
                    Panel(
                      child: Column(
                        children: [
                          Dau(mood: DauMood.waiting, size: 130),
                          Tip(
                            Icons.forum_outlined,
                            tr('They make the code in their Daur: Together → Coaches → Trainer'),
                          ),
                        ],
                      ),
                    ),
                  SectionHead(tr('Add a student')),
                  JoinByCode(store: s),
                ],
                if (widget.standalone) ...[
                  const SizedBox(height: 28),
                  Cta(
                    label: tr('Start my own plan too'),
                    muted: true,
                    onTap: () => s.setHelperOnly(false),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

void _open(BuildContext context, Map<String, String> h, Store store) =>
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HelperView(
          owner: h['owner']!,
          name: h['name']!,
          role: h['role'] ?? 'trainer',
          store: store,
        ),
      ),
    );

/// How much of today's calories they've eaten, for the ring; 0 when they haven't opened Daur today.
double _today(Map<String, dynamic> d) => d['day'] == dayKey(DateTime.now())
    ? ((d['kcal'] as num?) ?? 0) / math.max(1, (d['kcalGoal'] as num?) ?? 1)
    : 0;

String? _pace(Map<String, dynamic> d) {
  final kg = (d['kgWeek'] as num?)?.toDouble();
  return kg == null
      ? null
      : tr('{0}{1} kg', [kg <= 0 ? '−' : '+', kg.abs().toStringAsFixed(1)]);
}

/// A student who needs the trainer: every reason in words, then the week in three figures.
class _StudentCard extends StatelessWidget {
  const _StudentCard({
    required this.h,
    required this.p,
    required this.flags,
    required this.store,
  });
  final Map<String, String> h;
  final Progress? p;
  final List<String> flags;
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final d = p?.data ?? const <String, dynamic>{};
    final pace = _pace(d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () => _open(context, h, store),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonFace(
                  h['name'] ?? '',
                  photo: p?.photo,
                  size: 56,
                  ring: _today(d),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h['name'] ?? '',
                        style: t.head(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          goalWords[(d['goal'] as num?)?.toInt() ?? 0],
                          ago(p?.at),
                        ].where((x) => x.isNotEmpty).join(' · '),
                        style: t.meta(),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: t.ink2),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in flags)
                  ReasonTag(f, over: isOver(f)),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Figure(
                    '${(d['gymThisWeek'] as num?)?.toInt() ?? 0}',
                    tr('gym / week'),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: Figure(pace ?? '–', tr('this week'), size: 18)),
                if (d['fullDays'] != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Figure(
                      tr('{0} of 7', [(d['fullDays'] as num).toInt()]),
                      tr('days logged'),
                      size: 18,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A student on track (or not heard from yet): one line of the list.
class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.h, required this.p, required this.store});
  final Map<String, String> h;
  final Progress? p;
  final Store store;

  @override
  Widget build(BuildContext context) {
    final d = p?.data ?? const <String, dynamic>{};
    final pace = _pace(d);
    return RowLine(
      leading: PersonFace(
        h['name'] ?? '',
        photo: p?.photo,
        ring: p == null ? null : _today(d),
      ),
      title: h['name'] ?? '',
      sub: p == null
          ? tr('Waiting for their first update')
          : [
              goalWords[(d['goal'] as num?)?.toInt() ?? 0],
              tr('gym {0}/wk', [(d['gymThisWeek'] as num?)?.toInt() ?? 0]),
              if (pace != null) tr('{0}/wk', [pace]),
              ago(p!.at),
            ].where((x) => x.isNotEmpty).join(' · '),
      onTap: () => _open(context, h, store),
    );
  }
}
