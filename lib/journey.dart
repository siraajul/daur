import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'diet.dart';
import 'activity_anim.dart' show SlideIn;
import 'adaptive.dart';
import 'fasting.dart' show FastingScreen;
import 'food.dart' show FoodScreen, pickDiet;
import 'food_db.dart';
import 'gym.dart' show GymScreen;
import 'plan.dart';
import 'store.dart';
import 'targets.dart';
import 'theme.dart';
import 'today.dart' show niceDate, thousands;
import 'ui.dart';

/// A change on the way: the day it starts, what it is, and one line about it.
typedef Milestone = ({int day, IconData icon, String title, String sub});

/// Everything that changes over the 12 weeks, in order: steps going up, the junk rule, each month's
/// weight, the end.
List<Milestone> milestonesOf(Store s) => <Milestone>[
  (
    day: 1,
    icon: Icons.flag_outlined,
    title: tr('Start'),
    sub: tr('{0} kg · 7,000 steps a day', [s.startKg.toStringAsFixed(1)]),
  ),
  (
    day: 15,
    icon: Icons.directions_walk_rounded,
    title: tr('8,000 steps a day'),
    sub: tr('Up from 7,000'),
  ),
  (
    day: 29,
    icon: Icons.directions_walk_rounded,
    title: tr('10,000 steps a day'),
    sub: tr('Up from 8,000, and it stays there'),
  ),
  (
    day: 31,
    icon: Icons.fastfood_outlined,
    title: tr('One junk meal a week'),
    sub: tr('Month 1 keeps it to a minimum'),
  ),
  for (final (name, range, day) in s.targets)
    (
      day: day,
      icon: day >= laps
          ? Icons.emoji_events_outlined
          : Icons.monitor_weight_outlined,
      title: tr('{0} kg', [range]),
      sub: day >= laps ? tr('Day {0}, the finish', [laps]) : tr('{0} target', [tr(name)]),
    ),
]..sort((a, b) => a.day.compareTo(b.day));

/// Plan: the 12 weeks as a road with what changes and when, this week's asks, the days you train,
/// and what you eat. Everything that shapes the days ahead lives here.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key, required this.store, required this.onPickStart});
  final Store store;
  final VoidCallback onPickStart;

  void _open(BuildContext context, Widget page) => Navigator.push(
    context,
    isIOS(context)
        ? CupertinoPageRoute(builder: (_) => page)
        : MaterialPageRoute(builder: (_) => page),
  );

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final start = DateTime.parse(s.startDay);
    final end = DateTime(start.year, start.month, start.day + laps - 1);
    final left = laps - s.lap;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Your 12 weeks'), style: t.title()),
                Text(
                  left > 0
                      ? tr('Ends {0} · {1} {2} to go', [niceDate(end), left, left == 1 ? tr('day') : tr('days')])
                      : tr('Ended {0}', [niceDate(end)]),
                  style: t.meta(),
                ),
              ],
            ),
          ),
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            child: _Weeks(store: s),
          ),
          SectionHead(tr('This week'), side: tr('Week {0}', [s.cutWeek])),
          _week(t, s),
          SectionHead(tr('What changes')),
          _Road(store: s),
          SectionHead(tr('Training')),
          _training(context, t, s),
          SectionHead(tr('Food')),
          RowGroup(
            children: [
              RowLine(
                icon: Icons.restaurant_outlined,
                title: tr('Your meals'),
                sub: tr('What to eat, what to keep rare'),
                onTap: () => _open(context, FoodScreen(store: s)),
              ),
              RowLine(
                icon: Icons.eco_outlined,
                title: tr('What you eat'),
                value: dietName(s.eats),
                onTap: () => pickDiet(context, s),
              ),
              RowLine(
                icon: Icons.hourglass_bottom_rounded,
                title: tr('Fasting'),
                value: s.ramadan ? tr('Ramadan') : s.fastPlan ?? tr('Off'),
                onTap: () => _open(context, FastingScreen(store: s)),
              ),
              RowLine(
                icon: Icons.menu_book_outlined,
                title: tr('Food database'),
                sub: tr('Calories of anything, and your own foods'),
                onTap: () => _open(context, FoodDbScreen(store: s)),
              ),
            ],
          ),
          SectionHead(tr('Set up')),
          RowGroup(
            children: [
              RowLine(
                icon: Icons.tune_rounded,
                title: tr('Daily targets'),
                value: tr('{0} kcal', [thousands(s.kcalGoal)]),
                onTap: () => _open(context, TargetsScreen(store: s)),
              ),
              RowLine(
                icon: Icons.event_outlined,
                title: tr('Start date'),
                value: niceDate(start),
                onTap: onPickStart,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// What this week asks, each with how far it has got.
  Widget _week(Daur t, Store s) {
    final days = s.weekDaysSoFar;
    final full = days
        .where((d) => (d == s.today ? s.legsDone : s.lapHistory[d] ?? 0) >= 4)
        .length;
    final target = s.stepTargetOn(s.today);
    final walked = days
        .where((d) => (s.stepsHistory[d] ?? 0) >= s.stepTargetOn(d))
        .length;
    final train = s.gymDays.length;
    Widget ask(String title, String value, double frac) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: t.body())),
              Text(value, style: t.sec()),
            ],
          ),
          const SizedBox(height: 8),
          Meter(frac: frac),
        ],
      ),
    );
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        children: [
          ask(tr('All meals logged'), tr('{0} of 7 days', [full]), full / 7),
          ask(tr('{0} steps', [thousands(target)]), tr('{0} of 7 days', [walked]), walked / 7),
          if (train > 0)
            ask(
              tr('Gym sessions'),
              tr('{0} of {1}', [s.gymThisWeek, train]),
              s.gymThisWeek / train,
            ),
        ],
      ),
    );
  }

  /// Which days and when. They put the session on Today's path.
  Widget _training(BuildContext context, Daur t, Store s) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TrainingDays(store: s),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => _open(context, GymScreen(store: s)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(tr('Workout'), style: t.body()),
                        Text(tr('Next: {0} day', [tr(s.gymDay)]), style: t.meta()),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: t.ink2),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Twelve rings, a week each, as full as the meals logged in it.
