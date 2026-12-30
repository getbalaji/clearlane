import 'models.dart';

class TrainingStep {
  final int arrowId;
  final String tipKey;

  const TrainingStep({
    required this.arrowId,
    required this.tipKey,
  });
}

class StageTrainingLevel {
  final int stage;
  final ClearLaneLevel level;
  final List<TrainingStep> guidedSteps;
  final String introKey;

  const StageTrainingLevel({
    required this.stage,
    required this.level,
    required this.guidedSteps,
    required this.introKey,
  });
}

/// Generates a short, friendly, 100% solvable interactive practice board for
/// every Stage (Stages 1–9 introduce each mechanic cleanly; Stage 10+ rotates
/// multi-mechanic warm-ups). Always skippable in 1 tap.
class TrainingLevels {
  static StageTrainingLevel forStage(int stage) {
    final safeStage = stage < 1 ? 1 : stage;

    if (safeStage == 1) {
      // 3x3, 6 arrows: Teaches direct match + clearing blocker into dock + auto-drain!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 2, row: 1, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 3, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 4, row: 2, col: 1, direction: ArrowDirection.down, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 2, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 6, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.emerald),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 1,
        introKey: 'trainIntroBasics',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainStepMatch'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepDock'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepAutoFill'),
        ],
        level: ClearLaneLevel(
          seed: 1001,
          stageNumber: 1,
          isDaily: false,
          rows: 3,
          cols: 3,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
        ),
      );
    }

    if (safeStage == 2) {
      // 4x4, 7 arrows: Teaches variable gate sizes (2, 3, 2) + immovable stones
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.amber),
        ArrowTile(id: 2, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 3, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.amber),
        ArrowTile(id: 4, row: 2, col: 1, direction: ArrowDirection.left, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 2, col: 2, direction: ArrowDirection.down, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 6, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 7, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.emerald),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.amber, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 3),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 2,
        introKey: 'trainIntroGates',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainStepMatch'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepDock'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepAutoFill'),
        ],
        level: ClearLaneLevel(
          seed: 1002,
          stageNumber: 11,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
          stones: const [
            StoneBlocker(row: 0, col: 2),
            StoneBlocker(row: 2, col: 3),
          ],
        ),
      );
    }

    if (safeStage == 5) {
      // Stage 5: Key & Lock — launch golden Key #1 to unlock brass-locked #3 & #4!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.amber, isKey: true),
        ArrowTile(id: 2, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 3, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.amber, isLocked: true),
        ArrowTile(id: 4, row: 2, col: 2, direction: ArrowDirection.down, arrowColor: ArrowColor.coral, isLocked: true),
        ArrowTile(id: 5, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 6, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.amber, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 5,
        introKey: 'trainIntroKeyLock',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroKeyLock'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepDock'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepAutoFill'),
        ],
        level: ClearLaneLevel(
          seed: 1005,
          stageNumber: 41,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
        ),
      );
    }

    if (safeStage == 6) {
      // Stage 6: 2-Tile Long Arrows — head + tail both occupy cells!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, length: 2),
        ArrowTile(id: 2, row: 1, col: 3, direction: ArrowDirection.down, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 3, row: 2, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, length: 2),
        ArrowTile(id: 4, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 5, row: 1, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
        ArrowTile(id: 6, row: 2, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.coral),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 6,
        introKey: 'trainIntroLong2',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroLong2'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepDock'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepAutoFill'),
        ],
        level: ClearLaneLevel(
          seed: 1006,
          stageNumber: 51,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
        ),
      );
    }

    if (safeStage == 7) {
      // Stage 7: Twin Portals — arrow #1 shoots right into Portal A (0,2), warps out B (3,1) right to exit!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.right, arrowColor: ArrowColor.violet),
        ArrowTile(id: 2, row: 2, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 3, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.violet),
        ArrowTile(id: 4, row: 3, col: 0, direction: ArrowDirection.down, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 5, row: 1, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.amber),
        ArrowTile(id: 6, row: 2, col: 3, direction: ArrowDirection.down, arrowColor: ArrowColor.amber),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.violet, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.amber, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 7,
        introKey: 'trainIntroPortal',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroPortal'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepMatch'),
        ],
        level: ClearLaneLevel(
          seed: 1007,
          stageNumber: 61,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
          stones: const [
            StoneBlocker(row: 0, col: 3),
          ],
          portals: const [
            PortalPair(id: 0, rowA: 0, colA: 2, rowB: 3, colB: 1),
          ],
        ),
      );
    }

    if (safeStage == 8) {
      // Stage 8: Countdown Bomb Arrow — clear bomb #2 before its fuse reaches 0!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 2, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, bombMovesRemaining: 4),
        ArrowTile(id: 3, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 4, row: 2, col: 2, direction: ArrowDirection.down, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.amber),
        ArrowTile(id: 6, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.amber),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.amber, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 8,
        introKey: 'trainIntroBomb',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainStepMatch'),
          TrainingStep(arrowId: 2, tipKey: 'trainIntroBomb'),
        ],
        level: ClearLaneLevel(
          seed: 1008,
          stageNumber: 71,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
        ),
      );
    }

    if (safeStage == 9) {
      // Stage 9: Dual Exit Gates — match EITHER active gate at the top!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.tangerine),
        ArrowTile(id: 2, row: 0, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 3, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 4, row: 1, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.tangerine),
        ArrowTile(id: 5, row: 3, col: 1, direction: ArrowDirection.down, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 6, row: 3, col: 2, direction: ArrowDirection.down, arrowColor: ArrowColor.ocean),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.tangerine, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 9,
        introKey: 'trainIntroDualGate',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroDualGate'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepMatch'),
        ],
        level: ClearLaneLevel(
          seed: 1009,
          stageNumber: 81,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
          dualGateMode: true,
        ),
      );
    }

    if (safeStage == 11) {
      // Stage 11: Linked / Coupled Pair — tapping #1 or #2 launches BOTH atomically!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, linkGroupId: 0),
        ArrowTile(id: 2, row: 0, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0),
        ArrowTile(id: 3, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 4, row: 2, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 6, row: 3, col: 3, direction: ArrowDirection.down, arrowColor: ArrowColor.emerald),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 11,
        introKey: 'trainIntroLinkedPair',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroLinkedPair'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepMatch'),
        ],
        level: ClearLaneLevel(
          seed: 1011,
          stageNumber: 101,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
        ),
      );
    }

    if (safeStage == 12) {
      // Stage 12: Rotating Turntable — completing coral gate spins #3 clockwise UP -> RIGHT past stone!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 2, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 3, row: 2, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, isTurntable: true),
        ArrowTile(id: 4, row: 3, col: 1, direction: ArrowDirection.down, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 6, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 12,
        introKey: 'trainIntroTurntable',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainStepMatch'),
          TrainingStep(arrowId: 2, tipKey: 'trainIntroTurntable'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepMatch'),
        ],
        level: ClearLaneLevel(
          seed: 1012,
          stageNumber: 111,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
          stones: const [
            StoneBlocker(row: 1, col: 2),
          ],
        ),
      );
    }

    if (safeStage == 13) {
      // Stage 13: One-Way Dispenser Tunnel — clearing #1 slides #2 then #3 out of the steel garage arch!
      const arrows = [
        ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 4, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 6, row: 3, col: 3, direction: ArrowDirection.down, arrowColor: ArrowColor.emerald),
      ];
      const tunnels = [
        DispenserTunnel(
          id: 0,
          row: 1,
          col: 0,
          exitDirection: ArrowDirection.right,
          queue: [
            ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
            ArrowTile(id: 3, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          ],
        ),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 13,
        introKey: 'trainIntroTunnel',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroTunnel'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepDock'),
          TrainingStep(arrowId: 3, tipKey: 'trainStepAutoFill'),
        ],
        level: ClearLaneLevel(
          seed: 1013,
          stageNumber: 121,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
          tunnels: tunnels,
        ),
      );
    }

    if (safeStage == 14) {
      // Stage 14: Reinforced Glacier Ice — 2 cracks (0 penalty) shatter the sapphire shell; 3rd tap launches!
      const arrows = [
        ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, iceHitsRemaining: 2),
        ArrowTile(id: 2, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ArrowTile(id: 3, row: 2, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, iceHitsRemaining: 2),
        ArrowTile(id: 4, row: 2, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.ocean),
        ArrowTile(id: 5, row: 3, col: 0, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald),
        ArrowTile(id: 6, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.emerald),
      ];
      final gates = [
        ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 2),
        ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 2),
      ];
      return StageTrainingLevel(
        stage: 14,
        introKey: 'trainIntroGlacierIce',
        guidedSteps: const [
          TrainingStep(arrowId: 1, tipKey: 'trainIntroGlacierIce'),
          TrainingStep(arrowId: 2, tipKey: 'trainStepMatch'),
        ],
        level: ClearLaneLevel(
          seed: 1014,
          stageNumber: 131,
          isDaily: false,
          rows: 4,
          cols: 4,
          bufferCapacity: 5,
          difficulty: LevelDifficulty.flow,
          arrows: arrows,
          gates: gates,
        ),
      );
    }

    // Stages 3, 4, 10, and 15+: 4x4, 8-arrow chain-drain warm-up, deterministically
    // rotated & recolored per stage, featuring real mechanics introduced on that stage.
    final rot = (safeStage - 3) % 4;
    final shift = (safeStage - 3) % ArrowColor.values.length;
    ArrowColor c(int idx) =>
        ArrowColor.values[(idx + shift) % ArrowColor.values.length];

    final hasStone = safeStage == 10 || (safeStage >= 15 && (safeStage - 15) % 5 == 0);
    final hasMystery =
        safeStage == 3 || (safeStage >= 15 && (safeStage - 15) % 5 == 1);
    final hasIce = safeStage == 4;
    final hasGlacierIce = safeStage >= 15 &&
        ((safeStage - 15) % 5 == 1 ||
            (safeStage - 15) % 5 == 3 ||
            (safeStage - 15) % 5 == 4);
    final hasKeyLock =
        safeStage == 10 || (safeStage >= 15 && (safeStage - 15) % 5 == 3);
    final hasDualGate = safeStage >= 15 &&
        ((safeStage - 15) % 5 == 1 || (safeStage - 15) % 5 == 4);

    final baseArrows = [
      (1, 0, 2, ArrowDirection.up, c(4)),
      (2, 1, 3, ArrowDirection.right, c(0)),
      (3, 1, 2, ArrowDirection.right, c(2)),
      (4, 1, 0, ArrowDirection.right, c(4)),
      (5, 2, 0, ArrowDirection.left, c(0)),
      (6, 2, 3, ArrowDirection.right, c(2)),
      (7, 3, 1, ArrowDirection.down, c(1)),
      (8, 3, 2, ArrowDirection.down, c(1)),
    ];

    (int, int) rotateCell(int r0, int c0) {
      var r = r0;
      var col = c0;
      for (var k = 0; k < rot; k++) {
        final nr = col;
        final nc = 3 - r;
        r = nr;
        col = nc;
      }
      return (r, col);
    }

    final rotatedArrows = baseArrows.map((e) {
      final pos = rotateCell(e.$2, e.$3);
      var dir = e.$4;
      for (var k = 0; k < rot; k++) {
        dir = _rotateCw(dir);
      }
      final isMysteryTile = hasMystery && (e.$1 == 3 || e.$1 == 4);
      final iceHits = hasGlacierIce && (e.$1 == 2 || e.$1 == 6)
          ? 2
          : (hasIce && (e.$1 == 2 || e.$1 == 6) ? 1 : 0);
      return ArrowTile(
        id: e.$1,
        row: pos.$1,
        col: pos.$2,
        direction: dir,
        arrowColor: e.$5,
        isMystery: isMysteryTile,
        isRevealed: false,
        iceHitsRemaining: iceHits,
        isKey: hasKeyLock && e.$1 == 1,
        isLocked: hasKeyLock && e.$1 == 5,
      );
    }).toList();

    final stonePos = rotateCell(0, 0);
    final stones = hasStone
        ? [StoneBlocker(row: stonePos.$1, col: stonePos.$2)]
        : const <StoneBlocker>[];

    final gates = [
      ColorGate(arrowColor: c(4), requiredCount: 2),
      ColorGate(arrowColor: c(0), requiredCount: 2),
      ColorGate(arrowColor: c(2), requiredCount: 2),
      ColorGate(arrowColor: c(1), requiredCount: 2),
    ];

    return StageTrainingLevel(
      stage: safeStage,
      introKey: 'trainIntroChain',
      guidedSteps: const [
        TrainingStep(arrowId: 1, tipKey: 'trainStepMatch'),
        TrainingStep(arrowId: 2, tipKey: 'trainStepDock'),
        TrainingStep(arrowId: 3, tipKey: 'trainStepDig'),
        TrainingStep(arrowId: 4, tipKey: 'trainStepAutoFill'),
      ],
      level: ClearLaneLevel(
        seed: 1000 + safeStage,
        stageNumber: (safeStage - 1) * 10 + 1,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: rotatedArrows,
        gates: gates,
        stones: stones,
        dualGateMode: hasDualGate,
      ),
    );
  }

  static ArrowDirection _rotateCw(ArrowDirection dir) {
    return switch (dir) {
      ArrowDirection.up => ArrowDirection.right,
      ArrowDirection.right => ArrowDirection.down,
      ArrowDirection.down => ArrowDirection.left,
      ArrowDirection.left => ArrowDirection.up,
    };
  }
}
