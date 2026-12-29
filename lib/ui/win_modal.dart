import 'package:flutter/material.dart';
import '../services/share_card_service.dart';
import '../services/sound_service.dart';
import '../core/theme_catalog.dart';
import '../game/models.dart';
import '../game/stage_blueprint.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import 'prestige_watermarks.dart';

class WinAchievementModal extends StatefulWidget {
  final ClearLaneTheme theme;
  final StageAddress address;
  final bool isDaily;
  final String? dailyLabel;
  final RunTelemetry telemetry;
  final ParEstimate par;
  final int stars;
  final int score;
  final SkillHighlightType skillHighlight;
  final WinSettlement settlement;
  final List<LocalRunRecord> personalTopRuns;
  final List<BenchmarkTier> benchmarks;
  final int stageRetriesRemaining;
  final int skipAdTicketsLeft;
  final String? dailyShareText;
  final VoidCallback onDoubleBaseAd;
  final VoidCallback onRetry;
  final VoidCallback onNext;
  final VoidCallback? onHome;
  final bool reducedAnimations;

  const WinAchievementModal({
    super.key,
    required this.theme,
    required this.address,
    required this.isDaily,
    required this.dailyLabel,
    required this.telemetry,
    required this.par,
    required this.stars,
    required this.score,
    required this.skillHighlight,
    required this.settlement,
    required this.personalTopRuns,
    required this.benchmarks,
    required this.stageRetriesRemaining,
    this.skipAdTicketsLeft = 0,
    required this.dailyShareText,
    required this.onDoubleBaseAd,
    required this.onRetry,
    required this.onNext,
    this.onHome,
    this.reducedAnimations = false,
  });

  @override
  State<WinAchievementModal> createState() => _WinAchievementModalState();
}

