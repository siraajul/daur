import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'adaptive.dart';
import 'gym.dart';
import 'motion.dart';
import 'live.dart';
import 'plan.dart';
import 'progress.dart' show ProgressScreen;
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, niceDate;
import 'ui.dart';
import 'visuals.dart';

String clock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Log one exercise set by set: reps (or seconds) and weight steppers, last session, rest between sets.
class ExerciseScreen extends StatefulWidget {
  const ExerciseScreen({
    super.key,
    required this.store,
    required this.ex,
    required this.index,
  });
  final Store store;
  final String ex;
  final int index;
  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen> {
  late int reps = widget.store.plan(widget.ex).reps;
  late double kg = widget.store.plan(widget.ex).kg;

  Future<void> _askWeight() async {
    if (await askStartWeight(context, widget.store, widget.ex) && mounted) {
      setState(() => kg = widget.store.plan(widget.ex).kg);
    }
  }

  Future<void> _log() async {
    final s = widget.store, ex = widget.ex, p = s.plan(ex);
    final stepUp = s.logSet(ex, reps, kg);
    final n = s.setsToday(ex).length;
    if (n >= p.sets) {
      // let the last bar fill and the tick land before leaving the screen
      HapticFeedback.heavyImpact();
      final messenger = ScaffoldMessenger.of(context);
      await Future.delayed(
        Duration(milliseconds: reduceMotion(context) ? 0 : 950),
      );
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            stepUp ??
                (s.setsToday(ex).any((x) => x.reps < p.reps)
                    ? tr('A few reps short · same plan next time')
                    : tr('Lighter today · plan stays {0}', [planText(p)])),
          ),
        ),
      );
      return;
    }
    HapticFeedback.mediumImpact();
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => RestScreen(
          ex: ex,
          nextSet: n + 1,
          sets: p.sets,
          next: p.timed ? tr('{0} s hold', [reps]) : tr('{0} reps × {1} kg', [reps, kgText(kg)]),
        ),
      ),
    );
  }

  Future<void> _stop() async {
    final s = widget.store, ex = widget.ex, p = s.plan(ex);
    final n = s.setsToday(ex).length;
    final eased = s.endExercise(ex);
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(eased ?? tr('{0} of {1} sets · same plan next time', [n, p.sets])),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final s = widget.store, ex = widget.ex, p = s.plan(ex);
        final logged = s.setsToday(ex);
        final all = s.exerciseDone(ex); // every set in, or stopped early
        final stopped = all && logged.length < p.sets;
        final last = s.lastSession(ex);
        final noKg = s.needsWeight(
          ex,
        ); // first time: the weight comes from them
        String setText(SetLog x) => p.timed
            ? tr('{0} s hold', [x.reps])
            : tr('{0} reps × {1} kg', [x.reps, kgText(x.kg)]);

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      PageHeader(
                        ex,
                        sub:
                            tr('{0} · {1} of {2} · {3}{4}', [tr(s.splitDayOf(ex)), widget.index + 1, s.exercisesOn(s.splitDayOf(ex)).length, noKg ? '' : tr('plan '), planTextFor(s, ex)]),
                        actions: [
                          MoreButton(tooltip: tr('Move or remove'), [
                            for (final d in Store.splitDays)
                              if (d != s.splitDayOf(ex))
                                MenuItem(
                                  tr('Move to {0} day', [tr(d)]),
                                  () => s.moveExercise(ex, d),
                                ),
                            MenuItem(
                              tr('Remove from the list'),
                              destructive: true,
                              () async {
                                final ok = await confirmPop(
                                  context,
                                  tr('Remove {0}?', [ex]),
                                  tr('Its history stays. Add it back any time.'),
                                  tr('Remove'),
                                  destructive: true,
                                );
                                if (ok && context.mounted) {
                                  s.removeExercise(ex);
                                  Navigator.pop(context);
                                }
                              },
                            ),
                          ]),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                if (!all) Text(tr('Set '), style: t.x(22)),
                                Odometer(
                                  text: all
                                      ? '${logged.length}'
                                      : '${logged.length + 1}',
                                  style: t.x(44, weight: FontWeight.w800),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  all ? tr('sets done') : tr('of {0}', [p.sets]),
                                  style: t.x(18, color: t.ink2),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            StepBar(n: p.sets, done: logged.length),
                            const SizedBox(height: 14),
                            for (
                              var i = 0;
                              i < p.sets || i < logged.length;
                              i++
                            )
                              _line(
                                t,
                                '${i + 1}',
                                i < logged.length
                                    ? setText(logged[i])
                                    : !all && i == logged.length
                                    ? tr('Now')
                                    : noKg
                                    ? tr('{0} reps', [p.reps])
                                    : setText(SetLog(p.reps, p.kg)),
                                i < logged.length
                                    ? tr('done')
                                    : all
                                    ? tr('skipped')
                                    : i == logged.length
                                    ? ''
                                    : tr('planned'),
                                now: !all && i == logged.length,
                                done: i < logged.length,
                              ),
                          ],
                        ),
                      ),
                      if (!all) ...[
                        const SizedBox(height: 10),
                        Panel(
                          padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                          child: Column(
                            children: [
                              NumberStepper(
                                label: p.timed ? tr('Seconds') : tr('Reps'),
                                sub: tr('planned {0}', [p.reps]),
                                value: '$reps',
                                onMinus: () => setState(
                                  () => reps = (reps - (p.timed ? 5 : 1)).clamp(
                                    1,
                                    600,
                                  ),
                                ),
                                onPlus: () =>
                                    setState(() => reps += p.timed ? 5 : 1),
                              ),
                              if (!p.timed && !noKg) ...[
                                Divider(height: 1, color: t.rule),
                                NumberStepper(
                                  label: tr('Weight'),
                                  sub: tr('2.5 kg steps'),
                                  value: kgText(kg),
                                  unit: tr('kg'),
                                  onMinus: () => setState(
                                    () => kg = (kg - 2.5).clamp(0, 500),
                                  ),
                                  onPlus: () => setState(() => kg += 2.5),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (last != null)
                        _fact(
                          t,
                          Icons.history_rounded,
                          tr('Last time, {0}: {1} × '
                          '{2}', [niceDate(DateTime.parse(last.$1)), last.$2.length, p.timed ? tr('{0} s', [last.$2.last.reps]) : tr('{0} at {1} kg', [last.$2.last.reps, kgText(last.$2.last.kg)])]),
                        ),
                      // since the first session ever (Progress → Strength has them all)
                      for (final r in s.strength.where((r) => r.ex == ex))
                        _fact(
                          t,
                          Icons.trending_up_rounded,
                          tr('Since you started: {0} → {1}', [ProgressScreen.amount(r.start, r.unit), ProgressScreen.amount(r.now, r.unit)]),
                        ),
                      if (logged.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () =>
                                stopped ? s.toggleGym(ex) : s.undoSet(ex),
                            icon: Icon(
                              Icons.undo_rounded,
                              size: 18,
                              color: t.accent,
                            ),
                            label: Text(
                              stopped ? tr('Undo stop') : tr('Undo last set'),
                              style: t.sec(t.accent),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: all
                      ? Cta(
                          label: tr('Back to the session'),
                          muted: true,
                          onTap: () => Navigator.pop(context),
                        )
                      : noKg
                      ? Cta(label: tr('Set your weight'), onTap: _askWeight)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Cta(
                              label: tr('Log set {0}', [logged.length + 1]),
                              trailing: p.timed
                                  ? tr('{0} s', [reps])
                                  : tr('{0} × {1} kg', [reps, kgText(kg)]),
                              onTap: _log,
                            ),
                            // no strength left for the rest: end here, honestly
                            if (logged.isNotEmpty)
                              TextButton.icon(
                                onPressed: _stop,
                                icon: Icon(
                                  Icons.stop_circle_outlined,
                                  color: t.ink2,
                                ),
                                label: Text(
                                  tr('Stop at {0} of {1} sets', [logged.length, p.sets]),
                                  style: t.body(),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _fact(Daur t, IconData icon, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: t.ink2),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: t.sec())),
      ],
    ),
  );

  /// One set: tinted while it's the one to do now, ticked once logged.
  Widget _line(
    Daur t,
    String n,
    String text,
    String right, {
    bool now = false,
    bool done = false,
  }) => AnimatedContainer(
    duration: const Duration(milliseconds: 240),
    constraints: const BoxConstraints(minHeight: 48),
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: now ? t.accentSoft : t.accentSoft.withValues(alpha: 0),
      borderRadius: BorderRadius.circular(Daur.rInner),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 32,
          child: Text(n, style: t.x(17, color: now ? t.accent : t.ink2)),
        ),
        Expanded(
          child: Text(
            text,
            style: t.body(
              weight: now ? FontWeight.w600 : FontWeight.w400,
              color: done || now ? t.ink : t.ink2,
            ),
          ),
        ),
        if (done)
          Stamp(
            on: true,
            child: Icon(Icons.check_circle_rounded, size: 22, color: t.accent),
          )
        else
          Text(right, style: t.sec()),
      ],
    ),
  );
}

/// A number with − and + either side: reps, kg, speed.
class NumberStepper extends StatelessWidget {
  const NumberStepper({
    super.key,
    required this.label,
    required this.sub,
    required this.value,
    required this.onMinus,
    required this.onPlus,
    this.unit = '',
  });
  final String label, sub, value, unit;
  final VoidCallback onMinus, onPlus;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    Widget btn(IconData i, VoidCallback f) => RoundAction(
      label: '${i == Icons.add ? tr('More') : tr('Less')} ${label.toLowerCase()}',
      onTap: () {
        f();
        HapticFeedback.selectionClick();
      },
      icon: i,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 72),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: t.body()),
                Text(sub, style: t.meta()),
              ],
            ),
          ),
          btn(Icons.remove, onMinus),
          SizedBox(
            width: 96,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: value, style: t.x(26)),
                  if (unit.isNotEmpty)
                    TextSpan(text: ' $unit', style: t.meta()),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ),
          btn(Icons.add, onPlus),
        ],
      ),
    );
  }
}

