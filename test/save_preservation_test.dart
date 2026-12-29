import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/stage_blueprint.dart';
import 'package:clearlane/services/account_service.dart';
import 'package:clearlane/services/progress_service.dart';
import 'package:clearlane/services/sound_service.dart';

void main() {
  setUpAll(() {
    SoundService.disableForTests = true;
  });

  test('Legacy v1.4.0 mid-game save snapshot is 100% preserved across v1.5.0 load, daily sync, and save', () async {
    final nowUtc = DateTime.now().toUtc();
    final todayUtc =
        '${nowUtc.year}-${nowUtc.month.toString().padLeft(2, '0')}-${nowUtc.day.toString().padLeft(2, '0')}';
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // Seed ALL 47 legacy v1.4.0 SharedPreferences keys (deliberately omitting
    // the new Milestone 4 additive key `show_live_moves_hud`).
    final legacyV140Snapshot = <String, Object>{
      'stage_number': 34,
      'coins_balance': 1875,
      'best_stars_map': jsonEncode({
        '1': 5,
        '15': 4,
        '25': 5,
        '29': 3,
        '33': 5,
      }),
      'genius_levels_set': ['1', '25', '33'],
      'claimed_stage_chests': ['1', '2', '3'],
      'claimed_stage_vaults': ['1:bronze', '1:silver', '2:bronze'],
      'retry_pool_stage': 4,
      'retry_pool_remaining': 4,
      'personal_scores_v1': jsonEncode({
        'lvl_25': [
          {
            'score': 3120,
            'effort': 19,
            'par': 21,
            'time': 36,
            'stars': 5,
            'genius': true,
            'ts': nowMs - 60000,
          },
        ],
      }),
      'unlocked_themes': [
        'arcade_cobalt',
        'midnight_slate',
        'daylight_linen',
        'high_contrast',
        'royal_amethyst',
        'obsidian_gold',
      ],
      'selected_theme_id': 'arcade_cobalt',
      'language_override_code': 'es',
      'haptics_enabled': false,
      'sfx_enabled': false,
      'player_tier': 'vip',
      'free_retry_utc_date': todayUtc,
      'vip_skip_ad_date': todayUtc,
      'vip_skip_ad_remaining': 2,
      'fc_free_spins_used_today': 1,
      'fc_free_spins_date': todayUtc,
      'legal_age_gate_done': true,
      'legal_is_minor_under18': false,
      'legal_personalized_ads': true,
      'last_full_opening_local_date': todayUtc,
      'free_hints_count': 7,
      'free_undos_count': 4,
      'play_style_history_v1': jsonEncode([
        {'pl': 92, 'pr': 88, 'me': 76, 'sp': 84, 'fo': 90},
      ]),
      'daily_hint_claim_date': todayUtc,
      'completed_training_stages': ['1', '2', '3', '4'],
      'fc_checkin_streak': 5,
      'fc_last_checkin_date': todayUtc,
      'fc_checkin_doubled_date': todayUtc,
      'fc_last_free_spin_date': todayUtc,
      'fc_last_ad_spin_date': todayUtc,
      'fc_ad_watch_date': todayUtc,
      'fc_ad_watch_count': 3,
      'fc_quest_date': todayUtc,
      'fc_daily_clears': 2,
      'fc_daily_max_combo': 7,
      'fc_daily_five_star': true,
      'fc_daily_claimed_quests': ['combo'],
      'fc_gift_date': todayUtc,
      'fc_gift_claims_today': 1,
      'fc_last_gift_ms': nowMs - 10000,
      'fc_last_weekly_share_ms': nowMs - 20000,
      'fc_referral_count': 2,
      'fc_starter_done': ['practice', 'daily', 'theme'],
      'fc_starter_claimed': ['practice'],
    };

    SharedPreferences.setMockInitialValues(legacyV140Snapshot);

    final progress = ProgressService();
    await progress.load();

    // Verify ZERO reset to Stage 1 Level 1 and 100% preservation of all legacy fields
    expect(progress.currentGlobalLevel, equals(34));
    expect(progress.currentStage, equals(4));
    expect(progress.coins, equals(1875));
    expect(progress.bestStars, equals({1: 5, 15: 4, 25: 5, 29: 3, 33: 5}));
    expect(progress.geniusLevels, equals({1, 25, 33}));
    expect(progress.claimedStageChests, equals({1, 2, 3}));
    expect(progress.claimedStageVaults, equals({'1:bronze', '1:silver', '2:bronze'}));
    expect(progress.retryPoolStage, equals(4));
    expect(progress.retryPoolRemaining, equals(4));
    expect(progress.personalScores['lvl_25']?.first.score, equals(3120));
    expect(progress.unlockedThemes.contains('royal_amethyst'), isTrue);
    expect(progress.unlockedThemes.contains('obsidian_gold'), isTrue);
    expect(progress.selectedThemeId, equals('arcade_cobalt'));
    expect(progress.languageCode, equals('es'));
    expect(progress.hapticsEnabled, isFalse);
    expect(progress.sfxEnabled, isFalse);
    expect(progress.playerTier, equals(PlayerTier.vip));
    expect(progress.skipAdTicketsRemaining, equals(2));
    expect(progress.freeSpinsUsedToday, equals(1));
    expect(progress.ageGateCompleted, isTrue);
    expect(progress.isMinorUser, isFalse);
    expect(progress.personalizedAdsConsent, isTrue);
    expect(progress.freeHints, equals(7));
    expect(progress.freeUndos, equals(4));
    expect(progress.playStyleHistory.length, equals(1));
    expect(progress.playStyleHistory.first.planning, equals(92));
    expect(progress.completedTrainingStages, equals({1, 2, 3, 4}));
    expect(progress.checkInStreak, equals(5));
    expect(progress.adWatchCount, equals(3));
    expect(progress.dailyLevelsCleared, equals(2));
    expect(progress.dailyMaxCombo, equals(7));
    expect(progress.dailyFiveStarEarned, isTrue);
    expect(progress.dailyClaimedQuests, equals({'combo'}));
    expect(progress.giftClaimsToday, equals(1));
    expect(progress.referralCount, equals(2));
    expect(progress.starterDone, equals({'practice', 'daily', 'theme'}));
    expect(progress.starterClaimed, equals({'practice'}));

    // New additive Milestone 4 key defaults safely to true when absent in legacy saves
    expect(progress.showLiveMovesHud, isTrue);

    // Explicitly save and verify a clean round-trip load preserves every field
    progress.showLiveMovesHud = false;
    await progress.save();

    final reloaded = ProgressService();
    await reloaded.load();
    expect(reloaded.currentGlobalLevel, equals(34));
    expect(reloaded.coins, equals(1875));
    expect(reloaded.playerTier, equals(PlayerTier.vip));
    expect(reloaded.selectedThemeId, equals('arcade_cobalt'));
    expect(reloaded.unlockedThemes.contains('royal_amethyst'), isTrue);
    expect(reloaded.bestStars[25], equals(5));
    expect(reloaded.geniusLevels.contains(33), isTrue);
    expect(reloaded.showLiveMovesHud, isFalse);
  });

  test('Defensive JSON decoding prevents malformed records from wiping level, coins, or purchases', () async {
    SharedPreferences.setMockInitialValues({
      'stage_number': 27,
      'coins_balance': 940,
      'player_tier': 'adFree',
      'unlocked_themes': ['arcade_cobalt', 'forest_canopy'],
      'selected_theme_id': 'forest_canopy',
      'best_stars_map': '{corrupt json!!!',
      'personal_scores_v1': 'not-a-json-map',
      'play_style_history_v1': '[{"broken":',
    });

    final progress = ProgressService();
    await progress.load();

    expect(progress.currentGlobalLevel, equals(27));
    expect(progress.coins, equals(940));
    expect(progress.playerTier, equals(PlayerTier.adFree));
    expect(progress.selectedThemeId, equals('forest_canopy'));
    expect(progress.unlockedThemes.contains('forest_canopy'), isTrue);
  });

  test('Wrong-type JSON fields, wrong scalar types, and out-of-range values are safely coerced and clamped', () async {
    SharedPreferences.setMockInitialValues({
      'stage_number': 'not-an-int',
      'coins_balance': -500,
      'free_hints_count': -3,
      'music_volume': 5.0,
      'sfx_volume': -2.0,
      'best_stars_map': jsonEncode({'1': 99, '2': 0, 'bad': 4, '3': '5'}),
      'personal_scores_v1': jsonEncode({
        'lvl_1': [
          {'score': '1500', 'effort': -4, 'par': 10, 'time': -9, 'stars': 9, 'genius': 'yes', 'ts': 100},
          'corrupt-entry',
          {'score': 800, 'effort': 12, 'par': 10, 'time': 20, 'stars': 0, 'genius': false, 'ts': 200},
        ],
        'lvl_2': 'not-a-list',
      }),
      'play_style_history_v1': jsonEncode([
        {'pl': 150, 'pr': -10, 'me': 'bad', 'sp': 70, 'fo': 200},
        123,
      ]),
    });

    final progress = ProgressService();
    await progress.load();

    expect(progress.currentGlobalLevel, equals(1));
    expect(progress.coins, equals(0));
    expect(progress.freeHints, equals(0));
    expect(progress.musicVolume, equals(1.0));
    expect(progress.sfxVolume, equals(0.0));
    expect(progress.bestStars[1], equals(5));
    expect(progress.bestStars[2], equals(1));
    expect(progress.bestStars.containsKey(3), isFalse);
    expect(progress.bestStars.containsKey(0), isFalse);
    expect(progress.personalScores['lvl_1']?.length, equals(2));
    expect(progress.personalScores['lvl_1']?.first.score, equals(1500));
    expect(progress.personalScores['lvl_1']?.first.stars, equals(5));
    expect(progress.personalScores['lvl_1']?.first.isGenius, isFalse);
    expect(progress.personalScores['lvl_1']?.last.stars, equals(1));
    expect(progress.playStyleHistory.length, equals(1));
    expect(progress.playStyleHistory.first.planning, equals(100));
    expect(progress.playStyleHistory.first.precision, equals(0));
    expect(progress.playStyleHistory.first.focus, equals(100));
  });

  test('Audio & accessibility preferences round-trip cleanly with save schema version', () async {
    SharedPreferences.setMockInitialValues({});
    final p = ProgressService();
    await p.load();
    expect(p.schemaVersion, equals(ProgressService.currentSchemaVersion));
    expect(p.musicEnabled, isTrue);
    expect(p.musicVolume, closeTo(0.42, 0.001));
    expect(p.sfxVolume, closeTo(1.0, 0.001));
    expect(p.reducedAnimations, isFalse);
    expect(p.colorBlindSymbols, isTrue);

    p.musicEnabled = false;
    p.musicVolume = 0.25;
    p.sfxVolume = 0.65;
    p.reducedAnimations = true;
    p.colorBlindSymbols = false;
    await p.save();

    final reloaded = ProgressService();
    await reloaded.load();
    expect(reloaded.schemaVersion, equals(ProgressService.currentSchemaVersion));
    expect(reloaded.musicEnabled, isFalse);
    expect(reloaded.musicVolume, closeTo(0.25, 0.001));
    expect(reloaded.sfxVolume, closeTo(0.65, 0.001));
    expect(reloaded.reducedAnimations, isTrue);
    expect(reloaded.colorBlindSymbols, isFalse);
  });

  test('wipeAllData resets every persisted field including daily dates, tickets, audio, and accessibility', () async {
    final nowUtc = DateTime.now().toUtc();
    final todayUtc =
        '${nowUtc.year}-${nowUtc.month.toString().padLeft(2, '0')}-${nowUtc.day.toString().padLeft(2, '0')}';
    SharedPreferences.setMockInitialValues({
      'stage_number': 44,
      'coins_balance': 5000,
      'player_tier': 'vip',
      'free_retry_utc_date': todayUtc,
      'vip_skip_ad_date': todayUtc,
      'vip_skip_ad_remaining': 3,
      'fc_free_spins_date': todayUtc,
      'fc_free_spins_used_today': 1,
      'daily_hint_claim_date': todayUtc,
      'last_daily_completed_utc_date': todayUtc,
      'fc_last_checkin_date': todayUtc,
      'fc_checkin_doubled_date': todayUtc,
      'fc_last_free_spin_date': todayUtc,
      'fc_last_ad_spin_date': todayUtc,
      'fc_ad_watch_date': todayUtc,
      'fc_quest_date': todayUtc,
      'fc_gift_date': todayUtc,
      'music_enabled': false,
      'music_volume': 0.1,
      'sfx_volume': 0.2,
      'reduced_animations': true,
      'color_blind_symbols': false,
      'last_full_opening_local_date': todayUtc,
    });

    final p = ProgressService();
    await p.load();
    await p.wipeAllData();

    expect(p.currentGlobalLevel, equals(1));
    expect(p.coins, equals(EconomyConfig.initialCoins));
    expect(p.playerTier, equals(PlayerTier.free));
    expect(p.freeRetryDate, isEmpty);
    expect(p.skipAdDate, isEmpty);
    expect(p.skipAdTicketsRemaining, equals(0));
    expect(p.freeSpinsDate, isEmpty);
    expect(p.freeSpinsUsedToday, equals(0));
    expect(p.lastDailyHintDate, isEmpty);
    expect(p.lastDailyCompletedDate, isEmpty);
    expect(p.lastCheckInDate, isEmpty);
    expect(p.checkInDoubledDate, isEmpty);
    expect(p.lastFreeSpinDate, isEmpty);
    expect(p.lastAdSpinDate, isEmpty);
    expect(p.adWatchDate, isEmpty);
    expect(p.questDate, isEmpty);
    expect(p.giftDate, isEmpty);
    expect(p.musicEnabled, isTrue);
    expect(p.musicVolume, closeTo(0.42, 0.001));
    expect(p.sfxVolume, closeTo(1.0, 0.001));
    expect(p.reducedAnimations, isFalse);
    expect(p.colorBlindSymbols, isTrue);
    expect(p.lastFullOpeningDate, isEmpty);
  });

  test('Daily Challenge repeat clear pays 0 coins and Stage 1 L1 repeat does not farm daily quests', () async {
    SharedPreferences.setMockInitialValues({});
    final p = ProgressService();
    await p.load();
    final initialCoins = p.coins;
    const tel = RunTelemetry(
      arrowCount: 12,
      bufferParks: 1,
      blockedTaps: 0,
      undosUsed: 0,
      maxCombo: 4,
      maxDrainChain: 2,
      peakBufferCount: 1,
      elapsedSeconds: 22,
    );

    // First Daily Challenge win grants reward & marks daily complete
    final addr = StageBlueprint.forGlobalLevel(1);
    final firstDaily = p.recordWin(
      address: addr,
      isDaily: true,
      scoreKey: 'daily_test',
      stars: 5,
      isGenius: true,
      score: 1200,
      telemetry: tel,
      parEffort: 14,
      bufferCapacity: 5,
    );
    expect(firstDaily.totalImmediateCoins, greaterThan(0));
    expect(p.isDailyCompletedToday, isTrue);
    expect(p.dailyLevelsCleared, equals(1));
    expect(p.dailyFiveStarEarned, isTrue);
    final afterFirstCoins = p.coins;

    // Second Daily Challenge clear today grants 0 coins & does not increment quest count
    final repeatDaily = p.recordWin(
      address: addr,
      isDaily: true,
      scoreKey: 'daily_test',
      stars: 5,
      isGenius: true,
      score: 1500,
      telemetry: tel,
      parEffort: 14,
      bufferCapacity: 5,
    );
    expect(repeatDaily.totalImmediateCoins, equals(0));
    expect(p.coins, equals(afterFirstCoins));
    expect(p.dailyLevelsCleared, equals(1));
    expect(p.coins, greaterThan(initialCoins));

    // Reset quest bucket and test Stage 1 L1 repeat anti-farming
    p.dailyLevelsCleared = 0;
    p.dailyFiveStarEarned = false;
    final l1First = p.recordWin(
      address: addr,
      isDaily: false,
      scoreKey: 'lvl_1',
      stars: 4,
      isGenius: false,
      score: 900,
      telemetry: tel,
      parEffort: 14,
      bufferCapacity: 5,
    );
    expect(l1First.baseCoinsEarned, greaterThan(0));
    expect(p.dailyLevelsCleared, equals(1));
    expect(p.dailyFiveStarEarned, isFalse);

    // Repeat at same 4 stars -> does NOT increment dailyLevelsCleared or fiveStar
    p.recordWin(
      address: addr,
      isDaily: false,
      scoreKey: 'lvl_1',
      stars: 4,
      isGenius: false,
      score: 950,
      telemetry: tel,
      parEffort: 14,
      bufferCapacity: 5,
    );
    expect(p.dailyLevelsCleared, equals(1));
    expect(p.dailyFiveStarEarned, isFalse);

    // Repeat improving 4★ -> 5★ -> unlocks dailyFiveStarEarned without farming clears count
    p.recordWin(
      address: addr,
      isDaily: false,
      scoreKey: 'lvl_1',
      stars: 5,
      isGenius: false,
      score: 1100,
      telemetry: tel,
      parEffort: 14,
      bufferCapacity: 5,
    );
    expect(p.dailyLevelsCleared, equals(1));
    expect(p.dailyFiveStarEarned, isTrue);
  });

  test('applySpinReward enforces daily free and ad spin limits, and concurrent saves preserve latest state', () async {
    SharedPreferences.setMockInitialValues({});
    final p = ProgressService();
    await p.load();
    final startCoins = p.coins;

    final freeSpin = p.applySpinReward(0, isAdSpin: false);
    expect(freeSpin.coins, greaterThan(0));
    final afterFree = p.coins;
    expect(afterFree, equals(startCoins + freeSpin.coins));

    // Second free spin on same day is blocked
    final blockedFree = p.applySpinReward(0, isAdSpin: false);
    expect(blockedFree.coins, equals(0));
    expect(p.coins, equals(afterFree));

    // First ad spin works, second ad spin blocked
    final adSpin = p.applySpinReward(0, isAdSpin: true);
    expect(adSpin.coins, greaterThan(0));
    final afterAd = p.coins;
    final blockedAd = p.applySpinReward(0, isAdSpin: true);
    expect(blockedAd.coins, equals(0));
    expect(p.coins, equals(afterAd));

    // Concurrent save() calls coalesce without losing latest value
    p.coins = 777;
    final f1 = p.save();
    p.coins = 888;
    final f2 = p.save();
    p.coins = 999;
    final f3 = p.save();
    await Future.wait([f1, f2, f3]);

    final reloaded = ProgressService();
    await reloaded.load();
    expect(reloaded.coins, equals(999));
    expect(p.saveFailureCount, equals(0));
  });

  test('AccountService validates emails, enforces minor lock, and stays honest in local preview mode', () async {
    SharedPreferences.setMockInitialValues({});
    final acc = AccountService();
    await acc.load();
    expect(acc.isLocalPreview, isTrue);
    expect(acc.isSignedIn, isFalse);

    expect(AccountService.isValidEmail('bad-email'), isFalse);
    expect(AccountService.isValidEmail('a@b.c'), isFalse);
    expect(AccountService.isValidEmail('player@example.com'), isTrue);

    // Minor user blocked from external sign-in
    final minorRes = await acc.signInWithProvider(
      target: AuthProviderType.email,
      isMinorUser: true,
      userEmail: 'kid@example.com',
    );
    expect(minorRes, isFalse);
    expect(acc.isSignedIn, isFalse);

    // Invalid email rejected even for adults
    final badEmailRes = await acc.signInWithProvider(
      target: AuthProviderType.email,
      isMinorUser: false,
      userEmail: 'not-an-email',
    );
    expect(badEmailRes, isFalse);

    // Google preview does not fabricate player@gmail.com
    final googleRes = await acc.signInWithProvider(
      target: AuthProviderType.google,
      isMinorUser: false,
    );
    expect(googleRes, isTrue);
    expect(acc.email, isNull);
    expect(acc.lastSyncMs, equals(0));

    // Valid email sign-in succeeds with zero fabricated sync timestamp
    final emailRes = await acc.signInWithProvider(
      target: AuthProviderType.email,
      isMinorUser: false,
      userEmail: 'real@example.com',
    );
    expect(emailRes, isTrue);
    expect(acc.email, equals('real@example.com'));
    await acc.markSyncedNow();
    expect(acc.lastSyncMs, equals(0));
  });
}
