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

    final seenTunnelIds = <int>{};
    for (final t in level.tunnels) {
      if (!seenTunnelIds.add(t.id)) {
        errors.add('Duplicate tunnel id: ${t.id}');
      }
      if (t.row < 0 || t.row >= level.rows || t.col < 0 || t.col >= level.cols) {
        errors.add('Tunnel ${t.id} out of bounds: (${t.row},${t.col})');
      }
      if (!occupied.add('${t.row},${t.col}')) {
        errors.add('Tunnel ${t.id} overlaps cell (${t.row},${t.col})');
      }
    }
    for (final t in level.tunnels) {
      if (t.spawnRow < 0 ||
          t.spawnRow >= level.rows ||
          t.spawnCol < 0 ||
          t.spawnCol >= level.cols) {
        errors.add('Tunnel ${t.id} exit mouth out of bounds: (${t.spawnRow},${t.spawnCol})');
      } else if (occupied.contains('${t.spawnRow},${t.spawnCol}')) {
        errors.add('Tunnel ${t.id} exit mouth blocked by fixed obstacle at (${t.spawnRow},${t.spawnCol})');
      }
    }

    final arrowCounts = <ArrowColor, int>{};
    final linkGroups = <int, List<ArrowTile>>{};
    var hasKey = false;
    var hasLocked = false;
    for (final a in level.arrows) {
      if (!seenIds.add(a.id)) {
        errors.add('Duplicate arrow id: ${a.id}');
      }
      if (a.length < 1 || a.length > 2) {
        errors.add('Arrow ${a.id} has invalid length: ${a.length}');
      }
      if (a.iceHitsRemaining < 0 || a.iceHitsRemaining > 2) {
        errors.add('Arrow ${a.id} has invalid iceHitsRemaining: ${a.iceHitsRemaining}');
      }
      if (a.isTurntable && a.length != 1) {
        errors.add('Turntable arrow ${a.id} must have length 1');
      }
      if (a.linkGroupId != null) {
        if (a.length != 1) {
          errors.add('Linked arrow ${a.id} must have length 1');
        }
        if (a.isTurntable) {
          errors.add('Arrow ${a.id} cannot be both linked and turntable');
        }
        linkGroups.putIfAbsent(a.linkGroupId!, () => []).add(a);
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

    for (final t in level.tunnels) {
      for (final q in t.queue) {
        if (!seenIds.add(q.id)) {
          errors.add('Duplicate queued arrow id: ${q.id} in tunnel ${t.id}');
        }
        if (q.length != 1) {
          errors.add('Queued arrow ${q.id} in tunnel ${t.id} must have length 1');
        }
        if (q.iceHitsRemaining < 0 || q.iceHitsRemaining > 2) {
          errors.add('Queued arrow ${q.id} has invalid iceHitsRemaining: ${q.iceHitsRemaining}');
        }
        if (q.isTurntable || q.isLinked || q.isKey || q.isLocked || q.isBomb) {
          errors.add('Queued arrow ${q.id} in tunnel ${t.id} must be a standard arrow');
        }
        if (q.row != t.spawnRow ||
            q.col != t.spawnCol ||
            q.direction != t.exitDirection) {
          errors.add('Queued arrow ${q.id} in tunnel ${t.id} must match tunnel mouth & exitDirection');
        }
        arrowCounts[q.arrowColor] = (arrowCounts[q.arrowColor] ?? 0) + 1;
      }
    }

    for (final entry in linkGroups.entries) {
      final members = entry.value;
      if (members.length != 2) {
        errors.add(
          'Link group ${entry.key} must have exactly 2 arrows (got ${members.length})',
        );
      } else {
        final dist = (members[0].row - members[1].row).abs() +
            (members[0].col - members[1].col).abs();
        if (dist != 1) {
          errors.add(
            'Link group ${entry.key} arrows must be orthogonally adjacent',
          );
        }
      }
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
    final totalArrows = level.totalArrowCount;
    if (totalGates != totalArrows) {
      errors.add(
        'Gate capacity ($totalGates) != arrow count ($totalArrows)',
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
    if (level.totalArrowCount == 0) {
      return level.gates.isEmpty ? SolveStatus.solvable : SolveStatus.unsolvable;
    }

    return _solveFromState(
      remaining: level.arrows,
      tunnels: level.tunnels,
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

  static int _countCompletedGates(List<ColorGate> gates, List<int> filled) {
    var count = 0;
    for (var i = 0; i < gates.length; i++) {
      if (filled[i] >= gates[i].requiredCount) count++;
    }
    return count;
  }

  static ArrowDirection _rotateDirCw(ArrowDirection dir, int times) {
    var d = dir;
    final steps = times % 4;
    for (var k = 0; k < steps; k++) {
      d = d.rotatedClockwise;
    }
    return d;
  }

  static List<List<ArrowTile>> _legalMoves(
    List<ArrowTile> rem,
    int rows,
    int cols,
    List<List<bool>> grid,
    List<PortalPair> portals,
  ) {
    final byLink = <int, List<ArrowTile>>{};
    for (final a in rem) {
      if (a.linkGroupId != null) {
        byLink.putIfAbsent(a.linkGroupId!, () => []).add(a);
      }
    }
    final seenLinks = <int>{};
    final moves = <List<ArrowTile>>[];
    for (final a in rem) {
      final gid = a.linkGroupId;
      if (gid == null) {
        if (isArrowUnblocked(a, rows, cols, grid, portals: portals)) {
          moves.add([a]);
        }
      } else if (seenLinks.add(gid)) {
        final pair = byLink[gid]!;
        if (pair.length == 2 &&
            isArrowUnblocked(pair[0], rows, cols, grid, portals: portals) &&
            isArrowUnblocked(pair[1], rows, cols, grid, portals: portals)) {
          pair.sort((x, y) => x.id.compareTo(y.id));
          moves.add(pair);
        }
      }
    }
    return moves;
  }

  static ({
    bool exploded,
    List<ArrowTile> nextRem,
    List<ArrowColor> nextBuf,
    List<int> nextFilled,
    int parksAdded,
    int gatesCompletedDelta,
  }) _applyMove({
    required List<ArrowTile> rem,
    required List<ArrowTile> move,
    required List<ArrowColor> buf,
    required List<int> filled,
    required List<ColorGate> gates,
    required bool dualGateMode,
  }) {
    final moveIds = move.map((m) => m.id).toSet();
    final unlockedKey = move.any((m) => m.isKey);
    final nextRem = <ArrowTile>[];
    for (final e in rem) {
      if (moveIds.contains(e.id)) continue;
      var updated = e;
      if (unlockedKey && e.isLocked) {
        updated = updated.copyWith(isLocked: false);
      }
      if (e.isBomb) {
        final nextCount = e.bombMovesRemaining! - 1;
        if (nextCount <= 0) {
          return (
            exploded: true,
            nextRem: const [],
            nextBuf: const [],
            nextFilled: const [],
            parksAdded: 0,
            gatesCompletedDelta: 0,
          );
        }
        updated = updated.copyWith(bombMovesRemaining: nextCount);
      }
      nextRem.add(updated);
    }

    final nextBuf = List<ArrowColor>.from(buf);
    final nextFilled = List<int>.from(filled);
    final prevCompleted = _countCompletedGates(gates, nextFilled);
    var parksAdded = 0;
    for (final pick in move) {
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
        parksAdded++;
      }
    }

    _drainBufferIntoOpenGates(nextBuf, gates, nextFilled, dualGateMode);
    final completedDelta = _countCompletedGates(gates, nextFilled) - prevCompleted;
    if (completedDelta > 0) {
      final rotSteps = completedDelta % 4;
      if (rotSteps > 0) {
        for (var i = 0; i < nextRem.length; i++) {
          final a = nextRem[i];
          if (a.isTurntable) {
            nextRem[i] = a.copyWith(direction: _rotateDirCw(a.direction, rotSteps));
          }
        }
      }
    }

    return (
      exploded: false,
      nextRem: nextRem,
      nextBuf: nextBuf,
      nextFilled: nextFilled,
      parksAdded: parksAdded,
      gatesCompletedDelta: completedDelta,
    );
  }

  static ({
    List<ArrowTile> nextRem,
    List<DispenserTunnel> nextTunnels,
    List<ArrowTile> dispensed,
  }) _dispenseTunnels(
    List<ArrowTile> rem,
    List<DispenserTunnel> tunnels,
    List<List<bool>> grid,
  ) {
    if (tunnels.isEmpty) {
      return (nextRem: rem, nextTunnels: tunnels, dispensed: const []);
    }
    List<ArrowTile>? nextRem;
    List<DispenserTunnel>? nextTunnels;
    final dispensed = <ArrowTile>[];
    final rows = grid.length;
    final cols = rows > 0 ? grid[0].length : 0;

    for (var i = 0; i < tunnels.length; i++) {
      final t = tunnels[i];
      if (t.queue.isEmpty) continue;
      if (t.spawnRow < 0 ||
          t.spawnRow >= rows ||
          t.spawnCol < 0 ||
          t.spawnCol >= cols) {
        continue;
      }
      if (grid[t.spawnRow][t.spawnCol]) continue;

      final spawned = t.queue.first.copyWith(
        row: t.spawnRow,
        col: t.spawnCol,
        direction: t.exitDirection,
      );
      nextRem ??= List<ArrowTile>.from(rem);
      nextTunnels ??= List<DispenserTunnel>.from(tunnels);
      nextRem.add(spawned);
      nextTunnels[i] = t.copyWith(queue: t.queue.sublist(1));
      grid[t.spawnRow][t.spawnCol] = true;
      dispensed.add(spawned);
    }

    return (
      nextRem: nextRem ?? rem,
      nextTunnels: nextTunnels ?? tunnels,
      dispensed: dispensed,
    );
  }

  /// Computes how many gates complete strictly BEFORE each arrow's move when
  /// cleared in ascending ID order (grouping linked pairs atomically and
  /// dispensing queued tunnel arrows whenever a mouth cell empties).
  /// Used by `LevelGenerator` to back-rotate turntable initial directions.
  static Map<int, int> gatesCompletedBeforeIdOrder(ClearLaneLevel level) {
    final occupied = List.generate(
      level.rows,
      (_) => List<bool>.filled(level.cols, false),
    );
    for (final s in level.stones) {
      if (s.row >= 0 && s.row < level.rows && s.col >= 0 && s.col < level.cols) {
        occupied[s.row][s.col] = true;
      }
    }
    for (final t in level.tunnels) {
      if (t.row >= 0 && t.row < level.rows && t.col >= 0 && t.col < level.cols) {
        occupied[t.row][t.col] = true;
      }
    }
    final alive = List<ArrowTile>.from(level.arrows);
    for (final a in alive) {
      _markArrow(occupied, a, true);
    }
    var tunnels = level.tunnels.map((t) => t.clone()).toList();
    final filled = List<int>.filled(level.gates.length, 0);
    final buf = <ArrowColor>[];
    final result = <int, int>{};
    var completedSoFar = 0;

    while (alive.isNotEmpty) {
      alive.sort((a, b) => a.id.compareTo(b.id));
      final first = alive.first;
      final move = first.linkGroupId == null
          ? [first]
          : (alive.where((a) => a.linkGroupId == first.linkGroupId).toList()
            ..sort((x, y) => x.id.compareTo(y.id)));
      final moveIds = move.map((m) => m.id).toSet();
      for (final m in move) {
        result[m.id] = completedSoFar;
        _markArrow(occupied, m, false);
      }
      alive.removeWhere((a) => moveIds.contains(a.id));

      final prev = _countCompletedGates(level.gates, filled);
      for (final m in move) {
        final open = activeGateIndicesFor(level.gates, filled, level.dualGateMode);
        int? match;
        for (final gi in open) {
          if (level.gates[gi].arrowColor == m.arrowColor) {
            match = gi;
            break;
          }
        }
        if (match != null) {
          filled[match]++;
        } else {
          buf.add(m.arrowColor);
        }
      }
      _drainBufferIntoOpenGates(buf, level.gates, filled, level.dualGateMode);
      completedSoFar += _countCompletedGates(level.gates, filled) - prev;

      if (tunnels.isNotEmpty) {
        final d = _dispenseTunnels(alive, tunnels, occupied);
        if (d.dispensed.isNotEmpty) {
          alive
            ..clear()
            ..addAll(d.nextRem);
          tunnels = d.nextTunnels;
        }
      }
    }
    return result;
  }

  static SolveStatus _solveFromState({
    required List<ArrowTile> remaining,
    List<DispenserTunnel> tunnels = const [],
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

    final allItems = [
      ...remaining,
      for (final t in tunnels) ...t.queue,
    ];
    final hasAnyBombs = allItems.any((a) => a.isBomb);
    final hasAnyLocks = allItems.any((a) => a.isLocked);
    final hasAnyTurntables = allItems.any((a) => a.isTurntable);
    final hasAnyTunnels = tunnels.isNotEmpty;

    // Reuse a single flat occupancy grid mutated in-place during DFS.
    final grid = List.generate(rows, (_) => List<bool>.filled(cols, false));
    for (final s in stones) {
      if (s.row >= 0 && s.row < rows && s.col >= 0 && s.col < cols) {
        grid[s.row][s.col] = true;
      }
    }
    for (final t in tunnels) {
      if (t.row >= 0 && t.row < rows && t.col >= 0 && t.col < cols) {
        grid[t.row][t.col] = true;
      }
    }
    for (final a in remaining) {
      _markArrow(grid, a, true);
    }

    bool dfs(
      List<ArrowTile> rem,
      List<DispenserTunnel> curTunnels,
      List<ArrowColor> buf,
      List<int> filled,
    ) {
      if (visitedNodes++ > maxNodes) {
        hitNodeCap = true;
        return false;
      }

      var curRem = rem;
      final curBuffer = List<ArrowColor>.from(buf);
      final curFilled = List<int>.from(filled);
      final prevCompleted = _countCompletedGates(gates, curFilled);
      _drainBufferIntoOpenGates(curBuffer, gates, curFilled, dualGateMode);
      final entryCompletedDelta =
          _countCompletedGates(gates, curFilled) - prevCompleted;
      if (entryCompletedDelta > 0 && hasAnyTurntables) {
        final steps = entryCompletedDelta % 4;
        if (steps > 0) {
          curRem = [
            for (final a in curRem)
              a.isTurntable
                  ? a.copyWith(direction: _rotateDirCw(a.direction, steps))
                  : a,
          ];
        }
      }

      final allTunnelsEmpty = curTunnels.every((t) => t.isEmpty);
      if (curRem.isEmpty && allTunnelsEmpty) {
        return curBuffer.isEmpty &&
            activeGateIndicesFor(gates, curFilled, dualGateMode).isEmpty;
      }
      if (curBuffer.length >= bufferCapacity) return false;

      final sortedBuf = curBuffer.map((e) => e.index).toList()..sort();
      final open = activeGateIndicesFor(gates, curFilled, dualGateMode);
      final gateKey = dualGateMode
          ? open.map((i) => '$i:${curFilled[i]}').join(',')
          : (open.isEmpty ? 'done' : '${open.first}:${curFilled[open.first]}');
      final lockKey = hasAnyLocks ? (curRem.any((a) => a.isLocked) ? 'L' : 'U') : '';
      final bombKey = hasAnyBombs
          ? '|${curRem.where((a) => a.isBomb).map((a) => '${a.id}=${a.bombMovesRemaining}').join(',')}'
          : '';
      final tunnelKey = hasAnyTunnels
          ? '|T:${curTunnels.map((t) => '${t.id}:${t.queue.length}').join(',')}'
          : '';
      final remKey = hasAnyTurntables
          ? curRem.map((e) => e.isTurntable ? '${e.id}:${e.direction.index}' : '${e.id}').join(',')
          : curRem.map((e) => e.id).join(',');
      final stateKey = '$remKey|${sortedBuf.join(',')}|$gateKey|$lockKey$bombKey$tunnelKey';
      if (!visitedStates.add(stateKey)) return false;

      final moves = _legalMoves(curRem, rows, cols, grid, portals);
      if (moves.isEmpty) return false;

      final openColors = open.map((i) => gates[i].arrowColor).toSet();
      final locksPresent = curRem.any((a) => a.isLocked);
      moves.sort((ma, mb) {
        int rank(List<ArrowTile> m) {
          if (m.any((t) => t.isBomb && t.bombMovesRemaining! <= 2)) return 0;
          if (locksPresent && m.any((t) => t.isKey)) return 1;
          if (m.every((t) => openColors.contains(t.arrowColor))) return 2;
          if (m.any((t) => openColors.contains(t.arrowColor))) return 3;
          return 4;
        }

        final rCmp = rank(ma).compareTo(rank(mb));
        if (rCmp != 0) return rCmp;
        return ma.first.id.compareTo(mb.first.id);
      });

      for (final move in moves) {
        final res = _applyMove(
          rem: curRem,
          move: move,
          buf: curBuffer,
          filled: curFilled,
          gates: gates,
          dualGateMode: dualGateMode,
        );
        if (res.exploded) continue;

        for (final m in move) {
          _markArrow(grid, m, false);
        }
        final disp = hasAnyTunnels
            ? _dispenseTunnels(res.nextRem, curTunnels, grid)
            : (nextRem: res.nextRem, nextTunnels: curTunnels, dispensed: const <ArrowTile>[]);
        final ok = dfs(disp.nextRem, disp.nextTunnels, res.nextBuf, res.nextFilled);
        for (final d in disp.dispensed) {
          _markArrow(grid, d, false);
        }
        for (final m in move) {
          _markArrow(grid, m, true);
        }
        if (ok) return true;
      }

      return false;
    }

    if (dfs(remaining, tunnels, buffer, gateFilledCounts)) {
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
    final arrowCount = level.totalArrowCount;
    if (arrowCount == 0) {
      return const ParEstimate(parEffort: 0, parParks: 0);
    }

    final sortedArrows = List<ArrowTile>.from(level.arrows)
      ..sort((a, b) => a.id.compareTo(b.id));
    final arrowMap = <int, ArrowTile>{
      for (final a in sortedArrows) a.id: a,
    };

    // Upper-bound par from reverse-construction ID order (respects linked pairs, turntables & tunnels).
    final idSim = _simulateIdExitOrder(level);
    var bestParks = idSim.parks;

    // Beam search for classic single-gate boards without dynamic locks/bombs/links/turntables/tunnels;
    // preserves exact historical par estimates on Stage 1-4 while remaining fast
    // for Phase 2 boards.
    if (level.dualGateMode ||
        level.tunnels.isNotEmpty ||
        level.arrows.any((a) => a.isLocked || a.isBomb || a.isLinked || a.isTurntable)) {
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

  static ({bool ok, int parks}) _simulateIdExitOrder(ClearLaneLevel level) {
    if (level.totalArrowCount == 0) {
      return (ok: level.gates.isEmpty, parks: 0);
    }

    var alive = List<ArrowTile>.from(level.arrows)
      ..sort((a, b) => a.id.compareTo(b.id));
    final occupied = List.generate(
      level.rows,
      (_) => List<bool>.filled(level.cols, false),
    );
    for (final s in level.stones) {
      occupied[s.row][s.col] = true;
    }
    for (final t in level.tunnels) {
      occupied[t.row][t.col] = true;
    }
    for (final a in alive) {
      _markArrow(occupied, a, true);
    }
    var tunnels = level.tunnels.map((t) => t.clone()).toList();

    var buffer = <ArrowColor>[];
    var filled = List<int>.filled(level.gates.length, 0);
    var totalParks = 0;

    while (alive.isNotEmpty) {
      alive.sort((a, b) => a.id.compareTo(b.id));
      final first = alive.first;
      final move = first.linkGroupId == null
          ? [first]
          : (alive
              .where((a) => a.linkGroupId == first.linkGroupId)
              .toList()
            ..sort((x, y) => x.id.compareTo(y.id)));

      if (move.any((m) => !isArrowUnblocked(
            m,
            level.rows,
            level.cols,
            occupied,
            portals: level.portals,
          ))) {
        return (ok: false, parks: totalParks);
      }

      for (final m in move) {
        _markArrow(occupied, m, false);
      }

      final res = _applyMove(
        rem: alive,
        move: move,
        buf: buffer,
        filled: filled,
        gates: level.gates,
        dualGateMode: level.dualGateMode,
      );
      if (res.exploded) return (ok: false, parks: totalParks);
      alive = res.nextRem;
      buffer = res.nextBuf;
      filled = res.nextFilled;
      totalParks += res.parksAdded;

      if (tunnels.isNotEmpty) {
        final d = _dispenseTunnels(alive, tunnels, occupied);
        alive = d.nextRem;
        tunnels = d.nextTunnels;
      }

      final doneAll = alive.isEmpty && tunnels.every((t) => t.isEmpty);
      if (buffer.length >= level.bufferCapacity && !(doneAll && buffer.isEmpty)) {
        return (ok: false, parks: totalParks);
      }
    }

    final ok = tunnels.every((t) => t.isEmpty) &&
        buffer.isEmpty &&
        activeGateIndicesFor(level.gates, filled, level.dualGateMode).isEmpty;
    return (ok: ok, parks: totalParks);
  }

  static bool _verifyIdExitOrder(ClearLaneLevel level) =>
      _simulateIdExitOrder(level).ok;

  /// Exposed for generator self-verification so Stage 11–14 boards prove exact solvability.
  static bool verifyIdExitOrder(ClearLaneLevel level) =>
      _verifyIdExitOrder(level);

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
    List<DispenserTunnel> tunnels = const [],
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
    for (final t in tunnels) {
      if (t.row >= 0 && t.row < rows && t.col >= 0 && t.col < cols) {
        occupied[t.row][t.col] = true;
      }
    }
    for (final a in remaining) {
      _markArrow(occupied, a, true);
    }

    final moves = _legalMoves(remaining, rows, cols, occupied, portals);
    if (moves.isEmpty) return null;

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

    moves.sort((ma, mb) {
      int rank(List<ArrowTile> m) {
        if (m.any((t) => t.isBomb && t.bombMovesRemaining! <= 2)) return 0;
        if (locksPresent && m.any((t) => t.isKey)) return 1;
        if (m.every((t) => openColors.contains(t.arrowColor))) return 2;
        if (m.any((t) => openColors.contains(t.arrowColor))) return 3;
        if (m.any((t) => t.arrowColor == nextColor)) return 4;
        return 5;
      }

      final rCmp = rank(ma).compareTo(rank(mb));
      if (rCmp != 0) return rCmp;
      return ma.first.id.compareTo(mb.first.id);
    });

    HintReason reasonFor(List<ArrowTile> move) {
      if (move.any((p) => p.isBomb && (p.bombMovesRemaining ?? 99) <= 2)) {
        return HintReason.defuseBomb;
      }
      if (locksPresent && move.any((p) => p.isKey)) {
        return HintReason.unlockKey;
      }
      if (move.any((p) => p.isFrozen)) {
        return HintReason.crackIce;
      }
      if (move.any((p) => openColors.contains(p.arrowColor))) {
        return HintReason.clearGate;
      }
      if (move.any((p) => p.arrowColor == nextColor)) {
        return HintReason.stageNextGate;
      }
      return HintReason.safeOpener;
    }

    List<ArrowTile>? nonFatalFallback;
    List<ArrowTile>? unknownCapFallback;

    for (final move in moves) {
      final res = _applyMove(
        rem: remaining,
        move: move,
        buf: buffer,
        filled: baseFilled,
        gates: gates,
        dualGateMode: dualGateMode,
      );
      if (res.exploded) continue;

      for (final m in move) {
        _markArrow(occupied, m, false);
      }
      final disp = tunnels.isNotEmpty
          ? _dispenseTunnels(res.nextRem, tunnels, occupied)
          : (nextRem: res.nextRem, nextTunnels: tunnels, dispensed: const <ArrowTile>[]);

      final allDone = disp.nextRem.isEmpty && disp.nextTunnels.every((t) => t.isEmpty);
      if (res.nextBuf.length >= bufferCapacity &&
          !(allDone && res.nextBuf.isEmpty)) {
        for (final d in disp.dispensed) {
          _markArrow(occupied, d, false);
        }
        for (final m in move) {
          _markArrow(occupied, m, true);
        }
        continue;
      }
      nonFatalFallback ??= move;

      final status = _solveFromState(
        remaining: disp.nextRem,
        tunnels: disp.nextTunnels,
        buffer: res.nextBuf,
        gates: gates,
        gateFilledCounts: res.nextFilled,
        bufferCapacity: bufferCapacity,
        rows: rows,
        cols: cols,
        stones: stones,
        portals: portals,
        dualGateMode: dualGateMode,
        maxNodes: perCandidateMaxNodes,
      );
      for (final d in disp.dispensed) {
        _markArrow(occupied, d, false);
      }
      for (final m in move) {
        _markArrow(occupied, m, true);
      }
      if (status == SolveStatus.solvable) {
        return HintSuggestion(
          arrowId: move.first.id,
          requiresIceCrack: move.any((m) => m.isFrozen),
          verifiedSafe: true,
          reason: reasonFor(move),
        );
      }
      if (status == SolveStatus.unknownNodeCap) {
        unknownCapFallback ??= move;
      }
    }

    final best = unknownCapFallback ?? nonFatalFallback ?? moves.first;
    return HintSuggestion(
      arrowId: best.first.id,
      requiresIceCrack: best.any((m) => m.isFrozen),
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
    List<DispenserTunnel> tunnels = const [],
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
      tunnels: tunnels,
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
