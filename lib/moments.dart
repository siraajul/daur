import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'dau.dart';
import 'motion.dart';
import 'theme.dart';
import 'today.dart' show Cta;
import 'ui.dart';

/// The big moments: a finished step thrown off the pile, a result bursting out of the middle, a
/// face that follows your thumb. All of it is drawn here, no animation files. With "remove
/// animations" on, everything shows its last frame.

/// How a card left: with a tick, let go for today, or taken back.
enum CardExit { done, skipped, back }

/// Shows one card at a time. When [id] changes, the old card is stamped and thrown off to the side
/// while the next one comes forward from under it.
class CardThrow extends StatefulWidget {
  const CardThrow({
    super.key,
    required this.id,
    required this.exit,
    required this.child,
  });
  final String id;
  final CardExit Function(String oldId) exit; // asked once, as the card leaves
  final Widget child;

  @override
  State<CardThrow> createState() => _CardThrowState();
}

class _CardThrowState extends State<CardThrow>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
    value: 1,
  );
  Widget? _gone;
  CardExit _how = CardExit.back;
  bool _still = false; // no motion wanted: the card just swaps

  @override
  void didUpdateWidget(CardThrow old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    _still = reduceMotion(context);
    if (!_still) {
      _how = widget.exit(old.id);
      _gone = old.child;
    }
    _c.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _gone = null);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, next) {
          final v = _c.value;
          final stamp = const Interval(0, .16).transform(v);
          final fly = const Interval(
            .2,
            .86,
            curve: Curves.easeInCubic,
          ).transform(v);
          final rise = const Interval(
            .3,
            1,
            curve: Curves.easeOutBack,
          ).transform(v);
          final side = _how == CardExit.done ? 1.0 : -1.0;
          final gone = _gone;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedSize(
                duration: Duration(
                  milliseconds: reduceMotion(context) ? 0 : 800,
                ),
                // what's below waits until the card has cleared it
                curve: const Interval(.5, 1, curve: Curves.easeOutCubic),
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                child: Transform.scale(
                  scale: _still ? 1 : .93 + .07 * rise,
                  // a double tap on the old card's button must not press the new card's
                  child: AbsorbPointer(
                    absorbing: _c.isAnimating,
                    child: KeyedSubtree(key: ValueKey(widget.id), child: next!),
                  ),
                ),
              ),
              if (gone != null && fly < 1)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: _how == CardExit.back ? 1 - stamp : 1,
                        child: Transform.translate(
                          offset: Offset(
                            side * fly * (box.maxWidth * 1.35),
                            -24 * fly,
                          ),
                          child: Transform.rotate(
                            angle: side * .2 * fly,
                            child: Stack(
                              children: [
                                gone,
                                if (_how == CardExit.done)
                                  Positioned.fill(
                                    child: Opacity(
                                      opacity: stamp,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: t.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            Daur.rCard,
                                          ),
                                        ),
                                        child: Center(
                                          child: Transform.scale(
                                            scale:
                                                1.5 -
                                                .5 *
                                                    Curves.easeOutBack
                                                        .transform(stamp),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.check_rounded,
                                                  size: 34,
                                                  color: t.accent,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  tr('Done'),
                                                  style: t.x(
                                                    28,
                                                    weight: FontWeight.w800,
                                                    color: t.accent,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The day's or the session's numbers burst out from behind [center] and settle around it, one
/// after another. Large text gets them in rows below instead, where they have room.
class PopOut extends StatefulWidget {
  const PopOut({super.key, required this.center, required this.items});
  final Widget center;
  final List<(IconData, String)> items; // six at most

  @override
  State<PopOut> createState() => _PopOutState();
}

class _PopOutState extends State<PopOut> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  bool _started = false;

  // where each one lands around the middle (−1…1) and how far it leans, in turns of a radian
  static const _spots = [
    (-1.0, -.72, -.07),
    (1.0, -.8, .06),
    (1.0, .12, -.05),
    (-1.0, .06, .05),
    (-.72, .92, -.04),
    (.76, .94, .05),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// A spring let go at 0: past 1, back, still. [delay] and the clock are 0…1 of the whole.
  double _spring(double delay) {
    if (_c.value >= 1) return 1;
    final x = _c.value - delay;
    return x <= 0 ? 0 : 1 - math.exp(-9 * x) * math.cos(16 * x);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    Widget pill((IconData, String) x) => Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        color: t.accentSoft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(x.$1, size: 17, color: t.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              x.$2,
              style: t.sec(t.ink).copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    final roomy = MediaQuery.textScalerOf(context).scale(10) > 12;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final mid = Transform.scale(
          scale: .5 + .5 * _spring(0),
          child: widget.center,
        );
        if (roomy) {
          return Column(
            children: [
              mid,
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final (i, x) in widget.items.indexed)
                    Transform.scale(
                      scale: _spring(.08 + i * .05),
                      child: pill(x),
                    ),
                ],
              ),
            ],
          );
        }
        return SizedBox(
          // nothing under the middle, nothing to leave room for
          height: widget.items.length > 4 ? 216 : 184,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              for (final (i, x) in widget.items.take(_spots.length).indexed)
                () {
                  // a fifth on its own goes under the middle
                  final (dx, dy, lean) = i == 4 && widget.items.length == 5
                      ? (0.0, 1.0, -.03)
                      : _spots[i];
                  final f = _spring(.08 + i * .05);
                  return Align(
                    alignment: Alignment(dx * f, dy * f),
                    child: Transform.rotate(
                      angle: lean * f,
                      child: Transform.scale(
                        scale: f.clamp(0, 1.2),
                        child: pill(x),
                      ),
                    ),
                  );
                }(),
              mid,
            ],
          ),
        );
      },
    );
  }
}

/// How long you slept: drag, and Dau goes from worn out to rested. Null when closed without saving.
Future<int?> askSleep(BuildContext context, {int? initial}) =>
    showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Daur.of(context).ground,
      builder: (_) => _SleepSheet(initial: initial ?? 7 * 60),
    );

class _SleepSheet extends StatefulWidget {
  const _SleepSheet({required this.initial});
  final int initial;
  @override
  State<_SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends State<_SleepSheet> {
  static const _min = 3 * 60, _max = 12 * 60, _step = 15;
  late int _m = widget.initial.clamp(_min, _max);

  (DauMood, String) get _feel => _m < 6 * 60
      ? (DauMood.tired, tr('Short night'))
      : _m < 7 * 60
      ? (DauMood.waiting, tr('Nearly there'))
      : _m <= 9 * 60
      ? (DauMood.cheer, tr('Well rested'))
      : (DauMood.waiting, tr('A long one'));

  String get _text => tr('{0} h {1}', [_m ~/ 60, (_m % 60).toString().padLeft(2, '0')]);

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final (mood, word) = _feel;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tr('How long did you sleep?'), style: t.title()),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: Duration(milliseconds: reduceMotion(context) ? 0 : 320),
            transitionBuilder: (child, a) => ScaleTransition(
              scale: Tween(
                begin: .7,
                end: 1.0,
              ).chain(CurveTween(curve: Curves.easeOutBack)).animate(a),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: a,
                  curve: const Interval(0, .6),
                ),
                child: child,
              ),
            ),
            child: Dau(key: ValueKey(mood), mood: mood, size: 132),
          ),
          const SizedBox(height: 4),
          Text(word, style: t.body(color: t.ink2)),
          const SizedBox(height: 4),
          Odometer(
            text: _text,
            style: t.x(52, weight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 22,
              activeTrackColor: t.accent,
              inactiveTrackColor: t.faint,
              thumbColor: t.ink,
              overlayColor: t.accent.withValues(alpha: .14),
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 19,
                elevation: 3,
              ),
              activeTickMarkColor: Colors.transparent,
              inactiveTickMarkColor: Colors.transparent,
            ),
            child: Slider(
              value: _m.toDouble(),
              min: _min.toDouble(),
              max: _max.toDouble(),
              divisions: (_max - _min) ~/ _step,
              semanticFormatterCallback: (v) =>
                  tr('{0} hours {1} minutes', [v ~/ 60, (v % 60).round()]),
              onChanged: (v) {
                if (v.round() == _m) return;
                HapticFeedback.selectionClick();
                setState(() => _m = v.round());
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(tr('3 h'), style: t.meta()),
                Text(tr('12 h'), style: t.meta()),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Cta(label: tr('Save'), onTap: () => Navigator.pop(context, _m)),
        ],
      ),
    );
  }
}

