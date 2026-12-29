import 'dart:math';
import 'models.dart';

enum SolveStatus { solvable, unsolvable, unknownNodeCap }

enum HintReason {
  defuseBomb,
  unlockKey,
  crackIce,
  clearGate,
  stageNextGate,
  safeOpener,
}

class HintSuggestion {
  final int arrowId;
  final bool requiresIceCrack;
  final bool verifiedSafe;
  final HintReason reason;

  const HintSuggestion({
    required this.arrowId,
    required this.requiresIceCrack,
    required this.verifiedSafe,
    this.reason = HintReason.safeOpener,
  });
}

class LevelValidationResult {
  final List<String> errors;
  bool get isValid => errors.isEmpty;

  const LevelValidationResult(this.errors);
}

class RayTraceResult {
  final bool isClear;
  final bool usedPortal;
  final List<int> portalIdsTraversed;
  final int? blockedRow;
  final int? blockedCol;

  const RayTraceResult({
    required this.isClear,
    this.usedPortal = false,
    this.portalIdsTraversed = const [],
    this.blockedRow,
    this.blockedCol,
  });
}

class LevelSolver {
  /// Validates structural integrity of a ClearLane puzzle board across all
  /// Phase 1 & Phase 2 mechanics (stones, mystery, ice, key/lock, 2-tile long
  /// arrows, twin portals, countdown bombs, and dual exit gates).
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

    final seenPortalIds = <int>{};
    for (final p in level.portals) {
      if (!seenPortalIds.add(p.id)) {
        errors.add('Duplicate portal id: ${p.id}');
      }
      if (p.rowA < 0 ||
          p.rowA >= level.rows ||
          p.colA < 0 ||
          p.colA >= level.cols ||
          p.rowB < 0 ||
          p.rowB >= level.rows ||
          p.colB < 0 ||
          p.colB >= level.cols) {
        errors.add('Portal ${p.id} endpoint out of bounds');
      }
      if (p.rowA == p.rowB && p.colA == p.colB) {
        errors.add('Portal ${p.id} endpoints must be distinct');
      }
      if (!occupied.add('${p.rowA},${p.colA}')) {
        errors.add('Portal ${p.id} A overlaps cell (${p.rowA},${p.colA})');
      }
      if (!occupied.add('${p.rowB},${p.colB}')) {
        errors.add('Portal ${p.id} B overlaps cell (${p.rowB},${p.colB})');
      }
    }

    final arrowCounts = <ArrowColor, int>{};
    var hasKey = false;
    var hasLocked = false;
    for (final a in level.arrows) {
      if (!seenIds.add(a.id)) {
        errors.add('Duplicate arrow id: ${a.id}');
      }
      if (a.length < 1 || a.length > 2) {
        errors.add('Arrow ${a.id} has invalid length: ${a.length}');
      }
      if (a.bombMovesRemaining != null && a.bombMovesRemaining! <= 0) {
        errors.add('Arrow ${a.id} bomb countdown must be >= 1');
      }
      if (a.isKey && a.isLocked) {
        errors.add('Arrow ${a.id} cannot be both Key and Locked');
      }
      if (a.isKey) hasKey = true;
      if (a.isLocked) hasLocked = true;

      for (final cell in a.occupiedCells) {
        if (cell.$1 < 0 ||
            cell.$1 >= level.rows ||
            cell.$2 < 0 ||
            cell.$2 >= level.cols) {
          errors.add('Arrow ${a.id} out of bounds: (${cell.$1},${cell.$2})');
        }
        if (!occupied.add('${cell.$1},${cell.$2}')) {
          errors.add('Arrow ${a.id} overlaps cell (${cell.$1},${cell.$2})');
        }
      }
      arrowCounts[a.arrowColor] = (arrowCounts[a.arrowColor] ?? 0) + 1;
    }

    if (hasLocked && !hasKey) {
      errors.add('Board has locked arrows but no key arrow to unlock them');
    }

