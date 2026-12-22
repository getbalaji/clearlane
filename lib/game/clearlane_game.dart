import 'dart:math';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import 'models.dart';

class ClearLaneGame extends FlameGame with TapCallbacks {
  ClearLaneLevel level;
  ClearLaneTheme theme;
  final void Function(ArrowTile arrow) onArrowCleared;
  final void Function() onArrowBlocked;

  late List<ArrowTile> activeArrows;
  final Map<int, _ArrowVisual> _visuals = {};
  final List<_BurstParticle> _particles = [];
  final List<_FloatingPopup> _popups = [];
  final List<_LaneBeam> _beams = [];

  int? hintedArrowId;
  int? guidedArrowId;
  bool inputLocked = false;
  bool _pendingAnimateEntrance = true;
  double _shakeTime = 0;
  double _elapsed = 0;
  final _rng = Random();

  double _cellSize = 56;
  double _boardLeft = 0;
  double _boardTop = 0;
  double _boardWidth = 0;
  double _boardHeight = 0;

  ClearLaneGame({
    required this.level,
    required this.theme,
    required this.onArrowCleared,
    required this.onArrowBlocked,
  }) {
    activeArrows = List<ArrowTile>.from(level.arrows);
  }

  @override
  Color backgroundColor() => Colors.transparent;

  void loadLevel(ClearLaneLevel newLevel, {ClearLaneTheme? newTheme}) {
    level = newLevel;
    if (newTheme != null) theme = newTheme;
    activeArrows = List<ArrowTile>.from(newLevel.arrows);
    hintedArrowId = null;
    guidedArrowId = null;
    inputLocked = false;
    _pendingAnimateEntrance = true;
    _particles.clear();
    _popups.clear();
    _beams.clear();
    _visuals.clear();
    if (hasLayout) {
      _computeLayout();
      _rebuildVisuals(animateEntrance: true);
    }
  }

  void restoreArrows(List<ArrowTile> arrows) {
    activeArrows = List<ArrowTile>.from(arrows);
    hintedArrowId = null;
    _pendingAnimateEntrance = false;
    _beams.clear();
    _visuals.clear();
    if (hasLayout) {
      _computeLayout();
      _rebuildVisuals(animateEntrance: false);
    }
  }

  void setHint(int? arrowId) {
    hintedArrowId = arrowId;
  }

  void setGuidedArrow(int? arrowId) {
    guidedArrowId = arrowId;
  }

  void setInputLocked(bool locked) {
    inputLocked = locked;
  }

  void setTheme(ClearLaneTheme newTheme) {
    theme = newTheme;
  }

  void triggerComboPopup(int combo, ArrowTile arrow) {
    if (combo < 2) return;
    final pos = _cellCenter(arrow.row, arrow.col);
    final label = switch (combo) {
      2 => 'x2 NICE!',
      3 => 'x3 FLOW!',
      4 => 'x4 SUPER!',
      _ => 'x$combo ON FIRE!',
    };
    final color = combo >= 4
        ? const Color(0xFFFFCA3A)
        : (combo == 3 ? const Color(0xFF2EC4B6) : Colors.white);
    _popups.add(_FloatingPopup(
      text: label,
      pos: pos.translate(0, -_cellSize * 0.25),
      color: color,
    ));
  }

  void triggerWinCelebration() {
    if (!hasLayout) return;
    final center = Offset(size.x / 2, size.y / 2);
    const colors = [
      Color(0xFFFF595E),
      Color(0xFF1982C4),
      Color(0xFF2EC4B6),
      Color(0xFFFFCA3A),
      Color(0xFF8338EC),
      Color(0xFFFF924C),
    ];
    for (var i = 0; i < 42; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = 120 + _rng.nextDouble() * 320;
      _particles.add(_BurstParticle(
        pos: center,
        vel: Offset(cos(angle) * speed, sin(angle) * speed - 90),
        color: colors[i % colors.length],
        life: 0.65 + _rng.nextDouble() * 0.45,
        maxLife: 1.1,
        radius: 4 + _rng.nextDouble() * 4.5,
        gravity: 340,
      ));
    }
    _popups.add(_FloatingPopup(
      text: 'CLEAR!',
      pos: center,
      color: const Color(0xFFFFCA3A),
      baseFontSize: 28,
    ));
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _computeLayout();
    if (_visuals.isEmpty) {
      _rebuildVisuals(animateEntrance: _pendingAnimateEntrance);
    } else {
      for (final vis in _visuals.values) {
        if (!vis.isExiting) {
          vis.pos = _cellCenter(vis.tile.row, vis.tile.col);
          vis.originPos = vis.pos;
        }
      }
    }
  }

