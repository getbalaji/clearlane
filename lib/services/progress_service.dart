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

  // Option A ("Sweet Spot") 7-day check-in: 280 coins/week (avg 40/day) + 2 Hints + 1 Undo
  static const List<CheckInReward> sevenDayRewards = [
    CheckInReward(day: 1, coins: 15),
    CheckInReward(day: 2, coins: 20),
    CheckInReward(day: 3, coins: 25),
    CheckInReward(day: 4, coins: 30, hints: 1),
    CheckInReward(day: 5, coins: 40),
    CheckInReward(day: 6, coins: 50),
    CheckInReward(day: 7, coins: 100, hints: 1, undos: 1),
  ];

  // Fair 8-outcome pool for Lucky Arrow Lanes (12.5% each; pure-coin EV = 18.125/day free!)
  static const List<SpinReward> spinWheelSlices = [
    SpinReward(label: '+10', coins: 10),
    SpinReward(label: '+25', coins: 25),
    SpinReward(label: '1 Hint', hints: 1),
    SpinReward(label: '+15', coins: 15),
    SpinReward(label: '+60', coins: 60),
    SpinReward(label: '1 Undo', undos: 1),
    SpinReward(label: '+35', coins: 35),
    SpinReward(label: '+1 Retry', retries: 1),
  ];

  static const int dailyAdWatchCap = 5;
  static const int adWatchCoinReward = 60;
  static const int adWatchMilestoneBonus = 50;
  static const int giftBoxDailyCap = 3;
  static const int giftBoxCoinReward = 10;
  static const Duration giftBoxCooldown = Duration(hours: 4);
  static const int weeklyShareBonusCoins = 25;
  static const int freeDailyRetryAllowance = 5;
  static const int vipDailySkipAdTickets = 3;

  int currentGlobalLevel = 1;
  int coins = EconomyConfig.initialCoins;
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
  int freeHints = 1;
  int freeUndos = 1;
  List<PlayStyleMetrics> playStyleHistory = [];
  String lastDailyHintDate = '';
  Set<int> completedTrainingStages = {};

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
      retryPoolRemaining = min(retryPoolRemaining, freeDailyRetryAllowance);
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
      retryPoolRemaining = max(retryPoolRemaining, freeDailyRetryAllowance);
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
      lastAdSpinDate = today;
    } else {
      lastFreeSpinDate = today;
      freeSpinsUsedToday++;
    }
    final baseReward = spinWheelSlices[sliceIndex % spinWheelSlices.length];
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
      'levels' => 15,
      'combo' => 20,
      'five_star' => 25,
      'all_bonus' => 40,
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
      'practice' => 20,
      'daily' => 40,
      'theme' => 15,
      _ => 0,
    };
    if (reward <= 0) return 0;
    starterClaimed.add(id);
    coins += reward;
    save();
    return reward;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    currentGlobalLevel = max(1, prefs.getInt(_kStageNumber) ?? 1);
    coins = prefs.getInt(_kCoins) ?? EconomyConfig.initialCoins;
    hapticsEnabled = prefs.getBool(_kHaptics) ?? true;
    sfxEnabled = prefs.getBool(_kSfx) ?? true;
    showLiveMovesHud = prefs.getBool(_kShowLiveMovesHud) ?? true;
    final rawTier = prefs.getString(_kPlayerTier) ?? 'free';
    playerTier = PlayerTier.values.firstWhere(
      (e) => e.name == rawTier,
      orElse: () => PlayerTier.free,
    );
    freeRetryDate = prefs.getString(_kFreeRetryDate) ?? '';
    skipAdDate = prefs.getString(_kSkipAdDate) ?? '';
    skipAdTicketsRemaining = prefs.getInt(_kSkipAdRemaining) ??
        (isVip ? vipDailySkipAdTickets : 0);
    freeSpinsDate = prefs.getString(_kFreeSpinsDate) ?? '';
    freeSpinsUsedToday = prefs.getInt(_kFreeSpinsUsedToday) ?? 0;
    ageGateCompleted = prefs.getBool(_kAgeGateDone) ?? false;
    isMinorUser = prefs.getBool(_kIsMinor) ?? false;
    personalizedAdsConsent =
        isMinorUser ? false : (prefs.getBool(_kPersonalizedAds) ?? false);
    lastFullOpeningDate = prefs.getString(_kLastFullOpeningDate) ?? '';
    languageCode = prefs.getString(_kLanguageCode) ?? 'system';
    freeHints = prefs.getInt(_kFreeHints) ?? 1;
    freeUndos = prefs.getInt(_kFreeUndos) ?? 1;
    lastDailyHintDate = prefs.getString(_kDailyHintDate) ?? '';

    final savedTheme = prefs.getString(_kSelectedTheme);
    if (savedTheme != null && savedTheme != 'midnight_slate') {
      selectedThemeId = savedTheme;
    } else if (savedTheme == null) {
      final legacyDark = prefs.getBool('dark_mode');
      selectedThemeId = legacyDark == false ? 'daylight_linen' : 'arcade_cobalt';
    } else {
      selectedThemeId = savedTheme;
    }

    final savedUnlocked = prefs.getStringList(_kUnlockedThemes);
    unlockedThemes = {
      ...?savedUnlocked,
      'arcade_cobalt',
      'midnight_slate',
      'daylight_linen',
      'high_contrast',
    };

    final rawStars = prefs.getString(_kBestStars);
    if (rawStars != null) {
      try {
        final decoded = jsonDecode(rawStars);
        if (decoded is Map<String, dynamic>) {
          final parsed = <int, int>{};
          for (final e in decoded.entries) {
            final k = int.tryParse(e.key);
            final v = e.value;
            if (k != null && v is num) {
              parsed[k] = v.toInt();
            }
          }
          bestStars = parsed;
        }
      } catch (_) {
        // Keep other persisted save fields intact if bestStars JSON is malformed.
      }
    }

    final rawGenius = prefs.getStringList(_kGeniusLevels);
    if (rawGenius != null) {
      geniusLevels = rawGenius.map(int.tryParse).whereType<int>().toSet();
    }

    final rawChests = prefs.getStringList(_kClaimedChests);
    if (rawChests != null) {
      claimedStageChests = rawChests.map(int.tryParse).whereType<int>().toSet();
    }

    final rawTrainings = prefs.getStringList(_kCompletedTrainings);
    if (rawTrainings != null) {
      completedTrainingStages =
          rawTrainings.map(int.tryParse).whereType<int>().toSet();
    }

    final rawVaults = prefs.getStringList(_kClaimedVaults);
    if (rawVaults != null) {
      claimedStageVaults = rawVaults.toSet();
    }

    final rawScores = prefs.getString(_kPersonalScores);
    if (rawScores != null) {
      try {
        final decoded = jsonDecode(rawScores);
        if (decoded is Map<String, dynamic>) {
          final parsed = <String, List<LocalRunRecord>>{};
          for (final e in decoded.entries) {
            if (e.value is List<dynamic>) {
              final list = <LocalRunRecord>[];
              for (final item in (e.value as List<dynamic>)) {
                if (item is Map<String, dynamic>) {
                  list.add(LocalRunRecord.fromJson(item));
                }
              }
              parsed[e.key] = list;
            }
          }
          personalScores = parsed;
        }
      } catch (_) {
        // Keep other persisted save fields intact if personalScores JSON is malformed.
      }
    }

    final rawStyle = prefs.getString(_kPlayStyleHistory);
    if (rawStyle != null) {
      try {
        final decoded = jsonDecode(rawStyle);
        if (decoded is List<dynamic>) {
          playStyleHistory = [
            for (final e in decoded)
              if (e is Map<String, dynamic>) PlayStyleMetrics.fromJson(e),
          ];
        }
      } catch (_) {
        // Keep other persisted save fields intact if playStyleHistory JSON is malformed.
      }
    }

    // Free Coins Hub fields
    checkInStreak = prefs.getInt(_kCheckInStreak) ?? 0;
    lastCheckInDate = prefs.getString(_kLastCheckInDate) ?? '';
    checkInDoubledDate = prefs.getString(_kCheckInDoubledDate) ?? '';
    lastFreeSpinDate = prefs.getString(_kLastFreeSpinDate) ?? '';
    lastAdSpinDate = prefs.getString(_kLastAdSpinDate) ?? '';
    adWatchDate = prefs.getString(_kAdWatchDate) ?? '';
    adWatchCount = prefs.getInt(_kAdWatchCount) ?? 0;
    questDate = prefs.getString(_kQuestDate) ?? '';
    dailyLevelsCleared = prefs.getInt(_kDailyClears) ?? 0;
    dailyMaxCombo = prefs.getInt(_kDailyMaxCombo) ?? 0;
    dailyFiveStarEarned = prefs.getBool(_kDailyFiveStar) ?? false;
    dailyClaimedQuests = (prefs.getStringList(_kDailyClaimedQuests) ?? const []).toSet();
    giftDate = prefs.getString(_kGiftDate) ?? '';
    giftClaimsToday = prefs.getInt(_kGiftClaimsToday) ?? 0;
    lastGiftMs = prefs.getInt(_kLastGiftMs) ?? 0;
    lastWeeklyShareMs = prefs.getInt(_kLastWeeklyShareMs) ?? 0;
    referralCount = prefs.getInt(_kReferralCount) ?? 0;
    starterDone = (prefs.getStringList(_kStarterDone) ?? const []).toSet();
    starterClaimed = (prefs.getStringList(_kStarterClaimed) ?? const []).toSet();
    _syncDailyBuckets();

    final savedStage = prefs.getInt(_kRetryPoolStage) ?? 0;
    final activeStage = currentStage;
    if (playerTier == PlayerTier.free) {
      retryPoolStage = max(activeStage, savedStage);
      final today = _utcDateKey(DateTime.now().toUtc());
      if (freeRetryDate == today && prefs.containsKey(_kRetryPoolRemaining)) {
        retryPoolRemaining = prefs.getInt(_kRetryPoolRemaining) ?? freeDailyRetryAllowance;
      } else {
        freeRetryDate = today;
        retryPoolRemaining = freeDailyRetryAllowance;
      }
    } else if (savedStage >= activeStage && savedStage > 0) {
      retryPoolStage = savedStage;
      retryPoolRemaining = prefs.getInt(_kRetryPoolRemaining) ??
          EconomyConfig.freeRetriesForStage(
            activeStage,
            lifetimeStars: lifetimeStars,
          );
    } else {
      retryPoolStage = activeStage;
      retryPoolRemaining = EconomyConfig.freeRetriesForStage(
            activeStage,
            lifetimeStars: lifetimeStars,
          ) +
          (playerTier == PlayerTier.adFree ? 1 : 0);
    }

    // 50★ Prestige Perk: +1 Free Daily Hint once per UTC day
    final today = _utcDateKey(DateTime.now().toUtc());
    if (lifetimeStars >= 50 && lastDailyHintDate != today) {
      freeHints++;
      lastDailyHintDate = today;
    }

    await save();
  }

  /// Advances the Stage retry pool ONLY when entering a genuinely NEW higher Stage.
  /// Unused retries EXPIRE on advancing to a new Stage (zero carryover).
  /// Visiting an earlier Stage (e.g., Stage 1 while frontier is Stage 3) NEVER
  /// resets or refills free retries!
  void syncRetryPoolForStage(int stage) {
    _syncDailyBuckets();
    if (stage > retryPoolStage) {
      retryPoolStage = stage;
      if (playerTier != PlayerTier.free) {
        retryPoolRemaining = EconomyConfig.freeRetriesForStage(
              stage,
              lifetimeStars: lifetimeStars,
            ) +
            (playerTier == PlayerTier.adFree ? 1 : 0);
      }
      if (lifetimeStars >= 300) {
        freeHints++;
      }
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
    if (stage == retryPoolStage && tier.bonusRetries > 0) {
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
    _syncDailyBuckets();
    final prevStars = isDaily ? 0 : (bestStars[address.globalLevel] ?? 0);
    final isFirstClear = isDaily ? true : prevStars == 0;

    final baseCoins = isFirstClear
        ? (isDaily ? 80 : address.baseCoinReward)
        : 0;
    final starDelta = isDaily
        ? EconomyConfig.totalStarBonus(LevelRole.hard, stars)
        : EconomyConfig.starBonusDelta(
            role: address.role,
            previousBestStars: prevStars,
            newStars: stars,
          );

    final isNewGenius = isGenius &&
        (isDaily || !geniusLevels.contains(address.globalLevel));
    final geniusBonus = isNewGenius ? EconomyConfig.geniusBonusCoins : 0;

    if (!isDaily) {
      if (stars > prevStars) {
        bestStars[address.globalLevel] = stars;
      }
      if (isGenius) {
        geniusLevels.add(address.globalLevel);
      }
    } else {
      starterDone.add('daily');
    }

    // Track daily mini-quests
    dailyLevelsCleared++;
    dailyMaxCombo = max(dailyMaxCombo, telemetry.maxCombo);
    if (stars >= 5) {
      dailyFiveStarEarned = true;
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
        stars: stars,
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
      newStars: stars,
      isNewGenius: isNewGenius,
      isFirstClear: isFirstClear,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kStageNumber, currentGlobalLevel);
    await prefs.setInt(_kCoins, coins);
    await prefs.setBool(_kHaptics, hapticsEnabled);
    await prefs.setBool(_kSfx, sfxEnabled);
    await prefs.setBool(_kShowLiveMovesHud, showLiveMovesHud);
    await prefs.setString(_kPlayerTier, playerTier.name);
    await prefs.setString(_kFreeRetryDate, freeRetryDate);
    await prefs.setString(_kSkipAdDate, skipAdDate);
    await prefs.setInt(_kSkipAdRemaining, skipAdTicketsRemaining);
    await prefs.setString(_kFreeSpinsDate, freeSpinsDate);
    await prefs.setInt(_kFreeSpinsUsedToday, freeSpinsUsedToday);
    await prefs.setBool(_kAgeGateDone, ageGateCompleted);
    await prefs.setBool(_kIsMinor, isMinorUser);
    await prefs.setBool(_kPersonalizedAds, personalizedAdsConsent);
    await prefs.setString(_kLastFullOpeningDate, lastFullOpeningDate);
    await prefs.setString(_kSelectedTheme, selectedThemeId);
    await prefs.setString(_kLanguageCode, languageCode);
    await prefs.setInt(_kFreeHints, freeHints);
    await prefs.setInt(_kFreeUndos, freeUndos);
    await prefs.setInt(_kRetryPoolStage, retryPoolStage);
    await prefs.setInt(_kRetryPoolRemaining, retryPoolRemaining);
    await prefs.setString(_kDailyHintDate, lastDailyHintDate);
    await prefs.setStringList(_kUnlockedThemes, unlockedThemes.toList());
    await prefs.setString(
      _kBestStars,
      jsonEncode({
        for (final e in bestStars.entries) '${e.key}': e.value,
      }),
    );
    await prefs.setStringList(
      _kGeniusLevels,
      geniusLevels.map((e) => '$e').toList(),
    );
    await prefs.setStringList(
      _kClaimedChests,
      claimedStageChests.map((e) => '$e').toList(),
    );
    await prefs.setStringList(
      _kCompletedTrainings,
      completedTrainingStages.map((e) => '$e').toList(),
    );
    await prefs.setStringList(
      _kClaimedVaults,
      claimedStageVaults.toList(),
    );
    await prefs.setString(
      _kPersonalScores,
      jsonEncode({
        for (final e in personalScores.entries)
          e.key: e.value.map((r) => r.toJson()).toList(),
      }),
    );
    await prefs.setString(
      _kPlayStyleHistory,
      jsonEncode(playStyleHistory.map((e) => e.toJson()).toList()),
    );

    // Save Free Coins Hub state
    await prefs.setInt(_kCheckInStreak, checkInStreak);
    await prefs.setString(_kLastCheckInDate, lastCheckInDate);
    await prefs.setString(_kCheckInDoubledDate, checkInDoubledDate);
    await prefs.setString(_kLastFreeSpinDate, lastFreeSpinDate);
    await prefs.setString(_kLastAdSpinDate, lastAdSpinDate);
    await prefs.setString(_kAdWatchDate, adWatchDate);
    await prefs.setInt(_kAdWatchCount, adWatchCount);
    await prefs.setString(_kQuestDate, questDate);
    await prefs.setInt(_kDailyClears, dailyLevelsCleared);
    await prefs.setInt(_kDailyMaxCombo, dailyMaxCombo);
    await prefs.setBool(_kDailyFiveStar, dailyFiveStarEarned);
    await prefs.setStringList(_kDailyClaimedQuests, dailyClaimedQuests.toList());
    await prefs.setString(_kGiftDate, giftDate);
    await prefs.setInt(_kGiftClaimsToday, giftClaimsToday);
    await prefs.setInt(_kLastGiftMs, lastGiftMs);
    await prefs.setInt(_kLastWeeklyShareMs, lastWeeklyShareMs);
    await prefs.setInt(_kReferralCount, referralCount);
    await prefs.setStringList(_kStarterDone, starterDone.toList());
    await prefs.setStringList(_kStarterClaimed, starterClaimed.toList());
  }


  /// Mandatory Google Play & GDPR/DPDP full local reset when user deletes account & data.
  Future<void> wipeAllData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    currentGlobalLevel = 1;
    coins = EconomyConfig.initialCoins;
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
    showLiveMovesHud = true;
    playerTier = PlayerTier.free;
    freeHints = 1;
    freeUndos = 1;
    playStyleHistory = [];
    checkInStreak = 0;
    lastCheckInDate = '';
    checkInDoubledDate = '';
    lastFreeSpinDate = '';
    lastAdSpinDate = '';
    freeSpinsUsedToday = 0;
    adWatchCount = 0;
    dailyLevelsCleared = 0;
    dailyMaxCombo = 0;
    dailyFiveStarEarned = false;
    dailyClaimedQuests = {};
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
