import 'dart:math';
import 'package:flutter/material.dart';

enum ThemeUnlockType { free, coins, referral, vip }

enum ThemePattern {
  dots,
  linen,
  rings,
  waves,
  diamonds,
  reeds,
  grid,
  aurora,
  weave,
  none,
}

class ClearLaneTheme {
  final String id;
  final String name;
  final bool isDark;
  final ThemeUnlockType unlockType;
  final int coinCost;
  final int? prestigeStarDiscountAt;
  final int? prestigeDiscountCost;
  final Color bgTop;
  final Color bgBottom;
  final Color glowColor;
  final Color boardBg;
  final Color slotBg;
  final Color cardBg;
  final Color accent;
  final Color secondaryAccent;
  final Color textPrimary;
  final Color textMuted;
  final ThemePattern pattern;

  const ClearLaneTheme({
    required this.id,
    required this.name,
    required this.isDark,
    required this.unlockType,
    this.coinCost = 0,
    this.prestigeStarDiscountAt,
    this.prestigeDiscountCost,
    required this.bgTop,
    required this.bgBottom,
    required this.glowColor,
    required this.boardBg,
    required this.slotBg,
    required this.cardBg,
    required this.accent,
    required this.secondaryAccent,
    required this.textPrimary,
    required this.textMuted,
    required this.pattern,
  });

  int effectiveCost(int lifetimeStars) {
    if (unlockType != ThemeUnlockType.coins) return 0;
    if (prestigeStarDiscountAt != null &&
        prestigeDiscountCost != null &&
        lifetimeStars >= prestigeStarDiscountAt!) {
      return prestigeDiscountCost!;
    }
    return coinCost;
  }
}