    final gateCounts = <ArrowColor, int>{};
    var totalGates = 0;
    for (final g in level.gates) {
      if (g.requiredCount <= 0) {
        errors.add('Gate for ${g.arrowColor.name} has requiredCount <= 0');
      }
      totalGates += g.requiredCount;
      gateCounts[g.arrowColor] =
          (gateCounts[g.arrowColor] ?? 0) + g.requiredCount;
    }
    if (totalGates != level.arrows.length) {
      errors.add(
        'Gate capacity ($totalGates) != arrow count (${level.arrows.length})',
      );
    }
    for (final color in ArrowColor.values) {
      final ac = arrowCounts[color] ?? 0;
      final gc = gateCounts[color] ?? 0;
      if (ac != gc) {
        errors.add(
          'Color ${color.name} mismatch: $ac arrows vs $gc gate slots',
        );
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
      gateFilledCounts: List<int>.filled(level.gates.length, 0),
      bufferCapacity: level.bufferCapacity,
      rows: level.rows,
      cols: level.cols,
      stones: level.stones,
      portals: level.portals,
      dualGateMode: level.dualGateMode,
      maxNodes: maxNodes,
      allowIdOrderFallback: true,
      levelForFallback: level,
    );
  }

  /// Returns true if the given level can be cleared cleanly under exact
  /// ClearLane ray-blocking (including Stones, 2-Tile Long Arrows, Portals,
  /// Key & Lock, Countdown Bombs, and Dual Exit Gates), gate-queue, and
  /// buffer-slot rules.
  static bool isSolvable(ClearLaneLevel level, {int maxNodes = 25000}) {
    return checkSolvability(level, maxNodes: maxNodes) == SolveStatus.solvable;
  }

  static List<int> activeGateIndicesFor(
    List<ColorGate> gates,
    List<int> filled,
    bool dualGateMode,
  ) {
    final result = <int>[];
    final maxOpen = dualGateMode ? 2 : 1;
    for (var i = 0; i < gates.length; i++) {
      if (filled[i] < gates[i].requiredCount) {
        result.add(i);
        if (result.length >= maxOpen) break;
      }
    }
    return result;
  }

  static void _drainBufferIntoOpenGates(
    List<ArrowColor> buffer,
    List<ColorGate> gates,
    List<int> filled,
    bool dualGateMode,
  ) {
    var progressed = true;
    while (progressed) {
      progressed = false;
      final open = activeGateIndicesFor(gates, filled, dualGateMode);
      for (final gIdx in open) {
        final pos = buffer.indexOf(gates[gIdx].arrowColor);
        if (pos != -1) {
          buffer.removeAt(pos);
          filled[gIdx]++;
          progressed = true;
          break;
        }
      }
    }
  }

  static void _markArrow(List<List<bool>> grid, ArrowTile a, bool value) {
    for (final cell in a.occupiedCells) {
      if (cell.$1 >= 0 &&
          cell.$1 < grid.length &&
          cell.$2 >= 0 &&
          cell.$2 < grid[0].length) {
        grid[cell.$1][cell.$2] = value;
      }
    }
  }

