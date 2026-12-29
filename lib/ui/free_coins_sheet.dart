import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import '../services/share_card_service.dart';
import '../services/sound_service.dart';
import 'lucky_arrow_lanes.dart';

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

class _FlyingCoin {
  final Offset start;
  final Offset end;
  final Offset ctrl;
  final double delay;

  const _FlyingCoin({
    required this.start,
    required this.end,
    required this.ctrl,
    required this.delay,
  });
}

class _FreeCoinsSheetState extends State<FreeCoinsSheet>
    with TickerProviderStateMixin {
  final GlobalKey _sheetKey = GlobalKey();
  final GlobalKey _coinPillKey = GlobalKey();
  final GlobalKey _checkinBtnKey = GlobalKey();
  final GlobalKey _videoBtnKey = GlobalKey();
  final GlobalKey _giftBtnKey = GlobalKey();

  late final AnimationController _ambientCtrl;
  late final AnimationController _flightCtrl;
  List<_FlyingCoin> _flyingCoins = const [];
  bool _isSharing = false;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _flightCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _flyingCoins = const []);
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      _ambientCtrl.stop();
      _ambientCtrl.value = 0.0;
    } else if (!_ambientCtrl.isAnimating) {
      _ambientCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _flightCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  Offset? _localPosFromGlobal(Offset? global) {
    if (global == null) return null;
    final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(global);
  }

  Offset? _keyGlobalCenter(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  void _launchCoinFlight({Offset? fromGlobal, GlobalKey? fromKey}) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) return;
    final srcGlobal = fromGlobal ?? (fromKey != null ? _keyGlobalCenter(fromKey) : null);
    final dstGlobal = _keyGlobalCenter(_coinPillKey);
    final start = _localPosFromGlobal(srcGlobal);
    final end = _localPosFromGlobal(dstGlobal);
    if (start == null || end == null) return;

    final list = List.generate(7, (i) {
      final spreadX = (_rng.nextDouble() - 0.5) * 90;
      final spreadY = -36 - _rng.nextDouble() * 44;
      final ctrl = Offset(
        (start.dx + end.dx) * 0.5 + spreadX,
        min(start.dy, end.dy) + spreadY,
      );
      return _FlyingCoin(
        start: start + Offset((_rng.nextDouble() - 0.5) * 16, 0),
        end: end,
        ctrl: ctrl,
        delay: i * 0.055,
      );
    });

    SoundService.instance.playCoinFly();
    setState(() => _flyingCoins = list);
    _flightCtrl.forward(from: 0.0);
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
      final shared = await ShareCardService.sharePosterCard(
        context: context,
        theme: t,
        headline: l10n.t('posterBeatMe'),
        statLine:
            '${l10n.t('stageLabel', {'stage': frontierStage})}  •  $stars ★  •  $genius 👑',
        subtitle: l10n.t('posterSub'),
        badgeLine: l10n.t('posterPlayFree'),
        caption: caption,
        shareTitle: l10n.t('shareApp'),
        fileName: 'clearlane_invite.png',
      );
      if (shared) {
        final bonus = widget.progress.recordSocialShareAndMaybeGrantWeeklyBonus();
        if (bonus > 0) {
          widget.onChanged();
          SoundService.instance.playCoinGain();
          _toast('+$bonus ${l10n.t('freeCoins')}!');
        }
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  String _formatCooldown(Duration d, AppStrings l10n) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return l10n.t('cooldownHm', {
      'h': h,
      'm': m.toString().padLeft(2, '0'),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final p = widget.progress;
    final t = ThemeCatalog.byId(p.selectedThemeId);

    return Container(
      key: _sheetKey,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [t.bgBottom, t.bgTop],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: const Color(0xFFFFD84D).withAlpha(115),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withAlpha(140),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Stack(
        children: [
          SafeArea(
            top: false,
            child: Column(
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(65),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),

                // Header: Spinning 3D ClearLane Coin + Title + Pulsing Golden Balance Pill
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
                  child: Row(
                    children: [
                      const ClearLaneCoinIcon(size: 30, spin: true),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            l10n.t('freeCoins'),
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              color: t.textPrimary,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        key: _coinPillKey,
                        child: RollingCoinPill(
                          coins: p.coins,
                          theme: t,
                          onTap: () {},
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
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Upgraded Symmetric 7-Day Check-In (3 + 3 + Full-Width D7 Jackpot Hero!)
                        _buildSectionCard(
                          t: t,
                          accent: const Color(0xFFFFD84D),
                          title: l10n.t('dailyCheckIn'),
                          icon: Icons.calendar_month_rounded,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (p.isVip) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFD84D).withAlpha(55),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: const Color(0xFFFFD84D),
                                    ),
                                  ),
                                    child: Text(
                                      'VIP 2×',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w900,
                                        color: t.goldText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFD84D).withAlpha(35),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFFFD84D).withAlpha(110),
                                    ),
                                  ),
                                  child: Text(
                                    '${p.checkInStreak}/7',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      color: t.goldText,
                                    ),
                                  ),
                              ),
                            ],
                          ),
                          child: _buildCheckInGrid(p, t, l10n),
                        ),

                        const SizedBox(height: 12),

                        // 2. Lucky Arrow Lanes — Zero-Bias 4 Equal Ghost Pads (replaces spinning wheel!)
                        _buildSectionCard(
                          t: t,
                          accent: const Color(0xFF38E8D8),
                          title: l10n.t('luckySpin'),
                          icon: Icons.bolt_rounded,
                          child: LuckyArrowLanes(
                            theme: t,
                            canFreeLaunch: p.canUseFreeSpin,
                            canAdLaunch: p.canUseAdSpin,
                            isVip: p.isVip,
                            onClaimSlice: (idx, {required bool isAdSpin}) =>
                                p.applySpinReward(idx, isAdSpin: isAdSpin),
                            onRewardWon: (reward, globalPos) {
                              setState(() {});
                              widget.onChanged();
                              if (reward.coins > 0) {
                                _launchCoinFlight(fromGlobal: globalPos);
                                _toast('+${reward.coins} ${l10n.t('freeCoins')}!');
                              } else {
                                _toast('🎉 ${l10n.spinRewardLabel(reward)}!');
                              }
                            },
                          ),
                        ),

                        const SizedBox(height: 12),

                        // 3. Watch Video Ads (5/day cap, +60 each + +50 chest) — Emerald Arcade3DButton
                        _buildSectionCard(
                          t: t,
                          accent: t.successColor,
                          title:
                              '${l10n.t('watchVideoCoins').split(' (').first} · ${p.adWatchesToday}/${ProgressService.dailyAdWatchCap}',
                          icon: Icons.play_circle_fill_rounded,
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: t.successColor.withAlpha(t.isDark ? 32 : 24),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: t.successColor.withAlpha(130),
                              ),
                            ),
                            child: Text(
                              l10n.t('previewTag'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: t.cyanText,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: p.adWatchesToday /
                                      ProgressService.dailyAdWatchCap,
                                  minHeight: 8,
                                  backgroundColor: t.slotBg,
                                  valueColor: const AlwaysStoppedAnimation(
                                    Color(0xFF22E59B),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const ClearLaneCoinIcon(size: 16),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      l10n.t('videoMilestone'),
                                      maxLines: 2,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: t.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                key: _videoBtnKey,
                                child: Arcade3DButton(
                                  key: const ValueKey('watch_video_coins_btn'),
                                  height: 46,
                                  topColor: const Color(0xFF22E59B),
                                  bottomColor: const Color(0xFF059669),
                                  textColor: const Color(0xFF052E16),
                                  shimmer: p.canWatchRewardedCoins,
                                  onPressed: p.canWatchRewardedCoins
                                      ? () {
                                          final earned =
                                              p.claimRewardedVideoCoins();
                                          setState(() {});
                                          widget.onChanged();
                                          SoundService.instance.playCoinGain();
                                          _launchCoinFlight(fromKey: _videoBtnKey);
                                          _toast('+$earned!');
                                        }
                                      : null,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.play_arrow_rounded, size: 20),
                                        const SizedBox(width: 4),
                                        Text(
                                          p.canWatchRewardedCoins
                                              ? l10n.t('watchVideoCoins')
                                              : l10n.t('videoCapDone'),
                                          maxLines: 1,
                                          style: const TextStyle(fontSize: 13.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // 4. 4-Hour Gift Box — Wiggling Icon when ready + Charging Bar on cooldown
                        _buildGiftBoxCard(p, t, l10n),

                        const SizedBox(height: 12),

                        // 5. Refer a Friend + Share Game Card
                        _buildSectionCard(
                          t: t,
                          accent: const Color(0xFF53C9FF),
                          title: l10n.t('referFriend'),
                          icon: Icons.group_add_rounded,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l10n.t('referralMilestones', {'theme': l10n.themeNameById('cyber_neon', 'Cyber Neon')}),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: t.textMuted,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                l10n.t('referralCloudNote'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontStyle: FontStyle.italic,
                                  color: t.textMuted.withAlpha(205),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  const ClearLaneCoinIcon(size: 16),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      p.canClaimWeeklyShareBonus
                                          ? '✨ ${l10n.t('shareWeeklyBonus')}'
                                          : '✓ ${l10n.t('claimed')}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: t.goldText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Arcade3DButton(
                                key: const ValueKey('share_poster_btn'),
                                height: 48,
                                topColor: const Color(0xFF0284C7),
                                bottomColor: const Color(0xFF0369A1),
                                textColor: Colors.white,
                                shimmer: false,
                                onPressed: _isSharing
                                    ? null
                                    : () => _shareInvitePoster(l10n, t),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.share_rounded, size: 19),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          l10n.t('sharePosterBtn'),
                                          maxLines: 1,
                                          style: const TextStyle(fontSize: 13.5),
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

                        // 6. Daily Mini-Quests (Option A: 15+20+25+40 = 100/day + FIXED 5★ counter!)
                        _buildSectionCard(
                          t: t,
                          accent: const Color(0xFF38E8D8),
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
                                progressFraction:
                                    (p.dailyLevelsCleared / 3.0).clamp(0.0, 1.0),
                                rewardText: '+15',
                                ready: p.isDailyQuestReady('levels'),
                                claimed: p.dailyClaimedQuests.contains('levels'),
                                onClaim: (pos) {
                                  final c = p.claimDailyQuest('levels');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playCoinGain();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('+$c!');
                                },
                              ),
                              _buildQuestRow(
                                t: t,
                                l10n: l10n,
                                label: l10n.t('questCombo', {
                                  'cur': min(6, p.dailyMaxCombo),
                                }),
                                progressFraction:
                                    (p.dailyMaxCombo / 6.0).clamp(0.0, 1.0),
                                rewardText: '+20',
                                ready: p.isDailyQuestReady('combo'),
                                claimed: p.dailyClaimedQuests.contains('combo'),
                                onClaim: (pos) {
                                  final c = p.claimDailyQuest('combo');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playCoinGain();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('+$c!');
                                },
                              ),
                              _buildQuestRow(
                                t: t,
                                l10n: l10n,
                                // Fixed missing (0/1) / (1/1) counter on 5★ quest!
                                label:
                                    '${l10n.t('questFiveStar')} (${p.dailyFiveStarEarned ? 1 : 0}/1)',
                                progressFraction: p.dailyFiveStarEarned ? 1.0 : 0.0,
                                rewardText: '+25',
                                ready: p.isDailyQuestReady('five_star'),
                                claimed: p.dailyClaimedQuests.contains('five_star'),
                                onClaim: (pos) {
                                  final c = p.claimDailyQuest('five_star');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playCoinGain();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('+$c!');
                                },
                              ),
                              _buildQuestRow(
                                t: t,
                                l10n: l10n,
                                label: '🎁 ${l10n.t('questAllBonus')}',
                                progressFraction:
                                    (p.dailyClaimedQuests.intersection(const {'levels', 'combo', 'five_star'}).length / 3.0)
                                        .clamp(0.0, 1.0),
                                rewardText: '+40',
                                ready: p.isDailyQuestReady('all_bonus'),
                                claimed: p.dailyClaimedQuests.contains('all_bonus'),
                                onClaim: (pos) {
                                  final c = p.claimDailyQuest('all_bonus');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playChestPop();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('🎁 +$c!');
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // 7. One-Time Starter Bonuses (Option A: 20 + 40 + 15)
                        _buildSectionCard(
                          t: t,
                          accent: const Color(0xFFFF6B6B),
                          title: l10n.t('starterQuests'),
                          icon: Icons.rocket_launch_rounded,
                          child: Column(
                            children: [
                              _buildQuestRow(
                                t: t,
                                l10n: l10n,
                                label: l10n.t('starterPractice'),
                                progressFraction:
                                    p.starterDone.contains('practice') ? 1.0 : 0.0,
                                rewardText: '+20',
                                ready: p.isStarterQuestReady('practice'),
                                claimed: p.starterClaimed.contains('practice'),
                                onClaim: (pos) {
                                  final c = p.claimStarterQuest('practice');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playCoinGain();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('+$c!');
                                },
                              ),
                              _buildQuestRow(
                                t: t,
                                l10n: l10n,
                                label: l10n.t('starterDaily'),
                                progressFraction:
                                    p.starterDone.contains('daily') ? 1.0 : 0.0,
                                rewardText: '+40',
                                ready: p.isStarterQuestReady('daily'),
                                claimed: p.starterClaimed.contains('daily'),
                                onClaim: (pos) {
                                  final c = p.claimStarterQuest('daily');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playCoinGain();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('+$c!');
                                },
                              ),
                              _buildQuestRow(
                                t: t,
                                l10n: l10n,
                                label: l10n.t('starterTheme'),
                                progressFraction:
                                    p.starterDone.contains('theme') ? 1.0 : 0.0,
                                rewardText: '+15',
                                ready: p.isStarterQuestReady('theme'),
                                claimed: p.starterClaimed.contains('theme'),
                                onClaim: (pos) {
                                  final c = p.claimStarterQuest('theme');
                                  setState(() {});
                                  widget.onChanged();
                                  SoundService.instance.playCoinGain();
                                  _launchCoinFlight(fromGlobal: pos);
                                  _toast('+$c!');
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

          // Coin-flight arc particle layer straight into top-right RollingCoinPill!
          if (_flyingCoins.isNotEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _flightCtrl,
                  builder: (_, __) {
                    return Stack(
                      children: _flyingCoins.map((fc) {
                        final raw =
                            ((_flightCtrl.value - fc.delay) / (1.0 - fc.delay))
                                .clamp(0.0, 1.0);
                        if (raw <= 0.0 || raw >= 1.0) {
                          return const SizedBox.shrink();
                        }
                        final tVal = Curves.easeInOutCubic.transform(raw);
                        final u = 1.0 - tVal;
                        final pos = Offset(
                          u * u * fc.start.dx +
                              2 * u * tVal * fc.ctrl.dx +
                              tVal * tVal * fc.end.dx,
                          u * u * fc.start.dy +
                              2 * u * tVal * fc.ctrl.dy +
                              tVal * tVal * fc.end.dy,
                        );
                        final scale = 0.75 + 0.45 * sin(tVal * pi);
                        return Positioned(
                          left: pos.dx - 10,
                          top: pos.dy - 10,
                          child: Transform.scale(
                            scale: scale,
                            child: const ClearLaneCoinIcon(size: 20, spin: false),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCheckInGrid(
    ProgressService p,
    ClearLaneTheme t,
    AppStrings l10n,
  ) {
    final claimedCount = p.checkInStreak;
    final streakProgress = (claimedCount / 7.0).clamp(0.0, 1.0);

    Widget buildDayCard(int i) {
      final r = ProgressService.sevenDayRewards[i];
      final isDone =
          i < claimedCount && !(p.canClaimDailyCheckIn && claimedCount == 7);
      final isNext = i == p.nextCheckInDayIndex && p.canClaimDailyCheckIn;
      final amount = p.isVip ? r.coins * 2 : r.coins;

      return AnimatedBuilder(
        animation: _ambientCtrl,
        builder: (_, __) {
          final bob = isNext ? -2.2 * _ambientCtrl.value : 0.0;
          final glow = isNext ? (68 + 68 * _ambientCtrl.value).round() : 0;

          return Transform.translate(
            offset: Offset(0, bob),
            child: Container(
              height: 92,
              padding: const EdgeInsets.fromLTRB(6, 7, 6, 6),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isNext
                      ? [
                          const Color(0xFF5A4008),
                          const Color(0xFF2D2005),
                        ]
                      : (isDone
                          ? [
                              const Color(0xFF0E4A45),
                              const Color(0xFF0A2E2D),
                            ]
                          : [
                              t.boardBg.withAlpha(220),
                              t.slotBg,
                            ]),
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isNext
                      ? const Color(0xFFFFD84D)
                      : (isDone
                          ? const Color(0xFF22E59B).withAlpha(185)
                          : Colors.white.withAlpha(28)),
                  width: isNext ? 1.8 : 1.1,
                ),
                boxShadow: isNext
                    ? [
                        BoxShadow(
                          color: const Color(0xFFFFB703).withAlpha(glow),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isNext)
                      Container(
                        margin: const EdgeInsets.only(bottom: 3),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD84D),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          l10n.t('todayBadge'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF2B1700),
                          ),
                        ),
                      )
                    else
                      Text(
                        l10n.t('dayShort', {'day': r.day}),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: isDone
                              ? const Color(0xFF6EF7D2)
                              : t.textMuted,
                        ),
                      ),
                    const SizedBox(height: 3),
                    if (isDone)
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF22E59B),
                        size: 26,
                      )
                    else
                      ClearLaneCoinIcon(size: 24, spin: isNext),
                    const SizedBox(height: 3),
                    Text(
                      isDone ? '✓' : '+$amount',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: isDone
                            ? const Color(0xFF4ADEB0)
                            : (isNext
                                ? const Color(0xFFFFE066)
                                : t.goldText),
                      ),
                    ),
                    if (r.hints > 0)
                      Text(
                        '+${r.hints} 💡',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF6EF7EA),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    // Full-width D7 Grand Jackpot hero card
    final d7 = ProgressService.sevenDayRewards[6];
    final d7Done = claimedCount >= 7 && !p.canClaimDailyCheckIn;
    final d7Next = p.nextCheckInDayIndex == 6 && p.canClaimDailyCheckIn;
    final d7Coins = p.isVip ? d7.coins * 2 : d7.coins;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Glowing streak progress line
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: streakProgress,
            minHeight: 6,
            backgroundColor: t.slotBg,
            valueColor: const AlwaysStoppedAnimation(Color(0xFFFFD84D)),
          ),
        ),
        const SizedBox(height: 10),
        // Row 1: D1 - D2 - D3
        Row(
          children: [
            Expanded(child: buildDayCard(0)),
            const SizedBox(width: 6),
            Expanded(child: buildDayCard(1)),
            const SizedBox(width: 6),
            Expanded(child: buildDayCard(2)),
          ],
        ),
        const SizedBox(height: 6),
        // Row 2: D4 - D5 - D6
        Row(
          children: [
            Expanded(child: buildDayCard(3)),
            const SizedBox(width: 6),
            Expanded(child: buildDayCard(4)),
            const SizedBox(width: 6),
            Expanded(child: buildDayCard(5)),
          ],
        ),
        const SizedBox(height: 6),
        // Row 3: Full-Width Day 7 Grand Jackpot Hero Card!
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: d7Next
                  ? [
                      const Color(0xFF8B5CF6),
                      const Color(0xFFD97706),
                    ]
                  : [
                      const Color(0xFF3E2B75),
                      const Color(0xFF5A3B08),
                    ],
            ),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: d7Done
                  ? const Color(0xFF22E59B)
                  : const Color(0xFFFFD84D),
              width: d7Next ? 2.0 : 1.4,
            ),
            boxShadow: d7Next
                ? [
                    BoxShadow(
                      color: const Color(0xFFFFD84D).withAlpha(115),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              const Icon(
                Icons.card_giftcard_rounded,
                color: Color(0xFFFFE066),
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.t('dayShort', {'day': 7}),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD84D),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            l10n.t('jackpotBadge'),
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF2B1700),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const ClearLaneCoinIcon(size: 16),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '+$d7Coins · +1 💡 · +1 ↶',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFF3A1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (d7Done)
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF22E59B),
                  size: 26,
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (p.canClaimDailyCheckIn)
          Container(
            key: _checkinBtnKey,
            child: Arcade3DButton(
              key: const ValueKey('claim_checkin_btn'),
              height: 46,
              topColor: const Color(0xFFFFE45E),
              bottomColor: const Color(0xFFF59E0B),
              textColor: const Color(0xFF2B1700),
              shimmer: false,
              onPressed: () {
                final reward = p.claimDailyCheckIn();
                if (reward != null) {
                  setState(() {});
                  widget.onChanged();
                  SoundService.instance.playCoinGain();
                  _launchCoinFlight(fromKey: _checkinBtnKey);
                  _toast('+${reward.coins}!');
                }
              },
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  l10n.t('claim'),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
          )
        else if (p.canDoubleTodayCheckIn)
          Container(
            key: _checkinBtnKey,
            child: Arcade3DButton(
              key: const ValueKey('double_checkin_ad_btn'),
              height: 48,
              topColor: const Color(0xFF22E59B),
              bottomColor: const Color(0xFF059669),
              textColor: const Color(0xFF052E16),
              shimmer: false,
              onPressed: () {
                final extra = p.doubleTodayCheckInViaAd();
                if (extra > 0) {
                  setState(() {});
                  widget.onChanged();
                  SoundService.instance.playCoinGain();
                  _launchCoinFlight(fromKey: _checkinBtnKey);
                  _toast('+$extra!');
                }
              },
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.play_circle_fill_rounded, size: 19),
                    const SizedBox(width: 6),
                    Text(
                      p.isVip
                          ? l10n.t('vipCheckInBonus', {
                              'coins': ProgressService
                                  .sevenDayRewards[p.nextCheckInDayIndex]
                                  .coins,
                            })
                          : '${l10n.t('doubleGiftAd', {
                              'coins': ProgressService
                                  .sevenDayRewards[p.nextCheckInDayIndex]
                                  .coins,
                            })} · ${l10n.t('previewTag')}',
                      maxLines: 1,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Center(
            child: Text(
              '✓ ${l10n.t('claimed')}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: t.successColor,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildGiftBoxCard(
    ProgressService p,
    ClearLaneTheme t,
    AppStrings l10n,
  ) {
    final rem = p.giftBoxRemainingCooldown;
    final totalMs = ProgressService.giftBoxCooldown.inMilliseconds;
    final fillRatio = p.canClaimGiftBox
        ? 1.0
        : (p.giftClaimsToday >= ProgressService.giftBoxDailyCap
            ? 1.0
            : (1.0 - rem.inMilliseconds / totalMs).clamp(0.0, 1.0));

    return _buildSectionCard(
      t: t,
      accent: const Color(0xFFA78BFA),
      title: l10n.t('giftBox'),
      icon: Icons.card_giftcard_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _ambientCtrl,
                builder: (_, child) {
                  final rot = p.canClaimGiftBox
                      ? sin(_ambientCtrl.value * pi * 2) * 0.14
                      : 0.0;
                  return Transform.rotate(angle: rot, child: child);
                },
                child: Icon(
                  Icons.card_giftcard_rounded,
                  size: 26,
                  color: p.canClaimGiftBox
                      ? t.goldText
                      : const Color(0xFFA78BFA).withAlpha(140),
                ),
              ),
              const SizedBox(width: 8),
              const ClearLaneCoinIcon(size: 17),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${p.giftClaimsToday}/${ProgressService.giftBoxDailyCap} · +${ProgressService.giftBoxCoinReward}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: t.goldText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (p.canClaimGiftBox)
            Container(
              key: _giftBtnKey,
              child: Arcade3DButton(
                key: const ValueKey('open_gift_box_btn'),
                height: 46,
                topColor: const Color(0xFFA78BFA),
                bottomColor: const Color(0xFF7C3AED),
                textColor: Colors.white,
                shimmer: false,
                onPressed: () {
                  final c = p.claimGiftBox();
                  setState(() {});
                  widget.onChanged();
                  SoundService.instance.playChestPop();
                  _launchCoinFlight(fromKey: _giftBtnKey);
                  _toast('🎁 +$c!');
                },
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l10n.t('openGift'),
                    maxLines: 1,
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ),
              ),
            )
          else
            // Recessed charging progress pill instead of dead grey button
            Container(
              height: 44,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: t.slotBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFA78BFA).withAlpha(65),
                ),
              ),
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: fillRatio,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF7C3AED).withAlpha(90),
                            const Color(0xFFA78BFA).withAlpha(60),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Text(
                      p.giftClaimsToday >= ProgressService.giftBoxDailyCap
                          ? l10n.t('giftDoneToday')
                          : l10n.t('giftWait', {
                              'time': _formatCooldown(rem, l10n),
                            }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: t.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required ClearLaneTheme t,
    required Color accent,
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            t.boardBg.withAlpha(238),
            t.cardBg.withAlpha(242),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withAlpha(110), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(65),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildQuestRow({
    required ClearLaneTheme t,
    required AppStrings l10n,
    required String label,
    required double progressFraction,
    required String rewardText,
    required bool ready,
    required bool claimed,
    required void Function(Offset? globalPos) onClaim,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: claimed ? t.textMuted : t.textPrimary,
                    decoration: claimed ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: claimed ? 1.0 : progressFraction,
                    minHeight: 5,
                    backgroundColor: t.slotBg,
                    valueColor: AlwaysStoppedAnimation(
                      claimed
                          ? const Color(0xFF22E59B)
                          : (ready
                              ? const Color(0xFFFFD84D)
                              : const Color(0xFF38E8D8)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: ready
                ? Builder(
                    builder: (btnCtx) => Arcade3DButton(
                      height: 44,
                      radius: 12,
                      topColor: const Color(0xFFFFE45E),
                      bottomColor: const Color(0xFFF59E0B),
                      textColor: const Color(0xFF2B1700),
                      shimmer: false,
                      onPressed: () {
                        final box = btnCtx.findRenderObject() as RenderBox?;
                        final pos = (box != null && box.hasSize)
                            ? box.localToGlobal(box.size.center(Offset.zero))
                            : null;
                        onClaim(pos);
                      },
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l10n.t('claim'),
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  )
                : Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: claimed
                          ? t.successColor.withAlpha(32)
                          : t.slotBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: claimed
                            ? t.successColor.withAlpha(140)
                            : t.surfaceBorder,
                      ),
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!claimed) ...[
                              const ClearLaneCoinIcon(size: 13),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              claimed ? '✓ ${l10n.t('claimed')}' : rewardText,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: claimed ? t.successColor : t.goldText,
                              ),
                            ),
                          ],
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
