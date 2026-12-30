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
  arcade,
  petals,
  hex,
  terrazzo,
  starfield,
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

  /// Semantic WCAG-safe color tokens that adapt automatically across dark and light themes.
  Color get goldText =>
      isDark ? const Color(0xFFFFE066) : const Color(0xFF7A4B00);
  Color get cyanText =>
      isDark ? const Color(0xFF6EF7D2) : const Color(0xFF0A665C);
  Color get warningText =>
      isDark ? const Color(0xFFFFB347) : const Color(0xFF9A4600);
  Color get dangerColor =>
      isDark ? const Color(0xFFFF6B70) : const Color(0xFFB71C22);
  Color get successColor =>
      isDark ? const Color(0xFF2EC4B6) : const Color(0xFF0D7A70);
  Color get onAccent =>
      accent.computeLuminance() > 0.42 ? const Color(0xFF0A1416) : Colors.white;
  Color get onSecondaryAccent => secondaryAccent.computeLuminance() > 0.42
      ? const Color(0xFF1A1405)
      : Colors.white;
  Color get surfaceBorder =>
      isDark ? accent.withAlpha(75) : textMuted.withAlpha(70);

  static const double sheetRadius = 26.0;
  static const double dialogRadius = 24.0;
  static const double cardRadius = 18.0;
}

