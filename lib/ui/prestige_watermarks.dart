import 'dart:math';
import 'package:flutter/material.dart';

enum PrestigeWatermarkKind { none, geniusCrown, fiveStarCrest }

enum PrestigeWatermarkSurface { winModal, scoreboardRow, stageTile }

/// Foreground translucent golden vector watermark rendered via `IgnorePointer`
/// on top of Win Modal cards, Scoreboard rows, and older Stage Selector tiles:
/// - GENIUS clears (`YOU < GOAL`): Huge sculptural Royal Golden Crown.
/// - 5-Star clears (non-Genius `5★`): Sculptural Radiant 5-Point Star Crest.
/// - Uses Luminous Gold (`BlendMode.screen`) on dark themes and warm antique
///   gold (`BlendMode.multiply`) on light themes (~20% opacity).
/// - Uses a finite 1.2s entrance sheen on the Win Modal (never an infinite
///   loop) and honors `MediaQuery.disableAnimations`.
class PrestigeWatermarkOverlay extends StatefulWidget {
  final PrestigeWatermarkKind kind;
  final PrestigeWatermarkSurface surface;
  final bool isDark;
  final double opacity;

  const PrestigeWatermarkOverlay({
    super.key,
    required this.kind,
    required this.surface,
    required this.isDark,
    this.opacity = 0.20,
  });

  @override
  State<PrestigeWatermarkOverlay> createState() =>
      _PrestigeWatermarkOverlayState();
}

class _PrestigeWatermarkOverlayState extends State<PrestigeWatermarkOverlay>
    with SingleTickerProviderStateMixin {
  AnimationController? _shimmerCtrl;
  bool _startedShimmer = false;

  @override
  void initState() {
    super.initState();
    if (widget.surface == PrestigeWatermarkSurface.winModal &&
        widget.kind != PrestigeWatermarkKind.none) {
      _shimmerCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1200),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shimmerCtrl != null && !_startedShimmer) {
      _startedShimmer = true;
      final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (reduce) {
        _shimmerCtrl!.value = 1.0;
      } else {
        _shimmerCtrl!.forward();
      }
    }
  }

  @override
  void dispose() {
    _shimmerCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == PrestigeWatermarkKind.none) {
      return const SizedBox.shrink();
    }

    Widget paintBox(double shimmerPhase) {
      return IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _PrestigeWatermarkPainter(
              kind: widget.kind,
              surface: widget.surface,
              isDark: widget.isDark,
              opacity: widget.opacity,
              shimmerPhase: shimmerPhase,
            ),
            size: Size.infinite,
          ),
        ),
      );
    }

    if (_shimmerCtrl == null) {
      return paintBox(1.0);
    }

    return AnimatedBuilder(
      animation: _shimmerCtrl!,
      builder: (_, __) => paintBox(_shimmerCtrl!.value),
    );
  }
}

class _PrestigeWatermarkPainter extends CustomPainter {
  final PrestigeWatermarkKind kind;
  final PrestigeWatermarkSurface surface;
  final bool isDark;
  final double opacity;
  final double shimmerPhase;

  const _PrestigeWatermarkPainter({
    required this.kind,
    required this.surface,
    required this.isDark,
    required this.opacity,
    required this.shimmerPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 4 || size.height <= 4) return;
    final bounds = Offset.zero & size;

    final effectiveOpacity = switch (surface) {
      PrestigeWatermarkSurface.winModal => opacity.clamp(0.08, 0.38),
      PrestigeWatermarkSurface.scoreboardRow =>
        (opacity * (isDark ? 0.95 : 0.85)).clamp(0.10, 0.30),
      PrestigeWatermarkSurface.stageTile =>
        (opacity * (isDark ? 1.10 : 0.95)).clamp(0.12, 0.30),
    };

    // Composite the entire golden emblem into one isolated layer so overlapping
    // facets never double-brighten, then blend cleanly onto the foreground!
    final layerPaint = Paint()
      ..color = Color.fromRGBO(255, 255, 255, effectiveOpacity)
      ..blendMode = isDark ? BlendMode.screen : BlendMode.multiply;

    canvas.saveLayer(bounds, layerPaint);

    switch (kind) {
      case PrestigeWatermarkKind.none:
        break;
      case PrestigeWatermarkKind.geniusCrown:
        _paintRoyalCrown(canvas, size);
      case PrestigeWatermarkKind.fiveStarCrest:
        _paintRadiantStar(canvas, size);
    }

    // Subtle entrance diagonal golden sheen sweep on Win Modal (plays once)
    if (surface == PrestigeWatermarkSurface.winModal &&
        shimmerPhase > 0.02 &&
        shimmerPhase < 0.98) {
      final gx = -size.width * 0.4 + shimmerPhase * (size.width * 1.8);
      final sheenAlpha = (sin(shimmerPhase * pi) * 140).round().clamp(0, 160);
      canvas.drawLine(
        Offset(gx, -20),
        Offset(gx - size.height * 0.35, size.height + 20),
        Paint()
          ..color = const Color(0xFFFFF8D6).withAlpha(sheenAlpha)
          ..strokeWidth = size.width * 0.16,
      );
    }

    canvas.restore();
  }

