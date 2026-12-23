import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../services/sound_service.dart';

/// ClearLane's official "Liquid Lanes" opening sequence (Option C):
/// - First cold launch of every local calendar day: Full 3.8s cinematic sequence.
/// - Subsequent cold launches on the same day: Snappy 1.4s fast-cut.
/// - Respects Android Accessibility `disableAnimations` and supports tap-to-skip.
/// - Glides the crystallized 3D emblem directly into the Home Hub's top brand icon.
class LiquidLanesOpening extends StatefulWidget {
  final ClearLaneTheme theme;
  final bool isFullDaily;
  final VoidCallback onComplete;

  static const Duration fullDailyDuration = Duration(milliseconds: 3800);
  static const Duration shortRepeatDuration = Duration(milliseconds: 1400);

  const LiquidLanesOpening({
    super.key,
    required this.theme,
    required this.isFullDaily,
    required this.onComplete,
  });

  @override
  State<LiquidLanesOpening> createState() => _LiquidLanesOpeningState();
}

class _LiquidLanesOpeningState extends State<LiquidLanesOpening>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _completed = false;
  bool _playedBeat1 = false;
  bool _playedBeat2 = false;
  bool _playedBeat3 = false;
  bool _checkedReducedMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.isFullDaily
          ? LiquidLanesOpening.fullDailyDuration
          : LiquidLanesOpening.shortRepeatDuration,
    );

    _controller.addListener(_onTick);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _finish();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checkedReducedMotion) return;
    _checkedReducedMotion = true;

    // Best practice & Google Accessibility compliance: respect OS "Remove animations"
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disableAnimations) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
      return;
    }

    _controller.forward();
  }

  void _onTick() {
    final t = _controller.value;
    if (!_playedBeat1 && t >= 0.04) {
      _playedBeat1 = true;
      SoundService.instance.playTapLaunch();
    }
    if (!_playedBeat2 && t >= 0.36) {
      _playedBeat2 = true;
      if (widget.isFullDaily) {
        SoundService.instance.playComboChime(4);
      } else {
        SoundService.instance.playComboChime(5);
      }
    }
    if (!_playedBeat3 && t >= 0.68) {
      _playedBeat3 = true;
      if (widget.isFullDaily) {
        SoundService.instance.playGateComplete();
      } else {
        SoundService.instance.playComboChime(7);
      }
    }
  }

  void _finish() {
    if (_completed) return;
    _completed = true;
    _controller.stop();
    if (mounted) {
      widget.onComplete();
    }
  }

  void _handleTapSkip() {
    // Allow instant tap-to-skip after initial 350ms so accidental launch taps don't skip
    final elapsedMs = _controller.value *
        (widget.isFullDaily
            ? LiquidLanesOpening.fullDailyDuration.inMilliseconds
            : LiquidLanesOpening.shortRepeatDuration.inMilliseconds);
    if (elapsedMs >= 350) {
      _finish();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return GestureDetector(
      key: const ValueKey('liquid_lanes_opening'),
      behavior: HitTestBehavior.opaque,
      onTap: _handleTapSkip,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          return CustomPaint(
            painter: _LiquidLanesPainter(
              theme: widget.theme,
              progress: _controller.value,
              isFullDaily: widget.isFullDaily,
              safePadding: media.padding,
              isRtl: isRtl,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _LiquidLanesPainter extends CustomPainter {
  final ClearLaneTheme theme;
  final double progress;
  final bool isFullDaily;
  final EdgeInsets safePadding;
  final bool isRtl;

  const _LiquidLanesPainter({
    required this.theme,
    required this.progress,
    required this.isFullDaily,
    required this.safePadding,
    required this.isRtl,
  });

  double _seg(double start, double end) {
    if (progress <= start) return 0.0;
    if (progress >= end) return 1.0;
    return (progress - start) / (end - start);
  }

  double _easeOutCubic(double t) => 1.0 - pow(1.0 - t, 3).toDouble();

  double _easeInOutCubic(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3).toDouble() / 2;

  double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1.0;
    return 1.0 + c3 * pow(t - 1.0, 3).toDouble() + c1 * pow(t - 1.0, 2).toDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.45);

    // Phase timing windows:
    // Full 3.8s: Lanes (0.00..0.38) -> Crystallize + Title (0.34..0.72) -> Glide to Home (0.72..1.00)
    // Short 1.4s: Lanes (0.00..0.40) -> Crystallize (0.34..0.62) -> Glide to Home (0.62..1.00)
    final glideStart = isFullDaily ? 0.72 : 0.62;
    final glideT = _easeInOutCubic(_seg(glideStart, 0.98));

    // 1. Backdrop fades out smoothly as emblem glides onto Home Hub
    final bgAlpha = ((1.0 - _seg(glideStart + 0.04, 0.96)) * 255)
        .round()
        .clamp(0, 255);
    if (bgAlpha > 0) {
      final bgRect = Offset.zero & size;
      canvas.drawRect(
        bgRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.bgTop.withAlpha(bgAlpha),
              theme.bgBottom.withAlpha(bgAlpha),
            ],
          ).createShader(bgRect),
      );

      // Subtle animated glowing grid lines
      final gridFade = (1.0 - _seg(glideStart, 0.90)) * (0.4 + 0.6 * _seg(0.0, 0.25));
      final gridAlpha = (gridFade * (theme.isDark ? 34 : 22)).round().clamp(0, 255);
      if (gridAlpha > 0) {
        final gp = Paint()
          ..color = theme.accent.withAlpha(gridAlpha)
          ..strokeWidth = 1.0;
        const step = 42.0;
        for (double x = center.dx % step; x < w; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, h), gp);
        }
        for (double y = center.dy % step; y < h; y += step) {
          canvas.drawLine(Offset(0, y), Offset(w, y), gp);
        }
      }

      // Soft central ambient cyan/gold halo swelling on crystallization
      final haloT = _easeOutCubic(_seg(0.24, 0.56)) * (1.0 - glideT);
      if (haloT > 0.01) {
        final rad = min(w, h) * (0.36 + 0.14 * haloT);
        canvas.drawCircle(
          center,
          rad,
          Paint()
            ..shader = RadialGradient(
              colors: [
                theme.accent.withAlpha((85 * haloT).round()),
                theme.secondaryAccent.withAlpha((32 * haloT).round()),
                Colors.transparent,
              ],
              stops: const [0.0, 0.52, 1.0],
            ).createShader(Rect.fromCircle(center: center, radius: rad)),
        );
      }
    }

    // 2. Four Liquid Light Ribbons racing along lanes into center
    final laneIn = _easeOutCubic(_seg(0.0, 0.40));
    final laneOut = _seg(0.38, 0.58);
    if (laneIn > 0 && laneOut < 1.0) {
      final alphaMul = (1.0 - laneOut).clamp(0.0, 1.0);
      final lanes = [
        (Offset(-40, center.dy - 14), const Color(0xFF38E8D8), 0.00),
        (Offset(w + 40, center.dy + 14), const Color(0xFFFFCF40), 0.04),
        (Offset(center.dx - 14, -40), const Color(0xFFFF595E), 0.08),
        (Offset(center.dx + 14, h + 40), const Color(0xFF2EC4B6), 0.10),
      ];
      for (final lane in lanes) {
        final lt = _easeOutCubic(
          ((laneIn - lane.$3) / (1.0 - lane.$3)).clamp(0.0, 1.0),
        );
        if (lt <= 0.01) continue;
        final start = lane.$1;
        final head = Offset.lerp(start, center, lt)!;
        final tailFrac = max(0.0, lt - 0.48);
        final tail = Offset.lerp(start, center, tailFrac)!;

        // Outer soft directional glow beam (works cleanly in all 4 axes)
        if ((head - tail).distance > 1.0) {
          canvas.drawLine(
            tail,
            head,
            Paint()
              ..shader = ui.Gradient.linear(
                tail,
                head,
                [
                  lane.$2.withAlpha(0),
                  lane.$2.withAlpha((135 * alphaMul).round()),
                ],
              )
              ..strokeWidth = 14.0
              ..strokeCap = StrokeCap.round,
          );
        }
        // Bright white-tinted liquid core
        canvas.drawLine(
          Offset.lerp(tail, head, 0.25)!,
          head,
          Paint()
            ..color = Colors.white.withAlpha((215 * alphaMul).round())
            ..strokeWidth = 4.2
            ..strokeCap = StrokeCap.round,
        );
        // Leading light orb
        canvas.drawCircle(
          head,
          5.5,
          Paint()..color = Colors.white.withAlpha((235 * alphaMul).round()),
        );
      }
    }

    // 3. Shockwave Crystallization Ring + Sparkle Burst
    final ringT = _seg(0.34, 0.64);
    if (ringT > 0.0 && ringT < 1.0) {
      final eased = _easeOutCubic(ringT);
      final fade = (1.0 - ringT).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        36 + eased * min(w, h) * 0.34,
        Paint()
          ..color = const Color(0xFF38E8D8).withAlpha((195 * fade).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.5, 5.5 * fade),
      );
      canvas.drawCircle(
        center,
        24 + eased * min(w, h) * 0.22,
        Paint()
          ..color = const Color(0xFFFFCF40).withAlpha((165 * fade).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.0, 3.5 * fade),
      );

      // 10 crisp sparkle diamonds bursting radially
      for (var i = 0; i < 10; i++) {
        final ang = (i * pi * 2 / 10) + 0.3;
        final dist = 48 + eased * (92 + (i % 3) * 26);
        final sp = Offset(center.dx + cos(ang) * dist, center.dy + sin(ang) * dist);
        final r = (7.5 - i % 3) * fade;
        final col = i.isEven
            ? const Color(0xFFFFDF6B).withAlpha((245 * fade).round())
            : const Color(0xFF5CF6E8).withAlpha((235 * fade).round());
        _drawSparkle(canvas, sp, r, col);
      }
    }

    // 4. Crystallized 3D ClearLane Emblem — scales & glides seamlessly into
    //    the Home Hub's top 42x42 badge (left: 16, top: safeTop + 12; mirrored in RTL!)
    final emblemIn = _seg(0.32, 0.50);
    if (emblemIn > 0.0) {
      final popScale = _easeOutBack(emblemIn).clamp(0.0, 1.15);
      final targetX = isRtl
          ? (w - safePadding.right - 16.0 - 21.0)
          : (safePadding.left + 16.0 + 21.0);
      final targetY = safePadding.top + 12.0 + 21.0;
      final targetPos = Offset(targetX, targetY);

      // Gentle upward arc control point during glide
      final ctrl = Offset(
        (center.dx + targetPos.dx) * 0.5,
        min(center.dy, targetPos.dy) - 24,
      );
      final u = 1.0 - glideT;
      final emblemPos = Offset(
        u * u * center.dx + 2 * u * glideT * ctrl.dx + glideT * glideT * targetPos.dx,
        u * u * center.dy + 2 * u * glideT * ctrl.dy + glideT * glideT * targetPos.dy,
      );

      final heroSize = 104.0 * popScale;
      final curSize = heroSize + (42.0 - heroSize) * glideT;
      final emblemAlpha = ((1.0 - _seg(0.95, 1.0)) * 255).round().clamp(0, 255);

      _draw3DEmblem(
        canvas,
        center: emblemPos,
        size: curSize,
        alpha: emblemAlpha,
        sheenPhase: _seg(0.46, 0.72),
      );
    }

    // 5. Full Daily Opening Title Reveal ("ClearLane" / "ARROW JAM PUZZLE")
    if (isFullDaily) {
      final titleIn = _easeOutCubic(_seg(0.42, 0.58));
      final titleOut = 1.0 - _seg(0.70, 0.84);
      final titleAlpha = (titleIn * titleOut * 255).round().clamp(0, 255);
      if (titleAlpha > 2) {
        final dy = (1.0 - titleIn) * 18.0;
        final titleY = center.dy + 74.0 + dy;

        final tp = TextPainter(
          text: TextSpan(
            text: 'ClearLane',
            style: TextStyle(
              fontFamily: 'Lato',
              fontSize: 38,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              color: theme.textPrimary.withAlpha(titleAlpha),
              shadows: [
                Shadow(
                  color: const Color(0xFFD99512).withAlpha((titleAlpha * 0.85).round()),
                  offset: const Offset(0, 3.2),
                  blurRadius: 0,
                ),
                Shadow(
                  color: Colors.black.withAlpha((titleAlpha * 0.45).round()),
                  offset: const Offset(0, 7),
                  blurRadius: 12,
                ),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: w - 32);
        tp.paint(canvas, Offset((w - tp.width) / 2, titleY));

        final subTp = TextPainter(
          text: TextSpan(
            text: 'ARROW JAM PUZZLE',
            style: TextStyle(
              fontFamily: 'Lato',
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 3.8,
              color: theme.secondaryAccent.withAlpha(titleAlpha),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: w - 32);
        subTp.paint(canvas, Offset((w - subTp.width) / 2, titleY + tp.height + 6));
      }
    }
  }

  void _draw3DEmblem(
    Canvas canvas, {
    required Offset center,
    required double size,
    required int alpha,
    required double sheenPhase,
  }) {
    if (size <= 2 || alpha <= 0) return;
    final rect = Rect.fromCenter(center: center, width: size, height: size);
    final radius = Radius.circular(size * 0.30);
    final rrect = RRect.fromRectAndRadius(rect, radius);
    final depth = size * 0.09;

    // Soft cyan drop glow
    canvas.drawRRect(
      rrect.shift(Offset(0, depth + 2)),
      Paint()..color = const Color(0xFF0A4B78).withAlpha((alpha * 0.85).round()),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF4BF2E2).withAlpha(alpha),
            const Color(0xFF1982C4).withAlpha(alpha),
          ],
        ).createShader(rect),
    );

    // Top glass highlight bar
    final sheenRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        rect.left + size * 0.12,
        rect.top + size * 0.08,
        size * 0.76,
        size * 0.22,
      ),
      Radius.circular(size * 0.14),
    );
    canvas.drawRRect(
      sheenRect,
      Paint()..color = Colors.white.withAlpha((alpha * 0.28).round()),
    );

    // Sweeping specular glass glint
    if (sheenPhase > 0.0 && sheenPhase < 1.0) {
      canvas.save();
      canvas.clipRRect(rrect);
      final gx = rect.left - size * 0.35 + sheenPhase * size * 1.7;
      canvas.drawLine(
        Offset(gx, rect.top - 8),
        Offset(gx - size * 0.35, rect.bottom + 8),
        Paint()
          ..color = Colors.white.withAlpha((alpha * 0.42).round())
          ..strokeWidth = size * 0.18,
      );
      canvas.restore();
    }

    // Crisp rim border
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white.withAlpha((alpha * 0.55).round())
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.2, size * 0.032),
    );

    // Bold White Launching Arrow inside the Emblem (matches Home Hub badge 1:1!)
    final s = size * 0.27;
    final arrowPath = Path()
      ..moveTo(center.dx - s * 0.88, center.dy - s * 0.32)
      ..lineTo(center.dx + s * 0.02, center.dy - s * 0.32)
      ..lineTo(center.dx + s * 0.02, center.dy - s * 0.82)
      ..lineTo(center.dx + s * 0.96, center.dy)
      ..lineTo(center.dx + s * 0.02, center.dy + s * 0.82)
      ..lineTo(center.dx + s * 0.02, center.dy + s * 0.32)
      ..lineTo(center.dx - s * 0.88, center.dy + s * 0.32)
      ..close();
    canvas.drawPath(
      arrowPath.shift(Offset(0, size * 0.025)),
      Paint()..color = Colors.black.withAlpha((alpha * 0.24).round()),
    );
    canvas.drawPath(
      arrowPath,
      Paint()..color = Colors.white.withAlpha(alpha),
    );
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    if (r <= 0.5) return;
    final ri = r * 0.28;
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
  bool shouldRepaint(covariant _LiquidLanesPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.theme.id != theme.id ||
        oldDelegate.isFullDaily != isFullDaily;
  }
}
