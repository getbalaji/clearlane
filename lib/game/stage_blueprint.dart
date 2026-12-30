import 'dart:math';
import 'models.dart';

enum ClearLaneMechanic {
  stone,
  mystery,
  ice,
  keyLock,
  long2,
  portal,
  bomb,
  dualGate,
  linkedPair,
  turntable,
  tunnel,
  glacierIce,
}

enum LevelRole {
  onboarding,
  flow,
  relief,
  sprint,
  hard,
  boss,
}

enum SkillHighlightType {
  spatialPlanning,
  workingMemory,
  calmControl,
  rapidFocus,
  clutchRecovery,
  steadyFlow,
}

enum StageVaultTier {
  bronze(requiredStars: 25, bonusCoins: 25, bonusHints: 0, bonusUndos: 0, bonusRetries: 0),
  silver(requiredStars: 38, bonusCoins: 50, bonusHints: 1, bonusUndos: 0, bonusRetries: 0),
  gold(requiredStars: 48, bonusCoins: 90, bonusHints: 0, bonusUndos: 1, bonusRetries: 0);

  final int requiredStars;
  final int bonusCoins;
  final int bonusHints;
  final int bonusUndos;
  final int bonusRetries;

  const StageVaultTier({
    required this.requiredStars,
    required this.bonusCoins,
    required this.bonusHints,
    required this.bonusUndos,
    required this.bonusRetries,
  });
}

class BenchmarkTier {
  final String key;
  final int score;
  final int effort;
  final int timeSeconds;
  final int stars;

  const BenchmarkTier({
    required this.key,
    required this.score,
    required this.effort,
    required this.timeSeconds,
    required this.stars,
  });
}

class StageAddress {
  final int globalLevel;
  final int stage;
  final int levelInStage;
  final LevelRole role;
  final List<ClearLaneMechanic> activeMechanics;
  final bool isTimed;
  final int? recommendedTimeSeconds;
  final int baseCoinReward;
  final bool triggersStageChest;
  final int stageChestCoins;
  final int stageChestFreeBoosters;

  const StageAddress({
    required this.globalLevel,
    required this.stage,
    required this.levelInStage,
    required this.role,
    required this.activeMechanics,
    required this.isTimed,
    required this.recommendedTimeSeconds,
    required this.baseCoinReward,
    required this.triggersStageChest,
    required this.stageChestCoins,
    required this.stageChestFreeBoosters,
  });

  String get hudLabel => 'Stage $stage • $levelInStage/10';
}

class EconomyConfig {
  static const int undoCost = 45;
  static const int hintCost = 60;
  /// Reserved for Phase 3 Time Attack booster (not yet surfaced in UI).
  static const int timeFreeze15sCost = 90;
  static const int extraSlotCost = 100;
  /// Reserved for Phase 3 precision-remove booster (not yet surfaced in UI).
  static const int hammerCost = 120;

  static const int retrySingleCoinCost = 50;
  static const int retryPack3CoinCost = 90;
  static const int retryAdGrantCount = 2;

  static const int geniusBonusCoins = 10;
  static const int dailyChallengeBaseCoins = 40;
  static const int endlessDailyCoinWaveCap = 5;
  static const int maxAutoGrantedHints = 2;
  static const int timeoutExtraSeconds = 30;
  static const int timeoutContinueCoinCost = 90;
  static const int initialCoins = 75;

  /// Shared free retries per 10-level Stage (unused retries expire each Stage).
  /// Stages 1–4 (L1–40): 5 free retries per Stage.
  /// Stage 5+ (L41–50 onwards): 3 free retries per Stage (+1 at 500★ prestige).
  static int freeRetriesForStage(int stage, {required int lifetimeStars}) {
    if (stage <= 4) return 5;
    return lifetimeStars >= 500 ? 4 : 3;
  }

  static int totalStarBonus(LevelRole role, int stars) {
    final s = stars.clamp(1, 5).toInt();
    if (role == LevelRole.boss) {
      return const [0, 0, 5, 12, 20, 30][s];
    }
    if (role == LevelRole.hard || role == LevelRole.sprint) {
      return const [0, 0, 4, 8, 14, 22][s];
    }
    return const [0, 0, 2, 5, 9, 14][s];
  }

  static int starBonusDelta({
    required LevelRole role,
    required int previousBestStars,
    required int newStars,
  }) {
    if (newStars <= previousBestStars) return 0;
    final prev = previousBestStars <= 0
        ? 0
        : totalStarBonus(role, previousBestStars);
    final next = totalStarBonus(role, newStars);
    return max(0, next - prev);
  }
}

