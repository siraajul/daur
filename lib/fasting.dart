import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'plan.dart';
import 'ramadan.dart';
import 'store.dart';
import 'targets.dart' show groundChip;
import 'theme.dart';
import 'ui.dart';
import 'today.dart' show thousands, Cta, undoToast;
import 'visuals.dart';
import 'water_walk.dart' show WeekBars;

String _hh(int h) => '${(h % 24).toString().padLeft(2, '0')}:00';
String _dur(Duration d) =>
    tr('{0}h {1}m', [d.inHours, (d.inMinutes % 60).toString().padLeft(2, '0')]);

/// The stages of a fast in plain words, from the hour each starts. A rough guide: bodies vary,
/// and no app can measure this; it's there to make the hours feel like they are going somewhere.
List<(int, String, IconData)> get fastStages => [
  (0, tr('Digesting'), Icons.restaurant_rounded),
  (4, tr('Sugar dropping'), Icons.trending_down_rounded),
  (8, tr('Switching to fat'), Icons.sync_rounded),
  (12, tr('Burning fat'), Icons.local_fire_department_rounded),
  (16, tr('Deep fast'), Icons.auto_awesome_rounded),
];

int stageAt(Duration d) =>
    fastStages.lastIndexWhere((st) => d.inMinutes >= st.$1 * 60);

/// Where the fast stands now: the one started by hand if there is one, else the plan's schedule
/// (fasting outside the eating window, eating inside it).
({bool eating, Duration elapsed, Duration left, double frac}) fastNow(
  Store s,
  DateTime now,
) {
  if (s.ramadan) return _ramadanNow(now);
  if (s.fastFrom != null) {
    final total = Duration(hours: s.fastGoal),
        e = now.difference(s.fastFrom!),
        l = total - e;
    return (
      eating: false,
      elapsed: e,
      left: l.isNegative ? Duration.zero : l,
      frac: e.inSeconds / total.inSeconds,
    );
  }
  final start = DateTime(now.year, now.month, now.day, s.eatStart);
  final end = DateTime(now.year, now.month, now.day, s.eatEnd);
  if (!now.isBefore(start) && now.isBefore(end)) {
    final total = end.difference(start);
    return (
      eating: true,
      elapsed: now.difference(start),
      left: end.difference(now),
      frac: now.difference(start).inSeconds / total.inSeconds,
    );
  }
  // the fast runs from the window's close to its next open
  final fastStart = now.isBefore(start)
      ? end.subtract(const Duration(days: 1))
      : end;
  final fastEnd = now.isBefore(start)
      ? start
      : start.add(const Duration(days: 1));
  final total = fastEnd.difference(fastStart);
  return (
    eating: false,
    elapsed: now.difference(fastStart),
    left: fastEnd.difference(now),
    frac: now.difference(fastStart).inSeconds / total.inSeconds,
  );
}

/// Ramadan: fasting from the end of sehri to iftar, eating from iftar to the next sehri.
({bool eating, Duration elapsed, Duration left, double frac}) _ramadanNow(
  DateTime now,
) {
  final today = ramadanTimes(now);
  final (from, to, eating) = now.isBefore(today.sehri)
      ? (
          ramadanTimes(now.subtract(const Duration(days: 1))).iftar,
          today.sehri,
          true,
        )
      : now.isBefore(today.iftar)
      ? (today.sehri, today.iftar, false)
      : (
          today.iftar,
          ramadanTimes(now.add(const Duration(days: 1))).sehri,
          true,
        );
  return (
    eating: eating,
    elapsed: now.difference(from),
    left: to.difference(now),
    frac: now.difference(from).inSeconds / to.difference(from).inSeconds,
  );
}

