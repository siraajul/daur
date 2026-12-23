import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'activity_anim.dart' show SlideIn;
import 'cloud.dart';
import 'collection.dart' show openCollection;
import 'dau.dart';
import 'day.dart';
import 'find_art.dart';
import 'finds.dart';
import 'friends.dart' show Face;
import 'motion.dart' show Springs;
import 'plan.dart' show meals;
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta;
import 'ui.dart';
import 'visuals.dart' show IconDisc, mealIcon;

/// Time to close the day: something was logged, and either nothing is left to do or it's evening
/// and every meal is settled. Once a day; a gym session in progress is never interrupted.
bool dayEnds(Store s, DateTime now, {int? steps}) {
  if (!s.counts(s.today) || s.dayEnded == s.today) return false;
  final step = nowStep(dayPlan(s, now, steps: steps), now);
  return step == null || (now.hour >= 20 && s.legsDone == 4 && !step.running);
}

Future<void> showDayEnd(BuildContext context, Store s) {
  s.endDay();
  HapticFeedback.mediumImpact();
  return Navigator.push(
    context,
    PageRouteBuilder(
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, _, _) => DayEndScreen(store: s),
      transitionsBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: child,
      ),
    ),
  );
}

/// The last page of the day, on the same night the morning's hello opens from: the streak, the week
/// with tomorrow's place still open, and what tomorrow brings.
class DayEndScreen extends StatelessWidget {
  const DayEndScreen({super.key, required this.store});
  final Store store;

  static final _night = buildTheme(Brightness.dark);

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
    child: Theme(
      data: _night,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (box.maxHeight - 40).clamp(0, 2000),
                      ),
                      child: _Body(store: store),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Cta(
                  label: 'See you tomorrow',
                  onTap: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: store, builder: (c, _) => _page(c));

  List<Find> get _found => [
    for (final f in finds)
      if (store.found[f.id] == store.today) f,
  ];

  Widget _page(BuildContext context) {
    final t = Daur.of(context), s = store, n = s.streak;
    final first = meals.where((m) => !s.fasted(m)).firstOrNull;
    final gym = s.gymTomorrow;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Dau(mood: DauMood.cheer, size: 136),
        const SizedBox(height: 12),
        Text('That was day ${s.lap}', style: t.sec()),
        const SizedBox(height: 4),
        Semantics(
          label: '$n ${n == 1 ? 'day' : 'days'} in a row',
          excludeSemantics: true,
          child: Column(
            children: [
              FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 56,
                      color: t.accent,
                    ),
                    const SizedBox(width: 4),
                    SpringValue(
                      value: n.toDouble(),
                      delay: const Duration(milliseconds: 260),
                      builder: (context, v) => Text(
                        '${v.round()}',
                        style: t.x(72, weight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                n == 1 ? 'day in a row' : 'days in a row',
                style: t.x(18, color: t.ink2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (s.goalOn || s.goalMet) ...[
          GoalDays(done: n),
          const SizedBox(height: 12),
          Text(
            s.goalMet
                ? 'First goal reached'
                : '$n of ${s.streakGoal} days to your first goal',
            style: t.sec(s.goalMet ? t.accent : null),
            textAlign: TextAlign.center,
          ),
        ] else
          WeekRow(store: s),
        const SizedBox(height: 28),
        Text(
          'Tomorrow makes ${n + 1}',
          style: t.title(),
          textAlign: TextAlign.center,
        ),
        if ((n + 1) % 7 == 0 && s.freezes < 2) ...[
          const SizedBox(height: 4),
          Text(
            'and earns a freeze, for a day you miss',
            style: t.sec(),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 16),
        if (first != null)
          SlideIn(
            i: 0,
            child: _Next(
              mealIcon(first.id),
              first.name,
              first.window.split('–').first,
            ),
          ),
        const SizedBox(height: 8),
        SlideIn(
          i: 1,
          child: gym == null
              ? const _Next(Icons.hotel_rounded, 'Rest day', 'No gym')
              : _Next(
                  Icons.fitness_center_rounded,
                  '$gym day',
                  '${s.gymHour.toString().padLeft(2, '0')}:00',
                ),
        ),
        if (_found.isNotEmpty) ...[
          const SizedBox(height: 8),
          SlideIn(i: 2, child: _FoundToday(store: s, found: _found)),
        ],
        CloseWith(store: s),
        if (s.offerGoal) ...[
          const SizedBox(height: 8),
          SlideIn(i: 2, child: _GoalOffer(store: s)),
        ],
      ],
    );
  }
}

/// One thing tomorrow holds, and when.
class _Next extends StatelessWidget {
  const _Next(this.icon, this.name, this.when);
  final IconData icon;
  final String name, when;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
      child: Row(
        children: [
          IconDisc(icon, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(name, style: t.body())),
          const SizedBox(width: 8),
          Text(when, style: t.sec()),
        ],
      ),
    );
  }
}

/// What today added to the collection.
class _FoundToday extends StatelessWidget {
  const _FoundToday({required this.store, required this.found});
  final Store store;
  final List<Find> found;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), f = found.first;
    return Panel(
      onTap: () => openCollection(context, store),
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          FindArt(f.id, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              found.length == 1 ? 'Found ${f.name.toLowerCase()}' : 'Found ${found.length} new ones',
              style: t.body(),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${store.foundIn(fish: f.fish)} of ${findSet(fish: f.fish).length} ${f.fish ? 'fish' : 'fruits'}',
            style: t.sec(),
          ),
        ],
      ),
    );
  }
}

