import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../game/stage_blueprint.dart';
import '../l10n/app_strings.dart';

/// Pure logic helpers for the Live Move & Genius Tracker + Stage 3+ Blind Start.
class LiveMoveTrackerLogic {
  /// Stage 3+ Blind Start (Final Locked 2026-12-26):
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

/// Sleek unified (~30dp) Jewel Sapphire glass capsule (`GOAL 33 │ YOU 3 │ 👑 -3`)
/// positioned below the interactive arrow board (above the Buffer Dock) with
/// 8dp thumb clearance and zero-jump Stage 3+ Blind Start + VIP Pre-Scan morph.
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
      // 8dp top thumb clearance below the arrow grid + matching 14dp dock inset
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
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
              scale: Tween<double>(begin: 0.97, end: 1.0).animate(anim),
              child: child,
            ),
          );
        },
        child: isSealed
            ? _buildBlindCover(context)
            : _buildUnifiedCapsule(context),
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Center(
            child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                t.boardBg.withAlpha(t.isDark ? 235 : 245),
                t.slotBg.withAlpha(t.isDark ? 245 : 240),
                t.boardBg.withAlpha(t.isDark ? 235 : 245),
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent.withAlpha(isVip ? 190 : 120),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withAlpha(isVip ? 42 : 18),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isVip ? Icons.visibility_rounded : Icons.lock_outline_rounded,
                size: 14,
                color: isVip ? t.goldText : accent,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${l10n.t('blindStartTitle')} · ${isVip ? l10n.t('blindStartVipTap') : l10n.t('blindStartTapToReveal')}',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                      color: isVip ? t.goldText : t.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                isVip ? Icons.touch_app_rounded : Icons.info_outline_rounded,
                size: 13.5,
                color: t.textMuted,
              ),
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnifiedCapsule(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = theme;

    final (String deltaText, Color deltaColor) = liveDelta < 0
        ? ('👑 $liveDelta', t.goldText)
        : (liveDelta == 0
            ? ('★ 0', t.cyanText)
            : ('▲ +$liveDelta', t.warningText));

    final capsuleBorder = liveDelta < 0
        ? t.goldText.withAlpha(135)
        : (liveDelta == 0
            ? t.accent.withAlpha(85)
            : t.warningText.withAlpha(115));

    final dividerColor = t.textMuted.withAlpha(t.isDark ? 55 : 70);

    return Semantics(
      button: true,
      label: '${l10n.t('par')} $goal, ${l10n.t('you')} $liveYou, $deltaText',
      child: InkWell(
        key: const ValueKey('live_moves_strip'),
        onTap: onOpenTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Center(
            child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: t.boardBg.withAlpha(t.isDark ? 215 : 240),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: capsuleBorder, width: 1.15),
          ),
          child: Row(
            children: [
              _CapsuleSegment(
                label: l10n.t('par'),
                value: '$goal',
                valueColor: t.textPrimary,
                mutedColor: t.textMuted,
              ),
              Container(width: 1, height: 14, color: dividerColor),
              _CapsuleSegment(
                label: l10n.t('you'),
                value: '$liveYou',
                valueColor: t.accent,
                mutedColor: t.textMuted,
              ),
              Container(width: 1, height: 14, color: dividerColor),
              _CapsuleDeltaSegment(
                value: deltaText,
                valueColor: deltaColor,
              ),
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }
}

class _CapsuleSegment extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final Color mutedColor;

  const _CapsuleSegment({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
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
                  fontSize: 13,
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

class _CapsuleDeltaSegment extends StatelessWidget {
  final String value;
  final Color valueColor;

  const _CapsuleDeltaSegment({
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean info dialog shown when a non-VIP player taps a sealed Blind Start capsule.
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
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: theme.goldText,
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
