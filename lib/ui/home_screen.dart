import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../game/models.dart';
import '../game/stage_blueprint.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import '../services/account_service.dart';
import '../services/share_card_service.dart';
import '../services/sound_service.dart';
import 'compliance_and_account_sheets.dart';
import 'free_coins_sheet.dart';
import 'modals.dart';
import 'prestige_watermarks.dart';
import 'win_modal.dart';

/// Holds an in-memory snapshot when a player returns to Home mid-level,
/// allowing instant Resume (free, preserves exact state) OR Retry (uses 1 retry).
class PausedRunSnapshot {
  final int globalLevel;
  final bool isDaily;
  final ClearLaneLevel level;
  final List<ArrowTile> activeArrows;
  final List<ArrowColor> buffer;
  final List<ColorGate> gates;
  final int activeGateIndex;
  final int bufferCapacity;
  final int combo;
  final int maxCombo;
  final int bufferParks;
  final int blockedTaps;
  final int undosUsed;
  final int maxDrainChain;
  final int peakBufferCount;
  final int elapsedSeconds;
  final int? timeLimitSeconds;

  const PausedRunSnapshot({
    required this.globalLevel,
    required this.isDaily,
    required this.level,
    required this.activeArrows,
    required this.buffer,
    required this.gates,
    required this.activeGateIndex,
    required this.bufferCapacity,
    required this.combo,
    required this.maxCombo,
    required this.bufferParks,
    required this.blockedTaps,
    required this.undosUsed,
    required this.maxDrainChain,
    required this.peakBufferCount,
    required this.elapsedSeconds,
    required this.timeLimitSeconds,
  });
}

class ClearLaneHomeScreen extends StatelessWidget {
  final ProgressService progress;
  final AccountService? account;
  final PausedRunSnapshot? pausedRun;
  final VoidCallback onPlayFrontier;
  final VoidCallback onResumePaused;
  final ValueChanged<int> onPlaySpecificLevel;
  final VoidCallback onRetryPaused;
  final VoidCallback onPlayDaily;
  final ValueChanged<int> onStartPractice;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onStateChanged;
  final Future<void> Function()? onAccountDeleted;
  final VoidCallback? onReplayOpening;

  const ClearLaneHomeScreen({
    super.key,
    required this.progress,
    this.account,
    required this.pausedRun,
    required this.onPlayFrontier,
    required this.onResumePaused,
    required this.onPlaySpecificLevel,
    required this.onRetryPaused,
    required this.onPlayDaily,
    required this.onStartPractice,
    required this.onLanguageChanged,
    required this.onStateChanged,
    this.onAccountDeleted,
    this.onReplayOpening,
  });

