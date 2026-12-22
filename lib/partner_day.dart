import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'activity_anim.dart';
import 'adaptive.dart' show backIcon;
import 'cloud.dart';
import 'coaching.dart' show NotesThread, ago;
import 'friends.dart' show Face;
import 'motion.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show thousands;
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show litres;

/// A partner's day, live (helperPage for the 'partner' role), with notes and Unlink underneath.
class PartnerPage extends StatelessWidget {
  const PartnerPage({
    super.key,
    required this.owner,
    required this.name,
    required this.store,
  });
  final String owner, name;
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder(
          stream: Cloud.instance.progress(owner, partner: true),
          builder: (context, snap) {
            final p = snap.data;
            final first = (p?.name ?? name).split(' ').first;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (p == null) ...[
                  PageHeader(name),
                  const SizedBox(height: 16),
                  Panel(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: snap.connectionState == ConnectionState.waiting
                          ? const CircularProgressIndicator.adaptive()
                          : Text(
                              'Shows up once they open Daur',
                              style: t.sec(),
                              textAlign: TextAlign.center,
                            ),
                    ),
                  ),
                ] else
                  PartnerDay(
                    d: p.data,
                    name: p.name,
                    photo: p.photo,
                    at: p.at,
                    onNote: (text) =>
                        Cloud.instance.addNote(owner, text, 'partner'),
                  ),
                const SectionHead('Notes'),
                NotesThread(owner: owner, role: 'partner', store: store),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: () async {
                    if (await confirmPop(
                      context,
                      'Unlink $first?',
                      'You both stop seeing each other\'s progress.',
                      'Unlink',
                      destructive: true,
                    )) {
                      await Cloud.instance.unlinkPartner(owner);
                      if (context.mounted) Navigator.maybePop(context);
                    }
                  },
                  child: Text('Unlink', style: t.sec(t.alert)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Their day in the shape of your own Today: the calorie ring with protein and meals under it, the
/// four meals as cards (a heart on each one done sends "Loved your lunch"), then water, steps,
/// sleep, gym and weight.
class PartnerDay extends StatefulWidget {
  const PartnerDay({
    super.key,
    required this.d,
    required this.name,
    this.photo,
    this.at,
    this.onNote,
  });
  final Map<String, dynamic> d; // Store.partnerSummary's shape
  final String name;
  final String? photo;
  final DateTime? at;
  final Future<String?> Function(String text)? onNote;

  @override
  State<PartnerDay> createState() => _PartnerDayState();
}

class _PartnerDayState extends State<PartnerDay> {
  final _loved = <int>{}; // meals hearted on this visit

  int _n(String k) => (widget.d[k] as num?)?.toInt() ?? 0;

  Future<void> _love(int i, String meal) async {
    if (_loved.contains(i) || widget.onNote == null) return;
    HapticFeedback.mediumImpact();
    setState(() => _loved.add(i));
    final msg = await widget.onNote!('Loved your ${meal.toLowerCase()}');
    if (msg != null && mounted) {
      setState(() => _loved.remove(i));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final d = widget.d;
    final first = widget.name.split(' ').first;
    final meals = (d['meals'] as List? ?? const []).cast<Map>();
    final extras = (d['extras'] as List? ?? const []).cast<Map>();
    final hidden = (d['hidden'] as List? ?? const []).cast<String>();
    final today = d['day'] == dayKey(DateTime.now());
    final legs = !today
        ? 0
        : meals
              .where((m) => const ['done', 'skipped'].contains(m['status']))
              .length;
    // what they last published is an earlier day's: today starts at 0
    int now(String k) => today ? _n(k) : 0;
    final water = now('water'), steps = now('steps');
    final slept = today && d['sleepMin'] != null;
    var i = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(t, first, today),
        const SizedBox(height: 16),
        SlideIn(
          i: i++,
          after: Duration.zero,
          child: _DayCard(
            kcal: now('kcal'),
            goal: math.max(1, _n('kcalGoal')),
            gaining: _n('goal') == 2,
            protein: now('protein'),
            range: [
              for (final x in d['proteinRange'] as List? ?? const [])
                (x as num).toInt(),
            ],
            legs: legs,
            of: math.max(1, math.min(4, meals.length)),
            burnLeft: now('burnLeft'),
            weekExtra: _n('weekExtra'),
          ),
        ),
        const SectionHead('Meals'),
        for (final (n, m) in meals.take(4).indexed) ...[
          if (n > 0) const SizedBox(height: 10),
          SlideIn(
            i: i++,
            after: const Duration(milliseconds: 60),
            child: _meal(t, n, m, today),
          ),
        ],
        if (today && extras.isNotEmpty) ...[
          const SizedBox(height: 10),
          RowGroup(
            children: [
              for (final e in extras)
                RowLine(
                  leading: IconDisc(
                    foodIcon(e['name'] as String? ?? ''),
                    size: 40,
                  ),
                  title: e['name'] as String? ?? 'Extra',
                  sub: 'Extra',
                  value: '${e['kcal']} kcal',
                ),
            ],
          ),
        ],
        const SectionHead('Habits'),
        Panel(
          padding: EdgeInsets.zero,
          child: Stack(
            children: [
              Positioned.fill(
                child: Liquid(frac: water / math.max(1, _n('waterGoal'))),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(t, Icons.water_drop_outlined, 'Water'),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${litres(water)} L',
                            style: t.x(26, weight: FontWeight.w800),
                          ),
                          TextSpan(
                            text: '  of ${litres(_n('waterGoal'))} L',
                            style: t.sec(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _pair(
          _Small(
            icon: Icons.directions_walk_rounded,
            label: 'Steps',
            value: thousands(steps),
            sub: 'of ${thousands(_n('stepTarget'))}',
            bar: Meter(
              frac: steps / math.max(1, _n('stepTarget')),
              delay: const Duration(milliseconds: 300),
            ),
          ),
          _Small(
            icon: Icons.bedtime_outlined,
            label: 'Sleep',
            value: slept
                ? '${(_n('sleepMin') / 60).toStringAsFixed(1)} h'
                : '–',
            sub: slept ? 'last night' : 'not logged',
          ),
        ),
        const SizedBox(height: 10),
        _pair(
          _Small(
            icon: Icons.fitness_center_rounded,
            label: 'Gym',
            value: '${_n('gymThisWeek')} of 3',
            sub: 'this week',
            bar: StepBar(n: 3, done: _n('gymThisWeek')),
          ),
          _weight(hidden.contains('weight')),
        ),
      ],
    );
  }

  /// Back, their face, the name, when it was sent, and their streak.
  Widget _header(Daur t, String first, bool today) => Row(
    children: [
      if (Navigator.canPop(context))
        IconButton(
          onPressed: () => Navigator.maybePop(context),
          tooltip: 'Back',
          icon: Icon(backIcon(context), color: t.ink),
        ),
      Face(name: first, photo: widget.photo, size: 48),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              first,
              style: t.title(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              today
                  ? 'Day ${_n('lap')} · ${ago(widget.at)}'
                  : 'Not opened Daur today',
              style: t.meta(),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Semantics(
        label: '${_n('streak')} day streak',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
          decoration: ShapeDecoration(
            color: t.card,
            shape: const StadiumBorder(),
            shadows: t.lift,
          ),
          child: FlameCount(count: _n('streak'), color: t.accent),
        ),
      ),
    ],
  );

  Widget _weight(bool private) {
    final now = (widget.d['nowKg'] as num?)?.toDouble(),
        start = (widget.d['startKg'] as num?)?.toDouble();
    return _Small(
      icon: private
          ? Icons.lock_outline_rounded
          : Icons.monitor_weight_outlined,
      label: 'Weight',
      value: private
          ? 'Private'
          : now == null || start == null
          ? '–'
          : '${now <= start ? '−' : '+'}${(now - start).abs().toStringAsFixed(1)} kg',
      sub: private ? 'kept private' : 'since day 1',
    );
  }

  /// One meal, as on Today: the icon, the name and when, what they ate when they share it, and a
  /// heart to cheer it once it's done.
  Widget _meal(Daur t, int i, Map m, bool today) {
    final status = today ? m['status'] as String? ?? 'todo' : 'todo';
    final done = status == 'done', next = status == 'next';
    final off = status == 'skipped' || status == 'fasting';
    final name = m['name'] as String? ?? '';
    final food = m['food'] as String?;
    final window = m['window'] as String? ?? '';
    final when = switch (status) {
      'done' => m['time'] as String? ?? '',
      'skipped' => 'Skipped',
      'fasting' => 'Fasting',
      'next' => 'Next · $window',
      _ => window,
    };
    final kcal = '${m['kcal']} kcal';
    return Panel(
      tint: next ? t.accentSoft : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        children: [
          IconDisc(
            mealIcon('m${i + 1}'),
            size: 46,
            fill: done
                ? t.accent
                : next
                ? t.card
                : null,
            color: done
                ? t.onAccent
                : off
                ? t.ink2
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(name, style: t.body(color: off ? t.ink2 : t.ink)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        when,
                        style: t.meta(next ? t.accent : null),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  done
                      ? (food == null ? kcal : '$kcal · $food')
                      : off
                      ? food ?? 'No meal logged'
                      : (food == null ? 'Not logged yet' : 'Plans $food'),
                  style: t.sec(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (done && widget.onNote != null) ...[
            const SizedBox(width: 4),
            LoveButton(
              loved: _loved.contains(i),
              onTap: () => _love(i, name.isEmpty ? 'meal' : name),
            ),
          ],
        ],
      ),
    );
  }
}

Widget _label(Daur t, IconData icon, String label) => Row(
  children: [
    Icon(icon, size: 18, color: t.accent),
    const SizedBox(width: 6),
    Flexible(
      child: Text(
        label,
        style: t.sec(t.ink).copyWith(fontWeight: FontWeight.w600),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  ],
);

Widget _pair(Widget a, Widget b) => IntrinsicHeight(
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  ),
);

/// A habit at a glance: label, value, a quiet line, and a bar when there's a target.
class _Small extends StatelessWidget {
  const _Small({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    this.bar,
  });
  final IconData icon;
  final String label, value, sub;
  final Widget? bar;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return MergeSemantics(
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(t, icon, label),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: t.x(26, weight: FontWeight.w800)),
            ),
            Text(sub, style: t.sec()),
            if (bar != null) ...[const SizedBox(height: 12), bar!],
          ],
        ),
      ),
    );
  }
}

/// Their calories, like the card on Today: eaten, what's left on the ring, what the week is over
/// by; protein and meals under it; a note when today went over.
class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.kcal,
    required this.goal,
    required this.gaining,
    required this.protein,
    required this.range,
    required this.legs,
    required this.of,
    required this.burnLeft,
    required this.weekExtra,
  });
  final int kcal, goal, protein, legs, of, burnLeft, weekExtra;
  final bool gaining; // over the target is fine
  final List<int> range; // protein, from and to

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final left = goal - kcal;
    final over = left < 0 && !gaining;
    final closed = legs >= of;
    return Confetti(
      burst: closed,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 18),
        child: Column(
          children: [
            Semantics(
              label:
                  '${thousands(left.abs())} kcal ${over ? 'over' : 'left'}. ${thousands(kcal)} of ${thousands(goal)} kcal eaten, ${thousands(weekExtra)} extra this week',
              excludeSemantics: true,
              child: Row(
                children: [
                  Expanded(child: _side(t, thousands(kcal), 'Eaten')),
                  Ring(
                    frac: kcal / goal,
                    size: 164,
                    gap: true,
                    over: over,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Odometer(
                              text: thousands(left.abs()),
                              style: t.x(
                                38,
                                weight: FontWeight.w800,
                                color: over ? t.alert : t.ink,
                              ),
                            ),
                            Text(
                              over
                                  ? 'kcal over'
                                  : left <= 0
                                  ? 'target eaten'
                                  : 'kcal left',
                              style: t.sec(over ? t.alert : null),
                            ),
                            Text('of ${thousands(goal)}', style: t.meta()),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _side(
                      t,
                      '${weekExtra > 0 ? '+' : ''}${thousands(weekExtra)}',
                      'Week extra',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _goal(
                    t,
                    'Protein',
                    range.length < 2
                        ? '$protein g'
                        : '$protein / ${range[0]}–${range[1]} g',
                    Meter(
                      frac: range.isEmpty
                          ? 0
                          : protein / math.max(1, range.first),
                      delay: const Duration(milliseconds: 250),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _goal(
                    t,
                    'Meals',
                    '$legs / $of',
                    StepBar(n: of, done: legs),
                  ),
                ),
              ],
            ),
            if (burnLeft > 0 || closed) ...[
              const SizedBox(height: 16),
              Pop(
                trigger: burnLeft,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: burnLeft > 0 ? t.alertSoft : t.accentSoft,
                    borderRadius: BorderRadius.circular(Daur.rInner),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        burnLeft > 0
                            ? Icons.local_fire_department_rounded
                            : Icons.check_circle_rounded,
                        size: 20,
                        color: burnLeft > 0 ? t.alert : t.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          burnLeft > 0
                              ? '${thousands(burnLeft)} kcal over today'
                              : 'Closed today',
                          style: t
                              .sec(t.ink)
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _side(Daur t, String value, String label) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        children: [
          Odometer(text: value, style: t.x(22)),
          const SizedBox(height: 2),
          Text(label, style: t.meta()),
        ],
      ),
    ),
  );

  Widget _goal(Daur t, String label, String value, Widget bar) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text(label, style: t.meta(t.ink)),
          const SizedBox(width: 6),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(value, style: t.meta()),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      bar,
    ],
  );
}
