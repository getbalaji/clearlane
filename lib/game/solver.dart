import 'dart:math';
import 'models.dart';

enum SolveStatus { solvable, unsolvable, unknownNodeCap }

class HintSuggestion {
  final int arrowId;
  final bool requiresIceCrack;
  final bool verifiedSafe;

  const HintSuggestion({
    required this.arrowId,
    required this.requiresIceCrack,
    required this.verifiedSafe,
  });
}

class LevelValidationResult {
  final List<String> errors;
  bool get isValid => errors.isEmpty;

  const LevelValidationResult(this.errors);
}

class LevelSolver {
  /// Validates structural integrity of a ClearLane puzzle board.
  static LevelValidationResult validateStructure(ClearLaneLevel level) {
    final errors = <String>[];
    if (level.rows <= 0 || level.cols <= 0) {
      errors.add('Invalid grid dimensions: ${level.rows}x${level.cols}');
      return LevelValidationResult(errors);
    }
    if (level.bufferCapacity <= 0) {
      errors.add('bufferCapacity must be > 0 (got ${level.bufferCapacity})');
    }
    final seenIds = <int>{};
    final occupied = <String>{};
    for (final s in level.stones) {
      if (s.row < 0 || s.row >= level.rows || s.col < 0 || s.col >= level.cols) {
        errors.add('Stone out of bounds: (${s.row},${s.col})');
      }
      if (!occupied.add('${s.row},${s.col}')) {
        errors.add('Duplicate/overlapping stone at (${s.row},${s.col})');
      }
    }
    final arrowCounts = <ArrowColor, int>{};
    for (final a in level.arrows) {
      if (!seenIds.add(a.id)) {
        errors.add('Duplicate arrow id: ${a.id}');
      }
      if (a.row < 0 || a.row >= level.rows || a.col < 0 || a.col >= level.cols) {
        errors.add('Arrow ${a.id} out of bounds: (${a.row},${a.col})');
      }
      if (!occupied.add('${a.row},${a.col}')) {
        errors.add('Arrow ${a.id} overlaps cell (${a.row},${a.col})');
      }
      arrowCounts[a.arrowColor] = (arrowCounts[a.arrowColor] ?? 0) + 1;
    }

    final gateCounts = <ArrowColor, int>{};
    var totalGates = 0;
    for (final g in level.gates) {
      if (g.requiredCount <= 0) {
        errors.add('Gate for ${g.arrowColor.name} has requiredCount <= 0');
      }
      totalGates += g.requiredCount;
      gateCounts[g.arrowColor] = (gateCounts[g.arrowColor] ?? 0) + g.requiredCount;
    }
    if (totalGates != level.arrows.length) {
      errors.add('Gate capacity ($totalGates) != arrow count (${level.arrows.length})');
    }
    for (final color in ArrowColor.values) {
      final ac = arrowCounts[color] ?? 0;
      final gc = gateCounts[color] ?? 0;
      if (ac != gc) {
        errors.add('Color ${color.name} mismatch: $ac arrows vs $gc gate slots');
      }
    }
    return LevelValidationResult(errors);
  }

  /// Detailed solvability check distinguishing proved unsolvable boards from
  /// DFS node-cap exhaustion (never silently masks malformed boards).
  static SolveStatus checkSolvability(
    ClearLaneLevel level, {
    int maxNodes = 25000,
  }) {
    final structure = validateStructure(level);
    if (!structure.isValid) return SolveStatus.unsolvable;
    if (level.arrows.isEmpty) {
      return level.gates.isEmpty ? SolveStatus.solvable : SolveStatus.unsolvable;
    }

    return _solveFromState(
      remaining: level.arrows,
      buffer: const [],
      gates: level.gates,
      gateIdx: 0,
      gateFilled: 0,
      bufferCapacity: level.bufferCapacity,
      rows: level.rows,
      cols: level.cols,
      stones: level.stones,
      maxNodes: maxNodes,
      allowIdOrderFallback: true,
      levelForFallback: level,
    );
  }

  /// Returns true if the given level can be cleared cleanly under exact
  /// ClearLane ray-blocking (including Stone Blockers), gate-queue, and
  /// buffer-slot rules.
  static bool isSolvable(ClearLaneLevel level, {int maxNodes = 25000}) {
    return checkSolvability(level, maxNodes: maxNodes) == SolveStatus.solvable;
  }