/// Rest between sets: the ring empties while the clock runs down. ±15 s; vibrates at zero.
class RestScreen extends StatefulWidget {
  const RestScreen({
    super.key,
    required this.ex,
    required this.nextSet,
    required this.sets,
    required this.next,
  });
  final String ex, next;
  final int nextSet, sets;
  @override
  State<RestScreen> createState() => _RestScreenState();
}

class _RestScreenState extends State<RestScreen> {
  int total = restSeconds;
  late final DateTime _start = DateTime.now();
  late final Timer _timer;
  final _trackKey = GlobalKey();
  bool _buzzed = false;
  final _chalk = ChalkController();

  int get _elapsed => DateTime.now().difference(_start).inSeconds;
  int get _left => (total - _elapsed).clamp(0, 3600);

  void _tick() {
    if (_left == 0 && !_buzzed) {
      _buzzed = true;
      HapticFeedback.vibrate();
      Future.delayed(const Duration(milliseconds: 350), HapticFeedback.vibrate);
      // GO: a burst off the top of the ring
      final box = context.findRenderObject() as RenderBox?;
      final track = _trackKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && track != null) {
        _chalk.kick(
          track.size.topCenter(const Offset(0, 9)),
          count: 30,
          spread: 2.2,
          power: 1,
        );
      }
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    _goLive();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Live.announce(context, tr('The rest timer'), _goLive),
    );
  }

  /// Lock screen / status bar / Dynamic Island countdown, so the phone can go in a pocket.
  void _goLive() => Live.rest(
    end: _start.add(Duration(seconds: total)),
    exercise: widget.ex,
    next: widget.next,
  );

  @override
  void dispose() {
    _timer.cancel();
    Live.end();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final done = _left == 0;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: PageHeader(tr('Rest'), sub: widget.ex, close: true),
            ),
            Expanded(
              child: LayoutBuilder(
                // centred; scrolls on a short phone or with large text
                builder: (context, box) => SingleChildScrollView(
                  clipBehavior: Clip.none, // the chalk flies past the ring
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: box.maxHeight,
                      minWidth: box.maxWidth,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Center(
                          child: SizedBox.square(
                            key: _trackKey,
                            dimension: 268,
                            child: Chalk(
                              controller: _chalk,
                              child: Center(
                                child: Ring(
                                  frac: _left / total,
                                  size: 268,
                                  stroke: 18,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // the last three seconds drop in one by one, then GO lands
                                      _left <= 3
                                          ? CountdownDigit(
                                              left: _left,
                                              style: t.x(
                                                64,
                                                weight: FontWeight.w900,
                                              ),
                                              goStyle: t.x(
                                                64,
                                                weight: FontWeight.w900,
                                                color: t.accent,
                                              ),
                                            )
                                          : Odometer(
                                              text: clock(_left),
                                              style: t.x(
                                                56,
                                                weight: FontWeight.w900,
                                              ),
                                            ),
                                      const SizedBox(height: 8),
                                      Text(
                                        done
                                            ? tr('rest done')
                                            : tr('of {0} rest', [clock(total)]),
                                        style: t.meta(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          tr('Next · set {0} of {1}', [widget.nextSet, widget.sets]),
                          style: t.meta(),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.next,
                          style: t.x(24),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        Wrap(
                          alignment: WrapAlignment.center,
                          runSpacing: 8,
                          children: [
                            for (final d in const [-15, 15])
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: OutlinedButton(
                                  onPressed: () => setState(() {
                                    total = (total + d).clamp(15, 600);
                                    _buzzed = _left == 0 && _buzzed;
                                    _goLive();
                                  }),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: t.ink,
                                    side: BorderSide(color: t.outline),
                                    minimumSize: const Size(88, 48),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    d < 0 ? tr('−15 s') : tr('+15 s'),
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Cta(
                label: tr('Start set {0}', [widget.nextSet]),
                onTap: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Treadmill: live time against 25 min in the ring, distance and kcal under it, speed and incline.
class TreadmillScreen extends StatefulWidget {
  const TreadmillScreen({super.key, required this.store});
  final Store store;
  @override
  State<TreadmillScreen> createState() => _TreadmillScreenState();
}

class _TreadmillScreenState extends State<TreadmillScreen> {
  final _watch = Stopwatch();
  Timer? _timer;
  Duration _lastTick = Duration.zero;
  double _meters = 0, _kcal = 0;

  Store get s => widget.store;

  /// ACSM walking equation (fine for treadmill walking and light jogging).
  /// VO2 (ml/kg/min) = 0.1·v + 1.8·v·grade + 3.5, v in m/min; kcal ≈ 5 per litre O2.
  double _kcalPerSecond() {
    final v = s.treadSpeed * 1000 / 60, grade = s.treadIncline / 100;
    return (0.1 * v + 1.8 * v * grade + 3.5) * s.bodyKg / 1000 * 5 / 60;
  }

  void _tick() {
    final now = _watch.elapsed, dt = (now - _lastTick).inMilliseconds / 1000;
    _lastTick = now;
    setState(() {
      _meters += s.treadSpeed / 3.6 * dt;
      _kcal += _kcalPerSecond() * dt;
    });
    if (now.inSeconds == cardioTargetMin * 60) HapticFeedback.vibrate();
    if (now.inSeconds % 15 == 0)
      _goLive(); // distance on the lock screen stays fresh
  }

  /// Elapsed clock ticks by itself from (now − elapsed); paused freezes it.
  void _goLive() => Live.treadmill(
    startedAt: DateTime.now().subtract(_watch.elapsed),
    paused: !_watch.isRunning,
    elapsedSeconds: _watch.elapsed.inSeconds,
    km: _meters / 1000,
    kcal: _kcal.round(),
  );

  void _toggle() {
    HapticFeedback.mediumImpact();
    if (_watch.isRunning) {
      _tick();
      _watch.stop();
      _timer?.cancel();
    } else {
      _watch.start();
      _lastTick = _watch.elapsed;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
    _goLive();
    if (_watch.isRunning) Live.announce(context, tr('The treadmill'), _goLive);
    setState(() {});
  }

  void _end() {
    if (_watch.isRunning) _tick();
    _watch.stop();
    _timer?.cancel();
    Live.end();
    if (_watch.elapsed.inSeconds >= 30) {
      s.addCardio(
        Cardio(
          _watch.elapsed.inSeconds,
          _meters / 1000,
          _kcal,
          s.treadSpeed,
          s.treadIncline,
        ),
      );
      HapticFeedback.heavyImpact();
    }
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _timer?.cancel();
    Live.end();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final secs = _watch.elapsed.inSeconds;
    final started = secs > 0 || _watch.isRunning;
    return PopScope(
      canPop: !started,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _end(); // back gesture while running: save and close
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: PageHeader(
                  tr('Treadmill'),
                  sub: tr('Cardio · optional, 20–30 min'),
                  close: true,
                  onBack: started ? _end : () => Navigator.pop(context),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                  children: [
                    Center(
                      child: Ring(
                        frac: secs / (cardioTargetMin * 60),
                        size: 232,
                        stroke: 16,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              clock(secs),
                              style: t.x(48, weight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr('of {0}', [clock(cardioTargetMin * 60)]),
                              style: t.sec(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Panel(
                      child: Row(
                        children: [
                          for (final (v, l) in [
                            ((_meters / 1000).toStringAsFixed(2), tr('km')),
                            ('${_kcal.round()}', tr('kcal')),
                            ('${_meters ~/ 400}', tr('laps of 400 m')),
                          ])
                            Expanded(
                              child: Column(
                                children: [
                                  Text(v, style: t.x(24)),
                                  Text(l, style: t.meta()),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Panel(
                      padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                      child: Column(
                        children: [
                          NumberStepper(
                            label: tr('Speed'),
                            sub: s.treadSpeed < 6.5 ? tr('brisk walk') : 'jog',
                            value: s.treadSpeed.toStringAsFixed(1),
                            unit: tr('km/h'),
                            onMinus: () => setState(
                              () => s.setTreadmill(
                                speed: (s.treadSpeed - .1).clamp(1, 16),
                              ),
                            ),
                            onPlus: () => setState(
                              () => s.setTreadmill(
                                speed: (s.treadSpeed + .1).clamp(1, 16),
                              ),
                            ),
                          ),
                          Divider(height: 1, color: t.rule),
                          NumberStepper(
                            label: tr('Incline'),
                            sub: tr('hills burn more'),
                            value: s.treadIncline
                                .toStringAsFixed(1)
                                .replaceFirst('.0', ''),
                            unit: '%',
                            onMinus: () => setState(
                              () => s.setTreadmill(
                                incline: (s.treadIncline - .5).clamp(0, 15),
                              ),
                            ),
                            onPlus: () => setState(
                              () => s.setTreadmill(
                                incline: (s.treadIncline + .5).clamp(0, 15),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    if (started) ...[
                      IconButton.filledTonal(
                        onPressed: _toggle,
                        tooltip: _watch.isRunning ? tr('Pause') : tr('Start'),
                        icon: Icon(
                          _watch.isRunning ? Icons.pause : Icons.play_arrow,
                          color: t.accent,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: t.accentSoft,
                          minimumSize: const Size(56, 56),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: started
                          ? Cta(
                              label: tr('End cardio'),
                              trailing: tr('{0} min', [(secs / 60).round()]),
                              onTap: _end,
                            )
                          : Cta(
                              label: tr('Start treadmill'),
                              trailing:
                                  tr('{0} km/h', [s.treadSpeed.toStringAsFixed(1)]),
                              onTap: _toggle,
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
