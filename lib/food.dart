import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'diet.dart';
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
              PageHeader(tr('Food guide')),
              const SizedBox(height: 12),
              Segments<String>(
                items: [
                  ('Plate', tr('Plate'), Icons.rice_bowl_outlined),
                  ('Rules', tr('Rules'), Icons.checklist_rounded),
                  ('Junk', tr('Junk'), Icons.fastfood_outlined),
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
      sometimes ? tr('{0} · sometimes', [tr(s)]) : tr(s),
      style: t
          .sec(sometimes ? t.ink2 : t.ink)
          .copyWith(fontWeight: FontWeight.w600),
    ),
  );

  List<Widget> _plate(Daur t) => [
    SectionHead(tr('Rice is not banned')),
    _portions(t, [
      (Icons.light_mode_outlined, '1', tr('cup at lunch'), tr('cooked rice')),
      (Icons.bedtime_outlined, '½', tr('cup at dinner'), tr('or roti instead')),
      (Icons.soup_kitchen_outlined, '½', tr('cup of dal'), tr('per meal')),
      (Icons.restaurant_outlined, '1', tr('serving'), tr('no second plate')),
    ]),
    Padding(
      padding: EdgeInsets.only(top: 10),
      child: Panel(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Tip(
          Icons.opacity_rounded,
          tr('Measure the oil: the biggest hidden calories'),
        ),
      ),
    ),
    SectionHead(tr('What goes with it')),
    if (diet == 'vegetarian') ...[
      _names(t, Icons.egg_alt_outlined, tr('Protein'), vegProtein),
      if (widget.store.usualProtein < widget.store.proteinRange.$1)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
          child: Text(
            tr('The suggested meals have about {0} g of protein a day, and your target starts at {1}. More doi, milk, soya or whey makes up the rest.', [
              widget.store.usualProtein,
              widget.store.proteinRange.$1,
            ]),
            style: t.sec(),
          ),
        ),
    ] else
      _names(t, Icons.set_meal_outlined, tr('Fish'), fish, fishSometimes),
    const SizedBox(height: 10),
    _names(t, Icons.eco_outlined, tr('Vegetables'), vegetables),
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
            title: tr(r),
          ),
      ],
    ),
    SectionHead(tr('Keep in mind')),
    Panel(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        children: [
          Tip(
            Icons.calendar_month_outlined,
            tr('Twelve weeks of these, not one perfect day'),
          ),
          Tip(Icons.egg_alt_outlined, tr('Enough protein, real food')),
          Tip(Icons.no_food_outlined, tr('Not as little as possible')),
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
                  Text(tr('Week {0} · {1}', [s.cutWeek, sub]), style: t.meta()),
                ],
              ),
            ),
          ],
        ),
      ),
      SectionHead(tr('How much')),
      Panel(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          children: [
            Tip(Icons.calendar_month_outlined, tr('Month 1: keep it to a minimum')),
            Tip(
              Icons.lunch_dining_outlined,
              tr('Then 1 a week: a burger, 2 pizza slices or a small biryani'),
            ),
            Tip(Icons.do_not_disturb_on_outlined, tr('Never a whole cheat day')),
          ],
        ),
      ),
      SectionHead(tr('What counts as junk')),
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
              title: tr(e.key),
              sub: tr(e.value),
            ),
        ],
      ),
    ];
  }
}

/// What you eat: everything, vegetarian, or fish but no meat. The menu and the food lists follow it.
Future<void> pickDiet(BuildContext context, Store s) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (sheet) {
    final t = Daur.of(sheet);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('What you eat'), style: t.title(t.sheetInk)),
            const SizedBox(height: 8),
            for (final d in diets)
              ListTile(
                contentPadding: EdgeInsets.zero,
                selected: s.eats == d,
                title: Text(dietName(d), style: t.body(color: t.sheetInk)),
                subtitle: Text(dietSub(d), style: t.sec(t.sheetInk2)),
                trailing: s.eats == d ? Icon(Icons.check_rounded, color: t.accent) : null,
                onTap: () {
                  Navigator.pop(sheet);
                  s.setDiet(d);
                },
              ),
            const SizedBox(height: 8),
            Text(
              [
                if (s.chartBy.isNotEmpty) tr('Your trainer\'s chart stays as it is; what doesn\'t fit is marked.'),
                tr('Goes by the name of a dish. Check what\'s in mixed ones yourself.'),
              ].join(' '),
              style: t.sec(t.sheetInk2),
            ),
          ],
        ),
      ),
    );
  },
);