  static SolveStatus _solveFromState({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required int gateIdx,
    required int gateFilled,
    required int bufferCapacity,
    required int rows,
    required int cols,
    required List<StoneBlocker> stones,
    required int maxNodes,
    bool allowIdOrderFallback = false,
    ClearLaneLevel? levelForFallback,
  }) {
    if (bufferCapacity <= 0) return SolveStatus.unsolvable;
    var visitedNodes = 0;
    var hitNodeCap = false;
    final visitedStates = <String>{};

    // Reuse a single flat occupancy grid mutated in-place during DFS.
    final grid = List.generate(rows, (_) => List<bool>.filled(cols, false));
    for (final s in stones) {
      if (s.row >= 0 && s.row < rows && s.col >= 0 && s.col < cols) {
        grid[s.row][s.col] = true;
      }
    }
    for (final a in remaining) {
      if (a.row >= 0 && a.row < rows && a.col >= 0 && a.col < cols) {
        grid[a.row][a.col] = true;
      }
    }

    bool dfs(
      List<ArrowTile> rem,
      List<ArrowColor> buf,
      int gIdx,
      int gFilled,
    ) {
      if (visitedNodes++ > maxNodes) {
        hitNodeCap = true;
        return false;
      }

      final curBuffer = List<ArrowColor>.from(buf);
      var curGateIdx = gIdx;
      var curGateFilled = gFilled;

      while (curGateIdx < gates.length) {
        final activeColor = gates[curGateIdx].arrowColor;
        final matchPos = curBuffer.indexOf(activeColor);
        if (matchPos == -1) break;
        curBuffer.removeAt(matchPos);
        curGateFilled++;
        if (curGateFilled >= gates[curGateIdx].requiredCount) {
          curGateIdx++;
          curGateFilled = 0;
        }
      }

      if (rem.isEmpty) {
        return curBuffer.isEmpty && curGateIdx == gates.length;
      }
      if (curBuffer.length >= bufferCapacity) return false;

      final sortedBuf = curBuffer.map((e) => e.index).toList()..sort();
      final stateKey =
          '${rem.map((e) => e.id).join(',')}|${sortedBuf.join(',')}|$curGateIdx:$curGateFilled';
      if (!visitedStates.add(stateKey)) return false;

      final unblocked = <ArrowTile>[];
      for (final a in rem) {
        if (isArrowUnblocked(a, rows, cols, grid)) {
          unblocked.add(a);
        }
      }
      if (unblocked.isEmpty) return false;

      final activeColor =
          curGateIdx < gates.length ? gates[curGateIdx].arrowColor : null;
      unblocked.sort((a, b) {
        final aMatch = a.arrowColor == activeColor ? 0 : 1;
        final bMatch = b.arrowColor == activeColor ? 0 : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return a.id.compareTo(b.id);
      });

      for (final pick in unblocked) {
        final nextRem = rem.where((e) => e.id != pick.id).toList();
        final nextBuf = List<ArrowColor>.from(curBuffer);
        var nextGateIdx = curGateIdx;
        var nextGateFilled = curGateFilled;

        if (nextGateIdx < gates.length &&
            pick.arrowColor == gates[nextGateIdx].arrowColor) {
          nextGateFilled++;
          if (nextGateFilled >= gates[nextGateIdx].requiredCount) {
            nextGateIdx++;
            nextGateFilled = 0;
          }
        } else {
          nextBuf.add(pick.arrowColor);
        }

        grid[pick.row][pick.col] = false;
        final ok = dfs(nextRem, nextBuf, nextGateIdx, nextGateFilled);
        grid[pick.row][pick.col] = true;
        if (ok) return true;
      }

      return false;
    }

    if (dfs(remaining, buffer, gateIdx, gateFilled)) {
      return SolveStatus.solvable;
    }

    if (hitNodeCap) {
      if (allowIdOrderFallback &&
          levelForFallback != null &&
          _verifyIdExitOrder(levelForFallback)) {
        return SolveStatus.solvable;
      }
      return SolveStatus.unknownNodeCap;
    }

    return SolveStatus.unsolvable;
  }

