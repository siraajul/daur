import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'adaptive.dart';
import 'cloud.dart';
import 'coaching.dart' show helperPage;
import 'dau.dart';
import 'friends.dart' show CodeBlock, CodeEntry, ErrorNote, Face;
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, thousands;
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show litres;

/// Together → Partner: two people see each other's day side by side. One shares a code, the other enters
/// it, and it links both ways (cloud.dart: a partner's join carries their own code back).
class CoupleScreen extends StatefulWidget {
  const CoupleScreen({super.key, required this.store});
  final Store store;
  @override
  State<CoupleScreen> createState() => _CoupleScreenState();
}

class _CoupleScreenState extends State<CoupleScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _invite() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await Cloud.instance.createInvite('partner');
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await Cloud.instance.joinAsHelper(_code.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, c]),
      builder: (context, _) {
        final s = widget.store;
        final partner = s.helping
            .where((h) => h['role'] == 'partner')
            .firstOrNull;
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Couple'), sub: tr('You see each other\'s day')),
                const SizedBox(height: 16),
                if (!c.signedIn)
                  SlideIn(
                    i: 0,
                    after: Duration.zero,
                    child: Intro(
                      icon: Icons.favorite_outline_rounded,
                      title: tr('Do it together'),
                      points: [
                        (
                          Icons.restaurant_outlined,
                          tr('Meals, water, steps, gym and weight, side by side'),
                        ),
                        (
                          Icons.local_fire_department_outlined,
                          tr('A streak you keep together'),
                        ),
                        (
                          Icons.emoji_events_outlined,
                          tr('A race every week, with a stake for the loser'),
                        ),
                      ],
                      actions: [
                        GoogleButton(
                          busy: c.busy,
                          onPressed: () => c.signInWithGoogle(),
                        ),
                      ],
                    ),
                  )
                else if (partner == null)
                  ..._invitation(context, s, c)
                else ...[
                  _Together(store: s, partner: partner),
                  SectionHead(tr('What {0} sees', [partner['name']!.split(' ').first])),
                  RowGroup(
                    children: [
                      for (final (what, icon, label, sub) in [
                        (
                          'weight',
                          Icons.monitor_weight_outlined,
                          tr('My weight'),
                          tr('kg and the change since day 1'),
                        ),
                        (
                          'meals',
                          Icons.restaurant_outlined,
                          tr('What I eat'),
                          tr('the food itself; meals done and kcal still show'),
                        ),
                      ])
                        MergeSemantics(
                          child: RowLine(
                            icon: icon,
                            title: label,
                            sub: sub,
                            onTap: () => s.setPartnerHide(
                              what,
                              !s.partnerHides.contains(what),
                            ),
                            trailing: Switch.adaptive(
                              value: !s.partnerHides.contains(what),
                              onChanged: (v) => s.setPartnerHide(what, !v),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (_error != null) ErrorNote(_error!),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Not linked yet: the two of you with an empty place, then your code, then theirs.
  List<Widget> _invitation(BuildContext context, Store s, Cloud c) {
    final code = s.inviteCodes['partner'];
    return [
      SideBySide(
        me: s.coachSummary(),
        them: null,
        name: '',
        myPhoto: c.user?.photoURL,
      ),
      const SizedBox(height: 10),
      if (code == null)
        Cta(label: tr('Invite your partner'), onTap: _busy ? null : _invite)
      else
        CodeBlock(
          label: tr('Share it with your partner'),
          code: code,
          share:
              tr('Let\'s see each other\'s progress on Daur: install it, open Together → Partner and enter {0}', [code]),
          note: tr('Linked once they enter it in their Daur'),
          more: MoreButton([
            MenuItem(
              tr('Stop this code'),
              () => c.revokeInvite('partner'),
              destructive: true,
            ),
          ]),
        ),
      SectionHead(tr('Got their code?')),
      CodeEntry(
        controller: _code,
        busy: _busy,
        onJoin: _join,
        hint: tr('THEIR CODE'),
      ),
    ];
  }
}

/// The two of you, live, with the way into their whole day.
class _Together extends StatelessWidget {
  const _Together({required this.store, required this.partner});
  final Store store;
  final Map<String, String> partner;

  void _open(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => helperPage(partner, store)),
  );

  @override
  Widget build(BuildContext context) {
    final name = partner['name']!.split(' ').first;
    return StreamBuilder(
      stream: Cloud.instance.progress(partner['owner']!, partner: true),
      builder: (context, snap) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SideBySide(
            me: store.coachSummary(),
            them: snap.data?.data,
            name: name,
            myPhoto: Cloud.instance.user?.photoURL,
            photo: snap.data?.photo,
            loading: snap.connectionState == ConnectionState.waiting,
            onStake: store.setStake,
            onOpen: () => _open(context),
            onNudge: (text) async {
              final msg = await Cloud.instance.addNote(
                partner['owner']!,
                text,
                'partner',
              );
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(msg ?? tr('Sent to {0}', [name]))));
              }
            },
          ),
          const SizedBox(height: 16),
          Cta(
            label: tr('{0}\'s day', [name]),
            trailing: tr('meals, gym, notes'),
            onTap: () => _open(context),
          ),
        ],
      ),
    );
  }
}