/// One row on Today while fasting is on: the fast's progress and stage, or the eating window's.
class FastBar extends StatelessWidget {
  const FastBar({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final s = store;
    final now = DateTime.now(), f = fastNow(s, now);
    final times = ramadanTimes(now);
    final next = f.eating && now.isAfter(times.iftar)
        ? ramadanTimes(now.add(const Duration(days: 1)))
        : times;
    final (String title, String side) = !s.ramadan
        ? (
            f.eating
                ? tr('{0} left to eat', [_dur(f.left)])
                : tr('Fasting {0} · {1}', [_dur(f.elapsed), fastStages[stageAt(f.elapsed)].$2]),
            f.eating
                ? tr('closes {0}', [_hh(s.eatEnd)])
                : s.fastFrom == null
                ? tr('eat at {0}', [_hh(s.eatStart)])
                : f.left == Duration.zero
                ? tr('goal done')
                : tr('{0} left', [_dur(f.left)]),
          )
        : !s.fastingToday
        ? (tr('Not fasting today'), tr('iftar {0}', [hhmm(times.iftar)]))
        : f.eating
        ? (tr('Sehri ends in {0}', [_dur(f.left)]), hhmm(next.sehri))
        : (tr('Iftar in {0}', [_dur(f.left)]), hhmm(times.iftar));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => FastingScreen(store: s)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  s.ramadan
                      ? Icons.nightlight_round
                      : f.eating
                      ? Icons.restaurant_rounded
                      : fastStages[stageAt(f.elapsed)].$3,
                  size: 18,
                  color: t.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(title, style: t.body()),
                  ),
                ),
                const SizedBox(width: 8),
                RowEnd(child: Text(side, style: t.sec())),
              ],
            ),
            const SizedBox(height: 10),
            Meter(frac: f.frac.clamp(0, 1).toDouble()),
          ],
        ),
      ),
    );
  }
}

/// Plan → Fasting. Off: the three plans as cards. On: the fast as a live ring through its stages,
/// Start / End to log real fasts, the eating window, and the last 7 days.
class FastingScreen extends StatefulWidget {
  const FastingScreen({super.key, required this.store});
  final Store store;

  static const plans = ['14:10', '16:8', '18:6'];

  @override
  State<FastingScreen> createState() => _FastingScreenState();
}

