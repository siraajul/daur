import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'diet.dart';
import 'activity_anim.dart' show SlideIn;
import 'cloud.dart';
import 'meal_ai.dart';
import 'plan.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, thousands;
import 'ui.dart';
import 'visuals.dart';

/// What changed between two charts, in words ("Lunch: Beef + rice added"), for the people who
/// follow it. Same four meals in the same order on both sides.
List<String> chartChanges(List<Meal> before, List<Meal> after) {
  final out = <String>[];
  for (var i = 0; i < after.length && i < before.length; i++) {
    final b = before[i], a = after[i];
    final bn = {for (final o in b.options) o.name: o},
        an = {for (final o in a.options) o.name: o};
    for (final n in an.keys) {
      final was = bn[n];
      if (was == null) {
        out.add('${a.name}: $n added');
      } else if (was.kcal != an[n]!.kcal ||
          was.protein != an[n]!.protein ||
          was.items.join('|') != an[n]!.items.join('|')) {
        out.add('${a.name}: $n changed');
      }
    }
    for (final n in bn.keys) {
      if (!an.containsKey(n)) out.add('${a.name}: $n removed');
    }
    if (a.note != b.note) out.add('${a.name}: note changed');
  }
  return out;
}

/// The trainer writes someone's diet chart: each meal's options, with what's in them and how
/// much. A typical day (each meal's first option) is totalled against their target.
class DietChartEditor extends StatefulWidget {
  const DietChartEditor({
    super.key,
    required this.owner,
    required this.ownerName,
    required this.initial,
    required this.kcalGoal,
    this.eats = 'any',
    required this.store,
  });
  final String owner, ownerName;
  final List<Meal> initial;
  final int kcalGoal;
  final String eats; // what they eat (diet.dart), so the chart can fit it
  final Store store;
  @override
  State<DietChartEditor> createState() => _DietChartEditorState();
}

class _DietChartEditorState extends State<DietChartEditor> {
  late final List<Meal> _chart = [...widget.initial];
  bool _saving = false;

  List<String> get _changes => chartChanges(widget.initial, _chart);

  void _setOptions(int meal, List<MealOption> options) =>
      setState(() => _chart[meal] = _chart[meal].withOptions(options));

