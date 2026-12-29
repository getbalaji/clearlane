import 'dart:math';
import 'models.dart';

class LevelGenerator {
  /// Generates an infinite Stage/Level board using deterministic reverse
  /// construction with blocking-bias placement, variable gate sizes,
  /// Milestone 4 board mechanics (Stone Blockers, Mystery `?` Arrows, and
  /// Ice 2-Tap Arrows), and a greedy-bot difficulty filter.
  ///
  /// [stageNumber] represents the global level number (1, 2, 3, ...), mapped
  /// internally as 10 levels per Stage (Stage 1 = L1–10, Stage 2 = L11–20, ...).
  static ClearLaneLevel generateStage(int stageNumber, {int bufferCapacity = 5}) {
    final safeLevel = max(1, stageNumber);
    final stageIndex = (safeLevel - 1) ~/ 10 + 1;
    final levelInStage = (safeLevel - 1) % 10 + 1;

    final difficulty = _stageSawtoothDifficulty(stageIndex, levelInStage);
    final isSprintSlot = stageIndex >= 2 && levelInStage == 5;
    final isBossSlot = levelInStage == 10;
    final baseSeed = safeLevel * 7919 + 104729;

    return _generateWithFilter(
      baseSeed: baseSeed,
      stageNumber: safeLevel,
      stageIndex: stageIndex,
      levelInStage: levelInStage,
      isDaily: false,
      isSprintSlot: isSprintSlot,
      isBossSlot: isBossSlot,
      difficulty: difficulty,
      bufferCapacity: bufferCapacity,
    );
  }

  /// Generates the Global Daily Challenge for a given UTC date (no server needed).
  /// Pass [bufferCapacity]: 4 from UI when ready to enable the "Tight Dock" modifier.
  static ClearLaneLevel generateDaily(DateTime utcDate, {int bufferCapacity = 5}) {
    final y = utcDate.year;
    final m = utcDate.month;
    final d = utcDate.day;
    final baseSeed = y * 10000 + m * 100 + d;
    final label = '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

    return _generateWithFilter(
      baseSeed: baseSeed,
      stageNumber: 0,
      stageIndex: 4,
      levelInStage: 9,
      isDaily: true,
      isSprintSlot: false,
      isBossSlot: false,
      dailyLabel: label,
      difficulty: LevelDifficulty.hard,
      bufferCapacity: bufferCapacity,
    );
  }

  /// 10-Level Sawtooth Beat Sheet inside every Stage:
  /// L1–3: Flow | L4: Relief | L5: Sprint (Flow in S1)
  /// L6: Relief | L7–8: Tight Flow | L9: Hard | L10: Boss (Hard)
  static LevelDifficulty _stageSawtoothDifficulty(int stage, int levelInStage) {
    if (stage == 1 && levelInStage <= 3) return LevelDifficulty.flow;
    if (levelInStage == 4 || levelInStage == 6) return LevelDifficulty.relief;
    if (levelInStage == 5) return LevelDifficulty.flow;
    if (levelInStage == 9 || levelInStage == 10) return LevelDifficulty.hard;
    return LevelDifficulty.flow;
  }

  /// Determines which Milestone 4 board mechanics activate for a stage/level.
  /// Stage 1: Pure arrows | Stage 2: Stone | Stage 3: Mystery (+ Stone L3-10) |
  /// Stage 4: Ice (+ Stone/Mystery L3-10) | Stage 5+: Rotating Stone/Mystery/Ice.
  static ({bool stone, bool mystery, bool ice}) _activeM4Mechanics({
    required int stageIndex,
    required int levelInStage,
    required bool isDaily,
    required int seed,
  }) {
    if (isDaily) {
      return switch (seed.abs() % 3) {
        0 => (stone: true, mystery: false, ice: true),
        1 => (stone: true, mystery: true, ice: false),
        _ => (stone: false, mystery: true, ice: true),
      };
    }
    if (stageIndex <= 1) {
      return (stone: false, mystery: false, ice: false);
    }
    if (stageIndex == 2) {
      return (stone: true, mystery: false, ice: false);
    }
    if (stageIndex == 3) {
      return (stone: levelInStage > 2, mystery: true, ice: false);
    }
    if (stageIndex == 4) {
      if (levelInStage <= 2) {
        return (stone: false, mystery: false, ice: true);
      }
      return levelInStage.isOdd
          ? (stone: true, mystery: false, ice: true)
          : (stone: false, mystery: true, ice: true);
    }
    // Stage 5+: Rich rotating combinations of Stone, Mystery `?`, and Ice
    return switch ((stageIndex - 5) % 4) {
      0 => (stone: true, mystery: false, ice: true),
      1 => (stone: false, mystery: true, ice: true),
      2 => (stone: true, mystery: true, ice: false),
      _ => (stone: true, mystery: true, ice: true),
    };
  }