  void _computeLayout() {
    if (!hasLayout || size.x <= 0 || size.y <= 0) return;
    const padding = 18.0;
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

  void _rebuildVisuals({required bool animateEntrance}) {
    _visuals.clear();
    for (var i = 0; i < activeArrows.length; i++) {
      final a = activeArrows[i];
      final pos = _cellCenter(a.row, a.col);
      _visuals[a.id] = _ArrowVisual(
        tile: a,
        pos: pos,
        originPos: pos,
        spawnDelay: animateEntrance ? min(0.32, i * 0.018) : 0,
        spawnProgress: animateEntrance ? 0 : 1,
      );
    }
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (inputLocked) return;
    final tap = event.localPosition;
    for (final arrow in List<ArrowTile>.from(activeArrows)) {
      final vis = _visuals[arrow.id];
      if (vis == null || vis.isExiting) continue;
      final rect = Rect.fromCenter(
        center: vis.pos,
        width: _cellSize * 0.94,
        height: _cellSize * 0.94,
      );
      if (rect.contains(Offset(tap.x, tap.y))) {
        _handleArrowTap(arrow, vis);
        return;
      }
    }
  }

  ArrowTile? _findFirstBlocker(ArrowTile arrow) {
    final map = <int, ArrowTile>{};
    for (final a in activeArrows) {
      map[a.row * level.cols + a.col] = a;
    }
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
      if (nr < 0 || nr >= level.rows || nc < 0 || nc >= level.cols) {
        return null;
      }
      final hit = map[nr * level.cols + nc];
      if (hit != null) return hit;
    }
  }

  Offset _directionUnit(ArrowDirection dir) {
    return switch (dir) {
      ArrowDirection.up => const Offset(0, -1),
      ArrowDirection.down => const Offset(0, 1),
      ArrowDirection.left => const Offset(-1, 0),
      ArrowDirection.right => const Offset(1, 0),
    };
  }

  Offset _edgeExitPoint(Offset start, ArrowDirection dir) {
    return switch (dir) {
      ArrowDirection.up => Offset(start.dx, _boardTop - 10),
      ArrowDirection.down => Offset(start.dx, _boardTop + _boardHeight + 10),
      ArrowDirection.left => Offset(_boardLeft - 10, start.dy),
      ArrowDirection.right => Offset(_boardLeft + _boardWidth + 10, start.dy),
    };
  }

  void _handleArrowTap(ArrowTile arrow, _ArrowVisual vis) {
    if (guidedArrowId != null && arrow.id != guidedArrowId) {
      final targetVis = _visuals[guidedArrowId!];
      if (targetVis != null) {
        targetVis.flashTimer = 0.30;
      }
      return;
    }

    final blocker = _findFirstBlocker(arrow);

    if (blocker == null) {
      hintedArrowId = null;
      activeArrows.removeWhere((e) => e.id == arrow.id);
      vis.isExiting = true;
      vis.exitElapsed = 0;
      vis.originPos = vis.pos;
      vis.trail.clear();
      _beams.add(_LaneBeam(
        start: vis.pos,
        end: _edgeExitPoint(vis.pos, arrow.direction),
        color: arrow.arrowColor.color,
      ));
      _spawnParticles(vis.pos, arrow.arrowColor.color, count: 14);
      onArrowCleared(arrow);
    } else {
      vis.bumpTimer = 0.24;
      final blockerVis = _visuals[blocker.id];
      if (blockerVis != null) {
        blockerVis.flashTimer = 0.30;
      }
      final unit = _directionUnit(arrow.direction);
      final sparkPos = vis.pos + unit * (_cellSize * 0.42);
      _spawnParticles(sparkPos, Colors.white, count: 6, speedScale: 0.65);
      _shakeTime = 0.16;
      onArrowBlocked();
    }
  }

