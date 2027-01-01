import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'common.dart';

/// Um talão que recebe o carimbo: a promessa da app numa imagem.
class StampedReceipt extends StatelessWidget {
  const StampedReceipt({super.key});

  @override
  Widget build(BuildContext context) {
    final ink = Tinta.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    Widget bar(double w, [double h = 8]) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: ink.line,
        borderRadius: BorderRadius.circular(h / 2),
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: 250,
        height: 236,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            SizedBox(
              width: 196,
              child: ReceiptSheet(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(54),
                    const SizedBox(height: 14),
                    bar(120, 18),
                    const SizedBox(height: 28),
                    for (final (a, b) in const [
                      (70.0, 34.0),
                      (52.0, 42.0),
                    ]) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [bar(a), bar(b)],
                      ),
                      const SizedBox(height: 14),
                    ],
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 22,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: const Interval(.45, 1, curve: Curves.easeOutBack),
                builder: (_, v, child) => Opacity(
                  opacity: v.clamp(0, 1),
                  child: Transform.scale(scale: 1.6 - .6 * v, child: child),
                ),
                child: const Stamp('Explicado', size: 24),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum FaceState { idle, scanning, done }

/// Moldura de verificação facial. A linha só se move enquanto o telemóvel está
/// mesmo a verificar.
class FaceFrame extends StatefulWidget {
  const FaceFrame({super.key, required this.state, this.size = 168});
  final FaceState state;
  final double size;
  @override
  State<FaceFrame> createState() => _FaceFrameState();
}

class _FaceFrameState extends State<FaceFrame>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  void _sync() {
    final move =
        widget.state == FaceState.scanning &&
        !MediaQuery.disableAnimationsOf(context);
    if (move && !_c.isAnimating) _c.repeat(reverse: true);
    if (!move) _c.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(FaceFrame old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _FacePainter(_c, widget.state, Tinta.of(context)),
      ),
    ),
  );
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.t, this.state, this.ink) : super(repaint: t);
  final Animation<double> t;
  final FaceState state;
  final Tinta ink;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s * .034
      ..color = ink.stamp;

    final r = s * .2;
    final arm = s * .1;
    final o = p.strokeWidth / 2;
    for (var i = 0; i < 4; i++) {
      canvas
        ..save()
        ..translate(s / 2, s / 2)
        ..rotate(i * math.pi / 2)
        ..translate(-s / 2, -s / 2)
        ..drawPath(
          Path()
            ..moveTo(o, r + arm)
            ..lineTo(o, r)
            ..arcToPoint(Offset(r, o), radius: Radius.circular(r - o))
            ..lineTo(r + arm, o),
          p,
        )
        ..restore();
    }

    if (state == FaceState.done) {
      canvas.drawPath(
        Path()
          ..moveTo(s * .31, s * .52)
          ..lineTo(s * .45, s * .65)
          ..lineTo(s * .7, s * .37),
        p..strokeWidth = s * .05,
      );
      return;
    }
    for (final x in [.35, .65]) {
      canvas.drawLine(Offset(s * x, s * .36), Offset(s * x, s * .43), p);
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(s * .515, s * .37)
          ..lineTo(s * .515, s * .53)
          ..lineTo(s * .47, s * .53),
        p,
      )
      ..drawArc(
        Rect.fromCenter(
          center: Offset(s * .5, s * .57),
          width: s * .32,
          height: s * .24,
        ),
        math.pi * .2,
        math.pi * .6,
        false,
        p,
      );
    if (state == FaceState.scanning) {
      final y = s * (.16 + .68 * t.value);
      canvas.drawLine(
        Offset(s * .12, y),
        Offset(s * .88, y),
        Paint()
          ..strokeWidth = s * .016
          ..strokeCap = StrokeCap.round
          ..color = ink.stamp.withValues(alpha: .55),
      );
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.state != state || old.ink != ink;
}
