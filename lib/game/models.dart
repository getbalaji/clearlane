import 'package:flutter/material.dart';

enum ArrowDirection { up, down, left, right }

extension ArrowDirectionX on ArrowDirection {
  ArrowDirection get rotatedClockwise => switch (this) {
        ArrowDirection.up => ArrowDirection.right,
        ArrowDirection.right => ArrowDirection.down,
        ArrowDirection.down => ArrowDirection.left,
        ArrowDirection.left => ArrowDirection.up,
      };

  ArrowDirection get rotatedCounterClockwise => switch (this) {
        ArrowDirection.up => ArrowDirection.left,
        ArrowDirection.left => ArrowDirection.down,
        ArrowDirection.down => ArrowDirection.right,
        ArrowDirection.right => ArrowDirection.up,
      };
}

enum ArrowShape { circle, triangle, square, star, diamond, hexagon }

enum ArrowColor {
  coral(Color(0xFFFF4F64), ArrowShape.circle, '🟥'),
  ocean(Color(0xFF1F96F5), ArrowShape.triangle, '🟦'),
  emerald(Color(0xFF00C996), ArrowShape.square, '🟩'),
  amber(Color(0xFFFFD02C), ArrowShape.star, '🟨'),
  violet(Color(0xFFCC5ED9), ArrowShape.diamond, '🟪'),
  tangerine(Color(0xFFFF8624), ArrowShape.hexagon, '🟧');

  final Color color;
  final ArrowShape shape;
  final String emoji;

  const ArrowColor(this.color, this.shape, this.emoji);
}

enum LevelDifficulty { flow, hard, relief }

/// Immovable stone obstacle occupying a grid cell (Stage 2+ mechanic).
class StoneBlocker {
  final int row;
  final int col;

  const StoneBlocker({
    required this.row,
    required this.col,
  });
}

/// Twin warp portal pair sitting on empty grid cells (Stage 7+ mechanic).
/// An arrow's exit ray entering (rowA, colA) continues seamlessly from
/// (rowB, colB) in the same direction (and vice versa).
class PortalPair {
  final int id;
  final int rowA;
  final int colA;
  final int rowB;
  final int colB;

  const PortalPair({
    required this.id,
    required this.rowA,
    required this.colA,
    required this.rowB,
    required this.colB,
  });

  Color get color => id.isEven ? const Color(0xFF00E5FF) : const Color(0xFFE879F9);
}

class ArrowTile {
  final int id;
  final int row;
  final int col;
  final ArrowDirection direction;
  final ArrowColor arrowColor;

  /// Mystery `?` Arrow (Stage 3+): color & shape remain hidden while blocked,
  /// and reveal automatically the moment the arrow's exit ray becomes clear.
  final bool isMystery;
  final bool isRevealed;

  /// Ice 2-Tap Arrow (Stage 4+): when > 0, first unblocked tap cracks the
  /// frost shell (0 moves penalty); second tap launches the arrow cleanly.
  final int iceHitsRemaining;

  /// Key & Lock Arrows (Stage 5+): launching a golden Key arrow unlocks all
  /// locked arrows on the board; locked arrows cannot be tapped until unlocked.
  final bool isKey;
  final bool isLocked;

  /// 2-Tile Long Arrow (Stage 6+): length 2 occupies both head (row, col) and
  /// tail one cell opposite `direction`.
  final int length;

  /// Countdown Bomb Arrow (Stage 8+): ticks down by 1 per successful launch
  /// of another arrow; launching the bomb arrow defuses it, hitting 0 detonates.
  final int? bombMovesRemaining;

  /// Linked / Coupled Pair Arrow (Stage 11+): two orthogonally adjacent
  /// length-1 arrows sharing the same non-null `linkGroupId` launch atomically
  /// in 1 tap only when BOTH exit rays are clear and unlocked.
  final int? linkGroupId;

  /// Rotating Turntable Arrow (Stage 12+): length-1 arrow on a compass dial
  /// that rotates 90° clockwise deterministically each time a Color Gate completes.
  final bool isTurntable;

  const ArrowTile({
    required this.id,
    required this.row,
    required this.col,
    required this.direction,
    required this.arrowColor,
    this.isMystery = false,
    this.isRevealed = false,
    this.iceHitsRemaining = 0,
    this.isKey = false,
    this.isLocked = false,
    this.length = 1,
    this.bombMovesRemaining,
    this.linkGroupId,
    this.isTurntable = false,
  });

