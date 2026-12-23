import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'gym.dart' show askStartWeight, kgText, planTextFor;
import 'dau.dart';
import 'live.dart';
import 'moments.dart';
import 'motion.dart';
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, thousands;
import 'ui.dart';
import 'visuals.dart';
import 'workout.dart' show clock;

/// Today's session, led from the first set to the last: one exercise on the screen, one button.
/// Logging a set starts the rest by itself, the rest hands over to the next set, and the last set
/// closes the session with what changes next time. Leaving keeps everything; it carries on later.
class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.store});
  final Store store;
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  Store get s => widget.store;

  late final List<String> _queue = [
    ...s.dayExercises,
  ]; // "Do later" reorders it
  late final String _day = s.gymDay;
  String? _ex; // the exercise on screen; null = the session is over
  int _reps = 0;
  double _kg = 0;
  DateTime? _restEnd;
  int _restTotal = restSeconds;
  String? _said; // how the last exercise ended ("Next time: 42.5 kg")
  final _notes = <String, String>{}; // exercise -> what the next session does
  final _started = DateTime.now();
  DateTime? _ended;
  Timer? _tick;

  int get _left => _restEnd == null
      ? 0
      : (_restEnd!.difference(DateTime.now()).inMilliseconds / 1000)
            .ceil()
            .clamp(0, 3600);

  @override
  void initState() {
    super.initState();
    _ex = _nextOpen();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (_restEnd != null) Live.end();
    super.dispose();
  }

  /// The exercise to do: one already begun, else the first not done.
  String? _nextOpen() {
    final open = _queue.where((e) => !s.exerciseDone(e));
    return open.where((e) => s.setsToday(e).isNotEmpty).firstOrNull ??
        open.firstOrNull;
  }

  /// Today's last set carries on; a new exercise starts at its plan.
  void _load() {
    final ex = _ex;
    if (ex == null) return;
    final p = s.plan(ex), last = s.setsToday(ex).lastOrNull;
    _reps = last?.reps ?? p.reps;
    _kg = last?.kg ?? p.kg;
  }

  void _go(String? ex) => setState(() {
    _ex = ex;
    _load();
    if (ex == null) _ended ??= DateTime.now();
  });

  Future<void> _setWeight() async {
    if (await askStartWeight(context, s, _ex!) && mounted) setState(_load);
  }

  void _log() {
    final ex = _ex!, p = s.plan(ex);
    final msg = s.logSet(ex, _reps, _kg);
    HapticFeedback.mediumImpact();
    if (s.setsToday(ex).length < p.sets) {
      _said = null;
      _rest();
      return;
    }
    if (msg != null) _notes[ex] = msg;
    _closeExercise(msg ?? tr('{0} done', [ex]));
  }

  /// No strength left for the rest of the sets: what was done counts.
  void _stopHere() {
    final ex = _ex!;
    final msg = s.endExercise(ex);
    if (msg != null) _notes[ex] = msg;
    _closeExercise(msg ?? tr('{0} done', [ex]));
  }

  void _closeExercise(String said) {
    final next = _nextOpen();
    if (next == null) {
      HapticFeedback.heavyImpact();
      _endRest();
      _go(null);
      return;
    }
    _said = said;
    _go(next);
    _rest();
  }

  /// The machine is taken: this one moves to the end.
  void _later() {
    final ex = _ex!;
    _queue
      ..remove(ex)
      ..add(ex);
    HapticFeedback.selectionClick();
    _go(_queue.firstWhere((e) => !s.exerciseDone(e)));
  }

  void _undo() {
    s.undoSet(_ex!);
    HapticFeedback.selectionClick();
    setState(_load);
  }

  String get _nextLine {
    final ex = _ex!, p = s.plan(ex);
    if (s.needsWeight(ex)) return tr('{0} reps', [p.reps]);
    return p.timed
        ? tr('{0} s hold', [_reps])
        : _kg == 0
        ? tr('{0} reps', [_reps])
        : tr('{0} × {1} kg', [_reps, kgText(_kg)]);
  }

  void _goLive() => Live.rest(
    end: _restEnd!,
    exercise: _ex!,
    next: tr('Set {0} · {1}', [s.setsToday(_ex!).length + 1, _nextLine]),
  );

  void _rest() {
    setState(() {
      _restTotal = restSeconds;
      _restEnd = DateTime.now().add(const Duration(seconds: restSeconds));
    });
    _goLive();
    Live.announce(context, tr('The rest timer'), () {
      if (_restEnd != null) _goLive();
    });
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_left == 0) {
        HapticFeedback.vibrate();
        Future.delayed(
          const Duration(milliseconds: 350),
          HapticFeedback.vibrate,
        );
        _endRest();
      } else {
        setState(() {});
      }
    });
  }

  void _endRest() {
    _tick?.cancel();
    if (_restEnd != null) Live.end();
    if (mounted) setState(() => _restEnd = null);
  }

  Future<void> _type({required bool kg}) async {
    final timed = s.plan(_ex!).timed;
    final v = await askNumber(
      context,
      kg
          ? tr('Weight')
          : timed
          ? tr('Seconds')
          : tr('Reps'),
      initial: kg ? kgText(_kg) : '$_reps',
      suffix: kg ? tr('kg') : null,
      decimal: kg,
      min: kg ? 0 : 1,
      max: kg ? 500 : 600,
    );
    if (v == null || !mounted) return;
    setState(() => kg ? _kg = v : _reps = v.round());
  }

  /// Everything in the session; tap one to go to it.
  void _list() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final t = Daur.of(ctx);
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(tr('{0} day', [tr(_day)]), style: t.title()),
              ),
              for (final ex in _queue)
                RowLine(
                  icon: s.exerciseDone(ex)
                      ? Icons.check_rounded
                      : s.plan(ex).timed
                      ? Icons.timer_outlined
                      : Icons.fitness_center_rounded,
                  title: ex,
                  sub: s.setsToday(ex).isEmpty
                      ? planTextFor(s, ex)
                      : tr('{0} of {1} sets', [s.setsToday(ex).length, s.plan(ex).sets]),
                  value: ex == _ex ? tr('Now') : null,
                  onTap: s.exerciseDone(ex)
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _endRest();
                          _go(ex);
                        },
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final ex = _ex, resting = _restEnd != null;
    return Scaffold(
      body: SafeArea(
        child: _queue.isEmpty
            ? _empty(t)
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: tr('Close, keeps your sets'),
                          icon: Icon(Icons.close_rounded, color: t.ink),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Text(
                            tr('{0} day', [tr(_day)]),
                            style: t.body(),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        IconButton(
                          tooltip: tr('All exercises'),
                          icon: Icon(Icons.list_rounded, color: t.ink),
                          onPressed: ex == null ? null : _list,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: StepBar(
                      n: s.setsPlannedOn(_queue),
                      done: ex == null
                          ? s.setsPlannedOn(_queue)
                          : s.setsDoneOn(_queue),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: reduceMotion(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 360),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(.08, 0),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(
                          ex == null
                              ? 'end'
                              : '$ex${s.setsToday(ex).length}$resting',
                        ),
                        child: ex == null
                            ? _end(t)
                            : resting
                            ? _restView(t, ex)
                            : _setView(t, ex),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _empty(Daur t) => Column(
    children: [
      Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: PageHeader(tr('Gym'), close: true),
      ),
      Expanded(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              tr('No exercises on {0} day. Add some in Plan, under Workout.', [tr(_day)]),
              style: t.body(),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ],
  );

  /// Scrolls when large text needs it, else fills the screen with [bottom] at the thumb.
  Widget _page(List<Widget> top, List<Widget> bottom) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(children: top),
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Column(children: bottom),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _setView(Daur t, String ex) {
    final p = s.plan(ex), n = s.setsToday(ex).length;
    final ask = s.needsWeight(ex), last = s.lastSession(ex);
    final quiet = TextButton.styleFrom(
      foregroundColor: t.ink,
      minimumSize: const Size(0, 48),
    );
    return _page(
      [
        Text(
          tr('Set {0} of {1}', [n + 1, p.sets]),
          style: t.body(color: t.accent, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          ex,
          style: t.x(28, weight: FontWeight.w800),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          last == null
              ? tr('First time on this one')
              : tr('Last time {0}{1}', [last.$2.map((x) => p.timed ? tr('{0} s', [x.reps]) : '${x.reps} × ${kgText(x.kg)}').join(', '), p.timed ? '' : tr(' kg')]),
          style: t.sec(),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        RollDial(
          label: p.timed ? tr('Seconds') : tr('Reps'),
          value: '$_reps',
          onTap: () => _type(kg: false),
          onMinus: () =>
              setState(() => _reps = (_reps - (p.timed ? 5 : 1)).clamp(1, 600)),
          onPlus: () =>
              setState(() => _reps = (_reps + (p.timed ? 5 : 1)).clamp(1, 600)),
        ),
        if (!p.timed && !ask) ...[
          const SizedBox(height: 10),
          RollDial(
            label: tr('kg'),
            value: kgText(_kg),
            onTap: () => _type(kg: true),
            onMinus: () =>
                setState(() => _kg = (_kg - 2.5).clamp(0, 500).toDouble()),
            onPlus: () =>
                setState(() => _kg = (_kg + 2.5).clamp(0, 500).toDouble()),
          ),
        ],
        if (ask) ...[
          const SizedBox(height: 16),
          Text(
            tr('Pick a weight you can lift {0} times with good form. Daur raises it from there.', [p.reps]),
            style: t.sec(),
            textAlign: TextAlign.center,
          ),
        ],
      ],
      [
        // above, so the green button sits where it does on every other screen
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            if (n > 0) ...[
              TextButton(
                onPressed: _undo,
                style: quiet,
                child: Text(tr('Undo last set')),
              ),
              TextButton(
                onPressed: _stopHere,
                style: quiet,
                child: Text(tr('Stop at {0} {1}', [n, n == 1 ? tr('set') : tr('sets')])),
              ),
            ] else if (_queue.where((e) => !s.exerciseDone(e)).length > 1)
              TextButton(
                onPressed: _later,
                style: quiet,
                child: Text(tr('Machine taken? Do it later')),
              ),
          ],
        ),
        const SizedBox(height: 4),
        ask
            ? Cta(label: tr('Set your weight'), onTap: _setWeight)
            : Cta(
                label: tr('Done, log set {0}', [n + 1]),
                trailing: _nextLine,
                onTap: _log,
              ),
      ],
    );
  }

  Widget _restView(Daur t, String ex) {
    final n = s.setsToday(ex).length;
    return _page(
      [
        if (_said != null) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
            decoration: BoxDecoration(
              color: t.accentSoft,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_rounded, size: 18, color: t.accent),
                const SizedBox(width: 6),
                Flexible(child: Text(_said!, style: t.sec(t.accent))),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ] else
          const SizedBox(height: 24),
        Ring(
          frac: _left / _restTotal,
          size: 232,
          stroke: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('Rest'), style: t.sec()),
              const SizedBox(height: 4),
              Odometer(
                text: clock(_left),
                style: t.x(52, weight: FontWeight.w800),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Text(
          n == 0
              ? tr('Next exercise')
              : tr('Next · set {0} of {1}', [n + 1, s.plan(ex).sets]),
          style: t.sec(),
        ),
        const SizedBox(height: 4),
        Text(ex, style: t.x(22), textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(_nextLine, style: t.body(color: t.ink2)),
      ],
      [
        Row(
          children: [
            Expanded(
              child: Cta(
                label: tr('+15 s'),
                muted: true,
                onTap: () => setState(() {
                  _restEnd = _restEnd!.add(const Duration(seconds: 15));
                  _restTotal += 15;
                  _goLive();
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: Cta(label: tr('Start now'), onTap: _endRest),
            ),
          ],
        ),
      ],
    );
  }

  Widget _end(Daur t) {
    var volume = 0.0;
    for (final ex in _queue) {
      if (s.plan(ex).timed) continue;
      for (final x in s.setsToday(ex)) {
        volume += x.reps * x.kg;
      }
    }
    final min = (_ended ?? DateTime.now()).difference(_started).inMinutes;
    return Confetti(
      burst: true,
      onShow: true,
      child: _page(
        [
          const SizedBox(height: 12),
          PopOut(
            center: const Dau(mood: DauMood.cheer, size: 128),
            items: [
              (Icons.done_all_rounded, tr('{0} sets', [s.setsDoneOn(_queue)])),
              if (volume > 0)
                (
                  Icons.fitness_center_rounded,
                  tr('{0} kg lifted', [thousands(volume.round())]),
                ),
              if (min > 0) (Icons.timer_outlined, tr('{0} min', [min])),
            ],
          ),
          const SizedBox(height: 20),
          Text(tr('{0} day done', [tr(_day)]), style: t.x(30, weight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            tr('Session {0} of {1} this week', [s.gymThisWeek, s.gymDays.length]),
            style: t.sec(),
          ),
          if (_notes.isNotEmpty) ...[
            SectionHead(tr('Next time')),
            RowGroup(
              children: [
                for (final e in _notes.entries)
                  RowLine(
                    icon: Icons.trending_up_rounded,
                    title: e.key,
                    sub: e.value,
                  ),
              ],
            ),
          ],
        ],
        [Cta(label: tr('Back to today'), onTap: () => Navigator.pop(context))],
      ),
    );
  }
}
