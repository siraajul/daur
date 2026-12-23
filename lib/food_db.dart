import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'diet.dart';
import 'activity_anim.dart' show SlideIn;
import 'adaptive.dart' show Segments;
import 'food_search.dart';
import 'foods.dart';
import 'motion.dart' show reduceMotion;
import 'store.dart';
import 'theme.dart';
import 'targets.dart' show groundChip;
import 'today.dart' show Cta, thousands, undoToast;
import 'ui.dart';
import 'visuals.dart';

/// Food database (drawer): search first, then your last few foods and the categories as tiles. In a
/// category or the results, every food is a row with a + that adds it to today. Tap the row for its
/// detail: its share of the day, and edit or delete when it's yours.
class FoodDbScreen extends StatefulWidget {
  const FoodDbScreen({super.key, required this.store});
  final Store store;
  @override
  State<FoodDbScreen> createState() => _FoodDbScreenState();
}

enum _Sort { light, protein, az }

/// One row of the database, researched or yours.
class _Item {
  final String name, sub, cat;
  final int kcal, protein;
  final bool rare;
  final Eaten? mine; // non-null for your own foods
  const _Item(
    this.name,
    this.sub,
    this.cat,
    this.kcal,
    this.protein,
    this.rare, [
    this.mine,
  ]);
  static _Item of(Food f) =>
      _Item(f.name, f.portion, f.cat, f.kcal, f.protein, f.rare);
  static _Item yours(Eaten e) =>
      _Item(e.name, e.portion, e.cat, e.kcal, e.protein, e.rare, e);
}

class _FoodDbScreenState extends State<FoodDbScreen> {
  final _search = TextEditingController();
  String? _cat; // null = browse tiles, 'mine' = yours only, else a category key
  _Sort _sort = _Sort.light;
  // as they were when the start page opened, so a row doesn't jump away as you tap its +
  late List<String> _lately = [...widget.store.recentFoods];
  final _chipKey = GlobalKey(); // the picked category's chip

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _leave() => setState(() {
    _search.clear();
    _cat = null;
    _lately = [...widget.store.recentFoods];
  });