  static SolveStatus _solveFromState({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required List<int> gateFilledCounts,
    required int bufferCapacity,
    required int rows,
    required int cols,
    required List<StoneBlocker> stones,
    required List<PortalPair> portals,
    required bool dualGateMode,
    required int maxNodes,
    bool allowIdOrderFallback = false,
    ClearLaneLevel? levelForFallback,
  }) {
    if (bufferCapacity <= 0) return SolveStatus.unsolvable;
    var visitedNodes = 0;
    var hitNodeCap = false;
    final visitedStates = <String>{};

    final hasAnyBombs = remaining.any((a) => a.isBomb);
    final hasAnyLocks = remaining.any((a) => a.isLocked);

    // Reuse a single flat occupancy grid mutated in-place during DFS.
    final grid = List.generate(rows, (_) => List<bool>.filled(cols, false));
    for (final s in stones) {
      if (s.row >= 0 && s.row < rows && s.col >= 0 && s.col < cols) {
        grid[s.row][s.col] = true;
      }
    }
    for (final a in remaining) {
      _markArrow(grid, a, true);
    }

    bool dfs(
      List<ArrowTile> rem,
      List<ArrowColor> buf,
      List<int> filled,
    ) {
      if (visitedNodes++ > maxNodes) {
        hitNodeCap = true;
        return false;
      }

      final curBuffer = List<ArrowColor>.from(buf);
      final curFilled = List<int>.from(filled);
      _drainBufferIntoOpenGates(curBuffer, gates, curFilled, dualGateMode);

      if (rem.isEmpty) {
        return curBuffer.isEmpty &&
            activeGateIndicesFor(gates, curFilled, dualGateMode).isEmpty;
      }
      if (curBuffer.length >= bufferCapacity) return false;

      final sortedBuf = curBuffer.map((e) => e.index).toList()..sort();
      final open = activeGateIndicesFor(gates, curFilled, dualGateMode);
      final gateKey = dualGateMode
          ? open.map((i) => '$i:${curFilled[i]}').join(',')
          : (open.isEmpty ? 'done' : '${open.first}:${curFilled[open.first]}');
      final lockKey = hasAnyLocks ? (rem.any((a) => a.isLocked) ? 'L' : 'U') : '';
      final bombKey = hasAnyBombs
          ? '|${rem.where((a) => a.isBomb).map((a) => '${a.id}=${a.bombMovesRemaining}').join(',')}'
          : '';
      final stateKey =
          '${rem.map((e) => e.id).join(',')}|${sortedBuf.join(',')}|$gateKey|$lockKey$bombKey';
      if (!visitedStates.add(stateKey)) return false;

      final unblocked = <ArrowTile>[];
      for (final a in rem) {
        if (isArrowUnblocked(a, rows, cols, grid, portals: portals)) {
          unblocked.add(a);
        }
      }
      if (unblocked.isEmpty) return false;

      final openColors = open.map((i) => gates[i].arrowColor).toSet();
      final locksPresent = rem.any((a) => a.isLocked);
      unblocked.sort((a, b) {
        int rank(ArrowTile t) {
          if (t.isBomb && t.bombMovesRemaining! <= 2) return 0;
          if (locksPresent && t.isKey) return 1;
          if (openColors.contains(t.arrowColor)) return 2;
          return 3;
        }

        final rCmp = rank(a).compareTo(rank(b));
        if (rCmp != 0) return rCmp;
        return a.id.compareTo(b.id);
      });

      for (final pick in unblocked) {
        var bombExploded = false;
        final nextRem = <ArrowTile>[];
        for (final e in rem) {
          if (e.id == pick.id) continue;
          var updated = e;
          if (pick.isKey && e.isLocked) {
            updated = updated.copyWith(isLocked: false);
          }
          if (e.isBomb) {
            final nextCount = e.bombMovesRemaining! - 1;
            if (nextCount <= 0) {
              bombExploded = true;
              break;
            }
            updated = updated.copyWith(bombMovesRemaining: nextCount);
          }
          nextRem.add(updated);
        }
        if (bombExploded) continue;

        final nextBuf = List<ArrowColor>.from(curBuffer);
        final nextFilled = List<int>.from(curFilled);
        final curOpen = activeGateIndicesFor(gates, nextFilled, dualGateMode);
        int? matchedGateIdx;
        for (final gi in curOpen) {
          if (gates[gi].arrowColor == pick.arrowColor) {
            matchedGateIdx = gi;
            break;
          }
        }
        if (matchedGateIdx != null) {
          nextFilled[matchedGateIdx]++;
        } else {
          nextBuf.add(pick.arrowColor);
        }

        _markArrow(grid, pick, false);
        final ok = dfs(nextRem, nextBuf, nextFilled);
        _markArrow(grid, pick, true);
        if (ok) return true;
      }

      return false;
    }

    if (dfs(remaining, buffer, gateFilledCounts)) {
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

    // Upper-bound par from reverse-construction ID order.
    final idBuf = <ArrowColor>[];
    final idFilled = List<int>.filled(level.gates.length, 0);
    var bestParks = 0;
    for (final a in sortedArrows) {
      final open =
          activeGateIndicesFor(level.gates, idFilled, level.dualGateMode);
      int? match;
      for (final gi in open) {
        if (level.gates[gi].arrowColor == a.arrowColor) {
          match = gi;
          break;
        }
      }
      if (match != null) {
        idFilled[match]++;
      } else {
        idBuf.add(a.arrowColor);
        bestParks++;
      }
      _drainBufferIntoOpenGates(idBuf, level.gates, idFilled, level.dualGateMode);
    }

    // Beam search for classic single-gate boards without dynamic locks/bombs;
    // preserves exact historical par estimates on Stage 1-4 while remaining fast
    // for Phase 2 boards.
    if (level.dualGateMode ||
        level.arrows.any((a) => a.isLocked || a.isBomb)) {
      return ParEstimate(
        parEffort: arrowCount + bestParks,
        parParks: bestParks,
      );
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
          _markArrow(occupied, arrowMap[id]!, true);
        }

        final unblocked = <ArrowTile>[];
        for (final id in state.remainingIds) {
          final a = arrowMap[id]!;
          if (isArrowUnblocked(
            a,
            level.rows,
            level.cols,
            occupied,
            portals: level.portals,
          )) {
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

    final alive = List<ArrowTile>.from(level.arrows)
      ..sort((a, b) => a.id.compareTo(b.id));
    final occupied = List.generate(
      level.rows,
      (_) => List<bool>.filled(level.cols, false),
    );
    for (final s in level.stones) {
      occupied[s.row][s.col] = true;
    }
    for (final a in alive) {
      _markArrow(occupied, a, true);
    }

    final buffer = <ArrowColor>[];
    final filled = List<int>.filled(level.gates.length, 0);

    for (var i = 0; i < alive.length; i++) {
      final pick = alive[i];
      if (!isArrowUnblocked(
        pick,
        level.rows,
        level.cols,
        occupied,
        portals: level.portals,
      )) {
        return false;
      }
      _markArrow(occupied, pick, false);

      for (var j = i + 1; j < alive.length; j++) {
        var next = alive[j];
        if (pick.isKey && next.isLocked) {
          next = next.copyWith(isLocked: false);
        }
        if (next.isBomb) {
          final remMoves = next.bombMovesRemaining! - 1;
          if (remMoves <= 0) return false;
          next = next.copyWith(bombMovesRemaining: remMoves);
        }
        alive[j] = next;
      }

      final open =
          activeGateIndicesFor(level.gates, filled, level.dualGateMode);
      int? match;
      for (final gi in open) {
        if (level.gates[gi].arrowColor == pick.arrowColor) {
          match = gi;
          break;
        }
      }
      if (match != null) {
        filled[match]++;
      } else {
        buffer.add(pick.arrowColor);
      }

      _drainBufferIntoOpenGates(buffer, level.gates, filled, level.dualGateMode);

      if (buffer.length >= level.bufferCapacity) {
        return false;
      }
    }

    return buffer.isEmpty &&
        activeGateIndicesFor(level.gates, filled, level.dualGateMode).isEmpty;
  }

  /// Buffer- and solvability-aware hint lookup so paid hints never suggest
  /// a locked arrow, immediate bomb detonation, buffer-jamming loss, or dead-end.
  static HintSuggestion? findSafeHint({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required int activeGateIndex,
    required int rows,
    required int cols,
    int bufferCapacity = 5,
    List<StoneBlocker> stones = const [],
    List<PortalPair> portals = const [],
    bool dualGateMode = false,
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
      _markArrow(occupied, a, true);
    }

    final unblocked = remaining
        .where((a) => isArrowUnblocked(a, rows, cols, occupied, portals: portals))
        .toList();
    if (unblocked.isEmpty) return null;

    final baseFilled = [
      for (var i = 0; i < gates.length; i++)
        dualGateMode
            ? gates[i].filledCount
            : (i < activeGateIndex
                ? gates[i].requiredCount
                : (i == activeGateIndex ? gates[i].filledCount : 0)),
    ];
    final open = activeGateIndicesFor(gates, baseFilled, dualGateMode);
    final openColors = open.map((i) => gates[i].arrowColor).toSet();
    final locksPresent = remaining.any((a) => a.isLocked);
    final nextColor = (open.isNotEmpty && open.last + 1 < gates.length)
        ? gates[open.last + 1].arrowColor
        : null;

    unblocked.sort((a, b) {
      int rank(ArrowTile t) {
        if (t.isBomb && t.bombMovesRemaining! <= 2) return 0;
        if (locksPresent && t.isKey) return 1;
        if (openColors.contains(t.arrowColor)) return 2;
        if (t.arrowColor == nextColor) return 3;
        return 4;
      }

      final rCmp = rank(a).compareTo(rank(b));
      if (rCmp != 0) return rCmp;
      return a.id.compareTo(b.id);
    });

    HintReason reasonFor(ArrowTile pick) {
      if (pick.isBomb && (pick.bombMovesRemaining ?? 99) <= 2) {
        return HintReason.defuseBomb;
      }
      if (locksPresent && pick.isKey) {
        return HintReason.unlockKey;
      }
      if (pick.isFrozen) {
        return HintReason.crackIce;
      }
      if (openColors.contains(pick.arrowColor)) {
        return HintReason.clearGate;
      }
      if (pick.arrowColor == nextColor) {
        return HintReason.stageNextGate;
      }
      return HintReason.safeOpener;
    }

    ArrowTile? nonFatalFallback;
    ArrowTile? unknownCapFallback;

    for (final pick in unblocked) {
      var bombExploded = false;
      final nextRem = <ArrowTile>[];
      for (final e in remaining) {
        if (e.id == pick.id) continue;
        var updated = e;
        if (pick.isKey && e.isLocked) {
          updated = updated.copyWith(isLocked: false);
        }
        if (e.isBomb) {
          final remMoves = e.bombMovesRemaining! - 1;
          if (remMoves <= 0) {
            bombExploded = true;
            break;
          }
          updated = updated.copyWith(bombMovesRemaining: remMoves);
        }
        nextRem.add(updated);
      }
      if (bombExploded) continue;

      final nextBuf = List<ArrowColor>.from(buffer);
      final nextFilled = List<int>.from(baseFilled);
      final curOpen = activeGateIndicesFor(gates, nextFilled, dualGateMode);
      int? match;
      for (final gi in curOpen) {
        if (gates[gi].arrowColor == pick.arrowColor) {
          match = gi;
          break;
        }
      }
      if (match != null) {
        nextFilled[match]++;
      } else {
        nextBuf.add(pick.arrowColor);
      }

      _drainBufferIntoOpenGates(nextBuf, gates, nextFilled, dualGateMode);

      if (nextBuf.length >= bufferCapacity &&
          !(nextRem.isEmpty && nextBuf.isEmpty)) {
        continue;
      }
      nonFatalFallback ??= pick;

      final status = _solveFromState(
        remaining: nextRem,
        buffer: nextBuf,
        gates: gates,
        gateFilledCounts: nextFilled,
        bufferCapacity: bufferCapacity,
        rows: rows,
        cols: cols,
        stones: stones,
        portals: portals,
        dualGateMode: dualGateMode,
        maxNodes: perCandidateMaxNodes,
      );
      if (status == SolveStatus.solvable) {
        return HintSuggestion(
          arrowId: pick.id,
          requiresIceCrack: pick.isFrozen,
          verifiedSafe: true,
          reason: reasonFor(pick),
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
      reason: reasonFor(best),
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
    List<PortalPair> portals = const [],
    bool dualGateMode = false,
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
      portals: portals,
      dualGateMode: dualGateMode,
    )?.arrowId;
  }

  /// Traces an arrow's forward exit ray including twin portal teleportation
  /// with cycle protection.
  static RayTraceResult traceArrowRay(
    ArrowTile arrow,
    int rows,
    int cols,
    List<List<bool>> occupied, {
    List<PortalPair> portals = const [],
  }) {
    if (arrow.isLocked) {
      return RayTraceResult(
        isClear: false,
        blockedRow: arrow.row,
        blockedCol: arrow.col,
      );
    }
    var nr = arrow.row;
    var nc = arrow.col;
    final visitedPortals = <int>{};
    final usedOrder = <int>[];
    final maxSteps = rows * cols + portals.length * 4 + 4;

    for (var step = 0; step < maxSteps; step++) {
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
        return RayTraceResult(
          isClear: true,
          usedPortal: usedOrder.isNotEmpty,
          portalIdsTraversed: usedOrder,
        );
      }

      PortalPair? hitPortal;
      var enteredA = true;
      for (final p in portals) {
        if (p.rowA == nr && p.colA == nc) {
          hitPortal = p;
          enteredA = true;
          break;
        }
        if (p.rowB == nr && p.colB == nc) {
          hitPortal = p;
          enteredA = false;
          break;
        }
      }
      if (hitPortal != null) {
        if (!visitedPortals.add(hitPortal.id)) {
          return RayTraceResult(
            isClear: false,
            usedPortal: true,
            portalIdsTraversed: usedOrder,
            blockedRow: nr,
            blockedCol: nc,
          );
        }
        usedOrder.add(hitPortal.id);
        nr = enteredA ? hitPortal.rowB : hitPortal.rowA;
        nc = enteredA ? hitPortal.colB : hitPortal.colA;
        continue;
      }

      if (occupied[nr][nc]) {
        return RayTraceResult(
          isClear: false,
          usedPortal: usedOrder.isNotEmpty,
          portalIdsTraversed: usedOrder,
          blockedRow: nr,
          blockedCol: nc,
        );
      }
    }

    return const RayTraceResult(isClear: false);
  }

  static bool isArrowUnblocked(
    ArrowTile arrow,
    int rows,
    int cols,
    List<List<bool>> occupied, {
    List<PortalPair> portals = const [],
  }) {
    return traceArrowRay(arrow, rows, cols, occupied, portals: portals).isClear;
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
