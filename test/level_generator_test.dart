import 'package:flutter_test/flutter_test.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/game/stage_blueprint.dart';
import 'package:clearlane/game/training_levels.dart';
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

  test('LevelSolver.validateStructure passes cleanly across 1,000 generated stages', () {
    for (var stage = 1; stage <= 1000; stage++) {
      final level = LevelGenerator.generateStage(stage);
      final validation = LevelSolver.validateStructure(level);
      expect(
        validation.isValid,
        isTrue,
        reason: 'Stage $stage failed structural validation: ${validation.errors}',
      );
      final ids = level.arrows.map((a) => a.id).toSet();
      expect(ids.length, equals(level.arrows.length),
          reason: 'Stage $stage has duplicate arrow IDs');
    }
  });

  test('LevelSolver rejects unsolvable deadlocks and structurally invalid boards', () {
    // 1. Classic head-to-head deadlock pointing into each other
    final deadlock = ClearLaneLevel(
      seed: 1,
      stageNumber: 1,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 1, col: 0, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.left, arrowColor: ArrowColor.coral),
      ],
      gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2)],
    );
    expect(LevelSolver.checkSolvability(deadlock), equals(SolveStatus.unsolvable));

    // 2. Insufficient buffer capacity (must park 2 blockers before coral exits)
    final tightFail = ClearLaneLevel(
      seed: 2,
      stageNumber: 1,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 1,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 1, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 3, row: 1, col: 0, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
      ],
      gates: [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
      ],
    );
    expect(LevelSolver.checkSolvability(tightFail), equals(SolveStatus.unsolvable));

    // 3. Mismatched gate total & color
    final mismatch = ClearLaneLevel(
      seed: 3,
      stageNumber: 1,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
      ],
      gates: [ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1)],
    );
    expect(LevelSolver.validateStructure(mismatch).isValid, isFalse);
    expect(LevelSolver.checkSolvability(mismatch), equals(SolveStatus.unsolvable));

    // 4. Empty arrows with non-empty gate requirement
    final emptyArrows = ClearLaneLevel(
      seed: 4,
      stageNumber: 1,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [],
      gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
    );
    expect(LevelSolver.validateStructure(emptyArrows).isValid, isFalse);
    expect(LevelSolver.checkSolvability(emptyArrows), equals(SolveStatus.unsolvable));

    // 5. Duplicate arrow IDs & out-of-bounds cell
    final corruptCoords = ClearLaneLevel(
      seed: 5,
      stageNumber: 1,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
        ArrowTile(id: 1, row: 5, col: 5, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
      ],
      gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2)],
    );
    expect(LevelSolver.validateStructure(corruptCoords).isValid, isFalse);
  });

  test('LevelGenerator is deterministic for stage and daily seeds', () {
    for (final stage in [1, 4, 15, 25, 35, 50, 120]) {
      final a = LevelGenerator.generateStage(stage);
      final b = LevelGenerator.generateStage(stage);
      expect(a.seed, equals(b.seed));
      expect(a.rows, equals(b.rows));
      expect(a.cols, equals(b.cols));
      expect(a.arrows.map((e) => '${e.id}:${e.row},${e.col}:${e.direction.name}:${e.arrowColor.name}:${e.isMystery}:${e.iceHitsRemaining}').toList(),
          equals(b.arrows.map((e) => '${e.id}:${e.row},${e.col}:${e.direction.name}:${e.arrowColor.name}:${e.isMystery}:${e.iceHitsRemaining}').toList()));
      expect(a.stones.map((s) => '${s.row},${s.col}').toList(),
          equals(b.stones.map((s) => '${s.row},${s.col}').toList()));
    }
    final d = DateTime.utc(2026, 12, 29);
    final d1 = LevelGenerator.generateDaily(d);
    final d2 = LevelGenerator.generateDaily(d);
    expect(d1.seed, equals(d2.seed));
    expect(d1.arrows.length, equals(d2.arrows.length));
    expect(d1.stones.length, equals(d2.stones.length));
  });

  test('findSafeHint never suggests an immediate buffer-jamming loss move', () {
    // Buffer already holds 4/5 slots (bufferCapacity = 5):
    // - Arrow 1 (ocean) does NOT match active gate (coral) -> parks -> fills 5/5 -> JAM!
    // - Arrow 2 (coral) matches active gate -> exits directly without using buffer.
    final hint = LevelSolver.findSafeHint(
      remaining: const [
        ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 2, row: 0, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
      ],
      buffer: const [
        ArrowColor.emerald,
        ArrowColor.emerald,
        ArrowColor.amber,
        ArrowColor.amber,
      ],
      gates: [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.amber, requiredCount: 2),
      ],
      activeGateIndex: 0,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
    );
    expect(hint, isNotNull);
    expect(hint!.arrowId, equals(2));

    // Tight Dock (bufferCapacity = 4) with 3/4 occupied: parking non-matching arrow jams.
    final tightHint = LevelSolver.findSafeHint(
      remaining: const [
        ArrowTile(id: 10, row: 0, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.violet),
        ArrowTile(id: 11, row: 0, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
      ],
      buffer: const [ArrowColor.ocean, ArrowColor.ocean, ArrowColor.emerald],
      gates: [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.violet, requiredCount: 1),
      ],
      activeGateIndex: 0,
      rows: 3,
      cols: 3,
      bufferCapacity: 4,
    );
    expect(tightHint, isNotNull);
    expect(tightHint!.arrowId, equals(11));
  });

  test('Stage 1 L4 Relief is lighter than L3 and L5, and Stage 5+ Blueprint matches Generator mechanics', () {
    final s1l3 = LevelGenerator.generateStage(3);
    final s1l4 = LevelGenerator.generateStage(4);
    final s1l5 = LevelGenerator.generateStage(5);
    expect(s1l4.difficulty, equals(LevelDifficulty.relief));
    expect(s1l4.arrows.length, lessThan(s1l3.arrows.length));
    expect(s1l4.arrows.length, lessThan(s1l5.arrows.length));

    // Verify Stage 5..12 blueprint mechanics match actual generated boards (no phantom mechanics).
    for (var stage = 5; stage <= 12; stage++) {
      final globalLv = (stage - 1) * 10 + 5;
      final level = LevelGenerator.generateStage(globalLv);
      final bp = StageBlueprint.forGlobalLevel(globalLv, arrowCount: level.arrows.length);
      expect(bp.activeMechanics.contains(ClearLaneMechanic.stone),
          equals(level.stones.isNotEmpty),
          reason: 'Stage $stage stone parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.mystery),
          equals(level.arrows.any((a) => a.isMystery)),
          reason: 'Stage $stage mystery parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.ice),
          equals(level.arrows.any((a) => a.isFrozen)),
          reason: 'Stage $stage ice parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.bomb), isFalse);
      expect(bp.activeMechanics.contains(ClearLaneMechanic.keyLock), isFalse);
      expect(bp.activeMechanics.contains(ClearLaneMechanic.portal), isFalse);
      expect(bp.activeMechanics.contains(ClearLaneMechanic.long2), isFalse);
      expect(bp.activeMechanics.contains(ClearLaneMechanic.dualGate), isFalse);
    }
  });

  test('TrainingLevels include each stage mechanic and remain structurally valid', () {
    final s2 = TrainingLevels.forStage(2).level;
    final s3 = TrainingLevels.forStage(3).level;
    final s4 = TrainingLevels.forStage(4).level;
    expect(s2.stones.isNotEmpty, isTrue, reason: 'Stage 2 practice must show Stone blockers');
    expect(s3.arrows.any((a) => a.isMystery), isTrue, reason: 'Stage 3 practice must show Mystery ? arrows');
    expect(s4.arrows.any((a) => a.isFrozen), isTrue, reason: 'Stage 4 practice must show Ice arrows');
    for (var stage = 1; stage <= 12; stage++) {
      final tr = TrainingLevels.forStage(stage);
      expect(LevelSolver.validateStructure(tr.level).isValid, isTrue);
      expect(LevelSolver.isSolvable(tr.level), isTrue);
    }
  });

  test('Five-star rating golden regression lock (thresholds unchanged)', () {
    // Flow / Relief: <=0 -> 5★, 1..2 -> 4★, 3..4 -> 3★, 5..7 -> 2★, >=8 -> 1★
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.flow, playerEffort: 19, parEffort: 20), 5);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.flow, playerEffort: 20, parEffort: 20), 5);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.flow, playerEffort: 22, parEffort: 20), 4);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.flow, playerEffort: 24, parEffort: 20), 3);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.flow, playerEffort: 27, parEffort: 20), 2);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.flow, playerEffort: 28, parEffort: 20), 1);

    // Hard / Boss: <=0 -> 5★, 1..3 -> 4★, 4..5 -> 3★, 6..8 -> 2★, >=9 -> 1★
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.boss, playerEffort: 23, parEffort: 20), 4);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.hard, playerEffort: 25, parEffort: 20), 3);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.boss, playerEffort: 28, parEffort: 20), 2);
    expect(StageBlueprint.calculateFiveStars(role: LevelRole.boss, playerEffort: 29, parEffort: 20), 1);

    // Sprint timer cap: <20% remaining drops 5★ -> 4★, <10% drops 5★/4★ -> 3★
    expect(
      StageBlueprint.calculateFiveStars(
        role: LevelRole.sprint,
        playerEffort: 20,
        parEffort: 20,
        timeLimitSeconds: 100,
        timeRemainingSeconds: 20,
      ),
      5,
    );
    expect(
      StageBlueprint.calculateFiveStars(
        role: LevelRole.sprint,
        playerEffort: 20,
        parEffort: 20,
        timeLimitSeconds: 100,
        timeRemainingSeconds: 15,
      ),
      4,
    );
    expect(
      StageBlueprint.calculateFiveStars(
        role: LevelRole.sprint,
        playerEffort: 20,
        parEffort: 20,
        timeLimitSeconds: 100,
        timeRemainingSeconds: 5,
      ),
      3,
    );
  });
}
