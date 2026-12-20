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

class ArrowTile {
  final int id;
  final int row;
  final int col;
  final ArrowDirection direction;
  final ArrowColor arrowColor;

  const ArrowTile({
    required this.id,
    required this.row,
    required this.col,
    required this.direction,
    required this.arrowColor,
  });

  ArrowTile copyWith({int? row, int? col}) {
    return ArrowTile(
      id: id,
      row: row ?? this.row,
      col: col ?? this.col,
      direction: direction,
      arrowColor: arrowColor,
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
  });
}