/// The couple page: the two of you with the day as a ring round each face and the streak you keep
/// between you, one-tap nudges, today head to head, the week with a heart on days you both closed,
/// the race and a team step goal. [them] is null until they've published; before linking, [name] is
/// empty and the partner's place is an invite.
class SideBySide extends StatelessWidget {
  const SideBySide({
    super.key,
    required this.me,
    required this.them,
    required this.name,
    this.myPhoto,
    this.photo,
    this.loading = false,
    this.onNudge,
    this.onStake,
    this.onOpen,
  });
  final Map<String, dynamic> me;
  final Map<String, dynamic>? them;
  final String name;
  final String? myPhoto, photo;
  final bool loading;
  final ValueChanged<String>? onNudge;
  final ValueChanged<String?>?
  onStake; // set the race's stake (null where it can't be set)
  final VoidCallback? onOpen; // their whole day, from their face

  static int _n(Map d, String k) => (d[k] as num?)?.toInt() ?? 0;

  /// Meals logged or skipped today: 100 m of the lap each, like Today's track.
  static int legs(Map d) => (d['meals'] as List? ?? const [])
      .where((m) => const ['done', 'skipped'].contains((m as Map)['status']))
      .length;

  /// The last 7 days, day → (meals, steps, step target, water glasses).
  static Map<String, (int, int, int, int)> days(Map? d) => {
    for (final x in (d?['days'] as List? ?? const []).cast<List>())
      x[0] as String: (
        (x[1] as num).toInt(),
        (x[2] as num).toInt(),
        (x[3] as num).toInt(),
        x.length > 4 ? (x[4] as num).toInt() : 0,
      ),
  };

  static double _of(Map d, String k, String goal) =>
      _n(d, k) / math.max(1, _n(d, goal));

  static double _lost(Map d) {
    final now = (d['nowKg'] as num?)?.toDouble(),
        start = (d['startKg'] as num?)?.toDouble();
    return now == null || start == null ? 0 : start - now;
  }

  static String _kg(Map d) {
    if ((d['hidden'] as List? ?? const []).contains('weight')) return tr('Private');
    final now = (d['nowKg'] as num?)?.toDouble(),
        start = (d['startKg'] as num?)?.toDouble();
    if (now == null || start == null) return '–';
    return tr('{0}{1} kg', [now <= start ? '−' : '+', (now - start).abs().toStringAsFixed(1)]);
  }

