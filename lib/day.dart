import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'plan.dart';
import 'store.dart';
import 'visuals.dart' show mealIcon;

/// Where a step of the day stands: done, let go (skipped or fasted), its time has come, or later.
enum DayState { done, passed, due, later }

/// One step of the day: a meal, the weigh-in, last night's sleep, the gym session, the walk, and on
/// a day over the target, burning some of it off.
class DayStep {
  const DayStep({
    required this.id,
    required this.icon,
    required this.at,
    required this.time,
    required this.title,
    required this.state,
    this.end,
    this.meal,
    this.running = false,
  });
  final String id; // 'sleep', 'weigh', 'gym', 'burn', 'walk', or the meal's id
  final IconData icon;
  final int at; // minutes after midnight it belongs at
  final int? end; // when a meal's window closes
  final String time, title; // time as shown: '13:00', 'Morning'
  final DayState state;
  final Meal? meal;
  final bool running; // a gym session with sets in it, not finished yet

  bool get open => state == DayState.due || state == DayState.later;
}

int _minutes(String hhmm) {
  final p = hhmm.trim().split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

const _noon = 12 * 60, _walkAt = 21 * 60;

/// The day from waking to sleep, in the order it happens. The gym is only there on a training day,
/// or once a session has been started.
List<DayStep> dayPlan(Store s, DateTime now, {int? steps}) {
  final t = now.hour * 60 + now.minute;
  DayState state(String id, int at, bool done) => done
      ? DayState.done
      : s.isPassed(id)
      ? DayState.passed
      : t >= at
      ? DayState.due
      : DayState.later;

  final walked = steps ?? s.stepsToday;
  final list = s.dayExercises;
  final trained = s.gymToday;
  final gymOver = trained && (s.isPassed('gym') || list.every(s.exerciseDone));
  final out = [
    DayStep(
      id: 'sleep',
      icon: Icons.bedtime_outlined,
      at: 4 * 60,
      time: tr('Morning'),
      title: tr('Last night\'s sleep'),
      state: state('sleep', 4 * 60, s.sleepMin != null),
    ),
    DayStep(
      id: 'weigh',
      icon: Icons.monitor_weight_outlined,
      at: 4 * 60 + 1,
      time: tr('Morning'),
      title: tr('Weigh in'),
      state: state('weigh', 4 * 60 + 1, s.weighedToday),
    ),
    for (final m in meals)
      () {
        final w = m.window.split('–');
        final at = _minutes(w.first);
        return DayStep(
          id: m.id,
          icon: mealIcon(m.id),
          at: at,
          end: _minutes(w.last),
          time: w.first,
          title: tr(m.name),
          meal: m,
          state: s.done.containsKey(m.id)
              ? DayState.done
              : s.skipped.contains(m.id) || s.fasted(m)
              ? DayState.passed
              : t >= at
              ? DayState.due
              : DayState.later,
        );
      }(),
    if (s.gymDayToday || trained)
      DayStep(
        id: 'gym',
        icon: Icons.fitness_center_rounded,
        at: s.gymHour * 60,
        time: '${s.gymHour.toString().padLeft(2, '0')}:00',
        title: tr('{0} day', [tr(s.gymDay)]),
        state: state('gym', s.gymHour * 60, gymOver),
        running: trained && !gymOver,
      ),
    // only on a day over the target; it can be done at any hour
    if (s.overToday)
      DayStep(
        id: 'burn',
        icon: Icons.local_fire_department_rounded,
        at: _walkAt - 1,
        time: tr('Any time'),
        title: s.burnAsk == 0 ? tr('Burned it off') : tr('Burn off {0} kcal', [s.burnAsk]),
        state: state('burn', 0, s.burnAsk == 0),
      ),
    DayStep(
      id: 'walk',
      icon: Icons.directions_walk_rounded,
      at: _walkAt,
      time: tr('Evening'),
      title: tr('Walk'),
      state: state('walk', _walkAt, walked >= s.stepTargetOn(s.today)),
    ),
  ];
  // by time, keeping this order for two at the same minute
  final order = {for (final (i, x) in out.indexed) x.id: i};
  return out..sort((a, b) {
    final c = a.at.compareTo(b.at);
    return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
  });
}

bool _morning(DayStep x) => x.id == 'sleep' || x.id == 'weigh';

/// Sleep and the scale are asked about until the first meal, or noon.
bool _asksMorning(List<DayStep> day, DateTime now) =>
    now.hour * 60 + now.minute < _noon &&
    !day.any((x) => x.meal != null && x.state == DayState.done);

/// How many steps the day will still ask for.
int stepsLeft(List<DayStep> day, DateTime now) {
  final morning = _asksMorning(day, now);
  return day.where((x) => x.open && (morning || !_morning(x))).length;
}

/// The one step to put in front of the person, or null when the day is closed. A gym session that's
/// been started comes before everything: they are standing in the gym. Before the first
/// meal: sleep, then the scale. After that whatever was due last, so a forgotten breakfast is asked
/// about once lunch is in; burning off and then the walk wait behind meals and the gym. Nothing due:
/// what comes next.
DayStep? nowStep(List<DayStep> day, DateTime now) {
  final open = day.where((x) => x.open).toList();
  final running = open.where((x) => x.running).firstOrNull;
  if (running != null) return running;
  if (_asksMorning(day, now)) {
    final m = open.where((x) => _morning(x) && x.state == DayState.due);
    if (m.isNotEmpty) return m.first;
  }
  final rest = open.where((x) => !_morning(x)).toList();
  final due = rest.where((x) => x.state == DayState.due).toList();
  bool waits(DayStep x) => x.id == 'walk' || x.id == 'burn';
  return due.where((x) => !waits(x)).lastOrNull ??
      due.firstOrNull ?? // burn, then the walk
      rest.firstOrNull;
}