  static ClearLaneLevel _generateWithFilter({
    required int baseSeed,
    required int stageNumber,
    required int stageIndex,
    required int levelInStage,
    required bool isDaily,
    required bool isSprintSlot,
    required bool isBossSlot,
    String? dailyLabel,
    required LevelDifficulty difficulty,
    required int bufferCapacity,
  }) {
    final isOnboarding = !isDaily && stageIndex == 1 && levelInStage <= 3;

    // Spin up multiple deterministic seeds and pick the one that trips a
    // naive greedy bot most often while remaining reverse-solvable.
    final candidateCount = isOnboarding
        ? 1
        : (difficulty == LevelDifficulty.relief
            ? 1
            : (difficulty == LevelDifficulty.hard || isDaily ? 6 : 3));

    ClearLaneLevel? bestLevel;
    var bestBotWinRate = 2.0;

    for (var offset = 0; offset < candidateCount; offset++) {
      final candidateSeed = baseSeed + offset * 131;
      final candidate = _buildSingleLevel(
        seed: candidateSeed,
        stageNumber: stageNumber,
        stageIndex: stageIndex,
        levelInStage: levelInStage,
        isDaily: isDaily,
        isSprintSlot: isSprintSlot,
        isBossSlot: isBossSlot,
        isOnboarding: isOnboarding,
        dailyLabel: dailyLabel,
        difficulty: difficulty,
        bufferCapacity: bufferCapacity,
      );

      if (candidateCount == 1) return candidate;

      final winRate = _greedyBotWinRate(
        candidate,
        trials: 24,
        seed: baseSeed + offset * 37,
      );
      if (winRate < bestBotWinRate) {
        bestBotWinRate = winRate;
        bestLevel = candidate;
        if (winRate == 0.0) break; // Strong thinker puzzle found
      }
    }

    return bestLevel!;
  }

