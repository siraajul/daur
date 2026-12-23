import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'adaptive.dart';
import 'diet.dart';
import 'theme.dart';

/// One icon vocabulary for food across the app (outlined/rounded Material, ink colour).
/// Category is told by shape, never by colour (design/DIRECTION.md: one accent, one role).

IconData mealIcon(String mealId) => switch (mealId) {
  'm1' => Icons.wb_twilight_rounded, // breakfast: sunrise
  'm2' => Icons.light_mode_outlined, // lunch: midday sun
  'm3' => Icons.local_cafe_outlined, // snack: tea break
  'm4' => Icons.bedtime_outlined, // dinner: night
  _ => Icons.restaurant_outlined,
};

IconData categoryIcon(String cat) => switch (cat) {
  'office-lunch' => Icons.dinner_dining_outlined,
  'street' => Icons.storefront_outlined,
  'staple' => Icons.rice_bowl_outlined,
  'protein' => diet == 'vegetarian' ? Icons.egg_alt_outlined : Icons.set_meal_outlined,
  'curry/veg' => Icons.soup_kitchen_outlined,
  'breakfast' => Icons.breakfast_dining_outlined,
  'fast-food' => Icons.fastfood_outlined,
  'sweet' => Icons.cake_outlined,
  'drink' => Icons.local_drink_outlined,
  'fruit' => Icons.eco_outlined,
  'mine' => Icons.edit_note_rounded,
  _ => Icons.restaurant_outlined,
};

/// Keyword → icon, checked in order (first match wins), so "fish fry" is fish, not fried.
const _foodWords = <(List<String>, IconData)>[
  (['egg', 'omelette', 'dim ', 'dimer', 'dim-'], Icons.egg_alt_outlined),
  (['salad', 'shosha', 'cucumber'], Icons.eco_outlined),
  (['pizza'], Icons.local_pizza_outlined),
  (['burger', 'sandwich', 'shawarma', 'roll'], Icons.lunch_dining_outlined),
  (['fries', 'fried chicken', 'nugget'], Icons.fastfood_outlined),
  (
    [
      'noodle',
      'chowmein',
      'soup',
      'haleem',
      'nehari',
      'paya',
      'pasta',
      'ramen',
    ],
    Icons.ramen_dining_outlined,
  ),
  (['tea', 'cha', 'coffee', 'latte'], Icons.emoji_food_beverage_outlined),
  (
    [
      'juice',
      'coke',
      'pepsi',
      'soft drink',
      'lassi',
      'borhani',
      'milk',
      'shake',
      'water',
      'energy drink',
      'sugarcane',
      'ros',
    ],
    Icons.local_drink_outlined,
  ),
  (['ice cream', 'kulfi'], Icons.icecream_outlined),
  (['biscuit', 'cookie', 'chanachur', 'chips'], Icons.cookie_outlined),
  (
    [
      'mishti',
      'roshogolla',
      'chomchom',
      'kalojam',
      'jilapi',
      'jalebi',
      'firni',
      'payesh',
      'sandesh',
      'halua',
      'pitha',
      'cake',
      'laddu',
      'chocolate',
      'sweet',
    ],
    Icons.cake_outlined,
  ),
  (
    [
      'fish',
      'mach',
      'rui',
      'katla',
      'ilish',
      'hilsa',
      'pangas',
      'tilapia',
      'koi',
      'pabda',
      'shing',
      'magur',
      'chingri',
      'prawn',
      'shrimp',
      'shutki',
    ],
    Icons.set_meal_outlined,
  ),
  (
    [
      'chicken',
      'murg',
      'beef',
      'gorur',
      'mutton',
      'khasi',
      'kebab',
      'kabab',
      'tikka',
      'chap',
      'boti',
      'meat',
      'mangsho',
    ],
    Icons.kebab_dining_outlined,
  ),
  (
    [
      'rice',
      'bhaat',
      'polao',
      'biryani',
      'kacchi',
      'tehari',
      'khichuri',
      'muri',
      'chira',
    ],
    Icons.rice_bowl_outlined,
  ),
  (
    [
      'roti',
      'ruti',
      'paratha',
      'porota',
      'naan',
      'bread',
      'toast',
      'puri',
      'luchi',
      'bun',
      'oats',
    ],
    Icons.bakery_dining_outlined,
  ),
  (
    [
      'dal',
      'chola',
      'chana',
      'bhorta',
      'bhaji',
      'sabji',
      'torkari',
      'shak',
      'curry',
    ],
    Icons.soup_kitchen_outlined,
  ),
  (
    [
      'banana',
      'kola',
      'guava',
      'apple',
      'mango',
      'papaya',
      'orange',
      'malta',
      'melon',
      'jackfruit',
      'dates',
      'litchi',
      'grape',
      'pineapple',
      'almond',
      'fruit',
    ],
    Icons.eco_outlined,
  ),
  (['whey', 'protein'], Icons.fitness_center_rounded),
  (
    [
      'singara',
      'samosa',
      'piyaju',
      'beguni',
      'pakora',
      'chop',
      'fuchka',
      'chotpoti',
      'jhalmuri',
      'velpuri',
    ],
    Icons.storefront_outlined,
  ),
];

