import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart';

import 'l10n.dart';
import 'dau.dart';
import 'motion.dart';
import 'theme.dart';
import 'visuals.dart';

// The calm look's parts: cards you can press, rings and bars that run to their value on a spring,
// a week strip, and tabs that fade through. Every one jumps to its end with reduced motion.

/// Gives a little under the finger and springs back: every card and round button.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    this.scale = .97,
    this.enabled = true,
  });
  final Widget child;
  final double scale; // at full press
  final bool enabled;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this, value: 0);

  void _to(double v) {
    if (!widget.enabled || reduceMotion(context)) return;
    _c.springTo(v, spring: Springs.snappy);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _to(1),
    onPointerUp: (_) => _to(0),
    onPointerCancel: (_) => _to(0),
    child: AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: 1 - (1 - widget.scale) * _c.value,
        child: child,
      ),
    ),
  );
}

/// The white card everything sits on. With [onTap] it presses; [tint] colours it (the next meal).
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(16),
    this.tint,
    this.radius = Daur.rCard,
    this.semantics,
  });
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final EdgeInsets padding;
  final Color? tint;
  final double radius;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final shape = BorderRadius.circular(radius);
    final card = AnimatedContainer(
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: tint ?? t.card,
        borderRadius: shape,
        boxShadow: t.lift,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
    final body = semantics == null
        ? card
        : Semantics(label: semantics, button: onTap != null, child: card);
    return onTap == null ? body : Press(child: body);
  }
}

/// A section's name, with an optional quiet summary or link on the right.
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.side, this.onTap});
  final String title;
  final String? side;
  final VoidCallback? onTap; // makes [side] a link

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(title, style: t.head())),
          ),
          if (side != null)
            onTap == null
                ? Text(side!, style: t.sec())
                : InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
                      child: Row(
                        children: [
                          Text(
                            side!,
                            style: t
                                .sec(t.accent)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: t.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
        ],
      ),
    );
  }
}

/// Runs a number from 0 to [value] on a spring when it first shows, and on to each new value after
/// that, carrying its speed. The base of every ring and bar.
class SpringValue extends StatefulWidget {
  const SpringValue({
    super.key,
    required this.value,
    required this.builder,
    this.spring = Springs.runner,
    this.delay = Duration.zero,
  });
  final double value;
  final Widget Function(BuildContext context, double v) builder;
  final SpringDescription spring;
  final Duration delay; // before the first run
  @override
  State<SpringValue> createState() => _SpringValueState();
}

class _SpringValueState extends State<SpringValue>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this, value: 0);
  bool _started = false;

  void _run() {
    if (!mounted) return;
    if (reduceMotion(context)) {
      _c.value = widget.value;
    } else {
      _c.animateWith(
        SpringSimulation(widget.spring, _c.value, widget.value, _c.velocity),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    widget.delay == Duration.zero || reduceMotion(context)
        ? _run()
        : Future.delayed(widget.delay, _run);
  }

  @override
  void didUpdateWidget(SpringValue old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _run();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => widget.builder(context, _c.value),
  );
}

/// A ring to a target with anything in the middle. [gap] leaves the bottom open (a gauge); past the
/// target the extra runs round again in clay when [over] is set.
class Ring extends StatelessWidget {
  const Ring({
    super.key,
    required this.frac,
    required this.size,
    this.stroke = 14,
    this.gap = false,
    this.over = false,
    this.child,
  });
  final double frac, size, stroke;
  final bool gap, over;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return SizedBox.square(
      dimension: size,
      child: SpringValue(
        value: frac.clamp(0, 2).toDouble(),
        delay: const Duration(milliseconds: 120),
        builder: (context, v) => CustomPaint(
          painter: RingPainter(v, t, stroke: stroke, gap: gap, over: over),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class RingPainter extends CustomPainter {
  RingPainter(
    this.frac,
    this.t, {
    this.stroke = 14,
    this.gap = false,
    this.over = false,
    this.color,
  });
  final double frac, stroke;
  final bool gap, over;
  final Daur t;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - stroke) / 2,
    );
    final sweep = gap ? math.pi * 1.5 : math.pi * 2;
    final from = gap ? math.pi * .75 : -math.pi / 2;
    Paint line(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = c;
    canvas.drawArc(rect, from, sweep, false, line(t.faint));
    final f = frac.clamp(0.0, 1.0);
    if (f > .004)
      canvas.drawArc(rect, from, sweep * f, false, line(color ?? t.accent));
    final extra = (frac - 1).clamp(0.0, 1.0);
    if (over && extra > .004)
      canvas.drawArc(rect, from, sweep * extra, false, line(t.alert));
  }

  @override
  bool shouldRepaint(RingPainter o) =>
      o.frac != frac ||
      o.t != t ||
      o.stroke != stroke ||
      o.over != over ||
      o.color != color;
}

/// A bar to a target.
class Meter extends StatelessWidget {
  const Meter({
    super.key,
    required this.frac,
    this.height = 8,
    this.color,
    this.delay = Duration.zero,
  });
  final double frac, height;
  final Color? color;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return SizedBox(
      height: height,
      child: SpringValue(
        value: frac.clamp(0, 1).toDouble(),
        delay: delay,
        builder: (context, v) => CustomPaint(
          painter: _MeterPainter(
            v.clamp(0, 1).toDouble(),
            t.faint,
            color ?? t.accent,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.v, this.back, this.front);
  final double v;
  final Color back, front;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, r),
      Paint()..color = back,
    );
    if (v <= .001) return;
    final w = math.max(
      size.height,
      size.width * v,
    ); // never thinner than its own round ends
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, size.height), r),
      Paint()..color = front,
    );
  }

  @override
  bool shouldRepaint(_MeterPainter o) =>
      o.v != v || o.back != back || o.front != front;
}