  /// (icon, label, value, bar 0..1 given the other person's map). Targets are each person's own;
  /// weight lost is measured against whoever has lost more.
  static List<(IconData, String, String Function(Map), double Function(Map, Map))> get rows => [
        (
          Icons.restaurant_outlined,
          tr('Food'),
          (d) => thousands(_n(d, 'kcal')),
          (d, _) => _of(d, 'kcal', 'kcalGoal'),
        ),
        // kcal over their own target, added up this week: the longer bar ate more extra
        (
          Icons.local_fire_department_outlined,
          tr('Extra kcal'),
          (d) =>
              '${_n(d, 'weekExtra') > 0 ? '+' : ''}${thousands(_n(d, 'weekExtra'))}',
          (d, o) =>
              _n(d, 'weekExtra') /
              math.max(1, math.max(_n(d, 'weekExtra'), _n(o, 'weekExtra'))),
        ),
        (
          Icons.water_drop_outlined,
          tr('Water'),
          (d) => tr('{0} L', [litres(_n(d, 'water'))]),
          (d, _) => _of(d, 'water', 'waterGoal'),
        ),
        (
          Icons.directions_walk_rounded,
          tr('Steps'),
          (d) => thousands(_n(d, 'steps')),
          (d, _) => _of(d, 'steps', 'stepTarget'),
        ),
        (
          Icons.fitness_center_rounded,
          tr('Gym'),
          (d) => tr('{0} of 3', [_n(d, 'gymThisWeek')]),
          (d, _) => _n(d, 'gymThisWeek') / 3,
        ),
        (
          Icons.monitor_weight_outlined,
          tr('Since day 1'),
          _kg,
          (d, o) =>
              math.max(0, _lost(d)) /
              math.max(.1, math.max(_lost(d), _lost(o))),
        ),
      ];

  static List<String> get nudges => [
    tr('Proud of you'),
    tr('Gym together tonight?'),
    tr('Drink some water'),
    tr('Walk after dinner?'),
  ];

  /// A summary from an earlier day: today's counts start again at 0, the week's stay.
  static Map<String, dynamic> _fresh(Map<String, dynamic> d, bool stale) =>
      stale ? {...d, 'kcal': 0, 'water': 0, 'steps': 0} : d;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final linked = name.isNotEmpty;
    final stale = this.them != null && this.them!['day'] != me['day'];
    final them = this.them == null ? null : _fresh(this.them!, stale);
    final mine = legs(me), theirs = them == null || stale ? 0 : legs(them);
    // a streak kept together: both logged on each of the last N days, so N is the shorter one
    final together = them == null
        ? 0
        : math.min(_n(me, 'streak'), _n(them, 'streak'));
    final gap = (mine - theirs).abs();
    final meals = gap == 1 ? tr('meal') : tr('meals');
    final both = mine == 4 && theirs == 4;
    final line = !linked
        ? tr('Invite your partner to start a streak')
        : them == null
        ? (loading ? ' ' : tr('Shows up once they open Daur'))
        : stale
        ? tr('{0} hasn\'t opened Daur today', [name])
        : both
        ? tr('You both closed today')
        : gap == 0
        ? tr('Level · keep pace')
        : mine > theirs
        ? tr('You\'re {0} {1} ahead · nudge {2}', [gap, meals, name])
        : tr('{0} is {1} {2} ahead · catch up', [name, gap, meals]);
    final other = them;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // both closed today: confetti, also when the page opens on such a day
        Confetti(
          burst: both,
          onShow: true,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Side(
                        name: tr('You'),
                        photo: myPhoto,
                        meals: mine,
                        color: t.accent,
                      ),
                    ),
                    _Between(together: together, linked: linked),
                    Expanded(
                      child: linked
                          ? _Side(
                              name: name,
                              photo: photo,
                              meals: them == null ? null : theirs,
                              color: t.ink,
                              onTap: onOpen,
                            )
                          : const _EmptySide(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (both) ...[
                      const Dau(mood: DauMood.cheer, size: 44),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        line,
                        style: t.body(),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
                if (linked && them != null)
                  Text(
                    tr('One logged meal each keeps the streak'),
                    style: t.meta(),
                    textAlign: TextAlign.center,
                  ),
                if (linked && onNudge != null) ...[
                  const SizedBox(height: 16),
                  _Nudges(name: name, onNudge: onNudge!),
                ],
              ],
            ),
          ),
        ),
        if (linked) ...[
          SectionHead(tr('Today')),
          SlideIn(
            i: 0,
            child: Panel(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: _who(t, tr('You'), t.accent)),
                      const SizedBox(width: 12),
                      Flexible(child: _who(t, name, t.ink)),
                    ],
                  ),
                  for (final (icon, label, value, frac) in rows)
                    _Versus(
                      icon: icon,
                      label: label,
                      mine: value(me),
                      theirs: other == null ? '–' : value(other),
                      a: frac(me, other ?? const {}),
                      b: other == null ? 0 : frac(other, me),
                    ),
                ],
              ),
            ),
          ),
        ],
        SectionHead(tr('This week')),
        SlideIn(
          i: 1,
          child: _Week(
            mine: days(me),
            theirs: days(them),
            linked: linked,
            name: name,
          ),
        ),
        if (linked && them != null) ...[
          const SizedBox(height: 10),
          SlideIn(
            i: 2,
            child: _Race(
              me: me,
              them: this.them!,
              name: name,
              myPhoto: myPhoto,
              photo: photo,
              onStake: onStake,
            ),
          ),
          const SizedBox(height: 10),
          SlideIn(
            i: 3,
            child: _TeamSteps(mine: days(me), theirs: days(them), name: name),
          ),
        ],
      ],
    );
  }
}

