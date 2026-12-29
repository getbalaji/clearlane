import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import '../services/sound_service.dart';

/// Zero-bias ClearLane daily reward replacing the old spinning wheel:
/// - All 4 mystery gates and all 4 bottom launch pads start 100% IDENTICAL.
/// - ZERO pre-parked arrow so no player ever feels steered or misled.
/// - Exact synchronized pulse across all 4 lanes (no staggered "pick me" wave).
/// - Tapping any lane materializes an arrow directly inside that pad, recoils,
///   rockets upward to shatter the gate, reveals the fair random outcome
///   (12.5% each from the 8-item pool), and softly reveals 3 remaining pool items.
class LuckyArrowLanes extends StatefulWidget {
  final ClearLaneTheme theme;
  final bool canFreeLaunch;
  final bool canAdLaunch;
  final bool isVip;
  final SpinReward Function(int sliceIndex, {required bool isAdSpin}) onClaimSlice;
  final void Function(SpinReward reward, Offset? globalGateCenter)? onRewardWon;

  const LuckyArrowLanes({
    super.key,
    required this.theme,
    required this.canFreeLaunch,
    required this.canAdLaunch,
    required this.isVip,
    required this.onClaimSlice,
    this.onRewardWon,
  });

  @override
  State<LuckyArrowLanes> createState() => _LuckyArrowLanesState();
}

