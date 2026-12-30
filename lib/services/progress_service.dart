import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme_catalog.dart';
import '../game/models.dart';
import '../game/stage_blueprint.dart';

enum PlayerTier { free, adFree, vip }

class WinSettlement {
  final int baseCoinsEarned;
  final int starBonusEarned;
  final int geniusBonusEarned;
  final int stageChestCoinsEarned;
  final int stageChestBoostersEarned;
  final int previousBestStars;
  final int newStars;
  final bool isNewGenius;
  final bool isFirstClear;

  const WinSettlement({
    required this.baseCoinsEarned,
    required this.starBonusEarned,
    required this.geniusBonusEarned,
    required this.stageChestCoinsEarned,
    required this.stageChestBoostersEarned,
    required this.previousBestStars,
    required this.newStars,
    required this.isNewGenius,
    required this.isFirstClear,
  });

  int get totalImmediateCoins =>
      baseCoinsEarned +
      starBonusEarned +
      geniusBonusEarned +
      stageChestCoinsEarned;
}

class CheckInReward {
  final int day;
  final int coins;
  final int hints;
  final int undos;

  const CheckInReward({
    required this.day,
    required this.coins,
    this.hints = 0,
    this.undos = 0,
  });
}

class SpinReward {
  final String label;
  final int coins;
  final int hints;
  final int undos;
  final int retries;

  const SpinReward({
    required this.label,
    this.coins = 0,
    this.hints = 0,
    this.undos = 0,
    this.retries = 0,
  });
}

class ProgressService {
  static const _kStageNumber = 'stage_number';
  static const _kCoins = 'coins_balance';
  static const _kBestStars = 'best_stars_map';
  static const _kGeniusLevels = 'genius_levels_set';
  static const _kClaimedChests = 'claimed_stage_chests';
  static const _kClaimedVaults = 'claimed_stage_vaults';
  static const _kRetryPoolStage = 'retry_pool_stage';
  static const _kRetryPoolRemaining = 'retry_pool_remaining';
  static const _kPersonalScores = 'personal_scores_v1';
  static const _kUnlockedThemes = 'unlocked_themes';
  static const _kSelectedTheme = 'selected_theme_id';
  static const _kLanguageCode = 'language_override_code';
  static const _kHaptics = 'haptics_enabled';
  static const _kSfx = 'sfx_enabled';
  static const _kShowLiveMovesHud = 'show_live_moves_hud';
  static const _kPlayerTier = 'player_tier';
  static const _kFreeRetryDate = 'free_retry_utc_date';
  static const _kSkipAdDate = 'vip_skip_ad_date';
  static const _kSkipAdRemaining = 'vip_skip_ad_remaining';
  static const _kFreeSpinsUsedToday = 'fc_free_spins_used_today';
  static const _kFreeSpinsDate = 'fc_free_spins_date';
  static const _kAgeGateDone = 'legal_age_gate_done';
  static const _kIsMinor = 'legal_is_minor_under18';
  static const _kPersonalizedAds = 'legal_personalized_ads';
  static const _kLastFullOpeningDate = 'last_full_opening_local_date';
  static const _kFreeHints = 'free_hints_count';
  static const _kFreeUndos = 'free_undos_count';
  static const _kPlayStyleHistory = 'play_style_history_v1';
  static const _kDailyHintDate = 'daily_hint_claim_date';
  static const _kCompletedTrainings = 'completed_training_stages';

  // Free Coins Hub persistence keys
  static const _kCheckInStreak = 'fc_checkin_streak';
  static const _kLastCheckInDate = 'fc_last_checkin_date';
  static const _kCheckInDoubledDate = 'fc_checkin_doubled_date';
  static const _kLastFreeSpinDate = 'fc_last_free_spin_date';
  static const _kLastAdSpinDate = 'fc_last_ad_spin_date';
  static const _kAdWatchDate = 'fc_ad_watch_date';
  static const _kAdWatchCount = 'fc_ad_watch_count';
  static const _kQuestDate = 'fc_quest_date';
  static const _kDailyClears = 'fc_daily_clears';
  static const _kDailyMaxCombo = 'fc_daily_max_combo';
  static const _kDailyFiveStar = 'fc_daily_five_star';
  static const _kDailyClaimedQuests = 'fc_daily_claimed_quests';
  static const _kGiftDate = 'fc_gift_date';
  static const _kGiftClaimsToday = 'fc_gift_claims_today';
  static const _kLastGiftMs = 'fc_last_gift_ms';
  static const _kLastWeeklyShareMs = 'fc_last_weekly_share_ms';
  static const _kReferralCount = 'fc_referral_count';
  static const _kStarterDone = 'fc_starter_done';
  static const _kStarterClaimed = 'fc_starter_claimed';

  // Phase 1 additive schema, daily reward guard, audio & accessibility keys
  static const _kSchemaVersion = 'save_schema_version';
  static const _kLastDailyCompletedDate = 'last_daily_completed_utc_date';
  static const _kMusicEnabled = 'music_enabled';
  static const _kMusicVolume = 'music_volume';
  static const _kSfxVolume = 'sfx_volume';
  static const _kReducedAnimations = 'reduced_animations';
  static const _kColorBlindSymbols = 'color_blind_symbols';
  static const _kEndlessBestWave = 'endless_best_wave';
  static const _kEndlessBestScore = 'endless_best_score';
  static const _kEndlessBestStreak = 'endless_best_streak';
  static const _kEndlessCoinsDate = 'endless_coins_utc_date';
  static const _kEndlessCoinsWavesToday = 'endless_coins_waves_today';
  static const int currentSchemaVersion = 2;

  // Economy v2 7-day check-in: 155 coins/week (~22/day avg) + 1 Hint on Day 7
  static const List<CheckInReward> sevenDayRewards = [
    CheckInReward(day: 1, coins: 10),
    CheckInReward(day: 2, coins: 12),
    CheckInReward(day: 3, coins: 15),
    CheckInReward(day: 4, coins: 18),
    CheckInReward(day: 5, coins: 22),
    CheckInReward(day: 6, coins: 28),
    CheckInReward(day: 7, coins: 50, hints: 1),
  ];

  // Economy v2 8-outcome pool for Lucky Arrow Lanes (12.5% each; pure-coin EV = 9.125/day free)
  static const List<SpinReward> spinWheelSlices = [
    SpinReward(label: '+5', coins: 5),
    SpinReward(label: '+12', coins: 12),
    SpinReward(label: '1 Hint', hints: 1),
    SpinReward(label: '+8', coins: 8),
    SpinReward(label: '+30', coins: 30),
    SpinReward(label: '1 Undo', undos: 1),
    SpinReward(label: '+18', coins: 18),
    SpinReward(label: '+1 Retry', retries: 1),
  ];