  static ClearLaneLevel _buildSingleLevel({
    required int seed,
    required int stageNumber,
    required int stageIndex,
    required int levelInStage,
    required bool isDaily,
    required bool isSprintSlot,
    required bool isBossSlot,
    required bool isOnboarding,
    String? dailyLabel,
    required LevelDifficulty difficulty,
    required int bufferCapacity,
  }) {
    final rng = Random(seed);
    final mech = _activeM4Mechanics(
      stageIndex: stageIndex,
      levelInStage: levelInStage,
      isDaily: isDaily,
      seed: seed,
    );

    late final int rows;
    late final int cols;
    late int targetArrows;
    late final int colorVariety;
    late final List<int> gateChoices;

    if (isDaily) {
      rows = 6;
      cols = 6;
      targetArrows = 28;
      colorVariety = 5;
      gateChoices = const [2, 3, 4];
    } else if (stageIndex == 1 && levelInStage <= 2) {
      rows = 4;
      cols = 4;
      targetArrows = 12; // 75% density
      colorVariety = 3;
      gateChoices = const [3];
    } else if (stageIndex == 1 && levelInStage == 4) {
      // Explicit Stage 1 Relief breather (14 arrows vs 18 on L3/L5)
      rows = 5;
      cols = 5;
      targetArrows = 14;
      colorVariety = 4;
      gateChoices = const [2, 3];
    } else if (stageIndex == 1 && levelInStage <= 5) {
      rows = 5;
      cols = 5;
      targetArrows = 18; // 72% density
      colorVariety = 4;
      gateChoices = levelInStage <= 3 ? const [3] : const [2, 3];
    } else if (isSprintSlot) {
      // Compact, punchy 5x5 layout built for selective Speed Sprint timer
      rows = 5;
      cols = 5;
      targetArrows = 20; // 80% density
      colorVariety = min(5, 4 + (stageIndex ~/ 3));
      gateChoices = const [2, 3];
    } else if (difficulty == LevelDifficulty.relief) {
      rows = stageIndex <= 2 ? 5 : 6;
      cols = rows;
      targetArrows = stageIndex <= 2 ? 17 : 24; // ~67-68% breather
      colorVariety = min(5, 4 + (stageIndex ~/ 4));
      gateChoices = const [2, 3];
    } else if (isBossSlot) {
      rows = stageIndex >= 9 ? 7 : 6;
      cols = rows;
      targetArrows = rows == 7
          ? min(40, 36 + (stageIndex ~/ 8))
          : min(32, 28 + stageIndex); // ~78-89% density
      colorVariety = 6;
      gateChoices = const [3, 4];
    } else if (difficulty == LevelDifficulty.hard) {
      rows = stageIndex >= 10 ? 7 : 6;
      cols = rows;
      targetArrows = rows == 7
          ? min(38, 34 + (stageIndex ~/ 10))
          : min(31, 27 + stageIndex); // ~76-86% density
      colorVariety = min(6, 5 + (stageIndex ~/ 4));
      gateChoices = const [2, 3, 4];
    } else {
      // Flow / Tight Flow
      rows = stageNumber < 11 ? 5 : 6;
      cols = rows;
      targetArrows = rows == 5 ? 21 : min(31, 25 + stageIndex);
      colorVariety = min(6, 4 + (stageIndex ~/ 2));
      gateChoices = stageIndex >= 2 ? const [2, 3, 4] : const [2, 3];
    }

    // Reserve breathing cells when Stone Blockers are active so reverse
    // construction always places 100% of arrows cleanly across all seeds.
    var desiredStones = 0;
    if (mech.stone) {
      if (rows <= 5) {
        desiredStones = isSprintSlot ? 1 : 2;
      } else if (rows == 6) {
        desiredStones = isBossSlot ? 3 : 2;
      } else {
        desiredStones = isBossSlot ? 4 : 3;
      }
      final pad = rows >= 7 ? 6 : (rows == 6 ? (isBossSlot ? 4 : 5) : 4);
      final maxArrowsWithStones = (rows * cols) - desiredStones - pad;
      if (targetArrows > maxArrowsWithStones) {
        targetArrows = maxArrowsWithStones;
      }
    }

    final palette = ArrowColor.values.sublist(0, colorVariety);
    final gates = _buildVariableGates(
      rng: rng,
      targetArrows: targetArrows,
      palette: palette,
      choices: gateChoices,
    );

    final exitColors = <ArrowColor>[];
    for (final gate in gates) {
      for (var k = 0; k < gate.requiredCount; k++) {
        exitColors.add(gate.arrowColor);
      }
    }

    final rawMaxBuffer = isOnboarding
        ? 1
        : (difficulty == LevelDifficulty.relief || isSprintSlot
            ? 2
            : (difficulty == LevelDifficulty.hard || isBossSlot || isDaily
                ? bufferCapacity - 1
                : min(3, bufferCapacity - 1)));
    final maxAllowedBuffer = max(0, min(rawMaxBuffer, bufferCapacity - 1));

    if (maxAllowedBuffer > 0 && exitColors.length >= 2) {
      final swapAttempts = isOnboarding
          ? 4
          : (isBossSlot
              ? 50
              : (difficulty == LevelDifficulty.hard || isDaily
                  ? 40
                  : (isSprintSlot ? 16 : (difficulty == LevelDifficulty.relief ? 10 : 24))));
      final maxSwapDist = (isOnboarding || difficulty == LevelDifficulty.relief) ? 3 : 6;

      for (var s = 0; s < swapAttempts; s++) {
        final i = rng.nextInt(exitColors.length - 1);
        final upper = min(exitColors.length - 1, i + maxSwapDist);
        final lower = min(upper, i + 1);
        final span = max(1, upper - lower + 1);
        final j = lower + rng.nextInt(span);
        if (exitColors[i] == exitColors[j]) continue;

        final tmp = exitColors[i];
        exitColors[i] = exitColors[j];
        exitColors[j] = tmp;

        if (!_sequenceFitsBuffer(exitColors, gates, maxAllowedBuffer)) {
          exitColors[j] = exitColors[i];
          exitColors[i] = tmp;
        }
      }
    }

    // Blocking-bias weight: higher values force later-needed arrows directly
    // onto the exit rays of earlier-needed arrows of different colors.
    final baseBias = isOnboarding
        ? 0
        : (difficulty == LevelDifficulty.relief
            ? 1
            : (isSprintSlot
                ? 2
                : (isBossSlot
                    ? 6
                    : (difficulty == LevelDifficulty.hard || isDaily ? 5 : 3))));

    List<ArrowTile> placed = [];
    List<StoneBlocker> placedStones = const [];
    final dirs = ArrowDirection.values;

    // 60 attempts with progressive bias & stone-count relaxation guarantee
    // 100% reliable reverse-construction placement on dense 6x6 and 7x7 boards.
    for (var attempt = 0; attempt < 60; attempt++) {
      final currentBias = attempt < 18
          ? baseBias
          : (attempt < 32 ? max(0, baseBias - 2) : 0);
      final attemptStones = attempt < 40
          ? desiredStones
          : (attempt < 52 ? min(1, desiredStones) : 0);

      final occupied = List.generate(rows, (_) => List.filled(cols, false));
      final stones = <StoneBlocker>[];

      if (attemptStones > 0) {
        final stoneCells = <(int, int)>[];
        // Prefer interior cells so stones create tactical detours without
        // blocking perimeter launch lanes.
        for (var r = 1; r < rows - 1; r++) {
          for (var c = 1; c < cols - 1; c++) {
            stoneCells.add((r, c));
          }
        }
        stoneCells.shuffle(rng);
        for (final cell in stoneCells) {
          if (stones.length >= attemptStones) break;
          // Avoid placing two stones orthogonally adjacent when possible
          final tooClose = stones.any(
            (s) => (s.row - cell.$1).abs() + (s.col - cell.$2).abs() <= 1,
          );
          if (tooClose && stoneCells.length > attemptStones * 2) continue;
          stones.add(StoneBlocker(row: cell.$1, col: cell.$2));
          occupied[cell.$1][cell.$2] = true;
        }
        // Fallback fill if spacing filter was strict on a small 5x5 interior
        if (stones.length < attemptStones) {
          for (final cell in stoneCells) {
            if (stones.length >= attemptStones) break;
            if (!occupied[cell.$1][cell.$2]) {
              stones.add(StoneBlocker(row: cell.$1, col: cell.$2));
              occupied[cell.$1][cell.$2] = true;
            }
          }
        }
      }

      final current = <ArrowTile>[];
      var failed = false;

      for (var idx = exitColors.length - 1; idx >= 0; idx--) {
        final col = exitColors[idx];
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
          failed = true;
          break;
        }

        late final (int, int, ArrowDirection) choice;
        if (currentBias > 0 && candidates.length > 1) {
          candidates.shuffle(rng);
          final sampleSize = min(18, candidates.length);
          final scored = <(int, int, ArrowDirection, int, double)>[];
          for (var s = 0; s < sampleSize; s++) {
            final cand = candidates[s];
            final hits = _countBlockedByPlacement(cand.$1, cand.$2, col, current);
            scored.add((cand.$1, cand.$2, cand.$3, hits, rng.nextDouble()));
          }
          scored.sort((a, b) {
            final cmp = b.$4.compareTo(a.$4);
            return cmp != 0 ? cmp : b.$5.compareTo(a.$5);
          });
          final topK = max(1, min(3, scored.length));
          final picked = rng.nextDouble() < (currentBias / 8.0)
              ? scored.first
              : scored[rng.nextInt(topK)];
          choice = (picked.$1, picked.$2, picked.$3);
        } else {
          candidates.shuffle(rng);
          choice = candidates.first;
        }

        occupied[choice.$1][choice.$2] = true;
        current.add(
          ArrowTile(
            id: idx + 1,
            row: choice.$1,
            col: choice.$2,
            direction: choice.$3,
            arrowColor: col,
          ),
        );
      }

      if (!failed && current.length == exitColors.length) {
        placed = current;
        placedStones = stones;
        break;
      }
    }