  String _utcDateLabel() {
    final now = DateTime.now().toUtc();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  void _openThemeShop(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.84,
        child: ThemeShopSheet(
          progress: progress,
          onChanged: onStateChanged,
        ),
      ),
    );
  }

  void _openFreeCoins(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: FreeCoinsSheet(
          progress: progress,
          onChanged: onStateChanged,
        ),
      ),
    );
  }

  void _openVaults(BuildContext context, int activeStage) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.86,
        child: ProfileVaultsSheet(
          progress: progress,
          activeStage: activeStage,
          onLanguageChanged: onLanguageChanged,
          onChanged: onStateChanged,
        ),
      ),
    );
  }

  void _openStageSelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => FractionallySizedBox(
        heightFactor: 0.84,
        child: StageSelectorSheet(
          progress: progress,
          onSelectLevel: (globalLvl) {
            Navigator.of(sheetCtx).pop();
            onPlaySpecificLevel(globalLvl);
          },
        ),
      ),
    );
  }

  void _openScoreboard(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.84,
        child: ScoreboardSheet(progress: progress),
      ),
    );
  }

  void _openAccountPrivacy(BuildContext context) {
    final acc = account ?? AccountService();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: AccountAndComplianceSheet(
          progress: progress,
          account: acc,
          onChanged: onStateChanged,
          onAccountDeleted: () async {
            if (onAccountDeleted != null) {
              await onAccountDeleted!();
            } else {
              await acc.signOutToGuest();
              await progress.wipeAllData();
              onStateChanged();
            }
          },
        ),
      ),
    );
  }

  void _openSettings(BuildContext context, int activeStage) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => FractionallySizedBox(
        heightFactor: 0.84,
        child: SettingsRoadmapSheet(
          progress: progress,
          activeStage: activeStage,
          onLanguageChanged: onLanguageChanged,
          onStartPractice: () {
            Navigator.of(sheetCtx).pop();
            onStartPractice(activeStage);
          },
          onOpenAccountPrivacy: () {
            Navigator.of(sheetCtx).pop();
            _openAccountPrivacy(context);
          },
          onStateChanged: onStateChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = ThemeCatalog.byId(progress.selectedThemeId);
    final frontier = max(1, progress.currentGlobalLevel);
    final frontierStage = (frontier - 1) ~/ 10 + 1;
    final frontierLevelInStage = (frontier - 1) % 10 + 1;
    final stageStars = progress.starsInStage(frontierStage);
    final hasPaused = pausedRun != null && !pausedRun!.isDaily;
    final pausedStage =
        hasPaused ? (pausedRun!.globalLevel - 1) ~/ 10 + 1 : frontierStage;
    final pausedLevelInStage = hasPaused
        ? (pausedRun!.globalLevel - 1) % 10 + 1
        : frontierLevelInStage;
    final dailyDate = _utcDateLabel();
    final dailyBest = progress.topRunsForKey('daily_$dailyDate');
    final hasFreeCoinsReady = progress.hasClaimableFreeCoins;
    final activeMechanics = StageBlueprint.forGlobalLevel(frontier).activeMechanics;

    return Scaffold(
      body: ProceduralThemeBackdrop(
        theme: t,
        animate: !progress.reducedAnimations,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Brand Bar: Vibrant ClearLane Emblem + Rolling Coins + Settings
                Row(
                  children: [
                    GestureDetector(
                      key: const ValueKey('home_brand_emblem'),
                      onTap: onReplayOpening,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF4BF2E2), Color(0xFF1982C4)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withAlpha(110),
                            width: 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38BDF8).withAlpha(110),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              'ClearLane',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                color: t.textPrimary,
                                shadows: [
                                  Shadow(
                                    color: Colors.black.withAlpha(
                                      t.isDark ? 95 : 25,
                                    ),
                                    offset: const Offset(0, 2),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Text(
                            '★ ${progress.lifetimeStars} · 👑 ${progress.geniusCount}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: t.secondaryAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    RollingCoinPill(
                      coins: progress.coins,
                      theme: t,
                      onTap: () => _openFreeCoins(context),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      key: const ValueKey('home_settings_btn'),
                      tooltip: l10n.t('settings'),
                      onPressed: () => _openSettings(context, frontierStage),
                      icon: Icon(
                        Icons.settings_rounded,
                        color: t.textPrimary,
                        size: 23,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Hero Play / Resume Arcade Card
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.alphaBlend(
                          Colors.white.withAlpha(t.isDark ? 20 : 120),
                          t.cardBg,
                        ).withAlpha(248),
                        t.slotBg.withAlpha(222),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: t.accent.withAlpha(t.isDark ? 175 : 145),
                      width: 1.7,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(t.isDark ? 92 : 24),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: t.accent.withAlpha(t.isDark ? 68 : 34),
                        blurRadius: 18,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 3.5,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.white.withAlpha(t.isDark ? 130 : 210),
                                t.secondaryAccent.withAlpha(t.isDark ? 160 : 120),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: t.secondaryAccent.withAlpha(38),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: t.secondaryAccent.withAlpha(135),
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        l10n.t('stageHud', {
                                          'stage': frontierStage,
                                          'level': frontierLevelInStage,
                                        }),
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: t.secondaryAccent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '$stageStars/50 ★',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: t.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: (frontierLevelInStage - 1) / 10.0,
                                minHeight: 9,
                                backgroundColor: Colors.black.withAlpha(55),
                                valueColor: AlwaysStoppedAnimation<Color>(t.accent),
                              ),
                            ),
                            if (activeMechanics.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _ActiveMechanicsStrip(
                                mechanics: activeMechanics,
                                theme: t,
                                l10n: l10n,
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.t('freeRetriesShort', {
                                      'left': progress.retryPoolRemaining,
                                    }),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: t.textMuted,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${frontierLevelInStage - 1}/10 🎁',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: t.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Chunky 3D Hero Play/Resume Button with animated shimmer sweep!
                            Arcade3DButton(
                              key: const ValueKey('home_play_btn'),
                        height: 54,
                        radius: 17,
                        shimmer: true,
                        topColor: const Color(0xFF4CF4E0),
                        bottomColor: const Color(0xFF14A396),
                        textColor: const Color(0xFF061B1A),
                        onPressed: hasPaused ? onResumePaused : onPlayFrontier,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.play_arrow_rounded, size: 28),
                            const SizedBox(width: 4),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  hasPaused
                                      ? l10n.t('resumePlay', {
                                          'stage': pausedStage,
                                          'level': pausedLevelInStage,
                                        })
                                      : l10n.t('continuePlay', {
                                          'stage': frontierStage,
                                          'level': frontierLevelInStage,
                                        }),
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Secondary Quick Row: Retry / Replay Previous (retry-gated!) + Practice
                      Row(
                        children: [
                          if (hasPaused || frontier > 1) ...[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  if (hasPaused) {
                                    onRetryPaused();
                                  } else {
                                    onPlaySpecificLevel(frontier - 1);
                                  }
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: t.textPrimary,
                                  side: BorderSide(
                                    color: t.textMuted.withAlpha(105),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.refresh_rounded, size: 17),
                                label: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    hasPaused
                                        ? l10n.t('retry')
                                        : l10n.t('replayLast'),
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => onStartPractice(frontierStage),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: t.goldText,
                                side: BorderSide(
                                  color: t.goldText.withAlpha(140),
                                ),
                                minimumSize: const Size(0, 46),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.school_rounded, size: 17),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  l10n.t('practice'),
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Dedicated Vibrant Gold "Earn Free Coins" Banner Tile (with READY badge!)
                InkWell(
                  key: const ValueKey('home_free_coins_tile'),
                  onTap: () => _openFreeCoins(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF6B4706), Color(0xFF9E650B)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFFFDF6B),
                        width: 1.6,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFFB703).withAlpha(65),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFDF6B).withAlpha(45),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFFFDF6B).withAlpha(140),
                            ),
                          ),
                          child: const Center(
                            child: ClearLaneCoinIcon(size: 28, spin: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  l10n.t('freeCoins'),
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Text(
                                l10n.t('freeCoinsSub'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFFEAB0),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (hasFreeCoinsReady)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFC62828),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFC62828).withAlpha(110),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                l10n.t('readyBadge'),
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          )
                        else
                          Icon(
                            Directionality.of(context) == TextDirection.rtl
                                ? Icons.chevron_left_rounded
                                : Icons.chevron_right_rounded,
                            color: const Color(0xFFFFDF6B),
                            size: 26,
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Vibrant Coral/Sunset Daily Challenge Banner
                InkWell(
                  onTap: onPlayDaily,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: t.isDark
                            ? const [Color(0xFF4A1F38), Color(0xFF2D1B44)]
                            : const [Color(0xFFFFECE6), Color(0xFFFFF3E0)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFFFF924C).withAlpha(135),
                        width: 1.3,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF924C).withAlpha(42),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.calendar_today_rounded,
                            color: Color(0xFFFF924C),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  l10n.t('dailyChallenge'),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: t.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                dailyBest.isNotEmpty
                                    ? '$dailyDate · ${dailyBest.first.stars}★ · ${dailyBest.first.score}'
                                    : dailyDate,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: t.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: (t.isDark
                                    ? const Color(0xFFFF924C)
                                    : const Color(0xFFA84300))
                                .withAlpha(t.isDark ? 45 : 28),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.t('play'),
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: t.isDark
                                    ? const Color(0xFFFF924C)
                                    : const Color(0xFFA84300),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Color-Coded 4-Tile Hub Navigation Grid
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.24,
                  children: [
                    _HubTile(
                      icon: Icons.map_rounded,
                      label: l10n.t('stages'),
                      subtitle: l10n.t('stageLabel', {'stage': frontierStage}),
                      accent: const Color(0xFF38BDF8),
                      gradStart: t.isDark
                          ? const Color(0xFF15346A)
                          : const Color(0xFFE3F2FD),
                      gradEnd: t.isDark
                          ? const Color(0xFF1A2552)
                          : const Color(0xFFD6E9FA),
                      theme: t,
                      onTap: () => _openStageSelector(context),
                    ),
                    _HubTile(
                      icon: Icons.leaderboard_rounded,
                      label: l10n.t('scoreboard'),
                      subtitle: '★ ${progress.lifetimeStars} · 👑 ${progress.geniusCount}',
                      accent: const Color(0xFF2EC4B6),
                      gradStart: t.isDark
                          ? const Color(0xFF113F46)
                          : const Color(0xFFE0F7F4),
                      gradEnd: t.isDark
                          ? const Color(0xFF142A3E)
                          : const Color(0xFFCDEEE9),
                      theme: t,
                      onTap: () => _openScoreboard(context),
                    ),
                    _HubTile(
                      icon: Icons.emoji_events_rounded,
                      label: l10n.t('vaults'),
                      subtitle: '$stageStars/50 ★',
                      accent: const Color(0xFFFFCF40),
                      gradStart: t.isDark
                          ? const Color(0xFF473513)
                          : const Color(0xFFFFF8E1),
                      gradEnd: t.isDark
                          ? const Color(0xFF2B2216)
                          : const Color(0xFFFFECB3),
                      theme: t,
                      onTap: () => _openVaults(context, frontierStage),
                    ),
                    _HubTile(
                      icon: Icons.palette_rounded,
                      label: l10n.t('themes'),
                      subtitle: l10n.themeNameById(t.id, t.name),
                      accent: const Color(0xFFA78BFA),
                      gradStart: t.isDark
                          ? const Color(0xFF361F5E)
                          : const Color(0xFFF3E8FF),
                      gradEnd: t.isDark
                          ? const Color(0xFF231847)
                          : const Color(0xFFE5D4FF),
                      theme: t,
                      onTap: () => _openThemeShop(context),
                    ),
                  ],
                ),
              ],
            ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color accent;
  final Color gradStart;
  final Color gradEnd;
  final ClearLaneTheme theme;
  final VoidCallback onTap;

  const _HubTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.accent,
    required this.gradStart,
    required this.gradEnd,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [gradStart, gradEnd],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withAlpha(115), width: 1.3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: accent.withAlpha(42),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: accent),
            ),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: theme.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Browse every unlocked Stage & Level.
/// Clearly informs players that replaying any already-cleared level uses 1 Retry.
class StageSelectorSheet extends StatelessWidget {
  final ProgressService progress;
  final ValueChanged<int> onSelectLevel;

  const StageSelectorSheet({
    super.key,
    required this.progress,
    required this.onSelectLevel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = ThemeCatalog.byId(progress.selectedThemeId);
    final frontier = max(1, progress.currentGlobalLevel);
    final maxStage = (frontier - 1) ~/ 10 + 1;

    return Container(
      decoration: BoxDecoration(
        color: t.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('stageSelect'),
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                  ),
                ],
              ),
            ),
            // Transparent notice explaining the anti-loophole Retry rule!
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: t.secondaryAccent.withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.secondaryAccent.withAlpha(90)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.refresh_rounded,
                      size: 15,
                      color: t.secondaryAccent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.t('replayRetryNotice', {
                          'left': progress.retryPoolRemaining,
                        }),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                key: const ValueKey('stage_selector_list'),
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                itemCount: maxStage,
                itemBuilder: (context, idx) {
                  final stage = maxStage - idx;
                  final stageStars = progress.starsInStage(stage);
                  final startLv = (stage - 1) * 10 + 1;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.boardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.textMuted.withAlpha(40)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.t('stageLabel', {'stage': stage}),
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w900,
                                  color: t.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '$stageStars/50 ★',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: t.secondaryAccent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: 10,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 5,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 0.88,
                          ),
                          itemBuilder: (context, i) {
                            final globalLv = startLv + i;
                            final unlocked = globalLv <= frontier;
                            final isCurrent = globalLv == frontier;
                            final stars = progress.bestStars[globalLv] ?? 0;
                            final isGenius =
                                progress.geniusLevels.contains(globalLv);
                            final isFiveStar = !isGenius && stars >= 5;
                            final tileWatermark = !unlocked
                                ? PrestigeWatermarkKind.none
                                : (isGenius
                                    ? PrestigeWatermarkKind.geniusCrown
                                    : (isFiveStar
                                        ? PrestigeWatermarkKind.fiveStarCrest
                                        : PrestigeWatermarkKind.none));

                            return InkWell(
                              onTap: unlocked
                                  ? () => onSelectLevel(globalLv)
                                  : null,
                              borderRadius: BorderRadius.circular(12),
                              child: Opacity(
                                opacity: unlocked ? 1.0 : 0.35,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? t.accent.withAlpha(42)
                                        : (isGenius
                                            ? const Color(0xFFFFD84D)
                                                .withAlpha(t.isDark ? 28 : 42)
                                            : (isFiveStar
                                                ? const Color(0xFFFFCA3A)
                                                    .withAlpha(t.isDark ? 16 : 26)
                                                : t.slotBg)),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isCurrent
                                          ? t.accent
                                          : (isGenius
                                              ? const Color(0xFFFFD84D)
                                                  .withAlpha(210)
                                              : (isFiveStar
                                                  ? const Color(0xFFFFCA3A)
                                                      .withAlpha(165)
                                                  : Colors.transparent)),
                                      width: isCurrent
                                          ? 1.8
                                          : (isGenius ? 1.5 : 1.1),
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10.8),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 2,
                                              vertical: 2,
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    '${i + 1}${isGenius ? '👑' : ''}',
                                                    maxLines: 1,
                                                    style: TextStyle(
                                                      fontSize: 14.5,
                                                      fontWeight: FontWeight.w900,
                                                      color: t.textPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 1),
                                                  Text(
                                                    unlocked
                                                        ? (stars > 0 ? '$stars★' : '▶')
                                                        : '🔒',
                                                    maxLines: 1,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: stars > 0
                                                          ? t.goldText
                                                          : t.accent,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (tileWatermark !=
                                            PrestigeWatermarkKind.none)
                                          Positioned.fill(
                                            child: PrestigeWatermarkOverlay(
                                              key: ValueKey(
                                                'stage_tile_wm_$globalLv',
                                              ),
                                              kind: tileWatermark,
                                              surface: PrestigeWatermarkSurface
                                                  .stageTile,
                                              isDark: t.isDark,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Personal Scoreboard + 5-Bar Play Style Profile.
class ScoreboardSheet extends StatelessWidget {
  final ProgressService progress;

  const ScoreboardSheet({super.key, required this.progress});

  String _formatClock(int sec) {
    final safe = max(0, sec);
    final m = safe ~/ 60;
    final s = safe % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = ThemeCatalog.byId(progress.selectedThemeId);
    final style = progress.aggregatedPlayStyle;

    final entries = <(String, LocalRunRecord)>[];
    for (final e in progress.personalScores.entries) {
      if (e.value.isNotEmpty) {
        entries.add((e.key, e.value.first));
      }
    }
    entries.sort((a, b) => b.$2.score.compareTo(a.$2.score));

    return Container(
      decoration: BoxDecoration(
        color: t.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('scoreboard'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.surfaceBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _ScorePill(
                    text: l10n.t('starsTotal', {'stars': progress.lifetimeStars}),
                    color: t.goldText,
                    bg: t.boardBg,
                  ),
                  _ScorePill(
                    text: l10n.t('geniusCount', {'count': progress.geniusCount}),
                    color: t.accent,
                    bg: t.boardBg,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: t.accent.withAlpha(22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.accent.withAlpha(80)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.public_rounded, size: 16, color: t.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.t('globalComingSoon'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.t('personalTop'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: t.boardBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    l10n.t('noScoresYet'),
                    style: TextStyle(fontSize: 13.5, color: t.textMuted),
                  ),
                )
              else
                for (final item in entries.take(12))
                  Builder(
                    builder: (_) {
                      final lvlNum = item.$1.startsWith('lvl_')
                          ? int.tryParse(item.$1.substring(4))
                          : null;
                      final rowGenius = item.$2.isGenius ||
                          (lvlNum != null &&
                              progress.geniusLevels.contains(lvlNum));
                      final rowFiveStar = !rowGenius &&
                          (item.$2.stars >= 5 ||
                              (lvlNum != null &&
                                  (progress.bestStars[lvlNum] ?? 0) >= 5));
                      final rowWatermark = rowGenius
                          ? PrestigeWatermarkKind.geniusCrown
                          : (rowFiveStar
                              ? PrestigeWatermarkKind.fiveStarCrest
                              : PrestigeWatermarkKind.none);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: rowGenius
                              ? Color.alphaBlend(
                                  const Color(0xFFFFD84D)
                                      .withAlpha(t.isDark ? 20 : 28),
                                  t.boardBg,
                                )
                              : (rowFiveStar
                                  ? Color.alphaBlend(
                                      const Color(0xFFFFCA3A)
                                          .withAlpha(t.isDark ? 12 : 18),
                                      t.boardBg,
                                    )
                                  : t.boardBg),
                          borderRadius: BorderRadius.circular(12),
                          border: rowWatermark != PrestigeWatermarkKind.none
                              ? Border.all(
                                  color: (rowGenius
                                          ? const Color(0xFFFFD84D)
                                          : const Color(0xFFFFCA3A))
                                      .withAlpha(rowGenius ? 155 : 105),
                                  width: rowGenius ? 1.2 : 1.0,
                                )
                              : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11.2),
                          child: Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 5,
                                      child: Text(
                                        _friendlyKeyLabel(item.$1, l10n),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: t.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      flex: 5,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: Text(
                                          '→${item.$2.playerEffort} · ${_formatClock(item.$2.elapsedSeconds)} · ${item.$2.stars}★${rowGenius ? '👑' : ''}',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: t.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    SizedBox(
                                      width: 44,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: Text(
                                          '${item.$2.score}',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: t.secondaryAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (rowWatermark != PrestigeWatermarkKind.none)
                                Positioned.fill(
                                  child: PrestigeWatermarkOverlay(
                                    key: ValueKey('score_row_wm_${item.$1}'),
                                    kind: rowWatermark,
                                    surface:
                                        PrestigeWatermarkSurface.scoreboardRow,
                                    isDark: t.isDark,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              const SizedBox(height: 16),
              Text(
                l10n.t('playStyle'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              _ProfileBarRow(label: l10n.t('planning'), value: style.planning, theme: t),
              _ProfileBarRow(label: l10n.t('precision'), value: style.precision, theme: t),
              _ProfileBarRow(label: l10n.t('memory'), value: style.memory, theme: t),
              _ProfileBarRow(label: l10n.t('speed'), value: style.speed, theme: t),
              _ProfileBarRow(label: l10n.t('focus'), value: style.focus, theme: t),
              const SizedBox(height: 4),
              Text(
                l10n.t('playStyleNote'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                  color: t.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
          ],
        ),
      ),
    );
  }

  String _friendlyKeyLabel(String key, AppStrings l10n) {
    if (key.startsWith('daily_')) {
      return l10n.t('dailyTitle', {'date': key.substring(6)});
    }
    if (key.startsWith('lvl_')) {
      final lv = int.tryParse(key.substring(4)) ?? 1;
      final st = (lv - 1) ~/ 10 + 1;
      final li = (lv - 1) % 10 + 1;
      return l10n.t('stageHud', {'stage': st, 'level': li});
    }
    return key;
  }
}

/// Settings, 24-Language Switcher, Visual Share Poster, Rules Legend & Roadmap.
class SettingsRoadmapSheet extends StatefulWidget {
  final ProgressService progress;
  final int activeStage;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onStartPractice;
  final VoidCallback? onOpenAccountPrivacy;
  final VoidCallback onStateChanged;

  const SettingsRoadmapSheet({
    super.key,
    required this.progress,
    required this.activeStage,
    required this.onLanguageChanged,
    required this.onStartPractice,
    this.onOpenAccountPrivacy,
    required this.onStateChanged,
  });

  @override
  State<SettingsRoadmapSheet> createState() => _SettingsRoadmapSheetState();
}

class _SettingsRoadmapSheetState extends State<SettingsRoadmapSheet> {
  static const _roadmapItems = [
    (1, 1, 10, 'rmDesc1', true, false),
    (2, 11, 20, 'rmDesc2', true, false),
    (3, 21, 30, 'rmDesc3', true, false),
    (4, 31, 40, 'rmDesc4', true, false),
    (5, 41, 50, 'rmDesc5', true, false),
    (6, 51, 60, 'rmDesc6', true, false),
    (7, 61, 70, 'rmDesc7', true, false),
    (8, 71, 80, 'rmDesc8', true, false),
    (9, 81, 90, 'rmDesc9', true, false),
    (10, 91, 0, 'rmDesc10', true, true),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = ThemeCatalog.byId(widget.progress.selectedThemeId);

    return Material(
      color: t.cardBg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('settings'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.surfaceBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
              Material(
                color: t.boardBg,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        key: const ValueKey('settings_music_switch'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.t('music'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                        value: widget.progress.musicEnabled,
                        activeThumbColor: t.accent,
                        onChanged: (val) {
                          setState(() {
                            widget.progress.musicEnabled = val;
                          });
                          SoundService.instance.syncPreferences(
                            sfx: widget.progress.sfxEnabled,
                            haptics: widget.progress.hapticsEnabled,
                            music: val,
                            newSfxVolume: widget.progress.sfxVolume,
                            newMusicVolume: widget.progress.musicVolume,
                          );
                          SoundService.instance.playUiClick();
                          widget.progress.save();
                          widget.onStateChanged();
                        },
                      ),
                      if (widget.progress.musicEnabled)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Icon(Icons.volume_down_rounded,
                                  size: 18, color: t.textMuted),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  l10n.t('musicVolume'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.textMuted,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Slider(
                                  key: const ValueKey('settings_music_volume_slider'),
                                  value: widget.progress.musicVolume,
                                  min: 0.0,
                                  max: 1.0,
                                  activeColor: t.accent,
                                  onChanged: (val) {
                                    setState(() {
                                      widget.progress.musicVolume = val;
                                    });
                                    SoundService.instance.syncPreferences(
                                      sfx: widget.progress.sfxEnabled,
                                      haptics: widget.progress.hapticsEnabled,
                                      music: widget.progress.musicEnabled,
                                      newSfxVolume: widget.progress.sfxVolume,
                                      newMusicVolume: val,
                                    );
                                  },
                                  onChangeEnd: (_) {
                                    widget.progress.save();
                                    widget.onStateChanged();
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      Divider(height: 1, color: t.textMuted.withAlpha(35)),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.t('soundEffects'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                        value: widget.progress.sfxEnabled,
                        activeThumbColor: t.accent,
                        onChanged: (val) {
                          setState(() {
                            widget.progress.sfxEnabled = val;
                          });
                          SoundService.instance.syncPreferences(
                            sfx: val,
                            haptics: widget.progress.hapticsEnabled,
                            music: widget.progress.musicEnabled,
                            newSfxVolume: widget.progress.sfxVolume,
                            newMusicVolume: widget.progress.musicVolume,
                          );
                          if (val) SoundService.instance.playUiClick();
                          widget.progress.save();
                          widget.onStateChanged();
                        },
                      ),
                      if (widget.progress.sfxEnabled)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Icon(Icons.graphic_eq_rounded,
                                  size: 18, color: t.textMuted),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  l10n.t('sfxVolume'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.textMuted,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Slider(
                                  key: const ValueKey('settings_sfx_volume_slider'),
                                  value: widget.progress.sfxVolume,
                                  min: 0.0,
                                  max: 1.0,
                                  activeColor: t.accent,
                                  onChanged: (val) {
                                    setState(() {
                                      widget.progress.sfxVolume = val;
                                    });
                                    SoundService.instance.syncPreferences(
                                      sfx: widget.progress.sfxEnabled,
                                      haptics: widget.progress.hapticsEnabled,
                                      music: widget.progress.musicEnabled,
                                      newSfxVolume: val,
                                      newMusicVolume: widget.progress.musicVolume,
                                    );
                                  },
                                  onChangeEnd: (_) {
                                    SoundService.instance.playUiClick();
                                    widget.progress.save();
                                    widget.onStateChanged();
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      Divider(height: 1, color: t.textMuted.withAlpha(35)),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.t('haptics'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                        value: widget.progress.hapticsEnabled,
                        activeThumbColor: t.accent,
                        onChanged: (val) {
                          setState(() {
                            widget.progress.hapticsEnabled = val;
                          });
                          SoundService.instance.syncPreferences(
                            sfx: widget.progress.sfxEnabled,
                            haptics: val,
                            music: widget.progress.musicEnabled,
                            newSfxVolume: widget.progress.sfxVolume,
                            newMusicVolume: widget.progress.musicVolume,
                          );
                          widget.progress.save();
                          widget.onStateChanged();
                        },
                      ),
                      Divider(height: 1, color: t.textMuted.withAlpha(35)),
                      SwitchListTile(
                        key: const ValueKey('settings_live_moves_switch'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.t('liveMovesHud'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                        value: widget.progress.showLiveMovesHud,
                        activeThumbColor: t.accent,
                        onChanged: (val) {
                          setState(() {
                            widget.progress.showLiveMovesHud = val;
                          });
                          SoundService.instance.playUiClick();
                          widget.progress.save();
                          widget.onStateChanged();
                        },
                      ),
                      Divider(height: 1, color: t.textMuted.withAlpha(35)),
                      SwitchListTile(
                        key: const ValueKey('settings_reduced_motion_switch'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.t('reducedMotion'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                        value: widget.progress.reducedAnimations,
                        activeThumbColor: t.accent,
                        onChanged: (val) {
                          setState(() {
                            widget.progress.reducedAnimations = val;
                          });
                          SoundService.instance.playUiClick();
                          widget.progress.save();
                          widget.onStateChanged();
                        },
                      ),
                      Divider(height: 1, color: t.textMuted.withAlpha(35)),
                      SwitchListTile(
                        key: const ValueKey('settings_color_blind_switch'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.t('colorBlindSymbols'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                        value: widget.progress.colorBlindSymbols,
                        activeThumbColor: t.accent,
                        onChanged: (val) {
                          setState(() {
                            widget.progress.colorBlindSymbols = val;
                          });
                          SoundService.instance.playUiClick();
                          widget.progress.save();
                          widget.onStateChanged();
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.t('language'),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: widget.progress.languageCode,
                dropdownColor: t.cardBg,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: t.boardBg,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'system',
                    child: Text(
                      l10n.t('systemDefault'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.textPrimary, fontSize: 14),
                    ),
                  ),
                  for (final code in AppStrings.supportedCodes)
                    DropdownMenuItem(
                      value: code,
                      child: Text(
                        AppStrings.displayNameForCode(code),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.textPrimary, fontSize: 14),
                      ),
                    ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  widget.onLanguageChanged(val);
                  setState(() {});
                },
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.onOpenAccountPrivacy != null)
                    ActionChip(
                      avatar: Icon(Icons.verified_user_rounded, size: 17, color: t.accent),
                      label: Text(
                        l10n.t('accountPrivacy'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      backgroundColor: t.boardBg,
                      labelStyle: TextStyle(color: t.textPrimary, fontSize: 13),
                      onPressed: widget.onOpenAccountPrivacy,
                    ),
                  ActionChip(
                    avatar: Icon(Icons.help_outline_rounded, size: 17, color: t.accent),
                    label: Text(
                      l10n.t('howMovesWork'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    backgroundColor: t.boardBg,
                    labelStyle: TextStyle(color: t.textPrimary, fontSize: 13),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => MoveLegendDialog(theme: t),
                      );
                    },
                  ),
                  ActionChip(
                    avatar: Icon(Icons.school_rounded, size: 17, color: t.goldText),
                    label: Text(
                      l10n.t('practiceStage', {'stage': widget.activeStage}),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    backgroundColor: t.boardBg,
                    labelStyle: TextStyle(color: t.textPrimary, fontSize: 13),
                    onPressed: widget.onStartPractice,
                  ),
                  ActionChip(
                    avatar: Icon(Icons.share_rounded, size: 17, color: t.secondaryAccent),
                    label: Text(
                      l10n.t('sharePosterBtn'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    backgroundColor: t.boardBg,
                    labelStyle: TextStyle(color: t.textPrimary, fontSize: 13),
                    onPressed: () async {
                      final caption = l10n.t('shareCaptionInvite', {
                        'stage': widget.progress.currentStage,
                        'stars': widget.progress.lifetimeStars,
                        'url': ShareCardService.playStoreUrl,
                      });
                      final shared = await ShareCardService.sharePosterCard(
                        context: context,
                        theme: t,
                        headline: l10n.t('posterBeatMe'),
                        statLine:
                            '${l10n.t('stageLabel', {'stage': widget.progress.currentStage})}  •  ${widget.progress.lifetimeStars} ★  •  ${widget.progress.geniusCount} 👑',
                        subtitle: l10n.t('posterSub'),
                        badgeLine: l10n.t('posterPlayFree'),
                        caption: caption,
                        shareTitle: l10n.t('shareApp'),
                        fileName: 'clearlane_invite.png',
                      );
                      if (shared) {
                        final bonus = widget.progress
                            .recordSocialShareAndMaybeGrantWeeklyBonus();
                        if (bonus > 0) {
                          widget.onStateChanged();
                        }
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                l10n.t('roadmap'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.t('roadmapNote'),
                style: TextStyle(fontSize: 12, color: t.textMuted),
              ),
              const SizedBox(height: 8),
              for (final r in _roadmapItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          r.$5 ? Icons.check_circle_rounded : Icons.auto_awesome_rounded,
                          size: 15,
                          color: r.$5 ? const Color(0xFF2EC4B6) : t.secondaryAccent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: r.$6
                                    ? l10n.t('roadmapStagePlus', {
                                        'stage': r.$1,
                                        'from': r.$2,
                                      })
                                    : l10n.t('roadmapStageRange', {
                                        'stage': r.$1,
                                        'from': r.$2,
                                        'to': r.$3,
                                      }),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: r.$5 ? t.accent : t.textMuted,
                                ),
                              ),
                              TextSpan(
                                text: '  ${l10n.t(r.$4)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: r.$5 ? t.textPrimary : t.textMuted,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!r.$5) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: t.secondaryAccent.withAlpha(32),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: t.secondaryAccent.withAlpha(110),
                              width: 0.9,
                            ),
                          ),
                          child: Text(
                            l10n.t('comingSoonTag'),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                              color: t.secondaryAccent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Center(
                child: Text(
                  'ClearLane: Arrow Jam Puzzle · v1.5.2',
                  style: TextStyle(fontSize: 12, color: t.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
          ],
        ),
      ),
    );
  }
}

class _ActiveMechanicsStrip extends StatelessWidget {
  final List<ClearLaneMechanic> mechanics;
  final ClearLaneTheme theme;
  final AppStrings l10n;

  const _ActiveMechanicsStrip({
    required this.mechanics,
    required this.theme,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, Color)>[];
    for (final m in mechanics) {
      switch (m) {
        case ClearLaneMechanic.stone:
          items.add((Icons.shield_rounded, l10n.t('mechStone'), const Color(0xFF94A3B8)));
        case ClearLaneMechanic.mystery:
          items.add((Icons.help_outline_rounded, l10n.t('mechMystery'), const Color(0xFFCC5ED9)));
        case ClearLaneMechanic.ice:
          items.add((Icons.ac_unit_rounded, l10n.t('mechIce'), const Color(0xFF38BDF8)));
        case ClearLaneMechanic.keyLock:
          items.add((Icons.vpn_key_rounded, l10n.t('mechKeyLock'), const Color(0xFFFFD02C)));
        case ClearLaneMechanic.long2:
          items.add((Icons.double_arrow_rounded, l10n.t('mechLong2'), const Color(0xFF1F96F5)));
        case ClearLaneMechanic.portal:
          items.add((Icons.sync_alt_rounded, l10n.t('mechPortal'), const Color(0xFF00E5FF)));
        case ClearLaneMechanic.bomb:
          items.add((Icons.local_fire_department_rounded, l10n.t('mechBomb'), const Color(0xFFFF4F64)));
        case ClearLaneMechanic.dualGate:
          items.add((Icons.view_column_rounded, l10n.t('mechDualGate'), const Color(0xFF00C996)));
      }
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final it in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: it.$3.withAlpha(theme.isDark ? 38 : 26),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: it.$3.withAlpha(theme.isDark ? 120 : 100),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(it.$1, size: 12.5, color: it.$3),
                const SizedBox(width: 4),
                Text(
                  it.$2,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: theme.isDark ? Colors.white.withAlpha(230) : theme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ScorePill extends StatelessWidget {
  final String text;
  final Color color;
  final Color bg;

  const _ScorePill({
    required this.text,
    required this.color,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _ProfileBarRow extends StatelessWidget {
  final String label;
  final int value;
  final ClearLaneTheme theme;

  const _ProfileBarRow({
    required this.label,
    required this.value,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: theme.textMuted),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (value / 100.0).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: theme.slotBg,
                valueColor: AlwaysStoppedAnimation<Color>(theme.accent),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 30,
            child: Text(
              '$value',
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: theme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