/// A big number between − and +. The digits roll the way it went, and the side you pressed lights
/// up for a moment. Tap the number to type it.
class RollDial extends StatefulWidget {
  const RollDial({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    required this.onMinus,
    required this.onPlus,
  });
  final String label, value;
  final VoidCallback onTap, onMinus, onPlus;

  @override
  State<RollDial> createState() => _RollDialState();
}

class _RollDialState extends State<RollDial>
    with SingleTickerProviderStateMixin {
  late final _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );
  bool _up = true;

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  void _press(bool up) {
    HapticFeedback.selectionClick();
    _up = up;
    if (!reduceMotion(context)) _glow.forward(from: 0);
    up ? widget.onPlus() : widget.onMinus();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return AnimatedBuilder(
      animation: _glow,
      builder: (context, child) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Daur.rCard),
          gradient: LinearGradient(
            begin: _up ? Alignment.centerRight : Alignment.centerLeft,
            end: Alignment.center,
            colors: [
              t.accent.withValues(alpha: .26 * (1 - _glow.value)),
              t.accent.withValues(alpha: 0),
            ],
          ),
        ),
        child: child,
      ),
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            RoundAction(
              icon: Icons.remove_rounded,
              label: tr('Less, {0}', [widget.label]),
              size: 56,
              onTap: () => _press(false),
            ),
            Expanded(
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(Daur.rInner),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Odometer(
                        text: widget.value,
                        style: t.x(48, weight: FontWeight.w800),
                      ),
                    ),
                    Text(widget.label, style: t.sec()),
                  ],
                ),
              ),
            ),
            RoundAction(
              icon: Icons.add_rounded,
              label: tr('More, {0}', [widget.label]),
              size: 56,
              onTap: () => _press(true),
            ),
          ],
        ),
      ),
    );
  }
}