class _FastingScreenState extends State<FastingScreen> {
  late final Timer _tick;
  int? _stage; // to buzz once when a new stage starts while watching

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  void _end(BuildContext context) {
    final s = widget.store, snap = s.snapshot();
    final d = s.endFast()!;
    d.inMinutes >= s.fastGoal * 60
        ? HapticFeedback.heavyImpact()
        : HapticFeedback.mediumImpact();
    undoToast(
      context,
      d.inMinutes < 30
          ? tr('Fast ended · too short to keep')
          : tr('Fast saved · {0}', [_dur(d)]),
      () {
        s.restore(snap);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final s = widget.store;
        final on = s.fastPlan != null;
        final live = on || s.fastFrom != null || s.ramadan;
        final f = fastNow(s, DateTime.now());
        final times = ramadanTimes(DateTime.now());
        final stage = f.eating ? null : stageAt(f.elapsed);
        if (_stage != null && stage != null && stage > _stage!)
          HapticFeedback.mediumImpact();
        _stage = stage;
        final day = meals.fold(
          0,
          (a, m) => a + s.mealKcal(m) * (s.fasted(m) ? 0 : 1),
        );
        final days = s.lastDays(7);
        final streak = s.fastStreak;
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      PageHeader(
                        tr('Fasting'),
                        sub: s.ramadan
                            ? tr('Sehri ends {0} · iftar {1}', [hhmm(times.sehri), hhmm(times.iftar)])
                            : on
                            ? tr('Eat {0}–{1} · fast {2}h', [_hh(s.eatStart), _hh(s.eatEnd), s.fastHours])
                            : tr('Eat inside a window, fast the rest'),
                      ),
                      const SizedBox(height: 12),
                      Panel(
                        padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                        child: SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(Icons.nightlight_round, color: t.ink),
                          title: Text(tr('Ramadan'), style: t.body()),
                          subtitle: Text(
                            tr('Sehri and iftar times, meals around the fast'),
                            style: t.meta(),
                          ),
                          value: s.ramadan,
                          onChanged: (v) async {
                            HapticFeedback.selectionClick();
                            s.setRamadan(v);
                            // the first time: a place from the phone's time zone, changeable below
                            if (v && s.ramadanPlace == null) {
                              var zone = '';
                              try {
                                zone =
                                    (await FlutterTimezone.getLocalTimezone())
                                        .identifier;
                              } catch (_) {}
                              s.setRamadanPlace(placeForZone(zone));
                            }
                          },
                        ),
                      ),
                      if (s.ramadanMissed.isNotEmpty) _MakeUp(store: s),
                      const SizedBox(height: 12),
                      if (!live) ...[
                        for (final (p, eat, how) in [
                          ('14:10', 10, tr('Easy start')),
                          ('16:8', 8, tr('The usual one')),
                          ('18:6', 6, tr('Hard')),
                        ])
                          _PlanCard(
                            plan: p,
                            eat: eat,
                            how: how,
                            onTap: () => s.setFast(p),
                          ),
                        const SizedBox(height: 8),
                        Tip(
                          Icons.restaurant_rounded,
                          tr('Same food for the day, eaten in fewer hours'),
                        ),
                      ] else ...[
                        if (on)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              groundChip(
                                context,
                                tr('Off'),
                                false,
                                () => s.setFast(null),
                              ),
                              for (final p in FastingScreen.plans)
                                groundChip(
                                  context,
                                  p,
                                  s.fastPlan == p,
                                  () => s.setFast(p),
                                ),
                            ],
                          ),
                        const SizedBox(height: 10),
                        Panel(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 18),
                          child: Column(
                            children: [
                              _StageRing(
                                f: f,
                                goal: s.fastGoal,
                                byHand: s.fastFrom != null,
                                ramadan: s.ramadan,
                              ),
                              if (!f.eating) ...[
                                const SizedBox(height: 10),
                                _StageLine(
                                  elapsed: f.elapsed,
                                  goal: s.fastGoal,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (s.ramadan) ...[
                          const SizedBox(height: 10),
                          Panel(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        tr('Fasts kept'),
                                        style: t.body(),
                                      ),
                                    ),
                                    Text('${s.ramadanKept}', style: t.x(22)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    Icons.place_outlined,
                                    color: t.ink,
                                  ),
                                  title: Text(tr('Times for'), style: t.body()),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        tr(s.ramadanPlace ?? 'Dhaka'),
                                        style: t.x(15),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: t.ink2,
                                      ),
                                    ],
                                  ),
                                  onTap: () async {
                                    final p =
                                        await showModalBottomSheet<String>(
                                          context: context,
                                          isScrollControlled: true,
                                          builder: (_) => _PlacePicker(
                                            current: s.ramadanPlace ?? 'Dhaka',
                                          ),
                                        );
                                    if (p != null) s.setRamadanPlace(p);
                                  },
                                ),
                                SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    tr('Not fasting today'),
                                    style: t.body(),
                                  ),
                                  subtitle: Text(
                                    tr('Ill, travelling or on your period · it goes on the make-up list'),
                                    style: t.meta(),
                                  ),
                                  value: !s.fastingToday,
                                  onChanged: (v) {
                                    HapticFeedback.selectionClick();
                                    s.missFastToday(v);
                                  },
                                ),
                                const SizedBox(height: 8),
                                for (final m in meals)
                                  Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border(
                                        top: BorderSide(
                                          color: t.rule,
                                          width: .5,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          mealIcon(m.id),
                                          size: 20,
                                          color: t.ink,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(tr(m.name), style: t.body()),
                                        ),
                                        Text(m.window, style: t.sec(t.ink)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Tip(
                            Icons.water_drop_outlined,
                            tr('Drink your water between iftar and sehri, a glass an hour'),
                          ),
                          Tip(
                            Icons.directions_walk_rounded,
                            tr('Walk after iftar, not before it'),
                          ),
                        ],
                        if (on) ...[
                          const SizedBox(height: 10),
                          Panel(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        tr('Eat from'),
                                        style: t.body(weight: FontWeight.w400),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: tr('Earlier'),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        s.setFast(
                                          s.fastPlan,
                                          start: s.eatStart - 1,
                                        );
                                      },
                                      icon: Icon(
                                        Icons.remove_rounded,
                                        color: t.accent,
                                      ),
                                    ),
                                    Text(
                                      '${_hh(s.eatStart)}–${_hh(s.eatEnd)}',
                                      style: t.x(18),
                                    ),
                                    IconButton(
                                      tooltip: tr('Later'),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        s.setFast(
                                          s.fastPlan,
                                          start: s.eatStart + 1,
                                        );
                                      },
                                      icon: Icon(
                                        Icons.add_rounded,
                                        color: t.accent,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                for (final m in meals)
                                  Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border(
                                        top: BorderSide(
                                          color: t.rule,
                                          width: .5,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          mealIcon(m.id),
                                          size: 20,
                                          color: s.fasted(m) ? t.ink2 : t.ink,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            tr(m.name),
                                            style: t.body(
                                              color: s.fasted(m)
                                                  ? t.ink2
                                                  : t.ink,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          s.fasted(m)
                                              ? tr('fasting')
                                              : tr('{0} kcal', [thousands(s.mealKcal(m))]),
                                          style: s.fasted(m)
                                              ? t.sec()
                                              : t.x(15),
                                        ),
                                      ],
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.only(top: 10),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      top: BorderSide(color: t.rule, width: .5),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr('Your day'),
                                          style: t.body(),
                                        ),
                                      ),
                                      Text(
                                        tr('{0} kcal', [thousands(day)]),
                                        style: t.x(17),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Panel(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(tr('Last 7 days'), style: t.head()),
                                  ),
                                  Text(
                                    streak > 0
                                        ? tr('{0}-day fasting streak', [streak])
                                        : s.ramadan
                                        ? tr('counts at iftar')
                                        : tr('tap Start to log a fast'),
                                    style: t.meta(t.ink),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              WeekBars(
                                days: days,
                                values: [for (final d in days) s.fastMinOn(d)],
                                target: s.fastGoal * 60,
                                max: (s.fastGoal + 6) * 60,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Tip(
                          Icons.insights_rounded,
                          tr('Stages are a rough guide · bodies vary'),
                        ),
                      ],
                      Tip(
                        Icons.local_cafe_outlined,
                        tr('While fasting: water, black tea, black coffee'),
                      ),
                      Tip(
                        Icons.medical_services_outlined,
                        tr('Diabetic or on medicine? Ask your doctor first'),
                      ),
                    ],
                  ),
                ),
                if (live && !s.ramadan)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: s.fastFrom != null
                        ? Cta(
                            label: tr('End fast'),
                            trailing: _dur(f.elapsed),
                            onTap: () => _end(context),
                          )
                        : Cta(
                            label: tr('Start fast now'),
                            trailing: tr('goal {0}h', [s.fastGoal]),
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              s.startFast();
                            },
                          ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Pick where Ramadan times are for: type to find a district or a city.