/// [n] steps in a row, [done] of them filled: meals of the day, sets of a session, onboarding pages.
class StepBar extends StatelessWidget {
  const StepBar({
    super.key,
    required this.n,
    required this.done,
    this.height = 8,
  });
  final int n, done;
  final double height;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < n; i++) ...[
        if (i > 0) SizedBox(width: n > 12 ? 2 : 4),
        Expanded(
          child: Meter(frac: i < done ? 1 : 0, height: height),
        ),
      ],
    ],
  );
}

/// The one round button on a card: green when it is the thing to do next, tinted otherwise.
class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.size = 44,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Press(
      scale: .88,
      enabled: onTap != null,
      child: IconButton(
        onPressed: onTap,
        tooltip: label,
        icon: Icon(icon, size: size * .5),
        style: IconButton.styleFrom(
          backgroundColor: primary ? t.accent : t.accentSoft,
          foregroundColor: primary ? t.onAccent : t.accent,
          disabledBackgroundColor: t.faint,
          disabledForegroundColor: t.ink2,
          fixedSize: Size.square(size),
          minimumSize: Size.square(size),
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

/// One day on a [WeekStrip]: its letter and date, how full it was (0..1), and whether it's today,
/// still to come, or saved by a freeze.
typedef StripDay = ({
  String letter,
  int date,
  double frac,
  bool today,
  bool off,
  bool frozen,
});

/// The week at a glance: a small ring per day, today on a white chip.
class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key, required this.days, this.onTap, this.label});
  final List<StripDay> days;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: Press(
        scale: .98,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Row(
            children: [
              for (final (i, d) in days.indexed)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(0, 8, 0, 7),
                    decoration: d.today
                        ? BoxDecoration(
                            color: t.card,
                            borderRadius: BorderRadius.circular(Daur.rInner),
                            boxShadow: t.lift,
                          )
                        : null,
                    child: Column(
                      children: [
                        Text(
                          d.letter,
                          style: t
                              .meta(d.today ? t.ink : t.ink2)
                              .copyWith(
                                fontSize: 12,
                                fontWeight: d.today ? FontWeight.w700 : null,
                              ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox.square(
                          dimension: 34,
                          child: SpringValue(
                            value: d.off ? 0 : d.frac,
                            delay: Duration(milliseconds: 60 * i),
                            builder: (context, v) => CustomPaint(
                              painter: RingPainter(v, t, stroke: 3.5),
                              child: Center(
                                child: d.frozen
                                    ? Icon(
                                        Icons.ac_unit_rounded,
                                        size: 15,
                                        color: t.ink2,
                                      )
                                    : Text(
                                        '${d.date}',
                                        style: t.x(
                                          13,
                                          weight: d.today
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: d.off ? t.outline : t.ink,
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
            ],
          ),
        ),
      ),
    );
  }
}

/// Tabs that keep their state and fade through: the new one rises a little as it comes in.
class FadeTabs extends StatefulWidget {
  const FadeTabs({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;
  @override
  State<FadeTabs> createState() => _FadeTabsState();
}

class _FadeTabsState extends State<FadeTabs>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1,
  );
  late final _in = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(FadeTabs old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !reduceMotion(context))
      _c.forward(from: 0);
  }

  @override
  void dispose() {
    _in.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _in,
    child: AnimatedBuilder(
      animation: _in,
      child: IndexedStack(index: widget.index, children: widget.children),
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 14 * (1 - _in.value)),
        child: child,
      ),
    ),
  );
}

/// Rows that belong together on one white card, a hairline between them.
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children, this.indent = 68});
  final List<Widget> children;
  final double indent; // where the hairline starts: past the icon disc

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, indent: indent),
          c,
        ],
      ],
    ),
  );
}

