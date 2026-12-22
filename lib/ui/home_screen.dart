import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme_catalog.dart';
import '../game/models.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import 'modals.dart';
import 'win_modal.dart';

/// Holds an in-memory snapshot when a player returns to Home mid-level,
/// allowing instant Resume OR Retry right from the Home Hub.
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
  final PausedRunSnapshot? pausedRun;
  final VoidCallback onPlayFrontier;
  final VoidCallback onResumePaused;
  final ValueChanged<int> onPlaySpecificLevel;
  final VoidCallback onPlayDaily;
  final ValueChanged<int> onStartPractice;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onStateChanged;

  const ClearLaneHomeScreen({
    super.key,
    required this.progress,
    required this.pausedRun,
    required this.onPlayFrontier,
    required this.onResumePaused,
    required this.onPlaySpecificLevel,
    required this.onPlayDaily,
    required this.onStartPractice,
    required this.onLanguageChanged,
    required this.onStateChanged,
  });

  String _utcDateLabel() {
    final now = DateTime.now().toUtc();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  void _openThemeShop(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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

  void _openVaults(BuildContext context, int activeStage) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.84,
        child: ScoreboardSheet(progress: progress),
      ),
    );
  }

  void _openSettings(BuildContext context, int activeStage) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
    final pausedStage = hasPaused ? (pausedRun!.globalLevel - 1) ~/ 10 + 1 : frontierStage;
    final pausedLevelInStage =
        hasPaused ? (pausedRun!.globalLevel - 1) % 10 + 1 : frontierLevelInStage;
    final dailyDate = _utcDateLabel();
    final dailyBest = progress.topRunsForKey('daily_$dailyDate');

    return Scaffold(
      body: ProceduralThemeBackdrop(
        theme: t,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Brand Bar: ClearLane + Coins + Settings Gear
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [t.accent, t.secondaryAccent],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.black,
                        size: 24,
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
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                                color: t.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            '★ ${progress.lifetimeStars} · 👑 ${progress.geniusCount}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: t.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => _openThemeShop(context),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: t.boardBg.withAlpha(220),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: t.secondaryAccent.withAlpha(120),
                          ),
                        ),
                        child: Text(
                          '🪙 ${progress.coins}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: t.secondaryAccent,
                          ),
                        ),
                      ),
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

                const SizedBox(height: 16),

                // Hero Play / Resume Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: t.cardBg.withAlpha(235),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: t.accent.withAlpha(110),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(t.isDark ? 95 : 28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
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
                                color: t.secondaryAccent.withAlpha(32),
                                borderRadius: BorderRadius.circular(12),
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
                                    fontSize: 12.5,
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
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: t.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: (frontierLevelInStage - 1) / 10.0,
                          minHeight: 8,
                          backgroundColor: t.slotBg,
                          valueColor: AlwaysStoppedAnimation<Color>(t.accent),
                        ),
                      ),
                      const SizedBox(height: 6),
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
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: t.textMuted,
                              ),
                            ),
                          ),
                          Text(
                            '${frontierLevelInStage - 1}/10 🎁',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: t.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Primary CTA: Resume paused run OR Play Next Level
                      SizedBox(
                        height: 50,
                        child: FilledButton.icon(
                          key: const ValueKey('home_play_btn'),
                          onPressed: hasPaused ? onResumePaused : onPlayFrontier,
                          style: FilledButton.styleFrom(
                            backgroundColor: t.accent,
                            foregroundColor:
                                t.isDark ? const Color(0xFF0A1416) : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 26),
                          label: FittedBox(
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
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Secondary Quick Row: Retry / Replay Previous + Practice
                      Row(
                        children: [
                          if (hasPaused || frontier > 1) ...[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  if (hasPaused) {
                                    onPlaySpecificLevel(pausedRun!.globalLevel);
                                  } else {
                                    onPlaySpecificLevel(frontier - 1);
                                  }
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: t.textPrimary,
                                  side: BorderSide(
                                    color: t.textMuted.withAlpha(90),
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
                                      fontSize: 12,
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
                                foregroundColor: const Color(0xFFFFCA3A),
                                side: BorderSide(
                                  color: const Color(0xFFFFCA3A).withAlpha(110),
                                ),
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
                                    fontSize: 12,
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

                const SizedBox(height: 12),

                // Global Daily Challenge Banner
                InkWell(
                  onTap: onPlayDaily,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: t.cardBg.withAlpha(220),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: t.secondaryAccent.withAlpha(90),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: t.secondaryAccent.withAlpha(32),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.calendar_today_rounded,
                            color: t.secondaryAccent,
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
                                    fontSize: 14,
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
                                  fontSize: 11.5,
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
                            color: t.secondaryAccent.withAlpha(35),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.t('play'),
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: t.secondaryAccent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // 4-Tile Hub Navigation Grid
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.22,
                  children: [
                    _HubTile(
                      icon: Icons.map_rounded,
                      label: l10n.t('stages'),
                      subtitle: '${l10n.t('stageLabel', {'stage': frontierStage})}',
                      accent: t.accent,
                      theme: t,
                      onTap: () => _openStageSelector(context),
                    ),
                    _HubTile(
                      icon: Icons.leaderboard_rounded,
                      label: l10n.t('scoreboard'),
                      subtitle: '★ ${progress.lifetimeStars} · 👑 ${progress.geniusCount}',
                      accent: t.secondaryAccent,
                      theme: t,
                      onTap: () => _openScoreboard(context),
                    ),
                    _HubTile(
                      icon: Icons.emoji_events_rounded,
                      label: l10n.t('vaults'),
                      subtitle: '$stageStars/50 ★',
                      accent: const Color(0xFFFFCA3A),
                      theme: t,
                      onTap: () => _openVaults(context, frontierStage),
                    ),
                    _HubTile(
                      icon: Icons.palette_rounded,
                      label: l10n.t('themes'),
                      subtitle: t.name,
                      accent: const Color(0xFF8338EC),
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
    );
  }
}

class _HubTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color accent;
  final ClearLaneTheme theme;
  final VoidCallback onTap;

  const _HubTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.accent,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: theme.cardBg.withAlpha(220),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withAlpha(75)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accent.withAlpha(32),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: accent),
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
                      fontSize: 13.5,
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
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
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

/// Browse every unlocked Stage & Level to replay for 5★ or jump to the next level.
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
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('stageSelect'),
                        style: TextStyle(
                          fontSize: 18,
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
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                itemCount: maxStage,
                itemBuilder: (context, idx) {
                  final stage = maxStage - idx; // Newest stage at top!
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
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w900,
                                  color: t.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '$stageStars/50 ★',
                              style: TextStyle(
                                fontSize: 12,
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
                            childAspectRatio: 0.95,
                          ),
                          itemBuilder: (context, i) {
                            final globalLv = startLv + i;
                            final unlocked = globalLv <= frontier;
                            final isCurrent = globalLv == frontier;
                            final stars = progress.bestStars[globalLv] ?? 0;
                            final isGenius =
                                progress.geniusLevels.contains(globalLv);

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
                                        ? t.accent.withAlpha(40)
                                        : t.slotBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isCurrent
                                          ? t.accent
                                          : (stars == 5
                                              ? const Color(0xFFFFCA3A)
                                                  .withAlpha(130)
                                              : Colors.transparent),
                                      width: isCurrent ? 1.8 : 1.0,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '${i + 1}${isGenius ? '👑' : ''}',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: t.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        unlocked
                                            ? (stars > 0 ? '$stars★' : '▶')
                                            : '🔒',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: stars > 0
                                              ? const Color(0xFFFFCA3A)
                                              : t.accent,
                                        ),
                                      ),
                                    ],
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

    // Gather best run per recorded level sorted by highest score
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('scoreboard'),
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
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _ScorePill(
                    text: l10n.t('starsTotal', {'stars': progress.lifetimeStars}),
                    color: const Color(0xFFFFCA3A),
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
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Personal Top Level Scores
              Text(
                l10n.t('personalTop'),
                style: TextStyle(
                  fontSize: 14,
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
                    style: TextStyle(fontSize: 12.5, color: t.textMuted),
                  ),
                )
              else
                for (final item in entries.take(12))
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: t.boardBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _friendlyKeyLabel(item.$1, l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: t.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          '→${item.$2.playerEffort} · ${_formatClock(item.$2.elapsedSeconds)} · ${item.$2.stars}★${item.$2.isGenius ? '👑' : ''}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: t.textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              '${item.$2.score}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: t.secondaryAccent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

              const SizedBox(height: 16),
              Text(
                l10n.t('playStyle'),
                style: TextStyle(
                  fontSize: 14,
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
                  fontSize: 10.5,
                  fontStyle: FontStyle.italic,
                  color: t.textMuted,
                ),
              ),
            ],
          ),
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

/// Settings, Language (24 locales), How to Play, Useful Links & Stage Mechanics Roadmap.
class SettingsRoadmapSheet extends StatefulWidget {
  final ProgressService progress;
  final int activeStage;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onStartPractice;
  final VoidCallback onStateChanged;

  const SettingsRoadmapSheet({
    super.key,
    required this.progress,
    required this.activeStage,
    required this.onLanguageChanged,
    required this.onStartPractice,
    required this.onStateChanged,
  });

  @override
  State<SettingsRoadmapSheet> createState() => _SettingsRoadmapSheetState();
}

class _SettingsRoadmapSheetState extends State<SettingsRoadmapSheet> {
  static const _roadmapItems = [
    ('Stage 1 (L1–10)', 'Pure Arrows & Flow Basics', true),
    ('Stage 2 (L11–20)', 'Stone Blockers + Speed Sprint (L15)', false),
    ('Stage 3 (L21–30)', 'Mystery ? Arrows', false),
    ('Stage 4 (L31–40)', 'Ice / Frozen Arrows (2-Tap Crack)', false),
    ('Stage 5 (L41–50)', 'Key & Lock Arrows + 3-Retry Pool', false),
    ('Stage 6 (L51–60)', '2-Tile Long Arrows', false),
    ('Stage 7 (L61–70)', 'Portals', false),
    ('Stage 8 (L71–80)', 'Countdown Bomb Arrows', false),
    ('Stage 9 (L81–90)', 'Dual Exit Gates', false),
    ('Stage 10+ (L91+)', 'Infinite Curated Combos', false),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = ThemeCatalog.byId(widget.progress.selectedThemeId);

    return Container(
      decoration: BoxDecoration(
        color: t.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('settings'),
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

              // Haptics Toggle
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: t.boardBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.t('haptics'),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: t.textPrimary,
                    ),
                  ),
                  value: widget.progress.hapticsEnabled,
                  activeColor: t.accent,
                  onChanged: (val) {
                    setState(() {
                      widget.progress.hapticsEnabled = val;
                    });
                    widget.progress.save();
                    widget.onStateChanged();
                  },
                ),
              ),

              const SizedBox(height: 12),

              // 24-Language Dropdown
              Text(
                l10n.t('language'),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                value: widget.progress.languageCode,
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
                      style: TextStyle(color: t.textPrimary, fontSize: 13),
                    ),
                  ),
                  for (final code in AppStrings.supportedCodes)
                    DropdownMenuItem(
                      value: code,
                      child: Text(
                        AppStrings.displayNameForCode(code),
                        style: TextStyle(color: t.textPrimary, fontSize: 13),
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

              // Useful Quick Links: Rules Legend, Practice Replay, Share ClearLane
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: Icon(Icons.help_outline_rounded, size: 17, color: t.accent),
                    label: Text(l10n.t('howMovesWork')),
                    backgroundColor: t.boardBg,
                    labelStyle: TextStyle(color: t.textPrimary, fontSize: 12),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => MoveLegendDialog(theme: t),
                      );
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.school_rounded, size: 17, color: Color(0xFFFFCA3A)),
                    label: Text(l10n.t('practiceStage', {'stage': widget.activeStage})),
                    backgroundColor: t.boardBg,
                    labelStyle: TextStyle(color: t.textPrimary, fontSize: 12),
                    onPressed: widget.onStartPractice,
                  ),
                  ActionChip(
                    avatar: Icon(Icons.share_rounded, size: 17, color: t.secondaryAccent),
                    label: Text(l10n.t('shareApp')),
                    backgroundColor: t.boardBg,
                    labelStyle: TextStyle(color: t.textPrimary, fontSize: 12),
                    onPressed: () {
                      Clipboard.setData(
                        const ClipboardData(
                          text:
                              'Play ClearLane: Arrow Jam Puzzle — https://play.google.com/store/apps/details?id=com.balaji.clearlane',
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.t('appLinkCopied'))),
                      );
                    },
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Upcoming Mechanics Roadmap
              Text(
                l10n.t('roadmap'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.t('roadmapNote'),
                style: TextStyle(fontSize: 11, color: t.textMuted),
              ),
              const SizedBox(height: 8),
              for (final r in _roadmapItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Icon(
                        r.$3 ? Icons.check_circle_rounded : Icons.auto_awesome_rounded,
                        size: 15,
                        color: r.$3 ? const Color(0xFF2EC4B6) : t.secondaryAccent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        r.$1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: t.accent,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          r.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: t.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 14),
              Center(
                child: Text(
                  'ClearLane: Arrow Jam Puzzle · v1.1.0',
                  style: TextStyle(fontSize: 11, color: t.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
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
          fontSize: 12,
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
              style: TextStyle(fontSize: 12, color: theme.textMuted),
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
                fontSize: 11.5,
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