class _PlacePicker extends StatefulWidget {
  const _PlacePicker({required this.current});
  final String current;
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final shown = [
      for (final (i, p) in ramadanPlaces.indexed)
        if ('${p.$1} ${tr(p.$1)}'.toLowerCase().contains(_q.toLowerCase()))
          (p.$1, i < ramadanDistricts),
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Times for'), style: t.x(20, color: t.accent)),
            TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              style: t.body(color: t.sheetInk, weight: FontWeight.w500),
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search_rounded, color: t.sheetInk2),
                hintText: tr('District or city'),
                hintStyle: t.sec(t.sheetInk2),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final (i, (name, home)) in shown.indexed) ...[
                    if (i == 0 || shown[i - 1].$2 != home)
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 4),
                        child: Text(
                          home ? tr('Bangladesh') : tr('Abroad'),
                          style: t.meta(t.sheetInk2),
                        ),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr(name), style: t.body(color: t.sheetInk)),
                      trailing: name == widget.current
                          ? Icon(Icons.check_rounded, color: t.accent)
                          : null,
                      onTap: () {
                        FocusManager.instance.primaryFocus
                            ?.unfocus(); // the keyboard goes with the sheet
                        Navigator.pop(context, name);
                      },
                    ),
                  ],
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        tr('Not on the list · pick the nearest place'),
                        style: t.sec(t.sheetInk2),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Missed Ramadan fasts still to make up, and a button for each one made up.
