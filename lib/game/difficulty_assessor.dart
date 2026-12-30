import 'dart:math';
import 'models.dart';
import 'solver.dart';

/// Honest human-oriented difficulty grading beyond raw arrow count or greedy par.
enum DifficultyTier {
  beginner,
  easy,
  intermediate,
  advanced,
  expert,
}

class DifficultyAssessment {
  final DifficultyTier tier;
  final int score0To100;
  final int openMovesAtStart;
  final int dependencyLayers;
  final int activeMechanicCount;
  final bool hasUrgency;
  final double bufferTightness;

  const DifficultyAssessment({
    required this.tier,
    required this.score0To100,
    required this.openMovesAtStart,
    required this.dependencyLayers,
    required this.activeMechanicCount,
    required this.hasUrgency,
    required this.bufferTightness,
  });

  String get l10nKey => switch (tier) {
        DifficultyTier.beginner => 'diffBeginner',
        DifficultyTier.easy => 'diffEasy',
        DifficultyTier.intermediate => 'diffIntermediate',
        DifficultyTier.advanced => 'diffAdvanced',
        DifficultyTier.expert => 'diffExpert',
      };
}

class DifficultyAssessor {
  /// Assesses a ClearLane level using topological dependency layers,
  /// opening legal-move choke factor, active mechanic diversity,
  /// bomb/mystery uncertainty pressure, and waiting-dock tightness.
  static DifficultyAssessment assess(ClearLaneLevel level) {
    final rows = level.rows;
    final cols = level.cols;
    final totalArrows = level.totalArrowCount;
    if (rows <= 0 || cols <= 0 || totalArrows == 0) {
      return const DifficultyAssessment(
        tier: DifficultyTier.beginner,
        score0To100: 0,
        openMovesAtStart: 0,
        dependencyLayers: 0,
        activeMechanicCount: 0,
        hasUrgency: false,
        bufferTightness: 0.0,
      );
    }

    // 1. Measure active mechanics present directly on the board (including queued tunnel arrows).
    var mechCount = 0;
    if (level.stones.isNotEmpty) mechCount++;
    if (level.portals.isNotEmpty) mechCount++;
    if (level.dualGateMode) mechCount++;
    final all = level.allArrows;
    final hasTunnel = level.tunnels.isNotEmpty;
    final hasMystery = all.any((a) => a.isMystery);
    final hasIce = all.any((a) => a.iceHitsRemaining == 1);
    final hasGlacierIce = all.any((a) => a.iceHitsRemaining >= 2);
    final hasKeyLock = all.any((a) => a.isKey || a.isLocked);
    final hasLong2 = all.any((a) => a.length >= 2);
    final hasBomb = all.any((a) => a.isBomb);
    final hasLinkedPair = all.any((a) => a.isLinked);
    final hasTurntable = all.any((a) => a.isTurntable);
    if (hasTunnel) mechCount++;
    if (hasMystery) mechCount++;
    if (hasIce) mechCount++;
    if (hasGlacierIce) mechCount++;
    if (hasKeyLock) mechCount++;
    if (hasLong2) mechCount++;
    if (hasBomb) mechCount++;
    if (hasLinkedPair) mechCount++;
    if (hasTurntable) mechCount++;

    // 2. Build occupancy grid and measure opening viable moves + peeling layers.
    var remaining = List<ArrowTile>.from(level.arrows);
    var tunnels = level.tunnels.map((t) => t.clone()).toList();
    var openMovesAtStart = 0;
    var layers = 0;
    var narrowLayers = 0;
    var minOpenDuringPeel = 999;

    while (remaining.isNotEmpty && layers < 64) {
      final occ = List.generate(rows, (_) => List<bool>.filled(cols, false));
      for (final s in level.stones) {
        if (s.row >= 0 && s.row < rows && s.col >= 0 && s.col < cols) {
          occ[s.row][s.col] = true;
        }
      }
      for (final t in tunnels) {
        if (t.row >= 0 && t.row < rows && t.col >= 0 && t.col < cols) {
          occ[t.row][t.col] = true;
        }
      }
      for (final a in remaining) {
        for (final cell in a.occupiedCells) {
          if (cell.$1 >= 0 && cell.$1 < rows && cell.$2 >= 0 && cell.$2 < cols) {
            occ[cell.$1][cell.$2] = true;
          }
        }
      }

      final clearById = <int, ArrowTile>{
        for (final a in remaining)
          if (LevelSolver.isArrowUnblocked(
            a,
            rows,
            cols,
            occ,
            portals: level.portals,
          ))
            a.id: a,
      };
      final byLink = <int, List<ArrowTile>>{};
      for (final a in remaining) {
        if (a.linkGroupId != null) {
          byLink.putIfAbsent(a.linkGroupId!, () => []).add(a);
        }
      }
      final clear = <ArrowTile>[
        for (final a in remaining)
          if (clearById.containsKey(a.id) &&
              (a.linkGroupId == null ||
                  (byLink[a.linkGroupId!]?.every(
                        (p) => clearById.containsKey(p.id),
                      ) ??
                      false)))
            a,
      ];

      if (layers == 0) {
        openMovesAtStart = clear.length;
      }
      if (clear.isEmpty) {
        // Fallback: unlock any key-locked arrows in layer estimate so we don't stall.
        if (remaining.any((a) => a.isLocked)) {
          remaining = [for (final a in remaining) a.copyWith(isLocked: false)];
          layers++;
          continue;
        }
        break;
      }
      if (clear.length <= 2 && remaining.length > 2) {
        narrowLayers++;
      }
      minOpenDuringPeel = min(minOpenDuringPeel, clear.length);

      // Peel one full dependency wave (unlocking keys if a key leaves this wave).
      final clearedIds = clear.map((a) => a.id).toSet();
      final unlockedKey = clear.any((a) => a.isKey);
      remaining = [
        for (final a in remaining)
          if (!clearedIds.contains(a.id))
            unlockedKey && a.isLocked ? a.copyWith(isLocked: false) : a,
      ];
      // Dispense front queued arrows from any tunnel whose mouth just emptied.
      for (final a in clear) {
        for (final cell in a.occupiedCells) {
          occ[cell.$1][cell.$2] = false;
        }
      }
      for (var i = 0; i < tunnels.length; i++) {
        final t = tunnels[i];
        if (t.queue.isNotEmpty &&
            t.spawnRow >= 0 &&
            t.spawnRow < rows &&
            t.spawnCol >= 0 &&
            t.spawnCol < cols &&
            !occ[t.spawnRow][t.spawnCol]) {
          final spawned = t.queue.first.copyWith(
            row: t.spawnRow,
            col: t.spawnCol,
            direction: t.exitDirection,
          );
          remaining.add(spawned);
          occ[t.spawnRow][t.spawnCol] = true;
          tunnels[i] = t.copyWith(queue: t.queue.sublist(1));
        }
      }
      layers++;
    }

    // 3. Weighted human-difficulty score (0..100).
    final arrowFactor = ((totalArrows - 8) * 1.45).clamp(0.0, 26.0);
    final layerFactor = (max(0, layers - 2) * 3.8).clamp(0.0, 22.0);
    final chokeFactor = openMovesAtStart <= 1
        ? 18.0
        : (openMovesAtStart == 2
            ? 12.0
            : (openMovesAtStart == 3 ? 6.0 : 0.0));
    final bottleneckFactor = (narrowLayers * 3.5).clamp(0.0, 12.0);
    final mechFactor = (mechCount * 5.2).clamp(0.0, 24.0);
    final urgencyFactor = (hasBomb ? 9.0 : 0.0) +
        (hasMystery ? 3.5 : 0.0) +
        (hasTurntable ? 4.5 : 0.0) +
        (hasLinkedPair ? 2.5 : 0.0) +
        (hasTunnel ? 3.5 : 0.0) +
        (hasGlacierIce ? 2.5 : 0.0);
    final bufferTightness = (totalArrows /
            max(1, level.bufferCapacity * 5.0))
        .clamp(0.0, 1.5);
    final dockFactor = (max(0, 5 - level.bufferCapacity) * 7.0) +
        (bufferTightness > 1.0 ? (bufferTightness - 1.0) * 12.0 : 0.0);

    final rawScore = arrowFactor +
        layerFactor +
        chokeFactor +
        bottleneckFactor +
        mechFactor +
        urgencyFactor +
        dockFactor;
    final score = rawScore.round().clamp(5, 100);

    final tier = switch (score) {
      <= 22 => DifficultyTier.beginner,
      <= 40 => DifficultyTier.easy,
      <= 60 => DifficultyTier.intermediate,
      <= 78 => DifficultyTier.advanced,
      _ => DifficultyTier.expert,
    };

    return DifficultyAssessment(
      tier: tier,
      score0To100: score,
      openMovesAtStart: openMovesAtStart,
      dependencyLayers: layers,
      activeMechanicCount: mechCount,
      hasUrgency: hasBomb,
      bufferTightness: bufferTightness,
    );
  }
}
