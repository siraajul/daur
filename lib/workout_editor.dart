import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'adaptive.dart';
import 'cloud.dart';
import 'coaching.dart' show SoftButton;
import 'gym.dart' show dayIcon, kgText, planText;
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta;
import 'ui.dart';
import 'visuals.dart';
import 'workout.dart' show NumberStepper;

/// A workout: each split day's exercises and their plans, in order.
typedef Workout = Map<String, List<(String, ExPlan)>>;

/// From [Store.workout]'s JSON shape (days of [name, sets, reps, kg, timed]).
Workout workoutFrom(Map w) => {
  for (final d in Store.splitDays)
    d: [
      for (final x in w[d] as List? ?? const [])
        (
          x[0] as String,
          ExPlan(
            (x[1] as num).toInt(),
            (x[2] as num).toInt(),
            (x[3] as num).toDouble(),
            timed: x[4] == true,
          ),
        ),
    ],
};

Map<String, List<List<Object>>> workoutJson(Workout w) => {
  for (final e in w.entries)
    e.key: [
      for (final (n, p) in e.value) [n, p.sets, p.reps, p.kg, p.timed],
    ],
};

/// What changed between two workouts, in words ("Push: Dips added", "Legs: Leg press 4 × 10 · 130 kg").
List<String> workoutChanges(Workout before, Workout after) {
  bool same(ExPlan a, ExPlan b) =>
      a.sets == b.sets &&
      a.reps == b.reps &&
      a.kg == b.kg &&
      a.timed == b.timed;
  final out = <String>[];
  for (final d in Store.splitDays) {
    final b = {
      for (final (n, p) in before[d] ?? const <(String, ExPlan)>[]) n: p,
    };
    final a = {
      for (final (n, p) in after[d] ?? const <(String, ExPlan)>[]) n: p,
    };
    for (final n in a.keys) {
      if (!b.containsKey(n)) {
        out.add('$d: $n added');
      } else if (!same(b[n]!, a[n]!)) {
        out.add('$d: $n ${planText(a[n]!)}');
      }
    }
    for (final n in b.keys) {
      if (!a.containsKey(n)) out.add('$d: $n removed');
    }
    // the exercises in both, in another order
    if (a.keys.where(b.containsKey).join('\n') !=
        b.keys.where(a.containsKey).join('\n')) {
      out.add('$d: new order');
    }
  }
  return out;
}

/// The trainer writes someone's workout: push / pull / legs, each exercise's sets, reps and kg.
/// It lands on their phone with Undo, and their plans step up from there as usual.
class WorkoutEditor extends StatefulWidget {
  const WorkoutEditor({
    super.key,
    required this.owner,
    required this.ownerName,
    required this.initial,
  });
  final String owner, ownerName;
  final Workout initial;
  @override
  State<WorkoutEditor> createState() => _WorkoutEditorState();
}

class _WorkoutEditorState extends State<WorkoutEditor> {
  late final Workout _w = {
    for (final d in Store.splitDays) d: [...?widget.initial[d]],
  };
  String _day = Store.splitDays.first;
  bool _saving = false;

  List<String> get _changes => workoutChanges(widget.initial, _w);