  static const int dailyAdWatchCap = 5;
  static const int adWatchCoinReward = 25;
  static const int adWatchMilestoneBonus = 25;
  static const int giftBoxDailyCap = 3;
  static const int giftBoxCoinReward = 5;
  static const Duration giftBoxCooldown = Duration(hours: 4);
  static const int weeklyShareBonusCoins = 20;
  static const int freeDailyRetryAllowance = 5;
  static const int vipDailySkipAdTickets = 3;

  int currentGlobalLevel = 1;
  int coins = EconomyConfig.initialCoins;
  int endlessBestWave = 0;
  int endlessBestScore = 0;
  int endlessBestStreak = 0;
  String endlessCoinsDate = '';
  int endlessCoinsWavesToday = 0;
  Map<int, int> bestStars = {};
  Set<int> geniusLevels = {};
  Set<int> claimedStageChests = {};
  Set<String> claimedStageVaults = {};

  /// Monotonic highest Stage whose retry pool was initialized.
  /// Visiting older Stages NEVER resets or refills free retries!
  int retryPoolStage = 1;
  int retryPoolRemaining = 5;

  Map<String, List<LocalRunRecord>> personalScores = {};
  Set<String> unlockedThemes = {
    'arcade_cobalt',
    'midnight_slate',
    'daylight_linen',
    'high_contrast',
  };
  String selectedThemeId = 'arcade_cobalt';
  String languageCode = 'system';
  bool hapticsEnabled = true;
  bool sfxEnabled = true;
  bool musicEnabled = true;
  double musicVolume = 0.42;
  double sfxVolume = 1.0;
  bool reducedAnimations = false;
  bool colorBlindSymbols = true;
  bool showLiveMovesHud = true;
  PlayerTier playerTier = PlayerTier.free;
  String freeRetryDate = '';
  String skipAdDate = '';
  int skipAdTicketsRemaining = 0;
  String freeSpinsDate = '';
  int freeSpinsUsedToday = 0;
  bool ageGateCompleted = false;
  bool isMinorUser = false;
  bool personalizedAdsConsent = false;
  String lastFullOpeningDate = '';
  String lastDailyCompletedDate = '';
  int freeHints = 1;
  int freeUndos = 1;
  List<PlayStyleMetrics> playStyleHistory = [];
  String lastDailyHintDate = '';
  Set<int> completedTrainingStages = {};

  /// Records an Endless Mode wave clear independently of Stage progression,
  /// five-star ratings, or the Stage retry pool. Returns modest coins earned.
  int recordEndlessWaveClear({
    required int wave,
    required int runScore,
    required int streak,
  }) {
    _syncDailyBuckets();
    final safeWave = max(1, wave);
    final safeStreak = max(1, streak);
    var bonusCoins = 0;
    if (endlessCoinsWavesToday < EconomyConfig.endlessDailyCoinWaveCap) {
      bonusCoins =
          8 + min<int>(10, safeWave - 1) + (safeStreak % 3 == 0 ? 5 : 0);
      coins += bonusCoins;
      endlessCoinsWavesToday++;
    }
    if (safeWave > endlessBestWave) endlessBestWave = safeWave;
    if (runScore > endlessBestScore) endlessBestScore = runScore;
    if (safeStreak > endlessBestStreak) endlessBestStreak = safeStreak;
    save();
    return bonusCoins;
  }

  // Free Coins Hub state
  int checkInStreak = 0;
  String lastCheckInDate = '';
  String checkInDoubledDate = '';
  String lastFreeSpinDate = '';
  String lastAdSpinDate = '';
  String adWatchDate = '';
  int adWatchCount = 0;
  String questDate = '';
  int dailyLevelsCleared = 0;
  int dailyMaxCombo = 0;
  bool dailyFiveStarEarned = false;
  Set<String> dailyClaimedQuests = {};
  String giftDate = '';
  int giftClaimsToday = 0;
  int lastGiftMs = 0;
  int lastWeeklyShareMs = 0;
  int referralCount = 0;
  Set<String> starterDone = {};
  Set<String> starterClaimed = {};

  int schemaVersion = currentSchemaVersion;
  Future<void>? _activeSaveFuture;
  bool _savePending = false;
  int saveFailureCount = 0;
  void Function(Object error)? onSaveError;

  bool get isDailyCompletedToday =>
      lastDailyCompletedDate == _utcDateKey(DateTime.now().toUtc());

  int get lifetimeStars =>
      bestStars.values.fold<int>(0, (sum, s) => sum + s);

  int get geniusCount => geniusLevels.length;

  int get currentStage => (currentGlobalLevel - 1) ~/ 10 + 1;

  /// True if [globalLevel] has already been cleared/unlocked before the frontier.
  /// Replaying ANY cleared level ALWAYS requires consuming 1 Retry (closing
  /// the infinite Stage-selector replay loophole!).
  bool isReplayLevel(int globalLevel) {
    return globalLevel < currentGlobalLevel || bestStars.containsKey(globalLevel);
  }

  bool get isAdFreeOrVip =>
      playerTier == PlayerTier.adFree || playerTier == PlayerTier.vip;

  bool get isVip => playerTier == PlayerTier.vip;

  /// VIP Pass unlocks Unlimited Star-Chase Retries on already-cleared levels!
  bool hasUnlimitedReplayFor(int globalLevel) {
    return isVip && isReplayLevel(globalLevel);
  }

  int get dailyFreeSpinLimit => isVip ? 2 : 1;

  int get skipAdTicketsLeft {
    _syncDailyBuckets();
    return isVip ? skipAdTicketsRemaining : 0;
  }

  bool consumeSkipAdTicket() {
    _syncDailyBuckets();
    if (!isVip || skipAdTicketsRemaining <= 0) return false;
    skipAdTicketsRemaining--;
    save();
    return true;
  }

  void setAgeGateResult({required bool isMinor}) {
    ageGateCompleted = true;
    isMinorUser = isMinor;
    if (isMinor) {
      personalizedAdsConsent = false;
    }
    save();
  }


  /// Returns true on the FIRST cold launch of each local calendar day (resets at
  /// local midnight on every device) so ClearLane plays the full 3.8s Liquid Lanes
  /// sequence once per day, then switches to the snappy 1.4s version until tomorrow.
  bool consumeFullOpeningForToday([DateTime? nowLocal]) {
    final today = _localDateKey(nowLocal ?? DateTime.now());
    if (lastFullOpeningDate != today) {
      lastFullOpeningDate = today;
      save();
      return true;
    }
    return false;
  }