  List<Color> get _goldStops => isDark
      ? const [
          Color(0xFFFFF8CC),
          Color(0xFFFFD84D),
          Color(0xFFF59E0B),
          Color(0xFFB45309),
        ]
      : const [
          Color(0xFFD97706),
          Color(0xFFB45309),
          Color(0xFF92400E),
          Color(0xFF78350F),
        ];

  Color get _rimColor =>
      isDark ? const Color(0xFFFFFBEB) : const Color(0xFF92400E);

  void _paintRoyalCrown(Canvas canvas, Size size) {
    late final Offset center;
    late final double w;
    late final double h;

    switch (surface) {
      case PrestigeWatermarkSurface.winModal:
        w = min(size.width * 0.88, 340.0);
        h = w * 0.66;
        center = Offset(size.width * 0.50, size.height * 0.44);
      case PrestigeWatermarkSurface.scoreboardRow:
        h = size.height * 0.88;
        w = h * 1.48;
        center = Offset(size.width * 0.72, size.height * 0.52);
      case PrestigeWatermarkSurface.stageTile:
        w = size.width * 0.80;
        h = w * 0.68;
        center = Offset(size.width * 0.50, size.height * 0.52);
    }

    final left = center.dx - w / 2;
    final top = center.dy - h / 2;
    final rect = Rect.fromLTWH(left, top, w, h);

    // Soft radial golden bloom on Win Modal
    if (surface == PrestigeWatermarkSurface.winModal) {
      final auraR = w * 0.68;
      canvas.drawCircle(
        center,
        auraR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD84D).withAlpha(isDark ? 125 : 70),
              const Color(0xFFF59E0B).withAlpha(isDark ? 45 : 22),
              Colors.transparent,
            ],
            stops: const [0.0, 0.52, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: auraR)),
      );
    }

    // Rear shaded inner crown peaks for 3D sculptural depth
    final rearPath = Path()
      ..moveTo(left + w * 0.16, top + h * 0.72)
      ..lineTo(left + w * 0.31, top + h * 0.25)
      ..lineTo(left + w * 0.45, top + h * 0.54)
      ..lineTo(left + w * 0.55, top + h * 0.54)
      ..lineTo(left + w * 0.69, top + h * 0.25)
      ..lineTo(left + w * 0.84, top + h * 0.72)
      ..close();
    canvas.drawPath(
      rearPath,
      Paint()
        ..color = (isDark ? const Color(0xFFD97706) : const Color(0xFF78350F))
            .withAlpha(165),
    );

    // Main 3-spire royal crown silhouette
    final crownBody = Path()
      ..moveTo(left + w * 0.11, top + h * 0.74)
      ..lineTo(left + w * 0.06, top + h * 0.24)
      ..lineTo(left + w * 0.30, top + h * 0.50)
      ..lineTo(left + w * 0.50, top + h * 0.12)
      ..lineTo(left + w * 0.70, top + h * 0.50)
      ..lineTo(left + w * 0.94, top + h * 0.24)
      ..lineTo(left + w * 0.89, top + h * 0.74)
      ..close();

    canvas.drawPath(
      crownBody,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _goldStops,
        ).createShader(rect),
    );

    // Left sunlit facet on center spire for crisp metallic bevel
    final centerFacet = Path()
      ..moveTo(left + w * 0.50, top + h * 0.12)
      ..lineTo(left + w * 0.30, top + h * 0.50)
      ..lineTo(left + w * 0.50, top + h * 0.74)
      ..close();
    canvas.drawPath(
      centerFacet,
      Paint()
        ..color =
            (isDark ? const Color(0xFFFFFBEB) : const Color(0xFFF59E0B))
                .withAlpha(90),
    );

    // Crisp rim outline around crown body
    canvas.drawPath(
      crownBody,
      Paint()
        ..color = _rimColor.withAlpha(210)
        ..style = PaintingStyle.stroke
        ..strokeWidth = surface == PrestigeWatermarkSurface.winModal ? 2.2 : 1.1
        ..strokeJoin = StrokeJoin.round,
    );

    // Sculpted curved base headband
    final bandRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left + w * 0.10, top + h * 0.74, w * 0.80, h * 0.16),
      Radius.circular(h * 0.08),
    );
    canvas.drawRRect(
      bandRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_goldStops[0], _goldStops[2]],
        ).createShader(bandRect.outerRect),
    );
    canvas.drawRRect(
      bandRect,
      Paint()
        ..color = _rimColor.withAlpha(205)
        ..style = PaintingStyle.stroke
        ..strokeWidth = surface == PrestigeWatermarkSurface.winModal ? 1.8 : 0.9,
    );

    // 3 Spire tip royal pearls/orbs
    final orbR = max(2.2, w * 0.045);
    final tips = [
      Offset(left + w * 0.06, top + h * 0.21),
      Offset(left + w * 0.50, top + h * 0.09),
      Offset(left + w * 0.94, top + h * 0.21),
    ];
    for (var i = 0; i < tips.length; i++) {
      final r = i == 1 ? orbR * 1.24 : orbR;
      canvas.drawCircle(
        tips[i],
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.3),
            colors: [_goldStops[0], _goldStops[2]],
          ).createShader(Rect.fromCircle(center: tips[i], radius: r)),
      );
      canvas.drawCircle(
        tips[i],
        r,
        Paint()
          ..color = _rimColor.withAlpha(215)
          ..style = PaintingStyle.stroke
          ..strokeWidth = surface == PrestigeWatermarkSurface.winModal ? 1.5 : 0.8,
      );
    }

    // Center headband diamond jewel inlay
    final jx = left + w * 0.50;
    final jy = top + h * 0.82;
    final jr = max(2.0, h * 0.055);
    final jewel = Path()
      ..moveTo(jx, jy - jr)
      ..lineTo(jx + jr * 1.15, jy)
      ..lineTo(jx, jy + jr)
      ..lineTo(jx - jr * 1.15, jy)
      ..close();
    canvas.drawPath(jewel, Paint()..color = _rimColor.withAlpha(225));
  }

  void _paintRadiantStar(Canvas canvas, Size size) {
    late final Offset center;
    late final double outerR;

    switch (surface) {
      case PrestigeWatermarkSurface.winModal:
        outerR = min(size.width * 0.43, 162.0);
        center = Offset(size.width * 0.50, size.height * 0.45);
      case PrestigeWatermarkSurface.scoreboardRow:
        outerR = size.height * 0.52;
        center = Offset(size.width * 0.72, size.height * 0.50);
      case PrestigeWatermarkSurface.stageTile:
        outerR = min(size.width, size.height) * 0.40;
        center = Offset(size.width * 0.50, size.height * 0.50);
    }

    final innerR = outerR * 0.43;

    // Soft radial golden aura + delicate celestial crest ring on Win Modal
    if (surface == PrestigeWatermarkSurface.winModal) {
      canvas.drawCircle(
        center,
        outerR * 1.24,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD84D).withAlpha(isDark ? 120 : 65),
              const Color(0xFFF59E0B).withAlpha(isDark ? 42 : 20),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: outerR * 1.24)),
      );

      // Thin orbital crest halo rings
      canvas.drawCircle(
        center,
        outerR * 1.04,
        Paint()
          ..color = _rimColor.withAlpha(115)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(
        center,
        outerR * 0.88,
        Paint()
          ..color = _goldStops[1].withAlpha(95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );

      // 4 crisp accent diamond sparkles around the ring
      for (var i = 0; i < 4; i++) {
        final a = (pi / 4) + i * (pi / 2);
        final sp = Offset(
          center.dx + cos(a) * outerR * 1.04,
          center.dy + sin(a) * outerR * 1.04,
        );
        _drawSparkle(canvas, sp, outerR * 0.085, _rimColor.withAlpha(215));
      }
    }

    // Compute 10 alternating outer/inner star vertices
    final pts = <Offset>[];
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final a = -pi / 2 + i * (pi / 5);
      pts.add(Offset(center.dx + cos(a) * r, center.dy + sin(a) * r));
    }

    final starPath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      starPath.lineTo(pts[i].dx, pts[i].dy);
    }
    starPath.close();

    // Base metallic gold fill
    canvas.drawPath(
      starPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _goldStops,
        ).createShader(Rect.fromCircle(center: center, radius: outerR)),
    );

    // Sculpted 3D alternating sunlit & shaded star facets radiating from center
    for (var i = 0; i < 10; i++) {
      final p1 = pts[i];
      final p2 = pts[(i + 1) % 10];
      final facet = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
      canvas.drawPath(
        facet,
        Paint()
          ..color = i.isEven
              ? (isDark ? const Color(0xFFFFFBEB) : const Color(0xFFF59E0B))
                  .withAlpha(95)
              : (isDark ? const Color(0xFF92400E) : const Color(0xFF451A03))
                  .withAlpha(68),
      );
    }

    // Crisp rim outline
    canvas.drawPath(
      starPath,
      Paint()
        ..color = _rimColor.withAlpha(215)
        ..style = PaintingStyle.stroke
        ..strokeWidth = surface == PrestigeWatermarkSurface.winModal ? 2.2 : 1.0
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    final ri = r * 0.30;
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + ri, c.dy - ri)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + ri, c.dy + ri)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - ri, c.dy + ri)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - ri, c.dy - ri)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PrestigeWatermarkPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.surface != surface ||
        oldDelegate.isDark != isDark ||
        oldDelegate.opacity != opacity ||
        (oldDelegate.shimmerPhase - shimmerPhase).abs() > 0.01;
  }
}
