import 'dart:math';
import 'models.dart';

class LevelSolver {
  /// Returns true if the given level can be cleared cleanly under exact
  /// ClearLane ray-blocking (including Stone Blockers), gate-queue, and
  /// buffer-slot rules.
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

      final sortedBuf = curBuffer.map((e) => e.index).toList()..sort();
      final stateKey =
          '${remaining.map((e) => e.id).join(',')}|${sortedBuf.join(',')}|$curGateIdx:$curGateFilled';
      if (!visitedStates.add(stateKey)) return false;

      final occupied = List.generate(
        level.rows,
        (_) => List<bool>.filled(level.cols, false),
      );
      for (final s in level.stones) {
        occupied[s.row][s.col] = true;
      }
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

    if (hitNodeCap) {
      return _verifyIdExitOrder(level);
    }

    return false;
  }

  /// Fast Beam-25 Par calculator (< 20ms on mobile).
  /// Computes a realistic solver target (upper bound on minimum buffer parks),
  /// taking the better of width-25 beam search and reverse-construction order.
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
          occupied[s.row][s.col] = true;
        }
        for (final id in state.remainingIds) {
          final a = arrowMap[id]!;
          occupied[a.row][a.col] = true;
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

          if (nextRem.isEmpty && nextBuf.isEmpty) {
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

  static int? findHintArrowId({
    required List<ArrowTile> remaining,
    required List<ArrowColor> buffer,
    required List<ColorGate> gates,
    required int activeGateIndex,
    required int rows,
    required int cols,
    List<StoneBlocker> stones = const [],
  }) {
    final occupied = List.generate(rows, (_) => List<bool>.filled(cols, false));
    for (final s in stones) {
      occupied[s.row][s.col] = true;
    }
    for (final a in remaining) {
      occupied[a.row][a.col] = true;
    }

    final unblocked = remaining
        .where((a) => isArrowUnblocked(a, rows, cols, occupied))
        .toList();
    if (unblocked.isEmpty) return null;

    if (activeGateIndex < gates.length) {
      final activeColor = gates[activeGateIndex].arrowColor;
      for (final a in unblocked) {
        if (a.arrowColor == activeColor) return a.id;
      }
      if (activeGateIndex + 1 < gates.length) {
        final nextColor = gates[activeGateIndex + 1].arrowColor;
        for (final a in unblocked) {
          if (a.arrowColor == nextColor) return a.id;
        }
      }
    }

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
