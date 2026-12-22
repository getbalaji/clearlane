import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme_catalog.dart';
import '../game/models.dart';
import '../game/stage_blueprint.dart';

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
  static const _kFreeHints = 'free_hints_count';
  static const _kFreeUndos = 'free_undos_count';
  static const _kPlayStyleHistory = 'play_style_history_v1';
  static const _kDailyHintDate = 'daily_hint_claim_date';
  static const _kCompletedTrainings = 'completed_training_stages';

  int currentGlobalLevel = 1;
  int coins = EconomyConfig.initialCoins;
  Map<int, int> bestStars = {};
  Set<int> geniusLevels = {};
  Set<int> claimedStageChests = {};
  Set<String> claimedStageVaults = {};
  int retryPoolStage = 1;
  int retryPoolRemaining = 5;
  Map<String, List<LocalRunRecord>> personalScores = {};
  Set<String> unlockedThemes = {
    'midnight_slate',
    'daylight_linen',
    'high_contrast',
  };
  String selectedThemeId = 'midnight_slate';
  String languageCode = 'system';
  bool hapticsEnabled = true;
  int freeHints = 1;
  int freeUndos = 1;
  List<PlayStyleMetrics> playStyleHistory = [];
  String lastDailyHintDate = '';
  Set<int> completedTrainingStages = {};

  int get lifetimeStars =>
      bestStars.values.fold<int>(0, (sum, s) => sum + s);

  int get geniusCount => geniusLevels.length;

  int get currentStage => (currentGlobalLevel - 1) ~/ 10 + 1;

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

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    currentGlobalLevel = max(1, prefs.getInt(_kStageNumber) ?? 1);
    coins = prefs.getInt(_kCoins) ?? EconomyConfig.initialCoins;
    hapticsEnabled = prefs.getBool(_kHaptics) ?? true;
    languageCode = prefs.getString(_kLanguageCode) ?? 'system';
    freeHints = prefs.getInt(_kFreeHints) ?? 1;
    freeUndos = prefs.getInt(_kFreeUndos) ?? 1;
    lastDailyHintDate = prefs.getString(_kDailyHintDate) ?? '';

    // Migrate old dark_mode preference if selectedThemeId not yet stored
    final savedTheme = prefs.getString(_kSelectedTheme);
    if (savedTheme != null) {
      selectedThemeId = savedTheme;
    } else {
      final legacyDark = prefs.getBool('dark_mode') ?? true;
      selectedThemeId = legacyDark ? 'midnight_slate' : 'daylight_linen';
    }

    final savedUnlocked = prefs.getStringList(_kUnlockedThemes);
    if (savedUnlocked != null && savedUnlocked.isNotEmpty) {
      unlockedThemes = {
        ...savedUnlocked,
        'midnight_slate',
        'daylight_linen',
        'high_contrast',
      };
    }

    final rawStars = prefs.getString(_kBestStars);
    if (rawStars != null) {
      final decoded = jsonDecode(rawStars) as Map<String, dynamic>;
      bestStars = {
        for (final e in decoded.entries)
          if (int.tryParse(e.key) != null)
            int.parse(e.key): (e.value as num).toInt(),
      };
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
      completedTrainingStages = rawTrainings.map(int.tryParse).whereType<int>().toSet();
    }

    final rawVaults = prefs.getStringList(_kClaimedVaults);
    if (rawVaults != null) {
      claimedStageVaults = rawVaults.toSet();
    }

    final rawScores = prefs.getString(_kPersonalScores);
    if (rawScores != null) {
      final decoded = jsonDecode(rawScores) as Map<String, dynamic>;
      personalScores = {
        for (final e in decoded.entries)
          e.key: (e.value as List<dynamic>)
              .map((item) => LocalRunRecord.fromJson(item as Map<String, dynamic>))
              .toList(),
      };
    }

    final rawStyle = prefs.getString(_kPlayStyleHistory);
    if (rawStyle != null) {
      final decoded = jsonDecode(rawStyle) as List<dynamic>;
      playStyleHistory = decoded
          .map((e) => PlayStyleMetrics.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    // Retry pool: reset strictly per Stage (unused retries expire with every Stage)
    final savedStage = prefs.getInt(_kRetryPoolStage);
    final activeStage = currentStage;
    if (savedStage == activeStage) {
      retryPoolStage = activeStage;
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
      );
    }

    // 50★ Prestige Perk: +1 Free Daily Hint once per UTC day
    final today = _utcDateKey(DateTime.now().toUtc());
    if (lifetimeStars >= 50 && lastDailyHintDate != today) {
      freeHints++;
      lastDailyHintDate = today;
    }

    await save();
  }

  /// Ensures the shared Stage retry pool matches [stage].
  /// Unused free retries EXPIRE immediately on Stage change — zero carryover.
  void syncRetryPoolForStage(int stage) {
    if (retryPoolStage != stage) {
      retryPoolStage = stage;
      retryPoolRemaining = EconomyConfig.freeRetriesForStage(
        stage,
        lifetimeStars: lifetimeStars,
      );
      // 300★ Prestige Perk: +1 Free Hint at each new Stage start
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
    return theme.unlockType == ThemeUnlockType.free ||
        unlockedThemes.contains(theme.id);
  }

  bool unlockAndSelectTheme(ClearLaneTheme theme) {
    if (isThemeUnlocked(theme)) {
      selectedThemeId = theme.id;
      save();
      return true;
    }
    if (theme.unlockType != ThemeUnlockType.coins) return false;
    final cost = theme.effectiveCost(lifetimeStars);
    if (coins < cost) return false;
    coins -= cost;
    unlockedThemes.add(theme.id);
    selectedThemeId = theme.id;
    save();
    return true;
  }

  bool hasSeenTrainingForStage(int stage) => completedTrainingStages.contains(stage);

  void markTrainingDoneForStage(int stage) {
    if (completedTrainingStages.add(stage)) {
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

    // Advance global level only if clearing the frontier level
    if (!isDaily && address.globalLevel >= currentGlobalLevel) {
      currentGlobalLevel = address.globalLevel + 1;
      syncRetryPoolForStage(currentStage);
    }

    // Record Personal Top-5 Local Leaderboard entry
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

    // Update rolling 15-run Play Style Profile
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
  }

  String _utcDateKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
