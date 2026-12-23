import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The collection's pictures (finds.dart), drawn the way Dau is: from the side, flat shapes, no
/// outline, in a 100 × 100 box. Not [found] yet, it's the same shape as a quiet shadow.
class FindArt extends StatelessWidget {
  const FindArt(this.id, {super.key, this.size = 64, this.found = true});
  final String id;
  final double size;
  final bool found;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _FindPainter(id, found ? null : (t.isDark ? t.outline : const Color(0xFFCBD5CE))),
      ),
    );
  }
}

const _leaf = Color(0xFF2F8F5B), _leafDark = Color(0xFF1B6B42), _stem = Color(0xFF8A6A44);
const _eyeInk = Color(0xFF17231C), _white = Color(0xFFFFFFFF);

class _FindPainter extends CustomPainter {
  _FindPainter(this.id, this.shadow);
  final String id;
  final Color? shadow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);
    if (shadow != null) {
      canvas.saveLayer(
        const Rect.fromLTWH(-10, -10, 120, 120),
        Paint()..colorFilter = ColorFilter.mode(shadow!, BlendMode.srcIn),
      );
    }
    _draw[id]?.call(canvas);
    if (shadow != null) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FindPainter o) => o.id != id || o.shadow != shadow;
}

Paint _f(Color c) => Paint()..color = c;
Paint _s(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Draws with (x, y) as the middle, turned by [deg].
void _at(Canvas c, double x, double y, double deg, void Function() draw) {
  c.save();
  c.translate(x, y);
  c.rotate(deg * math.pi / 180);
  draw();
  c.restore();
}

Rect _oval(double x, double y, double w, double h) => Rect.fromCenter(center: Offset(x, y), width: w, height: h);

void _leafAt(Canvas c, double x, double y, double deg, [double long = 24, Color color = _leaf]) => _at(
  c,
  x,
  y,
  deg,
  () => c.drawPath(
    Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(long * .45, -long * .42, long, 0)
      ..quadraticBezierTo(long * .45, long * .42, 0, 0)
      ..close(),
    _f(color),
  ),
);

// ---- fish: all face right ----

/// A fish from its measures: [up] and [down] are how deep it is above and below the middle line,
/// [deep] where along it that is (0 tail, 1 nose), [mouth] how far the nose sits below the line.
void _fish(
  Canvas c, {
  required Color back,
  required Color belly,
  required Color fin,
  double up = 18,
  double down = 20,
  double deep = .6,
  double root = 4,
  double from = 23,
  double to = 94,
  double mouth = 1,
  double split = 5, // where the belly colour starts, below the middle line
  bool fork = true,
  double tail = 17,
  double eye = 3.4,
  void Function()? under, // fins, behind the body
  void Function()? on, // markings, kept inside the body
  void Function()? over,
}) {
  const y = 50.0;
  final x = from + (to - from) * deep;
  final body = Path()
    ..moveTo(to, y + mouth)
    ..cubicTo(to - 5, y - up * .62, x + (to - x) * .42, y - up, x, y - up)
    ..cubicTo(x - (x - from) * .5, y - up, from + 12, y - root, from, y - root)
    ..lineTo(from, y + root)
    ..cubicTo(from + 12, y + root, x - (x - from) * .5, y + down, x, y + down)
    ..cubicTo(x + (to - x) * .46, y + down, to - 4, y + down * .55, to, y + mouth)
    ..close();
  // the tail
  final tip = from - tail;
  c.drawPath(
    fork
        ? (Path()
            ..moveTo(from + 5, y - root + 1)
            ..quadraticBezierTo(from - 5, y - 6, tip, y - 17)
            ..quadraticBezierTo(tip + 3, y - 5, from - tail * .42, y)
            ..quadraticBezierTo(tip + 3, y + 5, tip, y + 17)
            ..quadraticBezierTo(from - 5, y + 6, from + 5, y + root - 1)
            ..close())
        : (Path()
            ..moveTo(from + 5, y - root)
            ..cubicTo(from - 6, y - 14, tip, y - 14, tip, y)
            ..cubicTo(tip, y + 14, from - 6, y + 14, from + 5, y + root)
            ..close()),
    _f(fin),
  );
  under?.call();
  c.save();
  c.clipPath(body);
  c.drawPaint(_f(back));
  c.drawPath(
    Path()
      ..moveTo(from - 2, y + 1)
      ..quadraticBezierTo(x, y + split + 3, to + 2, y + split - 1)
      ..lineTo(to + 2, y + 50)
      ..lineTo(from - 2, y + 50)
      ..close(),
    _f(belly),
  );
  on?.call();
  c.restore();
  over?.call();
  // gill, then the eye
  final ex = to - 11.5, ey = y - up * .2;
  c.drawArc(_oval(ex - 9, y + 1, 10, (up + down) * .56), -math.pi * .42, math.pi * .84, false, _s(fin, 2.2));
  c.drawCircle(Offset(ex, ey), eye + 1.6, _f(_white));
  c.drawCircle(Offset(ex + .6, ey), eye, _f(_eyeInk));
}

/// A fin on the back (or, with [flip], under the belly) standing on y.
void _fin(Canvas c, Color color, double x, double y, double w, double h, {bool flip = false}) => c.drawPath(
  Path()
    ..moveTo(x + w, y)
    ..quadraticBezierTo(x + w * .62, y + (flip ? h : -h) * 1.1, x + w * .1, y + (flip ? h : -h))
    ..quadraticBezierTo(x + w * .16, y + (flip ? h : -h) * .3, x, y)
    ..close(),
  _f(color),
);

/// A long low fin with a scalloped edge.
void _comb(Canvas c, Color color, double x, double y, double w, double h, int n, {bool flip = false}) {
  final p = Path()..moveTo(x, y);
  final d = w / n, k = flip ? 1.0 : -1.0;
  for (var i = 0; i < n; i++) {
    final tall = h * (.65 + .35 * math.sin((i + 1) / (n + 1) * math.pi));
    p
      ..lineTo(x + d * i + d * .3, y + k * tall)
      ..quadraticBezierTo(x + d * i + d * .8, y + k * tall * .75, x + d * (i + 1), y + k * tall * .5);
  }
  p
    ..lineTo(x + w, y)
    ..close();
  c.drawPath(p, _f(color));
}

void _whiskers(Canvas c, Color color, double x, double y, List<(double, double)> ends) {
  for (final (dx, dy) in ends) {
    c.drawPath(
      Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x + dx * .7, y + dy * .15, x + dx, y + dy),
      _s(color, 1.8),
    );
  }
}

