import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'solver.dart';

class ClearLaneGame extends FlameGame with TapCallbacks {
  ClearLaneLevel level;
  bool isDarkMode;
  final void Function(ArrowTile arrow) onArrowCleared;
  final void Function() onArrowBlocked;

  late List<ArrowTile> activeArrows;
  final Map<int, _ArrowVisual> _visuals = {};
  final List<_BurstParticle> _particles = [];

  int? hintedArrowId;
  double _shakeTime = 0;
  final _rng = Random();

  // Board geometry computed dynamically from canvas size
  double _cellSize = 56;
  double _boardLeft = 0;
  double _boardTop = 0;
  double _boardWidth = 0;
  double _boardHeight = 0;

  ClearLaneGame({
    required this.level,
    required this.isDarkMode,
    required this.onArrowCleared,
    required this.onArrowBlocked,
  }) {
    activeArrows = List<ArrowTile>.from(level.arrows);
  }

  @override
  Color backgroundColor() => Colors.transparent;

  void loadLevel(ClearLaneLevel newLevel, {bool? darkMode}) {
    level = newLevel;
    if (darkMode != null) isDarkMode = darkMode;
    activeArrows = List<ArrowTile>.from(newLevel.arrows);
    hintedArrowId = null;
    _particles.clear();
    _rebuildVisuals();
  }

  void restoreArrows(List<ArrowTile> arrows) {
    activeArrows = List<ArrowTile>.from(arrows);
    hintedArrowId = null;
    _rebuildVisuals();
  }

  void setHint(int? arrowId) {
    hintedArrowId = arrowId;
  }

  void setDarkMode(bool dark) {
    isDarkMode = dark;
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _computeLayout();
    _rebuildVisuals();
  }

  void _computeLayout() {
    if (size.x <= 0 || size.y <= 0) return;
    const padding = 16.0;
    final availW = max(100.0, size.x - padding * 2);
    final availH = max(100.0, size.y - padding * 2);
    _cellSize = min(availW / level.cols, availH / level.rows);
    _boardWidth = _cellSize * level.cols;
    _boardHeight = _cellSize * level.rows;
    _boardLeft = (size.x - _boardWidth) / 2;
    _boardTop = (size.y - _boardHeight) / 2;
  }

  Offset _cellCenter(int row, int col) {
    return Offset(
      _boardLeft + (col + 0.5) * _cellSize,
      _boardTop + (row + 0.5) * _cellSize,
    );
  }

  void _rebuildVisuals() {
    _visuals.clear();
    for (final a in activeArrows) {
      final pos = _cellCenter(a.row, a.col);
      _visuals[a.id] = _ArrowVisual(tile: a, pos: pos);
    }
  }

  @override
  void onTapDown(TapDownEvent event) {
    final tap = event.localPosition;
    // Hit test active non-exiting arrows
    for (final arrow in List<ArrowTile>.from(activeArrows)) {
      final vis = _visuals[arrow.id];
      if (vis == null || vis.isExiting) continue;
      final rect = Rect.fromCenter(
        center: vis.pos,
        width: _cellSize * 0.9,
        height: _cellSize * 0.9,
      );
      if (rect.contains(Offset(tap.x, tap.y))) {
        _handleArrowTap(arrow, vis);
        return;
      }
    }
  }

  void _handleArrowTap(ArrowTile arrow, _ArrowVisual vis) {
    final occupied = List.generate(
      level.rows,
      (_) => List<bool>.filled(level.cols, false),
    );
    for (final a in activeArrows) {
      occupied[a.row][a.col] = true;
    }

    final clear = LevelSolver.isArrowUnblocked(
      arrow,
      level.rows,
      level.cols,
      occupied,
    );

    if (clear) {
      hintedArrowId = null;
      activeArrows.removeWhere((e) => e.id == arrow.id);
      vis.isExiting = true;
      _spawnParticles(vis.pos, arrow.arrowColor.color);
      onArrowCleared(arrow);
    } else {
      // Blocked: bump & micro-screen shake
      vis.bumpTimer = 0.22;
      _shakeTime = 0.16;
      onArrowBlocked();
    }
  }