class _LuckyArrowLanesState extends State<LuckyArrowLanes>
    with TickerProviderStateMixin {
  late final AnimationController _idleCtrl;
  late final AnimationController _launchCtrl;
  final List<GlobalKey> _gateKeys = List.generate(4, (_) => GlobalKey());
  final _rng = Random();

  bool _isAnimating = false;
  bool _adModeArmed = false;
  bool _showPoolReveal = false;
  int? _pickedLane;
  SpinReward? _wonReward;
  bool _wonViaAd = false;
  List<SpinReward> _laneOutcomes = List.filled(
    4,
    ProgressService.spinWheelSlices.first,
  );

  @override
  void initState() {
    super.initState();
    _idleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _launchCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      _idleCtrl.stop();
      _idleCtrl.value = 0.0;
    } else if (!_idleCtrl.isAnimating) {
      _idleCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _idleCtrl.dispose();
    _launchCtrl.dispose();
    super.dispose();
  }

  bool get _canTapLane =>
      !_isAnimating &&
      (widget.canFreeLaunch || (_adModeArmed && widget.canAdLaunch));

  bool get _isGoldenMode =>
      _adModeArmed || (!widget.canFreeLaunch && widget.canAdLaunch);

  void _armGoldenAdMode() {
    if (_isAnimating || !widget.canAdLaunch) return;
    SoundService.instance.playUiClick();
    setState(() {
      _adModeArmed = true;
      _pickedLane = null;
      _showPoolReveal = false;
    });
  }

  Offset? _gateGlobalCenter(int lane) {
    final ctx = _gateKeys[lane].currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  Future<void> _launchLane(int lane) async {
    if (!_canTapLane) return;
    final isAdLaunch = !widget.canFreeLaunch && _adModeArmed;
    final pool = ProgressService.spinWheelSlices;
    final pickedSlice = _rng.nextInt(pool.length);

    // Build 3 distinct random remaining-pool peek items for fairness transparency
    final others = <int>[
      for (var i = 0; i < pool.length; i++)
        if (i != pickedSlice) i,
    ]..shuffle(_rng);

    final mult = isAdLaunch ? 2 : 1;
    final previewOutcomes = List<SpinReward>.generate(4, (i) {
      final raw = i == lane ? pool[pickedSlice] : pool[others.removeLast()];
      final doubledCoins = raw.coins * mult;
      return SpinReward(
        label: raw.coins > 0 ? '+$doubledCoins' : raw.label,
        coins: doubledCoins,
        hints: raw.hints,
        undos: raw.undos,
        retries: raw.retries,
      );
    });

    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    setState(() {
      _isAnimating = true;
      _pickedLane = lane;
      _laneOutcomes = previewOutcomes;
      _showPoolReveal = false;
      _wonViaAd = isAdLaunch;
    });

    if (!reduce) {
      SoundService.instance.playTapLaunch();
      _launchCtrl.reset();
      await _launchCtrl.forward();
      if (!mounted) return;
    } else {
      _launchCtrl.value = 1.0;
    }

    final claimed = widget.onClaimSlice(pickedSlice, isAdSpin: isAdLaunch);
    SoundService.instance.playGateComplete();

    setState(() {
      _wonReward = claimed;
      _adModeArmed = false;
      _isAnimating = false;
    });
    widget.onRewardWon?.call(claimed, _gateGlobalCenter(lane));

    // Gently reveal remaining 3 unpicked gates 220ms later
    await Future.delayed(Duration(milliseconds: reduce ? 0 : 220));
    if (!mounted) return;
    setState(() => _showPoolReveal = true);
  }

  void _openOddsSheet(BuildContext context, AppStrings l10n, ClearLaneTheme t) {
    final slices = ProgressService.spinWheelSlices;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [t.boardBg, t.bgTop],
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: t.accent.withAlpha(110), width: 1.4),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
                child: Row(
                  children: [
                    Icon(Icons.verified_user_rounded, color: t.accent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.t('oddsTitle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(Icons.close_rounded, color: t.textMuted),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: t.surfaceBorder),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.t('oddsNote'),
                        style: TextStyle(fontSize: 12.5, color: t.textMuted),
                      ),
                      const SizedBox(height: 12),
                      ...slices.map((s) {
                        final isCoin = s.coins > 0;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: t.slotBg.withAlpha(220),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.surfaceBorder),
                          ),
                          child: Row(
                            children: [
                              if (isCoin)
                                const ClearLaneCoinIcon(size: 18)
                              else
                                Icon(
                                  s.hints > 0
                                      ? Icons.lightbulb_rounded
                                      : (s.undos > 0
                                          ? Icons.undo_rounded
                                          : Icons.replay_rounded),
                                  size: 18,
                                  color: t.accent,
                                ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isCoin
                                      ? '${s.label} (2×: +${s.coins * 2})'
                                      : l10n.spinRewardLabel(s),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: t.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '12.5% (1/8)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: t.secondaryAccent,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 8),
                      Text(
                        l10n.t('oddsAdNote'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: t.goldText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.t('oddsCashNote'),
                        style: TextStyle(fontSize: 11.5, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRewardBadge(
    SpinReward r,
    AppStrings l10n, {
    required bool dimmed,
  }) {
    final isCoin = r.coins > 0;
    final label = l10n.spinRewardLabel(r);
    return Opacity(
      opacity: dimmed ? 0.56 : 1.0,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isCoin)
              ClearLaneCoinIcon(size: dimmed ? 16 : 22, spin: !dimmed)
            else
              Icon(
                r.hints > 0
                    ? Icons.lightbulb_rounded
                    : (r.undos > 0 ? Icons.undo_rounded : Icons.replay_rounded),
                size: dimmed ? 18 : 22,
                color: dimmed ? widget.theme.textMuted : const Color(0xFF38E8D8),
              ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: dimmed ? 11.5 : 13,
                fontWeight: FontWeight.w900,
                color: dimmed
                    ? widget.theme.textMuted
                    : (isCoin ? const Color(0xFFFFE066) : Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final l10n = AppStrings.of(context);
    final isInteractive = _canTapLane;
    final accent = _isGoldenMode ? const Color(0xFFFFD84D) : const Color(0xFF38E8D8);
    final accentDeep =
        _isGoldenMode ? const Color(0xFFD97706) : const Color(0xFF0E7490);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Helper status header (neutral, never points to a lane)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            widget.canFreeLaunch
                ? l10n.t('spinFree')
                : (_adModeArmed && widget.canAdLaunch
                    ? l10n.t('spinAd')
                    : (_wonReward != null
                        ? (_wonViaAd
                            ? '🎉 ${l10n.t('spinAd')}: ${l10n.spinRewardLabel(_wonReward!)}'
                            : '🎉 ${l10n.spinRewardLabel(_wonReward!)}')
                        : l10n.t('spinDone'))),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: isInteractive ? accent : t.textMuted,
            ),
          ),
        ),

        // 4 EQUAL Mystery Lanes wrapped strictly in LTR so Arabic RTL stays fair & mirrored
        Directionality(
          textDirection: TextDirection.ltr,
          child: AnimatedBuilder(
            animation: Listenable.merge([_idleCtrl, _launchCtrl]),
            builder: (_, __) {
              // Exact synchronized pulse across ALL 4 lanes — zero stagger bias!
              final pulse = _idleCtrl.value;
              final launchT = _launchCtrl.value;

              return SizedBox(
                height: 158,
                child: Row(
                  children: List.generate(4, (lane) {
                    final isPicked = _pickedLane == lane;
                    final revealThis = isPicked && launchT >= 0.72;
                    final revealOther = !isPicked && _showPoolReveal;
                    final showFace = revealThis || revealOther;

                    // Arrow vertical travel curve inside the tapped lane only!
                    double arrowBottom = 10.0;
                    double arrowOpacity = 0.0;
                    if (isPicked && _isAnimating) {
                      arrowOpacity = launchT < 0.74
                          ? 1.0
                          : ((1.0 - launchT) / 0.26).clamp(0.0, 1.0);
                      if (launchT < 0.16) {
                        arrowBottom = 10.0 - (launchT / 0.16) * 8.0; // recoil
                      } else {
                        final fly = ((launchT - 0.16) / 0.56).clamp(0.0, 1.0);
                        final eased = Curves.easeInCubic.transform(fly);
                        arrowBottom = 2.0 + eased * 102.0;
                      }
                    }

                    final gateGlow = isInteractive
                        ? (48 + 52 * pulse).round()
                        : (revealThis ? 130 : 20);
                    final gateBorderColor = revealThis
                        ? const Color(0xFFFFD84D)
                        : (isInteractive
                            ? accent.withAlpha((135 + 95 * pulse).round())
                            : Colors.white.withAlpha(32));

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Semantics(
                          button: isInteractive,
                          label: l10n.t('mysteryGateA11y', {'num': lane + 1}),
                          child: GestureDetector(
                            key: ValueKey('lucky_gate_$lane'),
                            behavior: HitTestBehavior.opaque,
                            onTap: isInteractive ? () => _launchLane(lane) : null,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                // Recessed vertical lane channel
                                Positioned.fill(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: t.slotBg.withAlpha(205),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isPicked && (_isAnimating || _wonReward != null)
                                            ? accent.withAlpha(165)
                                            : Colors.white.withAlpha(22),
                                        width: 1.0,
                                      ),
                                    ),
                                  ),
                                ),

                                // Faint lane dotted rail connecting pad to gate
                                Positioned(
                                  top: 64,
                                  bottom: 46,
                                  child: Container(
                                    width: 2,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                        colors: [
                                          accent.withAlpha(isInteractive ? 95 : 22),
                                          accent.withAlpha(isInteractive ? 15 : 8),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),

                                // Top Prize Gate (identical across all 4 until opened!)
                                Positioned(
                                  top: 6,
                                  left: 4,
                                  right: 4,
                                  height: 58,
                                  child: Container(
                                    key: _gateKeys[lane],
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: showFace
                                            ? (revealThis
                                                ? [
                                                    const Color(0xFF423008),
                                                    const Color(0xFF281B04),
                                                  ]
                                                : [
                                                    t.cardBg.withAlpha(180),
                                                    t.slotBg.withAlpha(180),
                                                  ])
                                            : [
                                                Color.lerp(const Color(0xFF254596), accentDeep, 0.25)!,
                                                const Color(0xFF14275E),
                                              ],
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: gateBorderColor,
                                        width: revealThis ? 2.0 : 1.3,
                                      ),
                                      boxShadow: (isInteractive || revealThis)
                                          ? [
                                              BoxShadow(
                                                color: (revealThis
                                                        ? const Color(0xFFFFD84D)
                                                        : accent)
                                                    .withAlpha(gateGlow),
                                                blurRadius: revealThis ? 16 : 9,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: showFace
                                          ? _buildRewardBadge(
                                              _laneOutcomes[lane],
                                              l10n,
                                              dimmed: revealOther,
                                            )
                                          : Text(
                                              '?',
                                              style: TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.w900,
                                                color: isInteractive
                                                    ? Colors.white
                                                    : t.textMuted,
                                                shadows: [
                                                  Shadow(
                                                    color: accent.withAlpha(isInteractive ? 150 : 40),
                                                    blurRadius: 8,
                                                  ),
                                                ],
                                              ),
                                            ),
                                    ),
                                  ),
                                ),

                                // Launching Arrow — ONLY materializes inside the tapped pad!
                                if (arrowOpacity > 0.01)
                                  Positioned(
                                    bottom: arrowBottom,
                                    child: Opacity(
                                      opacity: arrowOpacity,
                                      child: Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: _wonViaAd
                                                ? [
                                                    const Color(0xFFFFF3A1),
                                                    const Color(0xFFF59E0B),
                                                  ]
                                                : [
                                                    const Color(0xFF6EF7EA),
                                                    const Color(0xFF06B6D4),
                                                  ],
                                          ),
                                          borderRadius: BorderRadius.circular(10),
                                          boxShadow: [
                                            BoxShadow(
                                              color: (_wonViaAd
                                                      ? const Color(0xFFFFD84D)
                                                      : const Color(0xFF38E8D8))
                                                  .withAlpha(190),
                                              blurRadius: 12,
                                            ),
                                          ],
                                        ),
                                        child: Icon(
                                          Icons.arrow_upward_rounded,
                                          size: 22,
                                          color: _wonViaAd
                                              ? const Color(0xFF2B1700)
                                              : const Color(0xFF05242B),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Equal Ghost Launch Pad (identical on all 4 lanes — zero bias!)
                                Positioned(
                                  bottom: 8,
                                  left: 6,
                                  right: 6,
                                  height: 40,
                                  child: Opacity(
                                    opacity: (isPicked && _isAnimating) ? 0.35 : 1.0,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isInteractive
                                            ? accent.withAlpha((20 + 26 * pulse).round())
                                            : Colors.white.withAlpha(10),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isInteractive
                                              ? accent.withAlpha((110 + 95 * pulse).round())
                                              : Colors.white.withAlpha(28),
                                          width: 1.3,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.keyboard_arrow_up_rounded,
                                        size: 24,
                                        color: isInteractive
                                            ? accent.withAlpha((160 + 90 * pulse).round())
                                            : t.textMuted.withAlpha(90),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 10),

        // Bottom CTA: either "Golden 2× Launch (Ad)" button OR clean status
        if (!widget.canFreeLaunch && widget.canAdLaunch && !_adModeArmed)
          Arcade3DButton(
            key: const ValueKey('arm_golden_launch_btn'),
            height: 48,
            topColor: const Color(0xFFFFE45E),
            bottomColor: const Color(0xFFF59E0B),
            textColor: const Color(0xFF2B1700),
            shimmer: false,
            onPressed: _armGoldenAdMode,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.play_circle_fill_rounded, size: 19),
                  const SizedBox(width: 6),
                  Text(
                    '${l10n.t('spinAd')} · ${l10n.t('previewTag')}',
                    maxLines: 1,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
          )
        else if (!widget.canFreeLaunch && !widget.canAdLaunch)
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: t.slotBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.surfaceBorder),
            ),
            child: Center(
              child: Text(
                l10n.t('spinDone'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: t.textMuted,
                ),
              ),
            ),
          ),

        const SizedBox(height: 6),

        // Transparent Odds & Fairness disclosure pill (Google Play Dec 2026 best practice)
        Center(
          child: InkWell(
            key: const ValueKey('lucky_odds_btn'),
            onTap: () => _openOddsSheet(context, l10n, t),
            borderRadius: BorderRadius.circular(14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 15, color: t.textMuted),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        l10n.t('oddsLabel'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: t.textMuted,
                          decoration: TextDecoration.underline,
                          decorationColor: t.textMuted.withAlpha(140),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