/// A food's own icon from its name, falling back to its category.
IconData foodIcon(String name, [String cat = '']) {
  final n = name.toLowerCase();
  for (final (words, icon) in _foodWords) {
    if (words.any(n.contains)) return icon;
  }
  return cat.isEmpty ? Icons.restaurant_outlined : categoryIcon(cat);
}

/// An icon in a soft disc: the leading visual of every food row and meal leg.
class IconDisc extends StatelessWidget {
  const IconDisc(
    this.icon, {
    super.key,
    this.size = 44,
    this.onSheet = false,
    this.rare = false,
    this.color,
    this.fill,
  });
  final IconData icon;
  final double size;
  final bool onSheet, rare;
  final Color? color, fill; // default: green on its own tint

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final bg = fill ?? t.accentSoft;
    final fg = color ?? t.accent;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Icon(icon, size: size * .52, color: fg),
          ),
          if (rare)
            Positioned(
              right: -3,
              top: -3,
              child: Tooltip(
                message: tr('Junk food'),
                child: Container(
                  width: size * .42,
                  height: size * .42,
                  decoration: BoxDecoration(
                    color: t.alert,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: onSheet ? t.sheet : t.card,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    size: size * .26,
                    color: t.card,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small icon + value pair (e.g. a flame and "640", a dumbbell and "26 g").
class Stat extends StatelessWidget {
  const Stat(this.icon, this.text, {super.key, this.color, this.size = 13});
  final IconData icon;
  final String text;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = color ?? t.ink2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: size + 2, color: c),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w600,
              color: c,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// The Google "G", drawn (Material has no brand icons; no asset needed). Colours per Google's brand.
class GoogleG extends StatelessWidget {
  const GoogleG({super.key, this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GPainter());
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .2,
        r = (size.width - w) / 2,
        c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    double rad(double d) => d * 3.1415926535 / 180;
    Paint p(int color) => Paint()
      ..color = Color(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    canvas.drawArc(rect, rad(215), rad(105), false, p(0xFFEA4335)); // red, top
    canvas.drawArc(
      rect,
      rad(145),
      rad(70),
      false,
      p(0xFFFBBC05),
    ); // green, left
    canvas.drawArc(
      rect,
      rad(40),
      rad(105),
      false,
      p(0xFF34A853),
    ); // green, bottom
    canvas.drawArc(
      rect,
      rad(0),
      rad(40),
      false,
      p(0xFF4285F4),
    ); // blue, lower right
    canvas.drawRect(
      Rect.fromLTRB(c.dx, c.dy - w / 2, c.dx + r + w / 2, c.dy + w / 2),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_GPainter old) => false;
}

/// "Continue with Google": white pill, the G, dark label (Google's sign-in button guidelines).
class GoogleButton extends StatelessWidget {
  const GoogleButton({
    super.key,
    required this.onPressed,
    this.busy = false,
    this.label = 'Continue with Google',
  });
  final VoidCallback? onPressed;
  final bool busy;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    width: double.infinity,
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        disabledBackgroundColor: Colors.white70,
        foregroundColor: const Color(0xFF1F1F1F),
        shape: const StadiumBorder(side: BorderSide(color: Color(0xFF747775))),
        elevation: 0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                )
              : const GoogleG(size: 20),
          const SizedBox(width: 12),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                tr(label),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// One idea, one icon, one short line: what replaces a paragraph of advice.
class Tip extends StatelessWidget {
  const Tip(this.icon, this.text, {super.key, this.onSheet = false});
  final IconData icon;
  final String text;
  final bool onSheet;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          IconDisc(icon, size: 36, onSheet: onSheet),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: t.body(
                weight: FontWeight.w400,
                color: onSheet ? t.sheetInk : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The day's targets as icon pills, not a sentence.
class TargetChips extends StatelessWidget {
  const TargetChips({
    super.key,
    required this.kcal,
    required this.protein,
    required this.litres,
  });
  final int kcal;
  final (int, int) protein;
  final String litres;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final k = kcal >= 1000
        ? '${kcal ~/ 1000},${(kcal % 1000).toString().padLeft(3, '0')}'
        : '$kcal';
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (icon, text) in [
          (Icons.local_fire_department_rounded, tr('{0} kcal', [k])),
          (Icons.egg_alt_outlined, tr('{0}–{1} g', [protein.$1, protein.$2])),
          (Icons.water_drop_outlined, tr('{0} L', [litres])),
          (Icons.directions_walk_rounded, '7k → 10k'),
          (Icons.fitness_center_rounded, '3–5×'),
        ])
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: ShapeDecoration(
              color: t.accentSoft,
              shape: const StadiumBorder(),
            ),
            child: Stat(icon, text, color: t.ink, size: 14),
          ),
      ],
    );
  }
}

/// This week's weight change on a bar, against the goal's pace: Lose 0.6–0.9 kg down a week,
/// Gain 0.2–0.4 kg up, Keep within 0.2 kg either way. The dot is this week.
class PaceGauge extends StatelessWidget {
  const PaceGauge({
    super.key,
    required this.change,
    this.goal = 0,
    this.kcal,
    this.stalled = false,
    this.push,
  });
  final double?
  change; // kg a week, negative = down; null = not enough weigh-ins
  final int goal; // 0 lose, 1 keep, 2 gain
  final int? kcal; // the day's goal, for "stay at"
  final bool stalled;
  final String? push; // what is being done about it

  /// Each goal's scale: shown range, on-pace band, labels, in kg toward the goal a week.
  static const scales = {
    0: (
      lo: -.25,
      hi: 1.5,
      band: (.6, .9),
      labels: [('slow', .15), ('0.6–0.9', .75), ('fast', 1.3)],
    ),
    1: (
      lo: -.6,
      hi: .6,
      band: (-.2, .2),
      labels: [('down', -.45), ('steady', 0.0), ('up', .45)],
    ),
    2: (
      lo: -.25,
      hi: .8,
      band: (.2, .4),
      labels: [('slow', 0.0), ('0.2–0.4', .3), ('fast', .65)],
    ),
  };

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = change;
    final v = c == null
        ? null
        : (goal == 0 ? -c : c); // toward the goal: down for Lose, up otherwise
    final sc = scales[goal]!;
    final kcalS = kcal == null
        ? ''
        : tr(' · stay at {0},{1} kcal', [kcal! ~/ 1000, (kcal! % 1000).toString().padLeft(3, '0')]);
    final onPace = v != null && v >= sc.band.$1 && v <= sc.band.$2 && !stalled;
    final (icon, verdict) = stalled
        ? (
            Icons.trending_flat_rounded,
            tr('Flat for two weeks{0}', [push == null ? '' : ' · $push']),
          )
        : v == null
        ? (
            Icons.monitor_weight_outlined,
            tr('Weigh 3–7 mornings, before breakfast · tap +'),
          )
        : onPace
        ? (
            Icons.check_circle_outline_rounded,
            '${goal == 1 ? tr('Steady') : tr('On pace')}$kcalS',
          )
        : switch (goal) {
            1 =>
              v < 0
                  ? (Icons.trending_down_rounded, tr('Dropping · eat a bit more'))
                  : (Icons.trending_up_rounded, tr('Rising · eat a bit less')),
            2 =>
              v < sc.band.$1
                  ? (
                      Icons.trending_flat_rounded,
                      tr('Slow · add a snack, about 200 kcal'),
                    )
                  : (Icons.speed_rounded, tr('Fast · trim the extra a little')),
            _ =>
              v < .6
                  ? (
                      Icons.trending_flat_rounded,
                      tr('Slow · give it one more week'),
                    )
                  : (Icons.speed_rounded, tr('Fast · eat a bit more if tired')),
          };
    return Semantics(
      label: c == null
          ? verdict
          : tr('{0} kilos a week. {1}', [c.toStringAsFixed(1), verdict]),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 56,
            width: double.infinity,
            child: CustomPaint(painter: _PacePainter(t, v, c, goal)),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(icon, size: 20, color: onPace ? t.accent : t.ink),
              const SizedBox(width: 8),
              Expanded(child: Text(verdict, style: t.body())),
            ],
          ),
        ],
      ),
    );
  }
}