  void _spawnParticles(Offset origin, Color color) {
    for (var i = 0; i < 10; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = 60 + _rng.nextDouble() * 140;
      _particles.add(
        _BurstParticle(
          pos: origin,
          vel: Offset(cos(angle) * speed, sin(angle) * speed),
          color: color,
          life: 0.35 + _rng.nextDouble() * 0.2,
          radius: 3 + _rng.nextDouble() * 3.5,
        ),
      );
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_shakeTime > 0) {
      _shakeTime = max(0, _shakeTime - dt);
    }

    // Animate exiting & bumped arrows
    final toRemove = <int>[];
    for (final entry in _visuals.entries) {
      final vis = entry.value;
      if (vis.isExiting) {
        final speed = _cellSize * 14.0;
        final delta = switch (vis.tile.direction) {
          ArrowDirection.up => Offset(0, -speed * dt),
          ArrowDirection.down => Offset(0, speed * dt),
          ArrowDirection.left => Offset(-speed * dt, 0),
          ArrowDirection.right => Offset(speed * dt, 0),
        };
        vis.pos += delta;
        if (vis.pos.dx < -_cellSize ||
            vis.pos.dx > size.x + _cellSize ||
            vis.pos.dy < -_cellSize ||
            vis.pos.dy > size.y + _cellSize) {
          toRemove.add(entry.key);
        }
      } else if (vis.bumpTimer > 0) {
        vis.bumpTimer = max(0, vis.bumpTimer - dt);
      }
    }
    for (final id in toRemove) {
      _visuals.remove(id);
    }

    // Update particles
    for (final p in _particles) {
      p.pos += p.vel * dt;
      p.life -= dt;
    }
    _particles.removeWhere((p) => p.life <= 0);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (_cellSize <= 0) return;

    canvas.save();
    if (_shakeTime > 0) {
      final dx = (_rng.nextDouble() - 0.5) * 6.0;
      final dy = (_rng.nextDouble() - 0.5) * 6.0;
      canvas.translate(dx, dy);
    }

    // Draw board background
    final boardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        _boardLeft - 8,
        _boardTop - 8,
        _boardWidth + 16,
        _boardHeight + 16,
      ),
      const Radius.circular(20),
    );
    final boardPaint = Paint()
      ..color = isDarkMode ? const Color(0xFF1A1D26) : const Color(0xFFE9EEF5);
    canvas.drawRRect(boardRect, boardPaint);

    // Draw subtle grid slots
    final slotPaint = Paint()
      ..color = isDarkMode ? const Color(0xFF232735) : const Color(0xFFDCE3EE);
    for (var r = 0; r < level.rows; r++) {
      for (var c = 0; c < level.cols; c++) {
        final center = _cellCenter(r, c);
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: _cellSize * 0.84,
            height: _cellSize * 0.84,
          ),
          const Radius.circular(12),
        );
        canvas.drawRRect(rect, slotPaint);
      }
    }

    // Draw arrows
    for (final vis in _visuals.values) {
      _drawArrowTile(canvas, vis);
    }

    // Draw particles
    for (final p in _particles) {
      final paint = Paint()..color = p.color.withOpacity(p.life.clamp(0.0, 1.0));
      canvas.drawCircle(p.pos, p.radius, paint);
    }

    canvas.restore();
  }

  void _drawArrowTile(Canvas canvas, _ArrowVisual vis) {
    var center = vis.pos;
    if (vis.bumpTimer > 0) {
      final bump = sin(vis.bumpTimer * pi / 0.22) * (_cellSize * 0.12);
      center += switch (vis.tile.direction) {
        ArrowDirection.up => Offset(0, -bump),
        ArrowDirection.down => Offset(0, bump),
        ArrowDirection.left => Offset(-bump, 0),
        ArrowDirection.right => Offset(bump, 0),
      };
    }

    final tileSize = _cellSize * 0.84;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: tileSize, height: tileSize),
      const Radius.circular(13),
    );

    // Shadow
    canvas.drawRRect(
      rrect.shift(const Offset(0, 3)),
      Paint()..color = Colors.black.withOpacity(0.18),
    );

    // Tile fill
    canvas.drawRRect(
      rrect,
      Paint()..color = vis.tile.arrowColor.color,
    );

    // Hint glow ring
    if (hintedArrowId == vis.tile.id && !vis.isExiting) {
      canvas.drawRRect(
        rrect.inflate(3),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }

    // Draw crisp directional arrow
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final angle = switch (vis.tile.direction) {
      ArrowDirection.up => -pi / 2,
      ArrowDirection.down => pi / 2,
      ArrowDirection.left => pi,
      ArrowDirection.right => 0.0,
    };
    canvas.rotate(angle);

    final arrowPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = max(2.6, tileSize * 0.085)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final half = tileSize * 0.24;
    final path = Path()
      ..moveTo(-half, 0)
      ..lineTo(half, 0)
      ..moveTo(half * 0.2, -half * 0.72)
      ..lineTo(half, 0)
      ..lineTo(half * 0.2, half * 0.72);
    canvas.drawPath(path, arrowPaint);
    canvas.restore();

    // Draw subtle colorblind geometric shape badge in top-right corner
    final badgePos = Offset(
      center.dx + tileSize * 0.27,
      center.dy - tileSize * 0.27,
    );
    _drawColorblindShape(
      canvas,
      badgePos,
      tileSize * 0.095,
      vis.tile.arrowColor.shape,
    );
  }

  void _drawColorblindShape(
    Canvas canvas,
    Offset c,
    double r,
    ArrowShape shape,
  ) {
    final p = Paint()..color = Colors.white.withOpacity(0.88);
    switch (shape) {
      case ArrowShape.circle:
        canvas.drawCircle(c, r, p);
      case ArrowShape.square:
        canvas.drawRect(Rect.fromCenter(center: c, width: r * 1.7, height: r * 1.7), p);
      case ArrowShape.triangle:
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r, c.dy + r * 0.85)
          ..lineTo(c.dx - r, c.dy + r * 0.85)
          ..close();
        canvas.drawPath(path, p);
      case ArrowShape.diamond:
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r, c.dy)
          ..lineTo(c.dx, c.dy + r)
          ..lineTo(c.dx - r, c.dy)
          ..close();
        canvas.drawPath(path, p);
      case ArrowShape.star:
        canvas.drawCircle(c, r * 0.55, p);
        canvas.drawCircle(c, r, Paint()..color = Colors.white.withOpacity(0.85)..style = PaintingStyle.stroke..strokeWidth = 1.4);
      case ArrowShape.hexagon:
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final a = (pi / 3) * i - pi / 6;
          final pt = Offset(c.dx + r * cos(a), c.dy + r * sin(a));
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, p);
    }
  }
}

class _ArrowVisual {
  final ArrowTile tile;
  Offset pos;
  bool isExiting = false;
  double bumpTimer = 0;

  _ArrowVisual({required this.tile, required this.pos});
}

class _BurstParticle {
  Offset pos;
  Offset vel;
  Color color;
  double life;
  double radius;

  _BurstParticle({
    required this.pos,
    required this.vel,
    required this.color,
    required this.life,
    required this.radius,
  });
}