class _MakeUp extends StatelessWidget {
  const _MakeUp({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final n = store.ramadanMissed.length;
    return Row(
      children: [
        Expanded(
          child: Text(
            tr('{0} {1} to make up', [n, n == 1 && !bn ? 'fast' : tr('fasts')]),
            style: t.body(weight: FontWeight.w400),
          ),
        ),
        TextButton(
          onPressed: () {
            HapticFeedback.mediumImpact();
            final snap = store.snapshot();
            store.madeUpFast();
            undoToast(
              context,
              tr('One made up · {0} left', [n - 1]),
              () => store.restore(snap),
            );
          },
          child: Text(tr('Made one up'), style: t.sec(t.accent)),
        ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.eat,
    required this.how,
    required this.onTap,
  });
  final String plan, how;
  final int eat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  plan,
                  style: t.x(26, weight: FontWeight.w800, color: t.accent),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(how, style: t.body()),
                  Text(tr('eat {0} hours · fast {1}', [eat, 24 - eat]), style: t.meta()),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: t.ink2),
          ],
        ),
      ),
    );
  }
}

/// The hero: a ring that fills to the goal, a stage notch at each stage's hour, a breathing
/// tip; inside, the stage's icon (springs in when a stage starts), the clock and the stage's name.
class _StageRing extends StatefulWidget {
  const _StageRing({
    required this.f,
    required this.goal,
    required this.byHand,
    this.ramadan = false,
  });
  final ({bool eating, Duration elapsed, Duration left, double frac}) f;
  final int goal;
  final bool byHand, ramadan;

  @override
  State<_StageRing> createState() => _StageRingState();
}

class _StageRingState extends State<_StageRing>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _pulse.stop() : _pulse.repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final f = widget.f;
    final st = f.eating ? null : fastStages[stageAt(f.elapsed)];
    // while eating, what matters is the time left; while fasting, how long it's been
    final d = f.eating ? f.left : f.elapsed;
    final done = !f.eating && f.left == Duration.zero && widget.byHand;
    final icon = st?.$3 ?? Icons.restaurant_rounded;
    final name = f.eating
        ? (widget.ramadan ? tr('After iftar') : tr('Eating window'))
        : st!.$2;
    return Semantics(
      label: f.eating
          ? tr('Eating window, {0} left', [_dur(f.left)])
          : tr('Fasting {0} of {1} hours, {2}', [_dur(d), widget.goal, st!.$2]),
      excludeSemantics: true,
      child: Center(
        // a finished fast throws confetti
        child: Confetti(
          burst: done,
          child: SizedBox.square(
            dimension: 248,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: f.frac.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (context, frac, child) => AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) => CustomPaint(
                  painter: _StagePainter(
                    frac,
                    widget.goal,
                    f.eating,
                    _pulse.value,
                    t,
                  ),
                  child: child,
                ),
                child: child,
              ),
              // inside the ring at any text size
              child: Center(
                child: SizedBox(
                  width: 164,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 600),
                          transitionBuilder: (c, a) => ScaleTransition(
                            scale: CurvedAnimation(
                              parent: a,
                              curve: Curves.elasticOut,
                            ),
                            child: FadeTransition(opacity: a, child: c),
                          ),
                          child: Icon(
                            icon,
                            key: ValueKey(icon),
                            size: 30,
                            color: t.accent,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}',
                              style: t.x(44, weight: FontWeight.w800),
                            ),
                            Text(
                              ':${(d.inSeconds % 60).toString().padLeft(2, '0')}',
                              style: t.x(16, color: t.ink2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 400),
                          child: Text(
                            name,
                            key: ValueKey(name),
                            style: t.body(),
                          ),
                        ),
                        Text(
                          f.eating
                              ? widget.ramadan
                                    ? tr('until sehri ends')
                                    : tr('left to eat')
                              : widget.ramadan
                              ? tr('iftar in {0}', [_dur(f.left)])
                              : done
                              ? tr('Goal done · {0}h', [widget.goal])
                              : tr('of {0}h', [widget.goal]),
                          style: t.meta(done ? t.accent : null),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.frac, this.goal, this.eating, this.pulse, this.t);
  final double frac, pulse;
  final int goal;
  final bool eating;
  final Daur t;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0, top = -math.pi / 2;
    final c = size.center(Offset.zero),
        r = size.shortestSide / 2 - stroke / 2 - 12;
    Offset at(double f) =>
        c +
        Offset(
          r * math.cos(top + f * 2 * math.pi),
          r * math.sin(top + f * 2 * math.pi),
        );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = t.faint,
    );
    if (frac > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        top,
        frac * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = t.accent,
      );
    }
    // a notch where each stage starts: cut into the arc once passed, a faint dot ahead
    if (!eating) {
      for (final (h, _, _) in fastStages) {
        if (h == 0 || h >= goal) continue;
        final f = h / goal;
        canvas.drawCircle(
          at(f),
          4,
          Paint()..color = f <= frac ? t.onAccent : t.outline,
        );
      }
    }
    // the tip breathes: a dot with a ring spreading out and fading
    final p = at(frac);
    canvas.drawCircle(
      p,
      12 + 12 * pulse,
      Paint()..color = t.accent.withValues(alpha: .4 * (1 - pulse)),
    );
    canvas.drawCircle(p, 12, Paint()..color = t.accent);
    canvas.drawCircle(
      p,
      12,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = t.card,
    );
  }

  @override
  bool shouldRepaint(_StagePainter o) =>
      o.frac != frac ||
      o.pulse != pulse ||
      o.goal != goal ||
      o.eating != eating ||
      o.t != t;
}

