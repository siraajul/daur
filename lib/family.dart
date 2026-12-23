import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'cloud.dart';
import 'friends.dart' show CodeBlock, CodeEntry, ErrorNote, Face;
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, thousands;
import 'ui.dart';
import 'visuals.dart';

/// Together → Family: who has closed today, who is still to, everyone's streak. Join with a code,
/// share yours.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key, required this.store});
  final Store store;
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await f();
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, c]),
      builder: (context, _) {
        final s = widget.store, code = s.familyId;
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Family')),
                const SizedBox(height: 16),
                if (!c.signedIn || code == null) ...[
                  SlideIn(
                    i: 0,
                    after: Duration.zero,
                    child: Intro(
                      icon: Icons.groups_outlined,
                      title: tr('Close the day as a family'),
                      points: [
                        (
                          Icons.restaurant_outlined,
                          tr('See who has logged all four meals today'),
                        ),
                        (
                          Icons.local_fire_department_outlined,
                          tr('Everyone\'s streak on one board'),
                        ),
                        (
                          Icons.lock_outline_rounded,
                          tr('Only people with the code can see the board'),
                        ),
                      ],
                      actions: [
                        if (!c.signedIn)
                          GoogleButton(
                            busy: c.busy,
                            onPressed: () => c.signInWithGoogle(),
                          )
                        else
                          Cta(
                            label: tr('Start a family board'),
                            onTap: _busy ? null : () => _run(c.createFamily),
                          ),
                      ],
                    ),
                  ),
                  if (c.signedIn) ...[
                    SectionHead(tr('Or join one')),
                    CodeEntry(
                      controller: _code,
                      busy: _busy,
                      onJoin: () => _run(() => c.joinFamily(_code.text)),
                    ),
                  ],
                ] else ...[
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: c.board(code),
                    builder: (context, snap) {
                      final invite = CodeBlock(
                        label: tr('Family code'),
                        code: code,
                        share:
                            tr('Join our family board on Daur: install it, open Together → Family and enter {0}', [code]),
                      );
                      // nobody else yet: the code is the thing to use
                      final alone = snap.hasData && snap.data!.length < 2;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (alone) ...[invite, const SizedBox(height: 10)],
                          // asking again keeps the old error until the answer comes
                          if (snap.hasError &&
                              snap.connectionState != ConnectionState.waiting)
                            Trouble(
                              what: tr('the board'),
                              onRetry: () => setState(() {}),
                            )
                          else if (!snap.hasData)
                            const Panel(
                              padding: EdgeInsets.all(48),
                              child: Center(
                                child: CircularProgressIndicator.adaptive(),
                              ),
                            )
                          else
                            FamilyBoard(
                              rows: snap.data!,
                              me: c.user?.uid,
                              today: s.today,
                            ),
                          if (!alone) ...[
                            SectionHead(tr('Add someone')),
                            invite,
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => c.leaveFamily(),
                    child: Text(tr('Leave this board'), style: t.sec(t.ink)),
                  ),
                ],
                if (_error != null) ErrorNote(_error!),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The family's day: how many have closed it on one ring, then each person with their own ring,
/// what they still need, and their streak. Whoever has logged most comes first, then the longer
/// streak.
class FamilyBoard extends StatelessWidget {
  const FamilyBoard({
    super.key,
    required this.rows,
    required this.me,
    required this.today,
  });
  final List<Map<String, dynamic>>
  rows; // board rows: name, photoUrl, legs, day, streak, perfect, week, extra
  final String? me;
  final String today;

  int _legs(Map r) => r['day'] == today ? (r['legs'] as num? ?? 0).toInt() : 0;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final sorted = [...rows]
      ..sort((a, b) {
        final l = _legs(b).compareTo(_legs(a));
        return l != 0
            ? l
            : (b['streak'] as num? ?? 0).compareTo(a['streak'] as num? ?? 0);
      });
    if (sorted.isEmpty) return const SizedBox.shrink();
    final n = sorted.length;
    final closed = sorted.where((r) => _legs(r) >= 4).length;
    final all = closed == n;
    final waiting = [
      for (final r in sorted)
        if (_legs(r) < 4)
          r['uid'] == me
              ? tr('you')
              : (r['name'] as String? ?? '').split(' ').first,
    ];
    final who = switch (waiting.length) {
      0 => tr('Every meal logged. See you tomorrow!'),
      1 => tr('Waiting for {0}', [waiting.first]),
      2 => tr('Waiting for {0} and {1}', [waiting[0], waiting[1]]),
      final w => tr('Waiting for {0}, {1} and {2} more', [waiting[0], waiting[1], w - 2]),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Confetti(
          burst: all && n > 1,
          onShow: true,
          child: Panel(
            child: Row(
              children: [
                Semantics(
                  label: tr('{0} of {1} closed today', [closed, n]),
                  excludeSemantics: true,
                  child: Ring(
                    frac: closed / n,
                    size: 92,
                    stroke: 9,
                    child: Text(
                      '$closed/$n',
                      textScaler: TextScaler.noScaling,
                      style: t.x(24, weight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        all ? tr('Everyone closed today') : tr('Closed today'),
                        style: t.head(),
                      ),
                      const SizedBox(height: 4),
                      Text(who, style: t.sec()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SectionHead(tr('Everyone')),
        RowGroup(
          indent: 78,
          children: [
            for (final (i, r) in sorted.indexed)
              SlideIn(
                i: i,
                child: _Member(
                  row: r,
                  legs: _legs(r),
                  opened: r['day'] == today,
                  me: r['uid'] == me,
                  week: raceWeekStart(today),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Member extends StatelessWidget {
  const _Member({
    required this.row,
    required this.legs,
    required this.opened,
    required this.me,
    required this.week,
  });
  final Map<String, dynamic> row;
  final int legs;
  final bool me, opened; // opened: Daur, today
  final String week; // this race week: older rows' extra kcal don't count

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final name = row['name'] as String? ?? '';
    final streak = (row['streak'] as num? ?? 0).toInt();
    final extra = row['week'] == week ? (row['extra'] as num? ?? 0).toInt() : 0;
    final closed = legs >= 4;
    final left = 4 - legs;
    return Container(
      color: me ? t.accentSoft.withValues(alpha: .55) : null,
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
      child: Row(
        children: [
          Semantics(
            label: tr('{0} of 4 meals today', [legs]),
            child: Face(
              name: name,
              photo: row['photoUrl'] as String?,
              size: 50,
              ring: legs / 4,
              fill: me ? t.card : null,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        me ? tr('{0} (you)', [name]) : name,
                        style: t.body(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (row['perfect'] == true && closed) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: t.accent,
                        semanticLabel: tr('Perfect day'),
                      ),
                    ],
                  ],
                ),
                Text(
                  closed
                      ? tr('Closed today')
                      : !opened
                      ? tr('Not opened Daur today')
                      : tr('{0} {1} to go', [left, left == 1 ? tr('meal') : tr('meals')]),
                  style: closed
                      ? t.meta(t.accent).copyWith(fontWeight: FontWeight.w700)
                      : t.meta(),
                ),
                // kcal over their own target this week
                if (extra > 0)
                  Text(
                    tr('+{0} kcal extra this week', [thousands(extra)]),
                    style: t.meta(t.alert),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            label: tr('{0} day streak', [streak]),
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 22,
                  color: streak > 0 ? t.accent : t.outline,
                ),
                const SizedBox(width: 2),
                Text('$streak', style: t.x(19)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