  void _spawnParticles(
    Offset origin,
    Color color, {
    int count = 12,
    double speedScale = 1.0,
  }) {
    for (var i = 0; i < count; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = (70 + _rng.nextDouble() * 170) * speedScale;
      final life = 0.30 + _rng.nextDouble() * 0.25;
      _particles.add(_BurstParticle(
        pos: origin,
        vel: Offset(cos(angle) * speed, sin(angle) * speed),
        color: color,
        life: life,
        maxLife: life,
        radius: 2.8 + _rng.nextDouble() * 3.8,
      ));
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!hasLayout) return;
    final safeDt = min(dt, 0.05);
    _elapsed += safeDt;

    if (_shakeTime > 0) {
      _shakeTime = max(0, _shakeTime - safeDt);
    }

    final toRemove = <int>[];
    for (final entry in _visuals.entries) {
      final vis = entry.value;

      if (vis.spawnProgress < 1.0) {
        if (vis.spawnDelay > 0) {
          vis.spawnDelay = max(0, vis.spawnDelay - safeDt);
        } else {
          vis.spawnProgress = min(1.0, vis.spawnProgress + safeDt * 4.8);
        }
      }

      if (vis.flashTimer > 0) {
        vis.flashTimer = max(0, vis.flashTimer - safeDt);
      }

      if (vis.isExiting) {
        vis.exitElapsed += safeDt;
        final unit = _directionUnit(vis.tile.direction);

        const windUpDuration = 0.075;
        if (vis.exitElapsed < windUpDuration) {
          final t = vis.exitElapsed / windUpDuration;
          final pull = sin(t * pi) * (_cellSize * 0.18);
          vis.pos = vis.originPos - unit * pull;
          vis.scaleAlong = 1.0 - 0.14 * sin(t * pi);
          vis.scalePerp = 1.0 + 0.12 * sin(t * pi);
        } else {
          final launchT = vis.exitElapsed - windUpDuration;
          final speed = _cellSize * (6.2 + launchT * 42.0);
          vis.pos += unit * (speed * safeDt);
          vis.scaleAlong = min(1.24, 1.05 + launchT * 0.8);
          vis.scalePerp = max(0.84, 0.96 - launchT * 0.45);

          vis.trail.add(vis.pos);
          if (vis.trail.length > 10) {
            vis.trail.removeAt(0);
          }

          vis.sparkCooldown -= safeDt;
          if (vis.sparkCooldown <= 0) {
            vis.sparkCooldown = 0.025;
            _particles.add(_BurstParticle(
              pos: vis.pos - unit * (_cellSize * 0.25),
              vel: Offset(
                (_rng.nextDouble() - 0.5) * 45,
                (_rng.nextDouble() - 0.5) * 45,
              ),
              color: _lighten(vis.tile.arrowColor.color, 0.22),
              life: 0.24,
              maxLife: 0.24,
              radius: 3.0 + _rng.nextDouble() * 2.5,
            ));
          }

          final margin = _cellSize * 1.6;
          if (vis.pos.dx < -margin ||
              vis.pos.dx > size.x + margin ||
              vis.pos.dy < -margin ||
              vis.pos.dy > size.y + margin) {
            toRemove.add(entry.key);
          }
        }
      } else if (vis.bumpTimer > 0) {
        vis.bumpTimer = max(0, vis.bumpTimer - safeDt);
      }
    }

    for (final id in toRemove) {
      _visuals.remove(id);
    }

    for (final b in _beams) {
      b.life -= safeDt;
    }
    _beams.removeWhere((b) => b.life <= 0);

    for (final p in _particles) {
      p.vel = Offset(p.vel.dx, p.vel.dy + p.gravity * safeDt);
      p.pos += p.vel * safeDt;
      p.life -= safeDt;
    }
    _particles.removeWhere((p) => p.life <= 0);

    for (final pop in _popups) {
      pop.life -= safeDt;
      pop.pos = Offset(pop.pos.dx, pop.pos.dy - 48 * safeDt);
    }
    _popups.removeWhere((pop) => pop.life <= 0);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (_cellSize <= 0) return;

    canvas.save();
    if (_shakeTime > 0) {
      final strength = (_shakeTime / 0.16) * 6.5;
      final dx = (_rng.nextDouble() - 0.5) * strength;
      final dy = (_rng.nextDouble() - 0.5) * strength;
      canvas.translate(dx, dy);
    }

    final boardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        _boardLeft - 10,
        _boardTop - 10,
        _boardWidth + 20,
        _boardHeight + 20,
      ),
      const Radius.circular(24),
    );
    canvas.drawRRect(
      boardRect.shift(const Offset(0, 6)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 95 : 32),
    );
    canvas.drawRRect(
      boardRect,
      Paint()..color = theme.boardBg.withAlpha(theme.isDark ? 228 : 235),
    );
    canvas.drawRRect(
      boardRect,
      Paint()
        ..color = theme.accent.withAlpha(theme.isDark ? 55 : 70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final slotPaint = Paint()..color = theme.slotBg;
    for (var r = 0; r < level.rows; r++) {
      for (var c = 0; c < level.cols; c++) {
        final center = _cellCenter(r, c);
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: _cellSize * 0.84,
            height: _cellSize * 0.84,
          ),
          const Radius.circular(13),
        );
        canvas.drawRRect(rect, slotPaint);
      }
    }

    for (final b in _beams) {
      final t = (b.life / b.maxLife).clamp(0.0, 1.0);
      final beamPaint = Paint()
        ..color = b.color.withAlpha((110 * t).round())
        ..strokeWidth = _cellSize * 0.42 * t
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(b.start, b.end, beamPaint);
    }

    for (final vis in _visuals.values) {
      if (!vis.isExiting) {
        _drawArrowTile(canvas, vis);
      }
    }
    for (final vis in _visuals.values) {
      if (vis.isExiting) {
        _drawExitTrail(canvas, vis);
        _drawArrowTile(canvas, vis);
      }
    }

    for (final p in _particles) {
      final t = (p.life / p.maxLife).clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withAlpha((255 * t).round());
      canvas.drawCircle(p.pos, p.radius * (0.4 + 0.6 * t), paint);
    }

    for (final pop in _popups) {
      final t = (pop.life / pop.maxLife).clamp(0.0, 1.0);
      final scale = t > 0.75 ? 1.0 + (1.0 - t) * 0.8 : 1.0;
      final alpha = (255 * min(1.0, t * 1.6)).round();
      final tp = TextPainter(
        text: TextSpan(
          text: pop.text,
          style: TextStyle(
            color: pop.color.withAlpha(alpha),
            fontSize: pop.baseFontSize * scale,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.6,
            shadows: [
              Shadow(
                color: Colors.black.withAlpha((alpha * 0.65).round()),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(pop.pos.dx - tp.width / 2, pop.pos.dy - tp.height / 2),
      );
    }

    canvas.restore();
  }

  void _drawExitTrail(Canvas canvas, _ArrowVisual vis) {
    if (vis.trail.length < 2) return;
    final tileSize = _cellSize * 0.76;
    for (var i = 0; i < vis.trail.length - 1; i++) {
      final frac = (i + 1) / vis.trail.length;
      final p = Paint()
        ..color = vis.tile.arrowColor.color.withAlpha((130 * frac).round())
        ..strokeWidth = tileSize * 0.55 * frac
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(vis.trail[i], vis.trail[i + 1], p);
    }
  }

  void _drawArrowTile(Canvas canvas, _ArrowVisual vis) {
    if (vis.spawnProgress <= 0.01) return;

    var center = vis.pos;
    if (vis.bumpTimer > 0) {
      final bump = sin(vis.bumpTimer * pi / 0.24) * (_cellSize * 0.16);
      center += _directionUnit(vis.tile.direction) * bump;
    }

    final sp = vis.spawnProgress;
    final popScale = sp < 1.0 ? _easeOutBack(sp) : 1.0;

    final isHorizontal = vis.tile.direction == ArrowDirection.left ||
        vis.tile.direction == ArrowDirection.right;
    final sx = popScale * (isHorizontal ? vis.scaleAlong : vis.scalePerp);
    final sy = popScale * (isHorizontal ? vis.scalePerp : vis.scaleAlong);

    final tileSize = _cellSize * 0.85;
    final radius = Radius.circular(tileSize * 0.24);
    final depth = tileSize * 0.10;
    final baseColor = vis.tile.arrowColor.color;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(sx, sy);

    final faceRect = Rect.fromCenter(
      center: Offset(0, -depth * 0.35),
      width: tileSize,
      height: tileSize - depth * 0.4,
    );
    final faceRRect = RRect.fromRectAndRadius(faceRect, radius);
    final lipRRect = RRect.fromRectAndRadius(
      faceRect.shift(Offset(0, depth)),
      radius,
    );

    canvas.drawRRect(
      lipRRect.shift(const Offset(0, 3.5)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 110 : 52),
    );

    canvas.drawRRect(
      lipRRect,
      Paint()..color = _darken(baseColor, 0.22),
    );

    final faceGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        _lighten(baseColor, 0.14),
        baseColor,
        _darken(baseColor, 0.07),
      ],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(faceRect);
    canvas.drawRRect(faceRRect, Paint()..shader = faceGradient);

    final sheenRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        faceRect.left + tileSize * 0.12,
        faceRect.top + tileSize * 0.06,
        tileSize * 0.76,
        tileSize * 0.22,
      ),
      Radius.circular(tileSize * 0.14),
    );
    canvas.drawRRect(
      sheenRect,
      Paint()..color = Colors.white.withAlpha(65),
    );

    canvas.drawRRect(
      faceRRect.deflate(0.8),
      Paint()
        ..color = Colors.white.withAlpha(70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    if (vis.flashTimer > 0) {
      final ft = (vis.flashTimer / 0.30).clamp(0.0, 1.0);
      canvas.drawRRect(
        faceRRect.inflate(2.0),
        Paint()
          ..color = Colors.white.withAlpha((230 * ft).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }

    if (guidedArrowId != null && guidedArrowId != vis.tile.id && !vis.isExiting) {
      canvas.drawRRect(
        faceRRect,
        Paint()..color = Colors.black.withAlpha(115),
      );
    }

    if (guidedArrowId == vis.tile.id && !vis.isExiting) {
      final pulse = 0.5 + 0.5 * sin(_elapsed * 6.5);
      canvas.drawRRect(
        faceRRect.inflate(3.0 + pulse * 4.5),
        Paint()
          ..color = const Color(0xFFFFCA3A).withAlpha((185 + 70 * pulse).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.0,
      );
      // Friendly pulsing tap ripple at bottom-right of guided tile
      final tapCenter = Offset(tileSize * 0.24, tileSize * 0.24 - pulse * 5.0);
      canvas.drawCircle(
        tapCenter,
        tileSize * (0.14 + pulse * 0.06),
        Paint()
          ..color = const Color(0xFFFFCA3A).withAlpha((120 * (1.0 - pulse * 0.5)).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      canvas.drawCircle(
        tapCenter,
        tileSize * 0.08,
        Paint()..color = Colors.white.withAlpha(235),
      );
    } else if (hintedArrowId == vis.tile.id && !vis.isExiting) {
      final pulse = 0.5 + 0.5 * sin(_elapsed * 7.5);
      canvas.drawRRect(
        faceRRect.inflate(2.5 + pulse * 3.0),
        Paint()
          ..color = Colors.white.withAlpha((165 + 90 * pulse).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }

    canvas.save();
    canvas.translate(0, -depth * 0.35);
    final angle = switch (vis.tile.direction) {
      ArrowDirection.up => -pi / 2,
      ArrowDirection.down => pi / 2,
      ArrowDirection.left => pi,
      ArrowDirection.right => 0.0,
    };
    canvas.rotate(angle);

    final s = tileSize * 0.26;
    final arrowPath = Path()
      ..moveTo(-s * 0.92, -s * 0.33)
      ..lineTo(s * 0.02, -s * 0.33)
      ..lineTo(s * 0.02, -s * 0.84)
      ..lineTo(s * 0.98, 0)
      ..lineTo(s * 0.02, s * 0.84)
      ..lineTo(s * 0.02, s * 0.33)
      ..lineTo(-s * 0.92, s * 0.33)
      ..close();

    canvas.save();
    canvas.translate(0, 2.2);
    canvas.drawPath(
      arrowPath,
      Paint()..color = Colors.black.withAlpha(65),
    );
    canvas.restore();

    canvas.drawPath(arrowPath, Paint()..color = Colors.white);
    canvas.drawPath(
      arrowPath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.8, tileSize * 0.04)
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    final badgePos = Offset(
      faceRect.right - tileSize * 0.18,
      faceRect.top + tileSize * 0.18,
    );
    _drawColorblindShape(
      canvas,
      badgePos,
      tileSize * 0.085,
      vis.tile.arrowColor.shape,
    );

    canvas.restore();
  }

  void _drawColorblindShape(
    Canvas canvas,
    Offset c,
    double r,
    ArrowShape shape,
  ) {
    canvas.drawCircle(
      c,
      r * 1.35,
      Paint()..color = Colors.black.withAlpha(38),
    );
    final p = Paint()..color = Colors.white.withAlpha(235);
    switch (shape) {
      case ArrowShape.circle:
        canvas.drawCircle(c, r * 0.85, p);
      case ArrowShape.square:
        canvas.drawRect(
          Rect.fromCenter(center: c, width: r * 1.5, height: r * 1.5),
          p,
        );
      case ArrowShape.triangle:
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r * 0.95, c.dy + r * 0.8)
          ..lineTo(c.dx - r * 0.95, c.dy + r * 0.8)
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
        canvas.drawCircle(c, r * 0.5, p);
        canvas.drawCircle(
          c,
          r * 0.95,
          Paint()
            ..color = Colors.white.withAlpha(220)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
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

  double _easeOutBack(double x) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2);
  }

  Color _lighten(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  Color _darken(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
  }
}

class _ArrowVisual {
  final ArrowTile tile;
  Offset pos;
  Offset originPos;
  bool isExiting = false;
  double exitElapsed = 0;
  double bumpTimer = 0;
  double flashTimer = 0;
  double spawnDelay;
  double spawnProgress;
  double scaleAlong = 1.0;
  double scalePerp = 1.0;
  double sparkCooldown = 0;
  final List<Offset> trail = [];

  _ArrowVisual({
    required this.tile,
    required this.pos,
    required this.originPos,
    this.spawnDelay = 0,
    this.spawnProgress = 1.0,
  });
}

class _LaneBeam {
  final Offset start;
  final Offset end;
  final Color color;
  double life = 0.24;
  final double maxLife = 0.24;

  _LaneBeam({required this.start, required this.end, required this.color});
}

class _BurstParticle {
  Offset pos;
  Offset vel;
  Color color;
  double life;
  final double maxLife;
  double radius;
  final double gravity;

  _BurstParticle({
    required this.pos,
    required this.vel,
    required this.color,
    required this.life,
    required this.maxLife,
    required this.radius,
    this.gravity = 0,
  });
}

class _FloatingPopup {
  final String text;
  Offset pos;
  final Color color;
  final double baseFontSize;
  double life = 0.75;
  final double maxLife = 0.75;

  _FloatingPopup({
    required this.text,
    required this.pos,
    required this.color,
    this.baseFontSize = 20,
  });
}
