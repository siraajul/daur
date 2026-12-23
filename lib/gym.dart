import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'adaptive.dart';
import 'live.dart';
import 'motion.dart';
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, openSession, thousands;
import 'ui.dart';
import 'workout.dart';
import 'visuals.dart';

String planText(ExPlan p) => p.timed
    ? tr('{0} × {1} s', [p.sets, p.reps])
    : '${p.sets} × ${p.reps}${p.kg > 0 ? tr(' · {0} kg', [kgText(p.kg)]) : ''}';

/// The plan as shown: without a number until the person has given their own.
String planTextFor(Store s, String ex) {
  final p = s.plan(ex);
  return s.needsWeight(ex)
      ? tr('{0} × {1} · set your weight', [p.sets, p.reps])
      : planText(p);
}

/// The first time on a weighted exercise, asks what to start with and keeps it as the plan.
/// False when there is still no weight, so nothing gets logged.
Future<bool> askStartWeight(BuildContext context, Store s, String ex) async {
  if (!s.needsWeight(ex)) return true;
  final kg = await askNumber(
    context,
    ex,
    hint: tr('Weight for {0} good reps', [s.plan(ex).reps]),
    suffix: tr('kg'),
    decimal: true,
    min: 1,
    max: 500,
  );
  if (kg == null) return false;
  s.setStartWeight(ex, kg);
  return true;
}

IconData dayIcon(String day) => switch (day) {
  'Push' => Icons.north_east_rounded,
  'Pull' => Icons.south_west_rounded,
  _ => Icons.directions_run_rounded,
};
String kgText(double kg) =>
    kg == kg.roundToDouble() ? kg.toInt().toString() : kg.toString();

/// Gym session: a card per exercise with a button per set; tap the green one to log it at the plan,
/// and a rest bar counts down at the bottom. Tap the card for reps, weight or stopping early.
class GymScreen extends StatefulWidget {
  const GymScreen({super.key, required this.store});
  final Store store;
  @override
  State<GymScreen> createState() => _GymScreenState();
}

class _GymScreenState extends State<GymScreen> {
  DateTime? _restEnd;
  String _restNext = '';
  Timer? _tick;
  bool _buzzed = false;
  int _restTotal = restSeconds; // with any +15 s
  String _restEx = '', _restSet = ''; // for the lock-screen countdown
  bool _offerLock = false; // notifications are off: offer the countdown, once

  static const _lockHint = 'rest-lock';

  Future<void> _checkLock() async {
    if (widget.store.seenHints.contains(_lockHint)) return;
    final off = await Live.blocked();
    if (mounted && off != _offerLock) setState(() => _offerLock = off);
  }

  Future<void> _allowLock() async {
    final ok = await Live.allow();
    if (!mounted) return;
    widget.store.dismissHint(_lockHint);
    setState(() => _offerLock = false);
    if (ok && _restEnd != null && _left > 0)
      Live.rest(end: _restEnd!, exercise: _restEx, next: _restSet);
  }

  int get _left => _restEnd == null
      ? 0
      : _restEnd!.difference(DateTime.now()).inSeconds.clamp(0, 3600);