    if (placed.isEmpty && exitColors.isNotEmpty) {
      // Never return an empty, unwinnable board silently. Retry stone-free
      // reverse construction across up to 40 deterministic shuffles.
      var foundValid = false;
      for (var attempt = 0; attempt < 40; attempt++) {
        final fallbackRng = Random(seed ^ (0x5A3C9 + attempt * 997));
        final retryArrows = <ArrowTile>[];
        final fallbackGrid =
            List.generate(rows, (_) => List.filled(cols, false));
        var ok = true;
        for (var i = exitColors.length - 1; i >= 0; i--) {
          final empty = <(int, int)>[];
          for (var r = 0; r < rows; r++) {
            for (var c = 0; c < cols; c++) {
              if (!fallbackGrid[r][c]) empty.add((r, c));
            }
          }
          empty.shuffle(fallbackRng);
          ArrowTile? found;
          for (final pos in empty) {
            final dirs = List<ArrowDirection>.from(ArrowDirection.values)
              ..shuffle(fallbackRng);
            for (final d in dirs) {
              if (_isRayClear(pos.$1, pos.$2, d, rows, cols, fallbackGrid)) {
                found = ArrowTile(
                  id: i + 1,
                  row: pos.$1,
                  col: pos.$2,
                  direction: d,
                  arrowColor: exitColors[i],
                );
                break;
              }
            }
            if (found != null) break;
          }
          if (found == null) {
            ok = false;
            break;
          }
          fallbackGrid[found.row][found.col] = true;
          retryArrows.add(found);
        }
        if (ok) {
          placed = retryArrows;
          placedStones = const [];
          foundValid = true;
          break;
        }
      }
      if (!foundValid) {
        throw StateError('LevelGenerator failed to place arrows for seed $seed');
      }
    }

