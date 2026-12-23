import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'activity_anim.dart' show SlideIn;
import 'dau.dart';
import 'motion.dart';
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, thousands, undoToast;
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show RingHero, Tiles;
import 'workout.dart' show TreadmillScreen;

/// Ways to burn it, with their MET (Compendium of Physical Activities). Time is worked out at the
/// user's weight, counting only what's above resting (resting is already in the body's burn).
/// The first two count themselves (steps, the treadmill's clock); the rest are logged with [logMove].
const burnWays = <(IconData, String, String, double)>[
  (Icons.directions_walk_rounded, 'Brisk walk', '5.6 km/h', 4.3),
  (
    Icons.directions_run_rounded,
    'Treadmill, uphill',
    '5 km/h · 6% incline',
    6.0,
  ),
  (Icons.pedal_bike_rounded, 'Cycling', 'stationary, steady', 6.8),
  (Icons.stairs_rounded, 'Stairs', 'up and down, brisk', 8.8),
  (Icons.sports_tennis_rounded, 'Badminton', 'a friendly game', 5.5),
  (Icons.pool_rounded, 'Swimming', 'easy laps', 6.0),
];

/// Easy ways to add calories for a Gain goal: everyday foods, kcal each.
List<(IconData, String, int)> get fuelFoods => [
  (Icons.local_drink_outlined, tr('Banana + a glass of milk'), 250),
  (Icons.breakfast_dining_outlined, tr('Peanut butter on 2 bread slices'), 300),
  (Icons.egg_alt_outlined, tr('2 boiled eggs'), 155),
  (Icons.rice_bowl_outlined, tr('One more cup of rice'), 200),
  (Icons.spa_outlined, tr('6 dates (khejur)'), 140),
  (Icons.icecream_outlined, tr('Mishti doi, a cup'), 150),
  (Icons.grain_outlined, tr('A handful of nuts (badam)'), 170),
];

String hoursMinutes(int min) => min < 60
    ? tr('{0}m', [min])
    : tr('{0}h {1}m', [min ~/ 60, (min % 60).toString().padLeft(2, '0')]);

/// Steps a brisk walk of [min] minutes takes.
int walkSteps(int min) => (min / 60 * 5.6 * 1350).round();

typedef BurnWay = (IconData, String, String, double);
List<BurnWay> get _byHand => burnWays.sublist(2);

/// Does what [way] takes: the walk ([onWalk]), the treadmill, or asking how long it went on.
void startWay(
  BuildContext context,
  Store s,
  BurnWay way, {
  required VoidCallback onWalk,
}) => switch (burnWays.indexOf(way)) {
  0 => onWalk(),
  1 => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => TreadmillScreen(store: s)),
  ),
  _ => logMove(context, s, way: way),
};

/// Logs cycling, stairs, badminton or swimming, with Undo. Starts on [way] and the time it takes to
/// burn what today still asks.
Future<void> logMove(BuildContext context, Store s, {BurnWay? way}) async {
  final m = await showModalBottomSheet<Move>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Daur.of(context).ground,
    builder: (_) => _MoveSheet(store: s, way: way ?? _byHand.first),
  );
  if (m == null || !context.mounted) return;
  final snap = s.snapshot();
  s.addMove(m);
  HapticFeedback.mediumImpact();
  undoToast(
    context,
    tr('{0}, {1} min: {2} kcal burned', [tr(m.name), m.minutes, thousands(m.kcal)]),
    () => s.restore(snap),
  );
}