class ThemeCatalog {
  static const List<ClearLaneTheme> all = [
    ClearLaneTheme(
      id: 'midnight_slate',
      name: 'Midnight Slate',
      isDark: true,
      unlockType: ThemeUnlockType.free,
      bgTop: Color(0xFF0D1326),
      bgBottom: Color(0xFF17223B),
      glowColor: Color(0xFF2EC4B6),
      boardBg: Color(0xFF151C30),
      slotBg: Color(0xFF202A45),
      cardBg: Color(0xFF141B2D),
      accent: Color(0xFF6EE7D8),
      secondaryAccent: Color(0xFFFFCA3A),
      textPrimary: Color(0xFFF4F7FB),
      textMuted: Color(0xFF9BA8C2),
      pattern: ThemePattern.dots,
    ),
    ClearLaneTheme(
      id: 'daylight_linen',
      name: 'Daylight Linen',
      isDark: false,
      unlockType: ThemeUnlockType.free,
      bgTop: Color(0xFFF8F4EC),
      bgBottom: Color(0xFFE7DEC9),
      glowColor: Color(0xFF1D7C72),
      boardBg: Color(0xFFEDE6D8),
      slotBg: Color(0xFFDCD2BF),
      cardBg: Color(0xFFFAF7F0),
      accent: Color(0xFF1D7C72),
      secondaryAccent: Color(0xFFD9822B),
      textPrimary: Color(0xFF1E242B),
      textMuted: Color(0xFF5D6673),
      pattern: ThemePattern.linen,
    ),
    ClearLaneTheme(
      id: 'high_contrast',
      name: 'High Contrast',
      isDark: true,
      unlockType: ThemeUnlockType.free,
      bgTop: Color(0xFF000000),
      bgBottom: Color(0xFF0B0B0B),
      glowColor: Color(0xFFFFFFFF),
      boardBg: Color(0xFF121212),
      slotBg: Color(0xFF222222),
      cardBg: Color(0xFF141414),
      accent: Color(0xFFFFFFFF),
      secondaryAccent: Color(0xFFFFD60A),
      textPrimary: Color(0xFFFFFFFF),
      textMuted: Color(0xFFC7C7CC),
      pattern: ThemePattern.none,
    ),
    ClearLaneTheme(
      id: 'pastel_horizon',
      name: 'Pastel Horizon',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 600,
      bgTop: Color(0xFFE5F2FA),
      bgBottom: Color(0xFFF8E7DF),
      glowColor: Color(0xFFE07A5F),
      boardBg: Color(0xFFF1EEF5),
      slotBg: Color(0xFFE0DBE8),
      cardBg: Color(0xFFFDFBFA),
      accent: Color(0xFFD96B52),
      secondaryAccent: Color(0xFF3D9A8B),
      textPrimary: Color(0xFF232533),
      textMuted: Color(0xFF63687A),
      pattern: ThemePattern.rings,
    ),
    ClearLaneTheme(
      id: 'forest_canopy',
      name: 'Forest Canopy',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 800,
      bgTop: Color(0xFF0D231B),
      bgBottom: Color(0xFF193C2F),
      glowColor: Color(0xFF7BE0A8),
      boardBg: Color(0xFF132E24),
      slotBg: Color(0xFF1F4537),
      cardBg: Color(0xFF122A21),
      accent: Color(0xFF8BE5B3),
      secondaryAccent: Color(0xFFF4C95D),
      textPrimary: Color(0xFFF2FAF5),
      textMuted: Color(0xFF9AC2AE),
      pattern: ThemePattern.rings,
    ),
    ClearLaneTheme(
      id: 'sunset_terracotta',
      name: 'Sunset Terracotta',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1200,
      bgTop: Color(0xFF2B182C),
      bgBottom: Color(0xFF4F282C),
      glowColor: Color(0xFFF4A261),
      boardBg: Color(0xFF341C2B),
      slotBg: Color(0xFF492938),
      cardBg: Color(0xFF301A28),
      accent: Color(0xFFF4A261),
      secondaryAccent: Color(0xFFE9C46A),
      textPrimary: Color(0xFFFFF5EE),
      textMuted: Color(0xFFD2A8A8),
      pattern: ThemePattern.waves,
    ),
    ClearLaneTheme(
      id: 'ocean_abyss',
      name: 'Ocean Abyss',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1500,
      bgTop: Color(0xFF061B2C),
      bgBottom: Color(0xFF0E3E59),
      glowColor: Color(0xFF4EE0D6),
      boardBg: Color(0xFF0B293F),
      slotBg: Color(0xFF133E5C),
      cardBg: Color(0xFF0A2438),
      accent: Color(0xFF4EE0D6),
      secondaryAccent: Color(0xFF90E0EF),
      textPrimary: Color(0xFFF0FAFF),
      textMuted: Color(0xFF8EB8CC),
      pattern: ThemePattern.waves,
    ),
    ClearLaneTheme(
      id: 'royal_amethyst',
      name: 'Royal Amethyst',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 2000,
      bgTop: Color(0xFF1B102A),
      bgBottom: Color(0xFF31194A),
      glowColor: Color(0xFFE7C067),
      boardBg: Color(0xFF231438),
      slotBg: Color(0xFF342052),
      cardBg: Color(0xFF201233),
      accent: Color(0xFFE7C067),
      secondaryAccent: Color(0xFFC792EA),
      textPrimary: Color(0xFFFAF5FF),
      textMuted: Color(0xFFB5A0CC),
      pattern: ThemePattern.diamonds,
    ),
    ClearLaneTheme(
      id: 'zen_bamboo',
      name: 'Zen Bamboo',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 2500,
      bgTop: Color(0xFFEEF2E6),
      bgBottom: Color(0xFFD3DEC3),
      glowColor: Color(0xFF3D7A5E),
      boardBg: Color(0xFFE3EBD7),
      slotBg: Color(0xFFCEDAC0),
      cardBg: Color(0xFFF6F8F1),
      accent: Color(0xFF346E54),
      secondaryAccent: Color(0xFFB07D3C),
      textPrimary: Color(0xFF1E2922),
      textMuted: Color(0xFF56695D),
      pattern: ThemePattern.reeds,
    ),
    ClearLaneTheme(
      id: 'aurora_prism',
      name: 'Aurora Prism',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 3500,
      prestigeStarDiscountAt: 500,
      prestigeDiscountCost: 1000,
      bgTop: Color(0xFF0A122A),
      bgBottom: Color(0xFF1E1B4B),
      glowColor: Color(0xFF5EEAD4),
      boardBg: Color(0xFF121836),
      slotBg: Color(0xFF1D2652),
      cardBg: Color(0xFF111632),
      accent: Color(0xFF5EEAD4),
      secondaryAccent: Color(0xFFA78BFA),
      textPrimary: Color(0xFFF5F8FF),
      textMuted: Color(0xFFA5B4D4),
      pattern: ThemePattern.aurora,
    ),
    ClearLaneTheme(
      id: 'cyber_neon',
      name: 'Cyber Neon',
      isDark: true,
      unlockType: ThemeUnlockType.referral,
      bgTop: Color(0xFF090A14),
      bgBottom: Color(0xFF141831),
      glowColor: Color(0xFF00F5FF),
      boardBg: Color(0xFF101326),
      slotBg: Color(0xFF1B2140),
      cardBg: Color(0xFF0E1121),
      accent: Color(0xFF00F5FF),
      secondaryAccent: Color(0xFFFF4D9D),
      textPrimary: Color(0xFFF2FDFF),
      textMuted: Color(0xFF8CA3C4),
      pattern: ThemePattern.grid,
    ),
    ClearLaneTheme(
      id: 'obsidian_gold',
      name: 'Obsidian Gold',
      isDark: true,
      unlockType: ThemeUnlockType.vip,
      bgTop: Color(0xFF0D0D10),
      bgBottom: Color(0xFF1D1912),
      glowColor: Color(0xFFD4AF37),
      boardBg: Color(0xFF151412),
      slotBg: Color(0xFF24201A),
      cardBg: Color(0xFF141310),
      accent: Color(0xFFE6C25A),
      secondaryAccent: Color(0xFFF3E5AB),
      textPrimary: Color(0xFFFFFAF0),
      textMuted: Color(0xFFB5A98C),
      pattern: ThemePattern.weave,
    ),
  ];

