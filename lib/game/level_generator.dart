import 'dart:math';
import 'models.dart';
import 'solver.dart';

class LevelGenerator {
  /// Generates an infinite Stage/Level board using deterministic reverse
  /// construction with blocking-bias placement, variable gate sizes,
  /// all Phase 1 & Phase 2 board mechanics (Stone Blockers, Mystery `?`,
  /// Ice 2-Tap, Key & Lock, 2-Tile Long Arrows, Twin Portals, Countdown Bomb
  /// Arrows, and Dual Exit Gates), and a greedy-bot difficulty filter.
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
  static ClearLaneLevel generateDaily(DateTime utcDate, {int bufferCapacity = 5}) {
    final y = utcDate.year;
    final m = utcDate.month;
    final d = utcDate.day;
    final baseSeed = y * 10000 + m * 100 + d;
    final label = '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

    return _generateWithFilter(
      baseSeed: baseSeed,
      stageNumber: 0,
      stageIndex: 10 + (baseSeed.abs() % 5),
      levelInStage: 9,
      isDaily: true,
      isSprintSlot: false,
      isBossSlot: false,
      dailyLabel: label,
      difficulty: LevelDifficulty.hard,
      bufferCapacity: bufferCapacity,
    );
  }

  /// Generates an independent, deterministic, solver-verified wave for Endless Mode.
  /// Escalates smoothly from clean Warm-Up (Wave 1) through every mechanic (Waves 2–9)
  /// into rotating multi-mechanic mastery combos including Linked Pairs & Turntables (Wave 10+).
  static ClearLaneLevel generateEndlessWave(
    int wave, {
    int runSeed = 0,
    int bufferCapacity = 5,
  }) {
    final safeWave = max(1, wave);
    final (stageIndex, levelInStage, difficulty, isBoss) = switch (safeWave) {
      1 => (1, 2, LevelDifficulty.flow, false),
      2 => (2, 2, LevelDifficulty.flow, false),
      3 => (3, 3, LevelDifficulty.flow, false),
      4 => (4, 3, LevelDifficulty.flow, false),
      5 => (5, 3, LevelDifficulty.flow, false),
      6 => (6, 3, LevelDifficulty.flow, false),
      7 => (7, 3, LevelDifficulty.flow, false),
      8 => (8, 3, LevelDifficulty.hard, false),
      9 => (9, 3, LevelDifficulty.hard, false),
      _ => (
          10 + ((safeWave - 10) % 10),
          safeWave % 5 == 0 ? 10 : 9,
          LevelDifficulty.hard,
          safeWave % 5 == 0,
        ),
    };
    final baseSeed = 900001 + (runSeed.abs() % 100000) * 131 + safeWave * 7919;

    return _generateWithFilter(
      baseSeed: baseSeed,
      stageNumber: safeWave,
      stageIndex: stageIndex,
      levelInStage: levelInStage,
      isDaily: false,
      isSprintSlot: false,
      isBossSlot: isBoss,
      difficulty: difficulty,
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

  /// Exact mirror of `StageBlueprint._mechanicsForStage` across Stages 1–15+.
  static ({
    bool stone,
    bool mystery,
    bool ice,
    bool keyLock,
    bool long2,
    bool portal,
    bool bomb,
    bool dualGate,
    bool linkedPair,
    bool turntable,
    bool tunnel,
    bool glacierIce,
  }) _activeMechanics({
    required int stageIndex,
    required int levelInStage,
    required bool isDaily,
    required int seed,
  }) {
    if (isDaily) {
      return switch (seed.abs() % 5) {
        0 => (
            stone: true,
            mystery: false,
            ice: false,
            keyLock: false,
            long2: true,
            portal: false,
            bomb: false,
            dualGate: false,
            linkedPair: true,
            turntable: false,
            tunnel: true,
            glacierIce: false,
          ),
        1 => (
            stone: false,
            mystery: true,
            ice: false,
            keyLock: false,
            long2: false,
            portal: true,
            bomb: false,
            dualGate: true,
            linkedPair: false,
            turntable: true,
            tunnel: false,
            glacierIce: true,
          ),
        2 => (
            stone: true,
            mystery: false,
            ice: false,
            keyLock: true,
            long2: false,
            portal: false,
            bomb: true,
            dualGate: false,
            linkedPair: true,
            turntable: false,
            tunnel: true,
            glacierIce: false,
          ),
        3 => (
            stone: false,
            mystery: true,
            ice: false,
            keyLock: false,
            long2: true,
            portal: true,
            bomb: false,
            dualGate: false,
            linkedPair: false,
            turntable: true,
            tunnel: false,
            glacierIce: true,
          ),
        _ => (
            stone: false,
            mystery: false,
            ice: false,
            keyLock: false,
            long2: false,
            portal: false,
            bomb: false,
            dualGate: true,
            linkedPair: true,
            turntable: true,
            tunnel: true,
            glacierIce: true,
          ),
      };
    }

    if (stageIndex <= 1) {
      return (
        stone: false,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 2) {
      return (
        stone: true,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 3) {
      return (
        stone: levelInStage > 2,
        mystery: true,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 4) {
      return (
        stone: levelInStage > 2 && levelInStage.isOdd,
        mystery: levelInStage > 2 && levelInStage.isEven,
        ice: true,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 5) {
      return (
        stone: levelInStage > 2,
        mystery: false,
        ice: false,
        keyLock: true,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 6) {
      return (
        stone: levelInStage > 2 && levelInStage.isEven,
        mystery: false,
        ice: levelInStage > 2 && levelInStage.isOdd,
        keyLock: false,
        long2: true,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 7) {
      return (
        stone: levelInStage > 2 && levelInStage.isEven,
        mystery: levelInStage > 2 && levelInStage.isOdd,
        ice: false,
        keyLock: false,
        long2: false,
        portal: true,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 8) {
      return (
        stone: false,
        mystery: false,
        ice: levelInStage > 2 && levelInStage.isEven,
        keyLock: levelInStage > 2 && levelInStage.isOdd,
        long2: false,
        portal: false,
        bomb: true,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 9) {
      return (
        stone: false,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: levelInStage > 2 && levelInStage.isOdd,
        portal: levelInStage > 2 && levelInStage.isEven,
        bomb: false,
        dualGate: true,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 10) {
      return (
        stone: true,
        mystery: false,
        ice: false,
        keyLock: true,
        long2: true,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 11) {
      return (
        stone: levelInStage > 2 && levelInStage.isOdd,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: levelInStage > 2 && levelInStage.isEven,
        linkedPair: true,
        turntable: false,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 12) {
      return (
        stone: levelInStage > 2 && levelInStage.isOdd,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: levelInStage > 2 && levelInStage.isEven,
        turntable: true,
        tunnel: false,
        glacierIce: false,
      );
    }
    if (stageIndex == 13) {
      return (
        stone: levelInStage > 2 && levelInStage.isOdd,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: levelInStage > 2 && levelInStage.isEven,
        turntable: false,
        tunnel: true,
        glacierIce: false,
      );
    }
    if (stageIndex == 14) {
      return (
        stone: false,
        mystery: false,
        ice: false,
        keyLock: false,
        long2: false,
        portal: false,
        bomb: false,
        dualGate: false,
        linkedPair: false,
        turntable: levelInStage > 2 && levelInStage.isEven,
        tunnel: levelInStage > 2 && levelInStage.isOdd,
        glacierIce: true,
      );
    }
    return switch ((stageIndex - 15) % 5) {
      0 => (
          stone: true,
          mystery: false,
          ice: false,
          keyLock: false,
          long2: true,
          portal: false,
          bomb: false,
          dualGate: false,
          linkedPair: false,
          turntable: false,
          tunnel: true,
          glacierIce: false,
        ),
      1 => (
          stone: false,
          mystery: true,
          ice: false,
          keyLock: false,
          long2: false,
          portal: false,
          bomb: false,
          dualGate: true,
          linkedPair: false,
          turntable: false,
          tunnel: false,
          glacierIce: true,
        ),
      2 => (
          stone: false,
          mystery: false,
          ice: false,
          keyLock: false,
          long2: false,
          portal: false,
          bomb: true,
          dualGate: false,
          linkedPair: true,
          turntable: false,
          tunnel: true,
          glacierIce: false,
        ),
      3 => (
          stone: false,
          mystery: false,
          ice: false,
          keyLock: true,
          long2: false,
          portal: true,
          bomb: false,
          dualGate: false,
          linkedPair: false,
          turntable: false,
          tunnel: false,
          glacierIce: true,
        ),
      _ => (
          stone: false,
          mystery: false,
          ice: false,
          keyLock: false,
          long2: false,
          portal: false,
          bomb: false,
          dualGate: true,
          linkedPair: false,
          turntable: true,
          tunnel: true,
          glacierIce: true,
        ),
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
        if (winRate == 0.0) break;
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
    final mech = _activeMechanics(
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
      targetArrows = 26;
      colorVariety = 5;
      gateChoices = const [2, 3, 4];
    } else if (stageIndex == 1 && levelInStage <= 2) {
      rows = 4;
      cols = 4;
      targetArrows = 12;
      colorVariety = 3;
      gateChoices = const [3];
    } else if (stageIndex == 1 && levelInStage == 4) {
      rows = 5;
      cols = 5;
      targetArrows = 14;
      colorVariety = 4;
      gateChoices = const [2, 3];
    } else if (stageIndex == 1 && levelInStage <= 5) {
      rows = 5;
      cols = 5;
      targetArrows = 18;
      colorVariety = 4;
      gateChoices = levelInStage <= 3 ? const [3] : const [2, 3];
    } else if (isSprintSlot) {
      rows = 5;
      cols = 5;
      targetArrows = 18;
      colorVariety = min(5, 4 + (stageIndex ~/ 3));
      gateChoices = const [2, 3];
    } else if (difficulty == LevelDifficulty.relief) {
      rows = stageIndex <= 2 ? 5 : 6;
      cols = rows;
      targetArrows = stageIndex <= 2 ? 17 : 22;
      colorVariety = min(5, 4 + (stageIndex ~/ 4));
      gateChoices = const [2, 3];
    } else if (isBossSlot) {
      rows = stageIndex >= 9 ? 7 : 6;
      cols = rows;
      targetArrows = rows == 7
          ? min(38, 34 + (stageIndex ~/ 8))
          : min(30, 26 + stageIndex);
      colorVariety = 6;
      gateChoices = const [3, 4];
    } else if (difficulty == LevelDifficulty.hard) {
      rows = stageIndex >= 10 ? 7 : 6;
      cols = rows;
      targetArrows = rows == 7
          ? min(36, 32 + (stageIndex ~/ 10))
          : min(29, 25 + stageIndex);
      colorVariety = min(6, 5 + (stageIndex ~/ 4));
      gateChoices = const [2, 3, 4];
    } else {
      rows = stageNumber < 11 ? 5 : 6;
      cols = rows;
      targetArrows = rows == 5 ? 20 : min(29, 24 + stageIndex);
      colorVariety = min(6, 4 + (stageIndex ~/ 2));
      gateChoices = stageIndex >= 2 ? const [2, 3, 4] : const [2, 3];
    }

    var desiredStones = 0;
    if (mech.stone) {
      if (rows <= 5) {
        desiredStones = isSprintSlot ? 1 : 2;
      } else if (rows == 6) {
        desiredStones = isBossSlot ? 3 : 2;
      } else {
        desiredStones = isBossSlot ? 4 : 3;
      }
    }
    final desiredPortals = mech.portal ? 1 : 0;
    final desiredLong = mech.long2
        ? (rows <= 5 ? 2 : (isBossSlot ? 4 : 3))
        : 0;
    final desiredLinks = mech.linkedPair
        ? (rows >= 6 && !isSprintSlot && difficulty != LevelDifficulty.relief
            ? 2
            : 1)
        : 0;
    final desiredTunnelQueue = mech.tunnel
        ? (isBossSlot ? 3 : 2)
        : 0;

    // Reserve cells for stones, portals, tunnel body + short exit lane,
    // extra tail cells of 2-tile arrows, and clean breathing room.
    final tunnelReserve = mech.tunnel ? (1 + 2 - desiredTunnelQueue).clamp(1, 3) : 0;
    final reservedCells = desiredStones + (desiredPortals * 2) + desiredLong + tunnelReserve;
    final pad = rows >= 7 ? 7 : (rows == 6 ? (isBossSlot ? 5 : 6) : 5);
    final maxAllowedArrows = max(
      mech.tunnel ? (desiredTunnelQueue + 4) : 6,
      (rows * cols) - reservedCells - pad,
    );
    if (targetArrows > maxAllowedArrows) {
      targetArrows = maxAllowedArrows;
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
                  : (isSprintSlot
                      ? 16
                      : (difficulty == LevelDifficulty.relief ? 10 : 24))));
      final maxSwapDist =
          (isOnboarding || difficulty == LevelDifficulty.relief) ? 3 : 6;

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

        if (!_sequenceFitsBuffer(
          exitColors,
          gates,
          maxAllowedBuffer,
          dualGateMode: mech.dualGate,
        )) {
          exitColors[j] = exitColors[i];
          exitColors[i] = tmp;
        }
      }
    }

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
    List<PortalPair> placedPortals = const [];
    List<DispenserTunnel> placedTunnels = const [];
    const dirs = ArrowDirection.values;

    for (var attempt = 0; attempt < 64; attempt++) {
      final currentBias = attempt < 18
          ? baseBias
          : (attempt < 34 ? max(0, baseBias - 2) : 0);
      final attemptStones = attempt < 42
          ? desiredStones
          : (attempt < 54 ? min(1, desiredStones) : 0);
      final attemptPortals = attempt < 50 ? desiredPortals : 0;
      final attemptLong = attempt < 30
          ? desiredLong
          : (attempt < 46 ? min(1, desiredLong) : 0);
      final attemptLinks = attempt < 46
          ? desiredLinks
          : (attempt < 58 ? min(1, desiredLinks) : 0);
      final attemptTunnelQueue = attempt < 54 && exitColors.length >= desiredTunnelQueue + 2
          ? desiredTunnelQueue
          : 0;

      final occupied = List.generate(rows, (_) => List.filled(cols, false));
      final blockedForSpawn =
          List.generate(rows, (_) => List.filled(cols, false));
      final stones = <StoneBlocker>[];
      final portals = <PortalPair>[];
      final tunnels = <DispenserTunnel>[];
      ArrowTile? mouthArrow;
      var streamLen = 0;

      if (attemptStones > 0) {
        final stoneCells = <(int, int)>[];
        for (var r = 1; r < rows - 1; r++) {
          for (var c = 1; c < cols - 1; c++) {
            stoneCells.add((r, c));
          }
        }
        stoneCells.shuffle(rng);
        for (final cell in stoneCells) {
          if (stones.length >= attemptStones) break;
          final tooClose = stones.any(
            (s) => (s.row - cell.$1).abs() + (s.col - cell.$2).abs() <= 1,
          );
          if (tooClose && stoneCells.length > attemptStones * 2) continue;
          stones.add(StoneBlocker(row: cell.$1, col: cell.$2));
          occupied[cell.$1][cell.$2] = true;
          blockedForSpawn[cell.$1][cell.$2] = true;
        }
        if (stones.length < attemptStones) {
          for (final cell in stoneCells) {
            if (stones.length >= attemptStones) break;
            if (!blockedForSpawn[cell.$1][cell.$2]) {
              stones.add(StoneBlocker(row: cell.$1, col: cell.$2));
              occupied[cell.$1][cell.$2] = true;
              blockedForSpawn[cell.$1][cell.$2] = true;
            }
          }
        }
      }

      if (attemptPortals > 0) {
        final portalPool = <(int, int)>[];
        for (var r = 0; r < rows; r++) {
          for (var c = 0; c < cols; c++) {
            if (!blockedForSpawn[r][c]) portalPool.add((r, c));
          }
        }
        portalPool.shuffle(rng);
        (int, int)? a;
        (int, int)? b;
        for (final candA in portalPool) {
          for (final candB in portalPool) {
            if (candA == candB) continue;
            final dist = (candA.$1 - candB.$1).abs() + (candA.$2 - candB.$2).abs();
            // Place twin portals on distinct rows AND cols when possible for fun warps
            if (dist >= 3 && candA.$1 != candB.$1 && candA.$2 != candB.$2) {
              a = candA;
              b = candB;
              break;
            }
          }
          if (a != null && b != null) break;
        }
        if (a != null && b != null) {
          portals.add(
            PortalPair(
              id: 0,
              rowA: a.$1,
              colA: a.$2,
              rowB: b.$1,
              colB: b.$2,
            ),
          );
          blockedForSpawn[a.$1][a.$2] = true;
          blockedForSpawn[b.$1][b.$2] = true;
        }
      }

      if (attemptTunnelQueue > 0) {
        // Place tunnel near an edge pointing straight outward (short 1-2 cell ray)
        // so it preserves maximum grid density while guaranteeing 100% solvability!
        final cands = <(int, int, ArrowDirection, int)>[];
        for (var r = 0; r < rows; r++) {
          for (var c = 0; c < cols; c++) {
            if (blockedForSpawn[r][c]) continue;
            for (final d in dirs) {
              final probeTunnel = DispenserTunnel(
                id: 0,
                row: r,
                col: c,
                exitDirection: d,
                queue: const [],
              );
              final sr = probeTunnel.spawnRow;
              final sc = probeTunnel.spawnCol;
              if (sr < 0 || sr >= rows || sc < 0 || sc >= cols) continue;
              if (blockedForSpawn[sr][sc]) continue;
              var rayOk = true;
              var rayLen = 1;
              var rr = sr;
              var cc = sc;
              while (true) {
                switch (d) {
                  case ArrowDirection.up:
                    rr--;
                  case ArrowDirection.down:
                    rr++;
                  case ArrowDirection.left:
                    cc--;
                  case ArrowDirection.right:
                    cc++;
                }
                if (rr < 0 || rr >= rows || cc < 0 || cc >= cols) break;
                if (blockedForSpawn[rr][cc]) {
                  rayOk = false;
                  break;
                }
                rayLen++;
              }
              if (rayOk) {
                cands.add((r, c, d, rayLen));
              }
            }
          }
        }
        if (cands.isNotEmpty) {
          cands.shuffle(rng);
          cands.sort((a, b) => a.$4.compareTo(b.$4));
          final topPickCount = min(6, cands.length);
          final picked = cands[rng.nextInt(topPickCount)];
          final tr = picked.$1;
          final tc = picked.$2;
          final d = picked.$3;
          streamLen = attemptTunnelQueue + 1;
          final tProbe = DispenserTunnel(
            id: 0,
            row: tr,
            col: tc,
            exitDirection: d,
            queue: const [],
          );
          final sr = tProbe.spawnRow;
          final sc = tProbe.spawnCol;
          occupied[tr][tc] = true;
          blockedForSpawn[tr][tc] = true;
          occupied[sr][sc] = true;
          blockedForSpawn[sr][sc] = true;
          // Reserve straight exit ray cells from normal arrow spawning so IDs 1..streamLen exit cleanly first.
          var rr = sr;
          var cc = sc;
          while (true) {
            switch (d) {
              case ArrowDirection.up:
                rr--;
              case ArrowDirection.down:
                rr++;
              case ArrowDirection.left:
                cc--;
              case ArrowDirection.right:
                cc++;
            }
            if (rr < 0 || rr >= rows || cc < 0 || cc >= cols) break;
            blockedForSpawn[rr][cc] = true;
          }
          mouthArrow = ArrowTile(
            id: 1,
            row: sr,
            col: sc,
            direction: d,
            arrowColor: exitColors[0],
          );
          final queueItems = [
            for (var k = 1; k < streamLen; k++)
              ArrowTile(
                id: k + 1,
                row: sr,
                col: sc,
                direction: d,
                arrowColor: exitColors[k],
              ),
          ];
          tunnels.add(
            DispenserTunnel(
              id: 0,
              row: tr,
              col: tc,
              exitDirection: d,
              queue: queueItems,
            ),
          );
        }
      }

      final current = <ArrowTile>[];
      var longPlaced = 0;
      var linksPlaced = 0;
      var nextLinkGroupId = 0;
      var failed = false;

      for (var idx = exitColors.length - 1; idx >= streamLen; idx--) {
        final wantLinkNow = linksPlaced < attemptLinks &&
            idx >= streamLen + 1 &&
            (attemptLong == 0 ||
                longPlaced >= attemptLong ||
                idx <= streamLen + (attemptLinks - linksPlaced) * 2 + 1);
        if (wantLinkNow) {
          final colA = exitColors[idx];
          final colB = exitColors[idx - 1];
          final adjPairs = <((int, int), (int, int))>[];
          for (var r = 0; r < rows; r++) {
            for (var c = 0; c < cols; c++) {
              if (blockedForSpawn[r][c]) continue;
              if (c + 1 < cols && !blockedForSpawn[r][c + 1]) {
                adjPairs.add(((r, c), (r, c + 1)));
              }
              if (r + 1 < rows && !blockedForSpawn[r + 1][c]) {
                adjPairs.add(((r, c), (r + 1, c)));
              }
            }
          }
          adjPairs.shuffle(rng);
          (ArrowTile, ArrowTile)? pickedPair;
          for (final pair in adjPairs.take(40)) {
            final pA = pair.$1;
            final pB = pair.$2;
            occupied[pA.$1][pA.$2] = true;
            occupied[pB.$1][pB.$2] = true;
            final validDirsA = <ArrowDirection>[];
            final validDirsB = <ArrowDirection>[];
            for (final d in dirs) {
              final probeA = ArrowTile(
                id: idx + 1,
                row: pA.$1,
                col: pA.$2,
                direction: d,
                arrowColor: colA,
              );
              if (LevelSolver.isArrowUnblocked(
                probeA,
                rows,
                cols,
                occupied,
                portals: portals,
              )) {
                validDirsA.add(d);
              }
              final probeB = ArrowTile(
                id: idx,
                row: pB.$1,
                col: pB.$2,
                direction: d,
                arrowColor: colB,
              );
              if (LevelSolver.isArrowUnblocked(
                probeB,
                rows,
                cols,
                occupied,
                portals: portals,
              )) {
                validDirsB.add(d);
              }
            }
            occupied[pA.$1][pA.$2] = false;
            occupied[pB.$1][pB.$2] = false;
            if (validDirsA.isNotEmpty && validDirsB.isNotEmpty) {
              validDirsA.shuffle(rng);
              validDirsB.shuffle(rng);
              pickedPair = (
                ArrowTile(
                  id: idx + 1,
                  row: pA.$1,
                  col: pA.$2,
                  direction: validDirsA.first,
                  arrowColor: colA,
                  linkGroupId: nextLinkGroupId,
                ),
                ArrowTile(
                  id: idx,
                  row: pB.$1,
                  col: pB.$2,
                  direction: validDirsB.first,
                  arrowColor: colB,
                  linkGroupId: nextLinkGroupId,
                ),
              );
              break;
            }
          }
          if (pickedPair != null) {
            final tA = pickedPair.$1;
            final tB = pickedPair.$2;
            occupied[tA.row][tA.col] = true;
            blockedForSpawn[tA.row][tA.col] = true;
            occupied[tB.row][tB.col] = true;
            blockedForSpawn[tB.row][tB.col] = true;
            current.add(tA);
            current.add(tB);
            linksPlaced++;
            nextLinkGroupId++;
            idx--; // Consumed both idx and idx - 1 atomically!
            continue;
          }
        }

        final col = exitColors[idx];
        final candidates = <(int, int, ArrowDirection, int)>[];
        final wantLong = longPlaced < attemptLong;

        for (var r = 0; r < rows; r++) {
          for (var c = 0; c < cols; c++) {
            if (blockedForSpawn[r][c]) continue;
            for (final d in dirs) {
              final probe = ArrowTile(
                id: idx + 1,
                row: r,
                col: c,
                direction: d,
                arrowColor: col,
              );
              if (!LevelSolver.isArrowUnblocked(
                probe,
                rows,
                cols,
                occupied,
                portals: portals,
              )) {
                continue;
              }
              if (wantLong) {
                final tail = ArrowTile(
                  id: idx + 1,
                  row: r,
                  col: c,
                  direction: d,
                  arrowColor: col,
                  length: 2,
                );
                final tr = tail.tailRow;
                final tc = tail.tailCol;
                if (tr >= 0 &&
                    tr < rows &&
                    tc >= 0 &&
                    tc < cols &&
                    !blockedForSpawn[tr][tc]) {
                  candidates.add((r, c, d, 2));
                }
              }
              candidates.add((r, c, d, 1));
            }
          }
        }
        if (candidates.isEmpty) {
          failed = true;
          break;
        }

        // Strongly prefer placing 2-tile candidates until desired count is reached.
        final longCands = wantLong
            ? candidates.where((c) => c.$4 == 2).toList()
            : const <(int, int, ArrowDirection, int)>[];
        final pool = longCands.isNotEmpty ? longCands : candidates;

        late final (int, int, ArrowDirection, int) choice;
        if (currentBias > 0 && pool.length > 1) {
          pool.shuffle(rng);
          final sampleSize = min(18, pool.length);
          final scored = <(int, int, ArrowDirection, int, int, double)>[];
          for (var s = 0; s < sampleSize; s++) {
            final cand = pool[s];
            final hits = _countBlockedByPlacement(cand.$1, cand.$2, col, current);
            scored.add((cand.$1, cand.$2, cand.$3, cand.$4, hits, rng.nextDouble()));
          }
          scored.sort((a, b) {
            final cmp = b.$5.compareTo(a.$5);
            return cmp != 0 ? cmp : b.$6.compareTo(a.$6);
          });
          final topK = max(1, min(3, scored.length));
          final picked = rng.nextDouble() < (currentBias / 8.0)
              ? scored.first
              : scored[rng.nextInt(topK)];
          choice = (picked.$1, picked.$2, picked.$3, picked.$4);
        } else {
          pool.shuffle(rng);
          choice = pool.first;
        }

        final tile = ArrowTile(
          id: idx + 1,
          row: choice.$1,
          col: choice.$2,
          direction: choice.$3,
          arrowColor: col,
          length: choice.$4,
        );
        for (final cell in tile.occupiedCells) {
          occupied[cell.$1][cell.$2] = true;
          blockedForSpawn[cell.$1][cell.$2] = true;
        }
        if (tile.length == 2) longPlaced++;
        current.add(tile);
      }

      if (!failed && current.length == exitColors.length - streamLen) {
        if (attemptLinks > 0 && linksPlaced == 0 && attempt < 46) {
          continue;
        }
        if (attemptTunnelQueue > 0 && mouthArrow == null && attempt < 50) {
          continue;
        }
        if (mouthArrow != null) {
          current.add(mouthArrow);
        }
        placed = current;
        placedStones = stones;
        placedPortals = portals;
        placedTunnels = tunnels;
        break;
      }
    }

    if (placed.isEmpty && exitColors.isNotEmpty) {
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
            final dList = List<ArrowDirection>.from(ArrowDirection.values)
              ..shuffle(fallbackRng);
            for (final d in dList) {
              final probe = ArrowTile(
                id: i + 1,
                row: pos.$1,
                col: pos.$2,
                direction: d,
                arrowColor: exitColors[i],
              );
              if (LevelSolver.isArrowUnblocked(probe, rows, cols, fallbackGrid)) {
                found = probe;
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
          placedPortals = const [];
          placedTunnels = const [];
          foundValid = true;
          break;
        }
      }
      if (!foundValid) {
        throw StateError('LevelGenerator failed to place arrows for seed $seed');
      }
    }

    placed.sort((a, b) => a.id.compareTo(b.id));

    final tunnelMouthId = placedTunnels.isNotEmpty ? 1 : null;

    // Apply per-tile modifiers deterministically while preserving exact
    // reverse-order ID solvability (1 -> 2 -> ... -> N)!
    if (placed.isNotEmpty) {
      // 0. Rotating Turntables (Stage 12+): back-rotate initial direction CCW
      // by exact gate completions occurring strictly before each arrow's move!
      // Applied BEFORE Mystery tagging so initial blockage rays are exact.
      if (mech.turntable) {
        final probeLevel = ClearLaneLevel(
          seed: seed,
          stageNumber: stageNumber,
          isDaily: isDaily,
          rows: rows,
          cols: cols,
          bufferCapacity: bufferCapacity,
          difficulty: difficulty,
          arrows: placed,
          gates: gates,
          stones: placedStones,
          portals: placedPortals,
          tunnels: placedTunnels,
          dualGateMode: mech.dualGate && gates.length >= 2,
        );
        final completedBefore =
            LevelSolver.gatesCompletedBeforeIdOrder(probeLevel);
        final rotatingPool = <ArrowTile>[
          for (final a in placed)
            if (a.length == 1 &&
                !a.isLinked &&
                a.id != tunnelMouthId &&
                ((completedBefore[a.id] ?? 0) % 4) != 0)
              a,
        ]..shuffle(rng);
        final fallbackPool = <ArrowTile>[
          for (final a in placed)
            if (a.length == 1 && !a.isLinked && a.id != tunnelMouthId) a,
        ]..shuffle(rng);
        final desiredTurntables = isBossSlot
            ? 4
            : (difficulty == LevelDifficulty.hard || isDaily ? 3 : 2);
        final pool = rotatingPool.isNotEmpty ? rotatingPool : fallbackPool;
        final turntableDirs = <int, ArrowDirection>{};
        for (final a in pool.take(desiredTurntables)) {
          final rotBack = (completedBefore[a.id] ?? 0) % 4;
          var dir = a.direction;
          for (var k = 0; k < rotBack; k++) {
            dir = dir.rotatedCounterClockwise;
          }
          turntableDirs[a.id] = dir;
        }
        if (turntableDirs.isNotEmpty) {
          placed = [
            for (final a in placed)
              turntableDirs.containsKey(a.id)
                  ? a.copyWith(
                      direction: turntableDirs[a.id],
                      isTurntable: true,
                    )
                  : a,
          ];
        }
      }

      final fullOccupied = List.generate(rows, (_) => List.filled(cols, false));
      for (final s in placedStones) {
        fullOccupied[s.row][s.col] = true;
      }
      for (final t in placedTunnels) {
        fullOccupied[t.row][t.col] = true;
      }
      for (final a in placed) {
        for (final cell in a.occupiedCells) {
          fullOccupied[cell.$1][cell.$2] = true;
        }
      }

      // 1. Key & Lock (Stage 5+): key strictly precedes locked arrows in exit order!
      int? keyArrowId;
      final lockedIds = <int>{};
      if (mech.keyLock && placed.length >= 4) {
        final half = max(2, placed.length ~/ 2);
        final keyPool = [
          for (final a in placed)
            if (a.id <= half &&
                a.id != tunnelMouthId &&
                !a.isLinked &&
                !a.isTurntable)
              a.id,
        ]..shuffle(rng);
        if (keyPool.isNotEmpty) {
          keyArrowId = keyPool.first;
          final lockPool = [
            for (final a in placed)
              if (a.id > keyArrowId &&
                  a.id != tunnelMouthId &&
                  !a.isLinked &&
                  !a.isTurntable)
                a.id,
          ]..shuffle(rng);
          final desiredLocks = isBossSlot
              ? 3
              : (difficulty == LevelDifficulty.relief ? 1 : 2);
          for (final id in lockPool.take(desiredLocks)) {
            lockedIds.add(id);
          }
        }
      }

      // 2. Mystery `?` (Stage 3+): only initially blocked arrows (never key/locked/linked/turntable/mouth)
      final mysteryIds = <int>{};
      if (mech.mystery) {
        final blockedIds = <int>[
          for (final a in placed)
            if (a.id != keyArrowId &&
                a.id != tunnelMouthId &&
                !lockedIds.contains(a.id) &&
                !a.isLinked &&
                !a.isTurntable &&
                !LevelSolver.isArrowUnblocked(
                  a,
                  rows,
                  cols,
                  fullOccupied,
                  portals: placedPortals,
                ))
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

      // 3. Ice 2-Tap (Stage 4+) & Reinforced Glacier Ice 3-Tap (Stage 14+)
      final glacierIds = <int>{};
      if (mech.glacierIce) {
        final glacierCandidates = <int>[
          for (final a in placed)
            if (a.id != tunnelMouthId &&
                !mysteryIds.contains(a.id) &&
                !lockedIds.contains(a.id) &&
                !a.isLinked)
              a.id,
        ]..shuffle(rng);
        final desiredGlacier = isBossSlot
            ? 3
            : (difficulty == LevelDifficulty.hard || isDaily ? 2 : 2);
        for (final id in glacierCandidates.take(desiredGlacier)) {
          glacierIds.add(id);
        }
      }

      final iceIds = <int>{};
      if (mech.ice) {
        final iceCandidates = <int>[
          for (final a in placed)
            if (a.id != tunnelMouthId &&
                !glacierIds.contains(a.id) &&
                !mysteryIds.contains(a.id) &&
                !lockedIds.contains(a.id) &&
                !a.isLinked)
              a.id,
        ]..shuffle(rng);
        final desiredIce = isBossSlot
            ? 5
            : (difficulty == LevelDifficulty.hard || isDaily
                ? 4
                : (isSprintSlot
                    ? 3
                    : (difficulty == LevelDifficulty.relief ? 2 : 3)));
        for (final id in iceCandidates.take(desiredIce)) {
          iceIds.add(id);
        }
      }

      // 4. Countdown Bomb Arrows (Stage 8+): guaranteed solvable with cushion!
      final bombCounts = <int, int>{};
      if (mech.bomb && placed.length >= 5) {
        final minId = max(4, max((keyArrowId ?? 0) + 1, (tunnelMouthId != null ? desiredTunnelQueue + 2 : 0)));
        final bombPool = <int>[
          for (final a in placed)
            if (a.id >= minId &&
                a.id != keyArrowId &&
                a.id != tunnelMouthId &&
                !mysteryIds.contains(a.id) &&
                !lockedIds.contains(a.id) &&
                !a.isLinked &&
                !a.isTurntable)
              a.id,
        ];
        bombPool.shuffle(rng);
        final desiredBombs =
            (difficulty == LevelDifficulty.hard || isBossSlot || isDaily)
                ? 2
                : 1;
        final cushion =
            (difficulty == LevelDifficulty.hard || isBossSlot || isDaily)
                ? 3
                : 4;
        for (final id in bombPool.take(desiredBombs)) {
          // Arrow at 1-indexed position `id` has at most (id - 1) earlier clears.
          bombCounts[id] = (id - 1) + cushion;
        }
      }

      placed = [
        for (final a in placed)
          a.copyWith(
            isMystery: mysteryIds.contains(a.id),
            isRevealed: false,
            iceHitsRemaining: glacierIds.contains(a.id)
                ? 2
                : (iceIds.contains(a.id) ? 1 : 0),
            isKey: a.id == keyArrowId,
            isLocked: lockedIds.contains(a.id),
            bombMovesRemaining: bombCounts[a.id],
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
      portals: placedPortals,
      tunnels: placedTunnels,
      dualGateMode: mech.dualGate && gates.length >= 2,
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

  static double _greedyBotWinRate(
    ClearLaneLevel level, {
    required int trials,
    required int seed,
  }) {
    final rng = Random(seed);
    var wins = 0;

    for (var t = 0; t < trials; t++) {
      final alive = List<ArrowTile>.from(level.arrows);
      final tunnels = level.tunnels.map((tu) => tu.clone()).toList();
      final occupied = List.generate(
        level.rows,
        (_) => List.filled(level.cols, false),
      );
      for (final s in level.stones) {
        occupied[s.row][s.col] = true;
      }
      for (final tu in tunnels) {
        occupied[tu.row][tu.col] = true;
      }
      for (final a in alive) {
        for (final cell in a.occupiedCells) {
          occupied[cell.$1][cell.$2] = true;
        }
      }

      final buf = <ArrowColor>[];
      final filled = List<int>.filled(level.gates.length, 0);
      var won = true;

      while (alive.isNotEmpty) {
        final byLink = <int, List<ArrowTile>>{};
        for (final a in alive) {
          if (a.linkGroupId != null) {
            byLink.putIfAbsent(a.linkGroupId!, () => []).add(a);
          }
        }
        final seenLinks = <int>{};
        final freeMoves = <List<ArrowTile>>[];
        for (final a in alive) {
          final gid = a.linkGroupId;
          if (gid == null) {
            if (LevelSolver.isArrowUnblocked(
              a,
              level.rows,
              level.cols,
              occupied,
              portals: level.portals,
            )) {
              freeMoves.add([a]);
            }
          } else if (seenLinks.add(gid)) {
            final pair = byLink[gid]!;
            if (pair.length == 2 &&
                LevelSolver.isArrowUnblocked(
                  pair[0],
                  level.rows,
                  level.cols,
                  occupied,
                  portals: level.portals,
                ) &&
                LevelSolver.isArrowUnblocked(
                  pair[1],
                  level.rows,
                  level.cols,
                  occupied,
                  portals: level.portals,
                )) {
              freeMoves.add(pair);
            }
          }
        }
        if (freeMoves.isEmpty) {
          won = false;
          break;
        }

        final open = LevelSolver.activeGateIndicesFor(
          level.gates,
          filled,
          level.dualGateMode,
        );
        if (open.isEmpty) {
          won = false;
          break;
        }
        final openColors = open.map((i) => level.gates[i].arrowColor).toSet();
        final matches = freeMoves
            .where((m) => m.any((a) => openColors.contains(a.arrowColor)))
            .toList();
        final pickMove = matches.isNotEmpty
            ? matches[rng.nextInt(matches.length)]
            : freeMoves[rng.nextInt(freeMoves.length)];
        final pickIds = pickMove.map((a) => a.id).toSet();
        final unlockedKey = pickMove.any((a) => a.isKey);

        alive.removeWhere((a) => pickIds.contains(a.id));
        for (final m in pickMove) {
          for (final cell in m.occupiedCells) {
            occupied[cell.$1][cell.$2] = false;
          }
        }

        var detonated = false;
        for (var j = 0; j < alive.length; j++) {
          var next = alive[j];
          if (unlockedKey && next.isLocked) {
            next = next.copyWith(isLocked: false);
          }
          if (next.isBomb) {
            final rem = next.bombMovesRemaining! - 1;
            if (rem <= 0) {
              detonated = true;
              break;
            }
            next = next.copyWith(bombMovesRemaining: rem);
          }
          alive[j] = next;
        }
        if (detonated) {
          won = false;
          break;
        }

        final prevCompleted = [
          for (var gi = 0; gi < level.gates.length; gi++)
            if (filled[gi] >= level.gates[gi].requiredCount) gi,
        ].length;
        for (final m in pickMove) {
          final curOpen = LevelSolver.activeGateIndicesFor(
            level.gates,
            filled,
            level.dualGateMode,
          );
          int? matchedIdx;
          for (final gi in curOpen) {
            if (level.gates[gi].arrowColor == m.arrowColor) {
              matchedIdx = gi;
              break;
            }
          }
          if (matchedIdx != null) {
            filled[matchedIdx]++;
          } else {
            buf.add(m.arrowColor);
          }
        }

        var drained = true;
        while (drained) {
          drained = false;
          final curOpen = LevelSolver.activeGateIndicesFor(
            level.gates,
            filled,
            level.dualGateMode,
          );
          for (final gi in curOpen) {
            final pos = buf.indexOf(level.gates[gi].arrowColor);
            if (pos != -1) {
              buf.removeAt(pos);
              filled[gi]++;
              drained = true;
              break;
            }
          }
        }

        final afterCompleted = [
          for (var gi = 0; gi < level.gates.length; gi++)
            if (filled[gi] >= level.gates[gi].requiredCount) gi,
        ].length;
        final rotSteps = (afterCompleted - prevCompleted) % 4;
        if (rotSteps > 0) {
          for (var j = 0; j < alive.length; j++) {
            final a = alive[j];
            if (a.isTurntable) {
              var d = a.direction;
              for (var k = 0; k < rotSteps; k++) {
                d = d.rotatedClockwise;
              }
              alive[j] = a.copyWith(direction: d);
            }
          }
        }

        // Dispense ready tunnel arrows whose mouth cell just opened.
        for (var i = 0; i < tunnels.length; i++) {
          final tu = tunnels[i];
          if (tu.queue.isNotEmpty && !occupied[tu.spawnRow][tu.spawnCol]) {
            final spawned = tu.queue.first.copyWith(
              row: tu.spawnRow,
              col: tu.spawnCol,
              direction: tu.exitDirection,
            );
            alive.add(spawned);
            occupied[tu.spawnRow][tu.spawnCol] = true;
            tunnels[i] = tu.copyWith(queue: tu.queue.sublist(1));
          }
        }

        final doneAll = alive.isEmpty && tunnels.every((tu) => tu.isEmpty);
        if (buf.length >= level.bufferCapacity && !(doneAll && buf.isEmpty)) {
          won = false;
          break;
        }
      }

      if (won &&
          tunnels.every((tu) => tu.isEmpty) &&
          buf.isEmpty &&
          LevelSolver.activeGateIndicesFor(
            level.gates,
            filled,
            level.dualGateMode,
          ).isEmpty) {
        wins++;
      }
    }

    return wins / trials;
  }

  static bool _sequenceFitsBuffer(
    List<ArrowColor> seq,
    List<ColorGate> gates,
    int maxAllowedBuffer, {
    bool dualGateMode = false,
  }) {
    final buf = <ArrowColor>[];
    final filled = List<int>.filled(gates.length, 0);
    for (final c in seq) {
      final open = LevelSolver.activeGateIndicesFor(gates, filled, dualGateMode);
      int? matched;
      for (final gi in open) {
        if (gates[gi].arrowColor == c) {
          matched = gi;
          break;
        }
      }
      if (matched != null) {
        filled[matched]++;
      } else {
        buf.add(c);
      }
      var drained = true;
      while (drained) {
        drained = false;
        final curOpen =
            LevelSolver.activeGateIndicesFor(gates, filled, dualGateMode);
        for (final gi in curOpen) {
          final matchPos = buf.indexOf(gates[gi].arrowColor);
          if (matchPos != -1) {
            buf.removeAt(matchPos);
            filled[gi]++;
            drained = true;
            break;
          }
        }
      }
      if (buf.length > maxAllowedBuffer) {
        return false;
      }
    }
    return buf.isEmpty &&
        LevelSolver.activeGateIndicesFor(gates, filled, dualGateMode).isEmpty;
  }
}
