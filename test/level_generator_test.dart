import 'package:flutter_test/flutter_test.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/services/ad_policy.dart';

void main() {
  test('1,000 consecutive generated stages are 100% solvable', () {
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
    }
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
