import 'package:flutter_test/flutter_test.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/services/ad_policy.dart';

void main() {
  test('1,000 consecutive generated stages (including Stone, Mystery ? & Ice) are 100% solvable', () {
    var stoneStages = 0;
    var mysteryStages = 0;
    var iceStages = 0;

    for (var stage = 1; stage <= 1000; stage++) {
      final level = LevelGenerator.generateStage(stage);
      final totalGateCapacity = level.gates.fold<int>(
        0,
        (sum, gate) => sum + gate.requiredCount,
      );
      expect(
        level.arrows.length,
        equals(totalGateCapacity),
        reason: 'Stage $stage arrow count must match gate capacity',
      );
      expect(
        LevelSolver.isSolvable(level),
        isTrue,
        reason: 'Stage $stage (seed ${level.seed}) must be mathematically solvable',
      );

      // Verify Milestone 4 stage progression rules
      if (stage <= 10) {
        expect(level.stones, isEmpty, reason: 'Stage 1 onboarding should have no stones');
        expect(level.arrows.any((a) => a.isMystery), isFalse);
        expect(level.arrows.any((a) => a.isFrozen), isFalse);
      }
      if (stage >= 11 && stage <= 20) {
        expect(level.stones.isNotEmpty, isTrue, reason: 'Stage 2 L$stage must include Stone Blockers');
      }
      if (stage >= 21 && stage <= 30) {
        expect(level.arrows.any((a) => a.isHiddenMystery), isTrue,
            reason: 'Stage 3 L$stage must include Mystery ? Arrows');
      }
      if (stage >= 31 && stage <= 40) {
        expect(level.arrows.any((a) => a.isFrozen), isTrue,
            reason: 'Stage 4 L$stage must include Ice 2-Tap Arrows');
      }

      if (level.stones.isNotEmpty) stoneStages++;
      if (level.arrows.any((a) => a.isHiddenMystery)) mysteryStages++;
      if (level.arrows.any((a) => a.isFrozen)) iceStages++;

      // Ensure no arrow shares a cell with any Stone Blocker
      final stoneCoords = {for (final s in level.stones) '${s.row}:${s.col}'};
      for (final a in level.arrows) {
        expect(stoneCoords.contains('${a.row}:${a.col}'), isFalse,
            reason: 'Stage $stage arrow overlaps a Stone Blocker');
      }
    }

    expect(stoneStages, greaterThan(500));
    expect(mysteryStages, greaterThan(500));
    expect(iceStages, greaterThan(500));
  });

  test('30 consecutive Global Daily Challenge seeds are 100% solvable', () {
    final start = DateTime.utc(2026, 12, 20);
    for (var day = 0; day < 30; day++) {
      final date = start.add(Duration(days: day));
      final level = LevelGenerator.generateDaily(date);
      final totalGateCapacity = level.gates.fold<int>(
        0,
        (sum, gate) => sum + gate.requiredCount,
      );
      expect(
        level.arrows.length,
        equals(totalGateCapacity),
        reason: 'Daily ${level.dailyLabel} arrow count must match gate capacity',
      );
      expect(
        LevelSolver.isSolvable(level),
        isTrue,
        reason: 'Daily ${level.dailyLabel} must be solvable',
      );
    }
  });

  test('AdPolicy blocks forced interstitials on Levels 1-5 and enforces cooldown', () {
    final policy = AdPolicy();
    final t0 = DateTime.utc(2026, 12, 20, 10, 0, 0);

    // Levels 1-5 must NEVER show forced interstitials
    for (var lvl = 1; lvl <= 5; lvl++) {
      expect(
        policy.canShowInterstitialBetweenLevels(
          completedLevel: lvl,
          isAdFreeOrVip: false,
          now: t0,
        ),
        isFalse,
      );
    }

    // Level 6 allows interstitial
    expect(
      policy.canShowInterstitialBetweenLevels(
        completedLevel: 6,
        isAdFreeOrVip: false,
        now: t0,
      ),
      isTrue,
    );
    policy.markInterstitialShown(t0);

    // Within 165s cooldown -> blocked
    expect(
      policy.canShowInterstitialBetweenLevels(
        completedLevel: 7,
        isAdFreeOrVip: false,
        now: t0.add(const Duration(seconds: 120)),
      ),
      isFalse,
    );

    // After 165s cooldown -> allowed again
    expect(
      policy.canShowInterstitialBetweenLevels(
        completedLevel: 8,
        isAdFreeOrVip: false,
        now: t0.add(const Duration(seconds: 170)),
      ),
      isTrue,
    );

    // VIP / Remove Forced Ads -> always blocked
    expect(
      policy.canShowInterstitialBetweenLevels(
        completedLevel: 20,
        isAdFreeOrVip: true,
        now: t0.add(const Duration(minutes: 10)),
      ),
      isFalse,
    );
  });
}