class _PacePainter extends CustomPainter {
  _PacePainter(this.t, this.v, this.change, this.goal);
  final Daur t;
  final double? v, change; // v: toward the goal; change: signed, for the label
  final int goal;

  @override
  void paint(Canvas canvas, Size size) {
    final sc = PaceGauge.scales[goal]!;
    double x(double kg) => (kg - sc.lo) / (sc.hi - sc.lo) * size.width;
    const y = 30.0;
    final base = Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = t.faint;
    canvas.drawLine(Offset(x(sc.lo), y), Offset(x(sc.hi), y), base);
    // the on-pace band
    canvas.drawLine(
      Offset(x(sc.band.$1), y),
      Offset(x(sc.band.$2), y),
      base
        ..color = t.accent.withValues(alpha: .35)
        ..strokeWidth = 12,
    );
    for (final (s, kg) in sc.labels) {
      final tp = TextPainter(
        text: TextSpan(text: tr(s), style: t.meta()),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset((x(kg) - tp.width / 2).clamp(0, size.width - tp.width), y + 9),
      );
    }
    final value = v, c = change;
    if (value == null || c == null) return;
    final p = Offset(x(value.clamp(sc.lo, sc.hi)), y);
    canvas.drawCircle(p, 9, Paint()..color = t.accent);
    canvas.drawCircle(
      p,
      9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = t.card,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: tr('{0}{1} kg/wk', [c <= 0 ? '−' : '+', c.abs().toStringAsFixed(1)]),
        style: t.sec(t.ink),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset((p.dx - tp.width / 2).clamp(0, size.width - tp.width), 0),
    );
  }