    placed.sort((a, b) => a.id.compareTo(b.id));

    // Apply Milestone 4 per-tile modifiers (Mystery `?` and Ice 2-Tap)
    // deterministically without altering reverse-construction solvability!
    if ((mech.mystery || mech.ice) && placed.isNotEmpty) {
      final fullOccupied = List.generate(rows, (_) => List.filled(cols, false));
      for (final s in placedStones) {
        fullOccupied[s.row][s.col] = true;
      }
      for (final a in placed) {
        fullOccupied[a.row][a.col] = true;
      }

      final mysteryIds = <int>{};
      if (mech.mystery) {
        // Only assign Mystery `?` to arrows that start genuinely blocked so
        // they begin hidden and reveal dynamically once unblocked!
        final blockedIds = <int>[
          for (final a in placed)
            if (!_isRayClear(a.row, a.col, a.direction, rows, cols, fullOccupied))
              a.id,
        ]..shuffle(rng);
        final desiredMystery = isBossSlot
            ? 5
            : (difficulty == LevelDifficulty.hard || isDaily
                ? 4
                : (difficulty == LevelDifficulty.relief ? 2 : 3));
        for (final id in blockedIds.take(desiredMystery)) {
          mysteryIds.add(id);
        }
      }

      final iceIds = <int>{};
      if (mech.ice) {
        // Prefer non-mystery arrows so both icons stay visually crisp
        final iceCandidates = <int>[
          for (final a in placed)
            if (!mysteryIds.contains(a.id)) a.id,
        ]..shuffle(rng);
        final desiredIce = isBossSlot
            ? 6
            : (difficulty == LevelDifficulty.hard || isDaily
                ? 5
                : (isSprintSlot ? 3 : (difficulty == LevelDifficulty.relief ? 2 : 4)));
        for (final id in iceCandidates.take(desiredIce)) {
          iceIds.add(id);
        }
      }

      placed = [
        for (final a in placed)
          a.copyWith(
            isMystery: mysteryIds.contains(a.id),
            isRevealed: false,
            iceHitsRemaining: iceIds.contains(a.id) ? 1 : 0,
          ),
      ];
    }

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
      stones: placedStones,
    );
  }

  static List<ColorGate> _buildVariableGates({
    required Random rng,
    required int targetArrows,
    required List<ArrowColor> palette,
    required List<int> choices,
  }) {
    final gates = <ColorGate>[];
    var total = 0;
    while (total < targetArrows) {
      final rem = targetArrows - total;
      if (rem == 1 && gates.isNotEmpty) {
        final last = gates.removeLast();
        gates.add(ColorGate(
          arrowColor: last.arrowColor,
          requiredCount: last.requiredCount + 1,
        ));
        total += 1;
        break;
      }
      int cnt;
      if (rem <= 4) {
        cnt = rem;
      } else {
        final opts = choices.where((g) => g <= rem && (rem - g) != 1).toList();
        cnt = opts.isNotEmpty ? opts[rng.nextInt(opts.length)] : min(3, rem);
      }

      ArrowColor pick;
      if (gates.isNotEmpty && palette.length > 1) {
        final filtered =
            palette.where((c) => c != gates.last.arrowColor).toList();
        pick = filtered[rng.nextInt(filtered.length)];
      } else {
        pick = palette[rng.nextInt(palette.length)];
      }
      gates.add(ColorGate(arrowColor: pick, requiredCount: cnt));
      total += cnt;
    }
    return gates;
  }

  /// Counts how many already-placed (later-exiting) arrows of a different color
  /// have their exit ray blocked by placing an arrow at (r, c).
  static int _countBlockedByPlacement(
    int r,
    int c,
    ArrowColor color,
    List<ArrowTile> placed,
  ) {
    var hits = 0;
    for (final arrow in placed) {
      if (arrow.arrowColor == color) continue;
      switch (arrow.direction) {
        case ArrowDirection.up:
          if (arrow.col == c && r < arrow.row) hits++;
        case ArrowDirection.down:
          if (arrow.col == c && r > arrow.row) hits++;
        case ArrowDirection.left:
          if (arrow.row == r && c < arrow.col) hits++;
        case ArrowDirection.right:
          if (arrow.row == r && c > arrow.col) hits++;
      }
    }
    return hits;
  }

  /// Runs a fast naive greedy bot (picks matching free arrow if available,
  /// otherwise picks a random free arrow). Lower win rate = more planning needed.
  static double _greedyBotWinRate(
    ClearLaneLevel level, {
    required int trials,
    required int seed,
  }) {
    final rng = Random(seed);
    var wins = 0;

    for (var t = 0; t < trials; t++) {
      final alive = List<ArrowTile>.from(level.arrows);
      final occupied = List.generate(
        level.rows,
        (_) => List.filled(level.cols, false),
      );
      for (final s in level.stones) {
        occupied[s.row][s.col] = true;
      }
      for (final a in alive) {
        occupied[a.row][a.col] = true;
      }

      final buf = <ArrowColor>[];
      var gIdx = 0;
      var gFill = 0;
      var won = true;

      while (alive.isNotEmpty) {
        final free = <ArrowTile>[];
        for (final a in alive) {
          if (_isRayClear(a.row, a.col, a.direction, level.rows, level.cols, occupied)) {
            free.add(a);
          }
        }
        if (free.isEmpty) {
          won = false;
          break;
        }

        if (gIdx >= level.gates.length) {
          won = false;
          break;
        }
        final target = level.gates[gIdx].arrowColor;
        final matches = free.where((a) => a.arrowColor == target).toList();
        final pick = matches.isNotEmpty
            ? matches[rng.nextInt(matches.length)]
            : free[rng.nextInt(free.length)];

        alive.remove(pick);
        occupied[pick.row][pick.col] = false;

        if (pick.arrowColor == target) {
          gFill++;
          if (gFill >= level.gates[gIdx].requiredCount) {
            gIdx++;
            gFill = 0;
          }
        } else {
          buf.add(pick.arrowColor);
        }

        while (gIdx < level.gates.length) {
          final pos = buf.indexOf(level.gates[gIdx].arrowColor);
          if (pos == -1) break;
          buf.removeAt(pos);
          gFill++;
          if (gFill >= level.gates[gIdx].requiredCount) {
            gIdx++;
            gFill = 0;
          }
        }

        if (buf.length >= level.bufferCapacity &&
            !(alive.isEmpty && buf.isEmpty)) {
          won = false;
          break;
        }
      }

      if (won && buf.isEmpty && gIdx == level.gates.length) wins++;
    }

    return wins / trials;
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