/// Whose colour is whose: a dot and a name.
Widget _who(Daur t, String name, Color c) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    ),
    const SizedBox(width: 6),
    Flexible(
      child: Text(
        name,
        style: t.meta(t.ink),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  ],
);

/// One of the two: the face, today's meals as the ring round it, the name and the count.
class _Side extends StatelessWidget {
  const _Side({
    required this.name,
    required this.photo,
    required this.meals,
    required this.color,
    this.onTap,
  });
  final String name;
  final String? photo;
  final int? meals; // null: nothing from them yet
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final body = Column(
      children: [
        Face(
          name: name,
          photo: photo,
          size: 92,
          stroke: 7,
          ring: (meals ?? 0) / 4,
          color: color,
        ),
        const SizedBox(height: 8),
        Text(
          name,
          style: t.body(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            meals == null ? '–' : tr('{0} of 4 meals', [meals]),
            style: t.meta(),
          ),
        ),
      ],
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      hint: tr('Opens their day'),
      child: Press(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: body,
        ),
      ),
    );
  }
}

/// The partner's place before there is one: a dashed ring with a plus.
class _EmptySide extends StatelessWidget {
  const _EmptySide();

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Column(
      children: [
        CustomPaint(
          painter: _Dashes(t.outline),
          child: SizedBox.square(
            dimension: 92,
            child: Icon(Icons.add_rounded, size: 34, color: t.accent),
          ),
        ),
        const SizedBox(height: 8),
        Text(tr('Your partner'), style: t.body(color: t.ink2), maxLines: 1),
      ],
    );
  }
}

class _Dashes extends CustomPainter {
  _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - 2,
    );
    const n = 20, step = 2 * math.pi / n;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(rect, i * step, step * .5, false, p);
    }
  }

  @override
  bool shouldRepaint(_Dashes o) => o.color != color;
}

/// Between the two faces: the streak they keep together.
class _Between extends StatelessWidget {
  const _Between({required this.together, required this.linked});
  final int together;
  final bool linked;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return SizedBox(
      width: 84,
      height: 92,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: linked
            ? Semantics(
                label: tr('{0} days together', [together]),
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FlameCount(
                      count: together,
                      color: together > 0 ? t.accent : t.ink2,
                      size: 26,
                      textSize: 30,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      together == 1 ? tr('day together') : tr('days together'),
                      style: t.meta(),
                    ),
                  ],
                ),
              )
            : Icon(Icons.favorite_rounded, size: 30, color: t.accent),
      ),
    );
  }
}