  @override
  bool shouldRepaint(_PacePainter o) => o.v != v || o.t != t || o.goal != goal;
}

/// Back, with the arrow itself on the page's margin, in line with the cards under it.
class BackArrow extends StatelessWidget {
  const BackArrow({super.key, this.onTap, this.close = false});
  final VoidCallback? onTap;
  final bool close;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap ?? () => Navigator.maybePop(context),
    tooltip: close ? tr('Close') : tr('Back'),
    padding: EdgeInsets.zero,
    alignment: Alignment.centerLeft,
    style: IconButton.styleFrom(
      minimumSize: const Size(40, 48),
      overlayColor: Colors.transparent, // a circle round an arrow that isn't in its middle
    ),
    icon: Icon(backIcon(context, close: close), color: Daur.of(context).ink),
  );
}

/// The one header for every screen you open: back (or a down chevron for a session you close),
/// the big title on the same line, actions on the right, one short line under it.
class PageHeader extends StatelessWidget {
  const PageHeader(
    this.title, {
    super.key,
    this.sub,
    this.actions = const [],
    this.onBack,
    this.close = false,
  });
  final String title;
  final String? sub;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final bool close;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            BackArrow(onTap: onBack, close: close),
            Expanded(
              child: Text(
                title,
                style: t.title(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ...actions,
          ],
        ),
        if (sub != null) Text(sub!, style: t.sec()),
      ],
    );
  }
}

