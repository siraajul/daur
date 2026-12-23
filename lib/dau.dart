import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Dau the doel, the magpie-robin that is Bangladesh's national bird: dark hood, pale belly, one
/// white bar on the wing, and a long tail that says how it feels. The mood is in the posture (tail,
/// beak, eyelid, stance), never in a smile. Decoration on top of the plain UI, never a control:
/// success moments, empty screens, Ma's page.
/// Drawn from the side in a 200 × 200 box, scaled to [size]; its feet stand on [feet].
enum DauMood { cheer, waiting, tired, sprint }

class Dau extends StatefulWidget {
  const Dau({
    super.key,
    required this.mood,
    this.size = 120,
    this.label,
    this.facesLeft = false,
  });
  final DauMood mood;
  final double size;
  final String? label; // for screen readers; null = decoration, skipped

  /// Turns it round: on the right of some words it looks at them, not off the screen.
  final bool facesLeft;

  /// How far down its box the feet stand, so a screen can stand it on an edge.
  static const feet = .935;

  @override
  State<Dau> createState() => _DauState();
}

class _DauState extends State<Dau> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // three loops, then still: a moment, not a screen that never rests (battery, and the phone's
    // screen reader waits for a still screen)
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.repeat(count: 3).whenComplete(() => _c.value = 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final art = SizedBox.square(
      dimension: widget.size,
      child: Transform.flip(
        flipX: widget.facesLeft,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) =>
              CustomPaint(painter: _DauPainter(widget.mood, _c.value, t)),
        ),
      ),
    );
    return widget.label == null
        ? ExcludeSemantics(child: art)
        : Semantics(label: widget.label, image: true, child: art);
  }
}

class _DauPainter extends CustomPainter {
  _DauPainter(this.mood, this.phase, this.t);
  final DauMood mood;
  final double phase; // 0–1, one loop; 0 is also the pose it rests in
  final Daur t;

  static const _beak = Color(0xFFF0A32F), _beakUnder = Color(0xFFCF7F16);
  static const _pupil = Color(0xFF0F1F17), _white = Color(0xFFFFFFFF);

  Color get _hood => t.accent;
  Color get _wing =>
      t.isDark ? const Color(0xFF2B8A60) : const Color(0xFF0F472D);
  Color get _belly =>
      t.isDark ? const Color(0xFFF1F7F3) : const Color(0xFFD9ECDF);

  // Three bodies, all facing right: upright, puffed up, stretched low.
  static final _upright = Path()
    ..moveTo(122, 34)
    ..cubicTo(145, 34, 159, 50, 158, 70)
    ..cubicTo(157, 84, 162, 96, 162, 112)
    ..cubicTo(162, 144, 138, 163, 109, 163)
    ..cubicTo(82, 163, 63, 149, 56, 128)
    ..cubicTo(54, 121, 56, 117, 62, 113)
    ..cubicTo(80, 103, 88, 88, 90, 68)
    ..cubicTo(92, 48, 104, 34, 122, 34)
    ..close();
  static final _uprightBelly = Path()
    ..moveTo(180, 98)
    ..cubicTo(150, 116, 126, 112, 114, 128)
    ..cubicTo(102, 146, 80, 144, 50, 134)
    ..lineTo(50, 180)
    ..lineTo(180, 180)
    ..close();
  static final _puffed = Path()
    ..moveTo(114, 60)
    ..cubicTo(140, 60, 154, 72, 158, 90)
    ..cubicTo(167, 100, 171, 112, 170, 126)
    ..cubicTo(168, 152, 144, 166, 114, 166)
    ..cubicTo(80, 166, 56, 151, 53, 126)
    ..cubicTo(52, 106, 66, 94, 76, 84)
    ..cubicTo(84, 68, 96, 60, 114, 60)
    ..close();
  static final _puffedBelly = Path()
    ..moveTo(186, 114)
    ..cubicTo(162, 128, 138, 122, 124, 138)
    ..cubicTo(112, 154, 84, 156, 48, 150)
    ..lineTo(48, 184)
    ..lineTo(186, 184)
    ..close();
  static final _low = Path()
    ..moveTo(138, 50)
    ..cubicTo(159, 50, 172, 64, 171, 82)
    ..cubicTo(170, 96, 165, 104, 159, 114)
    ..cubicTo(148, 134, 126, 145, 102, 143)
    ..cubicTo(80, 141, 62, 130, 54, 114)
    ..cubicTo(51, 107, 54, 103, 60, 102)
    ..cubicTo(84, 100, 100, 91, 110, 73)
    ..cubicTo(116, 59, 124, 50, 138, 50)
    ..close();
  static final _lowBelly = Path()
    ..moveTo(186, 88)
    ..cubicTo(156, 108, 136, 106, 122, 118)
    ..cubicTo(106, 131, 80, 128, 46, 114)
    ..lineTo(56, 160)
    ..lineTo(176, 160)
    ..close();