  void _open(String? cat) {
    HapticFeedback.selectionClick();
    setState(() => _cat = cat);
    // slide its chip into the middle of the strip (only the strip, not the page)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _chipKey.currentContext;
      final box = c?.findRenderObject();
      if (c == null || box == null) return;
      Scrollable.of(c).position.ensureVisible(
        box,
        alignment: .5,
        duration: reduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final s = widget.store;
        final q = _search.text.trim().toLowerCase();
        final browsing = q.isEmpty && _cat == null;
        // back from a category or a search returns to the start, the header's and Android's alike
        return PopScope(
          canPop: browsing,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _leave();
          },
          child: Scaffold(
            body: SafeArea(
              bottom: false,
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PageHeader(
                            browsing ? tr('Food database') : _title(q),
                            onBack: browsing
                                ? () => Navigator.pop(context)
                                : _leave,
                            actions: [
                              RoundAction(
                                onTap: () => editFood(context, s),
                                icon: Icons.add_rounded,
                                label: tr('Add your own food'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _searchBox(t),
                        ],
                      ),
                    ),
                  ),
                  if (browsing) ..._browse(t, s) else ..._list(t, s, q),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 32 + MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _title(String q) => q.isNotEmpty
      ? tr('Results')
      : _cat == 'mine'
      ? tr('Your foods')
      : foodCategories.where((c) => c.$1 == _cat).firstOrNull?.$2 ?? tr('Foods');

  Widget _searchBox(Daur t) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(Daur.rCard),
      boxShadow: t.lift,
    ),
    child: TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      style: t.body(weight: FontWeight.w500),
      cursorColor: t.accent,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: tr('Search in English or বাংলা'),
        hintStyle: t.body(color: t.ink2, weight: FontWeight.w400),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Icon(Icons.search_rounded, color: t.accent, size: 26),
        ),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: Icon(Icons.close_rounded, color: t.ink2),
                tooltip: tr('Clear'),
                onPressed: () => setState(_search.clear),
              ),
        filled: true,
        fillColor: t.card,
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Daur.rCard),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Daur.rCard),
          borderSide: BorderSide(color: t.accent, width: 2),
        ),
      ),
    ),
  );

  // ---- browse: the last few foods, then category tiles ----

  /// The foods you added most recently that are still in the database, yours or researched.
  List<_Item> _recent(Store s) {
    final out = <_Item>[];
    for (final name in _lately) {
      if (out.length == 3) break;
      final own = [
        ...s.customFoods,
        ...s.aiFoods,
      ].where((e) => e.name == name).firstOrNull;
      final f = foods.where((f) => f.name == name).firstOrNull;
      if (own != null) {
        out.add(_Item.yours(own));
      } else if (f != null) {
        out.add(_Item.of(f));
      }
    }
    return out;
  }

  List<Widget> _browse(Daur t, Store s) {
    final tiles = <(String, String, int, int, int)>[
      if (s.customFoods.isNotEmpty)
        ('mine', tr('Yours'), s.customFoods.length, 0, 0),
      for (final (k, label) in foodCategories)
        if (_shown.any((f) => f.cat == k)) (k, label, _shown.where((f) => f.cat == k).length, _min(k), _max(k)),
    ];
    final recent = _recent(s);
    return [
      if (recent.isNotEmpty) ...[
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(child: SectionHead(tr('Added lately'))),
        ),
        _rows(s, recent),
      ],
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: SectionHead(
            tr('Categories'),
            side: tr('{0} foods', [_shown.length + s.customFoods.length]),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            // the two lines of text grow with the phone's text size
            mainAxisExtent: 88 + MediaQuery.textScalerOf(context).scale(42),
          ),
          itemCount: tiles.length,
          itemBuilder: (context, i) {
            final (k, label, n, lo, hi) = tiles[i];
            return Panel(
              padding: const EdgeInsets.all(14),
              onTap: () => _open(k),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconDisc(categoryIcon(k), size: 42),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: t.body()),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      k == 'mine'
                          ? tr('{0} added', [n])
                          : n == 1
                          ? tr('1 food · {0} kcal', [lo])
                          : tr('{0} foods · {1}–{2} kcal', [n, lo, hi]),
                      style: t.meta(),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ];
  }

  /// The categories as chips above the list, so changing one doesn't mean going back.
  Widget _chips(Store s) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final (k, label) in [
          if (s.customFoods.isNotEmpty) ('mine', tr('Yours')),
          ...foodCategories,
        ])
          Padding(
            key: _cat == k ? _chipKey : null,
            padding: const EdgeInsets.only(right: 8),
            child: groundChip(context, label, _cat == k, () => _open(k)),
          ),
      ],
    ),
  );

  /// Browsing shows what they eat; a search looks through everything.
  Iterable<Food> get _shown => foods.where((f) => fits('${f.name}. ${f.portion}'));

  int _min(String k) => _shown
      .where((f) => f.cat == k)
      .map((f) => f.kcal)
      .fold(1 << 30, (a, b) => b < a ? b : a);
  int _max(String k) => _shown
      .where((f) => f.cat == k)
      .map((f) => f.kcal)
      .fold(0, (a, b) => b > a ? b : a);

  // ---- list: roomy food tiles ----

  List<Widget> _list(Daur t, Store s, String q) {
    bool hit(String name) => q.isEmpty || foodMatches(name, '', q);
    final items = <_Item>[
      for (final e in s.customFoods)
        if (hit(e.name) && (q.isNotEmpty || _cat == 'mine' || e.cat == _cat))
          _Item.yours(e),
      // foods the AI estimated, under the category it picked (editable like your own)
      for (final e in s.aiFoods)
        if (!s.customFoods.any((c) => c.name == e.name) &&
            hit(e.name) &&
            (q.isNotEmpty || e.cat == _cat))
          _Item.yours(e),
      if (_cat != 'mine')
        for (final f in q.isEmpty ? _shown : foods)
          if ((q.isNotEmpty && f.matches(q)) || (q.isEmpty && f.cat == _cat))
            _Item.of(f),
    ];
    items.sort(switch (_sort) {
      _Sort.light => (a, b) => a.kcal.compareTo(b.kcal),
      _Sort.protein => (a, b) => b.protein.compareTo(a.protein),
      _Sort.az => (a, b) => tr(a.name).compareTo(tr(b.name)),
    });

    return [
      // a search looks through everything, so the categories only show without one
      if (q.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.only(top: 10),
          sliver: SliverToBoxAdapter(child: _chips(s)),
        ),
      if (items.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(child: _empty(t, s, q)),
        )
      else ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Segments<_Sort>(
              items: [
                (_Sort.light, tr('Lightest'), null),
                (_Sort.protein, tr('Most protein'), null),
                (_Sort.az, tr('A to Z'), null),
              ],
              value: _sort,
              onChanged: (v) => setState(() => _sort = v),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          sliver: SliverToBoxAdapter(
            child: Text(
              items.length == 1 ? tr('1 food') : tr('{0} foods', [items.length]),
              style: t.meta(),
            ),
          ),
        ),
        _rows(s, items),
      ],
    ];
  }

  Widget _rows(Store s, List<_Item> items) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    sliver: SliverList.separated(
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final row = _FoodRow(
          key: ValueKey(items[i].name),
          item: items[i],
          onTap: () => _detail(context, s, items[i]),
          onAdd: () => _add(s, items[i]),
        );
        // a category's first screenful comes in; search results change too fast for that
        return i < 8 && _search.text.isEmpty
            ? SlideIn(
                key: ValueKey('$_cat${_sort.name}${items[i].name}'),
                i: i,
                after: Duration.zero,
                child: row,
              )
            : row;
      },
    ),
  );

  /// Adds one serving to today, with an undo.
  void _add(Store s, _Item f) {
    HapticFeedback.mediumImpact();
    final snap = s.snapshot();
    s.addExtras([
      Eaten(
        f.name,
        f.kcal,
        f.protein,
        rare: f.rare,
        portion: f.sub,
        cat: f.cat,
      ),
    ]);
    undoToast(
      context,
      tr('{0} added to today · {1} kcal', [tr(f.name), f.kcal]),
      () => s.restore(snap),
    );
  }

  Widget _empty(Daur t, Store s, String q) => Intro(
    icon: Icons.no_food_outlined,
    title: q.isEmpty ? tr('Nothing here yet') : tr('No "{0}" yet', [_search.text.trim()]),
    actions: [
      Cta(
        label: tr('Add it with its kcal'),
        onTap: () => editFood(context, s, name: _search.text.trim()),
      ),
    ],
  );

  Future<void> _detail(BuildContext context, Store s, _Item f) =>
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) {
          final t = Daur.of(ctx);
          final share = f.kcal / s.kcalGoal;
          final ratio = f.kcal == 0 ? 0.0 : f.protein / f.kcal * 100;
          final heavy = share > .4;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconDisc(
                        foodIcon(f.name, f.cat),
                        size: 56,
                        onSheet: true,
                        rare: f.rare,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr(f.name), style: t.x(20, color: t.sheetInk)),
                            if (f.sub.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(portionText(f.sub), style: t.sec(t.sheetInk2)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  // the serving as a slice of the day
                  Row(
                    children: [
                      SizedBox.square(
                        dimension: 124,
                        child: SpringValue(
                          value: share.clamp(0, 1).toDouble(),
                          delay: const Duration(milliseconds: 160),
                          builder: (context, v) => CustomPaint(
                            painter: RingPainter(
                              v,
                              t,
                              stroke: 11,
                              color: heavy ? t.alert : t.accent,
                            ),
                            child: Center(
                              child: MediaQuery.withClampedTextScaling(
                                maxScaleFactor: 1.15, // it has to fit the ring
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      thousands(f.kcal),
                                      style: t.x(28, color: t.sheetInk),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('kcal', style: t.meta(t.sheetInk2)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Figure(
                              '${(share * 100).round()}%',
                              tr('of your day'),
                              color: heavy ? t.alert : null,
                              size: 26,
                            ),
                            const SizedBox(height: 16),
                            Figure(tr('{0} g', [f.protein]), tr('protein'), size: 26),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (ratio >= 8 || f.rare || f.mine != null) ...[
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (ratio >= 8)
                          _chip(
                            t,
                            Icons.thumb_up_alt_outlined,
                            tr('High protein for the kcal'),
                          ),
                        if (f.rare)
                          _chip(
                            t,
                            Icons.local_fire_department_rounded,
                            tr('Junk food · counts to the junk rule'),
                            clay: true,
                          ),
                        if (f.mine != null)
                          _chip(t, Icons.edit_note_rounded, tr('Your food')),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      if (f.mine != null) ...[
                        RoundAction(
                          size: 52,
                          label: tr('Delete'),
                          icon: Icons.delete_outline_rounded,
                          onTap: () {
                            Navigator.pop(ctx);
                            final snap = s.snapshot();
                            s.removeCustomFood(f.name);
                            undoToast(
                              context,
                              tr('{0} deleted', [tr(f.name)]),
                              () => s.restore(snap),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        RoundAction(
                          size: 52,
                          label: tr('Edit'),
                          icon: Icons.edit_outlined,
                          onTap: () {
                            Navigator.pop(ctx);
                            editFood(context, s, existing: f.mine);
                          },
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Cta(
                          label: tr('Add to today'),
                          onTap: () {
                            Navigator.pop(ctx);
                            _add(s, f);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );

  Widget _chip(Daur t, IconData icon, String text, {bool clay = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: ShapeDecoration(
          color: clay ? t.alertSoft : t.accentSoft,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: clay ? t.alert : t.accent),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: t.meta(t.sheetInk))),
          ],
        ),
      );
}

/// A food as a row: icon disc, name, kcal and protein, its serving, and a + that turns to a tick
/// for a moment once it's in today.
class _FoodRow extends StatefulWidget {
  const _FoodRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.onAdd,
  });
  final _Item item;
  final VoidCallback onTap, onAdd;
  @override
  State<_FoodRow> createState() => _FoodRowState();
}

class _FoodRowState extends State<_FoodRow> {
  int _ticks = 0; // adds whose tick is still showing

  void _tap() {
    widget.onAdd();
    setState(() => _ticks++);
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _ticks--);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final f = widget.item;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      onTap: widget.onTap,
      child: Row(
        children: [
          IconDisc(foodIcon(f.name, f.cat), size: 44, rare: f.rare),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(f.name),
                  style: t.body(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: tr('{0} kcal', [thousands(f.kcal)]),
                        style: t
                            .meta(t.ink)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: tr(' · {0} g protein', [f.protein])),
                    ],
                  ),
                  style: t.meta(),
                ),
                if (f.sub.isNotEmpty)
                  Text(
                    portionText(f.sub),
                    style: t.meta(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          RoundAction(
            icon: _ticks > 0 ? Icons.check_rounded : Icons.add_rounded,
            primary: _ticks > 0,
            label: tr('Add {0} to today', [tr(f.name)]),
            onTap: _tap,
          ),
        ],
      ),
    );
  }
}

/// Add or edit one of your foods. Shared by the database screen and the meal sheet.
/// Returns the saved food, or null if cancelled.
Future<Eaten?> editFood(
  BuildContext context,
  Store s, {
  Eaten? existing,
  String name = '',
}) => showModalBottomSheet<Eaten>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _FoodForm(store: s, existing: existing, name: name),
);

class _FoodForm extends StatefulWidget {
  const _FoodForm({required this.store, this.existing, this.name = ''});
  final Store store;
  final Eaten? existing;
  final String name;
  @override
  State<_FoodForm> createState() => _FoodFormState();
}

class _FoodFormState extends State<_FoodForm> {
  late final _name = TextEditingController(
    text: widget.existing?.name ?? widget.name,
  );
  late final _portion = TextEditingController(
    text: widget.existing?.portion ?? '',
  );
  late final _kcal = TextEditingController(
    text: widget.existing?.kcal.toString() ?? '',
  );
  late final _protein = TextEditingController(
    text: widget.existing == null || widget.existing!.protein == 0
        ? ''
        : widget.existing!.protein.toString(),
  );
  late String _cat = widget.existing?.cat ?? '';
  late bool _rare = widget.existing?.rare ?? false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _portion, _kcal, _protein]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final kcal = int.tryParse(_kcal.text.trim());
    if (name.isEmpty) return setState(() => _error = tr('Give it a name'));
    if (kcal == null || kcal <= 0 || kcal > 3000)
      return setState(() => _error = tr('kcal per serving, 1–3000'));
    final clash =
        foods.any((f) => f.name.toLowerCase() == name.toLowerCase()) ||
        widget.store.customFoods.any(
          (c) =>
              c.name.toLowerCase() == name.toLowerCase() &&
              c.name != widget.existing?.name,
        );
    if (clash)
      return setState(() => _error = tr('A food called "{0}" exists already', [name]));
    final e = Eaten(
      name,
      kcal,
      int.tryParse(_protein.text.trim()) ?? 0,
      rare: _rare,
      portion: _portion.text.trim(),
      cat: _cat,
    );
    widget.store.saveCustomFood(e, replacing: widget.existing?.name);
    HapticFeedback.mediumImpact();
    Navigator.pop(context, e);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    OutlineInputBorder edge(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Daur.rInner),
      borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
    );
    InputDecoration dec(String label, {String? hint, String? suffix}) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          suffixText: suffix,
          labelStyle: t.sec(t.sheetInk2),
          floatingLabelStyle: t.sec(t.accent),
          hintStyle: t.sec(t.sheetInk2),
          filled: true,
          fillColor: t.ground,
          border: edge(t.ground, 0),
          enabledBorder: edge(t.ground, 0),
          focusedBorder: edge(t.accent, 2),
        );
    const gap = SizedBox(height: 10);
    final style = t.body(color: t.sheetInk, weight: FontWeight.w500);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.existing == null ? tr('Add a food') : tr('Edit food'),
              style: t.title(t.sheetInk),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Per serving, the way you usually eat it.'),
              style: t.sec(t.sheetInk2),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: widget.existing == null && widget.name.isEmpty,
              style: style,
              textCapitalization: TextCapitalization.sentences,
              decoration: dec(tr('Name'), hint: tr('e.g. Beef khichuri')),
            ),
            gap,
            TextField(
              controller: _portion,
              style: style,
              decoration: dec(tr('Serving'), hint: tr('e.g. 1 plate, 1 piece, 1 cup')),
            ),
            gap,
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _kcal,
                    style: style,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: dec('kcal', suffix: 'kcal'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _protein,
                    style: style,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: dec(tr('Protein (optional)'), suffix: 'g'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(tr('Category'), style: t.meta(t.sheetInk2)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (key, label) in foodCategories)
                  groundChip(
                    context,
                    label,
                    _cat == key,
                    () => setState(() => _cat = _cat == key ? '' : key),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _rare,
              onChanged: (v) => setState(() => _rare = v),
              title: Text(tr('Junk food'), style: t.body(color: t.sheetInk)),
              subtitle: Text(
                tr('Fried, fast food, sweets, sugary drinks: counts toward the junk rule'),
                style: t.meta(t.sheetInk2),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: t.sec(t.alert)),
              ),
            const SizedBox(height: 8),
            Cta(
              label: widget.existing == null ? tr('Add food') : tr('Save'),
              onTap: _save,
            ),
          ],
        ),
      ),
    );
  }
}