/// Pop-ups in the app's look: a white card, the question in the display font, one green pill
/// for the main action and plain ink text for the rest. Every pop-up in the app goes through here.
Widget _popCard(BuildContext context, String title, List<Widget> children) {
  final t = Daur.of(context);
  return Dialog(
    backgroundColor: t.card,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Daur.rSheet)),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: t.x(22)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}

Widget _popMain(
  Daur t,
  String label,
  VoidCallback onTap, {
  bool destructive = false,
}) => FilledButton(
  onPressed: onTap,
  style: FilledButton.styleFrom(
    backgroundColor: destructive ? t.alert : t.accent,
    foregroundColor: t.onAccent,
    minimumSize: const Size.fromHeight(52),
    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
  ),
  child: Text(label),
);

Widget _popSide(Daur t, String label, VoidCallback onTap) => TextButton(
  onPressed: onTap,
  style: TextButton.styleFrom(
    foregroundColor: t.ink,
    minimumSize: const Size.fromHeight(48),
    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
  ),
  child: Text(label),
);

/// "Are you sure?". Android: the action as the pill (red when it deletes), Cancel under it. iPhone: the system
/// alert, Cancel and the action side by side, the action red when it deletes or signs out.
Future<bool> confirmPop(
  BuildContext context,
  String title,
  String body,
  String action, {
  bool destructive = false,
}) async {
  if (isIOS(context)) {
    return await showCupertinoDialog<bool>(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('Cancel')),
              ),
              CupertinoDialogAction(
                isDefaultAction: !destructive,
                isDestructiveAction: destructive,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }
  return await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final t = Daur.of(ctx);
          return _popCard(ctx, title, [
            Text(body, style: t.sec()),
            const SizedBox(height: 20),
            _popMain(
              t,
              action,
              () => Navigator.pop(ctx, true),
              destructive: destructive,
            ),
            _popSide(t, tr('Cancel'), () => Navigator.pop(ctx, false)),
          ]);
        },
      ) ??
      false;
}

/// Two things to pick between, neither of them "Cancel". Null when put off.
Future<bool?> eitherPop(
  BuildContext context,
  String title,
  Widget body, {
  required String first,
  required String second,
}) => showDialog<bool>(
  context: context,
  builder: (ctx) {
    final t = Daur.of(ctx);
    return _popCard(ctx, title, [
      body,
      const SizedBox(height: 20),
      _popMain(t, first, () => Navigator.pop(ctx, true)),
      const SizedBox(height: 8),
      _popMain(t, second, () => Navigator.pop(ctx, false)),
      _popSide(t, tr('Decide later'), () => Navigator.pop(ctx)),
    ]);
  },
);

/// A number as people type it: a comma is a decimal point ("65,5"), and Bangla digits count.
String plainNumber(String s, {bool decimal = false}) {
  final out = StringBuffer();
  var dot = false;
  for (final r in s.runes) {
    if (r >= 0x30 && r <= 0x39) {
      out.writeCharCode(r);
    } else if (r >= 0x09E6 && r <= 0x09EF) {
      out.writeCharCode(r - 0x09E6 + 0x30);
    } else if (decimal && !dot && (r == 0x2E || r == 0x2C)) {
      out.write('.');
      dot = true;
    }
  }
  return '$out';
}