  static ClearLaneTheme byId(String id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return all.first;
  }
}

class ProceduralThemeBackdrop extends StatelessWidget {
  final ClearLaneTheme theme;
  final Widget child;

  const ProceduralThemeBackdrop({
    super.key,
    required this.theme,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [theme.bgTop, theme.bgBottom],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _ThemeBackdropPainter(theme: theme),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _ThemeBackdropPainter extends CustomPainter {
  final ClearLaneTheme theme;

  const _ThemeBackdropPainter({required this.theme});

  @override
  void paint(Canvas canvas, Size size) {
    final topGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          theme.glowColor.withAlpha(theme.isDark ? 36 : 26),
          theme.glowColor.withAlpha(0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.85, size.height * 0.12),
          radius: size.width * 0.65,
        ),
      );
    canvas.drawRect(Offset.zero & size, topGlow);

    final bottomGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          theme.secondaryAccent.withAlpha(theme.isDark ? 24 : 20),
          theme.secondaryAccent.withAlpha(0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.15, size.height * 0.88),
          radius: size.width * 0.6,
        ),
      );
    canvas.drawRect(Offset.zero & size, bottomGlow);

    final ink = (theme.isDark ? Colors.white : Colors.black)
        .withAlpha(theme.isDark ? 12 : 10);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    switch (theme.pattern) {
      case ThemePattern.none:
        break;
      case ThemePattern.dots:
        final dot = Paint()..color = ink;
        const step = 28.0;
        for (double y = 14; y < size.height; y += step) {
          for (double x = 14; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 1.1, dot);
          }
        }
      case ThemePattern.linen:
        const step = 22.0;
        for (double y = 0; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), stroke);
        }
      case ThemePattern.rings:
        final c1 = Offset(size.width * 0.12, size.height * 0.22);
        final c2 = Offset(size.width * 0.88, size.height * 0.78);
        for (var i = 1; i <= 4; i++) {
          canvas.drawCircle(c1, i * 44.0, stroke);
          canvas.drawCircle(c2, i * 50.0, stroke);
        }
      case ThemePattern.waves:
        for (var row = 0; row < 7; row++) {
          final baseY = size.height * (0.14 + row * 0.13);
          final path = Path()..moveTo(0, baseY);
          for (double x = 0; x <= size.width; x += 18) {
            final y = baseY + sin(x * 0.025 + row) * 8;
            path.lineTo(x, y);
          }
          canvas.drawPath(path, stroke);
        }
      case ThemePattern.diamonds:
        const step = 48.0;
        for (double y = 0; y < size.height + step; y += step) {
          for (double x = 0; x < size.width + step; x += step) {
            final p = Path()
              ..moveTo(x, y - 10)
              ..lineTo(x + 10, y)
              ..lineTo(x, y + 10)
              ..lineTo(x - 10, y)
              ..close();
            canvas.drawPath(p, stroke);
          }
        }
      case ThemePattern.reeds:
        for (double x = 24; x < size.width; x += 38) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), stroke);
        }
      case ThemePattern.grid:
        final neonStroke = Paint()
          ..color = theme.accent.withAlpha(18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8;
        const step = 36.0;
        for (double x = 0; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), neonStroke);
        }
        for (double y = 0; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), neonStroke);
        }
      case ThemePattern.aurora:
        final band = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.accent.withAlpha(28),
              theme.secondaryAccent.withAlpha(22),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.55));
        final path = Path()
          ..moveTo(0, size.height * 0.28)
          ..quadraticBezierTo(
            size.width * 0.35,
            size.height * 0.08,
            size.width,
            size.height * 0.24,
          )
          ..lineTo(size.width, 0)
          ..lineTo(0, 0)
          ..close();
        canvas.drawPath(path, band);
      case ThemePattern.weave:
        final goldStroke = Paint()
          ..color = theme.accent.withAlpha(16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9;
        const step = 32.0;
        for (double d = -size.height; d < size.width + size.height; d += step) {
          canvas.drawLine(
            Offset(d, 0),
            Offset(d + size.height * 0.5, size.height),
            goldStroke,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _ThemeBackdropPainter oldDelegate) {
    return oldDelegate.theme.id != theme.id;
  }
}
