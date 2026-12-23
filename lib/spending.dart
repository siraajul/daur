import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'activity_anim.dart' show SlideIn;
import 'adaptive.dart' show Segments;
import 'dau.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, niceDate, thousands, undoToast;
import 'ui.dart';
import 'visuals.dart';

/// What the diet and gym cost, by category. Taka, whole numbers.
List<(String, String, IconData)> get spendCats => [
  ('food', tr('Groceries'), Icons.shopping_basket_outlined),
  ('out', tr('Eating out'), Icons.restaurant_outlined),
  ('gym', tr('Gym'), Icons.fitness_center_rounded),
  ('supp', tr('Supplements'), Icons.science_outlined),
  ('gear', tr('Gear'), Icons.directions_run_rounded),
  ('health', tr('Health'), Icons.medical_services_outlined),
  ('other', tr('Other'), Icons.more_horiz_rounded),
];
(String, String, IconData) spendCat(String id) =>
    spendCats.firstWhere((c) => c.$1 == id, orElse: () => spendCats.last);
String taka(int n) => '৳${thousands(n)}';

List<String> get _months => [
  tr('January'),
  tr('February'),
  tr('March'),
  tr('April'),
  tr('May'),
  tr('June'),
  tr('July'),
  tr('August'),
  tr('September'),
  tr('October'),
  tr('November'),
  tr('December'),
];

/// You → Spending: the month's total and its weeks against a budget, where it went, and every
/// entry by day.
class SpendingScreen extends StatefulWidget {
  const SpendingScreen({super.key, required this.store});
  final Store store;
  @override
  State<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends State<SpendingScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String get _key =>
      '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
  bool get _thisMonth =>
      _month.year == DateTime.now().year &&
      _month.month == DateTime.now().month;

  static String _keyOf(DateTime m) =>
      '${m.year}-${m.month.toString().padLeft(2, '0')}';

  void _go(int by) {
    HapticFeedback.selectionClick();
    setState(() => _month = DateTime(_month.year, _month.month + by));
  }