class _NumberInput extends TextInputFormatter {
  const _NumberInput(this.decimal);
  final bool decimal;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final text = plainNumber(v.text, decimal: decimal);
    if (text == v.text) return v;
    final before = v.selection.isValid
        ? v.text.substring(0, v.selection.end)
        : v.text;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: plainNumber(
          before,
          decimal: decimal,
        ).length.clamp(0, text.length),
      ),
    );
  }
}

/// Asks for one number, typed big. Outside [min]–[max] it says so and stays open. [side] is an
/// optional second action (closes first, then runs).
Future<double?> askNumber(
  BuildContext context,
  String title, {
  String? initial,
  String? hint,
  String? prefix,
  String? suffix,
  bool decimal = false,
  double min = 0,
  double max = 1000000,
  (String, VoidCallback)? side,
}) {
  final c = TextEditingController(text: initial ?? '');
  String? wrong;
  void save(BuildContext ctx, StateSetter set) {
    final v = double.tryParse(c.text.trim());
    if (v != null && (v < min || v > max)) {
      HapticFeedback.mediumImpact();
      final unit = suffix == null ? '' : ' $suffix';
      set(() => wrong = tr('Between {0} and {1}{2}', [min.round(), max.round(), unit]));
      // typing again replaces it
      c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
      return;
    }
    Navigator.pop(ctx, v);
  }

  if (isIOS(context)) {
    return showCupertinoDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => CupertinoAlertDialog(
          title: Text(title),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                CupertinoTextField(
                  controller: c,
                  autofocus: true,
                  placeholder: hint,
                  prefix: prefix == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(prefix),
                        ),
                  suffix: suffix == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(suffix),
                        ),
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: decimal,
                  ),
                  inputFormatters: [_NumberInput(decimal)],
                  onChanged: (_) {
                    if (wrong != null) set(() => wrong = null);
                  },
                  onEditingComplete:
                      () {}, // a refused number keeps the keyboard
                  onSubmitted: (_) => save(ctx, set),
                ),
                if (wrong != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    wrong!,
                    style: TextStyle(
                      color: CupertinoColors.destructiveRed.resolveFrom(ctx),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (side != null)
              CupertinoDialogAction(
                onPressed: () {
                  Navigator.pop(ctx);
                  side.$2();
                },
                child: Text(side.$1),
              ),
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => save(ctx, set),
              child: Text(tr('Save')),
            ),
          ],
        ),
      ),
    );
  }
  return showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final t = Daur.of(ctx);
        UnderlineInputBorder line(Color color) => UnderlineInputBorder(
          borderSide: BorderSide(color: color, width: 2),
        );
        return _popCard(ctx, title, [
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: decimal),
            inputFormatters: [_NumberInput(decimal)],
            onChanged: (_) {
              if (wrong != null) set(() => wrong = null);
            },
            onEditingComplete: () {}, // a refused number keeps the keyboard
            onSubmitted: (_) => save(ctx, set),
            style: t.x(36),
            cursorColor: t.accent,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: t.sec(t.ink2),
              prefixText: prefix,
              suffixText: suffix,
              prefixStyle: t.x(20),
              suffixStyle: t.x(18, color: t.ink2),
              enabledBorder: line(t.outline),
              focusedBorder: line(t.accent),
              errorText: wrong,
              errorStyle: t.sec(t.alert),
              errorBorder: line(t.alert),
              focusedErrorBorder: line(t.alert),
            ),
          ),
          const SizedBox(height: 20),
          _popMain(t, tr('Save'), () => save(ctx, set)),
          if (side != null)
            _popSide(t, side.$1, () {
              Navigator.pop(ctx);
              side.$2();
            }),
        ]);
      },
    ),
  );
}
