import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'activity_anim.dart' show SlideIn;
import 'adaptive.dart' show Segments;
import 'motion.dart' show Odometer;
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';
import 'visuals.dart';
import 'today.dart' show Cta, niceDate, thousands, undoToast;
import 'water_walk.dart' show litres;

// Height is said in feet and inches in Bangladesh; the maths stays in cm. Stepping by an inch
// round-trips exactly (rounding error under half an inch).
int cmToInches(int cm) => (cm / 2.54).round();
int inchesToCm(int inches) => (inches * 2.54).round();
String feetInches(int cm) => '${cmToInches(cm) ~/ 12} ft ${cmToInches(cm) % 12}';

/// A choice chip on the page: light outline, green when picked (the default chip
/// colours are meant for light surfaces and go dark-on-red here).
Widget groundChip(
  BuildContext context,
  String label,
  bool selected,
  VoidCallback onTap,
) {
  final t = Daur.of(context);
  return ChoiceChip(
    label: Text(
      label,
      style: TextStyle(
        color: selected ? t.onAccent : t.ink,
        fontWeight: FontWeight.w600,
      ),
    ),
    selected: selected,
    onSelected: (_) => onTap(),
    selectedColor: t.accent,
    backgroundColor: t.card,
    showCheckmark: false,
    side: BorderSide(color: selected ? t.accent : t.rule, width: 1.5),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    shape: const StadiumBorder(),
  );
}

/// Sex, age, height, activity: what a personal plan is computed from (plan.dart, Profile).
class ProfileFields extends StatelessWidget {
  const ProfileFields({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final Profile value;
  final ValueChanged<Profile> onChanged;

  Profile _with({
    bool? male,
    int? age,
    int? heightCm,
    int? activity,
    int? goal,
  }) => value.copyWith(
    male: male,
    age: (age ?? value.age).clamp(14, 90),
    heightCm: (heightCm ?? value.heightCm).clamp(120, 220),
    activity: activity,
    goal: goal,
  );

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    void set(Profile p) {
      HapticFeedback.selectionClick();
      onChanged(p);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // the goal first: everything else (kcal, protein, month targets, medals) follows it
        Text('Goal', style: t.meta()),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, name) in Profile.goalNames.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _Pick(
                    icon: const [
                      Icons.trending_down_rounded,
                      Icons.trending_flat_rounded,
                      Icons.trending_up_rounded,
                    ][i],
                    label: '$name weight',
                    on: value.goal == i,
                    tall: true,
                    onTap: () => set(_with(goal: i)),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Segments<bool>(
          items: const [(true, 'Man', null), (false, 'Woman', null)],
          value: value.male,
          onChanged: (m) => onChanged(_with(male: m)),
        ),
        const SizedBox(height: 8),
        _Step(
          label: 'Age',
          value: '${value.age}',
          onMinus: () => set(_with(age: value.age - 1)),
          onPlus: () => set(_with(age: value.age + 1)),
        ),
        _Step(
          label: 'Height',
          value: feetInches(value.heightCm),
          onMinus: () =>
              set(_with(heightCm: inchesToCm(cmToInches(value.heightCm) - 1))),
          onPlus: () =>
              set(_with(heightCm: inchesToCm(cmToInches(value.heightCm) + 1))),
        ),
        const SizedBox(height: 16),
        Text('Day to day', style: t.meta()),
        for (final (i, name) in Profile.activityNames.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _Pick(
              icon: const [
                Icons.chair_alt_outlined,
                Icons.directions_walk_rounded,
                Icons.construction_rounded,
              ][i],
              label: name,
              on: value.activity == i,
              onTap: () => set(_with(activity: i)),
            ),
          ),
      ],
    );
  }
}