  /// One tap logs the next set: today's last weight and reps, else the plan.
  Future<void> _logNext(String ex) async {
    if (!await askStartWeight(context, widget.store, ex) || !mounted) return;
    final s = widget.store, p = s.plan(ex), logged = s.setsToday(ex);
    final last = logged.isEmpty ? null : logged.last;
    final reps = last?.reps ?? p.reps, kg = last?.kg ?? p.kg;
    final msg = s.logSet(ex, reps, kg);
    final n = s.setsToday(ex).length;
    if (n >= p.sets) {
      HapticFeedback.heavyImpact();
      _stopRest();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(msg ?? tr('{0} done', [ex])),
          ),
        );
      return;
    }
    HapticFeedback.mediumImpact();
    _startRest(
      ex,
      tr('Set {0} · {1}', [n + 1, p.timed ? tr('{0} s', [reps]) : tr('{0} × {1} kg', [reps, kgText(kg)])]),
    );
  }

  void _startRest(String ex, String next) {
    _tick?.cancel();
    setState(() {
      _restEnd = DateTime.now().add(const Duration(seconds: restSeconds));
      _restNext = '$next · $ex'; // the set first: a long name is what gets cut
      _restEx = ex;
      _restSet = next;
      _buzzed = false;
      _restTotal = restSeconds;
    });
    Live.rest(
      end: _restEnd!,
      exercise: ex,
      next: next,
    ); // lock-screen countdown
    _checkLock();
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_left == 0 && !_buzzed) {
        _buzzed = true;
        HapticFeedback.vibrate();
        Future.delayed(
          const Duration(milliseconds: 350),
          HapticFeedback.vibrate,
        );
        Future.delayed(const Duration(seconds: 6), () {
          if (mounted && _left == 0) _stopRest();
        });
      }
      if (mounted) setState(() {});
    });
  }

  void _stopRest() {
    _tick?.cancel();
    if (_restEnd != null) Live.end();
    if (mounted) setState(() => _restEnd = null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (_restEnd != null) Live.end();
    super.dispose();
  }

  /// Floats over the list while resting: the ring empties, then the whole bar turns green for Go.
  Widget _restBar(Daur t) {
    final go = _left == 0;
    final fg = go ? t.onAccent : t.ink;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: go ? t.accent : t.card,
        borderRadius: BorderRadius.circular(Daur.rCard),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E0B1F14),
            blurRadius: 28,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (go)
                SizedBox.square(
                  dimension: 44,
                  child: Icon(Icons.play_arrow_rounded, size: 30, color: fg),
                )
              else
                Ring(
                  frac: _left / _restTotal,
                  size: 44,
                  stroke: 5,
                  child: Icon(Icons.timer_outlined, size: 18, color: t.accent),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      go ? tr('Go') : tr('Rest {0}', [clock(_left)]),
                      style: t.x(20, color: fg),
                    ),
                    Text(
                      _restNext,
                      style: t.meta(go ? t.onAccent : null),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (!go)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _restEnd = _restEnd!.add(const Duration(seconds: 15));
                      _restTotal += 15;
                    });
                    Live.rest(
                      end: _restEnd!,
                      exercise: _restEx,
                      next: _restSet,
                    );
                  },
                  child: Text(tr('+15 s'), style: t.body(color: t.accent)),
                ),
              IconButton(
                onPressed: _stopRest,
                tooltip: go ? tr('Close') : tr('Skip rest'),
                icon: Icon(
                  go ? Icons.close_rounded : Icons.skip_next_rounded,
                  color: fg,
                ),
              ),
            ],
          ),
          if (_offerLock && !go)
            Row(
              children: [
                const SizedBox(width: 4),
                Icon(Icons.lock_clock_outlined, size: 20, color: t.ink2),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('Lock-screen countdown?'), style: t.sec())),
                TextButton(
                  onPressed: _allowLock,
                  child: Text(tr('Turn on'), style: t.body(color: t.accent)),
                ),
                IconButton(
                  onPressed: () {
                    widget.store.dismissHint(_lockHint);
                    setState(() => _offerLock = false);
                  },
                  tooltip: tr('No thanks'),
                  icon: Icon(Icons.close_rounded, size: 20, color: t.ink2),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final t = Daur.of(context);
    final s = widget.store;
    final day = s.gymDay,
        list = s.dayExercises; // push / pull / legs: only today's exercises
    final done = list.where(s.exerciseDone).length;
    // the one to do now: started but not finished, else the first left
    final left = list.where((e) => !s.exerciseDone(e));
    final current =
        left.where((e) => s.setsToday(e).isNotEmpty).firstOrNull ??
        left.firstOrNull;
    final cardioMin = s.cardio.fold(0, (a, c) => a + c.seconds) ~/ 60;
    final cardioKm = s.cardio.fold(0.0, (a, c) => a + c.km);

    // the rest bar floats above the tab bar: in the thumb zone, and the list doesn't jump
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  _restEnd == null ? 32 : (_offerLock ? 170 : 120),
                ),
                children: [
                  Row(
                    children: [
                      const BackArrow(),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Workout'), style: t.title()),
                            // the rule is 3–5 sessions a week, not every day: say where the week stands
                            Text(
                              s.gymToday
                                  ? tr('Session {0} this week', [s.gymThisWeek])
                                  : s.gymThisWeek >= 5
                                  ? tr('{0} sessions this week · rest day', [s.gymThisWeek])
                                  : tr('{0} of 3–5 sessions this week', [s.gymThisWeek]),
                              style: t.meta(),
                            ),
                          ],
                        ),
                      ),
                      MoreButton([
                        MenuItem(
                          tr('Clear today'),
                          s.clearGymTicks,
                          destructive: true,
                        ),
                        MenuItem(tr('Restore default list'), s.restoreGym),
                      ]),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // the split: today's day is picked from the rotation; tap another to switch
                  Segments<String>(
                    items: [
                      for (final d in Store.splitDays) (d, tr(d), dayIcon(d)),
                    ],
                    value: day,
                    onChanged: s.pickGymDay,
                  ),
                  const SizedBox(height: 12),
                  _SessionCard(store: s, day: day, list: list, done: done),
                  if (list.isNotEmpty && done < list.length) ...[
                    const SizedBox(height: 10),
                    Cta(
                      label: s.setsDoneOn(list) == 0
                          ? tr('Start session')
                          : tr('Continue session'),
                      onTap: () => openSession(context, s),
                    ),
                  ],
                  SectionHead(tr('Exercises')),
                  for (final (i, ex) in list.indexed)
                    Padding(
                      key: ValueKey(
                        '$day$ex',
                      ), // a new day slides its list in again
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SlideIn(
                        i: i,
                        child: _ExerciseCard(
                          store: s,
                          ex: ex,
                          index: i,
                          current: ex == current && s.setsToday(ex).isNotEmpty,
                          onLogNext: () => _logNext(ex),
                        ),
                      ),
                    ),
                  _AddExercise(store: s),
                  SectionHead(tr('Cardio')),
                  Panel(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) => TreadmillScreen(store: s),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Row(
                      children: [
                        const IconDisc(Icons.directions_walk_rounded, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('Treadmill'), style: t.body()),
                              Text(
                                s.cardio.isEmpty
                                    ? tr('Optional · 20–30 min')
                                    : tr('{0} min · {1} km today', [cardioMin, cardioKm.toStringAsFixed(2)]),
                                style: t.sec(),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: t.ink2),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Tip(
                    Icons.fitness_center_rounded,
                    tr('Keep the muscle, lose the fat'),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: AnimatedSwitcher(
                duration: reduceMotion(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, .6),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                child: _restEnd == null ? const SizedBox.shrink() : _restBar(t),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The session so far: exercises, sets and kilos moved, over one bar per set. The last exercise
/// throws confetti.
class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.store,
    required this.day,
    required this.list,
    required this.done,
  });
  final Store store;
  final String day;
  final List<String> list;
  final int done;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final sets = s.setsDoneOn(list), planned = s.setsPlannedOn(list);
    var volume = 0.0;
    for (final ex in list) {
      if (s.plan(ex).timed) continue;
      for (final x in s.setsToday(ex)) {
        volume += x.reps * x.kg;
      }
    }
    final all = list.isNotEmpty && done == list.length;
    Widget stat(String value, String of, String label) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Odometer(
                  text: value,
                  style: t.x(28, weight: FontWeight.w800),
                ),
                Text(of, style: t.sec()),
              ],
            ),
          ),
          Text(label, style: t.meta()),
        ],
      ),
    );
    return Confetti(
      burst: all,
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(tr('{0} day', [tr(day)]), style: t.head())),
                if (all)
                  Pop(
                    trigger: done,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
                      decoration: BoxDecoration(
                        color: t.accentSoft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_rounded, size: 18, color: t.accent),
                          const SizedBox(width: 4),
                          Text(tr('Done'), style: t.sec(t.accent)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (s.gymBy.isNotEmpty)
              Text(tr('Workout from {0}', [s.gymBy]), style: t.meta()),
            const SizedBox(height: 12),
            Row(
              children: [
                stat('$done', ' / ${list.length}', tr('Exercises')),
                const SizedBox(width: 12),
                stat('$sets', ' / $planned', tr('Sets')),
                const SizedBox(width: 12),
                stat(thousands(volume.round()), tr(' kg'), tr('Volume')),
              ],
            ),
            const SizedBox(height: 14),
            StepBar(n: planned, done: sets),
          ],
        ),
      ),
    );
  }
}

