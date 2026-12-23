import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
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
String feetInches(int cm) => tr('{0} ft {1}', [cmToInches(cm) ~/ 12, cmToInches(cm) % 12]);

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
        Text(tr('Goal'), style: t.meta()),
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
                    label: tr('{0} weight', [name]),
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
          items: [(true, tr('Man'), null), (false, tr('Woman'), null)],
          value: value.male,
          onChanged: (m) => onChanged(_with(male: m)),
        ),
        const SizedBox(height: 8),
        _Step(
          label: tr('Age'),
          value: '${value.age}',
          onMinus: () => set(_with(age: value.age - 1)),
          onPlus: () => set(_with(age: value.age + 1)),
        ),
        _Step(
          label: tr('Height'),
          value: feetInches(value.heightCm),
          onMinus: () =>
              set(_with(heightCm: inchesToCm(cmToInches(value.heightCm) - 1))),
          onPlus: () =>
              set(_with(heightCm: inchesToCm(cmToInches(value.heightCm) + 1))),
        ),
        const SizedBox(height: 16),
        Text(tr('Day to day'), style: t.meta()),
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
        label: '${i == Icons.add ? tr('More') : tr('Less')} ${label.toLowerCase()}',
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

/// By a date. Bangla has another word for "by" a person, which is what tr('by {0}') is.
String _by(String date) => bn ? '$date-এর মধ্যে' : 'by $date';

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
    final from = s.pushFrom!.compareTo(s.today) > 0 ? tr('From tomorrow, ') : '';
    return RowGroup(
      children: [
        RowLine(
          icon: s.push == 'kcal'
              ? Icons.rice_bowl_outlined
              : Icons.directions_walk_rounded,
          title: s.push == 'kcal'
              ? tr('−{0} kcal a day', [s.kcalCut])
              : tr('+2,000 steps a day'),
          sub: tr('{0}until {1}', [from, niceDate(DateTime.parse(s.pushUntil!))]),
          trailing: TextButton(
            onPressed: () {
              final snap = s.snapshot();
              s.stopPush();
              undoToast(
                context,
                tr('Back to your usual targets'),
                () => s.restore(snap),
              );
            },
            child: Text(tr('Stop')),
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
              label: tr('Protein'),
              value: s.proteinText,
              unit: tr('g'),
              now: tr('{0} g today', [s.protein]),
              frac: s.protein / s.proteinRange.$1,
            ),
            _Goal(
              icon: Icons.water_drop_outlined,
              label: tr('Water'),
              value: litres(s.waterGoal),
              unit: tr('L'),
              now: tr('{0} L today', [litres(s.water)]),
              frac: s.water / s.waterGoal,
            ),
          ),
          const SizedBox(height: 10),
          _pair(
            _Goal(
              icon: Icons.directions_walk_rounded,
              label: tr('Steps'),
              value: s.push == 'steps'
                  ? thousands(s.stepTargetOn(s.today))
                  : '7k → 10k',
              now: tr('{0} today', [thousands(s.stepsToday)]),
              frac: s.stepsToday / s.stepTargetOn(s.today),
            ),
            _Goal(
              icon: Icons.bedtime_outlined,
              label: tr('Sleep'),
              value: '7–8',
              unit: tr('h'),
              now: sleep == null
                  ? tr('Not logged today')
                  : tr('{0} h {1} min last night', [sleep ~/ 60, sleep % 60]),
              frac: (sleep ?? 0) / (7 * 60),
            ),
          ),
          const SizedBox(height: 10),
          _Goal(
            icon: Icons.fitness_center_rounded,
            label: tr('Gym'),
            value: '3–5',
            unit: tr('a week'),
            now: tr('{0} this week', [s.gymThisWeek]),
            frac: s.gymThisWeek / 3,
          ),
          SectionHead(tr('Weight')),
          RowGroup(
            children: [
              for (final (name, range, day) in s.targets)
                RowLine(
                  icon: Icons.flag_outlined,
                  title: tr(name),
                  sub:
                      _by(niceDate(DateTime(start.year, start.month, start.day + day - 1))),
                  value: tr('{0} kg', [range]),
                ),
            ],
          ),
          if (_p == null) ...[
            SectionHead(tr('The original plan')),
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
                          tr('Written for a 109 kg start'),
                          style: t.body(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Cta(
                    label: tr('Personalise'),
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
            SectionHead(tr('About you')),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('{0} · follows your trend, now {1} kg', [s.profile?.paceText ?? tr('about 0.5 kg a week down'), s.planKg.toStringAsFixed(1)]),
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
                  tr('Use the original 1,800 kcal plan'),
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
                  PageHeader(tr('Your targets')),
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
              Text(tr('Calories'), style: t.sec()),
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
                      child: Text(tr('kcal'), style: t.x(17, color: t.ink2)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(tr('{0} eaten today', [thousands(s.kcal)]), style: t.meta()),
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
