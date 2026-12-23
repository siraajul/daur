import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'diet.dart';
import 'dau.dart';
import 'find_art.dart';
import 'finds.dart';
import 'foods.dart';
import 'motion.dart';
import 'opening.dart' show DayOpening;
import 'remember.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show niceDate;
import 'ui.dart';
import 'visuals.dart';

void openCollection(BuildContext context, Store s) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => CollectionScreen(store: s)));

/// Dau's collection: every fish and fruit, drawn once it has been eaten, a shadow until then. What's
/// missing keeps its name, so it's something to look for at the bazar.
class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final s = store, n = s.found.length, all = findsFor(s.found);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Dau\'s collection')),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              label: tr('{0} of {1} found', [n, all.length]),
                              excludeSemantics: true,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text('$n', style: t.x(46, weight: FontWeight.w800)),
                                    const SizedBox(width: 6),
                                    Text(tr('of {0}', [all.length]), style: t.x(20, color: t.ink2)),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              n == 0
                                  ? diet == 'vegetarian'
                                        ? tr('Eat a fruit, and it gets drawn here.')
                                        : tr('Eat a fish or a fruit, and it gets drawn here.')
                                  : tr('Each new one you eat gets drawn here. Once is enough.'),
                              style: t.sec(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Dau(mood: n == 0 ? DauMood.waiting : DauMood.cheer, size: 104, facesLeft: true),
                    ],
                  ),
                ),
                for (final fish in [if (all.any((f) => f.fish)) true, false]) ...[
                  SectionHead(
                    fish ? tr('Fish') : tr('Fruit'),
                    side: tr('{0} of {1}', [s.foundIn(fish: fish), all.where((f) => f.fish == fish).length]),
                  ),
                  Panel(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final big = MediaQuery.textScalerOf(context).scale(1) > 1.4;
                        final across = big ? 2 : 3;
                        return Wrap(
                          children: [
                            for (final f in all.where((f) => f.fish == fish))
                              SizedBox(width: box.maxWidth / across, child: _Tile(store: s, find: f)),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _season(Find f) => '${tr(_months[f.season!.$1 - 1])}–${tr(_months[f.season!.$2 - 1])}';

/// The day it was found, in as few words as fit under a picture.
String _foundOn(Store s, Find f) {
  final day = s.found[f.id]!;
  if (day.isEmpty) return tr('Found');
  if (day == s.today) return tr('Today');
  final d = DateTime.parse(day);
  return '${d.day} ${tr(_months[d.month - 1])}';
}

class _Tile extends StatelessWidget {
  const _Tile({required this.store, required this.find});
  final Store store;
  final Find find;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), f = find;
    final has = store.found.containsKey(f.id);
    final today = store.found[f.id] == store.today;
    final sub = has
        ? _foundOn(store, f)
        : f.season != null
        ? _season(f)
        : '';
    return Press(
      child: InkWell(
        borderRadius: BorderRadius.circular(Daur.rInner),
        onTap: () => _open(context),
        child: Semantics(
          button: true,
          label: '${f.label}, ${has ? tr('found') : tr('not found yet')}',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Column(
              children: [
                FindArt(f.id, size: 76, found: has),
                const SizedBox(height: 6),
                Text(
                  f.label,
                  style: t.sec(has ? t.ink : t.ink2).copyWith(fontWeight: has ? FontWeight.w700 : FontWeight.w500),
                  textAlign: TextAlign.center,
                ),
                Text(
                  sub,
                  style: t.meta(today ? t.accent : null).copyWith(fontWeight: today ? FontWeight.w700 : null),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) {
    HapticFeedback.selectionClick();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final t = Daur.of(ctx), f = find;
        final day = store.found[f.id];
        final food = foods.firstWhere((x) => x.name == f.food);
        final when = day == null
            ? f.season == null
                  ? tr('Not found yet')
                  : tr('Not found yet. In season {0}', [_season(f)])
            : day.isEmpty
            ? tr('You\'ve had this one')
            : day == store.today
            ? tr('Found today')
            : tr('Found on {0}', [niceDate(DateTime.parse(day))]);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  SpringValue(
                    value: 1,
                    spring: Springs.bouncy,
                    delay: const Duration(milliseconds: 120),
                    builder: (_, v) => Transform.scale(
                      scale: .7 + .3 * v,
                      child: FindArt(f.id, size: 176, found: day != null),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(f.label, style: t.title(t.sheetInk)),
                  Text(f.bn, style: t.body(color: t.sheetInk2, weight: FontWeight.w500)),
                  const SizedBox(height: 14),
                  Text(when, style: t.body(color: day == null ? t.sheetInk2 : t.accent)),
                  const SizedBox(height: 4),
                  Text(
                    tr('{0}: about {1} kcal, {2} g protein', [portionText(food.portion), food.kcal, food.protein]),
                    style: t.sec(t.sheetInk2),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The collection on the You tab: the last few found, and the shadows of what could be next.
class CollectionCard extends StatelessWidget {
  const CollectionCard({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store;
    final all = findsFor(s.found);
    final mine = all.where((f) => s.found.containsKey(f.id)).toList()
      ..sort((a, b) => s.found[b.id]!.compareTo(s.found[a.id]!));
    final month = DateTime.parse(s.today).month;
    final next = all.where((f) => !s.found.containsKey(f.id) && f.inSeason(month));
    final row = [...mine.take(3), ...next.take(5 - mine.take(3).length)];
    return Panel(
      semantics: tr('Dau\'s collection, {0} of {1} found', [mine.length, all.length]),
      onTap: () => openCollection(context, s),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(tr('Dau\'s collection'), style: t.head())),
                Text(tr('{0} of {1}', [mine.length, all.length]), style: t.sec()),
                Icon(Icons.chevron_right_rounded, color: t.ink2),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (i, f) in row.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: LayoutBuilder(
                        builder: (_, box) => FindArt(f.id, size: box.maxWidth, found: s.found.containsKey(f.id)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A fish meal went in and the plan only said "fish": which one? One tap, or wave it away.
class FishAsk extends StatelessWidget {
  const FishAsk({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = store, m = s.fishMeal;
    if (m == null) return const SizedBox.shrink();
    final first = findsInPlan(s.chosen(m)).ask ?? const [];
    final all = [
      for (final id in first) findById(id),
      ...findSet(fish: true).where((f) => !first.contains(f.id)),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
              child: Row(
                children: [
                  Expanded(child: Text(tr('Which fish was it?'), style: t.body())),
                  IconButton(
                    onPressed: () => s.nameFish(null),
                    tooltip: tr('Not now'),
                    icon: Icon(Icons.close_rounded, size: 20, color: t.ink2),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 66 + MediaQuery.textScalerOf(context).scale(22),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final f in all)
                    Press(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Daur.rInner),
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          s.nameFish(f.id);
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 78),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Column(
                              children: [
                                FindArt(f.id, size: 60),
                                Text(f.label, style: t.sec(t.ink).copyWith(fontWeight: FontWeight.w600)),
                              ],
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
      ),
    );
  }
}

/// Dau on the edge of the green card with one thing he remembers. While the greeting is up he's
/// standing on that instead, so he hops down here once it's gone.
class DauLine extends StatelessWidget {
  const DauLine({super.key, required this.store});
  final Store store;
  static const _size = 64.0;

  @override
  Widget build(BuildContext context) {
    final line = dauSays(store);
    if (line == null) return const SizedBox(height: 12);
    final t = Daur.of(context);
    return ValueListenableBuilder(
      valueListenable: DayOpening.showing,
      builder: (context, greeting, _) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 18, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12, top: 6),
                child: Text(line, style: t.body(weight: FontWeight.w500)),
              ),
            ),
            const SizedBox(width: 12),
            SpringValue(
              value: greeting ? 0 : 1,
              spring: Springs.bouncy,
              builder: (_, v) => Transform.translate(
                offset: const Offset(0, _size * (1 - Dau.feet)),
                child: Transform.scale(
                  scale: v.clamp(0, 1.2),
                  alignment: const Alignment(0, Dau.feet * 2 - 1),
                  child: greeting
                      ? const SizedBox.square(dimension: _size)
                      : const Dau(mood: DauMood.waiting, size: _size, facesLeft: true),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Dau found pabda": drops in from the top over whatever is open, and leaves by itself. A tap opens
/// the collection.
class FindBanner extends StatefulWidget {
  const FindBanner({super.key, required this.store, required this.ids, required this.onOpen, required this.onGone});
  final Store store;
  final List<String> ids;
  final VoidCallback onOpen, onGone;

  static OverlayEntry? _entry;
  static bool get showing => _entry != null;

  static void show(BuildContext context, Store s, List<String> ids) {
    _entry?.remove();
    HapticFeedback.mediumImpact();
    late final OverlayEntry e;
    void gone() {
      if (_entry != e) return;
      _entry = null;
      e.remove();
    }

    e = _entry = OverlayEntry(
      builder: (_) => FindBanner(
        store: s,
        ids: ids,
        onGone: gone,
        onOpen: () {
          gone();
          if (context.mounted) openCollection(context, s);
        },
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(e);
  }

  static void hide() {
    _entry?.remove();
    _entry = null;
  }

  @override
  State<FindBanner> createState() => _FindBannerState();
}

class _FindBannerState extends State<FindBanner> {
  bool _in = true;
  Timer? _leave, _gone;

  @override
  void initState() {
    super.initState();
    _leave = Timer(const Duration(milliseconds: 3800), _out);
  }

  void _out() {
    _leave?.cancel();
    if (!mounted || !_in) return;
    setState(() => _in = false);
    _gone = Timer(const Duration(milliseconds: 420), widget.onGone);
  }

  @override
  void dispose() {
    _leave?.cancel();
    _gone?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), s = widget.store;
    final f = [for (final id in widget.ids) findById(id)];
    final fish = f.first.fish;
    final names = f.length == 1
        ? f.first.label
        : f.length == 2
        ? tr('{0} and {1}', [f[0].label, f[1].label.toLowerCase()])
        : tr('{0} and {1} more', [f.first.label, f.length - 1]);
    return Positioned(
      left: 12,
      right: 12,
      top: MediaQuery.paddingOf(context).top + 8,
      child: SpringValue(
        value: _in ? 1 : 0,
        spring: const SpringDescription(mass: 1, stiffness: 260, damping: 24),
        builder: (context, v) => Opacity(
          opacity: v.clamp(0, 1),
          child: Transform.translate(offset: Offset(0, -110 * (1 - v)), child: _card(t, s, f, names, fish)),
        ),
      ),
    );
  }

  Widget _card(Daur t, Store s, List<Find> f, String names, bool fish) => GestureDetector(
    onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) < 0 ? _out() : null,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Daur.rCard),
        boxShadow: const [BoxShadow(color: Color(0x2916211B), blurRadius: 32, offset: Offset(0, 12))],
      ),
      child: Panel(
        onTap: widget.onOpen,
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              SpringValue(
                value: 1,
                spring: Springs.bouncy,
                delay: const Duration(milliseconds: 260),
                builder: (_, v) => Transform.scale(
                  scale: v.clamp(0, 1.3),
                  child: FindArt(f.first.id, size: 64),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(names, style: t.head()),
                    const SizedBox(height: 2),
                    Text(
                      tr('New in Dau\'s collection · {0} of {1} {2}', [s.foundIn(fish: fish), findSet(fish: fish).length, fish ? tr('fish') : tr('fruits')]),
                      style: t.sec(),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: t.ink2),
            ],
          ),
        ),
      ),
    ),
  );
}