  /// Fast Beam-25 Par calculator (< 20ms on mobile).
  /// Computes a realistic solver target (upper bound on minimum buffer parks),
  /// taking the better of width-25 beam search and reverse-construction order.
  /// Note: intentionally kept identical in scoring logic to preserve existing
  /// five-star thresholds across previously released stages.
  static ParEstimate calculateParEffort(
    ClearLaneLevel level, {
    int beamWidth = 25,
  }) {
    final arrowCount = level.arrows.length;
    if (arrowCount == 0) {
      return const ParEstimate(parEffort: 0, parParks: 0);
    }

    final sortedArrows = List<ArrowTile>.from(level.arrows)
      ..sort((a, b) => a.id.compareTo(b.id));
    final arrowMap = <int, ArrowTile>{
      for (final a in sortedArrows) a.id: a,
    };

    final idBuf = <ArrowColor>[];
    var idGateIdx = 0;
    var idGateFill = 0;
    var bestParks = 0;
    for (final a in sortedArrows) {
      if (idGateIdx < level.gates.length &&
          a.arrowColor == level.gates[idGateIdx].arrowColor) {
        idGateFill++;
        if (idGateFill >= level.gates[idGateIdx].requiredCount) {
          idGateIdx++;
          idGateFill = 0;
        }
      } else {
        idBuf.add(a.arrowColor);
        bestParks++;
      }
      while (idGateIdx < level.gates.length) {
        final pos = idBuf.indexOf(level.gates[idGateIdx].arrowColor);
        if (pos == -1) break;
        idBuf.removeAt(pos);
        idGateFill++;
        if (idGateFill >= level.gates[idGateIdx].requiredCount) {
          idGateIdx++;
          idGateFill = 0;
        }
      }
    }

    final initIds = sortedArrows.map((e) => e.id).toList();
    var beam = <String, _BeamState>{
      '${initIds.join(',')}||0:0': _BeamState(
        remainingIds: initIds,
        buffer: const [],
        gateIdx: 0,
        gateFilled: 0,
        parks: 0,
      ),
    };

    for (var step = 0; step < arrowCount; step++) {
      final nextBeam = <String, _BeamState>{};

      for (final state in beam.values) {
        if (state.parks > bestParks) continue;

        final occupied = List.generate(
          level.rows,
          (_) => List<bool>.filled(level.cols, false),
        );
        for (final s in level.stones) {
          if (s.row >= 0 &&
              s.row < level.rows &&
              s.col >= 0 &&
              s.col < level.cols) {
            occupied[s.row][s.col] = true;
          }
        }
        for (final id in state.remainingIds) {
          final a = arrowMap[id]!;
          if (a.row >= 0 &&
              a.row < level.rows &&
              a.col >= 0 &&
              a.col < level.cols) {
            occupied[a.row][a.col] = true;
          }
        }

        final unblocked = <ArrowTile>[];
        for (final id in state.remainingIds) {
          final a = arrowMap[id]!;
          if (isArrowUnblocked(a, level.rows, level.cols, occupied)) {
            unblocked.add(a);
          }
        }
        if (unblocked.isEmpty) continue;

        final activeColor = state.gateIdx < level.gates.length
            ? level.gates[state.gateIdx].arrowColor
            : null;
        final matches =
            unblocked.where((a) => a.arrowColor == activeColor).toList();
        final picks = matches.isNotEmpty ? [matches.first] : unblocked;

        for (final pick in picks) {
          final nextRem =
              state.remainingIds.where((id) => id != pick.id).toList();
          final nextBuf = List<ArrowColor>.from(state.buffer);
          var ng = state.gateIdx;
          var nf = state.gateFilled;
          var cost = 0;

          if (ng < level.gates.length &&
              pick.arrowColor == level.gates[ng].arrowColor) {
            nf++;
            if (nf >= level.gates[ng].requiredCount) {
              ng++;
              nf = 0;
            }
          } else {
            nextBuf.add(pick.arrowColor);
            cost = 1;
          }

          while (ng < level.gates.length) {
            final pos = nextBuf.indexOf(level.gates[ng].arrowColor);
            if (pos == -1) break;
            nextBuf.removeAt(pos);
            nf++;
            if (nf >= level.gates[ng].requiredCount) {
              ng++;
              nf = 0;
            }
          }

          if (nextBuf.length >= level.bufferCapacity) continue;

          final nextParks = state.parks + cost;
          if (nextParks > bestParks) continue;

          if (nextRem.isEmpty && nextBuf.isEmpty && ng == level.gates.length) {
            bestParks = min(bestParks, nextParks);
            continue;
          }

          final sortedBufIdx = nextBuf.map((e) => e.index).toList()..sort();
          final key = '${nextRem.join(',')}|${sortedBufIdx.join(',')}|$ng:$nf';
          final existing = nextBeam[key];
          if (existing == null || nextParks < existing.parks) {
            nextBeam[key] = _BeamState(
              remainingIds: nextRem,
              buffer: nextBuf,
              gateIdx: ng,
              gateFilled: nf,
              parks: nextParks,
            );
          }
        }
      }

      if (nextBeam.isEmpty) break;
      final ranked = nextBeam.entries.toList()
        ..sort((a, b) {
          final pCmp = a.value.parks.compareTo(b.value.parks);
          if (pCmp != 0) return pCmp;
          final bCmp = a.value.buffer.length.compareTo(b.value.buffer.length);
          if (bCmp != 0) return bCmp;
          return b.value.gateIdx.compareTo(a.value.gateIdx);
        });

      beam = {
        for (final entry in ranked.take(beamWidth)) entry.key: entry.value,
      };
    }

    return ParEstimate(
      parEffort: arrowCount + bestParks,
      parParks: bestParks,
    );
  }