  bool get isHiddenMystery => isMystery && !isRevealed;
  bool get isFrozen => iceHitsRemaining > 0;
  bool get isBomb => bombMovesRemaining != null;
  bool get isLinked => linkGroupId != null;
  ArrowDirection get rotatedClockwise => direction.rotatedClockwise;

  int get tailRow => switch (direction) {
        ArrowDirection.up => row + (length - 1),
        ArrowDirection.down => row - (length - 1),
        ArrowDirection.left || ArrowDirection.right => row,
      };

  int get tailCol => switch (direction) {
        ArrowDirection.left => col + (length - 1),
        ArrowDirection.right => col - (length - 1),
        ArrowDirection.up || ArrowDirection.down => col,
      };

  List<(int, int)> get occupiedCells =>
      length >= 2 ? [(row, col), (tailRow, tailCol)] : [(row, col)];

  ArrowTile copyWith({
    int? row,
    int? col,
    ArrowDirection? direction,
    bool? isMystery,
    bool? isRevealed,
    int? iceHitsRemaining,
    bool? isKey,
    bool? isLocked,
    int? length,
    int? bombMovesRemaining,
    bool clearBomb = false,
    int? linkGroupId,
    bool clearLinkGroup = false,
    bool? isTurntable,
  }) {
    return ArrowTile(
      id: id,
      row: row ?? this.row,
      col: col ?? this.col,
      direction: direction ?? this.direction,
      arrowColor: arrowColor,
      isMystery: isMystery ?? this.isMystery,
      isRevealed: isRevealed ?? this.isRevealed,
      iceHitsRemaining: iceHitsRemaining ?? this.iceHitsRemaining,
      isKey: isKey ?? this.isKey,
      isLocked: isLocked ?? this.isLocked,
      length: length ?? this.length,
      bombMovesRemaining:
          clearBomb ? null : (bombMovesRemaining ?? this.bombMovesRemaining),
      linkGroupId: clearLinkGroup ? null : (linkGroupId ?? this.linkGroupId),
      isTurntable: isTurntable ?? this.isTurntable,
    );
  }
}

class ColorGate {
  final ArrowColor arrowColor;
  final int requiredCount;
  int filledCount;

  ColorGate({
    required this.arrowColor,
    this.requiredCount = 3,
    this.filledCount = 0,
  });

  bool get isComplete => filledCount >= requiredCount;
  int get remaining => requiredCount - filledCount;

  ColorGate clone() => ColorGate(
        arrowColor: arrowColor,
        requiredCount: requiredCount,
        filledCount: filledCount,
      );
}

/// One-way dispenser tunnel occupying a fixed grid cell (Stage 13+ mechanic).
/// Acts as an immovable obstacle on `(row, col)`. Whenever the single exit-mouth
/// cell `(spawnRow, spawnCol)` becomes empty, the front queued arrow slides out
/// facing `exitDirection`.
class DispenserTunnel {
  final int id;
  final int row;
  final int col;
  final ArrowDirection exitDirection;
  final List<ArrowTile> queue;

  const DispenserTunnel({
    required this.id,
    required this.row,
    required this.col,
    required this.exitDirection,
    required this.queue,
  });

  bool get isEmpty => queue.isEmpty;
  int get remaining => queue.length;
  ArrowTile? get nextArrow => queue.isEmpty ? null : queue.first;

  int get spawnRow => switch (exitDirection) {
        ArrowDirection.up => row - 1,
        ArrowDirection.down => row + 1,
        ArrowDirection.left || ArrowDirection.right => row,
      };

  int get spawnCol => switch (exitDirection) {
        ArrowDirection.left => col - 1,
        ArrowDirection.right => col + 1,
        ArrowDirection.up || ArrowDirection.down => col,
      };

  DispenserTunnel clone() => DispenserTunnel(
        id: id,
        row: row,
        col: col,
        exitDirection: exitDirection,
        queue: List<ArrowTile>.from(queue),
      );

  DispenserTunnel copyWith({List<ArrowTile>? queue}) => DispenserTunnel(
        id: id,
        row: row,
        col: col,
        exitDirection: exitDirection,
        queue: queue ?? this.queue,
      );
}

