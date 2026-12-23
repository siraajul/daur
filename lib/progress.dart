import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'dau.dart';
import 'badges.dart';
import 'collection.dart' show CollectionCard;
import 'motion.dart';
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';
import 'visuals.dart';
import 'spending.dart';
import 'streak.dart' show RecapScreen, StreakScreen;
import 'today.dart' show niceDate, thousands, undoToast;

/// Progress: how far down (and the chart that shows it), whether the pace is right, how this week
/// went, the 84 days, and the month targets. Weigh-in history sits behind one row.
class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key, required this.store, this.onSettings});
  final Store store;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final s = store;
    final now = s.trendKg ?? s.latestKg;
    final thisWeek = s.avgKg(0, 7), lastWeek = s.avgKg(7, 14);
    final change = thisWeek != null && lastWeek != null
        ? thisWeek - lastWeek
        : null;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('You'), style: t.title()),
                    Text(tr('Day {0} of {1}', [s.lap, laps]), style: t.meta()),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => logWeight(context, s),
                icon: Icon(Icons.add_rounded, size: 20, color: t.onAccent),
                label: Text(tr('Weight'), style: t.body(color: t.onAccent)),
                style: FilledButton.styleFrom(
                  backgroundColor: t.accent,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                  shape: const StadiumBorder(),
                ),
              ),
              IconButton(
                onPressed: onSettings,
                tooltip: tr('Settings'),
                icon: Icon(Icons.settings_outlined, color: t.ink),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _weight(context, t, s, now),
          const SizedBox(height: 10),
          // this week's change against the goal's pace (Lose 0.6–0.9 down, Gain 0.2–0.4 up, Keep steady)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Pace this week'), style: t.head()),
                const SizedBox(height: 4),
                PaceGauge(
                  change: change,
                  goal: s.goal,
                  kcal: s.kcalGoal,
                  stalled: s.stalled,
                  push: switch (s.push) {
                    'kcal' => tr('−{0} kcal a day now', [s.kcalCut]),
                    'steps' => tr('+2,000 steps a day now'),
                    _ => null,
                  },
                ),
              ],
            ),
          ),
          SectionHead(
            tr('This week'),
            side: tr('Recap'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => RecapScreen(store: s)),
            ),
          ),
          _weekTiles(context, t, s),
          const SizedBox(height: 10),
          CollectionCard(store: s),
          SectionHead(
            tr('Strength'),
            side: s.strength.isEmpty
                ? null
                : tr('Up in {0} of {1}', [s.strength.where((r) => r.now > r.start).length, s.strength.length]),
          ),
          _strength(t, s),
          SectionHead(tr('Month targets')),
          Row(
            children: [
              for (final (i, (name, range, day)) in s.targets.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: _target(t, s, tr(name), range, day)),
              ],
            ],
          ),
          SectionHead(tr('{0} days', [laps])),
          Panel(child: _Season(store: s)),
          const SizedBox(height: 10),
          RowGroup(
            children: [
              RowLine(
                icon: Icons.local_fire_department_outlined,
                title: tr('Streak and medals'),
                value: '${s.streak} ${s.streak == 1 ? tr('day') : tr('days')}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => StreakScreen(store: s)),
                ),
              ),
              RowLine(
                icon: Icons.account_balance_wallet_outlined,
                title: tr('Spending'),
                value: '৳${thousands(s.spentIn(s.today.substring(0, 7)))}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => SpendingScreen(store: s)),
                ),
              ),
            ],
          ),
          if (s.weights.isNotEmpty) ...[
            const SizedBox(height: 10),
            Panel(
              onTap: () => _history(context, s),
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  const IconDisc(Icons.monitor_weight_outlined, size: 40),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr('All weigh-ins'), style: t.body())),
                  Text('${s.weights.length}', style: t.sec()),
                  Icon(Icons.chevron_right_rounded, color: t.ink2),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The hero: kilos now and since day 1, how far along to the last target, and the chart.
  Widget _weight(BuildContext context, Daur t, Store s, double? now) {
    final last = s.targets.lastOrNull;
    // the near edge of the last target: its top when losing, its bottom when gaining
    final goalKg = last == null || s.goal == 1
        ? null
        : double.parse(
            s.goal == 2 ? last.$2.split('–').first : last.$2.split('–').last,
          );
    final way = goalKg == null ? 0.0 : goalKg - s.startKg;
    final diff = now == null ? null : now - s.startKg;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            now == null
                ? tr('Starting weight')
                : s.trendKg != null
                ? tr('Weight · 7-day average')
                : tr('Weight'),
            style: t.sec(),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Odometer(
                        text: (now ?? s.startKg).toStringAsFixed(1),
                        style: t.x(46, weight: FontWeight.w800),
                      ),
                      const SizedBox(width: 6),
                      Text(tr('kg'), style: t.x(20, color: t.ink2)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (diff != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    tr('{0} kg', [_signed(diff)]),
                    style: t.x(15, color: t.accent),
                  ),
                ),
            ],
          ),
          if (goalKg != null && way != 0) ...[
            const SizedBox(height: 12),
            Meter(
              frac: diff == null ? 0 : diff / way,
              height: 10,
              delay: const Duration(milliseconds: 150),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  Text(
                    tr('Start {0}', [s.startKg.toStringAsFixed(1)]),
                    style: t.meta(),
                  ),
                  Text(tr('Day {0}: {1} kg', [last!.$3, last.$2]), style: t.meta()),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Semantics(
            label: now == null
                ? tr('Weight chart, no weigh-ins yet')
                : tr('Weight chart: {0} kilos now, started at {1}', [now.toStringAsFixed(1), s.startKg.toStringAsFixed(1)]),
            excludeSemantics: true,
            child: SizedBox(
              height: 190,
              child: Stack(
                children: [
                  // the line draws itself from day 1 to today
                  Positioned.fill(
                    child: Play(
                      delay: const Duration(milliseconds: 150),
                      duration: const Duration(milliseconds: 1500),
                      curve: Curves.easeInOutCubic,
                      builder: (context, v, _) =>
                          CustomPaint(painter: _WeightChart(t, s, v)),
                    ),
                  ),
                  // no weigh-ins yet: Dau waits on the empty chart
                  if (s.weights.isEmpty)
                    const Center(child: Dau(mood: DauMood.waiting, size: 110)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (s.weights.isEmpty)
            Text(tr('Weigh in to start the chart'), style: t.sec())
          else
            Wrap(
              spacing: 14,
              children: [
                _legend(
                  t,
                  Container(width: 14, height: 3, color: t.accent),
                  tr('7-day average'),
                ),
                _legend(
                  t,
                  CircleAvatar(radius: 3, backgroundColor: t.outline),
                  tr('weigh-in'),
                ),
                _legend(
                  t,
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: t.accent.withValues(alpha: .3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  tr('month target'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  static String _signed(double v) =>
      '${v > 0
          ? '+'
          : v < 0
          ? '−'
          : ''}${v.abs().toStringAsFixed(1)}';

  Widget _legend(Daur t, Widget mark, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      mark,
      const SizedBox(width: 6),
      Text(label, style: t.meta()),
    ],
  );

  /// The last 7 finished days as four tiles: calories, protein, gym, sleep. Each with a bar.
  Widget _weekTiles(BuildContext context, Daur t, Store s) {
    final f = s.weekFood;
    final (lo, hi) = s.proteinRange;
    final nights = s
        .lastDays(7)
        .map((d) => s.sleepHistory[d])
        .whereType<int>()
        .toList();
    final sleep = nights.isEmpty
        ? null
        : nights.reduce((a, b) => a + b) ~/ nights.length;
    // (icon, label, value, line, bar 0..1). Calories over the goal turn clay
    final tiles = <(IconData, String, String, String, double)>[
      (
        Icons.local_fire_department_rounded,
        tr('Calories'),
        f.days == 0 ? '—' : thousands(f.kcal),
        f.days == 0
            ? tr('no full days yet')
            : f.kcal > s.kcalGoal
            ? tr('avg · {0} over goal', [thousands(f.kcal - s.kcalGoal)])
            : tr('avg · goal {0}', [thousands(s.kcalGoal)]),
        f.days == 0 ? 0 : f.kcal / s.kcalGoal,
      ),
      (
        Icons.egg_alt_outlined,
        tr('Protein'),
        f.days == 0 ? '—' : tr('{0} g', [f.protein]),
        tr('avg · goal {0}–{1} g', [lo, hi]),
        f.days == 0 ? 0 : f.protein / lo,
      ),
      (
        Icons.fitness_center_rounded,
        tr('Gym'),
        '${s.gymThisWeek}',
        tr('sessions · aim 3–5'),
        s.gymThisWeek / 3,
      ),
      (
        Icons.bedtime_outlined,
        tr('Sleep'),
        sleep == null
            ? '—'
            : tr('{0}h {1}', [sleep ~/ 60, (sleep % 60).toString().padLeft(2, '0')]),
        sleep == null ? tr('not tracked yet') : tr('avg · goal 7–8 h'),
        sleep == null ? 0 : sleep / 420,
      ),
    ];
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // as tall as its text needs, whatever the phone's width and text size
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 62 + MediaQuery.textScalerOf(context).scale(74),
      ),
      children: [
        for (final (icon, label, value, sub, frac) in tiles)
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: t.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t
                            .sec(t.ink)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: t.x(26, weight: FontWeight.w800)),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(sub, style: t.meta()),
                ),
                const SizedBox(height: 10),
                Meter(
                  frac: frac,
                  color: frac > 1 && label == tr('Calories') && !s.gaining
                      ? t.alert
                      : null,
                  delay: const Duration(milliseconds: 250),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String amount(double v, String unit) => switch (unit) {
    'kg' => tr('{0} kg', [v == v.roundToDouble() ? v.toInt() : v]),
    's' =>
      v >= 60
          ? '${v ~/ 60}:${(v.toInt() % 60).toString().padLeft(2, '0')}'
          : tr('{0} s', [v.toInt()]),
    _ => tr('{0} reps', [v.toInt()]),
  };

  /// Each exercise since its first session: a trend line, start → now, the change.
  Widget _strength(Daur t, Store s) {
    final rows = s.strength;
    if (rows.isEmpty)
      return Panel(
        child: Tip(
          Icons.fitness_center_rounded,
          tr('Log sets on two gym days to see each lift grow'),
        ),
      );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _overall(t, s),
          const SizedBox(height: 12),
          for (final r in rows)
            Container(
              constraints: const BoxConstraints(minHeight: 60),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: t.rule, width: .5)),
              ),
              child: Semantics(
                label:
                    tr('{0}: from {1} to {2}', [r.ex, amount(r.start, r.unit), amount(r.now, r.unit)]),
                excludeSemantics: true,
                child: Row(
                  children: [
                    Icon(
                      switch (r.unit) {
                        's' => Icons.timer_outlined,
                        'reps' => Icons.accessibility_new_rounded,
                        _ => Icons.fitness_center_rounded,
                      },
                      size: 20,
                      color: t.ink2,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.ex,
                            style: t.body(weight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${amount(r.start, r.unit)} → ${amount(r.now, r.unit)}',
                            style: t.sec(),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      height: 26,
                      child: CustomPaint(painter: _Spark(t, r.series)),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 52,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          r.start == 0
                              ? '—'
                              : '${r.now >= r.start ? '+' : '−'}${((r.now - r.start).abs() / r.start * 100).round()}%',
                          maxLines: 1,
                          style: t.x(
                            16,
                            color: r.now > r.start ? t.accent : t.ink2,
                          ),
                        ),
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

  /// Overall strength: one ring per body area (full = +50%), the overall gain in the middle.
  Widget _overall(Daur t, Store s) {
    final sum = s.strengthSummary;
    String pct(double g) => '${g >= 0 ? '+' : '−'}${(g.abs() * 100).round()}%';
    const order = ['Push', 'Pull', 'Legs', 'Core'];
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Semantics(
            label:
                tr('Overall strength {0}', [sum.overall == null ? tr('not measured yet') : pct(sum.overall!)]),
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: 164,
              child: Play(
                delay: const Duration(milliseconds: 200),
                duration: const Duration(milliseconds: 1600),
                curve: Curves.linear,
                builder: (context, v, child) => CustomPaint(
                  painter: _Rings(t, [for (final a in order) sum.areas[a]], v),
                  child: child,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sum.overall == null ? '—' : pct(sum.overall!),
                        style: t.x(20, weight: FontWeight.w900),
                      ),
                      Text(tr('overall'), style: t.meta()),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Overall strength'), style: t.body()),
                const SizedBox(height: 8),
                for (final (i, a) in order.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        // the ring's own mark: outermost ring first, getting lighter inward
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _Rings.shade(t, i),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tr(a), style: t.sec(t.ink))),
                        RowEnd(
                          share: .17,
                          child: Text(
                            sum.areas[a] == null ? '—' : pct(sum.areas[a]!),
                            style: t.x(14),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A month target: tinted and ticked once the weekly average is inside or under it.
  Widget _target(Daur t, Store s, String name, String range, int day) {
    final hi = double.parse(range.split('–').last);
    final hit = s.trendKg != null && s.trendKg! <= hi;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: hit ? t.accentSoft : t.card,
        borderRadius: BorderRadius.circular(Daur.rCard),
        boxShadow: t.lift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: t.meta(hit ? t.accent : null))),
              Icon(
                hit ? Icons.check_circle_rounded : Icons.flag_outlined,
                size: 16,
                color: hit ? t.accent : t.ink2,
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(range, style: t.x(17)),
          ),
          Text(tr('day {0}', [day]), style: t.meta(hit ? t.accent : null)),
        ],
      ),
    );
  }

  /// Every weigh-in, newest first, each with a delete (undoable).
  Future<void> _history(BuildContext context, Store s) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (ctx, _) {
        final t = Daur.of(ctx);
        final ws = s.weights.reversed.toList();
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .7,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 24),
            children: [
              Text(tr('Weigh-ins'), style: t.title(t.sheetInk)),
              const SizedBox(height: 8),
              for (final (i, w) in ws.indexed)
                Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: t.sheetRule, width: .5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          niceDate(DateTime.parse(w.day)),
                          style: t.body(
                            color: t.sheetInk,
                            weight: FontWeight.w400,
                          ),
                        ),
                      ),
                      if (i + 1 < ws.length)
                        Text(
                          _signed(w.kg - ws[i + 1].kg),
                          style: t.sec(t.sheetInk2),
                        ),
                      const SizedBox(width: 12),
                      Text(
                        tr('{0} kg', [w.kg.toStringAsFixed(1)]),
                        style: t.x(16, color: t.sheetInk),
                      ),
                      IconButton(
                        tooltip: tr('Delete this weigh-in'),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: t.sheetInk2,
                        ),
                        onPressed: () {
                          final snap = s.snapshot();
                          s.removeWeight(w);
                          undoToast(
                            context,
                            tr('Weigh-in deleted'),
                            () => s.restore(snap),
                          );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );

  /// Also opened from the weigh-in reminder and the welcome-back sheet.
  static Future<void> logWeight(BuildContext context, Store store) async {
    final v = await askNumber(
      context,
      tr('Weight this morning'),
      initial: store.weighedToday ? store.latestKg!.toStringAsFixed(1) : null,
      hint: store.latestKg == null
          ? null
          : tr('Last {0}', [store.latestKg!.toStringAsFixed(1)]),
      suffix: tr('kg'),
      decimal: true,
      min: 20,
      max: 300,
    );
    if (v == null) return;
    store.logWeight(v);
    if (context.mounted) {
      await checkBadges(
        context,
        store,
      ); // first weigh-in, kg milestones, month targets
    }
  }
}

/// The 84 days as a grid, a column a week: the more meals logged, the deeper the green. Today is
/// ringed.
class _Season extends StatelessWidget {
  const _Season({required this.store});
  final Store store;

  static Color _shade(Daur t, double f) =>
      f <= 0 ? t.faint : Color.lerp(t.accentSoft, t.accent, f * f)!;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final start = DateTime.parse(store.startDay);
    Widget key(double f) => Container(
      width: 12,
      height: 12,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: _shade(t, f),
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return Column(
      children: [
        // the days fill in a wave, week by week
        Play(
          delay: const Duration(milliseconds: 300),
          duration: const Duration(milliseconds: 1400),
          curve: Curves.linear,
          builder: (context, v, _) => GridView.count(
            crossAxisCount: 12,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            children: [
              for (var i = 0; i < laps; i++)
                () {
                  final day =
                      (i % 12) * 7 + i ~/ 12; // row-major grid → week columns
                  final key = dayKey(
                    DateTime(start.year, start.month, start.day + day),
                  );
                  final isToday = key == store.today;
                  final k = Curves.easeOut.transform(
                    (v * 1.8 - day / laps * .8).clamp(0, 1),
                  );
                  final f =
                      (isToday ? store.legsDone : store.lapHistory[key] ?? 0) /
                      4;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color.lerp(t.faint, _shade(t, f), k),
                      borderRadius: BorderRadius.circular(6),
                      border: isToday
                          ? Border.all(color: t.ink, width: 2)
                          : null,
                    ),
                  );
                }(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(tr('Each square is a day'), style: t.meta()),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('0', style: t.meta()),
                  const SizedBox(width: 4),
                  for (final f in const [0.0, .5, .75, 1.0]) key(f),
                  const SizedBox(width: 4),
                  Text(tr('4 meals'), style: t.meta()),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Weight over the 84 days: weigh-ins as dots, the 7-day average as the line, month targets as
/// soft bands at their day, today as a faint line. Day 1 on the left.
class _WeightChart extends CustomPainter {
  _WeightChart(this.t, this.s, [this.draw = 1]);
  final Daur t;
  final Store s;
  final double draw; // 0..1: how far along the line has drawn

  @override
  void paint(Canvas canvas, Size size) {
    final start = DateTime.parse(s.startDay);
    int dayOf(String key) => DateTime.parse(key).difference(start).inDays;
    final pts = [for (final w in s.weights) (dayOf(w.day), w.kg)]
        .where((p) => p.$1 >= 0)
        .toList();
    final targets = [
      for (final (_, r, d) in s.targets)
        (d, double.parse(r.split('–').first), double.parse(r.split('–').last)),
    ];
    final todayX = dayOf(s.today);
    final days = [
      laps,
      todayX + 1,
      ...pts.map((p) => p.$1 + 1),
    ].reduce((a, b) => a > b ? a : b);
    final ks = [
      s.startKg,
      ...pts.map((p) => p.$2),
      ...targets.map((x) => x.$2),
      ...targets.map((x) => x.$3),
    ];
    final lo = ks.reduce((a, b) => a < b ? a : b) - 1,
        hi = ks.reduce((a, b) => a > b ? a : b) + 1;
    const left = 34.0, bottom = 18.0;
    final w = size.width - left, h = size.height - bottom;
    double x(num d) => left + d / (days - 1) * w;
    double y(double kg) => (hi - kg) / (hi - lo) * h;
    TextPainter label(String text) => TextPainter(
      text: TextSpan(text: text, style: t.meta()),
      textDirection: TextDirection.ltr,
    )..layout();

    // grid: three kg lines with labels
    final grid = Paint()
      ..color = t.rule
      ..strokeWidth = 1;
    for (final kg in [hi - 1, (hi + lo) / 2, lo + 1]) {
      canvas.drawLine(Offset(left, y(kg)), Offset(size.width, y(kg)), grid);
      final l = label(kg.toStringAsFixed(0));
      l.paint(canvas, Offset(0, y(kg) - l.height / 2));
    }
    for (final (d, text) in [(0, tr('Day 1')), (days - 1, tr('Day {0}', [days]))]) {
      final l = label(text);
      l.paint(
        canvas,
        Offset(
          (x(d) - (d == 0 ? 0 : l.width)).clamp(left, size.width - l.width),
          h + 4,
        ),
      );
    }

    // month targets: a band at the target day
    for (final (d, a, b) in targets) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x(d) - 5, y(b), x(d) + 5, y(a)),
          const Radius.circular(4),
        ),
        Paint()..color = t.accent.withValues(alpha: .3),
      );
    }
    // today
    canvas.drawLine(
      Offset(x(todayX), 0),
      Offset(x(todayX), h),
      Paint()
        ..color = t.outline
        ..strokeWidth = 1,
    );

    if (pts.isEmpty) return;
    // weigh-ins: each dot appears as the line passes it
    final reach = left + (x(pts.last.$1) - left) * draw;
    for (final (d, kg) in pts) {
      if (x(d) > reach + .5) continue;
      canvas.drawCircle(Offset(x(d), y(kg)), 2.6, Paint()..color = t.outline);
    }
    // 7-day average at each weigh-in day
    final avg = <Offset>[
      for (final (d, _) in pts)
        () {
          final win = pts
              .where((p) => p.$1 <= d && p.$1 > d - 7)
              .map((p) => p.$2)
              .toList();
          return Offset(x(d), y(win.reduce((a, b) => a + b) / win.length));
        }(),
    ];
    if (avg.length > 1) {
      // the area under it, revealed with the line
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(left, 0, reach, h));
      canvas.drawPath(
        Path()..addPolygon([
          Offset(avg.first.dx, h),
          ...avg,
          Offset(avg.last.dx, h),
        ], true),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              t.accent.withValues(alpha: .22),
              t.accent.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTRB(left, 0, size.width, h)),
      );
      canvas.restore();
      final m = (Path()..addPolygon(avg, false)).computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * draw),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = t.accent,
      );
    }
    // today's mark pops in when the line arrives
    final pop = Curves.elasticOut.transform(((draw - .85) / .15).clamp(0, 1));
    if (pop <= 0) return;
    canvas.drawCircle(avg.last, 6 * pop, Paint()..color = t.accent);
    canvas.drawCircle(
      avg.last,
      6 * pop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = t.card,
    );
  }

  @override
  bool shouldRepaint(_WeightChart o) => true; // cheap; redrawn while it draws in
}

/// A tiny trend line of an exercise's best set per session; the last point marked.
class _Spark extends CustomPainter {
  _Spark(this.t, this.v);
  final Daur t;
  final List<double> v;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final lo = v.reduce((a, b) => a < b ? a : b),
        hi = v.reduce((a, b) => a > b ? a : b);
    final span = hi - lo == 0 ? 1 : hi - lo;
    final pts = [
      for (final (i, x) in v.indexed)
        Offset(
          i / (v.length - 1) * size.width,
          size.height - 3 - (x - lo) / span * (size.height - 6),
        ),
    ];
    canvas.drawPath(
      Path()..addPolygon(pts, false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = t.accent,
    );
    canvas.drawCircle(pts.last, 3.5, Paint()..color = t.accent);
  }

  @override
  bool shouldRepaint(_Spark o) => o.v != v || o.t != t;
}

/// Concentric rings, outermost first: each fills with its area's gain, a full ring at +50%.
/// An area without two sessions yet shows only its track; a loss shows a short faint arc.
class _Rings extends CustomPainter {
  _Rings(this.t, this.gains, [this.grow = 1]);
  final Daur t;
  final List<double?> gains;
  final double grow; // 0..1: the rings fill one after another, outside in

  /// Green outside (the headline area), getting lighter inward.
  static Color shade(Daur t, int i) =>
      Color.lerp(t.accent, t.card, const [0.0, .24, .44, .62][i])!;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0,
        gap = 3.0; // leaves the middle ~76 px across for the overall number
    final c = size.center(Offset.zero);
    for (final (i, g) in gains.indexed) {
      final r = size.shortestSide / 2 - stroke / 2 - i * (stroke + gap);
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = t.faint,
      );
      if (g == null) continue;
      final k = Curves.easeOutCubic.transform(
        ((grow - i * .15) / .55).clamp(0, 1),
      );
      if (k <= 0) continue;
      final frac =
          (g / .5).clamp(0.03, 1.0) *
          k; // a sliver even for a loss, so the ring reads as measured
      canvas.drawArc(
        rect,
        -1.5708,
        frac * 6.2832,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = g < 0 ? t.ink2.withValues(alpha: .5) : shade(t, i),
      );
    }
  }

  @override
  bool shouldRepaint(_Rings o) =>
      o.gains != gains || o.t != t || o.grow != grow;
}
