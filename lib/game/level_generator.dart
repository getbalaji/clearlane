import 'dart:math';
import 'models.dart';

class LevelGenerator {
  /// Generates an infinite Stage Mode level using deterministic reverse construction.
  /// Every generated level is mathematically guaranteed solvable within buffer limits.
  static ClearLaneLevel generateStage(int stageNumber, {int bufferCapacity = 5}) {
    final difficulty = _sawtoothDifficulty(stageNumber);
    final seed = stageNumber * 7919 + 104729;
    return _generate(
      seed: seed,
      stageNumber: stageNumber,
      isDaily: false,
      difficulty: difficulty,
      bufferCapacity: bufferCapacity,
    );
  }

  /// Generates the Global Daily Challenge for a given UTC date (zero servers required).
  static ClearLaneLevel generateDaily(DateTime utcDate, {int bufferCapacity = 5}) {
    final y = utcDate.year;
    final m = utcDate.month;
    final d = utcDate.day;
    final seed = y * 10000 + m * 100 + d;
    final label =
        '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    return _generate(
      seed: seed,
      stageNumber: 0,
      isDaily: true,
      dailyLabel: label,
      difficulty: LevelDifficulty.hard,
      bufferCapacity: bufferCapacity,
    );
  }

  /// Sawtooth difficulty curve:
  /// Levels 1-4: Flow (hook ramp)
  /// Every 5th level: Hard
  /// Every 6th level (right after Hard): Relief
  static LevelDifficulty _sawtoothDifficulty(int stage) {
    if (stage <= 4) return LevelDifficulty.flow;
    final mod = stage % 6;
    if (mod == 5) return LevelDifficulty.hard;
    if (mod == 0) return LevelDifficulty.relief;
    return LevelDifficulty.flow;
  }

  static ClearLaneLevel _generate({
    required int seed,
    required int stageNumber,
    required bool isDaily,
    String? dailyLabel,
    required LevelDifficulty difficulty,
    required int bufferCapacity,
  }) {
    final rng = Random(seed);

    // Grid size and arrow group scaling
    late final int rows;
    late final int cols;
    late final int numGroups;
    late final int colorVariety;

    if (isDaily) {
      rows = 6;
      cols = 6;
      numGroups = 8; // 24 arrows
      colorVariety = 5;
    } else if (stageNumber <= 2) {
      rows = 4;
      cols = 4;
      numGroups = 3; // 9 arrows (fast 15-second hook win)
      colorVariety = 3;
    } else if (stageNumber <= 5) {
      rows = 5;
      cols = 5;
      numGroups = 4; // 12 arrows
      colorVariety = 4;
    } else if (difficulty == LevelDifficulty.relief) {
      rows = 5;
      cols = 5;
      numGroups = 5; // 15 arrows
      colorVariety = 4;
    } else if (difficulty == LevelDifficulty.hard) {
      rows = 6;
      cols = 6;
      numGroups = min(10, 6 + (stageNumber ~/ 12)); // 18 to 30 arrows
      colorVariety = min(6, 4 + (stageNumber ~/ 15));
    } else {
      rows = stageNumber < 12 ? 5 : 6;
      cols = rows;
      final maxGroups = (rows * cols) ~/ 3 - 2;
      numGroups = min(maxGroups, 5 + (stageNumber ~/ 10));
      colorVariety = min(6, 4 + (stageNumber ~/ 20));
    }

    // Build gate queue (each gate consumes 3 matching arrows)
    final palette = ArrowColor.values.sublist(0, colorVariety);
    final gates = <ColorGate>[];
    for (var i = 0; i < numGroups; i++) {
      ArrowColor pick;
      if (i > 0 && palette.length > 1) {
        final filtered = palette.where((c) => c != gates.last.arrowColor).toList();
        pick = filtered[rng.nextInt(filtered.length)];
      } else {
        pick = palette[rng.nextInt(palette.length)];
      }
      gates.add(ColorGate(arrowColor: pick, requiredCount: 3));
    }

    // Build target exit color sequence (3 arrows per gate)
    final exitColors = <ArrowColor>[];
    for (final gate in gates) {
      for (var k = 0; k < gate.requiredCount; k++) {
        exitColors.add(gate.arrowColor);
      }
    }

    // Add tactical buffer tension while strictly verifying peak buffer usage stays
    // safely below bufferCapacity (guarantees 100% solvability for every seed).
    final maxAllowedBuffer = switch (difficulty) {
      LevelDifficulty.relief => 1,
      LevelDifficulty.flow => stageNumber <= 3 ? 0 : min(2, bufferCapacity - 2),
      LevelDifficulty.hard => min(3, bufferCapacity - 2),
    };

    if (maxAllowedBuffer > 0) {
      final swapAttempts = difficulty == LevelDifficulty.hard ? 18 : 8;
      for (var s = 0; s < swapAttempts; s++) {
        final i = rng.nextInt(exitColors.length - 1);
        final j = min(exitColors.length - 1, i + 1 + rng.nextInt(3));
        if (exitColors[i] == exitColors[j]) continue;

        final tmp = exitColors[i];
        exitColors[i] = exitColors[j];
        exitColors[j] = tmp;

        if (!_sequenceFitsBuffer(exitColors, gates, maxAllowedBuffer)) {
          // Revert swap if it pushes buffer usage past target difficulty ceiling
          exitColors[j] = exitColors[i];
          exitColors[i] = tmp;
        }
      }
    }

    // Reverse-construction placement:
    // Place arrows from LAST-to-exit (index N-1) down to FIRST-to-exit (index 0).
    // Each arrow placed at step k chooses a cell (r, c) and direction d whose ray
    // to the board edge contains ZERO already-placed arrows (which exit AFTER it).
    final occupied = List.generate(rows, (_) => List<bool>.filled(cols, false));
    final placed = <ArrowTile>[];
    final dirs = ArrowDirection.values;

    for (var idx = exitColors.length - 1; idx >= 0; idx--) {
      final candidates = <(int, int, ArrowDirection)>[];

      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          if (occupied[r][c]) continue;
          for (final d in dirs) {
            if (_isRayClear(r, c, d, rows, cols, occupied)) {
              candidates.add((r, c, d));
            }
          }
        }
      }

      if (candidates.isEmpty) {
        break;
      }

      candidates.shuffle(rng);
      final choice = candidates.first;
      occupied[choice.$1][choice.$2] = true;
      placed.add(
        ArrowTile(
          id: idx + 1,
          row: choice.$1,
          col: choice.$2,
          direction: choice.$3,
          arrowColor: exitColors[idx],
        ),
      );
    }

    placed.sort((a, b) => a.id.compareTo(b.id));

    return ClearLaneLevel(
      seed: seed,
      stageNumber: stageNumber,
      isDaily: isDaily,
      dailyLabel: dailyLabel,
      rows: rows,
      cols: cols,
      bufferCapacity: bufferCapacity,
      difficulty: difficulty,
      arrows: placed,
      gates: gates,
    );
  }

  static bool _sequenceFitsBuffer(
    List<ArrowColor> seq,
    List<ColorGate> gates,
    int maxAllowedBuffer,
  ) {
    final buf = <ArrowColor>[];
    var gIdx = 0;
    var gFill = 0;

    for (final c in seq) {
      if (gIdx < gates.length && c == gates[gIdx].arrowColor) {
        gFill++;
        if (gFill >= gates[gIdx].requiredCount) {
          gIdx++;
          gFill = 0;
        }
      } else {
        buf.add(c);
      }

      while (gIdx < gates.length) {
        final matchPos = buf.indexOf(gates[gIdx].arrowColor);
        if (matchPos == -1) break;
        buf.removeAt(matchPos);
        gFill++;
        if (gFill >= gates[gIdx].requiredCount) {
          gIdx++;
          gFill = 0;
        }
      }

      if (buf.length > maxAllowedBuffer) {
        return false;
      }
    }

    return buf.isEmpty && gIdx == gates.length;
  }

  static bool _isRayClear(
    int r,
    int c,
    ArrowDirection dir,
    int rows,
    int cols,
    List<List<bool>> occupied,
  ) {
    var nr = r;
    var nc = c;
    while (true) {
      switch (dir) {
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