  String _localDateKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  void setPersonalizedAdsConsent(bool enabled) {
    // Under-18 users are strictly locked to non-personalized ads (DPDP/COPPA/GDPR-K)
    personalizedAdsConsent = isMinorUser ? false : enabled;
    save();
  }

  void setPlayerTier(PlayerTier tier) {
    playerTier = tier;
    _syncDailyBuckets();
    if (tier == PlayerTier.vip) {
      unlockedThemes.add('obsidian_gold');
      if (skipAdTicketsRemaining <= 0) {
        skipAdTicketsRemaining = vipDailySkipAdTickets;
      }
    } else if (tier == PlayerTier.adFree) {
      retryPoolStage = currentStage;
      retryPoolRemaining = EconomyConfig.freeRetriesForStage(
            currentStage,
            lifetimeStars: lifetimeStars,
          ) +
          1;
    } else {
      freeRetryDate = _utcDateKey(DateTime.now().toUtc());
      retryPoolRemaining = min(
        retryPoolRemaining,
        EconomyConfig.freeRetriesForStage(
          currentStage,
          lifetimeStars: lifetimeStars,
        ),
      );
    }
    save();
  }

  int effectiveThemeCost(ClearLaneTheme theme) {
    final base = theme.effectiveCost(lifetimeStars);
    if (base <= 0) return 0;
    return isVip ? (base * 0.70).round() : base;
  }

  int starsInStage(int stage) {
    final start = (stage - 1) * 10 + 1;
    var sum = 0;
    for (var lv = start; lv < start + 10; lv++) {
      sum += bestStars[lv] ?? 0;
    }
    return sum;
  }

  PlayStyleMetrics get aggregatedPlayStyle {
    if (playStyleHistory.isEmpty) {
      return const PlayStyleMetrics(
        planning: 50,
        precision: 50,
        memory: 50,
        speed: 50,
        focus: 50,
      );
    }
    var pl = 0, pr = 0, me = 0, sp = 0, fo = 0;
    for (final m in playStyleHistory) {
      pl += m.planning;
      pr += m.precision;
      me += m.memory;
      sp += m.speed;
      fo += m.focus;
    }
    final n = playStyleHistory.length;
    return PlayStyleMetrics(
      planning: (pl / n).round(),
      precision: (pr / n).round(),
      memory: (me / n).round(),
      speed: (sp / n).round(),
      focus: (fo / n).round(),
    );
  }

  void _syncDailyBuckets([DateTime? nowUtc]) {
    final today = _utcDateKey(nowUtc ?? DateTime.now().toUtc());
    if (adWatchDate != today) {
      adWatchDate = today;
      adWatchCount = 0;
    }
    if (questDate != today) {
      questDate = today;
      dailyLevelsCleared = 0;
      dailyMaxCombo = 0;
      dailyFiveStarEarned = false;
      dailyClaimedQuests = {};
    }
    if (giftDate != today) {
      giftDate = today;
      giftClaimsToday = 0;
    }
    if (freeSpinsDate != today) {
      freeSpinsDate = today;
      freeSpinsUsedToday = 0;
    }
    if (playerTier == PlayerTier.free && freeRetryDate != today) {
      freeRetryDate = today;
      final allowance = EconomyConfig.freeRetriesForStage(
        currentStage,
        lifetimeStars: lifetimeStars,
      );
      retryPoolRemaining = max(retryPoolRemaining, allowance);
    }
    if (endlessCoinsDate != today) {
      endlessCoinsDate = today;
      endlessCoinsWavesToday = 0;
    }
    if (skipAdDate != today) {
      skipAdDate = today;
      skipAdTicketsRemaining = isVip ? vipDailySkipAdTickets : 0;
    }
  }

  // --- Free Coins Hub Getters ---
  bool get canClaimDailyCheckIn {
    final today = _utcDateKey(DateTime.now().toUtc());
    return lastCheckInDate != today;
  }

  bool get canDoubleTodayCheckIn {
    final today = _utcDateKey(DateTime.now().toUtc());
    return lastCheckInDate == today && checkInDoubledDate != today;
  }

  int get nextCheckInDayIndex {
    final today = _utcDateKey(DateTime.now().toUtc());
    if (lastCheckInDate == today) {
      return max(0, (checkInStreak - 1) % 7);
    }
    return checkInStreak % 7;
  }

  bool get canUseFreeSpin {
    _syncDailyBuckets();
    return freeSpinsUsedToday < dailyFreeSpinLimit;
  }

  bool get canUseAdSpin {
    final today = _utcDateKey(DateTime.now().toUtc());
    return lastAdSpinDate != today;
  }

  int get adWatchesToday {
    _syncDailyBuckets();
    return adWatchCount;
  }

  bool get canWatchRewardedCoins => adWatchesToday < dailyAdWatchCap;

  Duration get giftBoxRemainingCooldown {
    _syncDailyBuckets();
    if (giftClaimsToday >= giftBoxDailyCap) return Duration.zero;
    if (lastGiftMs <= 0) return Duration.zero;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastGiftMs;
    final rem = giftBoxCooldown.inMilliseconds - elapsed;
    return rem > 0 ? Duration(milliseconds: rem) : Duration.zero;
  }

  bool get canClaimGiftBox {
    _syncDailyBuckets();
    return giftClaimsToday < giftBoxDailyCap &&
        giftBoxRemainingCooldown == Duration.zero;
  }

  bool get canClaimWeeklyShareBonus {
    if (lastWeeklyShareMs <= 0) return true;
    final elapsedMs = DateTime.now().millisecondsSinceEpoch - lastWeeklyShareMs;
    return elapsedMs >= const Duration(days: 7).inMilliseconds;
  }

  bool isDailyQuestReady(String id) {
    _syncDailyBuckets();
    if (dailyClaimedQuests.contains(id)) return false;
    return switch (id) {
      'levels' => dailyLevelsCleared >= 3,
      'combo' => dailyMaxCombo >= 6,
      'five_star' => dailyFiveStarEarned,
      'all_bonus' => dailyClaimedQuests.containsAll(const {'levels', 'combo', 'five_star'}),
      _ => false,
    };
  }

  bool isStarterQuestReady(String id) =>
      starterDone.contains(id) && !starterClaimed.contains(id);

  bool get hasClaimableFreeCoins {
    return canClaimDailyCheckIn ||
        canUseFreeSpin ||
        canClaimGiftBox ||
        isDailyQuestReady('levels') ||
        isDailyQuestReady('combo') ||
        isDailyQuestReady('five_star') ||
        isDailyQuestReady('all_bonus') ||
        isStarterQuestReady('practice') ||
        isStarterQuestReady('daily') ||
        isStarterQuestReady('theme');
  }