/// Rows of small curved scales.
void _scales(Canvas c, Color color, double x0, double x1, double y0, double y1) {
  for (var r = 0; y0 + r * 7 <= y1; r++) {
    for (var x = x0 + (r.isOdd ? 4 : 0); x <= x1; x += 8) {
      c.drawArc(_oval(x, y0 + r * 7, 7, 7), -math.pi * .4, math.pi * .8, false, _s(color, 1.4));
    }
  }
}

// ---- fruit ----

void _segments(Canvas c, double x, double y, double r, Color rind, Color pith, Color flesh, [int n = 8]) {
  c.drawCircle(Offset(x, y), r, _f(rind));
  c.drawCircle(Offset(x, y), r * .88, _f(pith));
  for (var i = 0; i < n; i++) {
    _at(c, x, y, i * 360 / n, () {
      final a = math.pi / n * .84;
      c.drawPath(
        Path()
          ..moveTo(r * .12, 0)
          ..lineTo(math.cos(a) * r * .7, -math.sin(a) * r * .7)
          ..quadraticBezierTo(r * .9, 0, math.cos(a) * r * .7, math.sin(a) * r * .7)
          ..close(),
        _f(flesh),
      );
    });
  }
}

void _shine(Canvas c, double x, double y, double w, double h, double deg) =>
    _at(c, x, y, deg, () => c.drawOval(_oval(0, 0, w, h), _f(_white.withValues(alpha: .38))));

