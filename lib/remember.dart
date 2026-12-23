import 'l10n.dart';
import 'finds.dart';
import 'store.dart';

List<String> get _days => [for (final d in const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']) tr(d)];

/// Runs of days worth pointing at, just before they're reached.
const _runs = [3, 7, 14, 21, 30, 42, 50, 60, 70, 84, 100];

/// One thing Dau remembers about this person, said on Today. Always something they really did, or a
/// mark one or two days away. Nothing about a miss: he never scolds, and is never hurt.
/// It reads only up to last night (and what today was always going to be), so the line stays put all
/// day while meals are logged. Null when there's nothing worth saying.
String? dauSays(Store s) {
  final t = DateTime.parse(s.today);
  String key(int ago) => dayKey(DateTime(t.year, t.month, t.day - ago));
  final y = key(1);
  final before = s.streak - (s.counts(s.today) ? 1 : 0); // the run as it stood last night
  final must = <String>[], may = <String>[];

  if (!s.kcalHistory.keys.any((d) => d != s.today) && s.lap <= 2) {
    return tr('I\'m Dau. Log what you eat, and I\'ll remember it.');
  }

  final next = _runs.where((r) => r > before).firstOrNull;
  if (next != null && before >= 2) {
    if (next - before == 1) must.add(tr('Today makes {0} days in a row.', [next]));
    if (next - before == 2 && next > 3) may.add(tr('Today and tomorrow, and that\'s {0} days in a row.', [next]));
  }

  // a lift that went up last time, on the day it comes round again
  if (s.gymDayToday) {
    for (final ex in s.dayExercises) {
      final log = s.setLog[ex] ?? const {};
      final days = [
        for (final e in log.entries)
          if (e.key != s.today && e.value.isNotEmpty) e.key,
      ]..sort();
      if (days.length < 2) continue;
      double top(String d) => log[d]!.fold(0, (a, x) => x.kg > a ? x.kg : a);
      final last = DateTime.parse(days.last), kg = top(days.last);
      final ago = DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(last.year, last.month, last.day)).inDays;
      if (kg <= top(days[days.length - 2]) || ago > 10) continue;
      final when = ago < 7 ? tr('on {0}', [_days[last.weekday - 1]]) : tr('last time');
      must.add(tr('{0} went up to {1} kg {2}. {3} day again today.', [ex.split(' / ').first, _kg(kg), when, tr(s.gymDay)]));
      break;
    }
  }

  // the collection: found yesterday, or nearly all the fish
  final fresh = finds.where((f) => s.found[f.id] == y).firstOrNull;
  final old = {
    for (final e in s.found.entries)
      if (e.value != s.today) e.key,
  };
  if (fresh != null) {
    final n = findSet(fish: fresh.fish).where((f) => old.contains(f.id)).length;
    must.add(tr('{0} yesterday. That\'s {1} {2} I\'ve seen you eat.', [fresh.label, n, fresh.fish ? tr('fish') : n == 1 ? tr('fruit') : tr('fruits')]));
  }
  final left = s.eats == 'vegetarian' ? const <Find>[] : findSet(fish: true).where((f) => !old.contains(f.id)).toList();
  if (left.length == 1) may.add(tr('One fish left to find: {0}.', [left.first.name.toLowerCase()]));
  if (left.length == 2) {
    may.add(tr('Two fish left to find: {0} and {1}.', [left[0].name.toLowerCase(), left[1].name.toLowerCase()]));
  }

  if (s.lapIn(-1) >= 1 && s.perfect(y)) may.add(tr('Yesterday was a perfect day. Meals, water and steps, all of it.'));

  final steps = s.stepsHistory[y] ?? 0;
  if (steps > 0 && steps >= s.stepTargetOn(y)) {
    final week = [for (var i = 2; i <= 7; i++) ?s.stepsHistory[key(i)]];
    final best = week.length >= 3 && week.every((x) => x < steps);
    may.add(tr('{0} steps yesterday{1}.', [_thousands(steps), best ? tr(', your most in a week') : tr('. Strong legs')]));
  }

  int weighed(int from, int to) => s.weights.where((w) => w.day.compareTo(key(to)) > 0 && w.day.compareTo(key(from)) <= 0).length;
  final a = s.avgKg(1, 8), b = s.avgKg(8, 15);
  if (a != null && b != null && weighed(1, 8) >= 3 && weighed(8, 15) >= 3) {
    final d = a - b;
    if (s.goal == 0 && d <= -.2 && d > -1.2) may.add(tr('{0} kg down on last week. Whatever you\'re doing, keep doing it.', [(-d).toStringAsFixed(1)]));
    if (s.goal == 2 && d >= .1) may.add(tr('{0} kg up on last week. Whatever you\'re doing, keep doing it.', [d.toStringAsFixed(1)]));
  }

  if ((s.waterHistory[y] ?? 0) >= s.waterGoal) may.add(tr('You finished all your water yesterday. Same again?'));

  if (must.isNotEmpty) return must.first;
  if (may.isNotEmpty) return may[s.lap % may.length]; // not the same kind of thing every morning
  return before == 0 && s.lap > 2 ? tr('Good to see you. Start with whatever\'s next.') : null;
}

String _kg(double v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);
String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