  // --- Free Coins Hub Actions ---
  CheckInReward? claimDailyCheckIn() {
    if (!canClaimDailyCheckIn) return null;
    final today = _utcDateKey(DateTime.now().toUtc());
    final yesterday = _utcDateKey(
      DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    if (lastCheckInDate == yesterday) {
      checkInStreak = (checkInStreak % 7) + 1;
    } else {
      checkInStreak = 1;
    }
    lastCheckInDate = today;
    final baseReward = sevenDayRewards[checkInStreak - 1];
    final mult = isVip ? 2 : 1;
    final reward = CheckInReward(
      day: baseReward.day,
      coins: baseReward.coins * mult,
      hints: baseReward.hints,
      undos: baseReward.undos,
    );
    coins += reward.coins;
    freeHints += reward.hints;
    freeUndos += reward.undos;
    save();
    return reward;
  }

  int doubleTodayCheckInViaAd() {
    if (!canDoubleTodayCheckIn) return 0;
    final today = _utcDateKey(DateTime.now().toUtc());
    checkInDoubledDate = today;
    final reward = sevenDayRewards[max(0, (checkInStreak - 1) % 7)];
    coins += reward.coins;
    save();
    return reward.coins;
  }

  SpinReward applySpinReward(int sliceIndex, {required bool isAdSpin}) {
    final today = _utcDateKey(DateTime.now().toUtc());
    _syncDailyBuckets();
    if (isAdSpin) {
      if (!canUseAdSpin) return const SpinReward(label: '—');
      lastAdSpinDate = today;
    } else {
      if (!canUseFreeSpin) return const SpinReward(label: '—');
      lastFreeSpinDate = today;
      freeSpinsUsedToday++;
    }
    final safeIdx = sliceIndex.abs() % spinWheelSlices.length;
    final baseReward = spinWheelSlices[safeIdx];
    final doubledCoins = isAdSpin ? baseReward.coins * 2 : baseReward.coins;
    final reward = SpinReward(
      label: isAdSpin && baseReward.coins > 0
          ? '+$doubledCoins'
          : baseReward.label,
      coins: doubledCoins,
      hints: baseReward.hints,
      undos: baseReward.undos,
      retries: baseReward.retries,
    );
    coins += reward.coins;
    freeHints += reward.hints;
    freeUndos += reward.undos;
    if (reward.retries > 0) {
      retryPoolRemaining += reward.retries;
    }
    save();
    return reward;
  }

  int claimRewardedVideoCoins() {
    _syncDailyBuckets();
    if (adWatchCount >= dailyAdWatchCap) return 0;
    adWatchCount++;
    var total = adWatchCoinReward;
    if (adWatchCount == dailyAdWatchCap) {
      total += adWatchMilestoneBonus;
    }
    coins += total;
    save();
    return total;
  }

  int claimDailyQuest(String id) {
    if (!isDailyQuestReady(id)) return 0;
    final reward = switch (id) {
      'levels' => 10,
      'combo' => 10,
      'five_star' => 15,
      'all_bonus' => 25,
      _ => 0,
    };
    if (reward <= 0) return 0;
    dailyClaimedQuests.add(id);
    coins += reward;
    save();
    return reward;
  }

  int claimGiftBox() {
    if (!canClaimGiftBox) return 0;
    giftClaimsToday++;
    lastGiftMs = DateTime.now().millisecondsSinceEpoch;
    coins += giftBoxCoinReward;
    save();
    return giftBoxCoinReward;
  }

  int recordSocialShareAndMaybeGrantWeeklyBonus() {
    if (!canClaimWeeklyShareBonus) return 0;
    lastWeeklyShareMs = DateTime.now().millisecondsSinceEpoch;
    coins += weeklyShareBonusCoins;
    save();
    return weeklyShareBonusCoins;
  }

  void markStarterQuestDone(String id) {
    if (starterDone.add(id)) {
      save();
    }
  }

  int claimStarterQuest(String id) {
    if (!isStarterQuestReady(id)) return 0;
    final reward = switch (id) {
      'practice' => 15,
      'daily' => 25,
      'theme' => 10,
      _ => 0,
    };
    if (reward <= 0) return 0;
    starterClaimed.add(id);
    coins += reward;
    save();
    return reward;
  }

  int _readInt(SharedPreferences prefs, String key, int fallback) {
    try {
      final v = prefs.get(key);
      if (v is int) return v;
      if (v is num && v.isFinite) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
    } catch (_) {}
    return fallback;
  }

  double _readDouble(SharedPreferences prefs, String key, double fallback) {
    try {
      final v = prefs.get(key);
      if (v is double && v.isFinite) return v;
      if (v is num && v.isFinite) return v.toDouble();
      if (v is String) {
        final parsed = double.tryParse(v);
        if (parsed != null && parsed.isFinite) return parsed;
      }
    } catch (_) {}
    return fallback;
  }

  bool _readBool(SharedPreferences prefs, String key, bool fallback) {
    try {
      final v = prefs.get(key);
      if (v is bool) return v;
    } catch (_) {}
    return fallback;
  }

  String _readString(SharedPreferences prefs, String key, String fallback) {
    try {
      final v = prefs.get(key);
      if (v is String) return v;
    } catch (_) {}
    return fallback;
  }

  List<String>? _readStringList(SharedPreferences prefs, String key) {
    try {
      final v = prefs.get(key);
      if (v is List) {
        return v.whereType<String>().toList();
      }
    } catch (_) {}
    return null;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    var needsSave = false;

    final savedSchema = _readInt(prefs, _kSchemaVersion, 0);
    if (savedSchema < currentSchemaVersion) {
      needsSave = true;
    }
    schemaVersion = currentSchemaVersion;

    currentGlobalLevel = max(1, _readInt(prefs, _kStageNumber, 1));
    coins = max(0, _readInt(prefs, _kCoins, EconomyConfig.initialCoins));
    endlessBestWave = max(0, _readInt(prefs, _kEndlessBestWave, 0));
    endlessBestScore = max(0, _readInt(prefs, _kEndlessBestScore, 0));
    endlessBestStreak = max(0, _readInt(prefs, _kEndlessBestStreak, 0));
    endlessCoinsDate = _readString(prefs, _kEndlessCoinsDate, '');
    endlessCoinsWavesToday = max(0, _readInt(prefs, _kEndlessCoinsWavesToday, 0));
    hapticsEnabled = _readBool(prefs, _kHaptics, true);
    sfxEnabled = _readBool(prefs, _kSfx, true);
    musicEnabled = _readBool(prefs, _kMusicEnabled, true);
    musicVolume = _readDouble(prefs, _kMusicVolume, 0.42).clamp(0.0, 1.0);
    sfxVolume = _readDouble(prefs, _kSfxVolume, 1.0).clamp(0.0, 1.0);
    reducedAnimations = _readBool(prefs, _kReducedAnimations, false);
    colorBlindSymbols = _readBool(prefs, _kColorBlindSymbols, true);
    showLiveMovesHud = _readBool(prefs, _kShowLiveMovesHud, true);

    final rawTier = _readString(prefs, _kPlayerTier, 'free');
    playerTier = PlayerTier.values.firstWhere(
      (e) => e.name == rawTier,
      orElse: () => PlayerTier.free,
    );
    freeRetryDate = _readString(prefs, _kFreeRetryDate, '');
    skipAdDate = _readString(prefs, _kSkipAdDate, '');
    skipAdTicketsRemaining = max(
      0,
      _readInt(
        prefs,
        _kSkipAdRemaining,
        isVip ? vipDailySkipAdTickets : 0,
      ),
    );
    freeSpinsDate = _readString(prefs, _kFreeSpinsDate, '');
    freeSpinsUsedToday = max(0, _readInt(prefs, _kFreeSpinsUsedToday, 0));
    ageGateCompleted = _readBool(prefs, _kAgeGateDone, false);
    isMinorUser = _readBool(prefs, _kIsMinor, false);
    personalizedAdsConsent =
        isMinorUser ? false : _readBool(prefs, _kPersonalizedAds, false);
    lastFullOpeningDate = _readString(prefs, _kLastFullOpeningDate, '');
    lastDailyCompletedDate = _readString(prefs, _kLastDailyCompletedDate, '');
    languageCode = _readString(prefs, _kLanguageCode, 'system');
    freeHints = max(0, _readInt(prefs, _kFreeHints, 1));
    freeUndos = max(0, _readInt(prefs, _kFreeUndos, 1));
    lastDailyHintDate = _readString(prefs, _kDailyHintDate, '');

    final savedTheme = prefs.containsKey(_kSelectedTheme)
        ? _readString(prefs, _kSelectedTheme, 'arcade_cobalt')
        : null;
    if (savedTheme != null) {
      selectedThemeId = savedTheme;
    } else {
      final legacyDark = _readBool(prefs, 'dark_mode', true);
      selectedThemeId = legacyDark ? 'arcade_cobalt' : 'daylight_linen';
      needsSave = true;
    }

    final savedUnlocked = _readStringList(prefs, _kUnlockedThemes);
    unlockedThemes = {
      ...?savedUnlocked,
      'arcade_cobalt',
      'midnight_slate',
      'daylight_linen',
      'high_contrast',
    };

    final rawStars = prefs.containsKey(_kBestStars)
        ? _readString(prefs, _kBestStars, '')
        : null;
    if (rawStars != null && rawStars.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawStars);
        if (decoded is Map<String, dynamic>) {
          final parsed = <int, int>{};
          for (final e in decoded.entries) {
            final k = int.tryParse(e.key);
            final v = e.value;
            if (k != null && k >= 1 && v is num && v.isFinite) {
              final clamped = v.toInt().clamp(1, 5);
              if (clamped != v.toInt()) needsSave = true;
              parsed[k] = clamped;
            }
          }
          bestStars = parsed;
        }
      } catch (e) {
        saveFailureCount++;
        onSaveError?.call(e);
      }
    }

