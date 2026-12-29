import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../game/stage_blueprint.dart';
import '../l10n/app_strings.dart';
import '../services/progress_service.dart';
import '../services/sound_service.dart';

/// Testing-only tier preview switcher is enabled in debug builds or when built
/// with `--dart-define=ENABLE_TIER_PREVIEW=true`, and hidden in production release builds.
const bool kEnableTierPreview =
    kDebugMode || bool.fromEnvironment('ENABLE_TIER_PREVIEW', defaultValue: false);

class RetryCapDialog extends StatelessWidget {
  final ClearLaneTheme theme;
  final int stage;
  final int coins;
  final VoidCallback onWatchAd;
  final VoidCallback onBuyOne;
  final VoidCallback onBuyThree;

  const RetryCapDialog({
    super.key,
    required this.theme,
    required this.stage,
    required this.coins,
    required this.onWatchAd,
    required this.onBuyOne,
    required this.onBuyThree,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final canBuy1 = coins >= EconomyConfig.retrySingleCoinCost;
    final canBuy3 = coins >= EconomyConfig.retryPack3CoinCost;

    return AlertDialog(
      scrollable: true,
      backgroundColor: theme.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: theme.surfaceBorder),
      ),
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          l10n.t('outOfRetries'),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: theme.textPrimary,
          ),
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('outOfRetriesDesc', {'stage': stage}),
            style: TextStyle(color: theme.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onWatchAd,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFFCA3A),
              foregroundColor: const Color(0xFF1A1405),
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
            ),
            icon: const Icon(Icons.play_circle_fill_rounded, size: 19),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${l10n.t('watchAdRetries')} · ${l10n.t('previewTag')}',
                maxLines: 1,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: canBuy1 ? onBuyOne : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.textPrimary,
              side: BorderSide(color: theme.accent.withAlpha(140)),
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                l10n.t('buy1Retry', {
                  'coins': EconomyConfig.retrySingleCoinCost,
                }),
                maxLines: 1,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton(
            onPressed: canBuy3 ? onBuyThree : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.accent,
              side: BorderSide(color: theme.accent.withAlpha(170)),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                l10n.t('buy3Retries', {
                  'coins': EconomyConfig.retryPack3CoinCost,
                }),
                maxLines: 1,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          if (!canBuy1) ...[
            const SizedBox(height: 6),
            Text(
              '${l10n.t('notEnoughCoins')} ($coins 🪙)',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: theme.textMuted),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('close')),
        ),
      ],
    );
  }
}

class ThemeShopSheet extends StatefulWidget {
  final ProgressService progress;
  final VoidCallback onChanged;

  const ThemeShopSheet({
    super.key,
    required this.progress,
    required this.onChanged,
  });

  @override
  State<ThemeShopSheet> createState() => _ThemeShopSheetState();
}