class ClearLaneLevel {
  final int seed;
  final int stageNumber;
  final bool isDaily;
  final String? dailyLabel;
  final int rows;
  final int cols;
  final int bufferCapacity;
  final LevelDifficulty difficulty;
  final List<ArrowTile> arrows;
  final List<ColorGate> gates;
  final List<StoneBlocker> stones;
  final List<PortalPair> portals;
  final bool dualGateMode;
  final List<DispenserTunnel> tunnels;

  const ClearLaneLevel({
    required this.seed,
    required this.stageNumber,
    required this.isDaily,
    this.dailyLabel,
    required this.rows,
    required this.cols,
    required this.bufferCapacity,
    required this.difficulty,
    required this.arrows,
    required this.gates,
    this.stones = const [],
    this.portals = const [],
    this.dualGateMode = false,
    this.tunnels = const [],
  });

  int get totalArrowCount =>
      arrows.length + tunnels.fold<int>(0, (sum, t) => sum + t.queue.length);

  List<ArrowTile> get allArrows => [
        ...arrows,
        for (final t in tunnels) ...t.queue,
      ];
}

class ParEstimate {
  final int parEffort;
  final int parParks;

  const ParEstimate({
    required this.parEffort,
    required this.parParks,
  });
}

class RunTelemetry {
  final int arrowCount;
  final int bufferParks;
  final int blockedTaps;
  final int undosUsed;
  final int maxCombo;
  final int maxDrainChain;
  final int peakBufferCount;
  final int elapsedSeconds;
  final int? timeLimitSeconds;
  final int? timeRemainingSeconds;

  const RunTelemetry({
    required this.arrowCount,
    required this.bufferParks,
    required this.blockedTaps,
    required this.undosUsed,
    required this.maxCombo,
    required this.maxDrainChain,
    required this.peakBufferCount,
    required this.elapsedSeconds,
    this.timeLimitSeconds,
    this.timeRemainingSeconds,
  });

  /// Model B Efficiency Moves: Arrows + Buffer Parks + Blocked Taps + Undos.
  int get playerEffort => arrowCount + bufferParks + blockedTaps + undosUsed;
}

class LocalRunRecord {
  final int score;
  final int playerEffort;
  final int parEffort;
  final int elapsedSeconds;
  final int stars;
  final bool isGenius;
  final int timestampMs;

  const LocalRunRecord({
    required this.score,
    required this.playerEffort,
    required this.parEffort,
    required this.elapsedSeconds,
    required this.stars,
    required this.isGenius,
    required this.timestampMs,
  });

  Map<String, dynamic> toJson() => {
        'score': score,
        'effort': playerEffort,
        'par': parEffort,
        'time': elapsedSeconds,
        'stars': stars,
        'genius': isGenius,
        'ts': timestampMs,
      };

  factory LocalRunRecord.fromJson(Map<String, dynamic> json) {
    int readInt(String key, int fallback) {
      final v = json[key];
      if (v is num && v.isFinite) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    final rawStars = readInt('stars', 1);
    return LocalRunRecord(
      score: readInt('score', 0).clamp(0, 99999999),
      playerEffort: readInt('effort', 0).clamp(0, 99999),
      parEffort: readInt('par', 0).clamp(0, 99999),
      elapsedSeconds: readInt('time', 0).clamp(0, 8640000),
      stars: rawStars.clamp(1, 5),
      isGenius: json['genius'] == true,
      timestampMs: readInt('ts', 0).clamp(0, 9999999999999),
    );
  }
}

class PlayStyleMetrics {
  final int planning;
  final int precision;
  final int memory;
  final int speed;
  final int focus;

  const PlayStyleMetrics({
    required this.planning,
    required this.precision,
    required this.memory,
    required this.speed,
    required this.focus,
  });

  Map<String, dynamic> toJson() => {
        'pl': planning,
        'pr': precision,
        'me': memory,
        'sp': speed,
        'fo': focus,
      };

  factory PlayStyleMetrics.fromJson(Map<String, dynamic> json) {
    int readMetric(String key) {
      final v = json[key];
      final n = (v is num && v.isFinite)
          ? v.toInt()
          : (v is String ? (int.tryParse(v) ?? 50) : 50);
      return n.clamp(0, 100);
    }

    return PlayStyleMetrics(
      planning: readMetric('pl'),
      precision: readMetric('pr'),
      memory: readMetric('me'),
      speed: readMetric('sp'),
      focus: readMetric('fo'),
    );
  }
}
