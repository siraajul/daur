import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'burn.dart' show logMove;
import 'day.dart';
import 'moments.dart';
import 'plan.dart';
import 'progress.dart' show ProgressScreen;
import 'spending.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart';
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show litres;
import 'workout.dart' show TreadmillScreen;

/// The + on every tab: anything that can be logged, one tap from anywhere. Food first, already on
/// the meal it is time for; then a tile each for the rest, showing where it stands today.
Future<void> showAddSheet(
  BuildContext context,
  Store s, {
  required int? steps,
  required Future<void> Function() onRefreshSteps,
}) async {
  final act = await showModalBottomSheet<VoidCallback>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Daur.of(context).ground,
    builder: (_) => _AddSheet(
      store: s,
      page: context,
      steps: steps,
      onRefreshSteps: onRefreshSteps,
    ),
  );
  if (context.mounted)
    act?.call(); // after the sheet is gone, over the page it came from
}

class _AddSheet extends StatelessWidget {
  const _AddSheet({
    required this.store,
    required this.page,
    required this.steps,
    required this.onRefreshSteps,
  });
  final Store store;
  final BuildContext page;
  final int? steps;
  final Future<void> Function() onRefreshSteps;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    void go(VoidCallback f) => Navigator.pop(context, f);
    void open(Widget w) =>
        go(() => Navigator.push(page, MaterialPageRoute(builder: (_) => w)));
    final now = DateTime.now();
    // the meal it's time for: the last one begun, still to log
    final due = dayPlan(
      s,
      now,
    ).where((x) => x.meal != null && x.state == DayState.due).lastOrNull?.meal;
    final min = s.sleepMin;
    final tiles = <(IconData, String, String, VoidCallback)>[
      (
        Icons.water_drop_outlined,
        tr('Glass of water'),
        tr('{0} of {1} L', [litres(s.water), litres(s.waterGoal)]),
        () => go(() {
          final snap = s.snapshot();
          addGlass(page, s);
          undoToast(page, tr('{0} L so far', [litres(s.water)]), () => s.restore(snap));
        }),
      ),
      (
        Icons.monitor_weight_outlined,
        tr('Weight'),
        s.latestKg == null
            ? tr('First weigh-in')
            : tr('{0} kg', [s.latestKg!.toStringAsFixed(1)]),
        () => go(() => ProgressScreen.logWeight(page, s)),
      ),
      (
        Icons.fitness_center_rounded,
        tr('Gym session'),
        tr('{0} day', [tr(s.gymDay)]),
        () => go(() => openSession(page, s)),
      ),
      (
        Icons.directions_run_rounded,
        tr('Treadmill'),
        s.cardio.isEmpty
            ? tr('Start the clock')
            : tr('{0} min today', [s.cardio.fold(0, (a, c) => a + c.seconds) ~/ 60]),
        () => open(TreadmillScreen(store: s)),
      ),
      // what no counter sees: cycling, stairs, badminton, swimming
      (
        Icons.sports_tennis_rounded,
        tr('Sport'),
        s.moves.isEmpty
            ? tr('Cycling, badminton…')
            : tr('{0} min today', [s.moves.fold<int>(0, (a, m) => a + m.minutes)]),
        () => go(() => logMove(page, s)),
      ),
      (
        Icons.bedtime_outlined,
        tr('Sleep'),
        min == null
            ? tr('Last night')
            : tr('{0} h {1}', [min ~/ 60, (min % 60).toString().padLeft(2, '0')]),
        () => go(() async {
          final m = await askSleep(page, initial: min);
          if (m != null && page.mounted) logSleep(page, s, m);
        }),
      ),
      // steps from Health count themselves
      if (steps == null)
        (
          Icons.directions_walk_rounded,
          tr('Steps'),
          thousands(s.stepsToday),
          () => go(() => enterSteps(page, s, onRefreshSteps)),
        ),
      (
        Icons.account_balance_wallet_outlined,
        tr('Spending'),
        tr('৳{0} this month', [thousands(s.spentIn(s.today.substring(0, 7)))]),
        () => open(SpendingScreen(store: s)),
      ),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(tr('What did you eat?'), style: t.title()),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in meals)
                  _MealPill(
                    icon: mealIcon(m.id),
                    label: tr(m.name),
                    on: m == due,
                    done: s.done.containsKey(m.id),
                    onTap: () => go(
                      () => openMeal(
                        page,
                        s,
                        meal: m,
                        n: (meals.indexOf(m) + 1) * 100,
                        other: !s.done.containsKey(m.id),
                      ),
                    ),
                  ),
                _MealPill(
                  icon: Icons.cookie_outlined,
                  label: tr('Something extra'),
                  on: false,
                  done: false,
                  onTap: () => go(() => openMeal(page, s)),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [Expanded(child: Text(tr('Or log'), style: t.head()))],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < tiles.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + 2; j++) ...[
                      if (j > i) const SizedBox(width: 10),
                      Expanded(
                        child: j >= tiles.length
                            ? const SizedBox.shrink()
                            : Panel(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  tiles[j].$4();
                                },
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    IconDisc(tiles[j].$1, size: 40),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            tiles[j].$2,
                                            style: t
                                                .sec(t.ink)
                                                .copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(tiles[j].$3, style: t.meta()),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MealPill extends StatelessWidget {
  const _MealPill({
    required this.icon,
    required this.label,
    required this.on,
    required this.done,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool on, done; // on: it's time for this one
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final fg = on ? t.onAccent : t.ink;
    return Press(
      child: FilledButton.icon(
        onPressed: onTap,
        icon: Icon(
          done ? Icons.check_rounded : icon,
          size: 20,
          color: on ? t.onAccent : t.accent,
        ),
        label: Text(label, style: t.body(color: fg)),
        style: FilledButton.styleFrom(
          backgroundColor: on ? t.accent : t.card,
          foregroundColor: fg,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }
}
