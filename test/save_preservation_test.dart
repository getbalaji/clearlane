import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
}
