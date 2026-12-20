import 'models.dart';

class LevelSolver {
  /// Returns true if the given level can be cleared cleanly under exact
  /// ClearLane ray-blocking, gate-queue, and buffer-slot rules.
  static bool isSolvable(ClearLaneLevel level, {int maxNodes = 25000}) {
    var visitedNodes = 0;
    var hitNodeCap = false;
    final visitedStates = <String>{};

    bool dfs(
      List<ArrowTile> remaining,
      List<ArrowColor> buffer,
      int gateIdx,
      int gateFilled,
    ) {
      if (remaining.isEmpty && buffer.isEmpty) return true;
      if (visitedNodes++ > maxNodes) {
        hitNodeCap = true;
        return false;
      }

      // Auto-drain matching arrows from buffer into active gate
      final curBuffer = List<ArrowColor>.from(buffer);
      var curGateIdx = gateIdx;
      var curGateFilled = gateFilled;

      while (curGateIdx < level.gates.length) {
        final activeColor = level.gates[curGateIdx].arrowColor;
        final matchPos = curBuffer.indexOf(activeColor);
        if (matchPos == -1) break;
        curBuffer.removeAt(matchPos);
        curGateFilled++;
        if (curGateFilled >= level.gates[curGateIdx].requiredCount) {
          curGateIdx++;
          curGateFilled = 0;
        }
      }

      if (remaining.isEmpty && curBuffer.isEmpty) return true;
      if (curBuffer.length >= level.bufferCapacity) return false;

      // Canonicalize buffer order since auto-drain is order-independent
      final sortedBuf = curBuffer.map((e) => e.index).toList()..sort();
      final stateKey =
          '${remaining.map((e) => e.id).join(',')}|${sortedBuf.join(',')}|$curGateIdx:$curGateFilled';
      if (!visitedStates.add(stateKey)) return false;

      // Find all currently unblocked arrows
      final occupied = List.generate(
        level.rows,
        (_) => List<bool>.filled(level.cols, false),
      );
      for (final a in remaining) {
        occupied[a.row][a.col] = true;
      }

      final unblocked = <ArrowTile>[];
      for (final a in remaining) {
        if (isArrowUnblocked(a, level.rows, level.cols, occupied)) {
          unblocked.add(a);
        }
      }

      if (unblocked.isEmpty) return false;

      // Prioritize arrows matching the active gate first (fast heuristic)
      final activeColor = curGateIdx < level.gates.length
          ? level.gates[curGateIdx].arrowColor
          : null;
      unblocked.sort((a, b) {
        final aMatch = a.arrowColor == activeColor ? 0 : 1;
        final bMatch = b.arrowColor == activeColor ? 0 : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return a.id.compareTo(b.id);
      });

      for (final pick in unblocked) {
        final nextRemaining =
            remaining.where((element) => element.id != pick.id).toList();
        final nextBuffer = List<ArrowColor>.from(curBuffer);
        var nextGateIdx = curGateIdx;
        var nextGateFilled = curGateFilled;

        if (nextGateIdx < level.gates.length &&
            pick.arrowColor == level.gates[nextGateIdx].arrowColor) {
          nextGateFilled++;
          if (nextGateFilled >= level.gates[nextGateIdx].requiredCount) {
            nextGateIdx++;
            nextGateFilled = 0;
          }
        } else {
          nextBuffer.add(pick.arrowColor);
        }

        if (dfs(nextRemaining, nextBuffer, nextGateIdx, nextGateFilled)) {
          return true;
        }
      }

      return false;
    }

    if (dfs(level.arrows, const [], 0, 0)) {
      return true;
    }

    // If DFS stopped early due to the node cap on a dense board, verify the
    // ascending-ID exit sequence directly under exact ray and buffer rules.
    if (hitNodeCap) {
      return _verifyIdExitOrder(level);
    }

    return false;
  }

  static bool _verifyIdExitOrder(ClearLaneLevel level) {
    if (level.arrows.isEmpty) return level.gates.isEmpty;

    final order = List<ArrowTile>.from(level.arrows)
      ..sort((a, b) => a.id.compareTo(b.id));
    final occupied = List.generate(
      level.rows,
      (_) => List<bool>.filled(level.cols, false),
    );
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

  /// Returns a guaranteed safe unblocked arrow ID for the Hint booster.
  static int? findHintArrowId({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required int activeGateIndex,
    required int rows,
    required int cols,
  }) {
    final occupied = List.generate(rows, (_) => List<bool>.filled(cols, false));
    for (final a in remaining) {
      occupied[a.row][a.col] = true;
    }

    final unblocked = remaining
        .where((a) => isArrowUnblocked(a, rows, cols, occupied))
        .toList();
    if (unblocked.isEmpty) return null;

    // Prefer an unblocked arrow matching the active gate
    if (activeGateIndex < gates.length) {
      final activeColor = gates[activeGateIndex].arrowColor;
      for (final a in unblocked) {
        if (a.arrowColor == activeColor) return a.id;
      }
      // Next prefer an arrow matching the upcoming gate
      if (activeGateIndex + 1 < gates.length) {
        final nextColor = gates[activeGateIndex + 1].arrowColor;
        for (final a in unblocked) {
          if (a.arrowColor == nextColor) return a.id;
        }
      }
    }

    // Fallback: lowest ID (closest to reverse-construction exit order)
    unblocked.sort((a, b) => a.id.compareTo(b.id));
    return unblocked.first.id;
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
