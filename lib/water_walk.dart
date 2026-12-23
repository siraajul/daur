import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'adaptive.dart';
import 'motion.dart';
import 'steps.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';
import 'today.dart' show Cta, thousands, niceDate;
import 'visuals.dart';

String litres(int glasses) =>
    glasses % 4 == 0 ? '${glasses ~/ 4}' : '${glasses / 4}'; // 0, 0.25, 1.75, 2
List<String> get _dayLetters => [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')];

/// Water: a ring to today's goal, the glasses to tap, how far behind the day's pace you are.
class WaterScreen extends StatelessWidget {
  const WaterScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store, g = s.water, goal = s.waterGoal;
        final days = s.lastDays(7);
        final full = g >= goal;
        final values = [
          for (final d in days) d == s.today ? g : s.waterHistory[d] ?? 0,
        ];
        final drank = values.where((v) => v > 0).toList();
        final avg = drank.isEmpty
            ? 0
            : drank.reduce((a, b) => a + b) / drank.length;
        final hit = values.where((v) => v >= goal).length;
        // pace: the goal spread evenly over 07:00–21:00
        final now = DateTime.now();
        final due =
            (goal * ((now.hour + now.minute / 60 - 7) / 14).clamp(0.0, 1.0))
                .floor();
        final behind = (due - g).clamp(0, goal);
        final perRow = (goal / 2).ceil();
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      _Header(
                        title: tr('Water'),
                        sub: tr('{0} · each glass is 250 ml', [niceDate(now)]),
                        menu: [
                          MenuItem(
                            tr('Undo last glass'),
                            g > 0 ? () => s.setWater(g - 1) : null,
                          ),
                          MenuItem(
                            tr('Reset today'),
                            g > 0 ? () => s.setWater(0) : null,
                            destructive: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Panel(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: RingHero(
                          frac: g / goal,
                          big: tr('{0} L', [litres(g)]),
                          small: tr('of {0} L', [litres(goal)]),
                          pill: full
                              ? tr('Goal done')
                              : tr('{0} {1} to go', [goal - g, goal - g == 1 ? tr('glass') : tr('glasses')]),
                          done: full,
                          label: tr('{0} of {1} litres', [litres(g), litres(goal)]),
                          kind: RingKind.water,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Tiles([
                        (Icons.local_drink_outlined, '$g', tr('of {0} glasses', [goal])),
                        (
                          Icons.schedule_rounded,
                          behind == 0 ? tr('Yes') : '$behind',
                          behind == 0 ? tr('on pace') : tr('behind pace'),
                        ),
                        (
                          Icons.event_available_rounded,
                          tr('{0} of 7', [hit]),
                          tr('days on goal'),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Panel(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Head(tr('Tap a glass'), tr('{0} ml', [g * 250])),
                            const SizedBox(height: 10),
                            GridView.count(
                              clipBehavior:
                                  Clip.none, // droplets fly above the glasses
                              crossAxisCount: perRow,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 8,
                              childAspectRatio: .7,
                              children: [
                                for (var i = 0; i < goal; i++)
                                  Semantics(
                                    button: true,
                                    label:
                                        tr('Glass {0}, {1}', [i + 1, i < g ? tr('drunk') : tr('not yet')]),
                                    child: GestureDetector(
                                      // tap glass n to set the count to n; tap the last full glass to empty it
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        s.setWater(g == i + 1 ? i : i + 1);
                                      },
                                      child: WaterGlass(
                                        full: i < g,
                                        next: i == g,
                                        wave: full,
                                        index: i,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Panel(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Head(
                              tr('This week'),
                              tr('avg {0} L a day', [litres((avg).round())]),
                            ),
                            const SizedBox(height: 10),
                            WeekBars(
                              days: days,
                              values: values,
                              target: goal,
                              max: goal + 3,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _TipChips([
                        (Icons.fitness_center_rounded, tr('Gym day: drink more')),
                        (Icons.wb_sunny_outlined, tr('Hot day: drink more')),
                        (Icons.local_cafe_outlined, tr('Plain tea counts')),
                        (
                          Icons.medical_services_outlined,
                          tr('Doctor limits fluids? Follow that'),
                        ),
                      ]),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: full
                      ? Cta(label: tr('{0} L done today', [litres(goal)]), muted: true)
                      : Cta(
                          label: tr('Drink a glass'),
                          trailing: tr('glass {0} of {1}', [g + 1, goal]),
                          onTap: () {
                            s.setWater(g + 1);
                            g + 1 == goal
                                ? HapticFeedback.heavyImpact()
                                : HapticFeedback.lightImpact();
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

/// Sleep: last night's hours against 7–8, set with − / + or read from Health, and the week.
class SleepScreen extends StatelessWidget {
  const SleepScreen({super.key, required this.store});
  final Store store;

  static String hours(int min) =>
      (min / 60).toStringAsFixed(min % 60 == 0 ? 0 : 1);

  Future<void> _fromHealth(BuildContext context) async {
    final min = await Steps.sleepLastNight(ask: true);
    if (min != null) {
      store.setSleep(min);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            tr('No sleep in Health yet · a watch or sleep app adds it'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store, m = s.sleepMin;
        const goal = 420; // 7 h, the low end of 7–8
        final days = s.lastDays(7);
        final values = [for (final d in days) s.sleepHistory[d] ?? 0];
        final slept = values.where((v) => v > 0).toList();
        final avg = slept.isEmpty
            ? 0
            : slept.reduce((a, b) => a + b) ~/ slept.length;
        final hit = values.where((v) => v >= goal).length;
        void nudge(int by) {
          HapticFeedback.selectionClick();
          s.setSleep(((m ?? goal) + (m == null ? 0 : by)).clamp(60, 16 * 60));
        }

        Widget round(IconData icon, String tip, VoidCallback f) =>
            RoundAction(label: tip, onTap: f, icon: icon, size: 48);

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      _Header(
                        title: tr('Sleep'),
                        sub: tr('Last night · aim for 7–8 hours'),
                        menu: [
                          MenuItem(
                            tr('Clear last night'),
                            m != null ? () => s.setSleep(null) : null,
                            destructive: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Panel(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: RingHero(
                          frac: (m ?? 0) / goal,
                          big: m == null ? '–' : tr('{0} h', [hours(m)]),
                          small: tr('of 7–8 hours'),
                          pill: m == null
                              ? tr('Not added yet')
                              : m >= goal
                              ? tr('Enough sleep')
                              : tr('{0} h short', [hours(goal - m)]),
                          done: m != null && m >= goal,
                          label: m == null
                              ? tr('Sleep not added')
                              : tr('{0} hours slept', [hours(m)]),
                          kind: RingKind.sleep,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Panel(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr('Hours slept'),
                                style: t.body(weight: FontWeight.w400),
                              ),
                            ),
                            round(
                              Icons.remove,
                              tr('Half an hour less'),
                              () => nudge(-30),
                            ),
                            SizedBox(
                              width: 84,
                              child: Text(
                                m == null ? '–' : hours(m),
                                textAlign: TextAlign.center,
                                style: t.x(24),
                              ),
                            ),
                            round(
                              Icons.add,
                              tr('Half an hour more'),
                              () => nudge(30),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Panel(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Head(
                              tr('This week'),
                              slept.isEmpty
                                  ? tr('nothing yet')
                                  : tr('avg {0} h · {1} of 7 enough', [hours(avg), hit]),
                            ),
                            const SizedBox(height: 10),
                            WeekBars(
                              days: days,
                              values: values,
                              target: goal,
                              max: 600,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _TipChips([
                        (Icons.restaurant_rounded, tr('Short sleep = more hunger')),
                        (Icons.schedule_rounded, tr('Same bedtime every night')),
                        (Icons.local_cafe_outlined, tr('No tea after 17:00')),
                        (Icons.phone_android_rounded, tr('Phone away in bed')),
                      ]),
                    ],
                  ),
                ),
                if (Steps.supported)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Cta(
                      label: tr('Get from Health'),
                      muted: m != null,
                      onTap: () => _fromHealth(context),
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

/// Walk: today's steps against this week's target, the build-up ladder and the week.
class WalkScreen extends StatefulWidget {
  const WalkScreen({
    super.key,
    required this.store,
    required this.steps,
    required this.onRefresh,
  });
  final Store store;
  final int? steps; // from Health Connect / Apple Health, null if unavailable
  final Future<void> Function() onRefresh;
  @override
  State<WalkScreen> createState() => _WalkScreenState();
}

class _WalkScreenState extends State<WalkScreen> {
  Map<String, int>? _week; // from the health store
  List<int>? _hours; // today, hour by hour (health store only)
  late int? _steps = widget.steps;
  bool _loading = false;

  Store get s => widget.store;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await widget.onRefresh();
    final w = await Steps.week(s.lastDays(7));
    final h = await Steps.hourly();
    if (!mounted) return;
    setState(() {
      _week = w;
      _hours = h;
      if (w != null) _steps = w[s.today];
      _loading = false;
    });
  }

  Future<void> _enter() async {
    final v = await askNumber(
      context,
      tr('Steps today'),
      initial: s.manualSteps?.toString(),
      hint: tr('From your phone\'s step counter'),
      max: 100000,
    );
    if (v != null) s.setManualSteps(v.round());
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final fromHealth = _steps != null;
        final walked = _steps ?? s.manualSteps ?? 0;
        final target = s.stepTargetOn(s.today);
        final togo = (target - walked).clamp(0, 1 << 30);
        final km = walked / 1350; // ~0.74 m per step at your height
        final kcal = km * .5 * s.bodyKg; // walking ≈ 0.5 kcal per kg per km
        final week = (s.lap - 1) ~/ 7 + 1;
        final days = s.lastDays(7);

        final weekValues = [
          for (final d in days)
            d == s.today ? walked : _week?[d] ?? s.stepsHistory[d] ?? 0,
        ];
        final logged = weekValues.where((v) => v > 0).toList();
        final avg = logged.isEmpty
            ? 0
            : logged.reduce((a, b) => a + b) ~/ logged.length;
        final hit = [
          for (final (i, d) in days.indexed) weekValues[i] >= s.stepTargetOn(d),
        ].where((x) => x).length;
        final stage = s.lap <= 14
            ? 0
            : s.lap <= 28
            ? 1
            : 2;

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: RefreshIndicator.adaptive(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        _Header(
                          title: tr('Walk'),
                          sub:
                              tr('Week {0} · target {1} steps{2}', [week, thousands(target), s.push == 'steps' ? tr(' until {0}', [niceDate(DateTime.parse(s.pushUntil!))]) : '']),
                        ),
                        const SizedBox(height: 16),
                        Panel(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: RingHero(
                            frac: walked / target,
                            big: thousands(walked),
                            small: tr('of {0} steps', [thousands(target)]),
                            pill: togo == 0
                                ? tr('Target done')
                                : tr('{0} to go', [thousands(togo)]),
                            done: togo == 0,
                            label:
                                tr('{0} of {1} steps', [thousands(walked), thousands(target)]),
                            kind: RingKind.walk,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Tiles([
                          (
                            Icons.straighten_rounded,
                            km.toStringAsFixed(1),
                            tr('km'),
                          ),
                          (
                            Icons.local_fire_department_rounded,
                            '${kcal.round()}',
                            tr('kcal'),
                          ),
                          (
                            Icons.timer_outlined,
                            togo == 0 ? '0' : '${(togo / 105).ceil()}',
                            tr('min to go'),
                          ),
                        ]),
                        if (_hours != null && _hours!.any((h) => h > 0)) ...[
                          const SizedBox(height: 10),
                          Panel(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Head(
                                  tr('Today by the hour'),
                                  tr('most at {0}:00', [_peak(_hours!)]),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 84,
                                  child: Play(
                                    duration: const Duration(
                                      milliseconds: 1200,
                                    ),
                                    curve: Curves.linear,
                                    builder: (context, v, _) => CustomPaint(
                                      painter: _HourBars(_hours!, t, v),
                                      size: Size.infinite,
                                    ),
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
                              _Head(
                                tr('This week'),
                                tr('avg {0} · {1} of 7 on target', [thousands(avg), hit]),
                              ),
                              const SizedBox(height: 10),
                              WeekBars(
                                days: days,
                                values: weekValues,
                                target: target,
                                max: target > 10000 ? target + 2000 : 12000,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Panel(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('The build-up'), style: t.head()),
                              const SizedBox(height: 10),
                              // three steps of the plan; filled up to where you are
                              Row(
                                children: [
                                  for (final (i, (weeks, steps)) in [
                                    (tr('Weeks 1–2'), '7k'),
                                    (tr('Weeks 3–4'), '8k'),
                                    (tr('Weeks 5–12'), '10k'),
                                  ].indexed) ...[
                                    if (i > 0) const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            height: 8,
                                            decoration: BoxDecoration(
                                              color: i <= stage
                                                  ? t.accent
                                                  : t.faint,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            steps,
                                            style: t.x(
                                              18,
                                              color: i == stage
                                                  ? t.ink
                                                  : t.ink2,
                                            ),
                                          ),
                                          Text(
                                            i == stage ? tr('{0} · now', [weeks]) : weeks,
                                            style: t.meta(
                                              i == stage ? t.ink : null,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        _TipChips([
                          (Icons.wb_sunny_outlined, tr('15–20 min after lunch')),
                          (Icons.bedtime_outlined, tr('15–20 min after dinner')),
                          (Icons.directions_run_rounded, tr('Treadmill counts')),
                          (Icons.healing_outlined, tr('Sore? Hold a week')),
                        ]),
                        const SizedBox(height: 16),
                        Text(
                          fromHealth
                              ? tr('From {0}'
                                    ' · pull down to refresh', [Theme.of(context).platform == TargetPlatform.iOS ? 'Apple Health' : 'Health Connect'])
                              : tr('Typed in by hand'),
                          style: t.meta(),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: fromHealth
                      ? Cta(
                          label: _loading ? tr('Refreshing…') : tr('Refresh steps'),
                          muted: true,
                          onTap: _loading ? null : _load,
                        )
                      : Cta(
                          label: tr('Enter today\'s steps'),
                          trailing: thousands(walked),
                          onTap: _enter,
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static int _peak(List<int> h) {
    var best = 0;
    for (var i = 1; i < h.length; i++) {
      if (h[i] > h[best]) best = i;
    }
    return best;
  }
}

/// The day as a ring: a quiet track, a green arc, a dot at its tip.
class _Ring extends CustomPainter {
  _Ring(this.frac, this.t, {this.prints = false});
  final double frac;
  final Daur t;
  final bool prints; // footprints inside the lane, behind the runner

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final c = size.center(Offset.zero),
        r = size.shortestSide / 2 - stroke / 2 - 4;
    final f = frac.clamp(0.0, 1.0);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = t.faint,
    );
    if (f <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -1.5708,
      f * 6.2832,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = t.accent,
    );
    if (prints) {
      // a left-right trail along the inside of the ring, one print per 1/24 of the lap
      for (var i = 0; i < (f * 24).floor(); i++) {
        final a = -1.5708 + (i + .5) / 24 * 6.2832, left = i.isEven;
        final pr = r - stroke / 2 - (left ? 9 : 16);
        final at = c + Offset(pr * math.cos(a), pr * math.sin(a));
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(a + 1.5708 * 2);
        final paint = Paint()..color = t.accent.withValues(alpha: .28);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 4.5, height: 8),
          paint,
        );
        canvas.drawCircle(const Offset(0, -6), 1.8, paint);
        canvas.restore();
      }
    }
    final a = -1.5708 + f * 6.2832;
    final p = c + Offset(r * math.cos(a), r * math.sin(a));
    canvas.drawCircle(p, 11, Paint()..color = t.accent);
    canvas.drawCircle(
      p,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = t.card,
    );
  }

  @override
  bool shouldRepaint(_Ring o) =>
      o.frac != frac || o.t != t || o.prints != prints;
}

/// Steps per hour from 5:00 to now; the busiest hour solid.
class _HourBars extends CustomPainter {
  _HourBars(this.h, this.t, [this.grow = 1]);
  final List<int> h;
  final Daur t;
  final double
  grow; // 0..1: the bars rise left to right, like a wave going through

  @override
  void paint(Canvas canvas, Size size) {
    const first = 5, last = 23;
    final top = h.fold(1, (a, b) => b > a ? b : a);
    final peak = h.indexOf(top);
    const labelH = 16.0;
    final slot = size.width / (last - first + 1);
    for (var hr = first; hr <= last; hr++) {
      final v = hr < h.length ? h[hr] : 0;
      final x = (hr - first) * slot;
      final k = Curves.easeOutBack.transform(
        (grow * 1.6 - (hr - first) / (last - first + 1) * .6).clamp(0, 1),
      );
      final barH = v == 0
          ? 2.0
          : math.max(2.0, (size.height - labelH) * v / top * k);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            x + slot * .18,
            size.height - labelH - barH,
            slot * .64,
            barH,
          ),
          const Radius.circular(3),
        ),
        Paint()
          ..color = hr == peak
              ? t.accent
              : hr < h.length
              ? Color.lerp(t.accentSoft, t.accent, .35)!
              : t.faint,
      );
      if (hr % 6 == 0) {
        final tp = TextPainter(
          text: TextSpan(text: '$hr', style: t.meta()),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(x + slot / 2 - tp.width / 2, size.height - tp.height),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HourBars o) => o.h != h || o.t != t || o.grow != grow;
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.sub, this.menu = const []});
  final String title, sub;
  final List<MenuItem> menu;

  @override
  Widget build(BuildContext context) => PageHeader(
    title,
    sub: sub,
    actions: [if (menu.isNotEmpty) MoreButton(menu)],
  );
}

/// What lives inside a [RingHero]: liquid for water, footprints round the lane for steps, a night
/// sky for sleep.
enum RingKind { plain, water, walk, sleep }

/// A ring that fills to today's target, a dot at its tip; the number inside, a pill under it.
/// The ring runs to its value on a spring (again on every change), the number rolls, and reaching
/// the target throws confetti.
class RingHero extends StatefulWidget {
  const RingHero({
    super.key,
    required this.frac,
    required this.big,
    required this.small,
    required this.pill,
    required this.done,
    required this.label,
    this.kind = RingKind.plain,
  });
  final double frac;
  final String big, small, pill, label;
  final bool done;
  final RingKind kind;

  @override
  State<RingHero> createState() => _RingHeroState();
}

class _RingHeroState extends State<RingHero>
    with SingleTickerProviderStateMixin {
  late final _f = AnimationController.unbounded(vsync: this, value: 0);
  bool _started = false;

  void _run() {
    final to = widget.frac.clamp(0, 1).toDouble();
    if (reduceMotion(context)) {
      _f.value = to;
      return;
    }
    _f.animateWith(SpringSimulation(Springs.runner, _f.value, to, _f.velocity));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _run();
  }

  @override
  void didUpdateWidget(RingHero old) {
    super.didUpdateWidget(old);
    if (old.frac != widget.frac) _run();
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final w = widget;
    return Center(
      child: Semantics(
        label: w.label,
        excludeSemantics: true,
        child: Confetti(
          burst: w.done,
          child: SizedBox.square(
            dimension: 236,
            child: Stack(
              children: [
                // inside the ring
                if (w.kind == RingKind.water)
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: ClipOval(child: Liquid(frac: w.frac)),
                    ),
                  ),
                if (w.kind == RingKind.sleep && w.frac > 0) ...[
                  const Positioned.fill(child: _Stars()),
                  const Positioned(
                    left: 122,
                    top: 16,
                    width: 70,
                    height: 60,
                    child: Zzz(at: Offset(4, 34)),
                  ),
                ],
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _f,
                    builder: (context, _) => CustomPaint(
                      painter: _Ring(
                        _f.value,
                        t,
                        prints: w.kind == RingKind.walk,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 30,
                      vertical: 24,
                    ),
                    // large text shrinks to stay inside the ring
                    child: LayoutBuilder(
                      builder: (context, box) => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: box.maxWidth),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                child: Odometer(
                                  text: w.big,
                                  style: t.x(44, weight: FontWeight.w800),
                                ),
                              ),
                              Text(w.small, style: t.sec()),
                              const SizedBox(height: 8),
                              Pop(
                                trigger: w.done,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: w.done ? t.accent : t.accentSoft,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    w.pill,
                                    textAlign: TextAlign.center,
                                    style: t.meta(
                                      w.done ? t.onAccent : t.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A few stars that twinkle in one after another, then stay lit.
class _Stars extends StatelessWidget {
  const _Stars();

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return IgnorePointer(
      child: Play(
        duration: const Duration(milliseconds: 1800),
        curve: Curves.linear,
        builder: (context, v, _) => CustomPaint(painter: _StarPainter(v, t)),
      ),
    );
  }
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.v, this.t);
  final double v;
  final Daur t;

  static const _at = [
    (.32, .30),
    (.66, .26),
    (.24, .62),
    (.76, .66),
    (.5, .2),
    (.42, .78),
    (.62, .8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, (x, y)) in _at.indexed) {
      final k = ((v - i * .1) / .3).clamp(0.0, 1.0);
      if (k == 0) continue;
      final twinkle = 1 + .6 * math.sin(math.pi * k); // flares as it appears
      final c = Offset(size.width * x, size.height * y),
          r = (i.isEven ? 2.2 : 1.6) * twinkle;
      final p = Paint()..color = t.ink.withValues(alpha: .35 * k);
      canvas.drawCircle(c, r, p);
      canvas.drawLine(
        c - Offset(r * 2, 0),
        c + Offset(r * 2, 0),
        p..strokeWidth = .8,
      );
      canvas.drawLine(c - Offset(0, r * 2), c + Offset(0, r * 2), p);
    }
  }

  @override
  bool shouldRepaint(_StarPainter o) => o.v != v;
}

/// A row of equal tiles: icon, a number, what it is.
class Tiles extends StatelessWidget {
  const Tiles(this.items, {super.key});
  final List<(IconData, String, String)> items;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Row(
      children: [
        for (final (i, (icon, value, label)) in items.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            // the tiles pop up one after another
            child: Play(
              delay: Duration(milliseconds: 200 + 90 * i),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutBack,
              builder: (context, v, child) => Opacity(
                opacity: v.clamp(0, 1),
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - v)),
                  child: child,
                ),
              ),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: t.accent),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value, style: t.x(22)),
                    ),
                    Text(
                      label,
                      style: t.meta(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A section label on the left, its one-line summary on the right.
class _Head extends StatelessWidget {
  const _Head(this.left, this.right);
  final String left, right;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Row(
      children: [
        Expanded(child: Text(left, style: t.head())),
        const SizedBox(width: 8),
        RowEnd(share: .5, child: Text(right, style: t.sec())),
      ],
    );
  }
}

/// Tips as quiet chips, one icon and a few words each.
class _TipChips extends StatelessWidget {
  const _TipChips(this.tips);
  final List<(IconData, String)> tips;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (icon, text) in tips)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: ShapeDecoration(
              color: t.accentSoft,
              shape: const StadiumBorder(),
            ),
            child: Stat(icon, text, color: t.ink, size: 13),
          ),
      ],
    );
  }
}

/// Seven daily capsules with a dashed target line; the days that met it are solid.
class WeekBars extends StatelessWidget {
  const WeekBars({
    super.key,
    required this.days,
    required this.values,
    required this.target,
    required this.max,
  });
  final List<String> days;
  final List<int> values;
  final int target, max;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    const h = 92.0;
    return SizedBox(
      height: h + 24,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 24 + h * (target / max).clamp(0, 1),
            child: CustomPaint(
              painter: _Dash(t.outline),
              size: const Size.fromHeight(1.5),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, d) in days.indexed)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // the week grows in, day by day
                      Play(
                        delay: Duration(milliseconds: 150 + 60 * i),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutBack,
                        builder: (context, v, _) => Container(
                          height: (h * (values[i] / max) * v)
                              .clamp(3, h)
                              .toDouble(),
                          margin: const EdgeInsets.symmetric(horizontal: 9),
                          decoration: BoxDecoration(
                            // solid once the target is met; today solid either way
                            color: values[i] >= target || i == days.length - 1
                                ? t.accent
                                : values[i] > 0
                                ? Color.lerp(t.accentSoft, t.accent, .3)
                                : t.faint,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 24,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              i == days.length - 1
                                  ? tr('Today')
                                  : _dayLetters[DateTime.parse(d).weekday - 1],
                              style: t.meta(
                                i == days.length - 1 ? t.ink : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Dash extends CustomPainter {
  _Dash(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = c
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dash o) => o.c != c;
}
