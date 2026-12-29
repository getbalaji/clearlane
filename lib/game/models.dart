import 'package:flutter/material.dart';

enum ArrowDirection { up, down, left, right }

enum ArrowShape { circle, triangle, square, star, diamond, hexagon }

enum ArrowColor {
  coral(Color(0xFFFF595E), ArrowShape.circle, '🟥'),
  ocean(Color(0xFF1982C4), ArrowShape.triangle, '🟦'),
  emerald(Color(0xFF2EC4B6), ArrowShape.square, '🟩'),
  amber(Color(0xFFFFCA3A), ArrowShape.star, '🟨'),
  violet(Color(0xFF8338EC), ArrowShape.diamond, '🟪'),
  tangerine(Color(0xFFFF924C), ArrowShape.hexagon, '🟧');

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

  const ArrowTile({
    required this.id,
    required this.row,
    required this.col,
    required this.direction,
    required this.arrowColor,
    this.isMystery = false,
    this.isRevealed = false,
    this.iceHitsRemaining = 0,
  });

  bool get isHiddenMystery => isMystery && !isRevealed;
  bool get isFrozen => iceHitsRemaining > 0;

  ArrowTile copyWith({
    int? row,
    int? col,
    bool? isMystery,
    bool? isRevealed,
    int? iceHitsRemaining,
  }) {
    return ArrowTile(
      id: id,
      row: row ?? this.row,
      col: col ?? this.col,
      direction: direction,
      arrowColor: arrowColor,
      isMystery: isMystery ?? this.isMystery,
      isRevealed: isRevealed ?? this.isRevealed,
      iceHitsRemaining: iceHitsRemaining ?? this.iceHitsRemaining,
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
  });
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