class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.store, required this.way});
  final Store store;
  final BurnWay way;
  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  static const _min = 5, _max = 120, _step = 5;
  late BurnWay _way = widget.way;
  late int _m = _suggested;

  /// What covers the day's ask, in fives; half an hour when nothing is asked.
  int get _suggested {
    final s = widget.store;
    if (s.burnAsk == 0) return 30;
    return ((s.minutesFor(s.burnAsk, _way.$4) / _step).ceil() * _step).clamp(
      _min,
      _max,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = widget.store;
    final kcal = s.kcalFor(_m, _way.$4), ask = s.burnAsk;
    final covers = ask > 0 && kcal >= ask;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tr('How long did you go?'), style: t.title()),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: Duration(milliseconds: reduceMotion(context) ? 0 : 260),
            child: Dau(
              key: ValueKey(covers),
              mood: covers ? DauMood.cheer : DauMood.sprint,
              size: 120,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final w in _byHand)
                ChoiceChip(
                  selected: w.$2 == _way.$2,
                  showCheckmark: false,
                  avatar: Icon(
                    w.$1,
                    size: 18,
                    color: w.$2 == _way.$2 ? t.onAccent : t.accent,
                  ),
                  label: Text(
                    w.$2,
                    style: t.body(
                      color: w.$2 == _way.$2 ? t.onAccent : t.ink,
                      weight: FontWeight.w600,
                    ),
                  ),
                  selectedColor: t.accent,
                  backgroundColor: t.card,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _way = w);
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Odometer(
              text: tr('{0} min', [_m]),
              style: t.x(52, weight: FontWeight.w800),
            ),
          ),
          Text(
            !covers
                ? tr('≈ {0} kcal', [kcal])
                : s.burnLeft > ask
                ? tr('≈ {0} kcal · enough for today', [kcal])
                : tr('≈ {0} kcal · back on plan', [kcal]),
            style: t.body(color: covers ? t.accent : t.ink2),
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 22,
              activeTrackColor: t.accent,
              inactiveTrackColor: t.faint,
              thumbColor: t.ink,
              overlayColor: t.accent.withValues(alpha: .14),
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 19,
                elevation: 3,
              ),
              activeTickMarkColor: Colors.transparent,
              inactiveTickMarkColor: Colors.transparent,
            ),
            child: Slider(
              value: _m.toDouble(),
              min: _min.toDouble(),
              max: _max.toDouble(),
              divisions: (_max - _min) ~/ _step,
              semanticFormatterCallback: (v) => tr('{0} minutes', [v.round()]),
              onChanged: (v) {
                if (v.round() == _m) return;
                HapticFeedback.selectionClick();
                setState(() => _m = v.round());
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(tr('5 min'), style: t.meta()),
                Text(tr('2 h'), style: t.meta()),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Cta(
            label: tr('Save'),
            onTap: () => Navigator.pop(context, Move(_way.$2, _m, kcal)),
          ),
        ],
      ),
    );
  }
}

