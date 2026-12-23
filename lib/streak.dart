import 'dart:math' as math;


import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'badges.dart';
import 'motion.dart';
import 'store.dart';
import 'today.dart' show thousands;
import 'theme.dart';
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show Tiles;

/// Tap the flame on Today: the streak, the best one, a calendar of the days that count, and the medals.
class StreakScreen extends StatelessWidget {
  const StreakScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final s = store;
    final todayDone = s.counts(s.today);
    // 5 weeks, Monday-first rows, ending with this week
    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - 1) - 28,
    );
    final days = [
      for (var i = 0; i < 35; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            PageHeader(tr('Streak')),
            const SizedBox(height: 12),
            // the flame lands, the days count up beside it
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 20),
              child: Column(
                children: [
                  SpringValue(
                    value: 1,
                    spring: Springs.bouncy,
                    delay: const Duration(milliseconds: 120),
                    builder: (context, v) => Transform.scale(
                      scale: .5 + .5 * v,
                      child: Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: s.streak > 0 ? t.accentSoft : t.faint,
                        ),
                        child: Icon(
                          Icons.local_fire_department_rounded,
                          size: 56,
                          color: s.streak > 0 ? t.accent : t.outline,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Semantics(
                    label:
                        tr('{0} {1} in a row', [s.streak, s.streak == 1 ? tr('day') : tr('days')]),
                    excludeSemantics: true,
                    child: SpringValue(
                      value: s.streak.toDouble(),
                      delay: const Duration(milliseconds: 260),
                      builder: (context, v) => Text(
                        '${v.round()}',
                        style: t.x(72, weight: FontWeight.w800),
                      ),
                    ),
                  ),
                  ExcludeSemantics(
                    child: Text(
                      s.streak == 1 ? tr('day in a row') : tr('days in a row'),
                      style: t.x(18, color: t.ink2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                    decoration: BoxDecoration(
                      color: todayDone ? t.accent : t.accentSoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          todayDone
                              ? Icons.check_rounded
                              : Icons.restaurant_outlined,
                          size: 18,
                          color: todayDone ? t.onAccent : t.accent,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            todayDone
                                ? tr('Today counted')
                                : tr('Log one meal to {0}', [s.streak > 0 ? tr('keep it') : tr('start')]),
                            style: t.sec(todayDone ? t.onAccent : t.accent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // a freeze saves the streak on a missed day; one is earned every 7 days
            Tooltip(
              message: tr('A freeze saves the streak on a missed day. Earn one every 7 days.'),
              child: Tiles([
                (Icons.emoji_events_outlined, '${s.bestStreak}', tr('best streak')),
                (
                  Icons.ac_unit_rounded,
                  '${s.freezes}',
                  s.freezes == 1 ? tr('freeze left') : tr('freezes left'),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Panel(
              child: Column(
                children: [
                  Row(
                    children: [
                      for (var d = 1; d <= 7; d++)
                        Expanded(
                          child: Center(child: Text(dayLetter(d), style: t.meta())),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.count(
                    crossAxisCount: 7,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    children: [for (final d in days) _Day(store: s, day: d)],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _legend(
                        t,
                        _key(t, color: t.accent),
                        tr('perfect: meals, water, steps'),
                      ),
                      _legend(
                        t,
                        _key(t, color: Color.lerp(t.accentSoft, t.accent, .3)!),
                        tr('all 4 meals'),
                      ),
                      _legend(
                        t,
                        _key(t, color: t.accentSoft),
                        tr('a meal logged'),
                      ),
                      _legend(
                        t,
                        Icon(Icons.ac_unit_rounded, size: 13, color: t.ink),
                        tr('frozen'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Panel(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => RecapScreen(store: s)),
              ),
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  const IconDisc(Icons.insights_rounded, size: 40),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr('This week\'s recap'), style: t.body())),
                  Icon(Icons.chevron_right_rounded, color: t.ink2),
                ],
              ),
            ),
            SectionHead(tr('Medals')),
            if (nextMedal(s) case final next?) ...[
              _NextMedal(next),
              const SizedBox(height: 10),
            ],
            Panel(
              child: GridView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  // the disc, then two lines of name
                  mainAxisExtent:
                      74 + MediaQuery.textScalerOf(context).scale(36),
                ),
                children: [
                  for (final m in medalsFor(s))
                    _Medal(m: m, earned: s.seenHints.contains('badge:${m.id}')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _key(Daur t, {required Color color}) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );

  Widget _legend(Daur t, Widget mark, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      mark,
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: t.meta())),
    ],
  );
}

class _Day extends StatelessWidget {
  const _Day({required this.store, required this.day});
  final Store store;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final key = dayKey(day);
    final n = key == store.today ? store.legsDone : store.lapHistory[key] ?? 0;
    final what = store.frozenDays.contains(key)
        ? tr('frozen')
        : store.perfect(key)
        ? tr('perfect day')
        : n == 4
        ? tr('all 4 meals')
        : tr('{0} of 4 meals', [n]);
    return Semantics(
      label: '${day.day}: $what',
      excludeSemantics: true,
      child: _cell(context, key),
    );
  }

  Widget _cell(BuildContext context, String key) {
    final t = Daur.of(context);
    final isToday = key == store.today;
    final n = isToday ? store.legsDone : store.lapHistory[key] ?? 0;
    // days after today, and days before the plan started, are drawn faint
    final future =
        day.isAfter(DateTime.now()) || key.compareTo(store.startDay) < 0;
    final perfect = !future && store.perfect(key);
    if (store.frozenDays.contains(key)) {
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: t.faint),
        child: Icon(Icons.ac_unit_rounded, size: 16, color: t.ink2),
      );
    }
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: perfect
            ? t.accent
            : n == 4
            ? Color.lerp(t.accentSoft, t.accent, .3)
            : !future && store.counts(key)
            ? t.accentSoft
            : future
            ? null
            : t.faint,
        border: isToday ? Border.all(color: t.accent, width: 2.5) : null,
      ),
      child: Text(
        '${day.day}',
        style: t.meta(
          perfect
              ? t.onAccent
              : n == 4 || isToday
              ? t.ink
              : (future ? t.outline : null),
        ),
      ),
    );
  }
}

/// The one that's nearly there, with what's left to do for it.
class _NextMedal extends StatelessWidget {
  const _NextMedal(this.next);
  final (Milestone, int, int) next;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final (m, have, need) = next;
    final left = need - have;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 16),
      child: Row(
        children: [
          MedalDisc(m.icon, earned: false, size: 56),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Next: {0}', [m.title.toLowerCase()]), style: t.body()),
                Text(left == 1 ? tr('One to go') : tr('{0} to go', [left]), style: t.meta()),
                const SizedBox(height: 8),
                Meter(frac: have / need),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A medal: a pressed-metal edge, a ring inside it, its own picture. One still to come is the same
/// medal without its colour, not a padlock.
class MedalDisc extends StatelessWidget {
  const MedalDisc(this.icon, {super.key, required this.earned, this.size = 68});
  final IconData icon;
  final bool earned;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return CustomPaint(
      size: Size.square(size),
      painter: _DiscPainter(
        edge: earned ? t.accent : t.faint,
        face: earned ? t.accentSoft : t.card,
        ring: earned ? t.accent.withValues(alpha: .35) : t.faint,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Icon(icon, size: size * .4, color: earned ? t.accent : t.outline),
      ),
    );
  }
}

class _DiscPainter extends CustomPainter {
  const _DiscPainter({required this.edge, required this.face, required this.ring});
  final Color edge, face, ring;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    const waves = 16;
    final path = Path();
    for (var i = 0; i <= 192; i++) {
      final a = i / 192 * math.pi * 2;
      final p = c + Offset.fromDirection(a, r * (.965 + .035 * math.cos(a * waves)));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, Paint()..color = edge);
    canvas.drawCircle(c, r * .84, Paint()..color = face);
    canvas.drawCircle(
      c,
      r * .74,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = ring,
    );
  }

  @override
  bool shouldRepaint(_DiscPainter o) => o.edge != edge || o.face != face || o.ring != ring;
}

class _Medal extends StatelessWidget {
  const _Medal({required this.m, required this.earned});
  final Milestone m;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Column(
      children: [
        MedalDisc(m.icon, earned: earned),
        const SizedBox(height: 6),
        Text(
          m.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: t.meta(earned ? t.ink : t.ink2),
        ),
      ],
    );
  }
}

/// The week in one screen (Sunday's notification opens it): big numbers, one line each.
class RecapScreen extends StatelessWidget {
  const RecapScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final s = store;
    final w = s.week;
    final kg = w.kgChange;
    final tiles = <(IconData, String, String)>[
      (Icons.star_rounded, '${w.perfect}/7', tr('perfect days')),
      (
        Icons.monitor_weight_outlined,
        kg == null
            ? '—'
            : '${kg <= 0 ? '−' : '+'}${kg.abs().toStringAsFixed(1)}',
        kg == null ? tr('weigh 3+ mornings') : tr('kg vs last week'),
      ),
      (Icons.local_fire_department_rounded, '${s.streak}', tr('day streak')),
      (Icons.fitness_center_rounded, '${w.gym}', tr('gym sessions')),
      (Icons.water_drop_outlined, '${w.water}/7', tr('water days')),
      (
        Icons.directions_walk_rounded,
        w.steps == 0 ? '—' : thousands(w.steps),
        tr('steps a day'),
      ),
      (
        Icons.account_balance_wallet_outlined,
        '৳${thousands(w.spent)}',
        tr('spent'),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            PageHeader(tr('Your week')),
            const SizedBox(height: 12),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_verdict(w.full), style: t.title()),
                  const SizedBox(height: 14),
                  StepBar(n: 7, done: w.full, height: 10),
                  const SizedBox(height: 8),
                  Text(tr('{0} of 7 full days', [w.full]), style: t.sec()),
                ],
              ),
            ),
            const SizedBox(height: 10),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 56 + MediaQuery.textScalerOf(context).scale(72),
              ),
              children: [
                for (final (icon, big, label) in tiles)
                  Panel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: t.accent, size: 22),
                        const Spacer(),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            big,
                            style: t.x(28, weight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          label,
                          style: t.meta(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _verdict(int full) => full == 7
      ? tr('Seven for seven.')
      : full >= 5
      ? tr('A strong week.')
      : full >= 3
      ? tr('Halfway there. Next week, one more day.')
      : tr('A fresh week starts Monday.');
}