  Paint _fill(Color c) => Paint()..color = c;
  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Draws with (x, y) as the joint, turned by [deg].
  void _at(Canvas c, double x, double y, double deg, void Function() draw) {
    c.save();
    c.translate(x, y);
    c.rotate(deg * math.pi / 180);
    draw();
    c.restore();
  }

  /// The tail from its root: 0 is straight back, up is positive.
  void _tail(Canvas c, double x, double y, double up, [double long = 1]) => _at(
    c,
    x,
    y,
    up,
    () {
      c.scale(long, 1);
      c.drawPath(
        Path()
          ..moveTo(14, -11)
          ..lineTo(-52, -11)
          ..quadraticBezierTo(-60, -11, -59, -3)
          ..lineTo(-55, 7)
          ..quadraticBezierTo(-53, 11, -48, 11)
          ..lineTo(14, 11)
          ..close(),
        _fill(_wing),
      );
      c.drawLine(const Offset(-2, 6), const Offset(-44, 6), _stroke(_white, 5));
    },
  );

  /// The wing from the shoulder: 0 is folded, up lifts it off the back.
  void _wingAt(Canvas c, double x, double y, double up) => _at(c, x, y, up, () {
    c.drawPath(
      Path()
        ..moveTo(0, -2)
        ..cubicTo(17, -2, 27, 11, 23, 26)
        ..cubicTo(16, 45, -10, 53, -48, 50)
        ..cubicTo(-40, 26, -22, -2, 0, -2)
        ..close(),
      _fill(_wing),
    );
    c.drawPath(
      Path()
        ..moveTo(7, 13)
        ..cubicTo(3, 26, -9, 34, -28, 38),
      _stroke(_white, 8),
    );
  });

  /// A leg from the hip, [deg] forward of straight down, the foot flat unless [toe] turns it.
  void _leg(Canvas c, double x, double y, double deg, double len, double toe) =>
      _at(c, x, y, -deg, () {
        final p = _stroke(_beak, 6);
        c.drawLine(Offset.zero, Offset(0, len), p);
        _at(
          c,
          0,
          len,
          deg + toe,
          () => c.drawLine(const Offset(-8, 0), const Offset(13, 0), p),
        );
      });

  /// The beak goes on before the body, so the face covers its root.
  void _beakAt(Canvas c, double x, double y, double down, double open) {
    _at(c, x, y, down + open * .7, () {
      c.drawPath(
        Path()
          ..moveTo(-12, 0)
          ..lineTo(19, 1)
          ..quadraticBezierTo(8, 9, -12, 9)
          ..close(),
        _fill(_beakUnder),
      );
    });
    _at(c, x, y, down - open, () {
      c.drawPath(
        Path()
          ..moveTo(-12, -11)
          ..quadraticBezierTo(14, -11, 27, 2)
          ..quadraticBezierTo(10, 1, -12, 3)
          ..close(),
        _fill(_beak),
      );
    });
  }