    final rawGenius = _readStringList(prefs, _kGeniusLevels);
    if (rawGenius != null) {
      geniusLevels =
          rawGenius.map(int.tryParse).whereType<int>().where((e) => e >= 1).toSet();
    }

    final rawChests = _readStringList(prefs, _kClaimedChests);
    if (rawChests != null) {
      claimedStageChests =
          rawChests.map(int.tryParse).whereType<int>().where((e) => e >= 1).toSet();
    }

    final rawTrainings = _readStringList(prefs, _kCompletedTrainings);
    if (rawTrainings != null) {
      completedTrainingStages = rawTrainings
          .map(int.tryParse)
          .whereType<int>()
          .where((e) => e >= 1)
          .toSet();
    }

    final rawVaults = _readStringList(prefs, _kClaimedVaults);
    if (rawVaults != null) {
      claimedStageVaults = rawVaults.toSet();
    }

    final rawScores = prefs.containsKey(_kPersonalScores)
        ? _readString(prefs, _kPersonalScores, '')
        : null;
    if (rawScores != null && rawScores.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawScores);
        if (decoded is Map<String, dynamic>) {
          final parsed = <String, List<LocalRunRecord>>{};
          for (final e in decoded.entries) {
            if (e.value is List<dynamic>) {
              final list = <LocalRunRecord>[];
              for (final item in (e.value as List<dynamic>)) {
                if (item is Map<String, dynamic>) {
                  try {
                    list.add(LocalRunRecord.fromJson(item));
                  } catch (_) {
                    // Skip only the corrupted entry, preserving valid runs.
                  }
                }
              }
              if (list.isNotEmpty) {
                parsed[e.key] = list;
              }
            }
          }
          personalScores = parsed;
        }
      } catch (e) {
        saveFailureCount++;
        onSaveError?.call(e);
      }
    }

    final rawStyle = prefs.containsKey(_kPlayStyleHistory)
        ? _readString(prefs, _kPlayStyleHistory, '')
        : null;
    if (rawStyle != null && rawStyle.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawStyle);
        if (decoded is List<dynamic>) {
          final parsed = <PlayStyleMetrics>[];
          for (final e in decoded) {
            if (e is Map<String, dynamic>) {
              try {
                parsed.add(PlayStyleMetrics.fromJson(e));
              } catch (_) {
                // Skip only the corrupted entry.
              }
            }
          }
          playStyleHistory = parsed;
        }
      } catch (e) {
        saveFailureCount++;
        onSaveError?.call(e);
      }
    }

    // Free Coins Hub fields
    checkInStreak = max(0, _readInt(prefs, _kCheckInStreak, 0));
    lastCheckInDate = _readString(prefs, _kLastCheckInDate, '');
    checkInDoubledDate = _readString(prefs, _kCheckInDoubledDate, '');
    lastFreeSpinDate = _readString(prefs, _kLastFreeSpinDate, '');
    lastAdSpinDate = _readString(prefs, _kLastAdSpinDate, '');
    adWatchDate = _readString(prefs, _kAdWatchDate, '');
    adWatchCount = _readInt(prefs, _kAdWatchCount, 0).clamp(0, dailyAdWatchCap);
    questDate = _readString(prefs, _kQuestDate, '');
    dailyLevelsCleared = max(0, _readInt(prefs, _kDailyClears, 0));
    dailyMaxCombo = max(0, _readInt(prefs, _kDailyMaxCombo, 0));
    dailyFiveStarEarned = _readBool(prefs, _kDailyFiveStar, false);
    dailyClaimedQuests = (_readStringList(prefs, _kDailyClaimedQuests) ?? const []).toSet();
    giftDate = _readString(prefs, _kGiftDate, '');
    giftClaimsToday = _readInt(prefs, _kGiftClaimsToday, 0).clamp(0, giftBoxDailyCap);
    lastGiftMs = max(0, _readInt(prefs, _kLastGiftMs, 0));
    lastWeeklyShareMs = max(0, _readInt(prefs, _kLastWeeklyShareMs, 0));
    referralCount = max(0, _readInt(prefs, _kReferralCount, 0));
    starterDone = (_readStringList(prefs, _kStarterDone) ?? const []).toSet();
    starterClaimed = (_readStringList(prefs, _kStarterClaimed) ?? const []).toSet();

    final prevQuestDate = questDate;
    final prevAdDate = adWatchDate;
    final prevGiftDate = giftDate;
    final prevFreeSpinsDate = freeSpinsDate;
    final prevRetryDate = freeRetryDate;
    final prevSkipDate = skipAdDate;
    _syncDailyBuckets();
    if (prevQuestDate != questDate ||
        prevAdDate != adWatchDate ||
        prevGiftDate != giftDate ||
        prevFreeSpinsDate != freeSpinsDate ||
        prevRetryDate != freeRetryDate ||
        prevSkipDate != skipAdDate) {
      needsSave = true;
    }

    final savedStage = max(0, _readInt(prefs, _kRetryPoolStage, 0));
    final activeStage = currentStage;
    if (playerTier == PlayerTier.free) {
      retryPoolStage = max(activeStage, savedStage);
      final today = _utcDateKey(DateTime.now().toUtc());
      final allowance = EconomyConfig.freeRetriesForStage(
        activeStage,
        lifetimeStars: lifetimeStars,
      );
      if (freeRetryDate == today && prefs.containsKey(_kRetryPoolRemaining)) {
        retryPoolRemaining = max(
          0,
          _readInt(prefs, _kRetryPoolRemaining, allowance),
        );
      } else {
        freeRetryDate = today;
        retryPoolRemaining = allowance;
        needsSave = true;
      }
    } else if (savedStage >= activeStage && savedStage > 0) {
      retryPoolStage = savedStage;
      retryPoolRemaining = max(
        0,
        _readInt(
          prefs,
          _kRetryPoolRemaining,
          EconomyConfig.freeRetriesForStage(
            activeStage,
            lifetimeStars: lifetimeStars,
          ),
        ),
      );
    } else {
      retryPoolStage = activeStage;
      retryPoolRemaining = EconomyConfig.freeRetriesForStage(
            activeStage,
            lifetimeStars: lifetimeStars,
          ) +
          (playerTier == PlayerTier.adFree ? 1 : 0);
      needsSave = true;
    }

    // 50★ Prestige Perk: +1 Free Daily Hint once per UTC day (capped at 2 auto-granted freebies)
    final today = _utcDateKey(DateTime.now().toUtc());
    if (lifetimeStars >= 50 && lastDailyHintDate != today) {
      if (freeHints < EconomyConfig.maxAutoGrantedHints) {
        freeHints++;
      }
      lastDailyHintDate = today;
      needsSave = true;
    }

    if (needsSave) {
      await save();
    }
  }

  /// Advances the Stage retry pool ONLY when entering a genuinely NEW higher Stage.
  /// Unused retries EXPIRE on advancing to a new Stage (zero carryover).
  /// Visiting an earlier Stage (e.g., Stage 1 while frontier is Stage 3) NEVER
  /// resets or refills free retries!
  void syncRetryPoolForStage(int stage) {
    final prevQuestDate = questDate;
    final prevRetryDate = freeRetryDate;
    _syncDailyBuckets();
    var dirty = prevQuestDate != questDate || prevRetryDate != freeRetryDate;
    if (stage > retryPoolStage) {
      retryPoolStage = stage;
      dirty = true;
      if (playerTier != PlayerTier.free) {
        retryPoolRemaining = EconomyConfig.freeRetriesForStage(
              stage,
              lifetimeStars: lifetimeStars,
            ) +
            (playerTier == PlayerTier.adFree ? 1 : 0);
      }
      if (lifetimeStars >= 300 && freeHints < EconomyConfig.maxAutoGrantedHints) {
        freeHints++;
      }
    }
    if (dirty) {
      save();
    }
  }

  bool consumeFreeRetryForStage(int stage) {
    syncRetryPoolForStage(stage);
    if (retryPoolRemaining <= 0) return false;
    retryPoolRemaining--;
    save();
    return true;
  }

  void grantRetries(int count) {
    if (count <= 0) return;
    retryPoolRemaining += count;
    save();
  }

  bool spendCoins(int amount) {
    if (amount <= 0) return true;
    if (coins < amount) return false;
    coins -= amount;
    save();
    return true;
  }

  void addCoins(int amount) {
    if (amount <= 0) return;
    coins += amount;
    save();
  }

  bool isThemeUnlocked(ClearLaneTheme theme) {
    if (theme.unlockType == ThemeUnlockType.vip && isVip) return true;
    return theme.unlockType == ThemeUnlockType.free ||
        unlockedThemes.contains(theme.id);
  }

  bool unlockAndSelectTheme(ClearLaneTheme theme) {
    if (isThemeUnlocked(theme)) {
      selectedThemeId = theme.id;
      starterDone.add('theme');
      save();
      return true;
    }
    if (theme.unlockType != ThemeUnlockType.coins) return false;
    final cost = effectiveThemeCost(theme);
    if (coins < cost) return false;
    coins -= cost;
    unlockedThemes.add(theme.id);
    selectedThemeId = theme.id;
    starterDone.add('theme');
    save();
    return true;
  }

  bool hasSeenTrainingForStage(int stage) =>
      completedTrainingStages.contains(stage);

  void markTrainingDoneForStage(int stage) {
    final added = completedTrainingStages.add(stage);
    final qAdded = starterDone.add('practice');
    if (added || qAdded) {
      save();
    }
  }

  bool isVaultClaimed(int stage, StageVaultTier tier) {
    return claimedStageVaults.contains('$stage:${tier.name}');
  }

  bool claimStageVault(int stage, StageVaultTier tier) {
    if (isVaultClaimed(stage, tier)) return false;
    if (starsInStage(stage) < tier.requiredStars) return false;
    claimedStageVaults.add('$stage:${tier.name}');
    coins += tier.bonusCoins;
    freeHints += tier.bonusHints;
    freeUndos += tier.bonusUndos;
    if (tier.bonusRetries > 0) {
      retryPoolRemaining += tier.bonusRetries;
    }
    save();
    return true;
  }

  List<LocalRunRecord> topRunsForKey(String key) {
    return List<LocalRunRecord>.from(personalScores[key] ?? const []);
  }

  WinSettlement recordWin({
    required StageAddress address,
    required bool isDaily,
    required String scoreKey,
    required int stars,
    required bool isGenius,
    required int score,
    required RunTelemetry telemetry,
    required int parEffort,
    required int bufferCapacity,
  }) {
    final today = _utcDateKey(DateTime.now().toUtc());
    _syncDailyBuckets();

    final clampedStars = stars.clamp(1, 5);
    final isRepeatDaily = isDaily && lastDailyCompletedDate == today;
    final prevStars = isDaily ? 0 : (bestStars[address.globalLevel] ?? 0);
    final isFirstClear = isDaily ? !isRepeatDaily : prevStars == 0;

    final baseCoins = isFirstClear
        ? (isDaily ? EconomyConfig.dailyChallengeBaseCoins : address.baseCoinReward)
        : 0;
    final starDelta = isDaily
        ? (isRepeatDaily
            ? 0
            : EconomyConfig.totalStarBonus(LevelRole.flow, clampedStars))
        : EconomyConfig.starBonusDelta(
            role: address.role,
            previousBestStars: prevStars,
            newStars: clampedStars,
          );

    final isNewGenius = isGenius &&
        (isDaily
            ? !isRepeatDaily
            : !geniusLevels.contains(address.globalLevel));
    final geniusBonus = isNewGenius ? EconomyConfig.geniusBonusCoins : 0;

    if (!isDaily) {
      if (clampedStars > prevStars) {
        bestStars[address.globalLevel] = clampedStars;
      }
      if (isGenius) {
        geniusLevels.add(address.globalLevel);
      }
    } else {
      lastDailyCompletedDate = today;
      starterDone.add('daily');
    }

    // Track daily mini-quests (anti-farm: count first-time clears & genuine star gains)
    if (isFirstClear) {
      dailyLevelsCleared++;
    }
    if (!isRepeatDaily) {
      dailyMaxCombo = max(dailyMaxCombo, telemetry.maxCombo);
      if (clampedStars >= 5 && (isFirstClear || clampedStars > prevStars)) {
        dailyFiveStarEarned = true;
      }
    }

    var chestCoins = 0;
    var chestBoosters = 0;
    if (!isDaily &&
        address.triggersStageChest &&
        !claimedStageChests.contains(address.stage)) {
      claimedStageChests.add(address.stage);
      chestCoins = address.stageChestCoins;
      chestBoosters = address.stageChestFreeBoosters;
      freeHints += chestBoosters;
    }

    coins += baseCoins + starDelta + geniusBonus + chestCoins;

    if (!isDaily && address.globalLevel >= currentGlobalLevel) {
      currentGlobalLevel = address.globalLevel + 1;
      syncRetryPoolForStage(currentStage);
    }

    final list = List<LocalRunRecord>.from(personalScores[scoreKey] ?? const []);
    list.add(
      LocalRunRecord(
        score: score,
        playerEffort: telemetry.playerEffort,
        parEffort: parEffort,
        elapsedSeconds: telemetry.elapsedSeconds,
        stars: clampedStars,
        isGenius: isGenius,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    list.sort((a, b) {
      final sCmp = b.score.compareTo(a.score);
      if (sCmp != 0) return sCmp;
      return a.elapsedSeconds.compareTo(b.elapsedSeconds);
    });
    personalScores[scoreKey] = list.take(5).toList();

    final style = StageBlueprint.runStyleSnapshot(
      telemetry: telemetry,
      parEffort: parEffort,
      bufferCapacity: bufferCapacity,
    );
    playStyleHistory.add(style);
    if (playStyleHistory.length > 15) {
      playStyleHistory.removeAt(0);
    }

    save();

    return WinSettlement(
      baseCoinsEarned: baseCoins,
      starBonusEarned: starDelta,
      geniusBonusEarned: geniusBonus,
      stageChestCoinsEarned: chestCoins,
      stageChestBoostersEarned: chestBoosters,
      previousBestStars: prevStars,
      newStars: clampedStars,
      isNewGenius: isNewGenius,
      isFirstClear: isFirstClear,
    );
  }

  /// Coalesces overlapping save requests onto a single serialized write loop so
  /// stale snapshots can never overwrite newer in-memory state, and every caller
  /// awaits the completion of the flushed write containing its latest mutations.
  Future<void> save() {
    final active = _activeSaveFuture;
    if (active != null) {
      _savePending = true;
      return active;
    }
    final completer = Completer<void>();
    _activeSaveFuture = completer.future;
    () async {
      try {
        do {
          _savePending = false;
          await _writeSnapshot();
        } while (_savePending);
      } finally {
        _activeSaveFuture = null;
        if (!completer.isCompleted) completer.complete();
      }
    }();
    return completer.future;
  }

  Future<void> _writeSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final results = <bool>[
        await prefs.setInt(_kSchemaVersion, currentSchemaVersion),
        await prefs.setInt(_kStageNumber, max(1, currentGlobalLevel)),
        await prefs.setInt(_kCoins, max(0, coins)),
        await prefs.setInt(_kEndlessBestWave, max(0, endlessBestWave)),
        await prefs.setInt(_kEndlessBestScore, max(0, endlessBestScore)),
        await prefs.setInt(_kEndlessBestStreak, max(0, endlessBestStreak)),
        await prefs.setString(_kEndlessCoinsDate, endlessCoinsDate),
        await prefs.setInt(_kEndlessCoinsWavesToday, max(0, endlessCoinsWavesToday)),
        await prefs.setBool(_kHaptics, hapticsEnabled),
        await prefs.setBool(_kSfx, sfxEnabled),
        await prefs.setBool(_kMusicEnabled, musicEnabled),
        await prefs.setDouble(_kMusicVolume, musicVolume.clamp(0.0, 1.0)),
        await prefs.setDouble(_kSfxVolume, sfxVolume.clamp(0.0, 1.0)),
        await prefs.setBool(_kReducedAnimations, reducedAnimations),
        await prefs.setBool(_kColorBlindSymbols, colorBlindSymbols),
        await prefs.setBool(_kShowLiveMovesHud, showLiveMovesHud),
        await prefs.setString(_kPlayerTier, playerTier.name),
        await prefs.setString(_kFreeRetryDate, freeRetryDate),
        await prefs.setString(_kSkipAdDate, skipAdDate),
        await prefs.setInt(_kSkipAdRemaining, max(0, skipAdTicketsRemaining)),
        await prefs.setString(_kFreeSpinsDate, freeSpinsDate),
        await prefs.setInt(_kFreeSpinsUsedToday, max(0, freeSpinsUsedToday)),
        await prefs.setBool(_kAgeGateDone, ageGateCompleted),
        await prefs.setBool(_kIsMinor, isMinorUser),
        await prefs.setBool(_kPersonalizedAds, personalizedAdsConsent),
        await prefs.setString(_kLastFullOpeningDate, lastFullOpeningDate),
        await prefs.setString(_kLastDailyCompletedDate, lastDailyCompletedDate),
        await prefs.setString(_kSelectedTheme, selectedThemeId),
        await prefs.setString(_kLanguageCode, languageCode),
        await prefs.setInt(_kFreeHints, max(0, freeHints)),
        await prefs.setInt(_kFreeUndos, max(0, freeUndos)),
        await prefs.setInt(_kRetryPoolStage, max(1, retryPoolStage)),
        await prefs.setInt(_kRetryPoolRemaining, max(0, retryPoolRemaining)),
        await prefs.setString(_kDailyHintDate, lastDailyHintDate),
        await prefs.setStringList(_kUnlockedThemes, unlockedThemes.toList()),
        await prefs.setString(
          _kBestStars,
          jsonEncode({
            for (final e in bestStars.entries)
              '${e.key}': e.value.clamp(1, 5),
          }),
        ),
        await prefs.setStringList(
          _kGeniusLevels,
          geniusLevels.map((e) => '$e').toList(),
        ),
        await prefs.setStringList(
          _kClaimedChests,
          claimedStageChests.map((e) => '$e').toList(),
        ),
        await prefs.setStringList(
          _kCompletedTrainings,
          completedTrainingStages.map((e) => '$e').toList(),
        ),
        await prefs.setStringList(
          _kClaimedVaults,
          claimedStageVaults.toList(),
        ),
        await prefs.setString(
          _kPersonalScores,
          jsonEncode({
            for (final e in personalScores.entries)
              e.key: e.value.map((r) => r.toJson()).toList(),
          }),
        ),
        await prefs.setString(
          _kPlayStyleHistory,
          jsonEncode(playStyleHistory.map((e) => e.toJson()).toList()),
        ),
        // Save Free Coins Hub state
        await prefs.setInt(_kCheckInStreak, max(0, checkInStreak)),
        await prefs.setString(_kLastCheckInDate, lastCheckInDate),
        await prefs.setString(_kCheckInDoubledDate, checkInDoubledDate),
        await prefs.setString(_kLastFreeSpinDate, lastFreeSpinDate),
        await prefs.setString(_kLastAdSpinDate, lastAdSpinDate),
        await prefs.setString(_kAdWatchDate, adWatchDate),
        await prefs.setInt(_kAdWatchCount, max(0, adWatchCount)),
        await prefs.setString(_kQuestDate, questDate),
        await prefs.setInt(_kDailyClears, max(0, dailyLevelsCleared)),
        await prefs.setInt(_kDailyMaxCombo, max(0, dailyMaxCombo)),
        await prefs.setBool(_kDailyFiveStar, dailyFiveStarEarned),
        await prefs.setStringList(
          _kDailyClaimedQuests,
          dailyClaimedQuests.toList(),
        ),
        await prefs.setString(_kGiftDate, giftDate),
        await prefs.setInt(_kGiftClaimsToday, max(0, giftClaimsToday)),
        await prefs.setInt(_kLastGiftMs, max(0, lastGiftMs)),
        await prefs.setInt(_kLastWeeklyShareMs, max(0, lastWeeklyShareMs)),
        await prefs.setInt(_kReferralCount, max(0, referralCount)),
        await prefs.setStringList(_kStarterDone, starterDone.toList()),
        await prefs.setStringList(_kStarterClaimed, starterClaimed.toList()),
      ];
      if (results.any((ok) => !ok)) {
        final err = StateError('SharedPreferences returned false during save');
        saveFailureCount++;
        onSaveError?.call(err);
      }
    } catch (e) {
      saveFailureCount++;
      onSaveError?.call(e);
    }
  }

  /// Mandatory Google Play & GDPR/DPDP full local reset when user deletes account & data.
  Future<void> wipeAllData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    schemaVersion = currentSchemaVersion;
    currentGlobalLevel = 1;
    coins = EconomyConfig.initialCoins;
    endlessBestWave = 0;
    endlessBestScore = 0;
    endlessBestStreak = 0;
    endlessCoinsDate = '';
    endlessCoinsWavesToday = 0;
    bestStars = {};
    geniusLevels = {};
    claimedStageChests = {};
    claimedStageVaults = {};
    completedTrainingStages = {};
    retryPoolStage = 1;
    retryPoolRemaining = freeDailyRetryAllowance;
    personalScores = {};
    unlockedThemes = {
      'arcade_cobalt',
      'midnight_slate',
      'daylight_linen',
      'high_contrast',
    };
    selectedThemeId = 'arcade_cobalt';
    languageCode = 'system';
    hapticsEnabled = true;
    sfxEnabled = true;
    musicEnabled = true;
    musicVolume = 0.42;
    sfxVolume = 1.0;
    reducedAnimations = false;
    colorBlindSymbols = true;
    showLiveMovesHud = true;
    playerTier = PlayerTier.free;
    freeRetryDate = '';
    skipAdDate = '';
    skipAdTicketsRemaining = 0;
    freeSpinsDate = '';
    freeSpinsUsedToday = 0;
    freeHints = 1;
    freeUndos = 1;
    lastDailyHintDate = '';
    lastDailyCompletedDate = '';
    playStyleHistory = [];
    checkInStreak = 0;
    lastCheckInDate = '';
    checkInDoubledDate = '';
    lastFreeSpinDate = '';
    lastAdSpinDate = '';
    adWatchDate = '';
    adWatchCount = 0;
    questDate = '';
    dailyLevelsCleared = 0;
    dailyMaxCombo = 0;
    dailyFiveStarEarned = false;
    dailyClaimedQuests = {};
    giftDate = '';
    giftClaimsToday = 0;
    lastGiftMs = 0;
    lastWeeklyShareMs = 0;
    referralCount = 0;
    starterDone = {};
    starterClaimed = {};
    ageGateCompleted = false;
    isMinorUser = false;
    personalizedAdsConsent = false;
    lastFullOpeningDate = '';
    await save();
  }

  String _utcDateKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