/// One row of a [RowGroup]: an icon disc (or [leading]), a name, a quiet line under it, and on the
/// right a [value], a [trailing] control, or a chevron when it opens something.
class RowLine extends StatelessWidget {
  const RowLine({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.sub,
    this.value,
    this.trailing,
    this.onTap,
    this.color,
    this.fill,
  });
  final IconData? icon;
  final Widget? leading, trailing;
  final String title;
  final String? sub, value;
  final VoidCallback? onTap;
  final Color? color, fill; // the disc's icon and background

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final lead =
        leading ??
        (icon == null
            ? null
            : IconDisc(icon!, size: 40, color: color, fill: fill));
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          child: Row(
            children: [
              if (lead != null) ...[lead, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: t.body()),
                    if (sub != null) Text(sub!, style: t.meta()),
                  ],
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 10),
                RowEnd(child: Text(value!, style: t.x(16))),
              ],
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (onTap != null && trailing == null)
                Icon(Icons.chevron_right_rounded, size: 22, color: t.ink2),
            ],
          ),
        ),
      ),
    );
  }
}

/// The figure at the end of a row. With large text it shrinks to its [share] of the screen rather
/// than push the row off it.
class RowEnd extends StatelessWidget {
  const RowEnd({super.key, required this.child, this.share = .34});
  final Widget child;
  final double share;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * share,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: child,
    ),
  );
}

/// What a feature is, before there is anything in it: a big disc, one line, what you get as icon
/// rows, then the way in ([actions]). The signed-out and empty state of every shared screen.
class Intro extends StatelessWidget {
  const Intro({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.points = const [],
    this.actions = const [],
  });
  final IconData icon;
  final String title;
  final String? sub;
  final List<(IconData, String)> points;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          IconDisc(icon, size: 72),
          const SizedBox(height: 16),
          Text(title, style: t.x(22), textAlign: TextAlign.center),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub!, style: t.sec(), textAlign: TextAlign.center),
          ],
          if (points.isNotEmpty) const SizedBox(height: 14),
          for (final (icon, text) in points) Tip(icon, text),
          if (actions.isNotEmpty) const SizedBox(height: 16),
          for (final (i, a) in actions.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            a,
          ],
        ],
      ),
    );
  }
}

/// Something from the internet didn't load: say so plainly, what it means for their own day, and the
/// way to try again. [small] is for a card among others, without the bird.
class Trouble extends StatelessWidget {
  const Trouble({super.key, required this.what, required this.onRetry, this.small = false});
  final String what; // "the board", "the notes"
  final VoidCallback onRetry;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final again = FilledButton(
      onPressed: onRetry,
      style: FilledButton.styleFrom(
        backgroundColor: t.accentSoft,
        foregroundColor: t.accent,
        minimumSize: const Size(0, 44),
        shape: const StadiumBorder(),
      ),
      child: Text(tr('Try again'), style: TextStyle(fontWeight: FontWeight.w700)),
    );
    if (small) {
      return Panel(
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        child: Row(
          children: [
            Expanded(child: Text(tr('Couldn\'t get {0}', [what]), style: t.sec(t.ink))),
            const SizedBox(width: 8),
            again,
          ],
        ),
      );
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            const Dau(mood: DauMood.waiting, size: 104),
            const SizedBox(height: 8),
            Text(tr('Couldn\'t get {0}', [what]), style: t.x(22), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              tr('Usually it\'s the internet. Your own day is safe on this phone.'),
              style: t.sec(),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            again,
          ],
        ),
      ),
    );
  }
}

/// A number with its name under it, for a row of two to four across a card.
class Figure extends StatelessWidget {
  const Figure(this.value, this.label, {super.key, this.color, this.size = 22});
  final String value, label;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: t.x(size, color: color)),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(label, style: t.meta(), maxLines: 1),
        ),
      ],
    );
  }
}

/// A person or group by their first letter, in a tinted circle; [ring] draws their day round it.
class Avatar extends StatelessWidget {
  const Avatar(
    this.name, {
    super.key,
    this.size = 44,
    this.ring,
    this.me = false,
  });
  final String name;
  final double size;
  final double? ring; // 0..1
  final bool me; // solid green

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final n = name.trim();
    final inner = ring == null ? size : size - 10;
    final disc = Container(
      width: inner,
      height: inner,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: me ? t.accent : t.accentSoft,
        shape: BoxShape.circle,
      ),
      child: Text(
        n.isEmpty ? '?' : String.fromCharCode(n.runes.first).toUpperCase(),
        style: t.x(inner * .42, color: me ? t.onAccent : t.accent),
      ),
    );
    return ExcludeSemantics(
      child: ring == null
          ? disc
          : Ring(frac: ring!, size: size, stroke: 3, child: disc),
    );
  }
}