  /// [lid] 0 is wide open, 1 is shut.
  void _eye(Canvas c, Offset at, Offset look, double lid) {
    if (lid > .85) {
      c.drawPath(
        Path()
          ..moveTo(at.dx - 10, at.dy + 2)
          ..quadraticBezierTo(at.dx, at.dy + 9, at.dx + 10, at.dy + 2),
        _stroke(_wing, 5),
      );
      return;
    }
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: at, radius: 11)));
    c.drawCircle(at, 10, _fill(_white));
    c.drawCircle(at + look, 6, _fill(_pupil));
    if (lid > 0) {
      final y = at.dy - 11 + 21 * lid;
      c.drawRect(
        Rect.fromLTRB(at.dx - 12, at.dy - 12, at.dx + 12, y),
        _fill(_hood),
      );
      c.drawLine(
        Offset(at.dx - 12, y),
        Offset(at.dx + 12, y),
        _stroke(_wing, 4),
      );
    }
    c.restore();
  }

  void _body(Canvas c, Path body, Path belly) {
    // in one layer, so the hood doesn't show as a hairline round the belly
    c.save();
    c.clipPath(body);
    c.saveLayer(body.getBounds(), Paint());
    c.drawPaint(_fill(_hood));
    c.drawPath(belly, _fill(_belly));
    c.restore();
    c.restore();
  }

  /// 0 → 1 → 0 between [from] and [to] of the loop.
  double _bump(double from, double to) => phase <= from || phase >= to
      ? 0
      : math.sin((phase - from) / (to - from) * math.pi);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    final wave = math.sin(phase * 2 * math.pi); // −1…1, once a loop
    switch (mood) {
      case DauMood.cheer:
        // two hops, singing: tail thrown up, wing lifting
        final hop = wave.abs();
        canvas.translate(0, -12 * hop);
        _tail(canvas, 66, 124, 64 + 14 * hop, 1.25);
        _leg(canvas, 102, 158, -4 - 14 * hop, 26, 14 * hop);
        _leg(canvas, 122, 158, 4 - 14 * hop, 26, 14 * hop);
        _at(canvas, 110, 160, -3 - 4 * hop, () {
          canvas.translate(-110, -160);
          _beakAt(canvas, 156, 68, -22, 12 + 8 * hop);
          _body(canvas, _upright, _uprightBelly);
          _wingAt(canvas, 101, 95, 6 + 26 * hop);
          _eye(canvas, const Offset(134, 62), const Offset(2, -3), 0);
        });
      case DauMood.waiting:
        // stands and waits: a glance back at you, a blink, a flick of the tail
        final glance = Curves.easeInOut.transform(
          ((_bump(.15, .75)) * 1.6).clamp(0, 1),
        );
        _tail(canvas, 64, 126, 10 + 16 * _bump(.55, .8));
        _leg(canvas, 104, 158, 0, 26, 0);
        _leg(canvas, 122, 158, 0, 26, 0);
        _beakAt(canvas, 156, 68, 2, 0);
        _body(canvas, _upright, _uprightBelly);
        _wingAt(canvas, 99, 92, 0);
        _eye(
          canvas,
          const Offset(134, 62),
          Offset(lerpDouble(3, -3, glance)!, 0),
          _bump(.84, .98),
        );
      case DauMood.tired:
        // feathers puffed up, tail on the floor, the eyelid losing
        final breath = (1 - math.cos(phase * 2 * math.pi)) / 2;
        _tail(canvas, 66, 142, -26);
        _leg(canvas, 104, 160, 0, 24, 0);
        _leg(canvas, 124, 160, 0, 24, 0);
        canvas.translate(110, 166);
        canvas.scale(1 + .015 * breath, 1 + .035 * breath);
        canvas.translate(-110, -166);
        _beakAt(canvas, 157, 98, 20, 0);
        _body(canvas, _puffed, _puffedBelly);
        _wingAt(canvas, 94, 112, -3);
        _eye(
          canvas,
          const Offset(132, 92),
          const Offset(2, 3),
          .52 + .48 * _bump(.35, .8),
        );
      case DauMood.sprint:
        // low and long, legs scissoring
        final lift = (math.cos(phase * 4 * math.pi) - 1).abs() / 2;
        canvas.translate(0, -5 * lift);
        final step = math.cos(phase * 2 * math.pi);
        _tail(canvas, 62, 110, -4 + 5 * lift);
        _leg(canvas, 112, 138, -44 * step, 44, 30 * step);
        _leg(canvas, 112, 138, 44 * step, 44, -30 * step);
        _beakAt(canvas, 169, 82, 0, 0);
        _body(canvas, _low, _lowBelly);
        _wingAt(canvas, 114, 88, 8 + 6 * lift);
        _eye(canvas, const Offset(148, 77), const Offset(3, 0), 0);
    }
  }

  @override
  bool shouldRepaint(_DauPainter o) =>
      o.phase != phase || o.mood != mood || o.t != t;
}
