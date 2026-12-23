import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'activity_anim.dart' show Stamp;
import 'adaptive.dart';
import 'food_db.dart' show editFood;
import 'food_search.dart';
import 'foods.dart';
import 'motion.dart';
import 'plan.dart';
import 'meal_ai.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';
import 'visuals.dart';
import 'today.dart' show Cta, thousands, junkStatus;

/// Opens the logging sheet for [meal], or for an extra between meals when [meal] is null.
/// Returns a short message for the undo snackbar, or null if nothing changed.
Future<String?> showMealSheet(
  BuildContext context,
  Store store, {
  Meal? meal,
  int n = 0,
  bool other = false,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Daur.of(context).ground,
  builder: (_) => MealSheet(store: store, meal: meal, n: n, other: other),
);

enum _Mode { plan, other }

const _portions = [.5, 1.0, 1.5, 2.0];
String qtyText(double q) => q == .5
    ? '½'
    : q == 1.5
    ? '1½'
    : q == q.roundToDouble()
    ? '${q.toInt()}'
    : '$q';

class MealSheet extends StatefulWidget {
  const MealSheet({
    super.key,
    required this.store,
    this.meal,
    this.n = 0,
    this.other = false,
  });
  final Store store;
  final Meal? meal;
  final int n;
  final bool other; // open on "Something else"
  @override
  State<MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<MealSheet> {
  Store get s => widget.store;
  Meal? get m => widget.meal;
  bool get isExtra => m == null;
  bool get logged => m != null && s.done.containsKey(m!.id);

  late _Mode mode = isExtra || widget.other || s.ateOther(m!)
      ? _Mode.other
      : _Mode.plan;
  late int opt = m == null
      ? 0
      : m!.options.indexOf(s.chosen(m!)); // the same option Today shows
  late double portion = m == null ? 1 : s.portionOf(m!);
  late final List<Eaten> plate = [...?s.other[m?.id]];
  final _search = TextEditingController();
  // the search box keeps its keyboard when what's above it folds away
  final _searchKey = GlobalKey();
  bool _searching = false;
  String? _cat; // category chip; ignored while typing (search looks everywhere)
  String get query => _search.text;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _loadAiLeft();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int get selKcal => mode == _Mode.plan
      ? (s.optKcal(m!, m!.options[opt]) * portion).round()
      : plate.fold(0, (a, e) => a + e.totalKcal);
  int get selProtein => mode == _Mode.plan
      ? (s.optProtein(m!, m!.options[opt]) * portion).round()
      : plate.fold(0, (a, e) => a + e.totalProtein);

  /// Logging this selection makes a new junk meal (a keep-rare food where there wasn't one).
  bool get addsJunk =>
      mode == _Mode.other &&
      plate.any((e) => e.rare) &&
      !(m != null && s.mealRare(m!));

  /// The day's totals if this selection is logged (replacing what this meal counted before).
  (int, int) get after {
    final prevK = logged ? s.mealKcal(m!) : 0,
        prevP = logged ? s.mealProtein(m!) : 0;
    return (s.kcal - prevK + selKcal, s.protein - prevP + selProtein);
  }

  void _add(Eaten e) {
    HapticFeedback.selectionClick();
    setState(() {
      final i = plate.indexWhere((p) => p.name == e.name);
      i < 0 ? plate.add(e) : plate[i] = plate[i].withQty(plate[i].qty + 1);
    });
  }

  bool _aiBusy = false;
  int? _aiLeft; // free AI estimates left today for the whole project (null while loading)

  Future<void> _loadAiLeft() async {
    final n = await MealAi.left(s);
    if (mounted) setState(() => _aiLeft = n);
  }

  Future<void> _estimate(String text) async {
    setState(() => _aiBusy = true);
    try {
      final items = await MealAi.estimate(text, s);
      if (!mounted) return;
      setState(() {
        for (final e in items) {
          final i = plate.indexWhere((p) => p.name == e.name);
          i < 0
              ? plate.add(e)
              : plate[i] = plate[i].withQty(plate[i].qty + e.qty);
        }
        _search.clear();
      });
      HapticFeedback.mediumImpact();
      if (items.isEmpty)
        _say('Couldn\'t find food in that. Try "2 parathas and an egg".');
    } on AiQuotaGone {
      _say(
        'Today\'s free AI estimates are used up. Back at ${MealAi.resetsAt()}.',
      );
    } catch (e) {
      debugPrint('MealAi: $e');
      _say('AI estimate unavailable right now. Search the list instead.');
    } finally {
      if (mounted) setState(() => _aiBusy = false);
      _loadAiLeft();
    }
  }

  void _say(String msg) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(behavior: SnackBarBehavior.floating, content: Text(msg)),
  );

  Widget _aiRow(Daur t, String text) {
    final saved = s.hasEstimate(text); // estimated before: reused, no AI
    return InkWell(
      onTap: _aiBusy || (_aiLeft == 0 && !saved) ? null : () => _estimate(text),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: t.accent,
                shape: BoxShape.circle,
              ),
              child: _aiBusy
                  ? Padding(
                      padding: const EdgeInsets.all(11),
                      child: CircularProgressIndicator.adaptive(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(t.onAccent),
                      ),
                    )
                  : Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.auto_awesome_rounded,
                      color: t.onAccent,
                      size: 20,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _aiBusy
                        ? 'Estimating…'
                        : saved
                        ? 'Use saved estimate for “$text”'
                        : 'Estimate “$text”',
                    style: t.body(color: t.sheetInk),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    saved
                        ? 'Saved earlier · no AI used'
                        : switch (_aiLeft) {
                            null => 'AI · check the numbers before logging',
                            0 =>
                              'Free AI used up today · back at ${MealAi.resetsAt()}',
                            final n => 'AI · $n left today · check the numbers',
                          },
                    style: t.meta(t.sheetInk2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setQty(int i, double q) => setState(
    () => q <= 0 ? plate.removeAt(i) : plate[i] = plate[i].withQty(q),
  );

  Future<void> _custom() async {
    final e = await editFood(context, s, name: query.trim());
    if (e == null) return;
    _add(e);
    setState(_search.clear);
  }

  void _log() {
    HapticFeedback.mediumImpact();
    if (isExtra) {
      s.addExtras(List.of(plate));
      Navigator.pop(context, 'Extra added · $selKcal kcal');
      return;
    }
    final wasLogged = logged;
    if (mode == _Mode.plan) {
      s.choose(m!, opt);
      s.logMeal(m!, portionX: portion);
    } else {
      s.logMeal(m!, instead: List.of(plate));
    }
    Navigator.pop(
      context,
      '${m!.name} ${wasLogged ? 'updated' : 'logged'} · $selKcal kcal',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final (aK, aP) = after;
    final over = aK - s.kcalGoal;
    final canLog = mode == _Mode.plan || plate.isNotEmpty;
    final name = isExtra ? 'extra' : m!.name.toLowerCase();
    final keys = MediaQuery.viewInsetsOf(context).bottom > 0;
    // while searching, the room above the keyboard belongs to the results
    final searching = mode == _Mode.other && (keys || query.isNotEmpty);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .86,
        maxChildSize: .96,
        minChildSize: .5,
        builder: (context, scroll) {
          if (searching != _searching) {
            _searching = searching;
            // the list just lost (or got back) its top: start from there, with the search box
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (scroll.hasClients) scroll.jumpTo(0);
            });
          }
          return Column(
            children: [
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    if (!searching) ...[
                      Row(
                        children: [
                          IconDisc(
                            isExtra ? Icons.add_rounded : mealIcon(m!.id),
                            size: 48,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isExtra ? 'Extra' : m!.name,
                                  style: t.title(),
                                ),
                                Text(
                                  isExtra
                                      ? 'Between meals · counts to the day'
                                      : 'Meal ${widget.n ~/ 100} of 4 · ${m!.window}',
                                  style: t.sec(),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // impact before logging: the day's bar moves as you pick
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Today after this', style: t.sec()),
                            const SizedBox(height: 4),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Odometer(
                                  text: thousands(aK),
                                  style: t.x(
                                    28,
                                    weight: FontWeight.w800,
                                    color: over > 0 && !s.gaining
                                        ? t.alert
                                        : t.ink,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'of ${thousands(s.kcalGoal)} kcal',
                                      style: t.sec(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '$aP g protein',
                                      style: t.sec(t.ink),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Meter(
                              frac: aK / s.kcalGoal,
                              color: over > 0 && !s.gaining ? t.alert : null,
                            ),
                            if (over > 0) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Over by ${thousands(over)} kcal',
                                style: t.sec(s.gaining ? null : t.alert),
                              ),
                            ],
                            if (addsJunk) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    Icons.fastfood_outlined,
                                    size: 18,
                                    color: t.alert,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      junkStatus(s, adding: 1).$1,
                                      style: t.sec(t.alert),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (!isExtra)
                        Segments<_Mode>(
                          onSheet: true,
                          items: const [
                            (_Mode.plan, 'Planned', Icons.check_circle_outline),
                            (_Mode.other, 'Something else', Icons.swap_horiz),
                          ],
                          value: mode,
                          onChanged: (v) => setState(() => mode = v),
                        ),
                    ],
                    const SizedBox(height: 12),
                    ...(mode == _Mode.plan ? _planned(t) : _other(t)),
                  ],
                ),
              ),
              // actions stay in the thumb zone; nothing to log yet, nothing in the results' way
              if (canLog || !searching)
                Container(
                  decoration: BoxDecoration(
                    color: t.card,
                    border: Border(top: BorderSide(color: t.rule)),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    8 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (mode == _Mode.other && plate.isNotEmpty)
                        _plate(t, keys ? 96 : 168),
                      Cta(
                        label: !canLog
                            ? 'Pick what you ate'
                            : isExtra
                            ? 'Add extra'
                            : logged
                            ? 'Update $name'
                            : 'Log $name',
                        trailing: canLog ? '$selKcal kcal' : null,
                        muted: !canLog,
                        onDark: false,
                        onTap: canLog ? _log : null,
                      ),
                      if (!isExtra && !searching)
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            final msg = logged
                                ? '${m!.name} cleared'
                                : '${m!.name} skipped';
                            logged ? s.unlogMeal(m!) : s.skipMeal(m!);
                            Navigator.pop(context, msg);
                          },
                          child: Text(
                            logged ? 'Clear $name' : 'Skip $name',
                            style: t.sec(t.sheetInk2),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _planned(Daur t) => [
    for (final (i, o) in m!.options.indexed)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(
          selected: i == opt,
          inMutuallyExclusiveGroup: true,
          child: Panel(
            tint: i == opt ? t.accentSoft : null,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => opt = i);
            },
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            // the chosen one opens to show what's in it
            child: AnimatedSize(
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stamp(
                    key: ValueKey(i == opt),
                    on: i == opt,
                    child: i == opt
                        ? Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: t.accent,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              color: t.onAccent,
                              size: 24,
                            ),
                          )
                        : IconDisc(foodIcon(o.name), size: 42),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.name, style: t.body()),
                        Text(
                          '${(s.optKcal(m!, o) * (i == opt ? portion : 1)).round()} kcal · ${(s.optProtein(m!, o) * (i == opt ? portion : 1)).round()} g protein',
                          style: t.sec(),
                        ),
                        if (i == opt) ...[
                          const SizedBox(height: 6),
                          Text(o.items.join(' · '), style: t.sec(t.ink)),
                        ],
                        // the menu is written for 1,800 kcal; a personal plan eats more or less of it
                        if (i == opt && (s.mealScale(m!) - 1).abs() >= .05)
                          Text(
                            'Your portion: ${(s.mealScale(m!) * 100).round()}% of this',
                            style: t.meta(t.accent),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    const SizedBox(height: 6),
    Text('How much?', style: t.sec(t.ink)),
    const SizedBox(height: 8),
    Segments<double>(
      onSheet: true,
      items: [
        for (final p in _portions)
          (p, p == 1 ? 'As planned' : '${qtyText(p)}×', null),
      ],
      value: portion,
      onChanged: (p) => setState(() => portion = p),
    ),
    if (s.foodNotes.isNotEmpty) ...[
      const SizedBox(height: 16),
      Text(
        'Your food notes: ${s.foodNotes}. Check the ingredients.',
        style: t.sec(t.sheetInk2),
      ),
    ],
    if (m!.note.isNotEmpty) ...[
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: t.ink2),
          const SizedBox(width: 8),
          Expanded(child: Text(m!.note, style: t.sec(t.sheetInk2))),
        ],
      ),
    ],
  ];

  List<Widget> _other(Daur t) {
    final q = query.trim().toLowerCase();
    final mine = [
      ...s.customFoods,
      ...s.recentFoods
          .where((r) => !s.customFoods.any((c) => c.name == r))
          .map((r) => foods.where((f) => f.name == r).map(Eaten.of).firstOrNull)
          .whereType<Eaten>(),
    ];
    final list = foods
        .where(
          (f) => q.isEmpty ? (_cat == null || f.cat == _cat) : f.matches(q),
        )
        .map(Eaten.of)
        .toList();
    // foods the AI estimated before are searchable too: no AI the second time
    list.addAll(
      s.aiFoods.where(
        (e) =>
            (q.isNotEmpty
                ? foodMatches(e.name, '', q)
                : _cat != null && e.cat == _cat) &&
            !list.any((f) => f.name == e.name),
      ),
    );
    final mineFiltered = _cat != null && q.isEmpty
        ? s.customFoods.where((e) => e.cat == _cat).toList()
        : mine.where((f) => q.isEmpty || foodMatches(f.name, '', q)).toList();

    Widget row(Eaten e, {String? portionText}) {
      final inPlate = plate.where((p) => p.name == e.name).firstOrNull;
      return InkWell(
        onTap: () => _add(e),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              IconDisc(foodIcon(e.name, e.cat), size: 40, rare: e.rare),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.name,
                      style: t.body(color: t.sheetInk, weight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(portionText ?? 'portion', style: t.meta()),
                    Text(
                      '${e.kcal} kcal · ${e.protein} g protein',
                      style: t.sec(t.ink),
                    ),
                  ],
                ),
              ),
              // the + turns green and counts once it's on the plate
              Pop(
                trigger: inPlate?.qty ?? 0,
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: inPlate == null ? t.accentSoft : t.accent,
                    shape: BoxShape.circle,
                  ),
                  child: inPlate == null
                      ? Icon(Icons.add_rounded, size: 20, color: t.accent)
                      : Text(
                          '${qtyText(inPlate.qty)}×',
                          style: t.x(13, color: t.onAccent),
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    String portionOf(Eaten e) => e.portion.isNotEmpty
        ? e.portion
        : foods.where((f) => f.name == e.name).firstOrNull?.portion ??
              'your portion';

    return [
      TextField(
        key: _searchKey,
        controller: _search,
        onChanged: (_) => setState(() {}),
        style: t.body(color: t.sheetInk, weight: FontWeight.w400),
        decoration: InputDecoration(
          hintText: 'Search, e.g. biryani, beef, singara',
          hintStyle: t.sec(t.sheetInk2),
          prefixIcon: Icon(Icons.search, color: t.sheetInk2),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: Icon(Icons.close_rounded, color: t.sheetInk2),
                  onPressed: () => setState(_search.clear),
                ),
          filled: true,
          fillColor: t.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Daur.rInner),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      if (q.isEmpty) ...[
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final (key, label) in [(null, 'All'), ...foodCategories])
                if (key == null || foods.any((f) => f.cat == key))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: key == null
                          ? null
                          : Icon(
                              categoryIcon(key),
                              size: 18,
                              color: _cat == key ? t.onAccent : t.sheetInk,
                            ),
                      label: Text(label),
                      selected: _cat == key,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _cat = key);
                      },
                      selectedColor: t.accent,
                      labelStyle: TextStyle(
                        color: _cat == key ? t.onAccent : t.sheetInk,
                        fontWeight: FontWeight.w600,
                      ),
                      backgroundColor: t.card,
                      shape: const StadiumBorder(),
                      side: BorderSide(color: _cat == key ? t.accent : t.rule),
                      showCheckmark: false,
                    ),
                  ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      if (mineFiltered.isNotEmpty) ...[
        Text('Yours and recent', style: t.sec(t.ink)),
        const SizedBox(height: 8),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (final e in mineFiltered) row(e, portionText: portionOf(e)),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (list.any((e) => !mineFiltered.any((x) => x.name == e.name)))
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (final e in list.where(
                (e) => !mineFiltered.any((x) => x.name == e.name),
              ))
                row(e, portionText: portionOf(e)),
            ],
          ),
        ),
      // describe it instead of searching: AI splits it into items with kcal and protein
      if (query.trim().length >= 3 && !kIsWeb) _aiRow(t, query.trim()),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.edit_note, color: t.accent),
        title: Text(
          q.isEmpty
              ? 'Add a custom food'
              : 'Add “${query.trim()}” as a custom food',
          style: t.body(color: t.accent),
        ),
        subtitle: Text(
          'Name and kcal; it stays in "Yours" next time',
          style: t.meta(t.sheetInk2),
        ),
        onTap: _custom,
      ),
    ];
  }
}

extension on _MealSheetState {
  /// What's on the plate, pinned above the button so the food list never jumps.
  Widget _plate(Daur t, double most) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: most),
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        for (final (i, e) in plate.indexed)
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: e.name,
                        style: t.body(color: t.sheetInk),
                      ),
                      TextSpan(
                        text: '  ${e.totalKcal} kcal',
                        style: t.meta(t.sheetInk2),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: () => _setQty(i, e.qty - .5),
                icon: Icon(Icons.remove_circle_outline, color: t.sheetInk),
                tooltip: 'Less',
              ),
              SizedBox(
                width: 32,
                child: Text(
                  qtyText(e.qty),
                  textAlign: TextAlign.center,
                  style: t.x(17, color: t.sheetInk),
                ),
              ),
              IconButton(
                onPressed: () => _setQty(i, e.qty + .5),
                icon: Icon(Icons.add_circle_outline, color: t.sheetInk),
                tooltip: 'More',
              ),
            ],
          ),
      ],
    ),
  );
}