/// The friends and family who have closed today too. Only good news: nobody is named for not having.
class CloseWith extends StatefulWidget {
  const CloseWith({super.key, required this.store});
  final Store store;
  @override
  State<CloseWith> createState() => _CloseWithState();
}

class _CloseWithState extends State<CloseWith> {
  late final _boards = [
    if (widget.store.signedIn)
      for (final code in {widget.store.familyId, widget.store.friendsId}.nonNulls) Cloud.instance.board(code),
  ];

  @override
  Widget build(BuildContext context) => _with(_boards, const []);

  /// One board's stream inside the other's: their rows together.
  Widget _with(List<Stream<List<Map<String, dynamic>>>> left, List<Map<String, dynamic>> rows) => left.isEmpty
      ? ClosedToo(rows: rows, me: widget.store.signedIn ? Cloud.instance.user?.uid : null, today: widget.store.today)
      : StreamBuilder(
          stream: left.first,
          builder: (_, snap) => _with(left.sublist(1), [...rows, ...?snap.data]),
        );
}

class ClosedToo extends StatelessWidget {
  const ClosedToo({super.key, required this.rows, required this.me, required this.today});
  final List<Map<String, dynamic>> rows; // board rows (Cloud.board); one person can be on two boards
  final String? me;
  final String today;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final who = {
      for (final r in rows)
        if (r['uid'] != me && r['day'] == today && (r['legs'] as num? ?? 0) >= 4) r['uid']: r,
    }.values.toList();
    if (who.isEmpty) return const SizedBox.shrink();
    String name(int i) => (who[i]['name'] as String? ?? '').trim().split(' ').first;
    final text = switch (who.length) {
      1 => '${name(0)} closed today too',
      2 => '${name(0)} and ${name(1)} closed today too',
      final n => '${name(0)}, ${name(1)} and ${n - 2} more closed today too',
    };
    final shown = who.take(3).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
        child: Row(
          children: [
            SizedBox(
              width: 40 + (shown.length - 1) * 24,
              height: 40,
              child: Stack(
                children: [
                  for (final (i, r) in shown.indexed)
                    Positioned(
                      left: i * 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: t.card, width: 2),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Face(name: r['name'] as String? ?? '', photo: r['photoUrl'] as String?, size: 36),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: t.body())),
          ],
        ),
      ),
    );
  }
}

/// A first goal for someone who hasn't been asked for one.
class _GoalOffer extends StatelessWidget {
  const _GoalOffer({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          const IconDisc(Icons.flag_rounded, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'First goal: ${Store.firstGoal} days in a row',
              style: t.body(),
            ),
          ),
          TextButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              store.setStreakGoal(Store.firstGoal);
            },
            child: Text('I\'m in', style: t.body(color: t.accent)),
          ),
        ],
      ),
    );
  }
}

/// A circle a day: ticked, frozen, still open (a ring) or empty.
Widget _disc(Daur t, {bool kept = false, bool open = false, IconData? icon}) =>
    Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: kept
            ? t.accent
            : open
            ? null
            : t.faint,
        border: open && !kept ? Border.all(color: t.accent, width: 2) : null,
      ),
      child: kept
          ? Icon(Icons.check_rounded, size: 20, color: t.onAccent)
          : icon == null
          ? null
          : Icon(icon, size: 18, color: open ? t.accent : t.ink2),
    );

/// Today's circle lands last.
Widget _lands(Widget disc) => SpringValue(
  value: 1,
  spring: Springs.bouncy,
  delay: const Duration(milliseconds: 700),
  builder: (_, v) => Transform.scale(scale: v.clamp(0, 1.3), child: disc),
);

/// The first goal as its seven days: the ones done, the next one open, a flag on the last.
class GoalDays extends StatelessWidget {
  const GoalDays({super.key, required this.done});
  final int done;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Semantics(
      label: '$done of ${Store.firstGoal} days',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 1; i <= Store.firstGoal; i++)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    Text('$i', style: t.meta(i == done ? t.accent : null)),
                    const SizedBox(height: 6),
                    if (i == done)
                      _lands(_disc(t, kept: true))
                    else
                      _disc(
                        t,
                        kept: i < done,
                        open: i == done + 1,
                        icon: i == Store.firstGoal ? Icons.flag_rounded : null,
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

/// Seven days ending [ahead] days from today: by default tomorrow, its place waiting.
class WeekRow extends StatelessWidget {
  const WeekRow({super.key, required this.store, this.ahead = 1});
  final Store store;
  final int ahead;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final now = DateTime.parse(s.today);
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = ahead - 6; i <= ahead; i++)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    Text(
                      letters[DateTime(now.year, now.month, now.day + i)
                              .weekday -
                          1],
                      style: t.meta(i == 0 ? t.accent : null),
                    ),
                    const SizedBox(height: 6),
                    _spot(
                      t,
                      dayKey(DateTime(now.year, now.month, now.day + i)),
                      i,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _spot(Daur t, String day, int i) {
    final kept = i <= 0 && store.counts(day);
    final disc = _disc(
      t,
      kept: kept,
      open: i == ahead,
      icon: store.frozenDays.contains(day) ? Icons.ac_unit_rounded : null,
    );
    return i == 0 && kept ? _lands(disc) : disc;
  }
}
