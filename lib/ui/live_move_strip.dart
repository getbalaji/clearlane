import 'dart:math';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../game/stage_blueprint.dart';
import '../l10n/app_strings.dart';

/// Pure logic helpers for the Live Move & Genius Tracker + Stage 3+ Blind Start.
class LiveMoveTrackerLogic {
  /// Stage 3+ Blind Start (Final Locked 2026-12-25):
  /// - Stages 1-2 (L1-20), Daily Challenge, Training, and 8/10 levels per stage: Always Open.
  /// - Stage 3+ L5 (Speed Sprint) and L9 (Hard) while UNCLEARED (`bestStars == 0`): Blind Start.
  /// - Replaying any already-cleared level (`bestStars > 0`): Open from frame 1.
  static bool shouldUseBlindStart({
    required bool isDaily,
    required bool isTraining,
    required StageAddress address,
    required Map<int, int> bestStars,
  }) {
    if (isDaily || isTraining) return false;
    if (address.stage < 3) return false;
    final isBlindSlot = address.levelInStage == 5 || address.levelInStage == 9;
    if (!isBlindSlot) return false;
    return (bestStars[address.globalLevel] ?? 0) <= 0;
  }

  /// Exact Model B live telemetry matching WinAchievementModal.
  static ({int liveYou, int projectedEffort, int liveDelta}) computeMetrics({
    required int totalArrows,
    required int activeArrows,
    required int bufferParks,
    required int blockedTaps,
    required int undosUsed,
    required int goal,
  }) {
    final clearedOrParked = max(0, totalArrows - activeArrows);
    final liveYou = clearedOrParked + bufferParks + blockedTaps + undosUsed;
    final projectedEffort = totalArrows + bufferParks + blockedTaps + undosUsed;
    final liveDelta = projectedEffort - goal;
    return (
      liveYou: liveYou,
      projectedEffort: projectedEffort,
      liveDelta: liveDelta,
    );
  }
}

/// Slim (~34dp) Jewel Sapphire 2.0 3-pill strip (`GOAL | YOU | ±Δ`) placed
/// between the Top HUD row and Exit Gates, with optional Stage 3+ Blind Start
/// cover & opt-in VIP Pre-Scan.
class LiveMoveTrackerStrip extends StatelessWidget {
  final ClearLaneTheme theme;
  final int goal;
  final int liveYou;
  final int liveDelta;
  final bool isSealed;
  final bool isVip;
  final VoidCallback onOpenTap;
  final VoidCallback onSealedTap;

  const LiveMoveTrackerStrip({
    super.key,
    required this.theme,
    required this.goal,
    required this.liveYou,
    required this.liveDelta,
    required this.isSealed,
    required this.isVip,
    required this.onOpenTap,
    required this.onSealedTap,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
      child: AnimatedSwitcher(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 200),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          if (disableAnimations) return child;
          return FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
              child: child,
            ),
          );
        },
        child: isSealed
            ? _buildBlindCover(context)
            : _buildOpenStrip(context),
      ),
    );
  }

  Widget _buildBlindCover(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = theme;
    final accent = isVip ? const Color(0xFFFFD84D) : t.accent;

    return Semantics(
      button: true,
      label: l10n.t('blindStartTitle'),
      child: InkWell(
        key: const ValueKey('blind_start_cover'),
        onTap: onSealedTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: t.isDark
                  ? [
                      const Color(0xFF1D3882).withAlpha(235),
                      const Color(0xFF13265C).withAlpha(245),
                      const Color(0xFF1D3882).withAlpha(235),
                    ]
                  : [
                      t.boardBg.withAlpha(240),
                      t.slotBg.withAlpha(240),
                    ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent.withAlpha(isVip ? 190 : 120),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withAlpha(isVip ? 55 : 28),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isVip ? Icons.visibility_rounded : Icons.lock_outline_rounded,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${l10n.t('blindStartTitle')} · ${isVip ? l10n.t('blindStartVipTap') : l10n.t('blindStartTapToReveal')}',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                      color: isVip ? const Color(0xFFFFE066) : t.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                isVip ? Icons.touch_app_rounded : Icons.info_outline_rounded,
                size: 14,
                color: t.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOpenStrip(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = theme;

    final (String deltaText, Color deltaColor, Color deltaBg) = liveDelta < 0
        ? (
            '👑 $liveDelta',
            const Color(0xFFFFD84D),
            const Color(0xFFFFD84D).withAlpha(t.isDark ? 36 : 42),
          )
        : (liveDelta == 0
            ? (
                '★ 0',
                const Color(0xFF38E8D8),
                const Color(0xFF38E8D8).withAlpha(t.isDark ? 32 : 38),
              )
            : (
                '▲ +$liveDelta',
                const Color(0xFFFFB347),
                const Color(0xFFFFB347).withAlpha(t.isDark ? 34 : 40),
              ));

    return Semantics(
      button: true,
      label: '${l10n.t('par')} $goal, ${l10n.t('you')} $liveYou, $deltaText',
      child: InkWell(
        key: const ValueKey('live_moves_strip'),
        onTap: onOpenTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 34,
          child: Row(
            children: [
              _TrackerPill(
                label: l10n.t('par'),
                value: '$goal',
                valueColor: t.textPrimary,
                bgColor: t.boardBg.withAlpha(220),
                borderColor: t.textMuted.withAlpha(65),
                mutedColor: t.textMuted,
              ),
              const SizedBox(width: 6),
              _TrackerPill(
                label: l10n.t('you'),
                value: '$liveYou',
                valueColor: t.accent,
                bgColor: t.boardBg.withAlpha(220),
                borderColor: t.accent.withAlpha(95),
                mutedColor: t.textMuted,
              ),
              const SizedBox(width: 6),
              _TrackerPill(
                label: l10n.t('livePace'),
                value: deltaText,
                valueColor: deltaColor,
                bgColor: deltaBg,
                borderColor: deltaColor.withAlpha(155),
                mutedColor: deltaColor.withAlpha(210),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackerPill extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final Color bgColor;
  final Color borderColor;
  final Color mutedColor;

  const _TrackerPill({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.bgColor,
    required this.borderColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1.15),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  color: mutedColor,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: valueColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Clean info dialog shown when a non-VIP player taps a sealed Blind Start strip.
class BlindStartInfoDialog extends StatelessWidget {
  final ClearLaneTheme theme;

  const BlindStartInfoDialog({super.key, required this.theme});

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: theme.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: theme.accent, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.t('blindStartTitle'),
                maxLines: 1,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: theme.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('blindStartDesc'),
            style: TextStyle(
              fontSize: 14,
              color: theme.textPrimary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.boardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFFFD84D).withAlpha(140),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.visibility_rounded,
                      size: 16,
                      color: Color(0xFFFFD84D),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD84D).withAlpha(42),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        l10n.t('previewTag'),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFE066),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.t('vipPreScanNote'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('close')),
        ),
      ],
    );
  }
}