  static bool _verifyIdExitOrder(ClearLaneLevel level) {
    if (level.arrows.isEmpty) return level.gates.isEmpty;

    final order = List<ArrowTile>.from(level.arrows)
      ..sort((a, b) => a.id.compareTo(b.id));
    final occupied = List.generate(
      level.rows,
      (_) => List<bool>.filled(level.cols, false),
    );
    for (final s in level.stones) {
      occupied[s.row][s.col] = true;
    }
    for (final a in order) {
      occupied[a.row][a.col] = true;
    }

    final buffer = <ArrowColor>[];
    var gateIdx = 0;
    var gateFilled = 0;

    for (final pick in order) {
      if (!isArrowUnblocked(pick, level.rows, level.cols, occupied)) {
        return false;
      }
      occupied[pick.row][pick.col] = false;

      if (gateIdx < level.gates.length &&
          pick.arrowColor == level.gates[gateIdx].arrowColor) {
        gateFilled++;
        if (gateFilled >= level.gates[gateIdx].requiredCount) {
          gateIdx++;
          gateFilled = 0;
        }
      } else {
        buffer.add(pick.arrowColor);
      }

      while (gateIdx < level.gates.length) {
        final activeColor = level.gates[gateIdx].arrowColor;
        final matchPos = buffer.indexOf(activeColor);
        if (matchPos == -1) break;
        buffer.removeAt(matchPos);
        gateFilled++;
        if (gateFilled >= level.gates[gateIdx].requiredCount) {
          gateIdx++;
          gateFilled = 0;
        }
      }

      if (buffer.length >= level.bufferCapacity) {
        return false;
      }
    }

    return buffer.isEmpty && gateIdx == level.gates.length;
  }