class _ThemeShopSheetState extends State<ThemeShopSheet> {
  static const _iapPreview = [
    ('packStarterName', '\$1.99', 'packStarterDesc', false),
    ('packNoAdsName', '\$2.99', 'packNoAdsDesc', false),
    ('packVipName', 'packVipPrice', 'packVipDesc', true),
    ('packPouchName', '\$0.99', 'packPouchDesc', false),
    ('packThemesName', '\$2.49', 'packThemesDesc', false),
    ('packChestName', '\$2.99', 'packChestDesc', false),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final activeTheme = ThemeCatalog.byId(widget.progress.selectedThemeId);

    return Material(
      color: activeTheme.cardBg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('themesShop'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: activeTheme.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  RollingCoinPill(
                    coins: widget.progress.coins,
                    theme: activeTheme,
                    onTap: () {},
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: activeTheme.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: ThemeCatalog.all.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.36,
                        ),
                        itemBuilder: (context, index) {
                          final item = ThemeCatalog.all[index];
                          final unlocked = widget.progress.isThemeUnlocked(item);
                          final equipped =
                              widget.progress.selectedThemeId == item.id;
                          final cost = widget.progress.effectiveThemeCost(item);

                          String badgeText;
                          if (equipped) {
                            badgeText = l10n.t('equipped');
                          } else if (unlocked) {
                            badgeText = l10n.t('equip');
                          } else if (item.unlockType ==
                              ThemeUnlockType.referral) {
                            badgeText = l10n.t('referralOnly');
                          } else if (item.unlockType == ThemeUnlockType.vip) {
                            badgeText = l10n.t('vipOnly');
                          } else {
                            badgeText = '🪙 $cost';
                          }

                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              if (item.unlockType == ThemeUnlockType.referral ||
                                  (item.unlockType == ThemeUnlockType.vip &&
                                      !widget.progress.isVip)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(badgeText)),
                                );
                                return;
                              }
                              final ok =
                                  widget.progress.unlockAndSelectTheme(item);
                              if (!ok) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(l10n.t('notEnoughCoins')),
                                  ),
                                );
                              } else {
                                setState(() {});
                                widget.onChanged();
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [item.bgTop, item.bgBottom],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: equipped
                                      ? item.accent
                                      : item.textMuted.withAlpha(65),
                                  width: equipped ? 2.2 : 1.0,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 14,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: item.accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          l10n.themeNameById(item.id, item.name),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: item.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Align(
                                    alignment: AlignmentDirectional.bottomEnd,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: equipped
                                            ? item.accent
                                            : Colors.black.withAlpha(110),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          badgeText,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: equipped
                                                ? (item.isDark
                                                    ? Colors.black
                                                    : Colors.white)
                                                : Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      if (kEnableTierPreview) ...[
                      // Fair Free vs Paid Tier Preview (debug or ENABLE_TIER_PREVIEW only)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: activeTheme.boardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: activeTheme.secondaryAccent.withAlpha(110),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.science_outlined,
                                    size: 15,
                                    color: activeTheme.secondaryAccent,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      l10n.t('tierPreviewNote'),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: activeTheme.secondaryAccent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            for (final tier in PlayerTier.values)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    widget.progress.setPlayerTier(tier);
                                    setState(() {});
                                    widget.onChanged();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: widget.progress.playerTier == tier
                                          ? activeTheme.accent.withAlpha(42)
                                          : activeTheme.slotBg.withAlpha(130),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: widget.progress.playerTier == tier
                                            ? activeTheme.accent
                                            : Colors.transparent,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          widget.progress.playerTier == tier
                                              ? Icons.radio_button_checked_rounded
                                              : Icons.radio_button_off_rounded,
                                          size: 16,
                                          color: activeTheme.accent,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            switch (tier) {
                                              PlayerTier.free => l10n.t('tierFree'),
                                              PlayerTier.adFree => l10n.t('tierAdFree'),
                                              PlayerTier.vip => l10n.t('tierVip'),
                                            },
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: activeTheme.textPrimary,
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
                      ],
                      Text(
                        l10n.t('iapPacks'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: activeTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final pack in _iapPreview)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: activeTheme.boardBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.t(pack.$1),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: activeTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      l10n.t(pack.$3),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: activeTheme.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 112),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: activeTheme.accent.withAlpha(35),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          pack.$4 ? l10n.t(pack.$2) : pack.$2,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13,
                                            color: activeTheme.accent,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        l10n.t('comingSoonTag'),
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: activeTheme.textMuted,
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

class ProfileVaultsSheet extends StatefulWidget {
  final ProgressService progress;
  final int activeStage;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onChanged;

  const ProfileVaultsSheet({
    super.key,
    required this.progress,
    required this.activeStage,
    required this.onLanguageChanged,
    required this.onChanged,
  });

  @override
  State<ProfileVaultsSheet> createState() => _ProfileVaultsSheetState();
}

class _ProfileVaultsSheetState extends State<ProfileVaultsSheet> {
  static const _prestigeMilestones = [
    (50, 'perk50'),
    (150, 'perk150'),
    (300, 'perk300'),
    (500, 'perk500'),
    (1000, 'perk1000'),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = ThemeCatalog.byId(widget.progress.selectedThemeId);
    final stageStars = widget.progress.starsInStage(widget.activeStage);
    final totalStars = widget.progress.lifetimeStars;
    final style = widget.progress.aggregatedPlayStyle;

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
                        l10n.t('profileVaults'),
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
                  mainAxisSize: MainAxisSize.min,
                  children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _BadgeChip(
                    text: l10n.t('starsTotal', {'stars': totalStars}),
                    color: t.goldText,
                    bg: t.boardBg,
                  ),
                  _BadgeChip(
                    text: l10n.t('geniusCount', {
                      'count': widget.progress.geniusCount,
                    }),
                    color: t.accent,
                    bg: t.boardBg,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Stage Star Vaults (25 / 38 / 48 out of 50)
              Text(
                '${l10n.t('starVaults', {'stage': widget.activeStage})} ($stageStars/50 ★)',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: StageVaultTier.values.map((tier) {
                  final claimed = widget.progress.isVaultClaimed(
                    widget.activeStage,
                    tier,
                  );
                  final ready = !claimed && stageStars >= tier.requiredStars;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: t.boardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: ready
                              ? t.goldText
                              : t.textMuted.withAlpha(40),
                        ),
                      ),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${tier.requiredStars} ★',
                              maxLines: 1,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                color: ready ? t.goldText : t.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '+${tier.bonusCoins} ',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.textMuted,
                                  ),
                                ),
                                const ClearLaneCoinIcon(size: 13, spin: false),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: ready
                                  ? () {
                                      if (widget.progress.claimStageVault(
                                        widget.activeStage,
                                        tier,
                                      )) {
                                        SoundService.instance.playChestPop();
                                      }
                                      setState(() {});
                                      widget.onChanged();
                                    }
                                  : null,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 6,
                                ),
                                minimumSize: const Size(0, 44),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  claimed ? l10n.t('claimed') : l10n.t('claim'),
                                  maxLines: 1,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 16),

              // Lifetime Star Prestige Ladder
              Text(
                l10n.t('prestigeLadder'),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              for (final m in _prestigeMilestones)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Icon(
                        totalStars >= m.$1
                            ? Icons.check_circle_rounded
                            : Icons.lock_outline_rounded,
                        size: 16,
                        color: totalStars >= m.$1
                            ? const Color(0xFF2EC4B6)
                            : t.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${m.$1}★',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: t.secondaryAccent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.t(m.$2),
                          style: TextStyle(
                            fontSize: 13,
                            color: t.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 16),

              // Offline 5-Bar Play Style Profile (Honest, non-IQ)
              Text(
                l10n.t('playStyle'),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              _StyleBar(
                label: l10n.t('planning'),
                value: style.planning,
                theme: t,
              ),
              _StyleBar(
                label: l10n.t('precision'),
                value: style.precision,
                theme: t,
              ),
              _StyleBar(
                label: l10n.t('memory'),
                value: style.memory,
                theme: t,
              ),
              _StyleBar(
                label: l10n.t('speed'),
                value: style.speed,
                theme: t,
              ),
              _StyleBar(
                label: l10n.t('focus'),
                value: style.focus,
                theme: t,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.t('playStyleNote'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                  color: t.textMuted,
                ),
              ),

              const SizedBox(height: 16),

              // 24-Language System + Manual Override Picker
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

class _BadgeChip extends StatelessWidget {
  final String text;
  final Color color;
  final Color bg;

  const _BadgeChip({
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

class _StyleBar extends StatelessWidget {
  final String label;
  final int value;
  final ClearLaneTheme theme;

  const _StyleBar({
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
            width: 32,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                '$value',
                maxLines: 1,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: theme.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