class StageBlueprint {
  static StageAddress forGlobalLevel(
    int globalLevel, {
    int arrowCount = 24,
    int lifetimeStars = 0,
  }) {
    final safeLevel = max(1, globalLevel);
    final stage = (safeLevel - 1) ~/ 10 + 1;
    final levelInStage = (safeLevel - 1) % 10 + 1;

    final role = _roleFor(stage, levelInStage);
    final mechanics = _mechanicsForStage(stage, levelInStage);

    final hasBomb = mechanics.contains(ClearLaneMechanic.bomb);
    final hasMystery = mechanics.contains(ClearLaneMechanic.mystery);
    final isTimed = (role == LevelRole.sprint && stage >= 2) ||
        (role == LevelRole.boss && stage >= 4 && !hasBomb && !hasMystery);

    final sprintCushion = (role == LevelRole.sprint && lifetimeStars >= 150) ? 10 : 0;
    final timerSeconds = isTimed
        ? _computeTimerSeconds(
              arrowCount: arrowCount,
              mechanics: mechanics,
              role: role,
            ) +
            sprintCushion
        : null;

    final coinReward = _baseCoins(stage, role);
    final isChest = levelInStage == 10;
    final chestCoins = isChest ? _stageChestCoins(stage) : 0;
    final chestBoosters = !isChest ? 0 : (stage % 5 == 0 ? 1 : 0);

    return StageAddress(
      globalLevel: safeLevel,
      stage: stage,
      levelInStage: levelInStage,
      role: role,
      activeMechanics: mechanics,
      isTimed: isTimed,
      recommendedTimeSeconds: timerSeconds,
      baseCoinReward: coinReward,
      triggersStageChest: isChest,
      stageChestCoins: chestCoins,
      stageChestFreeBoosters: chestBoosters,
    );
  }

  static int calculateFiveStars({
    required LevelRole role,
    required int playerEffort,
    required int parEffort,
    int? timeLimitSeconds,
    int? timeRemainingSeconds,
  }) {
    final delta = playerEffort - parEffort;
    final isHardOrBoss = role == LevelRole.hard || role == LevelRole.boss;

    int moveStars;
    if (delta <= 0) {
      moveStars = 5;
    } else if (delta <= (isHardOrBoss ? 3 : 2)) {
      moveStars = 4;
    } else if (delta <= (isHardOrBoss ? 5 : 4)) {
      moveStars = 3;
    } else if (delta <= (isHardOrBoss ? 8 : 7)) {
      moveStars = 2;
    } else {
      moveStars = 1;
    }

    if (role == LevelRole.sprint &&
        timeLimitSeconds != null &&
        timeLimitSeconds > 0 &&
        timeRemainingSeconds != null) {
      final ratio = timeRemainingSeconds / timeLimitSeconds;
      if (moveStars == 5 && ratio < 0.20) {
        moveStars = ratio >= 0.10 ? 4 : 3;
      } else if (moveStars == 4 && ratio < 0.10) {
        moveStars = 3;
      }
    }

    return moveStars;
  }

  static int calculateCompositeScore({
    required int arrowCount,
    required int parEffort,
    required int playerEffort,
    required int elapsedSeconds,
    required int maxCombo,
    required int stars,
  }) {
    final base = arrowCount * 50;
    final diff = playerEffort - parEffort;
    final effBonus = max(0, 600 - diff * 60) + (diff < 0 ? 250 : 0);
    final targetTime = arrowCount * 2.5;
    final int speedBonus;
    if (elapsedSeconds <= targetTime) {
      speedBonus = 150 + ((targetTime - elapsedSeconds) * 8).round();
    } else {
      speedBonus = max(0, 150 - ((elapsedSeconds - targetTime) * 2).round());
    }
    final comboBonus = min(500, maxCombo * 25);
    final starBonus = stars * 100;
    return base + effBonus + speedBonus + comboBonus + starBonus;
  }

