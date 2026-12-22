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
/// every Stage (Stage 1, Stage 2, Stage 3, ...). Always skippable in 1 tap.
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
      // 4x4, 7 arrows: Teaches variable gate sizes (2, 3, 2) + planning next color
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
        ),
      );
    }

    // Stage 3+: 4x4, 8-arrow chain-drain warm-up, deterministically rotated &
    // recolored per stage so every new stage feels fresh and 100% solvable.
    final rot = (safeStage - 3) % 4;
    final shift = (safeStage - 3) % ArrowColor.values.length;
    ArrowColor c(int idx) =>
        ArrowColor.values[(idx + shift) % ArrowColor.values.length];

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

    final rotatedArrows = baseArrows.map((e) {
      var r = e.$2;
      var col = e.$3;
      var dir = e.$4;
      for (var k = 0; k < rot; k++) {
        final nr = col;
        final nc = 3 - r;
        r = nr;
        col = nc;
        dir = _rotateCw(dir);
      }
      return ArrowTile(
        id: e.$1,
        row: r,
        col: col,
        direction: dir,
        arrowColor: e.$5,
      );
    }).toList();

    final gates = [
      ColorGate(arrowColor: c(4), requiredCount: 2),
      ColorGate(arrowColor: c(0), requiredCount: 2),
      ColorGate(arrowColor: c(2), requiredCount: 2),
      ColorGate(arrowColor: c(1), requiredCount: 2),
    ];

    return StageTrainingLevel(
      stage: safeStage,
      introKey: safeStage == 5 ? 'trainIntroStage5' : 'trainIntroChain',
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