class ThemeCatalog {
  static const List<ClearLaneTheme> all = [
    // Jewel Sapphire 3.0 Default: Deep studio indigo stage + luminous cyan/gold rims
    ClearLaneTheme(
      id: 'arcade_cobalt',
      name: 'Jewel Sapphire',
      isDark: true,
      unlockType: ThemeUnlockType.free,
      bgTop: Color(0xFF070F2B),
      bgBottom: Color(0xFF132863),
      glowColor: Color(0xFF3EF2E4),
      boardBg: Color(0xFF132864),
      slotBg: Color(0xFF09163B),
      cardBg: Color(0xFF122354),
      accent: Color(0xFF3EF2E4),
      secondaryAccent: Color(0xFFFFD84D),
      textPrimary: Color(0xFFFFFFFF),
      textMuted: Color(0xFFBED3FA),
      pattern: ThemePattern.arcade,
    ),
    ClearLaneTheme(
      id: 'daylight_linen',
      name: 'Daylight Linen',
      isDark: false,
      unlockType: ThemeUnlockType.free,
      bgTop: Color(0xFFFBF5EB),
      bgBottom: Color(0xFFE7DAC3),
      glowColor: Color(0xFF138F85),
      boardBg: Color(0xFFF0E6D6),
      slotBg: Color(0xFFDDD0BA),
      cardBg: Color(0xFFFFFDF9),
      accent: Color(0xFF0D7169),
      secondaryAccent: Color(0xFFB35700),
      textPrimary: Color(0xFF182230),
      textMuted: Color(0xFF4A586B),
      pattern: ThemePattern.linen,
    ),
    ClearLaneTheme(
      id: 'midnight_slate',
      name: 'Midnight Slate',
      isDark: true,
      unlockType: ThemeUnlockType.free,
      bgTop: Color(0xFF090E1D),
      bgBottom: Color(0xFF16223D),
      glowColor: Color(0xFF4FE8DC),
      boardBg: Color(0xFF121A2E),
      slotBg: Color(0xFF1C2742),
      cardBg: Color(0xFF111829),
      accent: Color(0xFF5CF2E2),
      secondaryAccent: Color(0xFFFFCE3D),
      textPrimary: Color(0xFFF5F8FD),
      textMuted: Color(0xFF9EB0CC),
      pattern: ThemePattern.dots,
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
      bgTop: Color(0xFFDDF1FF),
      bgBottom: Color(0xFFFFE1D6),
      glowColor: Color(0xFFE86F54),
      boardBg: Color(0xFFF4EFFB),
      slotBg: Color(0xFFE1D8EE),
      cardBg: Color(0xFFFFFCFB),
      accent: Color(0xFFC1432A),
      secondaryAccent: Color(0xFF1B776B),
      textPrimary: Color(0xFF1F2336),
      textMuted: Color(0xFF515870),
      pattern: ThemePattern.rings,
    ),
    ClearLaneTheme(
      id: 'forest_canopy',
      name: 'Forest Canopy',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 800,
      bgTop: Color(0xFF0A241B),
      bgBottom: Color(0xFF194536),
      glowColor: Color(0xFF6EF0AC),
      boardBg: Color(0xFF123327),
      slotBg: Color(0xFF1C4838),
      cardBg: Color(0xFF102D23),
      accent: Color(0xFF7DF2B2),
      secondaryAccent: Color(0xFFF7CD5E),
      textPrimary: Color(0xFFF2FAF5),
      textMuted: Color(0xFF9ECDB5),
      pattern: ThemePattern.rings,
    ),
    ClearLaneTheme(
      id: 'sunset_terracotta',
      name: 'Sunset Terracotta',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1200,
      bgTop: Color(0xFF2E1436),
      bgBottom: Color(0xFF662933),
      glowColor: Color(0xFFFFAE6B),
      boardBg: Color(0xFF3A1B33),
      slotBg: Color(0xFF522742),
      cardBg: Color(0xFF33182C),
      accent: Color(0xFFFFB270),
      secondaryAccent: Color(0xFFFFD566),
      textPrimary: Color(0xFFFFF5EE),
      textMuted: Color(0xFFE0B4B4),
      pattern: ThemePattern.waves,
    ),
    ClearLaneTheme(
      id: 'ocean_abyss',
      name: 'Ocean Abyss',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1500,
      bgTop: Color(0xFF041C30),
      bgBottom: Color(0xFF0D4669),
      glowColor: Color(0xFF4CF2E6),
      boardBg: Color(0xFF092B45),
      slotBg: Color(0xFF103F61),
      cardBg: Color(0xFF08263C),
      accent: Color(0xFF52F5EA),
      secondaryAccent: Color(0xFFFFD466),
      textPrimary: Color(0xFFF0FAFF),
      textMuted: Color(0xFF9AC8DE),
      pattern: ThemePattern.waves,
    ),
    ClearLaneTheme(
      id: 'royal_amethyst',
      name: 'Royal Amethyst',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 2000,
      bgTop: Color(0xFF1E0D36),
      bgBottom: Color(0xFF421C6C),
      glowColor: Color(0xFFF3CB68),
      boardBg: Color(0xFF2A1449),
      slotBg: Color(0xFF3E2066),
      cardBg: Color(0xFF24103F),
      accent: Color(0xFFF5CE6C),
      secondaryAccent: Color(0xFFDDAEFF),
      textPrimary: Color(0xFFFAF5FF),
      textMuted: Color(0xFFCBB6E4),
      pattern: ThemePattern.diamonds,
    ),
    ClearLaneTheme(
      id: 'zen_bamboo',
      name: 'Zen Bamboo',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 2500,
      bgTop: Color(0xFFF1F6E8),
      bgBottom: Color(0xFFD6E3C6),
      glowColor: Color(0xFF3D7A5E),
      boardBg: Color(0xFFE6EEDA),
      slotBg: Color(0xFFD0DEC2),
      cardBg: Color(0xFFF8FBF3),
      accent: Color(0xFF2F7556),
      secondaryAccent: Color(0xFFC48A3A),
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
      prestigeStarDiscountAt: 1000,
      prestigeDiscountCost: 1000,
      bgTop: Color(0xFF0E1B42),
      bgBottom: Color(0xFF2E226E),
      glowColor: Color(0xFF5EEAD4),
      boardBg: Color(0xFF16214D),
      slotBg: Color(0xFF24336E),
      cardBg: Color(0xFF141D45),
      accent: Color(0xFF5EEAD4),
      secondaryAccent: Color(0xFFA78BFA),
      textPrimary: Color(0xFFF5F8FF),
      textMuted: Color(0xFFB1C0E2),
      pattern: ThemePattern.aurora,
    ),
    // 10 Studio-Grade Themes (Economy v2 Showcase: 6 Dark + 4 Light)
    ClearLaneTheme(
      id: 'espresso_bronze',
      name: 'Espresso Bronze',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 900,
      bgTop: Color(0xFF1D1410),
      bgBottom: Color(0xFF36241B),
      glowColor: Color(0xFFE6A96B),
      boardBg: Color(0xFF261913),
      slotBg: Color(0xFF160E0A),
      cardBg: Color(0xFF221712),
      accent: Color(0xFFE6A96B),
      secondaryAccent: Color(0xFFF5D4A6),
      textPrimary: Color(0xFFFFF6EE),
      textMuted: Color(0xFFCBB39F),
      pattern: ThemePattern.weave,
    ),
    ClearLaneTheme(
      id: 'sakura_mist',
      name: 'Sakura Mist',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1100,
      bgTop: Color(0xFFFFF0F5),
      bgBottom: Color(0xFFF7DCE7),
      glowColor: Color(0xFFE56B94),
      boardBg: Color(0xFFFCEEF3),
      slotBg: Color(0xFFE8CFD9),
      cardBg: Color(0xFFFFF9FB),
      accent: Color(0xFFB83260),
      secondaryAccent: Color(0xFF1E6B5E),
      textPrimary: Color(0xFF2D1420),
      textMuted: Color(0xFF6E4556),
      pattern: ThemePattern.petals,
    ),
    ClearLaneTheme(
      id: 'nordic_fjord',
      name: 'Nordic Fjord',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1300,
      bgTop: Color(0xFF0C1B2A),
      bgBottom: Color(0xFF1D3C57),
      glowColor: Color(0xFF7DD3FC),
      boardBg: Color(0xFF142A3E),
      slotBg: Color(0xFF0B1825),
      cardBg: Color(0xFF102336),
      accent: Color(0xFF7DD3FC),
      secondaryAccent: Color(0xFFFDE047),
      textPrimary: Color(0xFFF0F9FF),
      textMuted: Color(0xFFA6C4DB),
      pattern: ThemePattern.waves,
    ),
    ClearLaneTheme(
      id: 'matcha_ceramics',
      name: 'Matcha Ceramics',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1400,
      bgTop: Color(0xFFF6F3EA),
      bgBottom: Color(0xFFE2E8D5),
      glowColor: Color(0xFF3E8E68),
      boardBg: Color(0xFFECF0E4),
      slotBg: Color(0xFFD3DAC6),
      cardBg: Color(0xFFFCFBF7),
      accent: Color(0xFF2D6A4F),
      secondaryAccent: Color(0xFFA04A2A),
      textPrimary: Color(0xFF1B2A22),
      textMuted: Color(0xFF4F6156),
      pattern: ThemePattern.linen,
    ),
    ClearLaneTheme(
      id: 'copper_foundry',
      name: 'Copper Foundry',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1600,
      bgTop: Color(0xFF121518),
      bgBottom: Color(0xFF2B1E1A),
      glowColor: Color(0xFFF59E63),
      boardBg: Color(0xFF1E2126),
      slotBg: Color(0xFF121417),
      cardBg: Color(0xFF1A1C21),
      accent: Color(0xFFF59E63),
      secondaryAccent: Color(0xFF5EEAD4),
      textPrimary: Color(0xFFFAF5F0),
      textMuted: Color(0xFFC4B3A7),
      pattern: ThemePattern.hex,
    ),
    ClearLaneTheme(
      id: 'terrazzo_sun',
      name: 'Terrazzo Sun',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 1800,
      bgTop: Color(0xFFFAF6F0),
      bgBottom: Color(0xFFEDE2D2),
      glowColor: Color(0xFFD97706),
      boardBg: Color(0xFFF3ECE1),
      slotBg: Color(0xFFDFD3C1),
      cardBg: Color(0xFFFFFDFA),
      accent: Color(0xFFC2410C),
      secondaryAccent: Color(0xFF0F766E),
      textPrimary: Color(0xFF241B15),
      textMuted: Color(0xFF5C4E44),
      pattern: ThemePattern.terrazzo,
    ),
    ClearLaneTheme(
      id: 'jade_pavilion',
      name: 'Jade Pavilion',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 2200,
      bgTop: Color(0xFF061F1E),
      bgBottom: Color(0xFF103C3A),
      glowColor: Color(0xFF34D399),
      boardBg: Color(0xFF0B2B29),
      slotBg: Color(0xFF051918),
      cardBg: Color(0xFF082523),
      accent: Color(0xFF34D399),
      secondaryAccent: Color(0xFFFCD34D),
      textPrimary: Color(0xFFECFDF5),
      textMuted: Color(0xFF9ED1C3),
      pattern: ThemePattern.diamonds,
    ),
    ClearLaneTheme(
      id: 'crimson_lacquer',
      name: 'Crimson Lacquer',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 2600,
      bgTop: Color(0xFF1F0B10),
      bgBottom: Color(0xFF4A1520),
      glowColor: Color(0xFFFF8A96),
      boardBg: Color(0xFF2D1017),
      slotBg: Color(0xFF19080C),
      cardBg: Color(0xFF240D13),
      accent: Color(0xFFFF9BA6),
      secondaryAccent: Color(0xFFFACC15),
      textPrimary: Color(0xFFFFF5F6),
      textMuted: Color(0xFFDFB2B8),
      pattern: ThemePattern.reeds,
    ),
    ClearLaneTheme(
      id: 'marble_museum',
      name: 'Marble Museum',
      isDark: false,
      unlockType: ThemeUnlockType.coins,
      coinCost: 3000,
      bgTop: Color(0xFFF7F9FC),
      bgBottom: Color(0xFFDFE6F0),
      glowColor: Color(0xFF2563EB),
      boardBg: Color(0xFFEDF1F7),
      slotBg: Color(0xFFD3DCE8),
      cardBg: Color(0xFFFFFFFF),
      accent: Color(0xFF1E3A8A),
      secondaryAccent: Color(0xFF92400E),
      textPrimary: Color(0xFF0F172A),
      textMuted: Color(0xFF475569),
      pattern: ThemePattern.rings,
    ),
    ClearLaneTheme(
      id: 'nebula_cosmos',
      name: 'Nebula Cosmos',
      isDark: true,
      unlockType: ThemeUnlockType.coins,
      coinCost: 3800,
      bgTop: Color(0xFF070516),
      bgBottom: Color(0xFF1C1242),
      glowColor: Color(0xFF67E8F9),
      boardBg: Color(0xFF110D2B),
      slotBg: Color(0xFF08061A),
      cardBg: Color(0xFF0E0A24),
      accent: Color(0xFF67E8F9),
      secondaryAccent: Color(0xFFF9A8D4),
      textPrimary: Color(0xFFF5F3FF),
      textMuted: Color(0xFFB8B1DE),
      pattern: ThemePattern.starfield,
    ),
    ClearLaneTheme(
      id: 'cyber_neon',
      name: 'Cyber Neon',
      isDark: true,
      unlockType: ThemeUnlockType.referral,
      bgTop: Color(0xFF0C0D1D),
      bgBottom: Color(0xFF1B1F46),
      glowColor: Color(0xFF00F5FF),
      boardBg: Color(0xFF131733),
      slotBg: Color(0xFF212854),
      cardBg: Color(0xFF11152D),
      accent: Color(0xFF00F5FF),
      secondaryAccent: Color(0xFFFF4D9D),
      textPrimary: Color(0xFFF2FDFF),
      textMuted: Color(0xFF9BB2D6),
      pattern: ThemePattern.grid,
    ),
    ClearLaneTheme(
      id: 'obsidian_gold',
      name: 'Obsidian Gold',
      isDark: true,
      unlockType: ThemeUnlockType.vip,
      bgTop: Color(0xFF121114),
      bgBottom: Color(0xFF262015),
      glowColor: Color(0xFFD4AF37),
      boardBg: Color(0xFF1B1915),
      slotBg: Color(0xFF2D271D),
      cardBg: Color(0xFF191713),
      accent: Color(0xFFEEC85B),
      secondaryAccent: Color(0xFFF8E9B0),
      textPrimary: Color(0xFFFFFAF0),
      textMuted: Color(0xFFC2B596),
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

/// Living, animated zero-asset background with drifting soft bokeh orbs,
/// floating translucent arrow silhouettes, geometric patterns, combo-reactive
/// warmth, and a soft danger vignette when the waiting dock is nearly full.
class ProceduralThemeBackdrop extends StatefulWidget {
  final ClearLaneTheme theme;
  final Widget child;
  final int comboLevel;
  final bool dangerAlert;
  final bool animate;

  const ProceduralThemeBackdrop({
    super.key,
    required this.theme,
    required this.child,
    this.comboLevel = 0,
    this.dangerAlert = false,
    this.animate = true,
  });

  @override
  State<ProceduralThemeBackdrop> createState() =>
      _ProceduralThemeBackdropState();
}

class _ProceduralThemeBackdropState extends State<ProceduralThemeBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ProceduralThemeBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final osReduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final shouldAnimate = widget.animate && !osReduce;
    if (shouldAnimate && !_controller.isAnimating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.animate && !_controller.isAnimating) {
          _controller.repeat();
        }
      });
    } else if (!shouldAnimate && _controller.isAnimating) {
      _controller.stop();
    }
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [t.bgTop, t.bgBottom],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) => CustomPaint(
                  painter: _ThemeBackdropPainter(
                    theme: t,
                    phase: shouldAnimate ? _controller.value : 0.0,
                    comboLevel: widget.comboLevel,
                    dangerAlert: widget.dangerAlert,
                  ),
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _ThemeBackdropPainter extends CustomPainter {
  final ClearLaneTheme theme;
  final double phase;
  final int comboLevel;
  final bool dangerAlert;

  const _ThemeBackdropPainter({
    required this.theme,
    required this.phase,
    required this.comboLevel,
    required this.dangerAlert,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final angle = phase * pi * 2;
    final dx1 = sin(angle) * size.width * 0.08;
    final dy1 = cos(angle) * size.height * 0.05;
    final dx2 = cos(angle * 0.8) * size.width * 0.09;
    final dy2 = sin(angle * 0.8) * size.height * 0.06;

    // 1. Living Ambient Radial Bokeh Orbs
    final comboBoost = min(45, comboLevel * 6);
    final topGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          theme.glowColor.withAlpha((theme.isDark ? 64 : 38) + comboBoost),
          theme.glowColor.withAlpha(0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.82 + dx1, size.height * 0.14 + dy1),
          radius: size.width * 0.72,
        ),
      );
    canvas.drawRect(Offset.zero & size, topGlow);

    final bottomGlowColor =
        comboLevel >= 4 ? const Color(0xFFFFCA3A) : theme.secondaryAccent;
    final bottomGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          bottomGlowColor.withAlpha((theme.isDark ? 44 : 28) + comboBoost),
          bottomGlowColor.withAlpha(0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.16 + dx2, size.height * 0.86 + dy2),
          radius: size.width * 0.68,
        ),
      );
    canvas.drawRect(Offset.zero & size, bottomGlow);

    // 2. Subtle Geometric Theme Pattern (spaced for smooth 60-120 FPS on FHD Android)
    final ink = (theme.isDark ? Colors.white : Colors.black)
        .withAlpha(theme.isDark ? 16 : 12);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    switch (theme.pattern) {
      case ThemePattern.none:
        break;
      case ThemePattern.arcade:
        final dot = Paint()..color = theme.accent.withAlpha(24);
        const step = 46.0;
        for (double y = 20; y < size.height; y += step) {
          for (double x = 20; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 1.3, dot);
          }
        }
        _drawFloatingArrows(canvas, size, phase);
      case ThemePattern.dots:
        final dot = Paint()..color = ink;
        const step = 44.0;
        for (double y = 20; y < size.height; y += step) {
          for (double x = 20; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 1.2, dot);
          }
        }
      case ThemePattern.linen:
        const step = 28.0;
        for (double y = 0; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), stroke);
        }
        _drawFloatingArrows(canvas, size, phase);
      case ThemePattern.rings:
        final c1 = Offset(size.width * 0.12 + dx1 * 0.4, size.height * 0.22);
        final c2 = Offset(size.width * 0.88 - dx2 * 0.4, size.height * 0.78);
        for (var i = 1; i <= 4; i++) {
          canvas.drawCircle(c1, i * 44.0, stroke);
          canvas.drawCircle(c2, i * 50.0, stroke);
        }
      case ThemePattern.waves:
        for (var row = 0; row < 5; row++) {
          final baseY = size.height * (0.16 + row * 0.17);
          final path = Path()..moveTo(0, baseY);
          for (double x = 0; x <= size.width; x += 28) {
            final y = baseY + sin(x * 0.025 + row + angle) * 8;
            path.lineTo(x, y);
          }
          canvas.drawPath(path, stroke);
        }
      case ThemePattern.diamonds:
        const step = 68.0;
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
          ..color = theme.accent.withAlpha(22)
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
              theme.accent.withAlpha(36),
              theme.secondaryAccent.withAlpha(28),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.58));
        final path = Path()
          ..moveTo(0, size.height * (0.26 + sin(angle) * 0.04))
          ..quadraticBezierTo(
            size.width * 0.35,
            size.height * (0.08 + cos(angle) * 0.04),
            size.width,
            size.height * 0.24,
          )
          ..lineTo(size.width, 0)
          ..lineTo(0, 0)
          ..close();
        canvas.drawPath(path, band);
      case ThemePattern.weave:
        final goldStroke = Paint()
          ..color = theme.accent.withAlpha(20)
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
      case ThemePattern.petals:
        final petalPaint = Paint()
          ..color = theme.glowColor.withAlpha(theme.isDark ? 24 : 34);
        final accentPetal = Paint()
          ..color = theme.accent.withAlpha(theme.isDark ? 18 : 24);
        for (var i = 0; i < 16; i++) {
          final px = ((i * 89.0 + phase * 18.0) % (size.width + 60)) - 30;
          final py = ((i * 137.0 + phase * 26.0) % (size.height + 60)) - 30;
          canvas.save();
          canvas.translate(px, py);
          canvas.rotate(phase * 0.6 + i * 0.8);
          canvas.drawOval(
            const Rect.fromLTWH(-7, -3.5, 14, 7),
            i.isEven ? petalPaint : accentPetal,
          );
          canvas.restore();
        }
      case ThemePattern.hex:
        final hp = Paint()
          ..color = theme.accent.withAlpha(18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9;
        const r = 28.0;
        const dx = r * 1.5;
        const dy = r * 1.732;
        for (double x = -r; x < size.width + r; x += dx) {
          final colIdx = (x / dx).round();
          final yOffset = colIdx.isOdd ? dy * 0.5 : 0.0;
          for (double y = -dy + yOffset; y < size.height + dy; y += dy) {
            final path = Path();
            for (var k = 0; k < 6; k++) {
              final a = k * pi / 3;
              final vx = x + cos(a) * r * 0.88;
              final vy = y + sin(a) * r * 0.88;
              if (k == 0) {
                path.moveTo(vx, vy);
              } else {
                path.lineTo(vx, vy);
              }
            }
            path.close();
            canvas.drawPath(path, hp);
          }
        }
      case ThemePattern.terrazzo:
        final colors = [
          theme.accent.withAlpha(24),
          theme.secondaryAccent.withAlpha(22),
          theme.glowColor.withAlpha(20),
        ];
        for (var i = 0; i < 24; i++) {
          final cx = ((i * 73.0 + 19.0) % size.width);
          final cy = ((i * 113.0 + 29.0) % size.height);
          final s = 6.0 + (i % 4) * 3.0;
          canvas.save();
          canvas.translate(cx, cy);
          canvas.rotate(i * 1.1);
          final chip = Path()
            ..moveTo(-s, -s * 0.4)
            ..lineTo(s * 0.8, -s * 0.7)
            ..lineTo(s * 0.9, s * 0.6)
            ..lineTo(-s * 0.5, s * 0.8)
            ..close();
          canvas.drawPath(chip, Paint()..color = colors[i % colors.length]);
          canvas.restore();
        }
      case ThemePattern.starfield:
        for (var i = 0; i < 36; i++) {
          final sx = ((i * 97.0 + 13.0) % size.width);
          final sy = ((i * 151.0 + 7.0) % size.height);
          final twinkle = 0.5 + 0.5 * sin(phase * 2.4 + i * 1.7);
          final rad = (i % 5 == 0 ? 2.1 : 1.15);
          final starColor = i % 7 == 0
              ? theme.secondaryAccent
              : (i % 5 == 0 ? theme.accent : Colors.white);
          canvas.drawCircle(
            Offset(sx, sy),
            rad,
            Paint()..color = starColor.withAlpha((45 + 115 * twinkle).round()),
          );
        }
    }

    // 2.5. Studio Overhead Spotlight & Drifting Ambient Light Motes
    final spotlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, -0.78),
        radius: 1.05,
        colors: [
          (theme.isDark ? Colors.white : theme.accent)
              .withAlpha((theme.isDark ? 26 : 18) + (comboBoost ~/ 2)),
          Colors.transparent,
        ],
        stops: const [0.0, 0.72],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, spotlightPaint);

    if (phase > 0.0 || comboLevel >= 2) {
      const motes = [
        (0.11, 0.24, 2.0, 0.13),
        (0.28, 0.62, 1.5, 0.37),
        (0.41, 0.16, 2.2, 0.61),
        (0.58, 0.79, 1.7, 0.83),
        (0.73, 0.29, 2.1, 0.29),
        (0.87, 0.56, 1.6, 0.47),
        (0.19, 0.86, 1.8, 0.71),
        (0.65, 0.11, 1.4, 0.91),
        (0.92, 0.18, 2.0, 0.05),
        (0.47, 0.43, 1.5, 0.53),
      ];
      final moteColor = theme.isDark ? theme.accent : theme.glowColor;
      final motePaint = Paint();
      for (var i = 0; i < motes.length; i++) {
        final m = motes[i];
        final t = (phase + m.$4) % 1.0;
        final mx = size.width * m.$1 + sin(t * pi * 2 + i) * 14.0;
        final my = (size.height * (m.$2 - t * 0.26) + size.height) % size.height;
        final twinkle = 0.45 + 0.55 * sin(t * pi * 4 + i * 1.3);
        final alpha = ((theme.isDark ? 68 : 42) + comboBoost) * twinkle;
        motePaint.color = moteColor.withAlpha(alpha.round().clamp(0, 140));
        canvas.drawCircle(Offset(mx, my), m.$3, motePaint);
      }
    }

    // 3. Soft Coral Danger Vignette when waiting dock is 1 slot from jamming
    if (dangerAlert) {
      final pulse = 0.55 + 0.45 * sin(phase * pi * 12);
      final dangerPaint = Paint()
        ..shader = RadialGradient(
          radius: 0.95,
          colors: [
            Colors.transparent,
            const Color(0xFFFF595E).withAlpha((55 * pulse).round()),
          ],
          stops: const [0.62, 1.0],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, dangerPaint);
    }
  }

  void _drawFloatingArrows(Canvas canvas, Size size, double phase) {
    final paint = Paint()
      ..color = (theme.isDark ? theme.accent : theme.glowColor)
          .withAlpha(theme.isDark ? 16 : 14);
    const specs = [
      (0.14, 0.20, 18.0, 0.0),
      (0.84, 0.34, 22.0, pi / 2),
      (0.22, 0.72, 20.0, -pi / 2),
      (0.78, 0.80, 16.0, pi),
      (0.52, 0.48, 24.0, -pi / 4),
    ];
    for (var i = 0; i < specs.length; i++) {
      final sp = specs[i];
      final drift = ((phase + i * 0.19) % 1.0);
      final cx = size.width * sp.$1 + sin(drift * pi * 2) * 18;
      final cy = (size.height * sp.$2 - drift * 48) % (size.height + 40);
      final s = sp.$3;
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(sp.$4);
      final path = Path()
        ..moveTo(-s * 0.7, -s * 0.26)
        ..lineTo(0, -s * 0.26)
        ..lineTo(0, -s * 0.65)
        ..lineTo(s * 0.75, 0)
        ..lineTo(0, s * 0.65)
        ..lineTo(0, s * 0.26)
        ..lineTo(-s * 0.7, s * 0.26)
        ..close();
      canvas.drawPath(path, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ThemeBackdropPainter oldDelegate) {
    return oldDelegate.theme.id != theme.id ||
        oldDelegate.phase != phase ||
        oldDelegate.comboLevel != comboLevel ||
        oldDelegate.dangerAlert != dangerAlert;
  }
}

/// Tactile 3D Arcade Push-Button with bottom bevel lip, top glass sheen,
/// optional periodic light sweep shimmer, and physical press-down animation.
class Arcade3DButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Color topColor;
  final Color bottomColor;
  final Color textColor;
  final Widget child;
  final double height;
  final double radius;
  final bool shimmer;
  final bool reducedAnimations;

  const Arcade3DButton({
    super.key,
    required this.onPressed,
    required this.topColor,
    required this.bottomColor,
    required this.textColor,
    required this.child,
    this.height = 52,
    this.radius = 16,
    this.shimmer = false,
    this.reducedAnimations = false,
  });

  @override
  State<Arcade3DButton> createState() => _Arcade3DButtonState();
}

