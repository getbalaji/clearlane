import 'dart:math';

enum ClearLaneMechanic {
  stone,
  mystery,
  ice,
  keyLock,
  long2,
  portal,
  bomb,
  dualGate,
}

enum LevelRole {
  onboarding,
  flow,
  relief,
  sprint,
  hard,
  boss,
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
  // In-level tactical consumables
  static const int undoCost = 45;
  static const int hintCost = 60;
  static const int timeFreeze15sCost = 90;
  static const int extraSlotCost = 100;
  static const int hammerCost = 120;

  // Pre-level "Pilot's Prep" consumables (per attempt)
  static const int prepExtraTime15sCost = 60;
  static const int prepCrackIceCost = 75;
  static const int prepSlotShieldCost = 90;

  // Streak protection & Daily retry
  static const int streakShieldCost = 150;
  static const int dailyRetryCost = 50;
  static const int chestDoubleKeyCost = 120; // Or 1 Rewarded Ad

  // Escalating fail revive cost (1st revive also offers 1 Rewarded Ad)
  static int reviveCostForAttempt(int reviveIndexZeroBased) {
    return switch (reviveIndexZeroBased) {
      0 => 100,
      1 => 200,
      _ => 350,
    };
  }

  // Tiered permanent upgrade costs (multi-week coin sinks)
  static const List<int> upgradeTierCosts = [500, 1200, 2500, 5000, 10000];
}

class StageBlueprint {
  /// Returns the Stage/Level metadata, curated mechanic combination,
  /// selective timer settings, and reward economy for any global level >= 1.
  static StageAddress forGlobalLevel(int globalLevel, {int arrowCount = 24}) {
    final safeLevel = max(1, globalLevel);
    final stage = (safeLevel - 1) ~/ 10 + 1;
    final levelInStage = (safeLevel - 1) % 10 + 1;

    final role = _roleFor(stage, levelInStage);
    final mechanics = _mechanicsForStage(stage, levelInStage);

    // Selective timer policy: Sprint (L5 of Stage 2+) and Boss (L10 of Stage 4+
    // only when no move-countdown Bomb or heavy Mystery dominates).
    final hasBomb = mechanics.contains(ClearLaneMechanic.bomb);
    final hasMystery = mechanics.contains(ClearLaneMechanic.mystery);
    final isTimed = (role == LevelRole.sprint && stage >= 2) ||
        (role == LevelRole.boss && stage >= 4 && !hasBomb && !hasMystery);

    final timerSeconds = isTimed
        ? _computeTimerSeconds(
            arrowCount: arrowCount,
            mechanics: mechanics,
            role: role,
          )
        : null;

    final coinReward = _baseCoins(stage, role);
    final isChest = levelInStage == 10;
    final chestCoins = isChest ? _stageChestCoins(stage) : 0;
    final chestBoosters = !isChest
        ? 0
        : (stage % 10 == 0 ? 2 : (stage % 5 == 0 ? 1 : 0));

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
    // Keep L1 of Stage 2+ gently introducing the new feature; L4/L6 stay lighter.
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
            : const [ClearLaneMechanic.keyLock, ClearLaneMechanic.ice];
      case 6:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.long2]
            : const [ClearLaneMechanic.long2, ClearLaneMechanic.stone];
      case 7:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.portal]
            : const [ClearLaneMechanic.portal, ClearLaneMechanic.long2];
      case 8:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.bomb]
            : const [ClearLaneMechanic.bomb, ClearLaneMechanic.ice];
      case 9:
        return levelInStage <= 2
            ? const [ClearLaneMechanic.dualGate]
            : const [ClearLaneMechanic.dualGate, ClearLaneMechanic.portal];
      default:
        return _rotateInfiniteCombo(stage);
    }
  }

  /// Generates all valid pairs and triples (excluding unfair combos) and
  /// deterministically rotates them across Stage 10+.
  static List<ClearLaneMechanic> _rotateInfiniteCombo(int stage) {
    final validCombos = _allValidCombos();
    final idx = (stage - 10) % validCombos.length;
    return validCombos[idx];
  }

  static List<List<ClearLaneMechanic>> _allValidCombos() {
    const all = ClearLaneMechanic.values;
    final out = <List<ClearLaneMechanic>>[];

    bool isBanned(Set<ClearLaneMechanic> s) {
      if (s.contains(ClearLaneMechanic.mystery) &&
          s.contains(ClearLaneMechanic.bomb)) {
        return true;
      }
      if (s.contains(ClearLaneMechanic.long2) &&
          s.contains(ClearLaneMechanic.dualGate)) {
        return true;
      }
      if (s.contains(ClearLaneMechanic.bomb) &&
          s.contains(ClearLaneMechanic.ice) &&
          s.contains(ClearLaneMechanic.keyLock)) {
        return true;
      }
      return false;
    }

    // Pairs: C(8,2) - 2 banned = 26 valid pairs
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        final pair = {all[i], all[j]};
        if (!isBanned(pair)) out.add([all[i], all[j]]);
      }
    }

    // Triples: C(8,3) - 13 banned = 43 valid triples
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        for (var k = j + 1; k < all.length; k++) {
          final triple = {all[i], all[j], all[k]};
          if (!isBanned(triple)) out.add([all[i], all[j], all[k]]);
        }
      }
    }

    return out; // 69 unique mechanic themes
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
      LevelRole.onboarding => 20,
      LevelRole.flow => 20 + min(15, inc * 2),
      LevelRole.relief => 15 + min(10, inc),
      LevelRole.sprint => 40 + min(25, inc * 3),
      LevelRole.hard => 50 + min(30, inc * 4),
      LevelRole.boss => 75 + min(45, inc * 5),
    };
  }

  static int _stageChestCoins(int stage) {
    if (stage % 10 == 0) return 350;
    if (stage % 5 == 0) return 200;
    return min(450, 120 + (stage - 1) * 10);
  }
}