/// One exercise: its plan, and a button per set. The one with a + logs the next set at the plan;
/// the card opens it for other reps or weight.
class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.store,
    required this.ex,
    required this.index,
    required this.current,
    required this.onLogNext,
  });
  final Store store;
  final String ex;
  final int index;
  final bool current; // its next set gets the solid green button
  final VoidCallback onLogNext;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final p = store.plan(ex);
    final logged = store.setsToday(ex);
    final done = store.exerciseDone(ex);
    final n = math.max(p.sets, logged.length);
    return Panel(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExerciseScreen(store: store, ex: ex, index: index),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Column(
        children: [
          Row(
            children: [
              Stamp(
                on: done,
                child: done
                    ? Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: t.accent,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 22,
                          color: t.onAccent,
                        ),
                      )
                    : IconDisc(
                        p.timed
                            ? Icons.timer_outlined
                            : Icons.fitness_center_rounded,
                        size: 40,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ex, style: t.body(color: done ? t.ink2 : t.ink)),
                    Text(planTextFor(store, ex), style: t.sec()),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: t.ink2),
            ],
          ),
          const SizedBox(height: 10),
          // up to four sets a row, so every button stays wide enough to hit mid-workout
          for (var from = 0; from < n; from += 4)
            Padding(
              padding: EdgeInsets.only(top: from == 0 ? 0 : 6),
              child: Row(
                children: [
                  for (var k = from; k < from + (n > 4 ? 4 : n); k++) ...[
                    if (k > from) const SizedBox(width: 6),
                    Expanded(
                      child: k >= n
                          ? const SizedBox.shrink()
                          : _SetButton(
                              label: k < logged.length
                                  ? '${logged[k].reps}${p.timed ? tr(' s') : ''}'
                                  : tr('Set {0}', [k + 1]),
                              state: k < logged.length
                                  ? _SetState.done
                                  : done
                                  ? _SetState.skipped
                                  : k == logged.length
                                  ? current
                                        ? _SetState.next
                                        : _SetState.ready
                                  : _SetState.todo,
                              onTap: !done && k >= logged.length
                                  ? onLogNext
                                  : null,
                              semantics: k < logged.length
                                  ? tr('Set {0} done', [k + 1])
                                  : tr('Log set {0} of {1}', [logged.length + 1, ex]),
                            ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum _SetState { done, next, ready, todo, skipped }

class _SetButton extends StatelessWidget {
  const _SetButton({
    required this.label,
    required this.state,
    required this.onTap,
    required this.semantics,
  });
  final String label, semantics;
  final _SetState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final (bg, fg) = switch (state) {
      _SetState.done => (t.accentSoft, t.accent),
      _SetState.next => (t.accent, t.onAccent),
      _SetState.ready => (t.accentSoft, t.accent),
      _ => (t.faint, t.ink2),
    };
    final icon = switch (state) {
      _SetState.done => Icons.check_rounded,
      _SetState.next || _SetState.ready => Icons.add_rounded,
      _SetState.skipped => Icons.remove_rounded,
      _SetState.todo => null,
    };
    return Semantics(
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: Press(
        scale: .93,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // a logged set stamps down
          child: Stamp(
            on: state == _SetState.done,
            child: AnimatedContainer(
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(Daur.rInner),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 18, color: fg),
                      const SizedBox(width: 4),
                    ],
                    Text(label, style: t.x(15, color: fg)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddExercise extends StatefulWidget {
  const _AddExercise({required this.store});
  final Store store;
  @override
  State<_AddExercise> createState() => _AddExerciseState();
}

class _AddExerciseState extends State<_AddExercise> {
  final _c = TextEditingController();

  void _add() {
    widget.store.addExercise(_c.text);
    _c.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return TextField(
      controller: _c,
      maxLength: 60,
      style: t.body(weight: FontWeight.w400),
      onSubmitted: (_) => _add(),
      decoration: InputDecoration(
        hintText: tr('Add an exercise, e.g. Leg curl'),
        hintStyle: t.sec(),
        counterText: '',
        prefixIcon: Icon(Icons.add_rounded, color: t.accent),
        suffixIcon: IconButton(
          onPressed: _add,
          tooltip: tr('Add exercise'),
          icon: Icon(Icons.check_rounded, color: t.accent),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Daur.rCard),
          borderSide: BorderSide(color: t.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Daur.rCard),
          borderSide: BorderSide(color: t.accent, width: 2),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
}
