import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'dau.dart';
import 'day.dart';
import 'motion.dart';
import 'splash.dart' show SplashIntro;
import 'store.dart';
import 'theme.dart';

/// How the app opens: a line on how the day stands, then the day itself slides up over it. A tap or
/// a drag brings it up at once. It's the real page all along, only lower, so nothing waits for it.
class DayOpening extends StatefulWidget {
  const DayOpening({
    super.key,
    required this.store,
    required this.child,
    this.steps,
    this.now,
  });
  final Store store;
  final Widget child;
  final int? steps;
  final DateTime Function()? now; // tests

  /// The greeting is up, with Dau on it: Today keeps its own Dau back until it has gone.
  static final showing = ValueNotifier(false);

  @override
  State<DayOpening> createState() => DayOpeningState();
}

class DayOpeningState extends State<DayOpening>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this); // 0 low, 1 up
  static final _night = buildTheme(Brightness.dark);
  static const _low = .54; // how far down the page waits, of the height
  static const _rise = SpringDescription(mass: 1, stiffness: 150, damping: 23);

  Timer? _hold;
  bool _open = true, _checked = false;

  @override
  void initState() {
    super.initState();
    // up is up: don't hold the page through the last hair of the spring
    _c.addListener(() {
      if (_c.value > .995) skip();
    });
    SplashIntro.done.addListener(_wait);
    _wait();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checked) return;
    _checked = true;
    if (_unwanted) _open = false;
    DayOpening.showing.value = _open;
  }

  /// Less motion asked for, or a screen reader that would lose its place.
  bool get _unwanted =>
      reduceMotion(context) || MediaQuery.accessibleNavigationOf(context);

  /// Long enough to read, counted from when the splash has cleared.
  void _wait() {
    _hold?.cancel();
    if (_open && SplashIntro.done.value) {
      _hold = Timer(const Duration(milliseconds: 1500), _up);
    }
  }

  void _up([double velocity = 0]) {
    _hold?.cancel();
    if (!_open || !mounted) return;
    _c.animateWith(SpringSimulation(_rise, _c.value, 1, velocity));
  }

  bool get greeting => _open;

  /// Straight to the page: opened for something else (a notification, a widget).
  void skip() {
    _hold?.cancel();
    if (!_open || !mounted) return;
    setState(() => _open = false);
    DayOpening.showing.value = false;
  }

  /// Greets again, after hours away.
  void greet() {
    if (_open || _unwanted) return;
    _c.value = 0;
    setState(() => _open = true);
    DayOpening.showing.value = true;
    _wait();
  }

  @override
  void dispose() {
    SplashIntro.done.removeListener(_wait);
    _hold?.cancel();
    if (_open) Future.microtask(() => DayOpening.showing.value = false);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final h = box.maxHeight, low = h * _low;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (_open)
            AnnotatedRegion(
              key: const ValueKey('greeting'),
              value: SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
              child: _back(context, low),
            ),
          KeyedSubtree(
            key: const ValueKey('page'),
            // the same widgets either way, so the page keeps its state
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, page) {
                final down = _open ? (1 - _c.value).clamp(0.0, 1.0) : 0.0;
                return Transform.translate(
                  offset: Offset(0, low * down),
                  child: ClipRRect(
                    clipBehavior: _open ? Clip.antiAlias : Clip.none,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(
                        Daur.rSheet * (down * 4).clamp(0.0, 1.0),
                      ),
                    ),
                    child: page,
                  ),
                );
              },
              child: AbsorbPointer(absorbing: _open, child: widget.child),
            ),
          ),
          if (_open)
            GestureDetector(
              key: const ValueKey('touch'),
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _up,
              onVerticalDragStart: (_) {
                _hold?.cancel();
                _c.stop();
              },
              onVerticalDragUpdate: (d) =>
                  _c.value = (_c.value - d.delta.dy / low).clamp(0.0, 1.0),
              onVerticalDragEnd: (d) =>
                  _up((-d.velocity.pixelsPerSecond.dy / low).clamp(0.0, 8.0)),
              onVerticalDragCancel: _up,
            ),
        ],
      );
    },
  );

  Widget _back(BuildContext context, double low) {
    // a night page behind the day; at night, a green one, so the day still stands out on it
    final color = Daur.of(context).isDark
        ? Daur.dark.accentSoft
        : Daur.dark.ground;
    const t = Daur.dark;
    final now = widget.now?.call() ?? DateTime.now();
    final day = dayPlan(widget.store, now, steps: widget.steps);
    final step = nowStep(day, now), left = stepsLeft(day, now);
    final started = day.any((x) => x.state == DayState.done);
    final hello = now.hour >= 4 && now.hour < 12
        ? tr('Good morning,')
        : now.hour >= 12 && now.hour < 17
        ? tr('Good afternoon,')
        : tr('Good evening,');
    final big = t.x(34, weight: FontWeight.w800).copyWith(height: 1.15);
    return Material(
      color: color,
      child: Theme(
        data: _night,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) {
              final v = _c.value.clamp(0.0, 1.0);
              return Opacity(
                opacity: (1 - v * 1.8).clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -40 * v),
                  child: child,
                ),
              );
            },
            child: Stack(
              children: [
                Positioned(
                  left: 24,
                  right: 24,
                  top: MediaQuery.paddingOf(context).top + 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(hello, style: big),
                      Text.rich(
                        TextSpan(
                          style: big.copyWith(color: t.ink2),
                          children: step == null
                              ? [
                                  TextSpan(
                                    text: tr('day {0} is done.', [widget.store.lap]),
                                    style: TextStyle(color: t.accent),
                                  ),
                                ]
                              : [
                                  TextSpan(
                                    text:
                                        '$left ${left == 1 ? tr('thing') : tr('things')}',
                                    style: TextStyle(color: t.accent),
                                  ),
                                  TextSpan(
                                    text: started
                                        ? tr(' left today.')
                                        : tr(' to do today.'),
                                  ),
                                ],
                        ),
                      ),
                      if (step != null) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Icon(step.icon, size: 20, color: t.ink2),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '${!started
                                    ? tr('First')
                                    : step.state == DayState.later
                                    ? tr('Next')
                                    : tr('Now')}: ${step.title}${step.state == DayState.later ? ' · ${step.time}' : ''}',
                                style: t.body(color: t.ink2),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                // standing on the edge of the day, looking at the words; a finished day has its
                // own bird on the card
                if (step != null)
                  Positioned(
                    right: 28,
                    top: low - 112 * Dau.feet,
                    child: const Dau(
                      mood: DauMood.waiting,
                      size: 112,
                      facesLeft: true,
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
