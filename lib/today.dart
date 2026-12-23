import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'diet.dart';
import 'dau.dart';
import 'activity_anim.dart';
import 'burn.dart';
import 'coach.dart';
import 'collection.dart';
import 'coaching.dart' show NoteCard;
import 'day.dart';
import 'day_end.dart';
import 'fasting.dart';
import 'meal_sheet.dart';
import 'plan.dart';
import 'progress.dart' show ProgressScreen;
import 'session.dart';
import 'steps.dart';
import 'streak.dart';
import 'store.dart';
import 'theme.dart';
import 'moments.dart';
import 'motion.dart';
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart';

List<String> get _months => [
  tr('Jan'),
  tr('Feb'),
  tr('Mar'),
  tr('Apr'),
  tr('May'),
  tr('Jun'),
  tr('Jul'),
  tr('Aug'),
  tr('Sep'),
  tr('Oct'),
  tr('Nov'),
  tr('Dec'),
];
List<String> get _days => [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')];
String niceDate(DateTime d) =>
    '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
String thousands(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// "Junk this week" line, shared by Today, the meal sheet and the Food tab.
(String, String) junkStatus(Store s, {int adding = 0}) {
  final n = s.junkThisWeek + adding, a = s.junkAllowance;
  final resets = tr('resets {0}', [niceDate(s.weekResets)]);
  if (a == 0) {
    return (
      n == 0 ? tr('No junk this week') : tr('Junk this week: {0}', [n]),
      tr('Month 1: keep junk to a minimum · {0}', [resets]),
    );
  }
  return (
    n > a
        ? tr('Junk this week: {0}, over the 1 allowed', [n])
        : tr('Junk this week: {0} of 1', [n]),
    tr('1 controlled meal a week · {0}', [resets]),
  );
}

void undoToast(BuildContext context, String msg, VoidCallback undo) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 88, 12),
          duration: const Duration(seconds: 5),
          persist: false, // with an action it would otherwise stay until tapped
          action: SnackBarAction(label: tr('Undo'), onPressed: undo),
        ),
      );

/// Open the logging sheet; whatever it changes can be undone exactly from the snackbar.
Future<void> openMeal(
  BuildContext context,
  Store s, {
  Meal? meal,
  int n = 0,
  bool other = false, // start on "Something else"
}) async {
  final snap = s.snapshot();
  final junkBefore = s.rareToday;
  final msg = await showMealSheet(context, s, meal: meal, n: n, other: other);
  if (msg != null && context.mounted)
    undoToast(context, msg, () => s.restore(snap));
  // first junk meal in month 1: one gentle pointer to the rule
  if (s.rareToday > junkBefore && s.junkAllowance == 0)
    s.showHintNow('junk-first');
}

/// Log [meal] as planned, with Undo.
void logPlanned(BuildContext context, Store s, Meal meal) {
  final snap = s.snapshot();
  s.logMeal(meal);
  s.legsDone == 4
      ? HapticFeedback.heavyImpact()
      : HapticFeedback.mediumImpact();
  undoToast(
    context,
    tr('{0} logged: {1}', [tr(meal.name), tr(s.chosen(meal).name)]),
    () => s.restore(snap),
  );
}

/// Lets one step go for today, with Undo.
void _letGo(BuildContext context, Store s, DayStep x) {
  final snap = s.snapshot();
  x.meal == null ? s.pass(x.id) : s.skipMeal(x.meal!);
  HapticFeedback.selectionClick();
  undoToast(
    context,
    x.id == 'burn'
        ? tr('Let go. Tomorrow is a normal day')
        : x.id != 'gym'
        ? tr('{0}: skipped today', [x.title])
        : s.gymToday
        ? tr('Session ended, your sets are kept')
        : tr('Rest day today'),
    () => s.restore(snap),
  );
}

/// Opens today's gym session, led one set at a time.
Future<void> openSession(BuildContext context, Store s) => Navigator.push(
  context,
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => SessionScreen(store: s),
  ),
);