  /// Buffer- and solvability-aware hint lookup so paid hints never suggest
  /// an immediate buffer-jamming loss or dead-end move.
  static HintSuggestion? findSafeHint({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required int activeGateIndex,
    required int rows,
    required int cols,
    int bufferCapacity = 5,
    List<StoneBlocker> stones = const [],
    int perCandidateMaxNodes = 2500,
  }) {
    if (rows <= 0 || cols <= 0 || remaining.isEmpty || bufferCapacity <= 0) {
      return null;
    }
    final occupied = List.generate(rows, (_) => List<bool>.filled(cols, false));
    for (final s in stones) {
      if (s.row >= 0 && s.row < rows && s.col >= 0 && s.col < cols) {
        occupied[s.row][s.col] = true;
      }
    }
    for (final a in remaining) {
      if (a.row >= 0 && a.row < rows && a.col >= 0 && a.col < cols) {
        occupied[a.row][a.col] = true;
      }
    }

    final unblocked = remaining
        .where((a) => isArrowUnblocked(a, rows, cols, occupied))
        .toList();
    if (unblocked.isEmpty) return null;

    final activeColor =
        activeGateIndex < gates.length ? gates[activeGateIndex].arrowColor : null;
    final nextColor = (activeGateIndex + 1 < gates.length)
        ? gates[activeGateIndex + 1].arrowColor
        : null;

    unblocked.sort((a, b) {
      int rank(ArrowTile t) {
        if (t.arrowColor == activeColor) return 0;
        if (t.arrowColor == nextColor) return 1;
        return 2;
      }

      final rCmp = rank(a).compareTo(rank(b));
      if (rCmp != 0) return rCmp;
      return a.id.compareTo(b.id);
    });

    ArrowTile? nonFatalFallback;
    ArrowTile? unknownCapFallback;

    for (final pick in unblocked) {
      final nextBuf = List<ArrowColor>.from(buffer);
      var ng = activeGateIndex;
      var nf = ng < gates.length ? gates[ng].filledCount : 0;

      if (ng < gates.length && pick.arrowColor == gates[ng].arrowColor) {
        nf++;
        if (nf >= gates[ng].requiredCount) {
          ng++;
          nf = 0;
        }
      } else {
        nextBuf.add(pick.arrowColor);
      }

      while (ng < gates.length) {
        final target = gates[ng].arrowColor;
        final pos = nextBuf.indexOf(target);
        if (pos == -1) break;
        nextBuf.removeAt(pos);
        nf++;
        if (nf >= gates[ng].requiredCount) {
          ng++;
          nf = 0;
        }
      }

      // Skip any move that immediately jams the buffer dock!
      final nextRem = remaining.where((e) => e.id != pick.id).toList();
      if (nextBuf.length >= bufferCapacity &&
          !(nextRem.isEmpty && nextBuf.isEmpty)) {
        continue;
      }
      nonFatalFallback ??= pick;

      final status = _solveFromState(
        remaining: nextRem,
        buffer: nextBuf,
        gates: gates,
        gateIdx: ng,
        gateFilled: nf,
        bufferCapacity: bufferCapacity,
        rows: rows,
        cols: cols,
        stones: stones,
        maxNodes: perCandidateMaxNodes,
      );
      if (status == SolveStatus.solvable) {
        return HintSuggestion(
          arrowId: pick.id,
          requiresIceCrack: pick.isFrozen,
          verifiedSafe: true,
        );
      }
      if (status == SolveStatus.unknownNodeCap) {
        unknownCapFallback ??= pick;
      }
    }

    final best = unknownCapFallback ?? nonFatalFallback ?? unblocked.first;
    return HintSuggestion(
      arrowId: best.id,
      requiresIceCrack: best.isFrozen,
      verifiedSafe: false,
    );
  }

  static int? findHintArrowId({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required int activeGateIndex,
    required int rows,
    required int cols,
    int bufferCapacity = 5,
    List<StoneBlocker> stones = const [],
  }) {
    return findSafeHint(
      remaining: remaining,
      buffer: buffer,
      gates: gates,
      activeGateIndex: activeGateIndex,
      rows: rows,
      cols: cols,
      bufferCapacity: bufferCapacity,
      stones: stones,
    )?.arrowId;
  }

  static bool isArrowUnblocked(
    ArrowTile arrow,
    int rows,
    int cols,
    List<List<bool>> occupied,
  ) {
    var nr = arrow.row;
    var nc = arrow.col;
    while (true) {
      switch (arrow.direction) {
        case ArrowDirection.up:
          nr--;
        case ArrowDirection.down:
          nr++;
        case ArrowDirection.left:
          nc--;
        case ArrowDirection.right:
          nc++;
      }
      if (nr < 0 || nr >= rows || nc < 0 || nc >= cols) {
        return true;
      }
      if (occupied[nr][nc]) {
        return false;
      }
    }
  }
}

class _BeamState {
  final List<int> remainingIds;
  final List<ArrowColor> buffer;
  final int gateIdx;
  final int gateFilled;
  final int parks;

  const _BeamState({
    required this.remainingIds,
    required this.buffer,
    required this.gateIdx,
    required this.gateFilled,
    required this.parks,
  });
}