  static List<BenchmarkTier> targetBenchmarks({
    required int arrowCount,
    required int parEffort,
    LevelRole role = LevelRole.flow,
  }) {
    final targetTime = max(12, (arrowCount * 2.5).round());
    final geniusTime = max(10, (targetTime * 0.72).round());
    final parTime = max(12, (targetTime * 0.88).round());
    final sharpTime = max(15, (targetTime * 1.05).round());
    final flowTime = max(20, (targetTime * 1.30).round());

    final sharpStars = calculateFiveStars(
      role: role,
      playerEffort: parEffort + 2,
      parEffort: parEffort,
    );
    final flowStars = calculateFiveStars(
      role: role,
      playerEffort: parEffort + 4,
      parEffort: parEffort,
    );

    return [
      BenchmarkTier(
        key: 'genius',
        effort: max(arrowCount, parEffort - 1),
        timeSeconds: geniusTime,
        stars: 5,
        score: calculateCompositeScore(
          arrowCount: arrowCount,
          parEffort: parEffort,
          playerEffort: max(arrowCount, parEffort - 1),
          elapsedSeconds: geniusTime,
          maxCombo: min(12, arrowCount ~/ 2),
          stars: 5,
        ),
      ),
      BenchmarkTier(
        key: 'par',
        effort: parEffort,
        timeSeconds: parTime,
        stars: 5,
        score: calculateCompositeScore(
          arrowCount: arrowCount,
          parEffort: parEffort,
          playerEffort: parEffort,
          elapsedSeconds: parTime,
          maxCombo: min(8, arrowCount ~/ 3),
          stars: 5,
        ),
      ),
      BenchmarkTier(
        key: 'sharp',
        effort: parEffort + 2,
        timeSeconds: sharpTime,
        stars: sharpStars,
        score: calculateCompositeScore(
          arrowCount: arrowCount,
          parEffort: parEffort,
          playerEffort: parEffort + 2,
          elapsedSeconds: sharpTime,
          maxCombo: 5,
          stars: sharpStars,
        ),
      ),
      BenchmarkTier(
        key: 'flow',
        effort: parEffort + 4,
        timeSeconds: flowTime,
        stars: flowStars,
        score: calculateCompositeScore(
          arrowCount: arrowCount,
          parEffort: parEffort,
          playerEffort: parEffort + 4,
          elapsedSeconds: flowTime,
          maxCombo: 3,
          stars: flowStars,
        ),
      ),
    ];
  }

  static SkillHighlightType evaluateSkillHighlight({
    required LevelRole role,
    required RunTelemetry telemetry,
    required int parEffort,
    required int bufferCapacity,
  }) {
    final delta = telemetry.playerEffort - parEffort;
    final sprintFast = role == LevelRole.sprint &&
        telemetry.timeLimitSeconds != null &&
        telemetry.timeRemainingSeconds != null &&
        telemetry.timeRemainingSeconds! >= (telemetry.timeLimitSeconds! * 0.20);

    if (delta <= 0 && telemetry.undosUsed == 0) {
      return SkillHighlightType.spatialPlanning;
    }
    if (sprintFast || (telemetry.maxCombo >= 10 && telemetry.blockedTaps == 0)) {
      return SkillHighlightType.rapidFocus;
    }
    if (telemetry.peakBufferCount >= bufferCapacity - 1) {
      return SkillHighlightType.clutchRecovery;
    }
    if (telemetry.maxDrainChain >= 2) {
      return SkillHighlightType.workingMemory;
    }
    if (telemetry.blockedTaps == 0 && telemetry.undosUsed == 0) {
      return SkillHighlightType.calmControl;
    }
    return SkillHighlightType.steadyFlow;
  }

  static PlayStyleMetrics runStyleSnapshot({
    required RunTelemetry telemetry,
    required int parEffort,
    required int bufferCapacity,
  }) {
    final diff = max(0, telemetry.playerEffort - parEffort);
    final planning = (100 - diff * 10).clamp(25, 100).toInt();
    final precision =
        (100 - telemetry.blockedTaps * 14 - telemetry.undosUsed * 12)
            .clamp(25, 100)
            .toInt();
    final memory = (55 +
            telemetry.maxDrainChain * 15 -
            (telemetry.bufferParks > parEffort ? 10 : 0))
        .clamp(30, 100)
        .toInt();
    final targetT = max(12.0, telemetry.arrowCount * 2.5);
    final ratio = targetT / max(8.0, telemetry.elapsedSeconds.toDouble());
    final speed = (ratio * 78).round().clamp(25, 100).toInt();
    final focus = (60 +
            min(25, telemetry.maxCombo * 3) +
            (telemetry.peakBufferCount >= bufferCapacity - 1 ? 15 : 0) -
            telemetry.blockedTaps * 5)
        .clamp(30, 100)
        .toInt();

    return PlayStyleMetrics(
      planning: planning,
      precision: precision,
      memory: memory,
      speed: speed,
      focus: focus,
    );
  }

  static LevelRole _roleFor(int stage, int levelInStage) {
    if (stage == 1 && levelInStage <= 3) return LevelRole.onboarding;
    if (levelInStage == 4 || levelInStage == 6) return LevelRole.relief;
    if (levelInStage == 5) {
      return stage == 1 ? LevelRole.flow : LevelRole.sprint;
    }
    if (levelInStage == 9) return LevelRole.hard;
    if (levelInStage == 10) return LevelRole.boss;
    return LevelRole.flow;
  }