  Future<void> _edit([int? i]) async {
    final list = _w[_day]!;
    final name = i == null ? '' : list[i].$1;
    final r = await Navigator.push<(String, String, ExPlan)>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ExerciseEdit(
          day: _day,
          name: name,
          plan: i == null ? newExercisePlan : list[i].$2,
          taken: {
            for (final l in _w.values)
              for (final (n, _) in l)
                if (n != name) n.toLowerCase(),
          },
        ),
      ),
    );
    if (r == null) return;
    final (day, n, p) = r;
    setState(() {
      if (i != null) list.removeAt(i);
      i != null && day == _day ? list.insert(i, (n, p)) : _w[day]!.add((n, p));
    });
  }

  Future<void> _send() async {
    setState(() => _saving = true);
    final msg = await Cloud.instance.saveWorkout(
      widget.owner,
      workoutJson(_w),
      _changes,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('Sent to {0}', [widget.ownerName]))));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final changes = _changes, list = _w[_day]!;
    final empty = _w.values.every((l) => l.isEmpty);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                buildDefaultDragHandles: false,
                onReorderStart: (_) => HapticFeedback.selectionClick(),
                onReorderItem: (from, to) =>
                    setState(() => list.insert(to, list.removeAt(from))),
                // the card in hand lifts a little
                proxyDecorator: (child, _, a) => AnimatedBuilder(
                  animation: a,
                  child: child,
                  builder: (context, child) => Transform.scale(
                    scale:
                        1 +
                        (MediaQuery.disableAnimationsOf(context)
                            ? 0
                            : .03 * a.value),
                    child: child,
                  ),
                ),
                header: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(tr('Workout'), sub: widget.ownerName),
                    const SizedBox(height: 14),
                    Segments<String>(
                      items: [
                        for (final d in Store.splitDays)
                          (d, '${tr(d)} · ${_w[d]!.length}', dayIcon(d)),
                      ],
                      value: _day,
                      onChanged: (d) => setState(() => _day = d),
                    ),
                    const SizedBox(height: 14),
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          child: Row(
                            children: [
                              IconDisc(dayIcon(_day), size: 40),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  tr('Nothing on {0} day yet.', [tr(_day)]),
                                  style: t.sec(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                footer: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SoftButton(
                      icon: Icons.add_rounded,
                      label: tr('Exercise on {0} day', [tr(_day)]),
                      onTap: _edit,
                    ),
                    if (changes.isNotEmpty) ...[
                      SectionHead(tr('What you changed')),
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (i, c) in changes.indexed)
                              Padding(
                                padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                                child: Text(changeLine(c), style: t.sec(t.ink)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                itemCount: list.length,
                itemBuilder: (context, i) => Padding(
                  key: ValueKey(list[i].$1),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ExerciseCard(
                    index: i,
                    name: list[i].$1,
                    plan: list[i].$2,
                    onTap: () => _edit(i),
                    onRemove: () => setState(() => list.removeAt(i)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Cta(
                label: changes.isEmpty
                    ? tr('No changes yet')
                    : tr('Send to {0}', [widget.ownerName.split(' ').first]),
                trailing: changes.isEmpty
                    ? null
                    : '${changes.length} ${changes.length == 1 ? tr('change') : tr('changes')}',
                muted: changes.isEmpty || empty,
                onTap: changes.isEmpty || empty || _saving ? null : _send,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One exercise in the day: a handle to drag it, its sets, reps and kg as figures, and remove.
/// Tap for the numbers.
class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.index,
    required this.name,
    required this.plan,
    required this.onTap,
    required this.onRemove,
  });
  final int index;
  final String name;
  final ExPlan plan;
  final VoidCallback onTap, onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(0, 12, 4, 14),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Semantics(
              label: tr('Drag to move {0}', [name]),
              child: SizedBox(
                width: 46,
                height: 56,
                child: Icon(Icons.drag_indicator_rounded, color: t.ink2),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: t.body()),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (value, label) in [
                      ('${plan.sets}', tr('sets')),
                      ('${plan.reps}', plan.timed ? tr('seconds') : tr('reps')),
                      if (!plan.timed)
                        plan.kg > 0
                            ? (kgText(plan.kg), tr('kg'))
                            : ('–', tr('bodyweight')),
                    ])
                      Expanded(child: Figure(value, label, size: 20)),
                    if (plan.timed) const Expanded(child: SizedBox.shrink()),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Remove {0}', [name]),
            icon: Icon(Icons.close_rounded, color: t.ink2),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// One exercise: its name, day, sets, and reps (or seconds for a hold) and kg.
class _ExerciseEdit extends StatefulWidget {
  const _ExerciseEdit({
    required this.day,
    required this.name,
    required this.plan,
    required this.taken,
  });
  final String day, name;
  final ExPlan plan;
  final Set<String> taken; // other exercises' names, lower case
  @override
  State<_ExerciseEdit> createState() => _ExerciseEditState();
}

class _ExerciseEditState extends State<_ExerciseEdit> {
  late final _name = TextEditingController(text: widget.name);
  late String _day = widget.day;
  late int _sets = widget.plan.sets, _reps = widget.plan.reps;
  late double _kg = widget.plan.kg;
  late bool _timed = widget.plan.timed;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final n = _name.text.trim();
    if (n.isEmpty) return setState(() => _error = tr('Give it a name'));
    if (widget.taken.contains(n.toLowerCase()))
      return setState(() => _error = tr('{0} is already in the workout', [n]));
    Navigator.pop(context, (
      _day,
      n,
      ExPlan(_sets, _reps, _timed ? 0.0 : _kg, timed: _timed),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  PageHeader(
                    widget.name.isEmpty ? tr('New exercise') : widget.name,
                    close: true,
                  ),
                  const SizedBox(height: 14),
                  Panel(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: TextField(
                      controller: _name,
                      autofocus: widget.name.isEmpty,
                      maxLength: 60,
                      style: t.x(20),
                      cursorColor: t.accent,
                      textCapitalization: TextCapitalization.sentences,
                      // a new hold (plank, wall sit) counts seconds, like the gym list does
                      onChanged: widget.name.isEmpty
                          ? (v) {
                              final p = planForNew(v);
                              if (p.timed != _timed) {
                                setState(() {
                                  _timed = p.timed;
                                  _reps = p.reps;
                                });
                              }
                            }
                          : null,
                      decoration: InputDecoration(
                        hintText: tr('Name, e.g. Incline dumbbell press'),
                        hintStyle: t.sec(),
                        counterText: '',
                        errorText: _error,
                        errorStyle: t.sec(t.alert),
                        border: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Segments<String>(
                    items: [
                      for (final d in Store.splitDays) (d, tr(d), dayIcon(d)),
                    ],
                    value: _day,
                    onChanged: (d) => setState(() => _day = d),
                  ),
                  const SizedBox(height: 10),
                  Panel(
                    padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                    child: Column(
                      children: [
                        NumberStepper(
                          label: tr('Sets'),
                          sub: tr('rest {0} s between', [restSeconds]),
                          value: '$_sets',
                          onMinus: () =>
                              setState(() => _sets = (_sets - 1).clamp(1, 10)),
                          onPlus: () =>
                              setState(() => _sets = (_sets + 1).clamp(1, 10)),
                        ),
                        const Divider(height: 1),
                        NumberStepper(
                          label: _timed ? tr('Seconds') : tr('Reps'),
                          sub: _timed ? tr('5 s steps') : tr('each set'),
                          value: '$_reps',
                          onMinus: () => setState(
                            () => _reps = (_reps - (_timed ? 5 : 1)).clamp(
                              1,
                              600,
                            ),
                          ),
                          onPlus: () => setState(
                            () => _reps = (_reps + (_timed ? 5 : 1)).clamp(
                              1,
                              600,
                            ),
                          ),
                        ),
                        if (!_timed) ...[
                          const Divider(height: 1),
                          NumberStepper(
                            label: tr('Weight'),
                            sub: _kg == 0 ? tr('bodyweight') : tr('2.5 kg steps'),
                            value: kgText(_kg),
                            unit: tr('kg'),
                            onMinus: () =>
                                setState(() => _kg = (_kg - 2.5).clamp(0, 500)),
                            onPlus: () =>
                                setState(() => _kg = (_kg + 2.5).clamp(0, 500)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: SwitchListTile.adaptive(
                      contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                      title: Text(tr('A hold, in seconds'), style: t.body()),
                      subtitle: Text(
                        tr('plank, wall sit, dead hang'),
                        style: t.meta(),
                      ),
                      value: _timed,
                      onChanged: (v) => setState(() {
                        _timed = v;
                        _reps = v ? 30 : 10;
                      }),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Cta(
                label: tr('Done'),
                trailing: planText(
                  ExPlan(_sets, _reps, _timed ? 0 : _kg, timed: _timed),
                ),
                onTap: _done,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
