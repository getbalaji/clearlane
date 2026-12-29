import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../game/difficulty_assessor.dart';
import '../l10n/app_strings.dart';

/// Compact semantic pill displaying the honest Beginner -> Expert difficulty rating.
class DifficultyTierPill extends StatelessWidget {
  final DifficultyAssessment assessment;
  final ClearLaneTheme theme;
  final VoidCallback? onTap;

  const DifficultyTierPill({
    super.key,
    required this.assessment,
    required this.theme,
    this.onTap,
  });

  static Color colorForTier(DifficultyTier tier, {required bool isDark}) {
    return switch (tier) {
      DifficultyTier.beginner =>
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
      DifficultyTier.easy =>
        isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
      DifficultyTier.intermediate =>
        isDark ? const Color(0xFFFFD166) : const Color(0xFFB45309),
      DifficultyTier.advanced =>
        isDark ? const Color(0xFFFF924C) : const Color(0xFFC2410C),
      DifficultyTier.expert =>
        isDark ? const Color(0xFFFF5C77) : const Color(0xFFBE123C),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final c = colorForTier(assessment.tier, isDark: theme.isDark);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: c.withAlpha(theme.isDark ? 34 : 24),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withAlpha(theme.isDark ? 145 : 120), width: 1.0),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.signal_cellular_alt_rounded, size: 11, color: c),
            const SizedBox(width: 3),
            Text(
              l10n.t(assessment.l10nKey),
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
                color: c,
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return pill;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: pill,
    );
  }
}

/// Studio-polished Endless Mode wave clear / run summary modal with pinned footer CTAs.
class EndlessWaveModal extends StatelessWidget {
  final ClearLaneTheme theme;
  final int wave;
  final int streak;
  final int waveScore;
  final int runScore;
  final int bestWave;
  final int coinsEarned;
  final bool isGameOver;
  final DifficultyAssessment difficulty;
  final VoidCallback onHome;
  final VoidCallback onNewRun;
  final VoidCallback? onNextWave;

  const EndlessWaveModal({
    super.key,
    required this.theme,
    required this.wave,
    required this.streak,
    required this.waveScore,
    required this.runScore,
    required this.bestWave,
    required this.coinsEarned,
    required this.isGameOver,
    required this.difficulty,
    required this.onHome,
    required this.onNewRun,
    this.onNextWave,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = theme;
    final accent = isGameOver ? t.dangerColor : t.accent;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          decoration: BoxDecoration(
            color: t.cardBg.withAlpha(248),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: accent.withAlpha(165), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(130),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isGameOver
                              ? Icons.bolt_rounded
                              : Icons.all_inclusive_rounded,
                          size: 36,
                          color: accent,
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isGameOver
                                ? l10n.t('endlessGameOver')
                                : l10n.t('endlessWaveCleared'),
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              color: t.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: t.secondaryAccent.withAlpha(32),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                l10n.t('endlessWaveHud', {'wave': wave}),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: t.secondaryAccent,
                                ),
                              ),
                            ),
                            DifficultyTierPill(assessment: difficulty, theme: t),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: t.boardBg.withAlpha(210),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: t.surfaceBorder),
                          ),
                          child: Row(
                            children: [
                              _EndlessStat(
                                label: l10n.t('score'),
                                value: isGameOver ? '$runScore' : '+$waveScore',
                                color: t.accent,
                                muted: t.textMuted,
                              ),
                              _EndlessStat(
                                label: l10n.t('endlessRunScore'),
                                value: '$runScore',
                                color: t.textPrimary,
                                muted: t.textMuted,
                              ),
                              _EndlessStat(
                                label: l10n.t('endlessBestWave'),
                                value: '$bestWave',
                                color: t.goldText,
                                muted: t.textMuted,
                              ),
                            ],
                          ),
                        ),
                        if (!isGameOver) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const ClearLaneCoinIcon(size: 16, spin: false),
                                  const SizedBox(width: 4),
                                  Text(
                                    '+$coinsEarned',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: t.goldText,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                l10n.t('endlessStreakFmt', {'streak': streak}),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: t.secondaryAccent,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: t.textMuted.withAlpha(45)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: OutlinedButton(
                          key: const ValueKey('endless_home_btn'),
                          onPressed: onHome,
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            foregroundColor: t.textPrimary,
                            side: BorderSide(color: t.textMuted.withAlpha(110)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Icon(Icons.home_rounded, size: 22),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('endless_new_run_btn'),
                          onPressed: onNewRun,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.textPrimary,
                            side: BorderSide(color: t.textMuted.withAlpha(110)),
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.t('endlessNewRun'),
                              maxLines: 1,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      if (onNextWave != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Arcade3DButton(
                            key: const ValueKey('endless_next_wave_btn'),
                            height: 48,
                            radius: 14,
                            topColor: t.accent,
                            bottomColor: HSLColor.fromColor(t.accent)
                                .withLightness(
                                  (HSLColor.fromColor(t.accent).lightness - 0.14)
                                      .clamp(0.0, 1.0),
                                )
                                .toColor(),
                            textColor: t.onAccent,
                            onPressed: onNextWave,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    l10n.t('endlessNextWave'),
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.arrow_forward_rounded, size: 18),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EndlessStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color muted;

  const _EndlessStat({
    required this.label,
    required this.value,
    required this.color,
    required this.muted,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
