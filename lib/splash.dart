import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'motion.dart';
import 'theme.dart';

/// Picks up where the system splash leaves off. Android 12+ only lets the OS splash show a still
/// icon, so the first Flutter frame redraws that exact mark at the same size and spot. Then the
/// runner finishes the lap, the D closes, and the page (the same colour) clears to show today.
/// Geometry is design/app-icon.html's (viewBox -60 -60 464 464).
class SplashIntro extends StatefulWidget {
  const SplashIntro({super.key, required this.child});
  final Widget child;

  /// True once the splash has cleared; the greeting waits for it.
  static final done = ValueNotifier(false);

  @override
  State<SplashIntro> createState() => _SplashIntroState();
}

class _SplashIntroState extends State<SplashIntro>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );
  bool _done = false, _buzzed = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_buzzed && _c.value >= _MarkPainter.finish) {
        _buzzed = true;
        HapticFeedback.lightImpact();
      }
    });
    // run once the first frame is really on screen, after a beat on the still icon
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Future.delayed(const Duration(milliseconds: 140), () {
        if (mounted) {
          _c.forward().whenComplete(() {
            if (mounted) setState(() => _done = true);
            SplashIntro.done.value = true;
          });
        }
      }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) _done = true; // the OS splash was enough
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final out = _MarkPainter.reveal(_c.value);
        final rise = Curves.easeOutCubic.transform(out);
        return Stack(
          fit: StackFit.expand,
          children: [
            // today comes up a little as the page clears
            Transform.translate(
              offset: Offset(0, 18 * (1 - rise)),
              child: child,
            ),
            IgnorePointer(
              child: Opacity(
                opacity: 1 - Curves.easeOut.transform(out),
                child: CustomPaint(painter: _MarkPainter(_c.value, dark)),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The app's mark, still: the D as a lap, its runner on the way.
class DaurMark extends StatelessWidget {
  const DaurMark({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    // the painter centres the mark in a box about twice its height
    child: OverflowBox(
      maxWidth: size,
      maxHeight: size,
      child: CustomPaint(
        size: Size.square(size),
        painter: _MarkPainter(0, Daur.of(context).isDark, scale: size / 214),
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.v, this.dark, {this.scale});
  final double? scale; // set: the mark alone, no page behind it
  final double v; // 0..1 over the whole intro
  final bool dark;

  static const finish = .56; // the lap closes here, then the page clears
  static const _width = 38.0, _runner = 27.0, _gap = 38.0;

  /// The OS draws the splash icon in a 288 dp box (Android 12+); older Android, iOS and web
  /// draw the 1024 px image as 4x, so 256.
  static double get box =>
      defaultTargetPlatform == TargetPlatform.android ? 288 : 256;

  static double reveal(double v) =>
      ((v - finish - .08) / (1 - finish - .08)).clamp(0.0, 1.0);

  // the D as a lap: up the stem, over the top, round the bowl and back along the bottom
  static final PathMetric _lap =
      (Path()
            ..moveTo(108, 236)
            ..lineTo(108, 108)
            ..arcToPoint(
              const Offset(132, 84),
              radius: const Radius.circular(24),
            )
            ..lineTo(156, 84)
            ..arcToPoint(
              const Offset(156, 260),
              radius: const Radius.circular(88),
            )
            ..lineTo(132, 260)
            ..arcToPoint(
              const Offset(108, 236),
              radius: const Radius.circular(24),
            )
            ..close())
          .computeMetrics()
          .first;

  // where the icon's runner stands: 45° past the right of the bowl
  static const _start =
      128 + 24 * math.pi / 2 + 24 + 88 * math.pi * .75; // along the lap

  @override
  void paint(Canvas canvas, Size size) {
    final t = dark ? Daur.dark : Daur.light;
    if (scale == null)
      canvas.drawRect(Offset.zero & size, Paint()..color = t.ground);

    // the mark: grows a touch as it goes
    final r = reveal(v);
    final k = scale ?? box / 464 * (1 + .12 * Curves.easeInCubic.transform(r));
    final c = size.center(Offset.zero);
    canvas.translate(c.dx, c.dy);
    canvas.scale(k);
    canvas.translate(-172, -172);

    final run = Curves.easeInOutCubic.transform((v / finish).clamp(0.0, 1.0));
    final at = _start + (_lap.length - _start) * run;
    final pos = _lap.getTangentForOffset(at)!.position;
    Paint line(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round
      ..color = color;

    // the gap round the runner closes as the lap does
    final close = Curves.easeOutCubic.transform(
      ((v - finish * .7) / (finish * .42)).clamp(0.0, 1.0),
    );
    canvas.saveLayer(null, Paint());
    canvas.drawPath(
      _lap.extractPath(0, _lap.length),
      line(dark ? const Color(0xFF1D3A2B) : const Color(0xFFD3E6DA)),
    );
    canvas.drawPath(_lap.extractPath(0, at), line(t.accent));
    if (close < 1) {
      canvas.drawCircle(
        pos,
        _runner + (_gap - _runner) * (1 - close),
        Paint()..blendMode = BlendMode.clear,
      );
    }
    canvas.restore();
    // at the line the runner becomes part of the ring
    canvas.drawCircle(
      pos,
      _runner + (_width / 2 - _runner) * close,
      Paint()
        ..color = Color.lerp(
          dark ? const Color(0xFFE4FBEE) : const Color(0xFF4DBE86),
          t.accent,
          close,
        )!,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.v != v || old.dark != dark;
}