/// Today → Food (and Today when over): eaten against burned today, what's left to burn to stay
/// on plan, and how long each way of burning it takes at this weight.
class BurnScreen extends StatelessWidget {
  const BurnScreen({super.key, required this.store, required this.onWalk});
  final Store store;
  final VoidCallback onWalk; // opens the walk, with the phone's steps

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.gaining) return _Fuel(store: store);
        final s = store, left = s.burnLeft, m = s.moved, moved = s.movedKcal;
        final ahead = [
          for (final m in meals)
            if (!s.done.containsKey(m.id) &&
                !s.skipped.contains(m.id) &&
                !s.fasted(m))
              m,
        ];
        final aheadKcal = ahead.fold(0, (a, m) => a + s.mealKcal(m));
        final tonight =
            s.bodyBurn + moved - (s.kcal > s.kcalGoal ? s.kcal : s.kcalGoal);
        final over = left > 0;
        // over the target: time to burn what's left; on plan: what 30 more minutes would add
        final goal = over ? (s.burnAsk > 0 ? s.burnAsk : left) : null;
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Burn'), sub: tr('Today · eaten against burned')),
                const SizedBox(height: 16),
                // over: what's left to burn. On plan: today's plan left, and the deficit it's heading for
                // (counting the whole day's burn against breakfast alone would flatter the morning)
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: RingHero(
                    frac: over ? moved / (moved + left) : s.kcal / s.kcalGoal,
                    big: over ? thousands(left) : tr('On plan'),
                    small: over
                        ? tr('kcal left to burn')
                        : tr('{0} kcal of the plan left', [thousands((s.kcalGoal - s.kcal).clamp(0, 1 << 30))]),
                    pill: over
                        ? tr('{0} burned so far', [thousands(moved)])
                        : tr('≈ {0} kcal deficit by tonight', [thousands(tonight)]),
                    done: false,
                    label: over
                        ? tr('{0} kilocalories left to burn', [left])
                        : tr('On plan, heading for a {0} kilocalorie deficit', [tonight]),
                  ),
                ),
                const SizedBox(height: 10),
                Tiles([
                  (Icons.restaurant_rounded, thousands(s.kcal), tr('eaten')),
                  (
                    Icons.accessibility_new_rounded,
                    thousands(s.bodyBurn),
                    tr('body burns'),
                  ),
                  (
                    Icons.local_fire_department_rounded,
                    thousands(moved),
                    tr('moved'),
                  ),
                ]),
                const SizedBox(height: 10),
                // what the "moved" number is made of, each against the largest
                SlideIn(
                  i: 0,
                  child: Panel(
                    child: Column(
                      children: [
                        for (final (i, (icon, name, kcal)) in [
                          (Icons.directions_walk_rounded, tr('Steps'), m.walk),
                          (
                            Icons.directions_run_rounded,
                            tr('Treadmill'),
                            m.treadmill,
                          ),
                          (Icons.fitness_center_rounded, tr('Gym'), m.gym),
                          if (m.other > 0)
                            (Icons.sports_tennis_rounded, tr('Other'), m.other),
                        ].indexed) ...[
                          if (i > 0) const SizedBox(height: 14),
                          Row(
                            children: [
                              Icon(
                                icon,
                                size: 20,
                                color: kcal > 0 ? t.accent : t.ink2,
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 78,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(name, style: t.sec(t.ink)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Meter(
                                  frac: moved == 0 ? 0 : kcal / moved,
                                  delay: Duration(milliseconds: 200 + 90 * i),
                                ),
                              ),
                              const SizedBox(width: 12),
                              ConstrainedBox(
                                constraints: const BoxConstraints(minWidth: 40),
                                child: Text(
                                  thousands(kcal),
                                  style: t.x(15),
                                  textAlign: TextAlign.end,
                                ),
                              ),
                            ],
                          ),
                        ],
                        for (final (i, x) in s.moves.indexed)
                          Padding(
                            padding: const EdgeInsets.only(left: 30),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tr('{0} · {1} min', [tr(x.name), x.minutes]),
                                    style: t.sec(),
                                  ),
                                ),
                                Text('${x.kcal}', style: t.sec()),
                                IconButton(
                                  tooltip: tr('Remove {0}', [tr(x.name)]),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 20,
                                    color: t.ink2,
                                  ),
                                  onPressed: () {
                                    final snap = s.snapshot();
                                    s.removeMove(i);
                                    undoToast(
                                      context,
                                      tr('{0} removed', [tr(x.name)]),
                                      () => s.restore(snap),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        // meals still to come add to the day; a smaller plate is the other way
                        if (ahead.isNotEmpty) ...[
                          const Divider(height: 29),
                          Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 20,
                                color: t.ink2,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tr('Still to come: {0}', [ahead.map((m) => tr(m.name).toLowerCase()).join(', ')]),
                                  style: t.sec(),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text('+${thousands(aheadKcal)}', style: t.x(15)),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                SectionHead(
                  !over
                      ? tr('Get a head start')
                      : left > goal!
                      ? tr('Burn {0} today with', [thousands(goal)])
                      : tr('Burn it with'),
                  side: over ? tr('any one of these') : tr('30 more minutes'),
                ),
                SlideIn(
                  i: 1,
                  child: RowGroup(
                    children: [
                      for (final way in burnWays)
                        if (way case (
                          final icon,
                          final name,
                          final how,
                          final met,
                        ))
                          RowLine(
                            onTap: () =>
                                startWay(context, s, way, onWalk: onWalk),
                            icon: icon,
                            title: tr(name),
                            // a walk is easiest to picture in steps
                            sub: name == 'Brisk walk' && goal != null
                                ? tr('≈ {0} steps · {1}', [thousands(walkSteps(s.minutesFor(goal, met))), tr(how)])
                                : tr(how),
                            value: goal != null
                                ? hoursMinutes(s.minutesFor(goal, met))
                                : tr('{0} kcal', [((met - 1) * s.bodyKg / 2).round()]),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (over && left > goal!)
                  Tip(
                    Icons.calendar_view_week_rounded,
                    tr('Don\'t chase all of it today: one big day fades over a week'),
                  ),
                Tip(
                  Icons.restaurant_menu_rounded,
                  tr('Still eat your planned meals tomorrow'),
                ),
                Tip(
                  Icons.directions_walk_rounded,
                  tr('Your first 3,000 steps are already in “body burns”'),
                ),
                Tip(
                  Icons.info_outline_rounded,
                  tr('Estimates at your weight · give or take 20%'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Burn for a Gain goal: what's still to eat today (exercise adds to it), and easy foods to get there.
class _Fuel extends StatelessWidget {
  const _Fuel({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final s = store,
        left = s.eatLeft,
        moved = s.movedKcal,
        need = s.kcalGoal + moved;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            PageHeader(tr('Fuel'), sub: tr('Gaining · eat enough to grow')),
            const SizedBox(height: 16),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: RingHero(
                frac: s.kcal / need,
                big: left > 0 ? thousands(left) : tr('Done'),
                small: left > 0 ? tr('kcal still to eat') : tr('today\'s target eaten'),
                pill: moved > 0
                    ? tr('+{0} for what you moved', [thousands(moved)])
                    : tr('{0} g protein so far', [s.protein]),
                done: left == 0,
                label: left > 0
                    ? tr('{0} kilocalories still to eat', [left])
                    : tr('Target eaten'),
              ),
            ),
            const SizedBox(height: 10),
            Tiles([
              (Icons.restaurant_rounded, thousands(s.kcal), tr('eaten')),
              (Icons.flag_outlined, thousands(s.kcalGoal), tr('target')),
              (Icons.local_fire_department_rounded, thousands(moved), tr('moved')),
            ]),
            SectionHead(
              left > 0 ? tr('Add it with') : tr('For tomorrow'),
              side: tr('easy, between meals'),
            ),
            SlideIn(
              i: 1,
              child: RowGroup(
                children: [
                  for (final (icon, name, kcal) in fuelFoods)
                    RowLine(icon: icon, title: name, value: '+$kcal'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Tip(
              Icons.fitness_center_rounded,
              tr('Train 3–5 times a week so the gain is muscle'),
            ),
            Tip(Icons.egg_alt_outlined, tr('Protein at every meal')),
          ],
        ),
      ),
    );
  }
}