/// The stages as a line of discs: passed ones filled, the current one solid, the rest outlined;
/// the line between them fills as the hours pass.
class _StageLine extends StatelessWidget {
  const _StageLine({required this.elapsed, required this.goal});
  final Duration elapsed;
  final int goal;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final stages = fastStages.where((st) => st.$1 <= goal).toList();
    final n = stages.length, cur = stageAt(elapsed).clamp(0, n - 1);
    final hrs = elapsed.inMinutes / 60;
    final next = cur + 1 < n ? stages[cur + 1].$1 : null;
    final along =
        cur +
        (next == null
            ? 0
            : ((hrs - stages[cur].$1) / (next - stages[cur].$1)).clamp(
                0.0,
                1.0,
              ));
    const disc = 40.0;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth / n;
        return Stack(
          children: [
            // the line from the first disc's centre to the last, filled up to now
            Positioned(
              left: w / 2,
              right: w / 2,
              top: disc / 2 - 2,
              height: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Stack(
                  children: [
                    Container(color: t.faint),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: n == 1 ? 1 : along / (n - 1)),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => FractionallySizedBox(
                        widthFactor: v,
                        alignment: Alignment.centerLeft,
                        child: Container(color: t.accent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, (h, name, icon)) in stages.indexed)
                  Expanded(
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutBack,
                          width: i == cur ? disc : disc - 8,
                          height: i == cur ? disc : disc - 8,
                          margin: EdgeInsets.all(i == cur ? 0 : 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == cur
                                ? t.accent
                                : i < cur
                                ? t.accentSoft
                                : t.card,
                            border: i > cur
                                ? Border.all(color: t.outline, width: 1.5)
                                : null,
                          ),
                          child: Icon(
                            icon,
                            size: i == cur ? 20 : 16,
                            color: i == cur
                                ? t.onAccent
                                : i < cur
                                ? t.accent
                                : t.ink2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: t.meta(i == cur ? t.ink : null),
                        ),
                        Text(tr('{0}h', [h]), style: t.meta(t.ink2)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