/// One choice as a tile: soft green with a green edge when picked. [tall] stacks the icon on the
/// label (three across), otherwise they share a line with a tick at the end.
class _Pick extends StatelessWidget {
  const _Pick({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
    this.tall = false,
  });
  final IconData icon;
  final String label;
  final bool on, tall;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final fg = on ? t.accent : t.ink2;
    final name = Text(
      label,
      textAlign: tall ? TextAlign.center : TextAlign.start,
      style: t.body(color: on ? t.accent : t.ink).copyWith(fontSize: 15),
    );
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      child: Press(
        child: Material(
          color: on ? t.accentSoft : t.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Daur.rInner),
            side: BorderSide(color: on ? t.accent : t.rule, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: tall
                  ? const EdgeInsets.symmetric(horizontal: 6, vertical: 12)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: tall
                  ? Column(
                      children: [
                        Icon(icon, size: 24, color: fg),
                        const SizedBox(height: 6),
                        name,
                      ],
                    )
                  : Row(
                      children: [
                        Icon(icon, size: 24, color: fg),
                        const SizedBox(width: 12),
                        Expanded(child: name),
                        Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: on ? t.accent : Colors.transparent,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A number whose digits roll, read out as one word. Its box is cut to the font size, so the
/// phone's text scale is left out (it is big already).
Widget _roll(String text, TextStyle style) => Semantics(
  label: text,
  excludeSemantics: true,
  child: MediaQuery.withNoTextScaling(
    child: Odometer(text: text, style: style),
  ),
);

class _Step extends StatelessWidget {
  const _Step({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });
  final String label, value;
  final VoidCallback onMinus, onPlus;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    Widget b(IconData i, VoidCallback f) => GestureDetector(
      excludeFromSemantics: true, // the button inside says what it does
      onLongPress: () {
        for (var k = 0; k < 5; k++) {
          f();
        }
      },
      child: RoundAction(
        label: '${i == Icons.add ? 'More' : 'Less'} ${label.toLowerCase()}',
        onTap: f,
        icon: i,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: t.body(weight: FontWeight.w400)),
          ),
          b(Icons.remove, onMinus),
          SizedBox(
            width: 88,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _roll(value, t.x(22)),
            ),
          ),
          b(Icons.add, onPlus),
        ],
      ),
    );
  }
}

/// Plan → Daily targets: what the day aims for with how far today has got, the month targets,
/// and the body details behind it all.
class TargetsScreen extends StatefulWidget {
  const TargetsScreen({super.key, required this.store});
  final Store store;
  @override
  State<TargetsScreen> createState() => _TargetsScreenState();
}

class _TargetsScreenState extends State<TargetsScreen> {
  late Profile? _p = widget.store.profile;

