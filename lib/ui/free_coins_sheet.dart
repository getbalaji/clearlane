import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import '../services/share_card_service.dart';

class FreeCoinsSheet extends StatefulWidget {
  final ProgressService progress;
  final VoidCallback onChanged;

  const FreeCoinsSheet({
    super.key,
    required this.progress,
    required this.onChanged,
  });

  @override
  State<FreeCoinsSheet> createState() => _FreeCoinsSheetState();
}

class _FreeCoinsSheetState extends State<FreeCoinsSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  Animation<double>? _spinAnim;
  double _wheelAngle = 0;
  bool _isSpinning = false;
  bool _isSharing = false;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _spinWheel({required bool isAdSpin}) async {
    if (_isSpinning) return;
    final sliceCount = ProgressService.spinWheelSlices.length;
    final targetIndex = _rng.nextInt(sliceCount);
    final sliceRad = (2 * pi) / sliceCount;

    // Top pointer is at -pi/2. Land squarely inside targetIndex!
    final targetStopAngle =
        -(targetIndex + 0.5) * sliceRad - pi / 2;
    final fullTurns = (4 + _rng.nextInt(3)) * 2 * pi;
    final normalizedCurrent = _wheelAngle % (2 * pi);
    final delta = ((targetStopAngle - normalizedCurrent) % (2 * pi) + (2 * pi)) % (2 * pi);
    final endAngle = _wheelAngle + fullTurns + delta;

    setState(() => _isSpinning = true);
    _spinAnim = Tween<double>(begin: _wheelAngle, end: endAngle).animate(
      CurvedAnimation(parent: _spinCtrl, curve: Curves.easeOutCubic),
    );

    _spinCtrl.reset();
    await _spinCtrl.forward();
    if (!mounted) return;

    _wheelAngle = endAngle % (2 * pi);
    final reward = widget.progress.applySpinReward(targetIndex, isAdSpin: isAdSpin);
    setState(() => _isSpinning = false);
    widget.onChanged();
    _toast('🎉 ${reward.label}');
  }

  Future<void> _shareInvitePoster(AppStrings l10n, ClearLaneTheme t) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final frontierStage = widget.progress.currentStage;
      final stars = widget.progress.lifetimeStars;
      final genius = widget.progress.geniusCount;
      final caption = l10n.t('shareCaptionInvite', {
        'stage': frontierStage,
        'stars': stars,
        'url': ShareCardService.playStoreUrl,
      });
      await ShareCardService.sharePosterCard(
        context: context,
        theme: t,
        headline: 'CAN YOU BEAT ME?',
        statLine: 'Stage $frontierStage  •  $stars ★  •  $genius 👑',
        subtitle: '5-Star Spatial Arrow Escape Puzzle',
        badgeLine: 'PLAY FREE ON GOOGLE PLAY',
        caption: caption,
        fileName: 'clearlane_invite.png',
      );
      final bonus = widget.progress.recordSocialShareAndMaybeGrantWeeklyBonus();
      if (bonus > 0) {
        widget.onChanged();
        _toast('🪙 +$bonus ${l10n.t('freeCoins')}!');
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  String _formatCooldown(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final p = widget.progress;
    final t = ThemeCatalog.byId(p.selectedThemeId);

    return Container(
      decoration: BoxDecoration(
        color: t.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: t.secondaryAccent.withAlpha(90)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
              child: Row(
                children: [
                  const Text('🪙', style: TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('freeCoins'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  RollingCoinPill(
                    coins: p.coins,
                    theme: t,
                    onTap: () {},
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. 7-Day Daily Check-In Calendar
                    _buildSectionCard(
                      t: t,
                      accent: const Color(0xFFFFCF40),
                      title: l10n.t('dailyCheckIn'),
                      icon: Icons.calendar_month_rounded,
                      child: Column(
                        children: [
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: 7,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 6,
                              childAspectRatio: 1.05,
                            ),
                            itemBuilder: (_, i) {
                              final r = ProgressService.sevenDayRewards[i];
                              final claimedCount = p.checkInStreak;
                              final isDone = i < claimedCount &&
                                  !(p.canClaimDailyCheckIn && claimedCount == 7);
                              final isNext = i == p.nextCheckInDayIndex &&
                                  p.canClaimDailyCheckIn;
                              return Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: isNext
                                      ? const Color(0xFFFFCF40).withAlpha(42)
                                      : (isDone
                                          ? const Color(0xFF2EC4B6).withAlpha(32)
                                          : t.slotBg),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isNext
                                        ? const Color(0xFFFFCF40)
                                        : (isDone
                                            ? const Color(0xFF2EC4B6)
                                            : Colors.transparent),
                                    width: isNext ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        l10n.t('dayShort', {'day': r.day}),
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: t.textMuted,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        isDone ? '✓' : '+${r.coins}🪙',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          color: isDone
                                              ? const Color(0xFF2EC4B6)
                                              : t.secondaryAccent,
                                        ),
                                      ),
                                    ),
                                    if (r.hints > 0 || r.undos > 0)
                                      Text(
                                        r.day == 7 ? '🎁' : '+1💡',
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          if (p.canClaimDailyCheckIn)
                            Arcade3DButton(
                              key: const ValueKey('claim_checkin_btn'),
                              height: 44,
                              topColor: const Color(0xFFFFDF6B),
                              bottomColor: const Color(0xFFE5A119),
                              textColor: const Color(0xFF1E1403),
                              onPressed: () {
                                final reward = p.claimDailyCheckIn();
                                if (reward != null) {
                                  setState(() {});
                                  widget.onChanged();
                                  _toast('🪙 +${reward.coins}!');
                                }
                              },
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(l10n.t('claim'), maxLines: 1),
                              ),
                            )
                          else if (p.canDoubleTodayCheckIn)
                            OutlinedButton.icon(
                              onPressed: () {
                                final extra = p.doubleTodayCheckInViaAd();
                                if (extra > 0) {
                                  setState(() {});
                                  widget.onChanged();
                                  _toast('🪙 +$extra!');
                                }
                              },
                              icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  l10n.t('doubleGiftAd', {
                                    'coins': ProgressService
                                        .sevenDayRewards[p.nextCheckInDayIndex]
                                        .coins,
                                  }),
                                  maxLines: 1,
                                ),
                              ),
                            )
                          else
                            Text(
                              '✓ ${l10n.t('claimed')}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2EC4B6),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // 2. Animated Daily Lucky Spin Wheel
                    _buildSectionCard(
                      t: t,
                      accent: const Color(0xFF38E8D8),
                      title: l10n.t('luckySpin'),
                      icon: Icons.casino_rounded,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 184,
                            width: 184,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                AnimatedBuilder(
                                  animation: _spinCtrl,
                                  builder: (_, __) {
                                    final angle = _spinAnim?.value ?? _wheelAngle;
                                    return Transform.rotate(
                                      angle: angle,
                                      child: CustomPaint(
                                        size: const Size(176, 176),
                                        painter: _SpinWheelPainter(),
                                      ),
                                    );
                                  },
                                ),
                                // Top Pointer Triangle
                                const Positioned(
                                  top: 0,
                                  child: Icon(
                                    Icons.arrow_drop_down_rounded,
                                    size: 36,
                                    color: Color(0xFFFFCF40),
                                  ),
                                ),
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: t.cardBg,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFFFFCF40),
                                      width: 3,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Text('★', style: TextStyle(fontSize: 14, color: Color(0xFFFFCF40))),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (p.canUseFreeSpin)
                            Arcade3DButton(
                              key: const ValueKey('free_spin_btn'),
                              height: 44,
                              topColor: const Color(0xFF4BF2E2),
                              bottomColor: const Color(0xFF19A89B),
                              textColor: const Color(0xFF061B1A),
                              onPressed: _isSpinning
                                  ? null
                                  : () => _spinWheel(isAdSpin: false),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(l10n.t('spinFree'), maxLines: 1),
                              ),
                            )
                          else if (p.canUseAdSpin)
                            OutlinedButton.icon(
                              onPressed: _isSpinning
                                  ? null
                                  : () => _spinWheel(isAdSpin: true),
                              icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(l10n.t('spinAd'), maxLines: 1),
                              ),
                            )
                          else
                            Text(
                              l10n.t('spinDone'),
                              style: TextStyle(fontSize: 12, color: t.textMuted),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // 3. Watch Video Ads (5/day cap + 5th-video Milestone Chest) + 4h Gift Box
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildSectionCard(
                            t: t,
                            accent: const Color(0xFFFF924C),
                            title: '${p.adWatchesToday}/5',
                            icon: Icons.play_circle_fill_rounded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: p.adWatchesToday /
                                        ProgressService.dailyAdWatchCap,
                                    minHeight: 7,
                                    backgroundColor: t.slotBg,
                                    valueColor: const AlwaysStoppedAnimation(
                                      Color(0xFFFF924C),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  l10n.t('videoMilestone'),
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: t.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FilledButton(
                                  onPressed: p.canWatchRewardedCoins
                                      ? () {
                                          final earned =
                                              p.claimRewardedVideoCoins();
                                          setState(() {});
                                          widget.onChanged();
                                          _toast('🪙 +$earned!');
                                        }
                                      : null,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      p.canWatchRewardedCoins
                                          ? l10n.t('watchVideoCoins')
                                          : l10n.t('videoCapDone'),
                                      maxLines: 1,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildSectionCard(
                            t: t,
                            accent: const Color(0xFF8338EC),
                            title: l10n.t('giftBox'),
                            icon: Icons.card_giftcard_rounded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${p.giftClaimsToday}/3 · +25 🪙',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: t.secondaryAccent,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                FilledButton.tonal(
                                  onPressed: p.canClaimGiftBox
                                      ? () {
                                          final c = p.claimGiftBox();
                                          setState(() {});
                                          widget.onChanged();
                                          _toast('🎁 +$c 🪙!');
                                        }
                                      : null,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      p.canClaimGiftBox
                                          ? l10n.t('openGift')
                                          : (p.giftClaimsToday >=
                                                  ProgressService.giftBoxDailyCap
                                              ? l10n.t('giftDoneToday')
                                              : l10n.t('giftWait', {
                                                  'time': _formatCooldown(
                                                    p.giftBoxRemainingCooldown,
                                                  ),
                                                })),
                                      maxLines: 1,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // 4. Refer a Friend + Visual Game Card Share!
                    _buildSectionCard(
                      t: t,
                      accent: const Color(0xFF38BDF8),
                      title: l10n.t('referFriend'),
                      icon: Icons.group_add_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '1→ +300🪙 · 3→ Cyber Neon · 5→ 7d VIP · 10→ +1500🪙',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: t.textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            p.canClaimWeeklyShareBonus
                                ? '✨ ${l10n.t('shareWeeklyBonus')}'
                                : '✓ ${l10n.t('claimed')}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: t.secondaryAccent,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Arcade3DButton(
                            key: const ValueKey('share_poster_btn'),
                            height: 44,
                            topColor: const Color(0xFF53C9FF),
                            bottomColor: const Color(0xFF1982C4),
                            textColor: Colors.white,
                            onPressed: _isSharing
                                ? null
                                : () => _shareInvitePoster(l10n, t),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.share_rounded, size: 18),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      l10n.t('sharePosterBtn'),
                                      maxLines: 1,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // 5. 3 Daily Mini-Quests + All-3 Bonus Box
                    _buildSectionCard(
                      t: t,
                      accent: const Color(0xFF2EC4B6),
                      title: l10n.t('dailyQuests'),
                      icon: Icons.task_alt_rounded,
                      child: Column(
                        children: [
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: l10n.t('questLevels', {
                              'cur': min(3, p.dailyLevelsCleared),
                            }),
                            rewardText: '+50 🪙',
                            ready: p.isDailyQuestReady('levels'),
                            claimed: p.dailyClaimedQuests.contains('levels'),
                            onClaim: () {
                              final c = p.claimDailyQuest('levels');
                              setState(() {});
                              widget.onChanged();
                              _toast('🪙 +$c!');
                            },
                          ),
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: l10n.t('questCombo', {
                              'cur': min(6, p.dailyMaxCombo),
                            }),
                            rewardText: '+60 🪙',
                            ready: p.isDailyQuestReady('combo'),
                            claimed: p.dailyClaimedQuests.contains('combo'),
                            onClaim: () {
                              final c = p.claimDailyQuest('combo');
                              setState(() {});
                              widget.onChanged();
                              _toast('🪙 +$c!');
                            },
                          ),
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: l10n.t('questFiveStar'),
                            rewardText: '+80 🪙',
                            ready: p.isDailyQuestReady('five_star'),
                            claimed: p.dailyClaimedQuests.contains('five_star'),
                            onClaim: () {
                              final c = p.claimDailyQuest('five_star');
                              setState(() {});
                              widget.onChanged();
                              _toast('🪙 +$c!');
                            },
                          ),
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: '🎁 ${l10n.t('questAllBonus')}',
                            rewardText: '+100 🪙',
                            ready: p.isDailyQuestReady('all_bonus'),
                            claimed: p.dailyClaimedQuests.contains('all_bonus'),
                            onClaim: () {
                              final c = p.claimDailyQuest('all_bonus');
                              setState(() {});
                              widget.onChanged();
                              _toast('🎁 +$c 🪙!');
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // 6. One-Time Starter Bonuses (Policy-Safe)
                    _buildSectionCard(
                      t: t,
                      accent: const Color(0xFFFF595E),
                      title: l10n.t('starterQuests'),
                      icon: Icons.rocket_launch_rounded,
                      child: Column(
                        children: [
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: l10n.t('starterPractice'),
                            rewardText: '+40 🪙',
                            ready: p.isStarterQuestReady('practice'),
                            claimed: p.starterClaimed.contains('practice'),
                            onClaim: () {
                              final c = p.claimStarterQuest('practice');
                              setState(() {});
                              widget.onChanged();
                              _toast('🪙 +$c!');
                            },
                          ),
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: l10n.t('starterDaily'),
                            rewardText: '+75 🪙',
                            ready: p.isStarterQuestReady('daily'),
                            claimed: p.starterClaimed.contains('daily'),
                            onClaim: () {
                              final c = p.claimStarterQuest('daily');
                              setState(() {});
                              widget.onChanged();
                              _toast('🪙 +$c!');
                            },
                          ),
                          _buildQuestRow(
                            t: t,
                            l10n: l10n,
                            label: l10n.t('starterTheme'),
                            rewardText: '+30 🪙',
                            ready: p.isStarterQuestReady('theme'),
                            claimed: p.starterClaimed.contains('theme'),
                            onClaim: () {
                              final c = p.claimStarterQuest('theme');
                              setState(() {});
                              widget.onChanged();
                              _toast('🪙 +$c!');
                            },
                          ),
                        ],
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

  Widget _buildSectionCard({
    required ClearLaneTheme t,
    required Color accent,
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.boardBg.withAlpha(225),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withAlpha(85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _buildQuestRow({
    required ClearLaneTheme t,
    required AppStrings l10n,
    required String label,
    required String rewardText,
    required bool ready,
    required bool claimed,
    required VoidCallback onClaim,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: claimed ? t.textMuted : t.textPrimary,
                decoration: claimed ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 78,
            height: 30,
            child: FilledButton(
              onPressed: ready ? onClaim : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                backgroundColor:
                    ready ? const Color(0xFFFFCF40) : t.slotBg,
                foregroundColor:
                    ready ? const Color(0xFF1A1203) : t.textMuted,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  claimed
                      ? l10n.t('claimed')
                      : (ready ? l10n.t('claim') : rewardText),
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpinWheelPainter extends CustomPainter {
  static const _sliceColors = [
    Color(0xFFFF595E),
    Color(0xFF1982C4),
    Color(0xFF2EC4B6),
    Color(0xFFFFCA3A),
    Color(0xFF8338EC),
    Color(0xFFFF924C),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final slices = ProgressService.spinWheelSlices;
    final sweep = (2 * pi) / slices.length;

    for (var i = 0; i < slices.length; i++) {
      final start = i * sweep;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        true,
        Paint()..color = _sliceColors[i % _sliceColors.length],
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        true,
        Paint()
          ..color = Colors.white.withAlpha(120)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

      final midAngle = start + sweep / 2;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(midAngle);
      final tp = TextPainter(
        text: TextSpan(
          text: slices[i].label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            shadows: [
              Shadow(color: Colors.black54, blurRadius: 3, offset: Offset(0, 1)),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(radius * 0.36, -tp.height / 2));
      canvas.restore();
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFFFFCF40)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