class _Arcade3DButtonState extends State<Arcade3DButton>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  AnimationController? _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    if (widget.shimmer) {
      _shimmerCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2800),
      );
    }
  }

  void _syncShimmer() {
    final ctrl = _shimmerCtrl;
    if (ctrl == null) return;
    final reduce = widget.reducedAnimations ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (reduce || widget.onPressed == null || !widget.shimmer) {
      ctrl.stop();
      ctrl.value = 0.0;
    } else if (!ctrl.isAnimating) {
      ctrl.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncShimmer();
  }

  @override
  void didUpdateWidget(covariant Arcade3DButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shimmer && _shimmerCtrl == null) {
      _shimmerCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2800),
      );
    } else if (!widget.shimmer && _shimmerCtrl != null) {
      _shimmerCtrl!.dispose();
      _shimmerCtrl = null;
    }
    _syncShimmer();
  }

  @override
  void dispose() {
    _shimmerCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final lipDepth = _pressed ? 1.5 : 5.0;
    final lipColor = HSLColor.fromColor(widget.bottomColor)
        .withLightness(
          (HSLColor.fromColor(widget.bottomColor).lightness - 0.18)
              .clamp(0.0, 1.0),
        )
        .toColor();

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: enabled
            ? (_) {
                setState(() => _pressed = false);
                widget.onPressed?.call();
              }
            : null,
        child: SizedBox(
          height: widget.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 3D Bottom Lip
              Positioned(
                left: 0,
                right: 0,
                top: 5,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: lipColor,
                    borderRadius: BorderRadius.circular(widget.radius),
                    boxShadow: [
                      BoxShadow(
                        color: widget.bottomColor.withAlpha(90),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
              // Moving Top Face
              AnimatedPositioned(
                duration: const Duration(milliseconds: 70),
                left: 0,
                right: 0,
                top: 5.0 - lipDepth,
                bottom: lipDepth,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(widget.radius),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [widget.topColor, widget.bottomColor],
                      ),
                      borderRadius: BorderRadius.circular(widget.radius),
                      border: Border.all(
                        color: Colors.white.withAlpha(80),
                        width: 1.2,
                      ),
                    ),
                    child: Stack(
                      children: [
                        // Subtle top glass sheen
                        Positioned(
                          left: 10,
                          right: 10,
                          top: 3,
                          height: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white.withAlpha(55),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                        // Optional sweeping highlight shimmer
                        if (_shimmerCtrl != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: _shimmerCtrl!,
                                builder: (_, __) {
                                  final v = _shimmerCtrl!.value;
                                  final x = -1.2 + v * 3.4;
                                  return FractionalTranslation(
                                    translation: Offset(x, 0),
                                    child: FractionallySizedBox(
                                      widthFactor: 0.32,
                                      child: Transform(
                                        transform: Matrix4.skewX(-0.35),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                Colors.white.withAlpha(0),
                                                Colors.white.withAlpha(65),
                                                Colors.white.withAlpha(0),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: DefaultTextStyle.merge(
                              style: TextStyle(
                                color: widget.textColor,
                                fontWeight: FontWeight.w900,
                              ),
                              child: IconTheme.merge(
                                data: IconThemeData(color: widget.textColor),
                                child: widget.child,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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

/// Custom 3D metallic ClearLane vector coin icon — consistent across every Android OEM,
/// with optional continuous Y-axis spin that respects OS Reduce Motion settings.
class ClearLaneCoinIcon extends StatefulWidget {
  final double size;
  final bool spin;
  final Duration spinPeriod;
  final bool reducedAnimations;

  const ClearLaneCoinIcon({
    super.key,
    this.size = 20,
    this.spin = false,
    this.spinPeriod = const Duration(milliseconds: 2400),
    this.reducedAnimations = false,
  });

  @override
  State<ClearLaneCoinIcon> createState() => _ClearLaneCoinIconState();
}

class _ClearLaneCoinIconState extends State<ClearLaneCoinIcon>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.spin) {
      _ctrl = AnimationController(vsync: this, duration: widget.spinPeriod);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ClearLaneCoinIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spin && _ctrl == null) {
      _ctrl = AnimationController(vsync: this, duration: widget.spinPeriod);
    } else if (!widget.spin && _ctrl != null) {
      _ctrl!.dispose();
      _ctrl = null;
    }
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_ctrl == null) return;
    final reduce = widget.reducedAnimations ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (reduce || !widget.spin) {
      _ctrl!.stop();
      _ctrl!.value = 0.0;
    } else if (!_ctrl!.isAnimating) {
      _ctrl!.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    if (_ctrl == null) {
      return RepaintBoundary(
        child: CustomPaint(
          size: Size(s, s),
          painter: const _CoinIconPainter(angle: 0.0),
        ),
      );
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl!,
        builder: (_, __) => CustomPaint(
          size: Size(s, s),
          painter: _CoinIconPainter(angle: _ctrl!.value * 2 * pi),
        ),
      ),
    );
  }
}

class _CoinIconPainter extends CustomPainter {
  final double angle;

  const _CoinIconPainter({required this.angle});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = min(size.width, size.height) * 0.46;
    final cosA = cos(angle);
    final absCos = cosA.abs().clamp(0.14, 1.0);
    final faceWidth = r * 2 * absCos;
    final edgeOffset = sin(angle) * r * 0.24;

    // 3D metallic edge cylinder visible during Y-axis spin
    final edgeRect = Rect.fromCenter(
      center: Offset(cx - edgeOffset * 0.65, cy + r * 0.03),
      width: max(faceWidth, r * 0.28),
      height: r * 2,
    );
    canvas.drawOval(
      edgeRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFB4690E),
            Color(0xFF783F04),
            Color(0xFFC97B0E),
          ],
        ).createShader(edgeRect),
    );

    // Front/back bullion gold coin face
    final faceRect = Rect.fromCenter(
      center: Offset(cx + edgeOffset * 0.35, cy),
      width: faceWidth,
      height: r * 2,
    );
    canvas.drawOval(
      faceRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF3A1),
            Color(0xFFFFD84D),
            Color(0xFFF59E0B),
            Color(0xFFD97706),
          ],
        ).createShader(faceRect),
    );

    // Crisp rim highlight
    canvas.drawOval(
      faceRect.deflate(max(0.5, r * 0.06)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(0.9, r * 0.09)
        ..color = const Color(0xFFFFF9C4).withAlpha(210),
    );

    if (absCos > 0.30) {
      // Stamped inner recessed circle
      final innerRect = Rect.fromCenter(
        center: faceRect.center,
        width: faceWidth * 0.68,
        height: r * 1.36,
      );
      canvas.drawOval(
        innerRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(0.8, r * 0.08)
          ..color = const Color(0xFFB45309).withAlpha(190),
      );

      // Clean 4-point star emblem in the center of the coin
      final sx = faceRect.center.dx;
      final sy = faceRect.center.dy;
      final sr = r * 0.42;
      final sw = sr * absCos;
      final star = Path()
        ..moveTo(sx, sy - sr)
        ..lineTo(sx + sw * 0.30, sy - sr * 0.30)
        ..lineTo(sx + sw, sy)
        ..lineTo(sx + sw * 0.30, sy + sr * 0.30)
        ..lineTo(sx, sy + sr)
        ..lineTo(sx - sw * 0.30, sy + sr * 0.30)
        ..lineTo(sx - sw, sy)
        ..lineTo(sx - sw * 0.30, sy - sr * 0.30)
        ..close();
      canvas.drawPath(
        star.shift(Offset(0, r * 0.04)),
        Paint()..color = const Color(0xFF92400E).withAlpha(155),
      );
      canvas.drawPath(
        star,
        Paint()..color = const Color(0xFFFFF7C2),
      );
    }

    // Specular glint highlight across top-left rim
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(faceRect.center.dx - faceWidth * 0.14, cy - r * 0.56),
        width: faceWidth * 0.34,
        height: r * 0.22,
      ),
      Paint()..color = Colors.white.withAlpha(175),
    );
  }

  @override
  bool shouldRepaint(covariant _CoinIconPainter oldDelegate) =>
      (oldDelegate.angle - angle).abs() > 0.01;
}

/// Pulsating golden coin balance pill used on every screen (Home Hub, Free Coins, Game HUD).
/// Smoothly rolls numbers, breathes with warm metallic gold glow, and punch-bounces on gains!
class RollingCoinPill extends StatefulWidget {
  final int coins;
  final ClearLaneTheme theme;
  final VoidCallback onTap;
  final bool reducedAnimations;

  const RollingCoinPill({
    super.key,
    required this.coins,
    required this.theme,
    required this.onTap,
    this.reducedAnimations = false,
  });

  @override
  State<RollingCoinPill> createState() => _RollingCoinPillState();
}

class _RollingCoinPillState extends State<RollingCoinPill>
    with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final AnimationController _popCtrl;
  late final Animation<double> _popScale;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _popCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _popScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.18)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.18, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 58,
      ),
    ]).animate(_popCtrl);
  }

  bool get _shouldReduce =>
      widget.reducedAnimations ||
      (MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  void _syncPulse() {
    if (_shouldReduce) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0.0;
    } else if (!_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant RollingCoinPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
    if (!_shouldReduce && widget.coins > oldWidget.coins) {
      _popCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _popCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.theme.isDark;
    final reduce = _shouldReduce;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulseCtrl, _popCtrl]),
        builder: (_, child) {
          final pulse = _pulseCtrl.value;
          final flash = _popCtrl.isAnimating ? (1.0 - _popCtrl.value) : 0.0;
          final idleScale = 1.0 + 0.03 * pulse;
          final totalScale = idleScale * _popScale.value;
          final glowBlur = 9.0 + 9.0 * pulse + 12.0 * flash;
          final glowAlpha = (72 + 58 * pulse + 90 * flash).round().clamp(0, 235);

          return Transform.scale(
            scale: totalScale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFFB703).withAlpha(glowAlpha),
                    blurRadius: glowBlur,
                    spreadRadius: 0.4 + 1.0 * flash,
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              Color.lerp(const Color(0xFF281F06), const Color(0xFF6B4C08), flash * 0.65)!,
                              Color.lerp(const Color(0xFF15204B), const Color(0xFF4A3104), flash * 0.5)!,
                            ]
                          : [
                              const Color(0xFFFFF7D1),
                              const Color(0xFFFFE694),
                            ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Color.lerp(const Color(0xFFFFD84D), const Color(0xFFFFF5B8), pulse * 0.5 + flash * 0.5)!,
                      width: 1.6,
                    ),
                  ),
                  child: InkWell(
                    onTap: widget.onTap,
                    borderRadius: BorderRadius.circular(20),
                    splashColor: const Color(0xFFFFDF6B).withAlpha(65),
                    highlightColor: const Color(0xFFFFDF6B).withAlpha(30),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ClearLaneCoinIcon(size: 18, spin: false),
            const SizedBox(width: 5),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: widget.coins.toDouble()),
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (_, val, __) => Text(
                '${val.round()}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: isDark
                      ? const Color(0xFFFFE066)
                      : const Color(0xFF4A2A00),
                  fontFeatures: const [FontFeature.tabularFigures()],
                  shadows: isDark
                      ? [
                          Shadow(
                            color: const Color(0xFFFFB703).withAlpha(110),
                            blurRadius: 6,
                          ),
                        ]
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