/// Sleep in one tap, or by hand.
void logSleep(BuildContext context, Store s, int minutes) {
  final snap = s.snapshot();
  s.setSleep(minutes);
  HapticFeedback.mediumImpact();
  undoToast(
    context,
    tr('Slept {0} h{1}', [minutes ~/ 60, minutes % 60 == 0 ? '' : tr(' {0} min', [minutes % 60])]),
    () => s.restore(snap),
  );
}

void addGlass(BuildContext context, Store s) {
  s.setWater(s.water + 1);
  HapticFeedback.lightImpact();
}

/// Steps typed in by hand, or the way to connect Health.
Future<void> enterSteps(
  BuildContext context,
  Store store,
  Future<void> Function() refresh,
) async {
  final v = await askNumber(
    context,
    tr('Steps today'),
    initial: store.manualSteps?.toString(),
    hint: tr('From your step counter'),
    max: 100000,
    side: Steps.supported
        ? (
            tr('Connect Health'),
            () async {
              // Health Connect missing (Android 9–13): open its store page; otherwise ask for access
              await Steps.available()
                  ? await Steps.today(ask: true)
                  : await Steps.installHealthConnect();
              await refresh();
            },
          )
        : null,
  );
  if (v != null) store.setManualSteps(v.round());
}

/// Today as one path from waking to sleep. On top, the single thing to do now, with what it needs
/// to be done right there; under it the day's balance, then every step in the order it happens.
class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.store,
    required this.steps,
    required this.onRefreshSteps,
    this.onOpenPlan,
    this.now,
  });
  final Store store;
  final int? steps;
  final Future<void> Function() onRefreshSteps;
  final VoidCallback? onOpenPlan;
  final DateTime Function()? now; // tests set the clock
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Timer?
  _clock; // the step to do now changes with the hour, not only with a tap

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      widget.store.rollover(); // left open past midnight: a new day
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// What tapping a step on the path opens.
  void _openStep(DayStep x) {
    final s = widget.store;
    if (x.meal != null) {
      openMeal(context, s, meal: x.meal, n: (meals.indexOf(x.meal!) + 1) * 100);
      return;
    }
    switch (x.id) {
      case 'sleep':
        _open(SleepScreen(store: s));
      case 'weigh':
        ProgressScreen.logWeight(context, s);
      case 'gym':
        openSession(context, s);
      case 'burn':
        _openBurn();
      case 'walk':
        _openWalk();
    }
  }

  void _openBurn() => _open(BurnScreen(store: widget.store, onWalk: _openWalk));

  void _openWalk() {
    final s = widget.store;
    widget.steps == null && !Steps.supported
        ? enterSteps(context, s, widget.onRefreshSteps)
        : _open(
            WalkScreen(
              store: s,
              steps: widget.steps,
              onRefresh: widget.onRefreshSteps,
            ),
          );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = widget.store;
    final now = widget.now?.call() ?? DateTime.now();
    final day = dayPlan(s, now, steps: widget.steps);
    final step = nowStep(day, now);
    final done = day.where((x) => x.state == DayState.done).length;
    final counted = day.where((x) => x.state != DayState.passed).length;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(Daur.rInner),
                  onTap: widget.onOpenPlan,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Day {0}', [s.lap]), style: t.title()),
                        Text(
                          tr('{0} · week {1} of {2}', [niceDate(now), s.cutWeek, laps ~/ 7]),
                          style: t.meta(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // the flame opens the streak: calendar, best run, medals
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => _open(StreakScreen(store: s)),
                child: StreakFlame(streak: s.streak),
              ),
            ],
          ),
          // Dau stands on the card's edge; on a finished day he's on the card itself
          if (step == null) const SizedBox(height: 12) else DauLine(store: s),
          Confetti(
            burst: s.legsDone == 4,
            // a finished step is stamped and thrown off; the next one is under it
            child: CardThrow(
              id: step?.id ?? 'closed',
              exit: (id) =>
                  switch (day.where((x) => x.id == id).firstOrNull?.state) {
                    DayState.done => CardExit.done,
                    DayState.passed => CardExit.skipped,
                    _ => CardExit.back,
                  },
              child: step == null
                  ? _Closed(store: s)
                  : _NowCard(
                      store: s,
                      step: step,
                      now: now,
                      steps: widget.steps,
                      onOpen: () => _openStep(step),
                      onWalk: _openWalk,
                      onSteps: () =>
                          enterSteps(context, s, widget.onRefreshSteps),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          _Balance(store: s, onFood: _openBurn),
          // one question at a time
          if (s.fishMeal != null) FishAsk(store: s) else CoachCard(store: s, dayDone: step == null),
          NoteCard(store: s),
          if (s.fastPlan != null || s.ramadan) FastBar(store: s),
          SectionHead(tr('Your day'), side: tr('{0} of {1} done', [done, counted])),
          for (final (i, x) in day.indexed)
            _PathRow(
              store: s,
              step: x,
              current: x.id == step?.id,
              first: i == 0,
              before: i > 0 && day[i - 1].state == DayState.done,
              last: i == day.length - 1,
              steps: widget.steps,
              onTap: () => _openStep(x),
            ),
          const SizedBox(height: 6),
          for (final (i, e) in s.extras.indexed)
            _Line(
              lead: IconDisc(foodIcon(e.name, e.cat), size: 40, rare: e.rare),
              title: e.qty == 1 ? tr(e.name) : '${qtyText(e.qty)} × ${tr(e.name)}',
              sub: tr('Extra · {0} kcal', [e.totalKcal]),
              action: IconButton(
                tooltip: tr('Remove {0}', [tr(e.name)]),
                icon: Icon(Icons.close_rounded, color: t.ink2),
                onPressed: () {
                  final snap = s.snapshot();
                  s.removeExtra(i);
                  undoToast(
                    context,
                    tr('{0} removed', [tr(e.name)]),
                    () => s.restore(snap),
                  );
                },
              ),
            ),
          // the junk count only when there is junk to count
          if (s.junkThisWeek > 0)
            Builder(
              builder: (_) {
                final (title, sub) = junkStatus(s);
                final over = s.junkThisWeek > s.junkAllowance;
                return _Line(
                  lead: IconDisc(
                    over
                        ? Icons.warning_amber_rounded
                        : Icons.fastfood_outlined,
                    size: 40,
                    color: over ? t.alert : t.ink2,
                  ),
                  title: title,
                  sub: sub,
                );
              },
            ),
          // evening, with something still open: the day can be closed anyway
          if (step != null && now.hour >= 20 && s.counts(s.today))
            Center(
              child: TextButton(
                onPressed: () => showDayEnd(context, s),
                child: Text(
                  tr('End the day'),
                  style: t.sec(t.accent).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          if (!s.gymDayToday && !s.gymToday)
            Center(
              child: TextButton(
                onPressed: () => openSession(context, s),
                child: Text(
                  tr('No gym today · train anyway'),
                  style: t.sec(t.accent).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The one thing to do now, on solid green, with everything it takes to do it: a meal shows what is
/// on the plate and its other choices, sleep is three taps wide, the gym lists the session.
class _NowCard extends StatelessWidget {
  const _NowCard({
    required this.store,
    required this.step,
    required this.now,
    required this.steps,
    required this.onOpen,
    required this.onWalk,
    required this.onSteps,
  });
  static const side = 20.0; // its padding left and right
  final Store store;
  final DayStep step;
  final DateTime now;
  final int? steps;
  final VoidCallback onOpen, onWalk, onSteps;

  /// "Now", "Next · 13:00", or "Earlier · 08:00" for a meal whose time has gone.
  String get _when {
    if (step.state == DayState.later) return tr('Next · {0}', [step.time]);
    final t = now.hour * 60 + now.minute;
    if (step.end != null && t > step.end! && step.end! > step.at) {
      return tr('Earlier · {0}', [step.time]);
    }
    return step.meal == null
        ? tr('Now')
        : tr('Now · until {0}', [step.meal!.window.split('–').last]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store, m = step.meal;
    final quiet = t.onAccent.withValues(alpha: .8);
    final late = step.state == DayState.due && _when == tr('Earlier · {0}', [step.time]);
    final List<Widget> body;
    final String title;
    switch (step.id) {
      case 'sleep':
        title = tr('How long did you sleep?');
        body = [
          const SizedBox(height: 8),
          Row(
            children: [
              for (final h in const [6, 7, 8]) ...[
                Expanded(
                  child: _OnGreen(
                    label: tr('{0} h', [h]),
                    onTap: () => logSleep(context, s, h * 60),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _OnGreen(
                  label: tr('Other'),
                  quiet: true,
                  onTap: () async {
                    final m = await askSleep(context);
                    if (m != null && context.mounted) logSleep(context, s, m);
                  },
                ),
              ),
            ],
          ),
        ];
      case 'weigh':
        title = tr('Weigh in');
        body = [
          Text(
            s.latestKg == null
                ? tr('After the bathroom, before breakfast')
                : tr('Last {0} kg · before breakfast', [s.latestKg!.toStringAsFixed(1)]),
            style: t.body(color: quiet, weight: FontWeight.w500),
          ),
          const SizedBox(height: 16),
          _OnGreen(label: tr('Enter weight'), wide: true, onTap: onOpen),
        ];
      case 'gym':
        final list = s.dayExercises;
        final sets = s.setsDoneOn(list);
        title = tr('{0} day', [tr(s.gymDay)]);
        body = [
          Text(
            list.join(' · '),
            style: t.body(color: quiet, weight: FontWeight.w500),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 16),
          _OnGreen(
            wide: true,
            label: sets == 0 ? tr('Start session') : tr('Continue session'),
            trailing: sets == 0
                ? tr('{0} sets', [s.setsPlannedOn(list)])
                : tr('{0} of {1}', [sets, s.setsPlannedOn(list)]),
            onTap: onOpen,
          ),
        ];
      case 'burn':
        title = step.title;
        body = [
          _BurnBody(
            store: s,
            steps: steps,
            onAll: onOpen,
            onWalk: onWalk,
            onSteps: onSteps,
          ),
        ];
      case 'walk':
        final walked = steps ?? s.stepsToday;
        final togo = (s.stepTargetOn(s.today) - walked).clamp(0, 1 << 30);
        title = tr('{0} steps to go', [thousands(togo)]);
        body = [
          Text(
            togo <= 105 * 59
                ? tr('About {0} min of walking', [(togo / 105).ceil()])
                : tr('About {0} of walking', [hoursMinutes((togo / 105).ceil())]),
            style: t.body(color: quiet, weight: FontWeight.w500),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (steps == null) ...[
                Expanded(
                  child: _OnGreen(label: tr('Enter steps'), onTap: onSteps),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _OnGreen(
                  label: tr('See the walk'),
                  quiet: steps == null,
                  onTap: onOpen,
                ),
              ),
            ],
          ),
        ];
      default:
        final opt = s.chosen(m!);
        title = late
            ? tr('Did you have {0}{1}?', [m.id == 'm3' ? tr('a ') : '', tr(m.name).toLowerCase()])
            : tr(m.name);
        body = [
          Text(
            opt.items.map(tr).join(', '),
            style: t.body(color: quiet, weight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
          Text(
            [tr('{0} kcal · {1} g protein', [s.optKcal(m, opt), s.optProtein(m, opt)]), ?clash(opt)].join(' · '),
            style: t.body(color: t.onAccent),
          ),
          const SizedBox(height: 14),
          if (m.options.length > 1) ...[
            _Choices(store: s, meal: m),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Expanded(
                child: _OnGreen(
                  label: tr('Ate this'),
                  onTap: () => logPlanned(context, s, m),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OnGreen(
                  label: tr('Something else'),
                  quiet: true,
                  onTap: () => openMeal(
                    context,
                    s,
                    meal: m,
                    n: (meals.indexOf(m) + 1) * 100,
                    other: true,
                  ),
                ),
              ),
            ],
          ),
        ];
    }
    return Panel(
      tint: t.accent,
      padding: const EdgeInsets.fromLTRB(side, 14, side, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(step.icon, size: 18, color: t.onAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _when,
                  style: t
                      .sec(t.onAccent)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: () => _letGo(context, s, step),
                style: TextButton.styleFrom(
                  foregroundColor: t.onAccent,
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  step.id == 'burn'
                      ? tr('Let it go')
                      : step.id != 'gym'
                      ? tr('Skip')
                      : s.gymToday
                      ? tr('End here')
                      : tr('Not today'),
                  style: t.sec(t.onAccent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: t.x(30, weight: FontWeight.w800, color: t.onAccent),
          ),
          const SizedBox(height: 8),
          ...body,
        ],
      ),
    );
  }
}

/// A button on the green card: light and solid, or ([quiet]) an outline.
class _OnGreen extends StatelessWidget {
  const _OnGreen({
    required this.label,
    required this.onTap,
    this.trailing,
    this.quiet = false,
    this.wide = false,
  });
  final bool wide; // alone on its line
  final String label;
  final String? trailing;
  final VoidCallback onTap;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final fg = quiet ? t.onAccent : t.accent;
    final style = t.body(color: fg, weight: FontWeight.w700);
    return Press(
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: quiet ? Colors.transparent : t.onAccent,
          foregroundColor: fg,
          side: quiet
              ? BorderSide(color: t.onAccent.withValues(alpha: .5))
              : null,
          minimumSize: Size(wide ? double.infinity : 0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Text(label, style: style),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                Text(
                  trailing!,
                  style: style.copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Over the target: what to do about it. Every way with the time it takes at this weight, one
/// button to go and do it (or say it's done), and all of them on the Burn page.
class _BurnBody extends StatefulWidget {
  const _BurnBody({
    required this.store,
    required this.steps,
    required this.onAll,
    required this.onWalk,
    required this.onSteps,
  });
  final Store store;
  final int? steps;
  final VoidCallback onAll, onWalk, onSteps;
  @override
  State<_BurnBody> createState() => _BurnBodyState();
}

class _BurnBodyState extends State<_BurnBody> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = widget.store, ask = s.burnAsk;
    final way = burnWays[_i], over = s.kcal - s.kcalGoal;
    final quiet = t.onAccent.withValues(alpha: .8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            s.movedKcal < 20
                ? tr('You\'re {0} over.', [thousands(over)])
                : tr('You\'re {0} over and have moved {1} off.', [thousands(over), thousands(s.movedKcal)]),
            s.burnLeft > ask
                ? tr('This much is plenty for one day.')
                : tr('Any one of these does it.'),
          ].join(' '),
          style: t.body(color: quiet, weight: FontWeight.w500),
        ),
        const SizedBox(height: 14),
        _Pills(
          labels: [
            for (final (_, name, _, met) in burnWays)
              '${name.split(',').first} ${hoursMinutes(s.minutesFor(ask, met))}',
          ],
          picked: _i,
          onPick: (i) => setState(() => _i = i),
        ),
        const SizedBox(height: 10),
        Text(
          _i == 0
              ? tr('About {0} steps, brisk', [thousands(walkSteps(s.minutesFor(ask, way.$4)))])
              : way.$3[0].toUpperCase() + way.$3.substring(1),
          style: t.body(color: t.onAccent),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _OnGreen(
                label: switch (_i) {
                  0 => widget.steps == null ? tr('Enter steps') : tr('See the walk'),
                  1 => tr('Start treadmill'),
                  _ => tr('I did it'),
                },
                onTap: () => startWay(
                  context,
                  s,
                  way,
                  onWalk: widget.steps == null ? widget.onSteps : widget.onWalk,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _OnGreen(
                label: tr('Details'),
                quiet: true,
                onTap: widget.onAll,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The meal's planned options side by side: tap one and the plate above changes.
class _Choices extends StatelessWidget {
  const _Choices({required this.store, required this.meal});
  final Store store;
  final Meal meal;

  @override
  Widget build(BuildContext context) => _Pills(
    labels: [for (final o in meal.options) tr(o.name)],
    picked: meal.options.indexOf(store.chosen(meal)),
    onPick: (i) => store.choose(meal, i),
  );
}

/// Choices side by side on the green card, one of them picked.
class _Pills extends StatelessWidget {
  const _Pills({
    required this.labels,
    required this.picked,
    required this.onPick,
  });
  final List<String> labels;
  final int picked;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return SizedBox(
      height: 44,
      // out to the card's edges, so a choice half in view runs under the edge and not into thin air
      child: LayoutBuilder(
        builder: (context, box) => OverflowBox(
          minWidth: box.maxWidth + _NowCard.side * 2,
          maxWidth: box.maxWidth + _NowCard.side * 2,
          child: _row(t),
        ),
      ),
    );
  }

  Widget _row(Daur t) => ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: _NowCard.side),
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final on = i == picked;
          return Semantics(
            selected: on,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () {
                onPick(i);
                HapticFeedback.selectionClick();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: t.onAccent.withValues(alpha: on ? .24 : .08),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  children: [
                    if (on) ...[
                      Icon(Icons.check_rounded, size: 16, color: t.onAccent),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      labels[i],
                      style: t
                          .sec(t.onAccent)
                          .copyWith(
                            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}

/// Every step done or let go: Dau cheers and the day is summed up in one line.
class _Closed extends StatelessWidget {
  const _Closed({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final left = s.kcalGoal - s.kcal;
    final over = left < 0 && !s.gaining && s.burnLeft > 0;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 20),
      child: Column(
        children: [
          PopOut(
            center: const Dau(mood: DauMood.cheer, size: 128),
            items: [
              (
                Icons.local_fire_department_outlined,
                over
                    ? tr('{0} kcal over', [thousands(-left)])
                    : tr('{0} kcal', [thousands(s.kcal)]),
              ),
              (Icons.egg_alt_outlined, tr('{0} g protein', [s.protein])),
              (Icons.water_drop_outlined, tr('{0} L', [litres(s.water)])),
              if (s.sleepMin != null)
                (
                  Icons.bedtime_outlined,
                  tr('{0} h', [(s.sleepMin! / 60).toStringAsFixed(1)]),
                ),
              if (s.gymToday) (Icons.fitness_center_rounded, tr('Trained')),
              if (s.weighedToday)
                (
                  Icons.monitor_weight_outlined,
                  tr('{0} kg', [s.latestKg!.toStringAsFixed(1)]),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr('Day {0} is done', [s.lap]),
            style: t.x(26, weight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          if (s.counts(s.today))
            TextButton(
              onPressed: () => showDayEnd(context, s),
              child: Text(
                tr('See tomorrow'),
                style: t.sec(t.accent).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// Always in reach whatever the step: food left today, and water with its glass.
class _Balance extends StatelessWidget {
  const _Balance({required this.store, required this.onFood});
  final Store store;
  final VoidCallback onFood;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final left = s.kcalGoal - s.kcal;
    final over = left < 0 && !s.gaining;
    final settled = s.overToday && s.burnAsk == 0; // moved enough of it off
    final full = s.water >= s.waterGoal;
    Widget label(IconData i, String l) => Row(
      children: [
        Icon(i, size: 18, color: t.accent),
        const SizedBox(width: 6),
        Text(l, style: t.sec(t.ink).copyWith(fontWeight: FontWeight.w600)),
      ],
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Panel(
              semantics: tr('Opens {0}', [s.gaining ? tr('Fuel') : tr('Burn')]),
              onTap: onFood,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(Icons.local_fire_department_outlined, tr('Food')),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Odometer(
                          text: thousands(left.abs()),
                          style: t.x(
                            26,
                            weight: FontWeight.w800,
                            color: over && !settled ? t.alert : t.ink,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(over ? tr('kcal over') : tr('kcal left'), style: t.sec()),
                      ],
                    ),
                  ),
                  Text(
                    settled
                        ? tr('{0} moved off', [thousands(s.movedKcal)])
                        : tr('Protein {0} of {1} g', [s.protein, s.proteinRange.$1]),
                    style: t.meta(settled ? t.accent : null),
                  ),
                  const Spacer(),
                  const SizedBox(height: 10),
                  Meter(frac: s.kcal / s.kcalGoal),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Panel(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => WaterScreen(store: s)),
              ),
              padding: EdgeInsets.zero,
              child: Stack(
                children: [
                  Positioned.fill(child: Liquid(frac: s.water / s.waterGoal)),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label(Icons.water_drop_outlined, tr('Water')),
                        const SizedBox(height: 8),
                        Odometer(
                          text: tr('{0} L', [litres(s.water)]),
                          style: t.x(26, weight: FontWeight.w800),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Text(
                                tr('of {0} L', [litres(s.waterGoal)]),
                                style: t.meta(),
                              ),
                            ),
                            full
                                ? const _Tick(on: true)
                                : RoundAction(
                                    icon: Icons.add_rounded,
                                    label: tr('Add a glass'),
                                    onTap: () => addGlass(context, s),
                                  ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One step on the path: its mark on the line, when, what, and how it went.
class _PathRow extends StatelessWidget {
  const _PathRow({
    required this.store,
    required this.step,
    required this.current,
    required this.first,
    required this.before,
    required this.last,
    required this.steps,
    required this.onTap,
  });
  final Store store;
  final DayStep step;
  final bool current, first, last;
  final bool before; // the step above is done: the line reaches down from it
  final int? steps;
  final VoidCallback onTap;

  String get _sub {
    final s = store, m = step.meal;
    if (m != null) {
      if (step.state == DayState.passed) {
        return s.skipped.contains(m.id) ? tr('Skipped') : tr('Fasting');
      }
      return tr('{0} · {1} kcal', [foodLine(s.mealLabel(m)), s.mealKcal(m)]);
    }
    if (step.state == DayState.passed && step.id != 'gym') {
      return step.id == 'burn' ? tr('Let go') : tr('Skipped');
    }
    switch (step.id) {
      case 'sleep':
        final min = s.sleepMin;
        return min == null
            ? tr('Aim for 7–8 hours')
            : tr('{0} h {1} min', [min ~/ 60, (min % 60).toString().padLeft(2, '0')]);
      case 'weigh':
        return s.weighedToday
            ? tr('{0} kg', [s.latestKg!.toStringAsFixed(1)])
            : tr('Before breakfast');
      case 'gym':
        final list = s.dayExercises, n = s.setsDoneOn(list);
        return step.state == DayState.passed
            ? tr('Resting today')
            : n > 0
            ? tr('{0} of {1} sets', [n, s.setsPlannedOn(list)])
            : tr('{0} exercises', [list.length]);
      case 'burn':
        return step.state == DayState.done
            ? tr('{0} kcal moved today', [thousands(s.movedKcal)])
            : tr('{0} of walking, or another way', [hoursMinutes(s.minutesFor(s.burnAsk, burnWays.first.$4))]);
      default:
        return tr('{0} of {1} steps', [thousands(steps ?? s.stepsToday), thousands(s.stepTargetOn(s.today))]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store, m = step.meal;
    final done = step.state == DayState.done;
    final off = step.state == DayState.passed;
    Color line(bool on) => on ? t.accent : t.faint;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 3,
                  height: 14,
                  color: first ? null : line(before),
                ),
                Stamp(
                  on: done,
                  child: Container(
                    width: 36,
                    height: 36,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done
                          ? t.accent
                          : off
                          ? t.faint
                          : t.accentSoft,
                      border: current
                          ? Border.all(color: t.accent, width: 2.5)
                          : null,
                    ),
                    child: Icon(
                      done
                          ? Icons.check_rounded
                          : off
                          ? Icons.remove_rounded
                          : step.icon,
                      size: 19,
                      color: done
                          ? t.onAccent
                          : off
                          ? t.ink2
                          : t.accent,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(width: 3, color: last ? null : line(done)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(Daur.rInner),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 4, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  step.title,
                                  style: t.body(color: off ? t.ink2 : t.ink),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                done && m != null
                                    ? s.done[m.id]!
                                    : current
                                    ? step.state == DayState.due
                                          ? tr('Now')
                                          : tr('Next · {0}', [step.time])
                                    : step.time,
                                style: t.meta(current ? t.accent : null),
                              ),
                            ],
                          ),
                          Text(
                            _sub,
                            style: t.sec(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (off)
                      TextButton(
                        onPressed: () => m == null
                            ? s.pass(step.id, on: false)
                            : s.skipped.contains(m.id)
                            ? s.unlogMeal(m)
                            : onTap(),
                        child: Text(
                          m != null && !s.skipped.contains(m.id)
                              ? tr('Open')
                              : tr('Undo'),
                          style: t.sec(t.accent),
                        ),
                      )
                    else if (!done && m != null)
                      RoundAction(
                        icon: Icons.add_rounded,
                        label: tr('Log {0}', [tr(m.name).toLowerCase()]),
                        onTap: () => logPlanned(context, s, m),
                      )
                    else
                      Icon(Icons.chevron_right_rounded, color: t.outline),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tick that springs in.
class _Tick extends StatelessWidget {
  const _Tick({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return SizedBox.square(
      dimension: 44,
      child: Center(
        child: SpringValue(
          value: on ? 1 : 0,
          spring: Springs.bouncy,
          builder: (context, v) => Transform.scale(
            scale: v.clamp(0, 1.3),
            child: CircleAvatar(
              radius: 15,
              backgroundColor: t.accent,
              child: Icon(Icons.check_rounded, size: 18, color: t.onAccent),
            ),
          ),
        ),
      ),
    );
  }
}

/// A smaller row under the path: an extra, or the junk count.
class _Line extends StatelessWidget {
  const _Line({
    required this.lead,
    required this.title,
    required this.sub,
    this.action,
  });
  final Widget lead;
  final String title, sub;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            SizedBox(width: 46, child: Center(child: lead)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: t.body()),
                  Text(sub, style: t.sec()),
                ],
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// The main button of a screen or sheet: a green pill, with an optional figure on the right.
class Cta extends StatelessWidget {
  const Cta({
    super.key,
    required this.label,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.muted = false,
    this.onDark = true,
  });
  final String label;
  final String? trailing;
  final VoidCallback? onTap, onLongPress;
  final bool muted, onDark;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final bg = muted ? t.faint : t.accent;
    final fg = muted ? t.ink2 : t.onAccent;
    return Press(
      enabled: onTap != null,
      child: SizedBox(
        height: 56,
        width: double.infinity,
        child: FilledButton(
          onPressed: onTap,
          onLongPress: onLongPress,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            disabledBackgroundColor: bg,
            disabledForegroundColor: fg,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 24),
          ),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: trailing == null
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                RowEnd(
                  child: Text(trailing!, style: const TextStyle(fontSize: 17)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
