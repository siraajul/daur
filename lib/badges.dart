import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'motion.dart';
import 'plan.dart' as plan;
import 'plan.dart' show laps;
import 'store.dart';

/// Milestones worth a medal. Each is earned once (remembered in the store's seen hints).
class Milestone {
  final String id, _title, _sub;
  final IconData icon;
  final bool Function(Store s) earned;
  const Milestone(this.id, this.icon, this._title, this._sub, this.earned, [this._args = const []]);
  final List<Object> _args; // what goes in {0} and {1}
  String get title => _args.isEmpty ? tr(_title) : tr(_title, [tr('${_args.first}')]);
  String get sub => _args.isEmpty ? tr(_sub) : tr(_sub, [tr('${_args.first}'), _args.last]);
}

/// Loss on the 7-day trend (3+ weigh-ins), so one light morning can't mint a medal. Only a Lose
/// goal earns kg-down medals; a Gain goal earns kg-up ones.
double _lost(Store s) =>
    s.goal != 0 || s.trendKg == null ? 0 : s.startKg - s.trendKg!;
double _gained(Store s) =>
    s.goal != 2 || s.trendKg == null ? 0 : s.trendKg! - s.startKg;

/// Month targets are the person's own (plan.dart's for the original plan); medals are by name.
/// Reached = the trend is past the range's near edge in the goal's direction (Keep: inside it).
bool _hit(Store s, String month) {
  final t = s.targets.where((x) => x.$1 == month).firstOrNull;
  final kg = s.trendKg;
  if (t == null || kg == null) return false;
  final [lo, hi] = [for (final v in t.$2.split('–')) double.parse(v)];
  return switch (s.goal) {
    1 => kg >= lo && kg <= hi,
    2 => kg >= lo,
    _ => kg <= hi,
  };
}

final medals = <Milestone>[
  Milestone(
    'weigh-1',
    Icons.monitor_weight_outlined,
    'First weigh-in',
    'The trend starts here. Weigh 3–7 mornings a week.',
    (s) => s.weights.isNotEmpty,
  ),
  Milestone(
    'kg-1',
    Icons.trending_down_rounded,
    '1 kg down',
    'The first one is the hardest to see. Keep logging.',
    (s) => _lost(s) >= 1,
  ),
  Milestone(
    'kg-2.5',
    Icons.trending_down_rounded,
    '2.5 kg down',
    'Right on the plan\'s pace.',
    (s) => _lost(s) >= 2.5,
  ),
  Milestone(
    'kg-5',
    Icons.emoji_events_outlined,
    '5 kg down',
    'Five kilos lighter than day 1.',
    (s) => _lost(s) >= 5,
  ),
  Milestone(
    'kg-7.5',
    Icons.emoji_events_outlined,
    '7.5 kg down',
    'Most people never get this far. You did.',
    (s) => _lost(s) >= 7.5,
  ),
  Milestone(
    'kg-10',
    Icons.workspace_premium_outlined,
    '10 kg down',
    'Double digits.',
    (s) => _lost(s) >= 10,
  ),
  Milestone(
    'up-1',
    Icons.trending_up_rounded,
    '1 kg up',
    'Eating enough, and it shows.',
    (s) => _gained(s) >= 1,
  ),
  Milestone(
    'up-2.5',
    Icons.trending_up_rounded,
    '2.5 kg up',
    'Right on the plan\'s pace.',
    (s) => _gained(s) >= 2.5,
  ),
  Milestone(
    'up-5',
    Icons.emoji_events_outlined,
    '5 kg up',
    'Five kilos on since day 1.',
    (s) => _gained(s) >= 5,
  ),
  for (final (name, _, day) in plan.milestones)
    Milestone(
      'target-$name',
      Icons.flag_outlined,
      '{0} target hit',
      'Your 7-day average reached the {0} goal (day {1}).',
      (s) => _hit(s, name),
      [name, day],
    ),
  Milestone(
    'perfect-1',
    Icons.star_rounded,
    'First perfect day',
    'Every meal, the water and the steps. All of it.',
    (s) => s.perfectDays >= 1,
  ),
  Milestone(
    'perfect-7',
    Icons.stars_rounded,
    '7 perfect days',
    'A week\'s worth of perfect.',
    (s) => s.perfectDays >= 7,
  ),
  Milestone(
    'streak-7',
    Icons.local_fire_department_rounded,
    '7 days in a row',
    'A whole week, and you were here every day.',
    (s) => s.streak >= 7,
  ),
  Milestone(
    'streak-21',
    Icons.local_fire_department_rounded,
    '21 days in a row',
    'Three weeks without missing a day.',
    (s) => s.streak >= 21,
  ),
  Milestone(
    'streak-42',
    Icons.local_fire_department_rounded,
    '42 days in a row',
    'Half of the 12 weeks, and you were here for all of it.',
    (s) => s.streak >= 42,
  ),
  Milestone(
    'fruit-8',
    Icons.eco_rounded,
    'Eight fruits',
    'Eight different ones. Dau is running out of pencils.',
    (s) => s.foundIn(fish: false) >= 8,
  ),
  Milestone(
    'fish-12',
    Icons.set_meal_rounded,
    'Every fish',
    'All twelve, from rui to shutki.',
    (s) => s.foundIn(fish: true) >= 12,
  ),
  Milestone(
    'cut-done',
    Icons.military_tech_outlined,
    '84 days',
    'The 12-week plan, start to finish.',
    (s) => s.lap >= laps && s.legsDone == 4,
  ),
];

/// The medals that fit this person: kg-down for Lose, kg-up for Gain, neither for Keep, and no
/// fish to collect for a vegetarian.
List<Milestone> medalsFor(Store s) => [
  for (final m in medals)
    if (!(m.id.startsWith('kg-') && s.goal != 0) &&
        !(m.id.startsWith('up-') && s.goal != 2) &&
        !(m.id == 'fish-12' && s.eats == 'vegetarian' && !m.earned(s)))
      m,
];

/// The medal closest to being earned, and how far along it is: (medal, have, need). Null once the
/// countable ones are all in. Weight has its own chart, so kilos aren't raced here.
(Milestone, int, int)? nextMedal(Store s) {
  final counts = {
    'perfect-1': (s.perfectDays, 1),
    'perfect-7': (s.perfectDays, 7),
    'streak-7': (s.streak, 7),
    'streak-21': (s.streak, 21),
    'streak-42': (s.streak, 42),
    'fruit-8': (s.foundIn(fish: false), 8),
    'fish-12': (s.foundIn(fish: true), 12),
    'cut-done': (s.lap, laps),
  };
  (Milestone, int, int)? best;
  for (final m in medalsFor(s)) {
    final (have, need) = counts[m.id] ?? (0, 0);
    if (need == 0 || have >= need || s.seenHints.contains('badge:${m.id}')) continue;
    if (best == null || have / need > best.$2 / best.$3) best = (m, have, need);
  }
  return best;
}

/// Show medals for anything newly earned, one after another. Call after a weigh-in or a lap.
Future<void> checkBadges(BuildContext context, Store s) async {
  final fresh = medals
      .where((b) => !s.seenHints.contains('badge:${b.id}') && b.earned(s))
      .toList();
  for (final b in fresh) {
    s.dismissHint('badge:${b.id}');
  }
  // several at once (e.g. a big first weigh-in): show the most impressive, mark the rest earned
  if (fresh.isEmpty || !context.mounted) return;
  final b = fresh.last;
  await showMedal(context, icon: b.icon, title: b.title, sub: b.sub);
}