  /// The two-week push from the "Two weeks flat" card, with a way out.
  Widget _pushRow(Store s) {
    final from = s.pushFrom!.compareTo(s.today) > 0 ? 'From tomorrow, ' : '';
    return RowGroup(
      children: [
        RowLine(
          icon: s.push == 'kcal'
              ? Icons.rice_bowl_outlined
              : Icons.directions_walk_rounded,
          title: s.push == 'kcal'
              ? '−${s.kcalCut} kcal a day'
              : '+2,000 steps a day',
          sub: '${from}until ${niceDate(DateTime.parse(s.pushUntil!))}',
          trailing: TextButton(
            onPressed: () {
              final snap = s.snapshot();
              s.stopPush();
              undoToast(
                context,
                'Back to your usual targets',
                () => s.restore(snap),
              );
            },
            child: const Text('Stop'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final s = widget.store;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final sleep = s.sleepMin;
        final start = DateTime.parse(s.startDay);
        final parts = <Widget>[
          _kcal(t, s),
          if (s.push != null) ...[const SizedBox(height: 10), _pushRow(s)],
          const SizedBox(height: 10),
          _pair(
            _Goal(
              icon: Icons.egg_alt_outlined,
              label: 'Protein',
              value: s.proteinText,
              unit: 'g',
              now: '${s.protein} g today',
              frac: s.protein / s.proteinRange.$1,
            ),
            _Goal(
              icon: Icons.water_drop_outlined,
              label: 'Water',
              value: litres(s.waterGoal),
              unit: 'L',
              now: '${litres(s.water)} L today',
              frac: s.water / s.waterGoal,
            ),
          ),
          const SizedBox(height: 10),
          _pair(
            _Goal(
              icon: Icons.directions_walk_rounded,
              label: 'Steps',
              value: s.push == 'steps'
                  ? thousands(s.stepTargetOn(s.today))
                  : '7k → 10k',
              now: '${thousands(s.stepsToday)} today',
              frac: s.stepsToday / s.stepTargetOn(s.today),
            ),
            _Goal(
              icon: Icons.bedtime_outlined,
              label: 'Sleep',
              value: '7–8',
              unit: 'h',
              now: sleep == null
                  ? 'Not logged today'
                  : '${sleep ~/ 60} h ${sleep % 60} min last night',
              frac: (sleep ?? 0) / (7 * 60),
            ),
          ),
          const SizedBox(height: 10),
          _Goal(
            icon: Icons.fitness_center_rounded,
            label: 'Gym',
            value: '3–5',
            unit: 'a week',
            now: '${s.gymThisWeek} this week',
            frac: s.gymThisWeek / 3,
          ),
          const SectionHead('Weight'),
          RowGroup(
            children: [
              for (final (name, range, day) in s.targets)
                RowLine(
                  icon: Icons.flag_outlined,
                  title: name,
                  sub:
                      'by ${niceDate(DateTime(start.year, start.month, start.day + day - 1))}',
                  value: '$range kg',
                ),
            ],
          ),
          if (_p == null) ...[
            const SectionHead('The original plan'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const IconDisc(Icons.person_outline_rounded),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Written for a 109 kg start',
                          style: t.body(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Cta(
                    label: 'Personalise',
                    onTap: () {
                      const p = Profile(male: true, age: 30, heightCm: 170);
                      setState(() => _p = p);
                      s.setProfile(p);
                    },
                  ),
                ],
              ),
            ),
          ] else ...[
            const SectionHead('About you'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.profile?.paceText ?? 'about 0.5 kg a week down'} · follows your trend, now ${s.planKg.toStringAsFixed(1)} kg',
                    style: t.sec(),
                  ),
                  const SizedBox(height: 16),
                  ProfileFields(
                    value: _p!,
                    onChanged: (p) {
                      setState(() => _p = p);
                      s.setProfile(p);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () {
                  setState(() => _p = null);
                  s.setProfile(null);
                },
                child: Text(
                  'Use the original 1,800 kcal plan',
                  style: t.sec(t.ink).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ];
        return Scaffold(
          body: SafeArea(
            // a Column, not a lazy list: cards that scrolled away don't slide in again
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeader('Your targets'),
                  const SizedBox(height: 12),
                  for (final (i, w) in parts.indexed)
                    SlideIn(i: i ~/ 2, after: Duration.zero, child: w),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _pair(Widget a, Widget b) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    ),
  );

  /// The one that matters most: the day's calories, rolling when a detail below changes them.
  Widget _kcal(Daur t, Store s) => Panel(
    padding: const EdgeInsets.all(18),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Calories', style: t.sec()),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _roll(
                      thousands(s.kcalGoal),
                      t.x(44, weight: FontWeight.w800),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text('kcal', style: t.x(17, color: t.ink2)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text('${thousands(s.kcal)} eaten today', style: t.meta()),
            ],
          ),
        ),
        const SizedBox(width: 12),
        ExcludeSemantics(
          child: Ring(
            frac: s.kcal / s.kcalGoal,
            size: 84,
            stroke: 9,
            over: true,
            child: Icon(
              Icons.local_fire_department_rounded,
              size: 30,
              color: t.accent,
            ),
          ),
        ),
      ],
    ),
  );
}

/// One goal on a card: its icon inside a ring of how far today has got, the target big, today
/// under it.
class _Goal extends StatelessWidget {
  const _Goal({
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    required this.now,
    required this.frac,
  });
  final IconData icon;
  final String label, value, now;
  final String? unit;
  final double frac;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Ring(
                  frac: frac.clamp(0, 1).toDouble(),
                  size: 44,
                  stroke: 4.5,
                  child: Icon(icon, size: 20, color: t.accent),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: t.sec(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(value, style: t.x(26)),
                if (unit != null) ...[
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(unit!, style: t.x(15, color: t.ink2)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(now, style: t.meta()),
        ],
      ),
    );
  }
}
