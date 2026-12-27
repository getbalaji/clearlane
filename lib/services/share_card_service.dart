import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme_catalog.dart';
import '../game/models.dart';

class ShareCardService {
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.balaji.clearlane';

  /// Renders a vibrant 1080x1350 PNG poster card directly using dart:ui Canvas.
  /// Works reliably offline and bakes key stats right into the image so social
  /// apps that strip external captions (like Facebook/Instagram) still show the
  /// full branded ClearLane challenge card.
  static Future<Uint8List> renderSharePosterPng({
    required ClearLaneTheme theme,
    required String headline,
    required String subtitle,
    required String statLine,
    required String badgeLine,
    int? stars,
    bool isGenius = false,
  }) async {
    const double w = 1080;
    const double h = 1350;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

    // 1. Vibrant Gradient Backdrop
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.bgTop, theme.bgBottom],
        ).createShader(const Rect.fromLTWH(0, 0, w, h)),
    );

    // Ambient radial glows
    canvas.drawCircle(
      const Offset(w * 0.84, h * 0.14),
      460,
      Paint()
        ..shader = RadialGradient(
          colors: [theme.glowColor.withAlpha(90), theme.glowColor.withAlpha(0)],
        ).createShader(Rect.fromCircle(center: const Offset(w * 0.84, h * 0.14), radius: 460)),
    );
    canvas.drawCircle(
      const Offset(w * 0.18, h * 0.86),
      440,
      Paint()
        ..shader = RadialGradient(
          colors: [
            theme.secondaryAccent.withAlpha(70),
            theme.secondaryAccent.withAlpha(0),
          ],
        ).createShader(Rect.fromCircle(center: const Offset(w * 0.18, h * 0.86), radius: 440)),
    );

    // Outer frame border
    final outerRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(44, 44, w - 88, h - 88),
      const Radius.circular(56),
    );
    canvas.drawRRect(
      outerRRect,
      Paint()
        ..color = theme.accent.withAlpha(110)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    // 2. Brand Header Badge
    _drawCenteredText(
      canvas,
      text: 'CLEARLANE',
      y: 100,
      maxWidth: w - 140,
      style: TextStyle(
        fontSize: 78,
        fontWeight: FontWeight.w900,
        letterSpacing: 4,
        color: theme.textPrimary,
        shadows: [
          Shadow(
            color: Colors.black.withAlpha(110),
            offset: const Offset(0, 6),
            blurRadius: 14,
          ),
        ],
      ),
    );
    _drawCenteredText(
      canvas,
      text: 'ARROW JAM PUZZLE',
      y: 192,
      maxWidth: w - 140,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: 6,
        color: theme.accent,
      ),
    );

    // 3. Stylized Mini 3D ClearLane Board Illustration (Centerpiece!)
    _drawStylizedMiniBoard(canvas, theme, topY: 270, boardSize: 470);

    // 4. Optional 5-Star Arc (for Victory / Daily Share Cards)
    double curY = 780;
    if (stars != null) {
      final starText = List.generate(5, (i) => i < stars ? '★' : '☆').join(' ');
      _drawCenteredText(
        canvas,
        text: isGenius ? '$starText  👑' : starText,
        y: curY,
        maxWidth: w - 140,
        style: const TextStyle(
          fontSize: 64,
          fontWeight: FontWeight.w900,
          color: Color(0xFFFFCF40),
        ),
      );
      curY += 84;
    }

    // 5. Headline & Stats Card
    final statsCard = RRect.fromRectAndRadius(
      Rect.fromLTWH(96, curY, w - 192, stars != null ? 265 : 320),
      const Radius.circular(36),
    );
    canvas.drawRRect(
      statsCard,
      Paint()..color = theme.cardBg.withAlpha(230),
    );
    canvas.drawRRect(
      statsCard,
      Paint()
        ..color = theme.secondaryAccent.withAlpha(135)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );

    _drawCenteredText(
      canvas,
      text: headline,
      y: curY + 32,
      maxWidth: w - 240,
      style: TextStyle(
        fontSize: 48,
        fontWeight: FontWeight.w900,
        color: theme.textPrimary,
      ),
    );
    _drawCenteredText(
      canvas,
      text: statLine,
      y: curY + 106,
      maxWidth: w - 240,
      style: TextStyle(
        fontSize: 38,
        fontWeight: FontWeight.w900,
        color: theme.secondaryAccent,
      ),
    );
    _drawCenteredText(
      canvas,
      text: subtitle,
      y: curY + 174,
      maxWidth: w - 240,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: theme.textMuted,
      ),
    );

    // 6. Bottom Call-to-Action Pill
    final ctaRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(180, h - 186, w - 360, 88),
      const Radius.circular(44),
    );
    canvas.drawRRect(
      ctaRect,
      Paint()
        ..shader = LinearGradient(
          colors: [theme.accent, theme.secondaryAccent],
        ).createShader(ctaRect.outerRect),
    );
    _drawCenteredText(
      canvas,
      text: badgeLine,
      y: h - 164,
      maxWidth: w - 400,
      style: const TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w900,
        color: Color(0xFF0A141A),
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      throw StateError('Failed to encode ClearLane share poster PNG.');
    }
    return byteData.buffer.asUint8List();
  }

  static void _drawStylizedMiniBoard(
    Canvas canvas,
    ClearLaneTheme theme, {
    required double topY,
    required double boardSize,
  }) {
    const double centerX = 540;
    final double left = centerX - boardSize / 2;

    // Top 3 Mini Exit Gates
    final gateColors = [
      ArrowColor.coral.color,
      ArrowColor.emerald.color,
      ArrowColor.amber.color,
    ];
    for (var i = 0; i < 3; i++) {
      final gx = centerX + (i - 1) * 145.0;
      final isActive = i == 0;
      final gw = isActive ? 132.0 : 98.0;
      final gh = isActive ? 48.0 : 36.0;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(gx, topY - 34), width: gw, height: gh),
        const Radius.circular(18),
      );
      canvas.drawRRect(
        rrect,
        Paint()..color = gateColors[i].withAlpha(isActive ? 255 : 160),
      );
      if (isActive) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4,
        );
      }
      for (var d = -1; d <= 1; d++) {
        canvas.drawCircle(
          Offset(gx + d * 24.0, topY - 34),
          isActive ? 8 : 6,
          Paint()..color = d <= 0 && isActive ? Colors.white : Colors.white.withAlpha(110),
        );
      }
    }

    // Board Tray
    final tray = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, topY + 12, boardSize, boardSize),
      const Radius.circular(42),
    );
    canvas.drawRRect(
      tray.shift(const Offset(0, 12)),
      Paint()..color = Colors.black.withAlpha(105),
    );
    canvas.drawRRect(tray, Paint()..color = theme.boardBg);
    canvas.drawRRect(
      tray,
      Paint()
        ..color = theme.accent.withAlpha(110)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );

    // 4x4 Stylized 3D Arrows with one launching rocket beam!
    const cell = 102.0;
    final gridLeft = centerX - cell * 2;
    final gridTop = topY + 12 + (boardSize - cell * 4) / 2;
    final slotPaint = Paint()..color = theme.slotBg;

    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        final cx = gridLeft + (c + 0.5) * cell;
        final cy = gridTop + (r + 0.5) * cell;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: 86, height: 86),
            const Radius.circular(18),
          ),
          slotPaint,
        );
      }
    }

    // Launching lane glow on row 0
    canvas.drawLine(
      Offset(gridLeft + cell * 1.5, gridTop + cell * 0.5),
      Offset(left + boardSize + 40, gridTop + cell * 0.5),
      Paint()
        ..color = ArrowColor.coral.color.withAlpha(140)
        ..strokeWidth = 34
        ..strokeCap = StrokeCap.round,
    );

    const tiles = [
      (0, 2, ArrowColor.coral, 0.0),
      (0, 0, ArrowColor.ocean, -pi / 2),
      (1, 0, ArrowColor.emerald, pi),
      (1, 1, ArrowColor.amber, 0.0),
      (1, 2, ArrowColor.violet, pi / 2),
      (1, 3, ArrowColor.coral, 0.0),
      (2, 0, ArrowColor.tangerine, -pi / 2),
      (2, 2, ArrowColor.emerald, 0.0),
      (2, 3, ArrowColor.ocean, pi / 2),
      (3, 1, ArrowColor.amber, pi),
      (3, 2, ArrowColor.violet, pi / 2),
      (3, 3, ArrowColor.tangerine, 0.0),
    ];

    for (final tile in tiles) {
      final cx = gridLeft + (tile.$2 + 0.5) * cell;
      final cy = gridTop + (tile.$1 + 0.5) * cell;
      _drawPosterKeycap(canvas, Offset(cx, cy), 84, tile.$3.color, tile.$4);
    }
  }

  static void _drawPosterKeycap(
    Canvas canvas,
    Offset center,
    double size,
    Color base,
    double angle,
  ) {
    final rect = Rect.fromCenter(center: center, width: size, height: size - 6);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(18));
    final darker = HSLColor.fromColor(base)
        .withLightness((HSLColor.fromColor(base).lightness - 0.22).clamp(0.0, 1.0))
        .toColor();
    final lighter = HSLColor.fromColor(base)
        .withLightness((HSLColor.fromColor(base).lightness + 0.14).clamp(0.0, 1.0))
        .toColor();

    canvas.drawRRect(rrect.shift(const Offset(0, 7)), Paint()..color = darker);
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [lighter, base],
        ).createShader(rect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left + 10, rect.top + 6, size - 20, 16),
        const Radius.circular(10),
      ),
      Paint()..color = Colors.white.withAlpha(65),
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final s = size * 0.27;
    final p = Path()
      ..moveTo(-s * 0.9, -s * 0.34)
      ..lineTo(0, -s * 0.34)
      ..lineTo(0, -s * 0.82)
      ..lineTo(s * 0.95, 0)
      ..lineTo(0, s * 0.82)
      ..lineTo(0, s * 0.34)
      ..lineTo(-s * 0.9, s * 0.34)
      ..close();
    canvas.drawPath(p, Paint()..color = Colors.white);
    canvas.restore();
  }

  static void _drawCenteredText(
    Canvas canvas, {
    required String text,
    required double y,
    required double maxWidth,
    required TextStyle style,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      maxLines: 2,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, Offset((1080 - tp.width) / 2, y));
  }

  /// Generates the branded PNG poster and opens Android/iOS native Share Sheet
  /// (WhatsApp, Telegram, Facebook, Instagram, Pinterest, Reddit, Gmail, etc.).
  static Future<bool> sharePosterCard({
    required BuildContext context,
    required ClearLaneTheme theme,
    required String headline,
    required String subtitle,
    required String statLine,
    required String badgeLine,
    required String caption,
    int? stars,
    bool isGenius = false,
    String? shareTitle,
    String fileName = 'clearlane_challenge.png',
  }) async {
    final pngBytes = await renderSharePosterPng(
      theme: theme,
      headline: headline,
      subtitle: subtitle,
      statLine: statLine,
      badgeLine: badgeLine,
      stars: stars,
      isGenius: isGenius,
    );

    Rect origin = const Rect.fromLTWH(0, 0, 1, 1);
    final renderBox = context.findRenderObject();
    if (renderBox is RenderBox && renderBox.hasSize) {
      origin = renderBox.localToGlobal(Offset.zero) & renderBox.size;
      if (origin.width <= 0 || origin.height <= 0) {
        origin = const Rect.fromLTWH(0, 0, 1, 1);
      }
    }

    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(pngBytes, mimeType: 'image/png')],
        fileNameOverrides: [fileName],
        text: caption,
        subject: 'ClearLane: Arrow Jam Puzzle',
        title: shareTitle ?? 'Share ClearLane',
        sharePositionOrigin: origin,
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }
}
