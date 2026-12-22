import 'package:material_ui/material_ui.dart';

import 'activity_anim.dart' show SlideIn;
import 'adaptive.dart';
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show junkStatus;
import 'ui.dart';
import 'visuals.dart';

/// The food guide in three tabs: what goes on the plate, the 10 rules, and junk food.
class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key, required this.store});
  final Store store;
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  var _tab = 'Plate';

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Scaffold(
      body: SafeArea(
        // a Column, not a lazy list: cards that scrolled away don't slide in again
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PageHeader('Food guide'),
              const SizedBox(height: 12),
              Segments<String>(
                items: const [
                  ('Plate', 'Plate', Icons.rice_bowl_outlined),
                  ('Rules', 'Rules', Icons.checklist_rounded),
                  ('Junk', 'Junk', Icons.fastfood_outlined),
                ],
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              // keyed by tab, so each one's cards come in when you open it
              for (final (i, w) in switch (_tab) {
                'Plate' => _plate(t),
                'Rules' => _rules(t),
                _ => _junk(t),
              }.indexed)
                SlideIn(
                  key: ValueKey('$_tab$i'),
                  i: i,
                  after: Duration.zero,
                  child: w,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Portions two by two: the amount big, what it is under it.
  Widget _portions(Daur t, List<(IconData, String, String, String)> items) =>
      Column(
        children: [
          for (var r = 0; r < items.length; r += 2) ...[
            if (r > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, (icon, n, what, sub))
                      in items.skip(r).take(2).indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    n,
                                    style: t.x(34, weight: FontWeight.w800),
                                  ),
                                ),
                                IconDisc(icon, size: 36),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(what, style: t.body()),
                            Text(sub, style: t.meta()),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );

  /// Names to pick from on one card; the ones for now and then are quieter and say so.
  Widget _names(
    Daur t,
    IconData icon,
    String title,
    List<String> often, [
    List<String> sometimes = const [],
  ]) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconDisc(icon, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: t.head()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in often) _chip(t, s),
            for (final s in sometimes) _chip(t, s, sometimes: true),
          ],
        ),
      ],
    ),
  );

  Widget _chip(Daur t, String s, {bool sometimes = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: ShapeDecoration(
      color: sometimes ? t.faint : t.accentSoft,
      shape: const StadiumBorder(),
    ),
    child: Text(
      sometimes ? '$s · sometimes' : s,
      style: t
          .sec(sometimes ? t.ink2 : t.ink)
          .copyWith(fontWeight: FontWeight.w600),
    ),
  );

  List<Widget> _plate(Daur t) => [
    const SectionHead('Rice is not banned'),
    _portions(t, const [
      (Icons.light_mode_outlined, '1', 'cup at lunch', 'cooked rice'),
      (Icons.bedtime_outlined, '½', 'cup at dinner', 'or roti instead'),
      (Icons.soup_kitchen_outlined, '½', 'cup of dal', 'per meal'),
      (Icons.restaurant_outlined, '1', 'serving', 'no second plate'),
    ]),
    const Padding(
      padding: EdgeInsets.only(top: 10),
      child: Panel(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Tip(
          Icons.opacity_rounded,
          'Measure the oil: the biggest hidden calories',
        ),
      ),
    ),
    const SectionHead('What goes with it'),
    _names(t, Icons.set_meal_outlined, 'Fish', fish, fishSometimes),
    const SizedBox(height: 10),
    _names(t, Icons.eco_outlined, 'Vegetables', vegetables),
  ];

  List<Widget> _rules(Daur t) => [
    const SizedBox(height: 16),
    RowGroup(
      children: [
        for (final (i, r) in rules.indexed)
          RowLine(
            leading: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: t.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Text(
                '${i + 1}',
                style: t.x(17, color: t.accent),
                textScaler: TextScaler.noScaling, // it has to fit its disc
              ),
            ),
            title: r,
          ),
      ],
    ),
    const SectionHead('Keep in mind'),
    const Panel(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        children: [
          Tip(
            Icons.calendar_month_outlined,
            'Twelve weeks of these, not one perfect day',
          ),
          Tip(Icons.egg_alt_outlined, 'Enough protein, real food'),
          Tip(Icons.no_food_outlined, 'Not as little as possible'),
        ],
      ),
    ),
  ];

  List<Widget> _junk(Daur t) {
    final s = widget.store;
    final (title, sub) = junkStatus(s);
    final n = s.junkThisWeek, allowed = s.junkAllowance;
    final over = n > allowed;
    return [
      const SizedBox(height: 16),
      Panel(
        child: Row(
          children: [
            // the week's one treat as a ring; clay once it's past that
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 72,
                child: SpringValue(
                  value: n == 0 ? 0 : 1,
                  builder: (context, v) => CustomPaint(
                    painter: RingPainter(
                      v,
                      t,
                      stroke: 8,
                      color: over ? t.alert : t.accent,
                    ),
                    child: Center(
                      child: Text(
                        '$n',
                        style: t.x(26, color: over ? t.alert : t.ink),
                        textScaler: TextScaler.noScaling,
                      ),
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
                  Text(title, style: t.body()),
                  const SizedBox(height: 2),
                  Text('Week ${s.cutWeek} · $sub', style: t.meta()),
                ],
              ),
            ),
          ],
        ),
      ),
      const SectionHead('How much'),
      const Panel(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          children: [
            Tip(Icons.calendar_month_outlined, 'Month 1: keep it to a minimum'),
            Tip(
              Icons.lunch_dining_outlined,
              'Then 1 a week: a burger, 2 pizza slices or a small biryani',
            ),
            Tip(Icons.do_not_disturb_on_outlined, 'Never a whole cheat day'),
          ],
        ),
      ),
      const SectionHead('What counts as junk'),
      RowGroup(
        children: [
          for (final e in keepRare.entries)
            RowLine(
              icon: switch (e.key) {
                'Fried' => Icons.local_fire_department_outlined,
                'Fast food' => Icons.fastfood_outlined,
                'Heavy Bengali' => Icons.rice_bowl_outlined,
                'Drinks' => Icons.local_drink_outlined,
                _ => Icons.cookie_outlined,
              },
              color: t.ink2,
              fill: t.faint,
              title: e.key,
              sub: e.value,
            ),
        ],
      ),
    ];
  }
}