final _draw = <String, void Function(Canvas)>{
  'rui': (c) {
    const fin = Color(0xFF9C4A36);
    _fish(
      c,
      back: const Color(0xFFC97B5D),
      belly: const Color(0xFFF3DCC8),
      fin: fin,
      up: 17,
      down: 17,
      split: 6,
      under: () {
        _fin(c, fin, 45, 35, 22, 13);
        _fin(c, fin, 56, 65, 12, 9, flip: true);
        _fin(c, fin, 33, 60, 11, 9, flip: true);
      },
      on: () => _scales(c, const Color(0xFFB0644A), 32, 68, 38, 54),
    );
  },
  'katla': (c) {
    const fin = Color(0xFF4F5F69);
    _fish(
      c,
      back: const Color(0xFF7E929E),
      belly: const Color(0xFFE9EEF0),
      fin: fin,
      up: 24,
      down: 23,
      deep: .66,
      mouth: -4,
      under: () {
        _fin(c, fin, 42, 30, 26, 14);
        _fin(c, fin, 56, 70, 13, 10, flip: true);
        _fin(c, fin, 32, 62, 11, 10, flip: true);
      },
      on: () => _scales(c, const Color(0xFF6B7F8B), 32, 66, 33, 54),
    );
  },
  'tilapia': (c) {
    const fin = Color(0xFF56684D);
    _fish(
      c,
      back: const Color(0xFF8FA17E),
      belly: const Color(0xFFE6EBD8),
      fin: fin,
      up: 24,
      down: 22,
      deep: .56,
      from: 25,
      fork: false,
      tail: 16,
      under: () {
        _comb(c, fin, 33, 34, 40, 15, 7);
        _comb(c, fin, 32, 64, 20, 12, 4, flip: true);
      },
      on: () {
        for (final x in const <double>[36, 46, 56, 66]) {
          c.drawLine(Offset(x, 22), Offset(x - 2, 62), _s(const Color(0xFF73875F), 4));
        }
      },
    );
  },
  'pangas': (c) {
    const fin = Color(0xFF4A5E78);
    _fish(
      c,
      back: const Color(0xFF6E87A5),
      belly: const Color(0xFFEDF1F5),
      fin: fin,
      up: 13,
      down: 17,
      deep: .62,
      split: 1,
      mouth: 2,
      under: () {
        _fin(c, fin, 58, 38, 11, 15);
        _fin(c, fin, 32, 43, 7, 5);
        _comb(c, fin, 32, 61, 22, 10, 4, flip: true);
        _whiskers(c, fin, 91, 54, [(3, 11), (-5, 13)]);
      },
    );
  },
  'koi': (c) {
    const fin = Color(0xFF514325);
    _fish(
      c,
      back: const Color(0xFF7D6B3C),
      belly: const Color(0xFFD9C48A),
      fin: fin,
      up: 17,
      down: 17,
      deep: .6,
      from: 24,
      root: 7,
      fork: false,
      tail: 14,
      split: 7,
      under: () {
        _comb(c, fin, 30, 38, 46, 12, 9);
        _comb(c, fin, 30, 62, 28, 9, 6, flip: true);
      },
      on: () => c.drawCircle(const Offset(29, 50), 4, _f(fin)),
    );
  },
  'pabda': (c) {
    const fin = Color(0xFFB79A3E);
    _fish(
      c,
      back: const Color(0xFFD9C36A),
      belly: const Color(0xFFF6F1DA),
      fin: fin,
      up: 9,
      down: 14,
      deep: .74,
      split: 0,
      mouth: -2,
      eye: 3,
      under: () {
        _comb(c, fin, 26, 54, 42, 9, 9, flip: true);
        _fin(c, fin, 66, 42, 6, 10);
        _whiskers(c, fin, 90, 50, [(-4, 17), (7, 10)]);
      },
      on: () => c.drawLine(const Offset(24, 49), const Offset(76, 49), _s(const Color(0xFFBFA44A), 1.8)),
    );
  },
  'ilish': (c) {
    const fin = Color(0xFF5D7C93);
    _fish(
      c,
      back: const Color(0xFF6F96B0),
      belly: const Color(0xFFF1F5F6),
      fin: fin,
      up: 18,
      down: 22,
      deep: .55,
      split: -3,
      tail: 18,
      mouth: -1,
      under: () {
        _fin(c, fin, 48, 34, 15, 12);
        _fin(c, fin, 48, 69, 9, 7, flip: true);
        _fin(c, fin, 30, 61, 12, 6, flip: true);
      },
      on: () {
        _scales(c, const Color(0xFFD3DEE4), 32, 66, 51, 66);
        c.drawCircle(const Offset(70, 43), 2.6, _f(const Color(0xFF45647A)));
      },
    );
  },
  'chingri': (c) {
    const shell = Color(0xFFE98A5B), dark = Color(0xFFC9633A), pale = Color(0xFFF7C5A6);
    // drawn hanging, then turned over: the back is the arch, the legs are under it
    c.save();
    c.translate(0, 92);
    c.scale(1, -1);
    // feelers
    for (final (x, y, end) in [(100.0, 22.0, Offset(97, 66)), (90.0, 12.0, Offset(64, 16))]) {
      c.drawPath(
        Path()
          ..moveTo(86, 40)
          ..quadraticBezierTo(x, y, end.dx, end.dy),
        _s(dark, 1.8),
      );
    }
    // legs
    for (var i = 0; i < 5; i++) {
      final a = (18 + i * 21) * math.pi / 180;
      final p = Offset(52 + math.cos(a) * 21, 45 + math.sin(a) * 21);
      c.drawLine(p, Offset(p.dx - 7 + i * 1.5, p.dy - 9 - i * .5), _s(dark, 2.4));
    }
    // the curled body, plate by plate, from the tail to the head
    _at(c, 24, 38, -112, () {
      _leafAt(c, 0, 0, -24, 19, dark);
      _leafAt(c, 0, 0, 24, 19, dark);
    });
    for (var i = 0; i < 6; i++) {
      final a = (188 - i * 30) * math.pi / 180, w = 13.0 + i * 2;
      final p = Offset(52 + math.cos(a) * 28, 44 + math.sin(a) * 28);
      _at(c, p.dx, p.dy, 188.0 - i * 30, () {
        c.drawRRect(RRect.fromRectAndRadius(_oval(0, 0, w, 18), const Radius.circular(7)), _f(i.isEven ? shell : pale));
      });
    }
    c.drawPath(
      Path()
        ..moveTo(66, 66)
        ..cubicTo(60, 50, 70, 38, 90, 36)
        ..cubicTo(94, 52, 88, 66, 76, 70)
        ..close(),
      _f(shell),
    );
    c.drawCircle(const Offset(80, 47), 4.2, _f(_white));
    c.drawCircle(const Offset(80.6, 47), 2.8, _f(_eyeInk));
    c.restore();
  },
  'shing': (c) {
    const fin = Color(0xFF5E2F35);
    _fish(
      c,
      back: const Color(0xFF8E4B50),
      belly: const Color(0xFFD9A79C),
      fin: fin,
      up: 9,
      down: 11,
      deep: .78,
      root: 5,
      fork: false,
      tail: 13,
      mouth: 1,
      split: 5,
      eye: 2.6,
      under: () {
        _comb(c, fin, 27, 57, 40, 8, 10, flip: true);
        _fin(c, fin, 68, 42, 7, 7);
        _whiskers(c, fin, 91, 51, [(6, -14), (7, 12), (-3, 16), (-7, -17)]);
      },
    );
  },
  'magur': (c) {
    const fin = Color(0xFF3C4038);
    _fish(
      c,
      back: const Color(0xFF686E5E),
      belly: const Color(0xFFCFCBB4),
      fin: fin,
      up: 13,
      down: 15,
      deep: .8,
      root: 6,
      fork: false,
      tail: 14,
      mouth: 2,
      split: 6,
      eye: 2.6,
      under: () {
        _comb(c, fin, 27, 41, 46, 9, 9);
        _comb(c, fin, 27, 59, 34, 8, 7, flip: true);
        _whiskers(c, fin, 91, 52, [(7, -15), (8, 11), (-3, 17), (-7, -20)]);
      },
      on: () {
        for (final p in const [Offset(40, 45), Offset(52, 42), Offset(62, 47), Offset(47, 50)]) {
          c.drawCircle(p, 1.6, _f(fin));
        }
      },
    );
  },
  'choto': (c) {
    void small(double x, double y, double k, Color back) {
      c.save();
      c.translate(x, y);
      c.scale(k);
      c.translate(-50, -50);
      _fish(
        c,
        back: back,
        belly: const Color(0xFFF0F4F3),
        fin: const Color(0xFF7D98A0),
        up: 14,
        down: 16,
        deep: .56,
        split: -1,
        eye: 4.6,
        on: () => c.drawLine(const Offset(22, 48), const Offset(76, 47), _s(const Color(0xFF6D8A93), 3.4)),
      );
      c.restore();
    }

    small(58, 25, .52, const Color(0xFFA9C0C5));
    small(38, 50, .56, const Color(0xFFC3CFA9));
    small(62, 75, .52, const Color(0xFFA9C0C5));
  },
  'shutki': (c) {
    const skin = Color(0xFFD2A468), dark = Color(0xFFA3753C), rope = Color(0xFF8A6A44);
    c.drawLine(const Offset(8, 13), const Offset(92, 13), _s(rope, 3));
    for (final (x, len) in [(27.0, 62.0), (51.0, 72.0), (75.0, 60.0)]) {
      c.drawLine(Offset(x, 12), Offset(x, 22), _s(rope, 2));
      final end = 18 + len;
      c.drawPath(
        Path()
          ..moveTo(x, end - 12)
          ..lineTo(x - 8, end + 3)
          ..lineTo(x, end - 3)
          ..lineTo(x + 8, end + 3)
          ..close(),
        _f(dark),
      );
      c.drawPath(
        Path()
          ..moveTo(x, 18)
          ..cubicTo(x + 12, 28, x + 10, end - 24, x + 2, end - 8)
          ..lineTo(x - 2, end - 8)
          ..cubicTo(x - 10, end - 24, x - 12, 28, x, 18)
          ..close(),
        _f(skin),
      );
      c.drawLine(Offset(x, 40), Offset(x, end - 14), _s(dark, 1.8));
      for (var y = 43.0; y < end - 20; y += 7) {
        c.drawPath(
          Path()
            ..moveTo(x - 5, y + 3)
            ..lineTo(x, y)
            ..lineTo(x + 5, y + 3),
          _s(dark, 1.5),
        );
      }
      c.drawCircle(Offset(x + 2.5, 29), 2, _f(_eyeInk));
    }
  },
  'kola': (c) {
    const skin = Color(0xFFF2C744), shade = Color(0xFFD9A62B), tip = Color(0xFF6E5527);
    void one(double deg, Color color) => _at(c, 32, 19, deg, () {
      c.drawPath(
        Path()
          ..moveTo(-4, 0)
          ..cubicTo(-7, 32, 12, 60, 46, 64)
          ..cubicTo(51, 64, 52, 58, 48, 56)
          ..cubicTo(26, 48, 14, 28, 6, 0)
          ..close(),
        _f(color),
      );
      c.drawCircle(const Offset(48.5, 60), 3.6, _f(tip));
    });
    one(24, shade);
    one(3, skin);
    one(-19, shade);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(26, 9, 13, 16), const Radius.circular(5)), _f(tip));
  },
  'peyara': (c) {
    const skin = Color(0xFFA5C65A), flesh = Color(0xFFF6EFD6), heart = Color(0xFFF3B7A6);
    c.drawLine(const Offset(38, 24), const Offset(42, 11), _s(_stem, 4));
    _leafAt(c, 42, 15, -14, 26);
    c.drawPath(
      Path()
        ..moveTo(38, 20)
        ..cubicTo(56, 18, 68, 38, 66, 57)
        ..cubicTo(64, 74, 52, 82, 38, 82)
        ..cubicTo(22, 82, 11, 72, 11, 56)
        ..cubicTo(11, 38, 22, 20, 38, 20)
        ..close(),
      _f(skin),
    );
    _shine(c, 26, 43, 8, 17, 24);
    c.drawCircle(const Offset(68, 66), 23, _f(const Color(0xFF8DB046)));
    c.drawCircle(const Offset(68, 66), 20, _f(flesh));
    c.drawCircle(const Offset(68, 66), 12, _f(heart));
    for (var i = 0; i < 7; i++) {
      final a = i * 2 * math.pi / 7;
      c.drawCircle(Offset(68 + math.cos(a) * 7, 66 + math.sin(a) * 7), 1.6, _f(const Color(0xFFB98A5A)));
    }
  },
  'apple': (c) {
    const skin = Color(0xFFD4523F);
    c.drawPath(
      Path()
        ..moveTo(50, 32)
        ..cubicTo(50, 22, 52, 15, 58, 10),
      _s(_stem, 4.4),
    );
    _leafAt(c, 54, 20, -8, 27);
    c.drawPath(
      Path()
        ..moveTo(50, 32)
        ..cubicTo(60, 24, 86, 24, 86, 51)
        ..cubicTo(86, 74, 70, 90, 59, 90)
        ..cubicTo(54, 90, 53, 87, 50, 87)
        ..cubicTo(47, 87, 46, 90, 41, 90)
        ..cubicTo(30, 90, 14, 74, 14, 51)
        ..cubicTo(14, 24, 40, 24, 50, 32)
        ..close(),
      _f(skin),
    );
    _shine(c, 28, 48, 9, 20, 20);
  },
  'pepe': (c) {
    _at(c, 50, 50, 32, () {
      Path pear(double k) => Path()
        ..moveTo(0, -42 * k)
        ..cubicTo(14 * k, -42 * k, 17 * k, -20 * k, 24 * k, 2 * k)
        ..cubicTo(31 * k, 26 * k, 18 * k, 43 * k, 0, 43 * k)
        ..cubicTo(-18 * k, 43 * k, -31 * k, 26 * k, -24 * k, 2 * k)
        ..cubicTo(-17 * k, -20 * k, -14 * k, -42 * k, 0, -42 * k)
        ..close();
      c.drawPath(pear(1), _f(const Color(0xFF7FA548)));
      c.drawPath(pear(.88), _f(const Color(0xFFF08B45)));
      c.drawOval(_oval(0, 12, 22, 42), _f(const Color(0xFFD96A2C)));
      for (final (x, y) in [
        (-4.0, -3.0), (4.0, 1.0), (-5.0, 6.0), (3.0, 10.0), (-4.0, 15.0), (5.0, 19.0), (-3.0, 24.0), (3.0, 28.0), //
      ]) {
        c.drawCircle(Offset(x, y), 2.7, _f(const Color(0xFF2C2A24)));
      }
    });
  },
  'khejur': (c) {
    const skin = Color(0xFF8A4B2A), light = Color(0xFFA9643B);
    c.drawPath(
      Path()
        ..moveTo(20, 14)
        ..quadraticBezierTo(48, 10, 80, 26),
      _s(_leafDark, 4),
    );
    for (final (x, y, deg, color) in [(28.0, 46.0, 10.0, light), (75.0, 58.0, -14.0, light), (51.0, 57.0, -2.0, skin)]) {
      c.drawLine(Offset(x, y - 24), Offset(x + 2, y - 33), _s(_leafDark, 3));
      _at(c, x, y, deg, () {
        c.drawRRect(RRect.fromRectAndRadius(_oval(0, 0, 25, 50), const Radius.circular(12.5)), _f(color));
        c.drawPath(
          Path()
            ..moveTo(-3, -15)
            ..quadraticBezierTo(-6, 0, -3, 15),
          _s(const Color(0xFF6B361C), 2),
        );
        c.drawOval(_oval(0, -24, 11, 6), _f(_stem));
      });
    }
  },
  'komola': (c) {
    const skin = Color(0xFFF08F35);
    c.drawCircle(const Offset(42, 52), 32, _f(skin));
    _leafAt(c, 42, 22, -24, 28);
    c.drawCircle(const Offset(42, 23), 4, _f(_leafDark));
    _shine(c, 25, 43, 8, 18, 26);
    // a peeled piece in front
    _at(c, 72, 73, -30, () {
      c.drawPath(
        Path()
          ..moveTo(-25, -4)
          ..quadraticBezierTo(0, -14, 25, -4)
          ..quadraticBezierTo(18, 19, 0, 19)
          ..quadraticBezierTo(-18, 19, -25, -4)
          ..close(),
        _f(const Color(0xFFFFE3BD)),
      );
      c.drawPath(
        Path()
          ..moveTo(-20, -1)
          ..quadraticBezierTo(0, -9, 20, -1)
          ..quadraticBezierTo(14, 15, 0, 15)
          ..quadraticBezierTo(-14, 15, -20, -1)
          ..close(),
        _f(const Color(0xFFF7A74F)),
      );
    });
  },
  'malta': (c) {
    c.drawCircle(const Offset(39, 44), 29, _f(const Color(0xFFA9B83F)));
    _shine(c, 24, 36, 7, 16, 26);
    c.drawCircle(const Offset(41, 17), 2.8, _f(_leafDark));
    _segments(c, 65, 63, 26, const Color(0xFFC4C246), const Color(0xFFFBF3D4), const Color(0xFFF2B344));
  },
  'angur': (c) {
    const skin = Color(0xFF7B5A9E), light = Color(0xFF9577B5);
    c.drawLine(const Offset(50, 28), const Offset(53, 9), _s(_stem, 4.4));
    _leafAt(c, 52, 20, -168, 30);
    _leafAt(c, 52, 20, -10, 24, _leafDark);
    const rows = [(33.0, 4), (47.0, 3), (61.0, 2), (75.0, 1)];
    for (final (y, n) in rows) {
      for (var i = 0; i < n; i++) {
        final x = 50 + (i - (n - 1) / 2) * 17;
        c.drawCircle(Offset(x, y), 9.8, _f((i + n).isEven ? skin : light));
        c.drawCircle(Offset(x - 3, y - 3), 2.2, _f(_white.withValues(alpha: .4)));
      }
    }
  },
  'anaros': (c) {
    const skin = Color(0xFFE8AE3A), dark = Color(0xFFBF7F22);
    for (final (deg, long, color) in [
      (-150.0, 24.0, _leafDark), (-30.0, 24.0, _leafDark), (-122.0, 30.0, _leaf), (-58.0, 30.0, _leaf), //
      (-90.0, 34.0, _leafDark),
    ]) {
      _leafAt(c, 50, 39, deg, long, color);
    }
    final body = Path()..addOval(_oval(50, 65, 45, 58));
    c.drawPath(body, _f(skin));
    c.save();
    c.clipPath(body);
    for (var i = -5; i < 9; i++) {
      c.drawLine(Offset(i * 12.0, 30), Offset(i * 12.0 + 50, 100), _s(dark, 2));
      c.drawLine(Offset(i * 12.0 + 50, 30), Offset(i * 12.0, 100), _s(dark, 2));
    }
    c.restore();
  },
  'tormuj': (c) {
    _at(c, 50, 30, 0, () {
      Path wedge(double r) => Path()
        ..moveTo(-r, 0)
        ..arcToPoint(Offset(r, 0), radius: Radius.circular(r), clockwise: false)
        ..close();
      c.drawPath(wedge(43), _f(const Color(0xFF2F7F4C)));
      c.drawPath(wedge(38), _f(const Color(0xFFDDEBC4)));
      c.drawPath(wedge(34), _f(const Color(0xFFE2574C)));
      for (final (x, y) in [(-19.0, 9.0), (-6.0, 11.0), (7.0, 11.0), (20.0, 9.0), (-11.0, 21.0), (1.0, 23.0), (12.0, 21.0)]) {
        c.drawOval(_oval(x, y, 3.6, 5.6), _f(_eyeInk));
      }
    });
  },
  'litchi': (c) {
    const skin = Color(0xFFD35D66), dark = Color(0xFFB5414C);
    c.drawPath(
      Path()
        ..moveTo(32, 38)
        ..quadraticBezierTo(42, 22, 54, 12)
        ..quadraticBezierTo(62, 24, 68, 38),
      _s(_stem, 3.4),
    );
    _leafAt(c, 54, 14, 14, 30);
    void ball(double x, double y) {
      c.drawCircle(Offset(x, y), 21, _f(skin));
      for (var r = 0; r < 4; r++) {
        for (var i = 0; i < 4; i++) {
          final p = Offset(x - 12 + i * 8 + (r.isOdd ? 4 : 0), y - 12 + r * 8);
          if ((p - Offset(x, y)).distance < 17) c.drawCircle(p, 1.7, _f(dark));
        }
      }
    }

    ball(30, 54);
    ball(70, 53);
    // one peeled
    c.drawCircle(const Offset(51, 74), 18, _f(const Color(0xFFF6F1EA)));
    c.drawPath(
      Path()
        ..moveTo(33, 74)
        ..arcToPoint(const Offset(69, 74), radius: const Radius.circular(18), clockwise: false)
        ..quadraticBezierTo(60, 80, 51, 74)
        ..quadraticBezierTo(42, 80, 33, 74)
        ..close(),
      _f(skin),
    );
  },
  'aam': (c) {
    c.drawPath(
      Path()
        ..moveTo(60, 23)
        ..quadraticBezierTo(60, 15, 65, 9),
      _s(_stem, 4.4),
    );
    _leafAt(c, 61, 17, 168, 34);
    final body = Path()
      ..moveTo(60, 21)
      ..cubicTo(82, 21, 92, 42, 86, 60)
      ..cubicTo(79, 82, 56, 92, 34, 86)
      ..cubicTo(16, 81, 9, 70, 16, 62)
      ..cubicTo(28, 50, 34, 21, 60, 21)
      ..close();
    c.drawPath(body, _f(const Color(0xFFF2B23A)));
    c.save();
    c.clipPath(body);
    c.drawCircle(const Offset(84, 28), 27, _f(const Color(0xFFE8814A)));
    c.restore();
    _shine(c, 43, 47, 8, 22, 34);
  },
  'kathal': (c) {
    const skin = Color(0xFFA9A945), dark = Color(0xFF85872F);
    c.drawLine(const Offset(50, 20), const Offset(50, 7), _s(_stem, 6));
    _leafAt(c, 50, 14, -16, 28);
    final body = Path()..addOval(_oval(50, 56, 60, 76));
    c.drawPath(body, _f(skin));
    c.save();
    c.clipPath(body);
    for (var r = 0; r < 9; r++) {
      for (var i = 0; i < 7; i++) {
        final x = 20 + i * 10.0 + (r.isOdd ? 5 : 0), y = 22 + r * 8.6;
        c.drawPath(
          Path()
            ..moveTo(x - 3, y + 2)
            ..lineTo(x, y - 3)
            ..lineTo(x + 3, y + 2),
          _s(dark, 1.8),
        );
      }
    }
    c.restore();
  },
};