class _Weeks extends StatelessWidget {
  const _Weeks({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    const n = laps ~/ 7;
    Widget week(int w) {
      final now = w == s.cutWeek, ahead = w > s.cutWeek;
      return Expanded(
        child: Semantics(
          label: ahead
              ? tr('Week {0}, ahead', [w])
              : tr('Week {0}{1}, {2} percent of meals logged', [w, now ? tr(', now') : '', (s.weekFull(w) * 100).round()]),
          excludeSemantics: true,
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: now ? t.accentSoft : null,
              ),
              child: Ring(
                frac: ahead ? 0 : s.weekFull(w),
                size: 40,
                stroke: 4,
                child: Text(
                  '$w',
                  style: t.x(
                    15,
                    color: ahead
                        ? t.outline
                        : now
                        ? t.accent
                        : t.ink,
                    weight: now ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var r = 0; r < 2; r++) ...[
          if (r > 0) const SizedBox(height: 10),
          Row(
            children: [
              for (var w = r * n ~/ 2 + 1; w <= (r + 1) * n ~/ 2; w++) week(w),
            ],
          ),
        ],
      ],
    );
  }
}

/// What changes and when, down one line: behind you ticked, the next one lit with its countdown.
class _Road extends StatelessWidget {
  const _Road({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final all = milestonesOf(s);
    // what's behind folds into its last step, so the road starts where you are
    final past = all.where((m) => m.day <= s.lap).toList();
    final ahead = all.where((m) => m.day > s.lap).toList();
    final shown = [if (past.isNotEmpty) past.last, ...ahead];
    final start = DateTime.parse(s.startDay);
    return Column(
      children: [
        for (final (i, m) in shown.indexed)
          SlideIn(
            i: i,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 40,
                    child: Column(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: m.day <= s.lap ? t.accent : t.accentSoft,
                            border: m == ahead.firstOrNull
                                ? Border.all(color: t.accent, width: 2.5)
                                : null,
                          ),
                          child: Icon(
                            m.day <= s.lap ? Icons.check_rounded : m.icon,
                            size: 19,
                            color: m.day <= s.lap ? t.onAccent : t.accent,
                          ),
                        ),
                        if (i < shown.length - 1)
                          Expanded(
                            child: Container(
                              width: 3,
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              decoration: BoxDecoration(
                                color: t.faint,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.day <= s.lap
                                ? tr('Now')
                                : m == ahead.firstOrNull
                                ? _in(m.day - s.lap)
                                : tr('Week {0} · {1}', [(m.day - 1) ~/ 7 + 1, niceDate(DateTime(start.year, start.month, start.day + m.day - 1))]),
                            style: t.meta(
                              m == ahead.firstOrNull ? t.accent : null,
                            ),
                          ),
                          Text(m.title, style: t.body()),
                          Text(m.sub, style: t.sec()),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static String _in(int days) => days == 1 ? tr('Tomorrow') : tr('In {0} days', [days]);
}

/// The weekdays you train and the time of day: they put the session on Today's path. Asked at
/// setup, changed on Plan.
class TrainingDays extends StatelessWidget {
  const TrainingDays({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final s = store;
    final names = [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')];
    const order = [6, 7, 1, 2, 3, 4, 5]; // the week starts on Saturday here
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Days you train'), style: t.body()),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (i, d) in order.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: s.gymDays.contains(d),
                    label: names[d - 1],
                    excludeSemantics: true,
                    child: Press(
                      scale: .92,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          s.setGymDay(d, !s.gymDays.contains(d));
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: s.gymDays.contains(d) ? t.accent : t.faint,
                            borderRadius: BorderRadius.circular(Daur.rInner),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              names[d - 1],
                              style: t.x(
                                13,
                                color: s.gymDays.contains(d)
                                    ? t.onAccent
                                    : t.ink2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Segments<int>(
            items: [
              (7, tr('Morning'), Icons.wb_twilight_rounded),
              (12, tr('Midday'), Icons.wb_sunny_outlined),
              (18, tr('Evening'), Icons.nights_stay_outlined),
            ],
            value: s.gymHour,
            onChanged: s.setGymHour,
          ),
        ],
      ),
    );
  }
}