  /// This month against the last one, by the same day of it; null when there's no last month.
  (int, String)? _change(Store s, int total) {
    final before = DateTime(_month.year, _month.month - 1);
    final prev = s.expensesIn(_keyOf(before));
    if (prev.isEmpty || total == 0) return null;
    final name = _months[before.month - 1];
    if (!_thisMonth) {
      return (total - prev.fold(0, (a, e) => a + e.taka), tr('in {0}', [name]));
    }
    final day = DateTime.now().day;
    return (
      total -
          prev
              .where((e) => DateTime.parse(e.day).day <= day)
              .fold(0, (a, e) => a + e.taka),
      tr('this time in {0}', [name]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final s = widget.store;
        final list = s.expensesIn(_key);
        final total = s.spentIn(_key);
        final cats = s.byCategory(_key).entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final byDay = <String, List<Expense>>{};
        for (final e in list) {
          (byDay[e.day] ??= []).add(e);
        }
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  // a Column, not a lazy list: cards that scrolled away don't slide in again
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PageHeader(tr('Spending')),
                        const SizedBox(height: 12),
                        _hero(t, s, list, total),
                        const SizedBox(height: 10),
                        _budget(context, t, s, total),
                        if (list.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 28),
                            child: Center(
                              child: Dau(mood: DauMood.waiting, size: 130),
                            ),
                          ),
                        if (cats.isNotEmpty) ...[
                          SectionHead(tr('Where it went')),
                          Panel(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            child: Column(
                              children: [
                                for (final (i, c) in cats.indexed)
                                  _CatRow(
                                    key: ValueKey('$_key${c.key}'),
                                    cat: c.key,
                                    amount: c.value,
                                    share: c.value / total,
                                    i: i,
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (list.isNotEmpty) ...[
                          SectionHead(tr('Entries'), side: tr('{0} in all', [list.length])),
                          for (final (i, d) in byDay.entries.indexed)
                            SlideIn(
                              key: ValueKey(d.key),
                              i: i.clamp(0, 3),
                              after: Duration.zero,
                              child: Padding(
                                padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                                child: _day(context, t, s, d.key, d.value),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Cta(
                    label: tr('Add an expense'),
                    onTap: () => addExpense(context, s),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// The month: its name between two arrows, the total big, how that compares, and its weeks.
  Widget _hero(Daur t, Store s, List<Expense> list, int total) {
    final days = _thisMonth
        ? DateTime.now().day
        : DateUtils.getDaysInMonth(_month.year, _month.month);
    final change = _change(s, total);
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('Previous month'),
                onPressed: () => _go(-1),
                icon: Icon(Icons.chevron_left_rounded, color: t.ink),
              ),
              Expanded(
                child: Text(
                  '${_months[_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: t.body(),
                ),
              ),
              IconButton(
                tooltip: tr('Next month'),
                onPressed: _thisMonth ? null : () => _go(1),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: _thisMonth ? t.outline : t.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // counts up to the month's total, and on to the new one when it changes
          Semantics(
            label: taka(total),
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SpringValue(
                value: total.toDouble(),
                builder: (context, v) => Text(
                  taka(v.round().clamp(0, 1 << 31)),
                  style: t.x(46, weight: FontWeight.w800),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            total == 0 ? tr('Nothing logged yet') : tr('{0} a day', [taka(total ~/ days)]),
            style: t.sec(),
            textAlign: TextAlign.center,
          ),
          if (change case (final by, final since)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
              decoration: BoxDecoration(
                color: by <= 0 ? t.accentSoft : t.faint,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    by == 0
                        ? Icons.drag_handle_rounded
                        : by < 0
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 16,
                    color: by <= 0 ? t.accent : t.ink2,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      by == 0
                          ? tr('The same as {0}', [since])
                          : tr('{0} {1} than {2}', [taka(by.abs()), by < 0 ? tr('less') : tr('more'), since]),
                      style: t.meta(t.ink),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (total > 0) ...[
            const SizedBox(height: 18),
            _WeekChart(
              key: ValueKey(_key),
              month: _month,
              list: list,
              budget: s.monthBudget,
            ),
          ],
        ],
      ),
    );
  }

  /// The budget: what's left of it as a bar, and what that is a day; tap to set or change it.
  Widget _budget(BuildContext context, Daur t, Store s, int total) {
    final budget = s.monthBudget;
    if (budget == null) {
      return RowGroup(
        children: [
          RowLine(
            icon: Icons.savings_outlined,
            title: tr('Set a monthly budget'),
            onTap: () => _editBudget(context, s),
          ),
        ],
      );
    }
    final over = total > budget;
    final n = DateTime.now();
    final left = DateUtils.getDaysInMonth(n.year, n.month) - n.day + 1;
    return Panel(
      onTap: () => _editBudget(context, s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconDisc(
                Icons.savings_outlined,
                size: 40,
                color: over ? t.alert : null,
                fill: over ? t.alertSoft : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      over
                          ? tr('{0} over {1}', [taka(total - budget), taka(budget)])
                          : tr('{0} left of {1}', [taka(budget - total), taka(budget)]),
                      style: t.body(color: over ? t.alert : null),
                    ),
                    if (_thisMonth && !over)
                      Text(
                        left == 1
                            ? tr('for the last day')
                            : tr('{0} a day for {1} days', [taka((budget - total) ~/ left), left]),
                        style: t.meta(),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.edit_outlined, size: 20, color: t.ink2),
            ],
          ),
          const SizedBox(height: 14),
          Meter(frac: total / budget, height: 10, color: over ? t.alert : null),
        ],
      ),
    );
  }

  /// One day's entries on a card, the day and what it came to on top.
  Widget _day(
    BuildContext context,
    Daur t,
    Store s,
    String day,
    List<Expense> list,
  ) => Panel(
    padding: const EdgeInsets.fromLTRB(16, 12, 4, 6),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 12, bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(niceDate(DateTime.parse(day)), style: t.meta()),
              ),
              if (list.length > 1)
                Text(taka(list.fold(0, (a, e) => a + e.taka)), style: t.meta()),
            ],
          ),
        ),
        for (final e in list)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                IconDisc(spendCat(e.cat).$3, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.note.isEmpty ? spendCat(e.cat).$2 : e.note,
                        style: t.body(),
                      ),
                      if (e.note.isNotEmpty)
                        Text(spendCat(e.cat).$2, style: t.meta()),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                RowEnd(share: .22, child: Text(taka(e.taka), style: t.x(16))),
                IconButton(
                  tooltip: tr('Delete'),
                  icon: Icon(Icons.close_rounded, size: 20, color: t.ink2),
                  onPressed: () {
                    final snap = s.snapshot();
                    s.removeExpense(e);
                    undoToast(
                      context,
                      tr('{0} deleted', [taka(e.taka)]),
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

  Future<void> _editBudget(BuildContext context, Store s) async {
    final v = await askNumber(
      context,
      tr('Monthly budget'),
      initial: s.monthBudget?.toString(),
      prefix: '৳ ',
      hint: 'e.g. 15000',
      side: s.monthBudget != null
          ? (tr('Remove budget'), () => s.setBudget(0))
          : null,
    );
    if (v != null) s.setBudget(v.round());
  }
}

/// The month in weeks (1–7, 8–14, …): what each cost, and with a budget a dashed line at that
/// week's share of it, so the short last week is measured fairly. Over its line a bar is clay.
class _WeekChart extends StatelessWidget {
  const _WeekChart({
    super.key,
    required this.month,
    required this.list,
    required this.budget,
  });
  final DateTime month;
  final List<Expense> list;
  final int? budget;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final n = DateUtils.getDaysInMonth(month.year, month.month);
    final now = DateTime.now();
    final current = month.year == now.year && month.month == now.month;
    final weeks = [
      for (var from = 1; from <= n; from += 7)
        (from: from, to: from + 6 > n ? n : from + 6),
    ];
    final spent = [
      for (final w in weeks)
        list
            .where((e) {
              final d = DateTime.parse(e.day).day;
              return d >= w.from && d <= w.to;
            })
            .fold(0, (a, e) => a + e.taka),
    ];
    final share = [
      for (final w in weeks)
        budget == null ? 0.0 : budget! * (w.to - w.from + 1) / n,
    ];
    final top = [
      ...spent.map((v) => v.toDouble()),
      ...share,
      1.0,
    ].reduce((a, b) => a > b ? a : b);
    const h = 96.0;
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, w) in weeks.indexed)
              Expanded(
                child: Semantics(
                  label: tr('{0} to {1}: {2}', [w.from, w.to, taka(spent[i])]),
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      SizedBox(
                        height: 20,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            spent[i] == 0 ? '' : taka(spent[i]),
                            style: t.meta(t.ink),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: h,
                        width: double.infinity,
                        child: SpringValue(
                          value: spent[i] / top,
                          delay: Duration(milliseconds: 120 + 70 * i),
                          builder: (context, v) => CustomPaint(
                            painter: _BarPainter(
                              v.clamp(0, 1).toDouble(),
                              share[i] / top,
                              bar: budget != null && spent[i] > share[i]
                                  ? t.alert
                                  : t.accent,
                              stub: t.faint,
                              line: t.ink2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 20,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            w.from == w.to ? '${w.from}' : '${w.from}–${w.to}',
                            style:
                                current && now.day >= w.from && now.day <= w.to
                                ? t
                                      .meta(t.ink)
                                      .copyWith(fontWeight: FontWeight.w700)
                                : t.meta(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (budget != null) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size(22, 2),
                painter: _DashPainter(t.ink2),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  tr('the week\'s share of your budget'),
                  style: t.meta(),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(
    this.v,
    this.at, {
    required this.bar,
    required this.stub,
    required this.line,
  });
  final double v, at; // the bar's height and its budget line, 0..1; 0 = no line
  final Color bar, stub, line;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 30.0;
    final h = v <= .001 ? 6.0 : (size.height * v).clamp(8.0, size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((size.width - w) / 2, size.height - h, w, h),
        const Radius.circular(8),
      ),
      Paint()..color = v <= .001 ? stub : bar,
    );
    if (at > 0) {
      canvas.save();
      canvas.translate(4, size.height * (1 - at));
      _dash(canvas, size.width - 8, line);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) =>
      o.v != v || o.at != at || o.bar != bar || o.stub != stub;
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => _dash(canvas, size.width, color);
  @override
  bool shouldRepaint(_DashPainter o) => o.color != color;
}

void _dash(Canvas canvas, double width, Color color) {
  final p = Paint()
    ..color = color
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;
  for (var x = 0.0; x < width; x += 7) {
    canvas.drawLine(
      Offset(x, 1),
      Offset((x + 3.5).clamp(0, width).toDouble(), 1),
      p,
    );
  }
}

/// A category: its icon and name, what it cost and its share, and that share as a bar.
class _CatRow extends StatelessWidget {
  const _CatRow({
    super.key,
    required this.cat,
    required this.amount,
    required this.share,
    required this.i,
  });
  final String cat;
  final int amount, i;
  final double share;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final (_, name, icon) = spendCat(cat);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          IconDisc(icon, size: 40),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(name, style: t.body())),
                    const SizedBox(width: 8),
                    RowEnd(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: taka(amount), style: t.x(16)),
                            TextSpan(
                              text: '   ${(share * 100).round()}%',
                              style: t.meta(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Meter(
                  frac: share,
                  delay: Duration(milliseconds: 150 + 80 * i),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The add sheet: amount, category, an optional note, today or yesterday.
Future<void> addExpense(BuildContext context, Store s) async {
  final amount = TextEditingController(), note = TextEditingController();
  var cat = 'food';
  var daysAgo = 0;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final t = Daur.of(ctx);
        final v = int.tryParse(amount.text) ?? 0;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(ctx).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Add an expense'), style: t.title(t.sheetInk)),
              const SizedBox(height: 8),
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(7),
                ],
                style: t.x(44, color: t.sheetInk, weight: FontWeight.w800),
                cursorColor: t.accent,
                decoration: InputDecoration(
                  prefixText: '৳ ',
                  prefixStyle: t.x(44, color: t.sheetInk2),
                  hintText: '0',
                  hintStyle: t.x(44, color: t.outline),
                  border: InputBorder.none,
                ),
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 4),
              for (var r = 0; r < spendCats.length; r += 4)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      for (var i = r; i < r + 4; i++)
                        Expanded(
                          child: i < spendCats.length
                              ? _CatPick(
                                  cat: spendCats[i],
                                  on: cat == spendCats[i].$1,
                                  onTap: () => set(() => cat = spendCats[i].$1),
                                )
                              : const SizedBox(),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              TextField(
                controller: note,
                style: t.body(color: t.sheetInk, weight: FontWeight.w500),
                cursorColor: t.accent,
                decoration: InputDecoration(
                  hintText: tr('Note (optional), e.g. whey 2 lb'),
                  hintStyle: t.sec(t.sheetInk2),
                  filled: true,
                  fillColor: t.ground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Daur.rInner),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Daur.rInner),
                    borderSide: BorderSide(color: t.accent, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Segments<int>(
                items: [(0, tr('Today'), null), (1, tr('Yesterday'), null)],
                value: daysAgo,
                onSheet: true,
                onChanged: (d) => set(() => daysAgo = d),
              ),
              const SizedBox(height: 16),
              Cta(
                label: tr('Save'),
                trailing: v > 0 ? taka(v) : null,
                muted: v <= 0,
                onTap: v <= 0
                    ? null
                    : () {
                        final n = DateTime.now();
                        s.addExpense(
                          Expense(
                            dayKey(DateTime(n.year, n.month, n.day - daysAgo)),
                            v,
                            cat,
                            note.text.trim(),
                          ),
                        );
                        HapticFeedback.mediumImpact();
                        Navigator.pop(ctx);
                      },
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// A category to pick in the add sheet: its icon in a disc, solid green when chosen, name under.
class _CatPick extends StatelessWidget {
  const _CatPick({required this.cat, required this.on, required this.onTap});
  final (String, String, IconData) cat;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      child: Press(
        scale: .92,
        child: InkWell(
          borderRadius: BorderRadius.circular(Daur.rInner),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Column(
              children: [
                IconDisc(
                  cat.$3,
                  size: 48,
                  color: on ? t.onAccent : null,
                  fill: on ? t.accent : null,
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    cat.$2,
                    style: t
                        .meta(on ? t.accent : t.sheetInk)
                        .copyWith(
                          fontSize: 12.5,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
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