class _WinAchievementModalState extends State<WinAchievementModal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _doubledApplied = false;
  bool _isSharing = false;
  bool _animStarted = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animStarted) return;
    _animStarted = true;
    final disable = widget.reducedAnimations ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (disable) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = widget.theme;
    final diff = widget.telemetry.playerEffort - widget.par.parEffort;
    final isGenius = diff < 0;
    final diffText = diff == 0 ? '0' : (diff > 0 ? '+$diff' : '$diff');
    final diffColor = diff <= 0
        ? t.successColor
        : (diff <= 3 ? t.warningText : t.dangerColor);

    final displayedCoins = widget.settlement.totalImmediateCoins +
        (_doubledApplied ? widget.settlement.baseCoinsEarned : 0);

    final nextLabel = widget.isDaily
        ? l10n.t('backToStage')
        : (widget.address.levelInStage == 10
            ? l10n.t('nextStage')
            : l10n.t('nextLevel'));

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: ScaleTransition(
        scale: CurvedAnimation(
          parent: _controller,
          curve: Curves.easeOutBack,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            decoration: BoxDecoration(
              color: t.cardBg.withAlpha(246),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: (isGenius || widget.stars == 5
                        ? t.goldText
                        : t.accent)
                    .withAlpha(170),
                width: 1.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(135),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24.4),
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 5-Star Arc Reveal
                              _buildFiveStarArc(),
                              const SizedBox(height: 5),

                              // Stage / Daily pill
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: t.secondaryAccent.withAlpha(32),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: t.secondaryAccent.withAlpha(120),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    widget.isDaily
                                        ? l10n.t('dailyTitle', {
                                            'date': widget.dailyLabel ?? '',
                                          })
                                        : l10n.t('stageHud', {
                                            'stage': widget.address.stage,
                                            'level':
                                                widget.address.levelInStage,
                                          }),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: t.secondaryAccent,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),

                              // Display Headline
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  widget.isDaily
                                      ? l10n.t('dailyCleared')
                                      : l10n.t('cleared'),
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                    color: t.textPrimary,
                                  ),
                                ),
                              ),

                              // Realistic GENIUS Laurel Crest (only when YOU < PAR)
                              if (isGenius) ...[
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF473712),
                                        Color(0xFF2E2716),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFE7C067),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.workspace_premium_rounded,
                                        color: Color(0xFFFFD166),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: AlignmentDirectional
                                                  .centerStart,
                                              child: Text(
                                                l10n.t('geniusBadge', {
                                                  'diff': diffText,
                                                }),
                                                style: const TextStyle(
                                                  color: Color(0xFFFFE599),
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.4,
                                                ),
                                              ),
                                            ),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: AlignmentDirectional
                                                  .centerStart,
                                              child: Text(
                                                l10n.t('geniusSub'),
                                                style: const TextStyle(
                                                  color: Color(0xFFD8C9A2),
                                                  fontSize: 10.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 7),

                              // Glassy Stat Strip: PAR | YOU | DIFF | SCORE
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: t.boardBg.withAlpha(210),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: t.textMuted.withAlpha(45),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        _StatCell(
                                          label: l10n.t('par'),
                                          value: '${widget.par.parEffort}',
                                          valueColor: t.textPrimary,
                                          mutedColor: t.textMuted,
                                        ),
                                        _StatCell(
                                          label: l10n.t('you'),
                                          value:
                                              '${widget.telemetry.playerEffort}',
                                          valueColor: t.accent,
                                          mutedColor: t.textMuted,
                                        ),
                                        _StatCell(
                                          label: l10n.t('diff'),
                                          value: diffText,
                                          valueColor: diffColor,
                                          mutedColor: t.textMuted,
                                        ),
                                        _StatCell(
                                          label: l10n.t('score'),
                                          value: '${widget.score}',
                                          valueColor: t.secondaryAccent,
                                          mutedColor: t.textMuted,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Divider(
                                      height: 1,
                                      color: t.textMuted.withAlpha(35),
                                    ),
                                    const SizedBox(height: 4),
                                    // Transparent Model B micro-breakdown + tappable '?' visual legend
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 9,
                                      runSpacing: 2,
                                      children: [
                                        _MiniIconStat(
                                          icon: Icons.arrow_forward_rounded,
                                          text:
                                              '${widget.telemetry.arrowCount}',
                                          color: t.textMuted,
                                        ),
                                        _MiniIconStat(
                                          icon: Icons.dock_rounded,
                                          text:
                                              '${widget.telemetry.bufferParks}',
                                          color: t.textMuted,
                                        ),
                                        _MiniIconStat(
                                          icon: Icons.close_rounded,
                                          text:
                                              '${widget.telemetry.blockedTaps}',
                                          color: t.textMuted,
                                        ),
                                        _MiniIconStat(
                                          icon: Icons.undo_rounded,
                                          text: '${widget.telemetry.undosUsed}',
                                          color: t.textMuted,
                                        ),
                                        _MiniIconStat(
                                          icon: Icons.timer_outlined,
                                          text: _formatDuration(
                                            widget.telemetry.elapsedSeconds,
                                          ),
                                          color: t.accent,
                                        ),
                                        if (widget.telemetry.maxCombo >= 2)
                                          _MiniIconStat(
                                            icon: Icons.bolt_rounded,
                                            text:
                                                'x${widget.telemetry.maxCombo}',
                                            color: t.secondaryAccent,
                                          ),
                                        InkWell(
                                          key: const ValueKey(
                                            'move_legend_btn',
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          onTap: () => _showMoveLegend(
                                            context,
                                            l10n,
                                            t,
                                          ),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minWidth: 36,
                                              minHeight: 36,
                                            ),
                                            child: Icon(
                                              Icons.help_outline_rounded,
                                              size: 18,
                                              color: t.accent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 6),

                              // 1-Chip Evidence-Tied Cognitive Skill Highlight
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: t.accent.withAlpha(24),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: t.accent.withAlpha(90),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.psychology_alt_rounded,
                                      size: 15,
                                      color: t.accent,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          l10n.skillLabel(
                                            widget.skillHighlight,
                                          ),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: t.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 6),

                              // Coins Earned + Stage Chest Progress Bar
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: t.boardBg.withAlpha(165),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  children: [
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 2,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const ClearLaneCoinIcon(
                                              size: 16,
                                              spin: false,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              '+$displayedCoins',
                                              style: TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w900,
                                                color: t.goldText,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (widget
                                                .settlement.starBonusEarned >
                                            0)
                                          Text(
                                            '+${widget.settlement.starBonusEarned} ★',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: t.accent,
                                            ),
                                          ),
                                        if (widget.settlement
                                                .geniusBonusEarned >
                                            0)
                                          Text(
                                            '+${widget.settlement.geniusBonusEarned} ${l10n.t('targetGenius')}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: t.goldText,
                                            ),
                                          ),
                                      ],
                                    ),
                                    if (!widget.isDaily) ...[
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: LinearProgressIndicator(
                                                value: widget.address
                                                        .levelInStage /
                                                    10.0,
                                                minHeight: 6,
                                                backgroundColor: t.slotBg,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                        Color>(t.accent),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            '${widget.address.levelInStage}/10 🎁',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: t.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (widget.settlement
                                              .stageChestCoinsEarned >
                                          0) ...[
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '${l10n.t('stageChestUnlocked', {'stage': widget.address.stage})} (+${widget.settlement.stageChestCoinsEarned} ',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: t.goldText,
                                                ),
                                              ),
                                              const ClearLaneCoinIcon(
                                                size: 12,
                                                spin: false,
                                              ),
                                              Text(
                                                ')',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: t.goldText,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ],
                                ),
                              ),

                              const SizedBox(height: 6),

                              // Compact Local Personal Top-5 & Target Benchmarks
                              _buildLeaderboardCard(l10n, t),
                            ],
                          ),
                        ),
                      ),

                      // Pinned non-scrolling footer so actions are NEVER cut off
                      Divider(height: 1, color: t.textMuted.withAlpha(45)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Side-by-side compact secondary actions (2× Coins | Share Card)
                            Row(
                              children: [
                                if (widget.settlement.baseCoinsEarned > 0) ...[
                                  Expanded(
                                    flex: 5,
                                    child: OutlinedButton.icon(
                                      onPressed: _doubledApplied
                                          ? null
                                          : () {
                                              SoundService.instance
                                                  .playCoinGain();
                                              setState(
                                                () => _doubledApplied = true,
                                              );
                                              widget.onDoubleBaseAd();
                                            },
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: t.goldText,
                                        side: BorderSide(
                                          color: t.goldText.withAlpha(150),
                                        ),
                                        minimumSize: const Size(0, 42),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                      icon: Icon(
                                        _doubledApplied
                                            ? Icons.check_circle_rounded
                                            : Icons.play_circle_fill_rounded,
                                        size: 16,
                                      ),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _doubledApplied
                                              ? l10n.t('adApplied')
                                              : (widget.skipAdTicketsLeft > 0
                                                  ? '${l10n.t('skipAdTicket', {'left': widget.skipAdTicketsLeft})} · +${widget.settlement.baseCoinsEarned}'
                                                  : '${l10n.t('watchAd2x', {'coins': widget.settlement.baseCoinsEarned})} · ${l10n.t('previewTag')}'),
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  flex: widget.settlement.baseCoinsEarned > 0
                                      ? 4
                                      : 1,
                                  child: OutlinedButton.icon(
                                    key: const ValueKey('win_share_poster_btn'),
                                    onPressed: _isSharing
                                        ? null
                                        : () async {
                                            setState(() => _isSharing = true);
                                            try {
                                              final timeStr = _formatDuration(
                                                widget.telemetry.elapsedSeconds,
                                              );
                                              final caption =
                                                  widget.dailyShareText ??
                                                      l10n.t(
                                                        'shareCaptionWin',
                                                        {
                                                          'stage': widget
                                                              .address.stage,
                                                          'level': widget
                                                              .address
                                                              .levelInStage,
                                                          'stars': widget.stars,
                                                          'effort': widget
                                                              .telemetry
                                                              .playerEffort,
                                                          'time': timeStr,
                                                          'url':
                                                              ShareCardService
                                                                  .playStoreUrl,
                                                        },
                                                      );
                                              await ShareCardService
                                                  .sharePosterCard(
                                                context: context,
                                                theme: t,
                                                headline: widget.isDaily
                                                    ? '${l10n.t('dailyTitle', {'date': widget.dailyLabel ?? ''})} · ${l10n.t('dailyCleared')}'
                                                    : l10n.t('stageHud', {
                                                        'stage': widget
                                                            .address.stage,
                                                        'level': widget.address
                                                            .levelInStage,
                                                      }),
                                                statLine:
                                                    '${l10n.t('you')} ${widget.telemetry.playerEffort} / ${l10n.t('par')} ${widget.par.parEffort}  •  $timeStr',
                                                subtitle:
                                                    '${l10n.t('score')} ${widget.score}  •  ${l10n.skillLabel(widget.skillHighlight)}',
                                                badgeLine:
                                                    l10n.t('posterBeatScore'),
                                                caption: caption,
                                                stars: widget.stars,
                                                isGenius: isGenius,
                                                shareTitle: l10n.t('shareApp'),
                                                fileName:
                                                    'clearlane_victory.png',
                                              );
                                            } finally {
                                              if (mounted) {
                                                setState(
                                                  () => _isSharing = false,
                                                );
                                              }
                                            }
                                          },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: t.accent,
                                      side: BorderSide(
                                        color: t.accent.withAlpha(110),
                                      ),
                                      minimumSize: const Size(0, 42),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: Icon(
                                      Icons.share_rounded,
                                      size: 16,
                                      color: t.accent,
                                    ),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        l10n.t('shareWinCard'),
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: t.accent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Primary Action Row: Home + Retry (with Stage pool left) + Next
                            Row(
                              children: [
                                if (widget.onHome != null) ...[
                                  SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: OutlinedButton(
                                      key: const ValueKey('win_home_btn'),
                                      onPressed: widget.onHome,
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        foregroundColor: t.textPrimary,
                                        side: BorderSide(
                                          color: t.textMuted.withAlpha(110),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.home_rounded,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: widget.onRetry,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: t.textPrimary,
                                      side: BorderSide(
                                        color: t.textMuted.withAlpha(110),
                                      ),
                                      minimumSize: const Size(0, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                    ),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        widget.isDaily
                                            ? l10n.t('retry')
                                            : l10n.t('retryLeft', {
                                                'left': widget
                                                    .stageRetriesRemaining,
                                              }),
                                        maxLines: 1,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: (widget.onHome == null &&
                                          widget.stars >= 5)
                                      ? 2
                                      : 1,
                                  child: Arcade3DButton(
                                    height: 48,
                                    radius: 14,
                                    topColor: t.accent,
                                    bottomColor: HSLColor.fromColor(t.accent)
                                        .withLightness(
                                          (HSLColor.fromColor(t.accent)
                                                      .lightness -
                                                  0.14)
                                              .clamp(0.0, 1.0),
                                        )
                                        .toColor(),
                                    textColor: t.onAccent,
                                    onPressed: widget.onNext,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            nextLabel,
                                            maxLines: 1,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 18,
                                          ),
                                        ],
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
                  if (isGenius || widget.stars >= 5)
                    Positioned.fill(
                      child: PrestigeWatermarkOverlay(
                        key: ValueKey(
                          isGenius
                              ? 'win_watermark_genius'
                              : 'win_watermark_5star',
                        ),
                        kind: isGenius
                            ? PrestigeWatermarkKind.geniusCrown
                            : PrestigeWatermarkKind.fiveStarCrest,
                        surface: PrestigeWatermarkSurface.winModal,
                        isDark: t.isDark,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showMoveLegend(
    BuildContext context,
    AppStrings l10n,
    ClearLaneTheme t,
  ) {
    showDialog(
      context: context,
      builder: (_) => MoveLegendDialog(theme: t),
    );
  }

  Widget _buildFiveStarArc() {
    const offsets = [6.0, 2.0, 0.0, 2.0, 6.0];
    const sizes = [22.0, 26.0, 32.0, 26.0, 22.0];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: List.generate(5, (i) {
        final earned = i < widget.stars;
        final start = 0.12 + i * 0.12;
        final end = (start + 0.28).clamp(0.0, 1.0);
        final anim = CurvedAnimation(
          parent: _controller,
          curve: Interval(start, end, curve: Curves.easeOutBack),
        );
        return Padding(
          padding: EdgeInsets.only(top: offsets[i], left: 2, right: 2),
          child: ScaleTransition(
            scale: anim,
            child: Icon(
              earned ? Icons.star_rounded : Icons.star_outline_rounded,
              size: sizes[i],
              color: earned
                  ? const Color(0xFFFFCA3A)
                  : widget.theme.textMuted.withAlpha(90),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildLeaderboardCard(AppStrings l10n, ClearLaneTheme t) {
    final bestPersonal = widget.personalTopRuns.isNotEmpty
        ? widget.personalTopRuns.first
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: t.boardBg.withAlpha(150),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.textMuted.withAlpha(35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.leaderboard_rounded, size: 14, color: t.accent),
              const SizedBox(width: 5),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.t('personalTop'),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ),
              if (bestPersonal != null)
                Text(
                  '${l10n.t('bestRun')}: ${bestPersonal.score}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: t.secondaryAccent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          // Show top 2 transparent benchmark targets + player's current run
          for (final b in widget.benchmarks.take(2))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.benchmarkLabel(b.key),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: t.textMuted),
                    ),
                  ),
                  Text(
                    '→${b.effort} · ${_formatDuration(b.timeSeconds)}',
                    style: TextStyle(fontSize: 11, color: t.textMuted),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 50,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        '${b.score}',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: t.textPrimary.withAlpha(200),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Divider(height: 7, color: t.textMuted.withAlpha(35)),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.t('yourRun')} ${widget.telemetry.playerEffort < widget.par.parEffort ? '👑' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: t.accent,
                  ),
                ),
              ),
              Text(
                '→${widget.telemetry.playerEffort} · ${_formatDuration(widget.telemetry.elapsedSeconds)}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: t.accent,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 50,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    '${widget.score}',
                    textAlign: TextAlign.end,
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
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final Color mutedColor;

  const _StatCell({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.mutedColor,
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
                color: mutedColor,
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
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniIconStat extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _MiniIconStat({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 2),
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Ultra-simple icon-first legend explaining how Moves & 5 Stars work for ages 5–100.
class MoveLegendDialog extends StatelessWidget {
  final ClearLaneTheme theme;

  const MoveLegendDialog({super.key, required this.theme});

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: theme.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          l10n.t('howMovesWork'),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: theme.textPrimary,
          ),
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LegendRow(
            icon: Icons.arrow_forward_rounded,
            label: l10n.t('arrowsLabel'),
            theme: theme,
          ),
          _LegendRow(
            icon: Icons.dock_rounded,
            label: l10n.t('dockLabel'),
            theme: theme,
          ),
          _LegendRow(
            icon: Icons.close_rounded,
            label: l10n.t('bumpsLabel'),
            theme: theme,
          ),
          _LegendRow(
            icon: Icons.undo_rounded,
            label: l10n.t('undoLabel'),
            theme: theme,
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.boardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.goldText.withAlpha(110),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.star_rounded,
                  color: theme.goldText,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('goalRule'),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: theme.textPrimary,
                    ),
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

class _LegendRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final ClearLaneTheme theme;

  const _LegendRow({
    required this.icon,
    required this.label,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: theme.boardBg,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: theme.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: theme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
