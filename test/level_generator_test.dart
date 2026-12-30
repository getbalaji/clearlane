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
    var keyLockStages = 0;
    var long2Stages = 0;
    var portalStages = 0;
    var bombStages = 0;
    var dualGateStages = 0;
    var linkedPairStages = 0;
    var turntableStages = 0;
    var tunnelStages = 0;
    var glacierIceStages = 0;

    for (var stage = 1; stage <= 1000; stage++) {
      final level = LevelGenerator.generateStage(stage);
      final totalGateCapacity = level.gates.fold<int>(
        0,
        (sum, gate) => sum + gate.requiredCount,
      );
      expect(
        level.totalArrowCount,
        equals(totalGateCapacity),
        reason: 'Stage $stage arrow count must match gate capacity',
      );
      expect(
        LevelSolver.isSolvable(level),
        isTrue,
        reason: 'Stage $stage (seed ${level.seed}) must be mathematically solvable',
      );

      // Verify Stage 1-4 onboarding progression rules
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
      if (level.arrows.any((a) => a.isKey) && level.arrows.any((a) => a.isLocked)) keyLockStages++;
      if (level.arrows.any((a) => a.length == 2)) long2Stages++;
      if (level.portals.isNotEmpty) portalStages++;
      if (level.arrows.any((a) => a.isBomb)) bombStages++;
      if (level.dualGateMode) dualGateStages++;
      if (level.arrows.any((a) => a.isLinked)) linkedPairStages++;
      if (level.arrows.any((a) => a.isTurntable)) turntableStages++;
      if (level.tunnels.isNotEmpty) tunnelStages++;
      if (level.arrows.any((a) => a.iceHitsRemaining >= 2)) glacierIceStages++;

      // Ensure no arrow head or 2-tile tail shares a cell with any Stone Blocker or Tunnel body
      final blockedCoords = {
        for (final s in level.stones) '${s.row}:${s.col}',
        for (final t in level.tunnels) '${t.row}:${t.col}',
      };
      for (final a in level.arrows) {
        for (final cell in a.occupiedCells) {
          expect(blockedCoords.contains('${cell.$1}:${cell.$2}'), isFalse,
              reason: 'Stage $stage arrow overlaps a Stone Blocker or Tunnel');
        }
      }
    }

    // With 12 mechanics rotating across 5 uncrowded Stage 15+ combo slots,
    // every mechanic appears in >15% of the 1,000-level campaign (and Batch B in >35%).
    expect(stoneStages, greaterThan(150));
    expect(mysteryStages, greaterThan(150));
    expect(iceStages, greaterThan(150));
    expect(keyLockStages, greaterThan(150));
    expect(long2Stages, greaterThan(150));
    expect(portalStages, greaterThan(150));
    expect(bombStages, greaterThan(150));
    expect(dualGateStages, greaterThan(150));
    expect(linkedPairStages, greaterThan(150));
    expect(turntableStages, greaterThan(150));
    expect(tunnelStages, greaterThan(350));
    expect(glacierIceStages, greaterThan(350));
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
        level.totalArrowCount,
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
      final all = level.allArrows;
      final ids = all.map((a) => a.id).toSet();
      expect(ids.length, equals(all.length),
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

    // Verify Stage 5..19 blueprint mechanics match actual generated boards across all 12 mechanics!
    for (var stage = 5; stage <= 19; stage++) {
      final globalLv = (stage - 1) * 10 + 5;
      final level = LevelGenerator.generateStage(globalLv);
      final bp = StageBlueprint.forGlobalLevel(globalLv, arrowCount: level.totalArrowCount);
      expect(bp.activeMechanics.contains(ClearLaneMechanic.stone),
          equals(level.stones.isNotEmpty),
          reason: 'Stage $stage stone parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.mystery),
          equals(level.arrows.any((a) => a.isMystery)),
          reason: 'Stage $stage mystery parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.ice),
          equals(level.arrows.any((a) => a.iceHitsRemaining == 1)),
          reason: 'Stage $stage ice parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.keyLock),
          equals(level.arrows.any((a) => a.isKey) && level.arrows.any((a) => a.isLocked)),
          reason: 'Stage $stage keyLock parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.long2),
          equals(level.arrows.any((a) => a.length == 2)),
          reason: 'Stage $stage long2 parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.portal),
          equals(level.portals.isNotEmpty),
          reason: 'Stage $stage portal parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.bomb),
          equals(level.arrows.any((a) => a.isBomb)),
          reason: 'Stage $stage bomb parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.dualGate),
          equals(level.dualGateMode),
          reason: 'Stage $stage dualGate parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.linkedPair),
          equals(level.arrows.any((a) => a.isLinked)),
          reason: 'Stage $stage linkedPair parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.turntable),
          equals(level.arrows.any((a) => a.isTurntable)),
          reason: 'Stage $stage turntable parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.tunnel),
          equals(level.tunnels.isNotEmpty),
          reason: 'Stage $stage tunnel parity mismatch');
      expect(bp.activeMechanics.contains(ClearLaneMechanic.glacierIce),
          equals(level.arrows.any((a) => a.iceHitsRemaining >= 2)),
          reason: 'Stage $stage glacierIce parity mismatch');
    }
  });

  test('TrainingLevels include each stage mechanic and remain structurally valid', () {
    final s2 = TrainingLevels.forStage(2).level;
    final s3 = TrainingLevels.forStage(3).level;
    final s4 = TrainingLevels.forStage(4).level;
    final s13 = TrainingLevels.forStage(13).level;
    final s14 = TrainingLevels.forStage(14).level;
    expect(s2.stones.isNotEmpty, isTrue, reason: 'Stage 2 practice must show Stone blockers');
    expect(s3.arrows.any((a) => a.isMystery), isTrue, reason: 'Stage 3 practice must show Mystery ? arrows');
    expect(s4.arrows.any((a) => a.isFrozen), isTrue, reason: 'Stage 4 practice must show Ice arrows');
    expect(s13.tunnels.isNotEmpty, isTrue, reason: 'Stage 13 practice must show Dispenser Tunnels');
    expect(s14.arrows.any((a) => a.iceHitsRemaining >= 2), isTrue, reason: 'Stage 14 practice must show Glacier Ice arrows');
    for (var stage = 1; stage <= 14; stage++) {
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

  test('All 5 Phase 2 mechanics generate, validate, and stay solvable across Stages 5-12', () {
    final s5 = LevelGenerator.generateStage(41);
    expect(s5.arrows.any((a) => a.isKey), isTrue);
    expect(s5.arrows.any((a) => a.isLocked), isTrue);
    expect(LevelSolver.validateStructure(s5).isValid, isTrue);
    expect(LevelSolver.isSolvable(s5), isTrue);

    final s6 = LevelGenerator.generateStage(51);
    expect(s6.arrows.any((a) => a.length == 2), isTrue);
    expect(LevelSolver.validateStructure(s6).isValid, isTrue);
    expect(LevelSolver.isSolvable(s6), isTrue);

    final s7 = LevelGenerator.generateStage(61);
    expect(s7.portals, isNotEmpty);
    expect(LevelSolver.validateStructure(s7).isValid, isTrue);
    expect(LevelSolver.isSolvable(s7), isTrue);

    final s8 = LevelGenerator.generateStage(71);
    expect(s8.arrows.any((a) => a.isBomb), isTrue);
    expect(LevelSolver.validateStructure(s8).isValid, isTrue);
    expect(LevelSolver.isSolvable(s8), isTrue);

    final s9 = LevelGenerator.generateStage(81);
    expect(s9.dualGateMode, isTrue);
    expect(LevelSolver.validateStructure(s9).isValid, isTrue);
    expect(LevelSolver.isSolvable(s9), isTrue);

    for (var lvl = 41; lvl <= 120; lvl++) {
      final board = LevelGenerator.generateStage(lvl);
      final struct = LevelSolver.validateStructure(board);
      expect(struct.isValid, isTrue, reason: 'L$lvl invalid: ${struct.errors}');
      expect(LevelSolver.isSolvable(board), isTrue, reason: 'L$lvl unsolvable');
    }
  });

  test('Key & Lock validation rejects locked boards without a key arrow', () {
    final badBoard = ClearLaneLevel(
      seed: 1,
      stageNumber: 41,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, isLocked: true),
      ],
      gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
    );
    expect(LevelSolver.validateStructure(badBoard).isValid, isFalse);
  });

  test('2-Tile Long Arrow detects tail overlap and tail ray blocking', () {
    final overlap = ClearLaneLevel(
      seed: 2,
      stageNumber: 51,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, length: 2),
        ArrowTile(id: 2, row: 1, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
      ],
      gates: [
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
      ],
    );
    expect(LevelSolver.validateStructure(overlap).isValid, isFalse);

    final grid = List.generate(3, (_) => List<bool>.filled(3, false));
    const longArrow = ArrowTile(id: 1, row: 1, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, length: 2);
    for (final cell in longArrow.occupiedCells) {
      grid[cell.$1][cell.$2] = true;
    }
    const blockedByTail = ArrowTile(id: 2, row: 2, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral);
    expect(LevelSolver.isArrowUnblocked(blockedByTail, 3, 3, grid), isFalse);
  });

  test('Portal raycast warps cleanly and cycle guard stops infinite portal loops', () {
    final grid = List.generate(4, (_) => List<bool>.filled(4, false));
    const pair = PortalPair(id: 0, rowA: 1, colA: 2, rowB: 1, colB: 0);
    // Arrow points right into A(1,2) -> exits B(1,0) going right -> hits A(1,2) again!
    const looping = ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.violet);
    final trace = LevelSolver.traceArrowRay(looping, 4, 4, grid, portals: const [pair]);
    expect(trace.isClear, isFalse);
    expect(trace.usedPortal, isTrue);

    const warpOut = PortalPair(id: 0, rowA: 0, colA: 2, rowB: 3, colB: 1);
    const warping = ArrowTile(id: 2, row: 0, col: 0, direction: ArrowDirection.right, arrowColor: ArrowColor.violet);
    grid[0][3] = true; // stone blocks straight path past A
    final okTrace = LevelSolver.traceArrowRay(warping, 4, 4, grid, portals: const [warpOut]);
    expect(okTrace.isClear, isTrue);
    expect(okTrace.usedPortal, isTrue);
  });

  test('Countdown Bomb solver rejects detonating board and hint prioritizes urgent bomb', () {
    final doomed = ClearLaneLevel(
      seed: 3,
      stageNumber: 71,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 5,
      difficulty: LevelDifficulty.flow,
      arrows: const [
        ArrowTile(id: 1, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, bombMovesRemaining: 1),
      ],
      gates: [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
      ],
    );
    expect(LevelSolver.isSolvable(doomed), isFalse);

    final hint = LevelSolver.findSafeHint(
      remaining: const [
        ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
        ArrowTile(id: 2, row: 0, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, bombMovesRemaining: 1),
      ],
      buffer: const [],
      gates: [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
      ],
      activeGateIndex: 0,
      rows: 3,
      cols: 3,
    );
    expect(hint?.arrowId, equals(2));
  });

  test('Dual Exit Gates allow clearing gate 2 before gate 1 without parking in buffer', () {
    final board = ClearLaneLevel(
      seed: 4,
      stageNumber: 81,
      isDaily: false,
      rows: 3,
      cols: 3,
      bufferCapacity: 1,
      difficulty: LevelDifficulty.flow,
      dualGateMode: true,
      arrows: const [
        ArrowTile(id: 1, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.tangerine),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.emerald),
      ],
      gates: [
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ColorGate(arrowColor: ArrowColor.tangerine, requiredCount: 1),
      ],
    );
    // With bufferCapacity=1 and single gate this would jam on #1; Dual Gate solves cleanly!
    expect(LevelSolver.isSolvable(board), isTrue);
  });
}