  Future<void> _edit(int meal, [int? index]) async {
    final m = _chart[meal];
    final edited = await showModalBottomSheet<MealOption?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _OptionSheet(
        meal: tr(m.name),
        initial: index == null ? null : m.options[index],
        store: widget.store,
      ),
    );
    if (edited == null) return;
    final opts = [...m.options];
    index == null ? opts.add(edited) : opts[index] = edited;
    _setOptions(meal, opts);
  }

  Future<void> _send() async {
    setState(() => _saving = true);
    final msg = await Cloud.instance.saveChart(widget.owner, _chart, _changes);
    if (!mounted) return;
    setState(() => _saving = false);
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('Sent to {0}', [widget.ownerName]))));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final day = _chart.fold(
      0,
      (a, m) => a + (m.options.isEmpty ? 0 : m.options.first.kcal),
    );
    final protein = _chart.fold(
      0,
      (a, m) => a + (m.options.isEmpty ? 0 : m.options.first.protein),
    );
    final over = day > widget.kcalGoal;
    final changes = _changes;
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
                    PageHeader(
                      tr('Diet chart'),
                      sub: [widget.ownerName, if (widget.eats != 'any') dietName(widget.eats)].join(' · '),
                    ),
                    const SizedBox(height: 12),
                    // a typical day (each meal's first option) against their target
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('Typical day'), style: t.sec()),
                          const SizedBox(height: 6),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: thousands(day),
                                  style: t.x(
                                    34,
                                    weight: FontWeight.w800,
                                    color: over ? t.alert : null,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      tr(' of {0} kcal', [thousands(widget.kcalGoal)]),
                                  style: t.x(16, color: t.ink2),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Meter(
                            frac: day / widget.kcalGoal,
                            height: 10,
                            color: over ? t.alert : null,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            tr('{0} g protein · each meal\'s first option', [protein]),
                            style: t.meta(),
                          ),
                        ],
                      ),
                    ),
                    for (final (i, m) in _chart.indexed)
                      SlideIn(
                        i: i,
                        after: Duration.zero,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: _mealCard(t, i, m),
                        ),
                      ),
                    if (changes.isNotEmpty) ...[
                      SectionHead(tr('What they\'ll see changed')),
                      Panel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            for (final c in changes)
                              Tip(Icons.edit_outlined, changeLine(c)),
                          ],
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
                label: changes.isEmpty
                    ? tr('No changes yet')
                    : tr('Send to {0}', [widget.ownerName.split(' ').first]),
                trailing: changes.isEmpty
                    ? null
                    : '${changes.length} ${changes.length == 1 ? tr('change') : tr('changes')}',
                muted: changes.isEmpty,
                onTap: changes.isEmpty || _saving ? null : _send,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A meal on one card: when it is, its options as rows to edit, and a + for another.
  Widget _mealCard(Daur t, int i, Meal m) => Panel(
    padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 12, 6),
          child: Row(
            children: [
              IconDisc(mealIcon(m.id), size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr(m.name), style: t.head()),
                    const SizedBox(height: 2),
                    Text(m.window, style: t.meta()),
                  ],
                ),
              ),
              RoundAction(
                icon: Icons.add_rounded,
                label: tr('Add an option to {0}', [tr(m.name)]),
                onTap: () => _edit(i),
              ),
            ],
          ),
        ),
        for (final (j, o) in m.options.indexed) ...[
          const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16),
          InkWell(
            onTap: () => _edit(i, j),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr(o.name), style: t.body()),
                        const SizedBox(height: 2),
                        for (final item in o.items)
                          Text('· ${tr(item)}', style: t.meta()),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(tr('{0} kcal', [o.kcal]), style: t.x(15)),
                            Text(tr('{0} g protein', [o.protein]), style: t.meta()),
                            if (clash(o, widget.eats) case final why?)
                              Text(why, style: t.meta(t.ink).copyWith(fontWeight: FontWeight.w700)),
                            if (j == 0 && m.options.length > 1)
                              Text(
                                tr('Typical day'),
                                style: t
                                    .meta(t.accent)
                                    .copyWith(fontWeight: FontWeight.w700),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (m.options.length > 1)
                    IconButton(
                      tooltip: tr('Remove {0}', [tr(o.name)]),
                      icon: Icon(Icons.close_rounded, size: 20, color: t.ink2),
                      onPressed: () =>
                          _setOptions(i, [...m.options]..removeAt(j)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// One option of a meal: its name, what's in it with amounts (one per line), kcal and protein.
/// The AI estimate fills kcal and protein from the lines.
class _OptionSheet extends StatefulWidget {
  const _OptionSheet({
    required this.meal,
    required this.initial,
    required this.store,
  });
  final String meal;
  final MealOption? initial;
  final Store store;
  @override
  State<_OptionSheet> createState() => _OptionSheetState();
}

class _OptionSheetState extends State<_OptionSheet> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _items = TextEditingController(
    text: widget.initial?.items.join('\n') ?? '',
  );
  late final _kcal = TextEditingController(
    text: widget.initial?.kcal.toString() ?? '',
  );
  late final _protein = TextEditingController(
    text: widget.initial?.protein.toString() ?? '',
  );
  bool _estimating = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _items, _kcal, _protein]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _lines => [
    for (final l in _items.text.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];

  Future<void> _estimate() async {
    setState(() {
      _estimating = true;
      _error = null;
    });
    try {
      final foods = await MealAi.estimate(_lines.join(', '), widget.store);
      _kcal.text = '${foods.fold(0, (a, f) => a + f.totalKcal)}';
      _protein.text = '${foods.fold(0, (a, f) => a + f.totalProtein)}';
    } catch (e) {
      _error = e is AiQuotaGone
          ? tr('The free AI is used up for today: type kcal and protein')
          : tr('Couldn\'t estimate: {0}', [e]);
    }
    if (mounted) setState(() => _estimating = false);
  }

  void _save() {
    final kcal = int.tryParse(_kcal.text.trim()),
        protein = int.tryParse(_protein.text.trim());
    if (_name.text.trim().isEmpty ||
        _lines.isEmpty ||
        kcal == null ||
        protein == null) {
      setState(
        () => _error = tr('Give it a name, what\'s in it, kcal and protein'),
      );
      return;
    }
    Navigator.pop(
      context,
      MealOption(_name.text.trim(), _lines, kcal, protein),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    OutlineInputBorder edge([Color? c]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Daur.rInner),
      borderSide: c == null ? BorderSide.none : BorderSide(color: c, width: 2),
    );
    InputDecoration deco(String label, [String? hint]) => InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: t.sec(t.sheetInk2),
      floatingLabelStyle: t.sec(t.accent),
      hintStyle: t.sec(t.sheetInk2),
      alignLabelWithHint: true,
      filled: true,
      fillColor: t.ground,
      border: edge(),
      enabledBorder: edge(),
      focusedBorder: edge(t.accent),
    );
    final style = t.body(color: t.sheetInk, weight: FontWeight.w500);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.meal, style: t.title(t.sheetInk)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            style: style,
            decoration: deco(tr('Name'), tr('e.g. Chicken + rice')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _items,
            onChanged: (_) =>
                setState(() {}), // Estimate wakes up with the first line
            style: style,
            minLines: 3,
            maxLines: 8,
            decoration: deco(
              tr('What\'s in it, one per line'),
              tr('1 cup cooked rice\n180 g chicken\nSalad'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _estimating || _lines.isEmpty ? null : _estimate,
              style: FilledButton.styleFrom(
                backgroundColor: t.accentSoft,
                foregroundColor: t.accent,
                disabledBackgroundColor: t.faint,
                disabledForegroundColor: t.sheetInk2,
                shape: const StadiumBorder(),
                textStyle: t.body(),
              ),
              icon: _estimating
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 20),
              label: Text(tr('Estimate')),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _kcal,
                  style: style,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: deco(tr('kcal')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _protein,
                  style: style,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: deco(tr('protein g')),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: t.sec(t.alert)),
          ],
          const SizedBox(height: 16),
          Cta(label: tr('Done'), onDark: false, onTap: _save),
        ],
      ),
    );
  }
}