/// One-tap messages, each a green pill with a heart.
class _Nudges extends StatelessWidget {
  const _Nudges({required this.name, required this.onNudge});
  final String name;
  final ValueChanged<String> onNudge;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Semantics(
      container: true,
      label: tr('Nudge {0}', [name]),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            for (final text in SideBySide.nudges)
              ActionChip(
                avatar: Icon(Icons.favorite_rounded, size: 16, color: t.accent),
                label: Text(
                  text,
                  style: t.sec(t.ink).copyWith(fontWeight: FontWeight.w600),
                ),
                backgroundColor: t.accentSoft,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onNudge(text);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// One thing, head to head: your figure, what it is, theirs, over two bars that grow apart from
/// the middle.
class _Versus extends StatelessWidget {
  const _Versus({
    required this.icon,
    required this.label,
    required this.mine,
    required this.theirs,
    required this.a,
    required this.b,
  });
  final IconData icon;
  final String label, mine, theirs;
  final double a, b; // 0..1

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    Widget figure(String s, Color c, Alignment at) => Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: at,
        child: Text(s, style: t.x(18, color: c)),
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          children: [
            Row(
              children: [
                figure(mine, t.accent, Alignment.centerLeft),
                const SizedBox(width: 6),
                Icon(icon, size: 17, color: t.ink2),
                const SizedBox(width: 5),
                Text(label, style: t.meta()),
                const SizedBox(width: 6),
                figure(theirs, t.ink, Alignment.centerRight),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  // the left bar grows from the middle too
                  child: Transform.flip(
                    flipX: true,
                    child: Meter(
                      frac: a,
                      delay: const Duration(milliseconds: 250),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Meter(
                    frac: b,
                    color: t.ink,
                    delay: const Duration(milliseconds: 250),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The last 7 days: your meals as the outer ring, theirs inside it, and a heart that beats once
/// where you both closed the day.
class _Week extends StatelessWidget {
  const _Week({
    required this.mine,
    required this.theirs,
    required this.linked,
    required this.name,
  });
  final Map<String, (int, int, int, int)> mine, theirs;
  final bool linked;
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final ds = mine.keys.toList();
    if (ds.isEmpty) return const SizedBox.shrink();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
      child: Column(
        children: [
          Row(
            children: [
              for (final (i, d) in ds.indexed)
                Expanded(child: _day(t, i, d, i == ds.length - 1)),
            ],
          ),
          if (linked) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                _who(t, tr('You'), t.accent),
                _who(t, name, t.ink),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.favorite_rounded, size: 14, color: t.accent),
                    const SizedBox(width: 5),
                    Text(tr('both closed'), style: t.meta(t.ink)),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _day(Daur t, int i, String d, bool today) {
    final a = mine[d]?.$1 ?? 0, b = theirs[d]?.$1 ?? 0;
    final both = a >= 4 && b >= 4;
    Widget ring(int n, Color c, double size, Widget? child) => SizedBox.square(
      dimension: size,
      child: SpringValue(
        value: (n / 4).clamp(0, 1).toDouble(),
        delay: Duration(milliseconds: 60 * i),
        builder: (context, v) => CustomPaint(
          painter: RingPainter(v, t, stroke: 4, color: c),
          child: Center(child: child),
        ),
      ),
    );
    return Semantics(
      label:
          '${today ? tr('Today') : dayLetter(DateTime.parse(d).weekday)}: ${both
              ? tr('both closed')
              : linked
              ? tr('you {0}, {1} {2} of 4 meals', [a, name, b])
              : tr('{0} of 4 meals', [a])}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            dayLetter(DateTime.parse(d).weekday),
            style: today
                ? t.meta(t.ink).copyWith(fontWeight: FontWeight.w800)
                : t.meta(),
          ),
          const SizedBox(height: 7),
          both
              ? Play(
                  delay: Duration(milliseconds: 80 * i + 200),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.linear,
                  builder: (context, v, child) => Transform.scale(
                    scale: 1 + .18 * math.sin(math.pi * v),
                    child: child,
                  ),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: t.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.favorite_rounded,
                      size: 20,
                      color: t.onAccent,
                    ),
                  ),
                )
              : ring(a, t.accent, 38, linked ? ring(b, t.ink, 25, null) : null),
        ],
      ),
    );
  }
}

/// This week's race, Saturday to Friday: points for each of you, who leads, and the fun stake the
/// loser pays (either of you sets it; the newer one counts).
class _Race extends StatelessWidget {
  const _Race({
    required this.me,
    required this.them,
    required this.name,
    required this.myPhoto,
    required this.photo,
    required this.onStake,
  });
  final Map<String, dynamic> me, them;
  final String name;
  final String? myPhoto, photo;
  final ValueChanged<String?>? onStake;

  static const stakes = [
    'Makes tea',
    'Cooks dinner',
    'Gives a massage',
    'Picks the movie',
    'Does the dishes',
  ];

  Future<void> _pick(BuildContext context, String? now) async {
    final t = Daur.of(context);
    final text = TextEditingController(text: stakes.contains(now) ? '' : now);
    final r = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: t.sheet,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('The loser…'), style: t.x(22, color: t.sheetInk)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final x in stakes)
                  ChoiceChip(
                    label: Text(
                      tr(x),
                      style: t
                          .sec(x == now ? t.onAccent : t.ink)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    selected: x == now,
                    showCheckmark: false,
                    selectedColor: t.accent,
                    backgroundColor: t.accentSoft,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 10,
                    ),
                    onSelected: (_) => Navigator.pop(context, x),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              cursorColor: t.accent,
              decoration: InputDecoration(
                hintText: tr('Or your own, e.g. Buys fuchka'),
                hintStyle: t.sec(),
                filled: true,
                fillColor: t.ground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Daur.rInner),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (v) => Navigator.pop(context, v.trim()),
            ),
            if (now != null)
              TextButton(
                onPressed: () => Navigator.pop(context, ''),
                child: Text(tr('No stake')),
              ),
          ],
        ),
      ),
    );
    text.dispose();
    if (r != null) onStake!(r.isEmpty ? null : r);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final today = me['day'] as String? ?? dayKey(DateTime.now());
    final from = raceWeekStart(today);
    final a = racePoints(me, from), b = racePoints(them, from);
    final day =
        DateTime.parse(today).difference(DateTime.parse(from)).inDays + 1;
    final top = math.max(1, math.max(a, b));
    // the newer stake counts: either of you can change it
    final mineNewer =
        (me['stakeAt'] as String? ?? '').compareTo(
          them['stakeAt'] as String? ?? '',
        ) >=
        0;
    final stake = (mineNewer ? me['stake'] : them['stake']) as String?;
    Widget lane(String who, String? photo, int pts, Color c, bool lead) =>
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            children: [
              Face(name: who, photo: photo, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  who,
                                  style: t.body(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              // the leader's trophy springs in once the bars have run
                              if (lead)
                                Play(
                                  delay: const Duration(milliseconds: 900),
                                  duration: const Duration(milliseconds: 700),
                                  curve: Curves.elasticOut,
                                  builder: (context, v, child) =>
                                      Transform.scale(scale: v, child: child),
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 5),
                                    child: Icon(
                                      Icons.emoji_events_rounded,
                                      size: 18,
                                      color: t.accent,
                                      semanticLabel: 'leads',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(thousands(pts), style: t.x(17)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Meter(
                      frac: pts / top,
                      height: 10,
                      color: c,
                      delay: const Duration(milliseconds: 250),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(tr('Race this week'), style: t.body())),
              const SizedBox(width: 8),
              RowEnd(
                share: .42,
                child: Text(
                  day >= 7 ? tr('last day') : tr('day {0} of 7 · ends Friday', [day]),
                  style: t.meta(),
                ),
              ),
            ],
          ),
          lane(tr('You'), myPhoto, a, t.accent, a > b),
          lane(name, photo, b, t.ink, b > a),
          const SizedBox(height: 14),
          Text(
            a == b
                ? tr('Tied')
                : a > b
                ? tr('You lead by {0}', [thousands(a - b)])
                : tr('{0} leads by {1}', [name, thousands(b - a)]),
            style: t.body(),
          ),
          Text(
            tr('Up to 300 a day: 100 each for meals, water and steps'),
            style: t.meta(),
          ),
          const SizedBox(height: 14),
          Material(
            color: t.accentSoft,
            borderRadius: BorderRadius.circular(Daur.rInner),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onStake == null ? null : () => _pick(context, stake),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Icon(Icons.redeem_rounded, size: 22, color: t.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        stake == null || stake.isEmpty
                            ? tr('Add a fun stake for the loser')
                            : bn ? tr('Loser {0}{1}', [tr(stake), '']) : tr('Loser {0}{1}', [stake[0].toLowerCase(), stake.substring(1)]),
                        style: t
                            .sec(t.ink)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (onStake != null)
                      Icon(
                        stake == null
                            ? Icons.chevron_right_rounded
                            : Icons.edit_outlined,
                        size: 20,
                        color: t.ink2,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One goal for two: both people's steps this week against both step targets added up.
class _TeamSteps extends StatelessWidget {
  const _TeamSteps({
    required this.mine,
    required this.theirs,
    required this.name,
  });
  final Map<String, (int, int, int, int)> mine, theirs;
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    int sum(
      Map<String, (int, int, int, int)> m,
      int Function((int, int, int, int)) f,
    ) => m.values.fold(0, (a, x) => a + f(x));
    final a = sum(mine, (x) => x.$2), b = sum(theirs, (x) => x.$2);
    final goal = math.max(1, sum(mine, (x) => x.$3) + sum(theirs, (x) => x.$3));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(tr('Team goal · steps this week'), style: t.body()),
              ),
              const SizedBox(width: 8),
              Text(
                '${(100 * (a + b) / goal).round()}%',
                style: t.x(17, color: t.accent),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: thousands(a + b),
                  style: t.x(28, weight: FontWeight.w800),
                ),
                TextSpan(text: tr('  of {0}', [thousands(goal)]), style: t.sec()),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // yours, then theirs, in one bar: yours fills first, theirs pours in after it
          SizedBox(
            height: 12,
            width: double.infinity,
            child: Play(
              delay: const Duration(milliseconds: 300),
              duration: const Duration(milliseconds: 1500),
              curve: Curves.linear,
              builder: (context, v, _) => CustomPaint(
                painter: _TeamBar(
                  a /
                      goal *
                      Curves.easeOutCubic.transform((v / .55).clamp(0, 1)),
                  b /
                      goal *
                      Curves.easeOutCubic.transform(
                        ((v - .4) / .6).clamp(0, 1),
                      ),
                  t,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: _who(t, tr('You  {0}', [thousands(a)]), t.accent)),
              const SizedBox(width: 12),
              Flexible(child: _who(t, '$name  ${thousands(b)}', t.ink)),
            ],
          ),
        ],
      ),
    );
  }
}

class _TeamBar extends CustomPainter {
  _TeamBar(this.a, this.b, this.t);
  final double a, b; // shares of the goal
  final Daur t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = t.faint);
    final wa = size.width * a.clamp(0.0, 1.0);
    final wb = math.min(size.width - wa, size.width * b);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, wa, size.height),
      Paint()..color = t.accent,
    );
    canvas.drawRect(
      Rect.fromLTWH(wa, 0, wb, size.height),
      Paint()..color = t.ink,
    );
  }

  @override
  bool shouldRepaint(_TeamBar o) => o.a != a || o.b != b || o.t != t;
}