  static List<ClearLaneMechanic> _mechanicsForStage(int stage, int levelInStage) {
    switch (stage) {
      case 1:
        return const [];
      case 2:
        return const [ClearLaneMechanic.stone];
      case 3:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.mystery]
            : const [ClearLaneMechanic.mystery, ClearLaneMechanic.stone];
      case 4:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.ice]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.ice, ClearLaneMechanic.stone]
                : const [ClearLaneMechanic.ice, ClearLaneMechanic.mystery]);
      case 5:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.keyLock]
            : const [ClearLaneMechanic.keyLock, ClearLaneMechanic.stone];
      case 6:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.long2]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.long2, ClearLaneMechanic.ice]
                : const [ClearLaneMechanic.long2, ClearLaneMechanic.stone]);
      case 7:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.portal]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.portal, ClearLaneMechanic.mystery]
                : const [ClearLaneMechanic.portal, ClearLaneMechanic.stone]);
      case 8:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.bomb]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.bomb, ClearLaneMechanic.keyLock]
                : const [ClearLaneMechanic.bomb, ClearLaneMechanic.ice]);
      case 9:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.dualGate]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.dualGate, ClearLaneMechanic.long2]
                : const [ClearLaneMechanic.dualGate, ClearLaneMechanic.portal]);
      case 10:
        return const [
          ClearLaneMechanic.keyLock,
          ClearLaneMechanic.long2,
          ClearLaneMechanic.stone,
        ];
      case 11:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.linkedPair]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.linkedPair, ClearLaneMechanic.stone]
                : const [
                    ClearLaneMechanic.linkedPair,
                    ClearLaneMechanic.dualGate,
                  ]);
      case 12:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.turntable]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.turntable, ClearLaneMechanic.stone]
                : const [
                    ClearLaneMechanic.turntable,
                    ClearLaneMechanic.linkedPair,
                  ]);
      case 13:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.tunnel]
            : (levelInStage.isOdd
                ? const [ClearLaneMechanic.tunnel, ClearLaneMechanic.stone]
                : const [
                    ClearLaneMechanic.tunnel,
                    ClearLaneMechanic.linkedPair,
                  ]);
      case 14:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.glacierIce]
            : (levelInStage.isOdd
                ? const [
                    ClearLaneMechanic.glacierIce,
                    ClearLaneMechanic.tunnel,
                  ]
                : const [
                    ClearLaneMechanic.glacierIce,
                    ClearLaneMechanic.turntable,
                  ]);
      default:
        return switch ((stage - 15) % 5) {
          0 => const [
              ClearLaneMechanic.tunnel,
              ClearLaneMechanic.long2,
              ClearLaneMechanic.stone,
            ],
          1 => const [
              ClearLaneMechanic.glacierIce,
              ClearLaneMechanic.mystery,
              ClearLaneMechanic.dualGate,
            ],
          2 => const [
              ClearLaneMechanic.tunnel,
              ClearLaneMechanic.bomb,
              ClearLaneMechanic.linkedPair,
            ],
          3 => const [
              ClearLaneMechanic.glacierIce,
              ClearLaneMechanic.keyLock,
              ClearLaneMechanic.portal,
            ],
          _ => const [
              ClearLaneMechanic.tunnel,
              ClearLaneMechanic.glacierIce,
              ClearLaneMechanic.turntable,
              ClearLaneMechanic.dualGate,
            ],
        };
    }
  }

  static int _computeTimerSeconds({
    required int arrowCount,
    required List<ClearLaneMechanic> mechanics,
    required LevelRole role,
  }) {
    final mechanicBonus = mechanics.length * 10;
    final difficultyPad = role == LevelRole.boss ? 22 : 12;
    return (25 + (arrowCount * 2.4) + mechanicBonus + difficultyPad).round();
  }

  static int _baseCoins(int stage, LevelRole role) {
    final inc = stage - 1;
    return switch (role) {
      LevelRole.onboarding => 10,
      LevelRole.flow => 10 + min(8, inc),
      LevelRole.relief => 8 + min(5, inc ~/ 2),
      LevelRole.sprint => 18 + min(12, inc),
      LevelRole.hard => 22 + min(15, inc * 2),
      LevelRole.boss => 32 + min(20, inc * 2),
    };
  }

  static int _stageChestCoins(int stage) {
    final base = min(220, 60 + (stage - 1) * 10);
    final milestone = stage % 10 == 0 ? 80 : (stage % 5 == 0 ? 40 : 0);
    return base + milestone;
  }
}
