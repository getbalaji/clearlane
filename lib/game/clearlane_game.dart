import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import 'models.dart';

class ClearLaneGame extends FlameGame with TapCallbacks {
  static const int _maxParticles = 180;

  ClearLaneLevel level;
  ClearLaneTheme theme;
  final void Function(ArrowTile arrow) onArrowCleared;
  final void Function(ArrowTile arrowA, ArrowTile arrowB)? onLinkedPairCleared;
  final void Function() onArrowBlocked;
  final void Function()? onStoneBump;
  final void Function(ArrowTile beforeCrackArrow)? onIceCracked;
  final void Function(ArrowTile revealedArrow)? onMysteryRevealed;
  final void Function(int unlockedCount)? onKeyUnlocked;
  final void Function(ArrowTile lockedArrow)? onLockedBump;
  final void Function(PortalPair portal)? onPortalUsed;
  final void Function(int minRemaining)? onBombTick;
  final void Function(ArrowTile bombArrow)? onBombExploded;

  late List<ArrowTile> activeArrows;
  late List<DispenserTunnel> activeTunnels;
  final Map<int, double> _tunnelPulseTimers = {};
  final Map<int, _ArrowVisual> _visuals = {};
  final Map<int, _StoneVisual> _stoneVisuals = {};
  final List<_BurstParticle> _particles = [];
  final List<_FloatingPopup> _popups = [];
  final List<_LaneBeam> _beams = [];
  final List<_ShockwaveRing> _rings = [];
  final List<_LaneCellFlash> _cellFlashes = [];
  final List<_BlockedRay> _blockedRays = [];
  final List<_FlightComet> _comets = [];

  int? hintedArrowId;
  int? guidedArrowId;
  int? lastTappedCol;
  bool inputLocked = false;
  bool lastBlockedByStone = false;
  bool showColorBlindSymbols = true;
  bool reducedAnimations = false;
  bool _pendingAnimateEntrance = true;

  List<Color> _activeGateColors = const [];
  double _zoomPulse = 0;
  double _zoomPulseStrength = 0.022;
  double _shakeTime = 0;
  Offset _shakeAxis = const Offset(1, 1);
  Offset _shakeOffset = Offset.zero;
  double _victoryWaveTime = -1;
  double _elapsed = 0;
  final _rng = Random();

  double _cellSize = 56;
  double _boardLeft = 0;
  double _boardTop = 0;
  double _boardWidth = 0;
  double _boardHeight = 0;

  ui.Picture? _boardPicture;
  TextPainter? _questionPainter;
  double _cachedQuestionFontSize = -1;

  ClearLaneGame({
    required this.level,
    required this.theme,
    required this.onArrowCleared,
    this.onLinkedPairCleared,
    required this.onArrowBlocked,
    this.onStoneBump,
    this.onIceCracked,
    this.onMysteryRevealed,
    this.onKeyUnlocked,
    this.onLockedBump,
    this.onPortalUsed,
    this.onBombTick,
    this.onBombExploded,
  }) {
    activeArrows = List<ArrowTile>.from(level.arrows);
    activeTunnels = level.tunnels.map((t) => t.clone()).toList();
  }

  void _invalidateBoardCache() {
    _boardPicture?.dispose();
    _boardPicture = null;
  }

  @override
  void onRemove() {
    _invalidateBoardCache();
    super.onRemove();
  }

  @override
  Color backgroundColor() => Colors.transparent;

  int _stoneKey(int row, int col) => row * level.cols + col;

  void loadLevel(ClearLaneLevel newLevel, {ClearLaneTheme? newTheme}) {
    level = newLevel;
    if (newTheme != null) theme = newTheme;
    activeArrows = List<ArrowTile>.from(newLevel.arrows);
    activeTunnels = newLevel.tunnels.map((t) => t.clone()).toList();
    _tunnelPulseTimers.clear();
    hintedArrowId = null;
    guidedArrowId = null;
    lastTappedCol = null;
    inputLocked = false;
    lastBlockedByStone = false;
    _pendingAnimateEntrance = true;
    _victoryWaveTime = -1;
    _zoomPulse = 0;
    _shakeTime = 0;
    _shakeOffset = Offset.zero;
    _elapsed = 0;
    _particles.clear();
    _popups.clear();
    _beams.clear();
    _rings.clear();
    _cellFlashes.clear();
    _blockedRays.clear();
    _comets.clear();
    _visuals.clear();
    _stoneVisuals.clear();
    _invalidateBoardCache();
    if (hasLayout) {
      _computeLayout();
      _rebuildVisuals(animateEntrance: !reducedAnimations);
    }
    _revealNewlyUnblockedMysteries(silent: true);
  }

  void restoreArrows(
    List<ArrowTile> arrows, {
    List<DispenserTunnel>? tunnels,
  }) {
    activeArrows = List<ArrowTile>.from(arrows);
    if (tunnels != null) {
      activeTunnels = tunnels.map((t) => t.clone()).toList();
    }
    _tunnelPulseTimers.clear();
    hintedArrowId = null;
    guidedArrowId = null;
    lastTappedCol = null;
    lastBlockedByStone = false;
    _pendingAnimateEntrance = false;
    _victoryWaveTime = -1;
    _zoomPulse = 0;
    _shakeTime = 0;
    _shakeOffset = Offset.zero;
    _particles.clear();
    _popups.clear();
    _rings.clear();
    _cellFlashes.clear();
    _beams.clear();
    _blockedRays.clear();
    _comets.clear();
    _visuals.clear();
    _stoneVisuals.clear();
    if (hasLayout) {
      _computeLayout();
      _rebuildVisuals(animateEntrance: false);
    }
  }

  void setActiveGateColor(Color? color) {
    _activeGateColors = color == null ? const [] : [color];
  }

  void setActiveGateColors(List<Color> colors) {
    _activeGateColors = List<Color>.from(colors);
  }

  void triggerBoardPulse({double strength = 0.022}) {
    if (reducedAnimations) return;
    _zoomPulse = 1.0;
    _zoomPulseStrength = strength.clamp(0.010, 0.040);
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
    if (theme.id != newTheme.id) {
      theme = newTheme;
      _invalidateBoardCache();
    } else {
      theme = newTheme;
    }
  }

  void setAccessibility({
    required bool colorBlindSymbols,
    required bool reduceMotion,
  }) {
    showColorBlindSymbols = colorBlindSymbols;
    reducedAnimations = reduceMotion;
  }

  /// Launches a glowing curved comet from the cleared tile's exit point directly
  /// toward the top Exit Gate (when matched) or bottom Waiting Dock (when parked).
  void triggerFlightComet(
    ArrowTile arrow, {
    required bool toGate,
    int dockSlotIndex = 0,
    int dockCapacity = 5,
  }) {
    if (!hasLayout) return;
    final start = _cellCenter(arrow.row, arrow.col);
    final end = toGate
        ? Offset(size.x * 0.5, max(8.0, _boardTop - 16))
        : Offset(
            _boardLeft +
                ((dockSlotIndex + 0.5) / max(1, dockCapacity)) * _boardWidth,
            min(size.y - 6.0, _boardTop + _boardHeight + 22),
          );
    final midX = (start.dx + end.dx) * 0.5 + (start.dx < size.x * 0.5 ? -38 : 38);
    final midY = (start.dy + end.dy) * 0.5 - (toGate ? 34 : -22);
    _comets.add(_FlightComet(
      start: start,
      control: Offset(midX, midY),
      end: end,
      color: arrow.arrowColor.color,
      duration: toGate ? 0.34 : 0.30,
      delay: 0.05,
    ));
  }

  /// Launches staggered upward comet fireworks when parked arrows auto-drain
  /// out of the Waiting Dock into the newly active Exit Gate!
  void triggerDockAutoDrain(List<ArrowColor> drainedColors) {
    if (!hasLayout || drainedColors.isEmpty) return;
    for (var i = 0; i < drainedColors.length; i++) {
      final frac = (i + 1) / (drainedColors.length + 1);
      final start = Offset(
        _boardLeft + _boardWidth * (0.2 + 0.6 * frac),
        min(size.y - 6.0, _boardTop + _boardHeight + 18),
      );
      final end = Offset(size.x * 0.5, max(8.0, _boardTop - 16));
      final ctrl = Offset(
        size.x * 0.5 + (i.isEven ? -65.0 : 65.0),
        size.y * 0.48,
      );
      _comets.add(_FlightComet(
        start: start,
        control: ctrl,
        end: end,
        color: drainedColors[i].color,
        duration: 0.38,
        delay: 0.08 + i * 0.11,
      ));
    }
  }

  void triggerComboPopup(int combo, ArrowTile arrow, {String? customLabel}) {
    if (combo < 2 || !hasLayout) return;
    if (combo >= 3) {
      triggerBoardPulse(strength: min(0.032, 0.016 + combo * 0.003));
    }
    final pos = _cellCenter(arrow.row, arrow.col);
    final label = customLabel ??
        switch (combo) {
          2 => 'x2 NICE!',
          3 => 'x3 FLOW!',
          4 => 'x4 SUPER!',
          5 => 'x5 BLAZE!',
          _ => 'x$combo ON FIRE!',
        };
    final color = combo >= 4
        ? const Color(0xFFFFD02C)
        : (combo == 3 ? const Color(0xFF00E5B8) : Colors.white);
    _popups.add(_FloatingPopup(
      text: label,
      pos: pos.translate(0, -_cellSize * 0.25),
      color: color,
      baseFontSize: combo >= 5 ? 23 : 20,
    ));
  }

  void triggerWinCelebration({String? clearText}) {
    if (!hasLayout) return;
    _victoryWaveTime = 0.0;
    triggerBoardPulse(strength: 0.034);
    final center = Offset(size.x / 2, size.y / 2);
    const colors = [
      Color(0xFFFF4F64),
      Color(0xFF1F96F5),
      Color(0xFF00C996),
      Color(0xFFFFD02C),
      Color(0xFFCC5ED9),
      Color(0xFFFF8624),
    ];
    final sparkCount = reducedAnimations ? 16 : 42;
    for (var i = 0; i < sparkCount; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = 135 + _rng.nextDouble() * 340;
      _particles.add(_BurstParticle(
        pos: center,
        vel: Offset(cos(angle) * speed, sin(angle) * speed - 90),
        color: colors[i % colors.length],
        life: 0.65 + _rng.nextDouble() * 0.45,
        maxLife: 1.1,
        radius: 3.6 + _rng.nextDouble() * 4.2,
        gravity: 340,
        shape: i % 3 == 0 ? _ParticleShape.shard : _ParticleShape.circle,
        rotation: _rng.nextDouble() * pi * 2,
        spin: (_rng.nextDouble() - 0.5) * 10.0,
      ));
    }
    // Cascading golden confetti ribbons across the board!
    final ribbonCount = reducedAnimations ? 8 : 26;
    for (var i = 0; i < ribbonCount; i++) {
      final spawnX = _boardLeft + _rng.nextDouble() * max(1.0, _boardWidth);
      final spawnY = max(10.0, _boardTop + _rng.nextDouble() * _boardHeight * 0.35);
      _particles.add(_BurstParticle(
        pos: Offset(spawnX, spawnY),
        vel: Offset(
          (_rng.nextDouble() - 0.5) * 150,
          -140 - _rng.nextDouble() * 140,
        ),
        color: i.isEven ? const Color(0xFFFFD02C) : colors[i % colors.length],
        life: 0.95 + _rng.nextDouble() * 0.55,
        maxLife: 1.5,
        radius: 5.5 + _rng.nextDouble() * 3.0,
        gravity: 270,
        shape: _ParticleShape.confetti,
        rotation: _rng.nextDouble() * pi * 2,
        spin: (_rng.nextDouble() - 0.5) * 14.0,
      ));
    }
    // Double sunburst shockwave rings
    _rings.add(_ShockwaveRing(
      center: center,
      color: const Color(0xFFFFD02C),
      maxRadius: max(_boardWidth, _boardHeight) * 0.68,
      life: 0.58,
    ));
    if (!reducedAnimations) {
      _rings.add(_ShockwaveRing(
        center: center,
        color: Colors.white,
        maxRadius: max(_boardWidth, _boardHeight) * 0.44,
        life: 0.42,
      ));
    }
    _popups.add(_FloatingPopup(
      text: clearText ?? 'CLEAR!',
      pos: center,
      color: const Color(0xFFFFD02C),
      baseFontSize: 31,
    ));
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _computeLayout();
    if (_visuals.isEmpty && activeArrows.isNotEmpty) {
      _rebuildVisuals(animateEntrance: _pendingAnimateEntrance);
    } else {
      for (final vis in _visuals.values) {
        if (!vis.isExiting) {
          vis.pos = _cellCenter(vis.tile.row, vis.tile.col);
          vis.originPos = vis.pos;
        }
      }
      if (_stoneVisuals.isEmpty && level.stones.isNotEmpty) {
        _rebuildStoneVisuals();
      } else {
        for (final sv in _stoneVisuals.values) {
          sv.pos = _cellCenter(sv.stone.row, sv.stone.col);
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
    _invalidateBoardCache();
  }

  Offset _cellCenter(int row, int col) {
    return Offset(
      _boardLeft + (col + 0.5) * _cellSize,
      _boardTop + (row + 0.5) * _cellSize,
    );
  }

  void _rebuildStoneVisuals() {
    _stoneVisuals.clear();
    for (final s in level.stones) {
      _stoneVisuals[_stoneKey(s.row, s.col)] = _StoneVisual(
        stone: s,
        pos: _cellCenter(s.row, s.col),
      );
    }
  }

  void _rebuildVisuals({required bool animateEntrance}) {
    _visuals.clear();
    _rebuildStoneVisuals();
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
    final tapOffset = Offset(tap.x, tap.y);
    for (final arrow in List<ArrowTile>.from(activeArrows)) {
      final vis = _visuals[arrow.id];
      if (vis == null || vis.isExiting || vis.spawnProgress < 0.25) continue;
      for (final cell in arrow.occupiedCells) {
        final cellCenter = _cellCenter(cell.$1, cell.$2);
        final rect = Rect.fromCenter(
          center: cellCenter,
          width: _cellSize * 0.94,
          height: _cellSize * 0.94,
        );
        if (rect.contains(tapOffset)) {
          lastTappedCol = cell.$2;
          _handleArrowTap(arrow, vis);
          return;
        }
      }
    }
    // Direct tap on an immovable Stone Blocker gives crisp tactile knock (no move penalty)
    for (final sv in _stoneVisuals.values) {
      final rect = Rect.fromCenter(
        center: sv.pos,
        width: _cellSize * 0.90,
        height: _cellSize * 0.90,
      );
      if (rect.contains(tapOffset)) {
        lastTappedCol = sv.stone.col;
        sv.wobbleTimer = 0.24;
        sv.flashTimer = 0.25;
        _rings.add(_ShockwaveRing(
          center: sv.pos,
          color: const Color(0xFFCBD5E1),
          maxRadius: _cellSize * 0.72,
          life: 0.24,
        ));
        _spawnParticles(sv.pos, const Color(0xFF94A3B8), count: 7, speedScale: 0.56);
        _spawnParticles(sv.pos, const Color(0xFFE2E8F0), count: 3, speedScale: 0.48);
        onStoneBump?.call();
        return;
      }
    }
    // Direct tap on a Stage 13 Dispenser Tunnel knocks the steel arch with no penalty
    for (final t in activeTunnels) {
      final center = _cellCenter(t.row, t.col);
      final rect = Rect.fromCenter(
        center: center,
        width: _cellSize * 0.90,
        height: _cellSize * 0.90,
      );
      if (rect.contains(tapOffset)) {
        lastTappedCol = t.col;
        _tunnelPulseTimers[t.id] = 0.30;
        _rings.add(_ShockwaveRing(
          center: center,
          color: const Color(0xFF22D3EE),
          maxRadius: _cellSize * 0.72,
          life: 0.24,
        ));
        onStoneBump?.call();
        return;
      }
    }
  }

  ({
    ArrowTile? arrow,
    StoneBlocker? stone,
    List<({PortalPair portal, bool enteredA})> warps,
  }) _traceBlockerAndWarps(ArrowTile arrow) {
    final arrowMap = <int, ArrowTile>{};
    for (final a in activeArrows) {
      for (final cell in a.occupiedCells) {
        arrowMap[cell.$1 * level.cols + cell.$2] = a;
      }
    }
    final stoneMap = <int, StoneBlocker>{};
    for (final s in level.stones) {
      stoneMap[s.row * level.cols + s.col] = s;
    }
    final tunnelMap = <int, DispenserTunnel>{};
    for (final t in activeTunnels) {
      tunnelMap[t.row * level.cols + t.col] = t;
    }

    var nr = arrow.row;
    var nc = arrow.col;
    final visitedPortals = <int>{};
    final warps = <({PortalPair portal, bool enteredA})>[];
    final maxSteps = level.rows * level.cols + level.portals.length * 4 + 4;

    for (var step = 0; step < maxSteps; step++) {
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
        return (arrow: null, stone: null, warps: warps);
      }

      PortalPair? hitPortal;
      var enteredA = true;
      for (final p in level.portals) {
        if (p.rowA == nr && p.colA == nc) {
          hitPortal = p;
          enteredA = true;
          break;
        }
        if (p.rowB == nr && p.colB == nc) {
          hitPortal = p;
          enteredA = false;
          break;
        }
      }
      if (hitPortal != null) {
        if (!visitedPortals.add(hitPortal.id)) {
          return (arrow: arrow, stone: null, warps: warps);
        }
        warps.add((portal: hitPortal, enteredA: enteredA));
        nr = enteredA ? hitPortal.rowB : hitPortal.rowA;
        nc = enteredA ? hitPortal.colB : hitPortal.colA;
        continue;
      }

      final key = nr * level.cols + nc;
      final hitStone = stoneMap[key];
      if (hitStone != null) {
        return (arrow: null, stone: hitStone, warps: warps);
      }
      final hitTunnel = tunnelMap[key];
      if (hitTunnel != null) {
        return (
          arrow: null,
          stone: StoneBlocker(row: hitTunnel.row, col: hitTunnel.col),
          warps: warps,
        );
      }
      final hitArrow = arrowMap[key];
      if (hitArrow != null) {
        return (arrow: hitArrow, stone: null, warps: warps);
      }
    }
    return (arrow: arrow, stone: null, warps: warps);
  }

  ({ArrowTile? arrow, StoneBlocker? stone})? _findFirstBlocker(ArrowTile arrow) {
    final res = _traceBlockerAndWarps(arrow);
    if (res.arrow == null && res.stone == null) return null;
    return (arrow: res.arrow, stone: res.stone);
  }

  void _revealNewlyUnblockedMysteries({required bool silent}) {
    var revealedAny = false;
    for (var i = 0; i < activeArrows.length; i++) {
      final a = activeArrows[i];
      if (!a.isHiddenMystery) continue;
      if (_findFirstBlocker(a) == null) {
        final revealed = a.copyWith(isRevealed: true);
        activeArrows[i] = revealed;
        final vis = _visuals[a.id];
        if (vis != null) {
          vis.tile = revealed;
          if (!silent && hasLayout) {
            vis.flashTimer = 0.44;
            vis.wobbleTimer = 0.24;
            _rings.add(_ShockwaveRing(
              center: vis.pos,
              color: revealed.arrowColor.color,
              maxRadius: _cellSize * 0.96,
              life: 0.36,
            ));
            if (!reducedAnimations) {
              _rings.add(_ShockwaveRing(
                center: vis.pos,
                color: const Color(0xFFFFD02C),
                maxRadius: _cellSize * 0.68,
                life: 0.28,
              ));
            }
            _spawnParticles(
              vis.pos,
              revealed.arrowColor.color,
              count: 10,
              speedScale: 0.78,
              shape: _ParticleShape.shard,
            );
            _spawnParticles(
              vis.pos,
              const Color(0xFFFFE066),
              count: 7,
              speedScale: 0.68,
              shape: _ParticleShape.shard,
            );
          }
        }
        if (!silent && !revealedAny) {
          revealedAny = true;
          onMysteryRevealed?.call(revealed);
        }
      }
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

  void _spawnLaneCellFlashes(ArrowTile arrow) {
    var nr = arrow.row;
    var nc = arrow.col;
    var step = 0;
    final visitedPortals = <int>{};
    final maxSteps = level.rows * level.cols + level.portals.length * 4 + 4;
    for (var s = 0; s < maxSteps; s++) {
      if (nr < 0 || nr >= level.rows || nc < 0 || nc >= level.cols) break;
      _cellFlashes.add(_LaneCellFlash(
        row: nr,
        col: nc,
        color: arrow.arrowColor.color,
        delay: step * 0.022,
        life: 0.28,
      ));
      step++;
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
      if (nr < 0 || nr >= level.rows || nc < 0 || nc >= level.cols) break;
      for (final p in level.portals) {
        if (p.rowA == nr && p.colA == nc && visitedPortals.add(p.id)) {
          nr = p.rowB;
          nc = p.colB;
          break;
        }
        if (p.rowB == nr && p.colB == nc && visitedPortals.add(p.id)) {
          nr = p.rowA;
          nc = p.colA;
          break;
        }
      }
    }
  }

  void _spawnWarpBeams(
    Offset startPos,
    ArrowDirection dir,
    Color arrowColor,
    List<({PortalPair portal, bool enteredA})> warps,
  ) {
    var segStart = startPos;
    for (final w in warps) {
      final entry = w.enteredA
          ? _cellCenter(w.portal.rowA, w.portal.colA)
          : _cellCenter(w.portal.rowB, w.portal.colB);
      final exit = w.enteredA
          ? _cellCenter(w.portal.rowB, w.portal.colB)
          : _cellCenter(w.portal.rowA, w.portal.colA);
      _beams.add(_LaneBeam(start: segStart, end: entry, color: w.portal.color));
      _rings.add(_ShockwaveRing(
        center: entry,
        color: w.portal.color,
        maxRadius: _cellSize * 0.92,
        life: 0.36,
      ));
      _rings.add(_ShockwaveRing(
        center: exit,
        color: w.portal.color,
        maxRadius: _cellSize * 0.96,
        life: 0.38,
      ));
      _spawnParticles(entry, w.portal.color, count: 10, speedScale: 0.85, shape: _ParticleShape.shard);
      _spawnParticles(exit, w.portal.color, count: 12, speedScale: 0.95, shape: _ParticleShape.shard);
      segStart = exit;
    }
    _beams.add(_LaneBeam(
      start: segStart,
      end: _edgeExitPoint(segStart, dir),
      color: arrowColor,
    ));
  }

  void _unlockAllLockedArrows() {
    var unlocked = 0;
    for (var i = 0; i < activeArrows.length; i++) {
      final a = activeArrows[i];
      if (!a.isLocked) continue;
      final openArrow = a.copyWith(isLocked: false);
      activeArrows[i] = openArrow;
      unlocked++;
      final v = _visuals[a.id];
      if (v != null) {
        v.tile = openArrow;
        v.flashTimer = 0.48;
        v.wobbleTimer = 0.28;
        if (hasLayout) {
          _rings.add(_ShockwaveRing(
            center: v.pos,
            color: const Color(0xFFFFD02C),
            maxRadius: _cellSize * 0.98,
            life: 0.38,
          ));
          _spawnParticles(
            v.pos,
            const Color(0xFFFFD02C),
            count: 10,
            speedScale: 0.86,
            shape: _ParticleShape.shard,
          );
          _spawnParticles(
            v.pos,
            const Color(0xFFE2E8F0),
            count: 5,
            speedScale: 0.72,
            shape: _ParticleShape.shard,
          );
        }
      }
    }
    if (unlocked > 0) {
      onKeyUnlocked?.call(unlocked);
    }
  }

  void _tickBombsAfterLaunch() {
    int? minRem;
    ArrowTile? exploded;
    for (var i = 0; i < activeArrows.length; i++) {
      final a = activeArrows[i];
      if (!a.isBomb) continue;
      final nextCount = a.bombMovesRemaining! - 1;
      final updated = a.copyWith(bombMovesRemaining: max(0, nextCount));
      activeArrows[i] = updated;
      final v = _visuals[a.id];
      if (v != null) {
        v.tile = updated;
        if (nextCount <= 2) {
          v.wobbleTimer = 0.24;
          v.flashTimer = 0.28;
        }
      }
      if (nextCount <= 0) {
        exploded ??= updated;
      } else {
        minRem = minRem == null ? nextCount : min(minRem, nextCount);
      }
    }
    if (exploded != null) {
      final ev = _visuals[exploded.id];
      final center = ev?.pos ?? _cellCenter(exploded.row, exploded.col);
      _shakeTime = 0.34;
      _shakeAxis = const Offset(1.4, 1.4);
      _rings.add(_ShockwaveRing(
        center: center,
        color: const Color(0xFFFF4F64),
        maxRadius: _cellSize * 1.9,
        life: 0.52,
      ));
      _rings.add(_ShockwaveRing(
        center: center,
        color: const Color(0xFFFFD02C),
        maxRadius: _cellSize * 1.25,
        life: 0.38,
      ));
      _spawnParticles(center, const Color(0xFFFF4F64), count: 22, speedScale: 1.35, shape: _ParticleShape.shard);
      _spawnParticles(center, const Color(0xFFFF8624), count: 16, speedScale: 1.15);
      _spawnParticles(center, const Color(0xFFFFD02C), count: 12, speedScale: 0.95);
      onBombExploded?.call(exploded);
    } else if (minRem != null) {
      onBombTick?.call(minRem);
    }
  }

  ArrowTile? _findLinkedPartner(ArrowTile arrow) {
    final gid = arrow.linkGroupId;
    if (gid == null) return null;
    for (final a in activeArrows) {
      if (a.id != arrow.id && a.linkGroupId == gid) return a;
    }
    return null;
  }

  bool _isTargetOrLinkedPartner(ArrowTile arrow, int? targetId) {
    if (targetId == null) return false;
    if (arrow.id == targetId) return true;
    final gid = arrow.linkGroupId;
    if (gid == null) return false;
    for (final a in activeArrows) {
      if (a.id == targetId && a.linkGroupId == gid) return true;
    }
    return false;
  }

  /// Rotates all remaining Stage 12 Turntable arrows clockwise by `times * 90°`.
  /// Returns the count of arrows rotated so `main.dart` can play the dial click cue.
  int rotateTurntables(int times) {
    final steps = times % 4;
    if (steps == 0) return 0;
    var rotatedCount = 0;
    for (var i = 0; i < activeArrows.length; i++) {
      final a = activeArrows[i];
      if (!a.isTurntable) continue;
      var newDir = a.direction;
      for (var k = 0; k < steps; k++) {
        newDir = newDir.rotatedClockwise;
      }
      final updated = a.copyWith(direction: newDir);
      activeArrows[i] = updated;
      rotatedCount++;

      final vis = _visuals[a.id];
      if (vis != null) {
        final curRemainingAngle = vis.spinProgress >= 1.0
            ? 0.0
            : vis.spinStartAngle * (1.0 - _easeOutBack(vis.spinProgress));
        vis.tile = updated;
        if (reducedAnimations) {
          vis.spinStartAngle = 0;
          vis.spinProgress = 1.0;
        } else {
          vis.spinStartAngle = curRemainingAngle - steps * (pi / 2);
          vis.spinProgress = 0.0;
        }
        vis.flashTimer = 0.34;
        if (hasLayout) {
          _rings.add(_ShockwaveRing(
            center: vis.pos,
            color: const Color(0xFF06B6D4),
            maxRadius: _cellSize * 0.86,
            life: 0.30,
          ));
          _spawnParticles(
            vis.pos,
            const Color(0xFF22D3EE),
            count: 5,
            speedScale: 0.62,
            shape: _ParticleShape.shard,
          );
        }
      }
    }
    return rotatedCount;
  }

  /// Dispenses the front queued arrow from every Stage 13 Dispenser Tunnel whose
  /// exit-mouth cell is currently empty. Called by `main.dart` right after saving
  /// the pre-move Undo snapshot so Undo cleanly pulls dispensed arrows back inside.
  List<ArrowTile> dispenseReadyTunnels() {
    if (activeTunnels.isEmpty) return const [];
    final occupied = <int>{};
    for (final s in level.stones) {
      occupied.add(s.row * level.cols + s.col);
    }
    for (final t in activeTunnels) {
      occupied.add(t.row * level.cols + t.col);
    }
    for (final a in activeArrows) {
      for (final cell in a.occupiedCells) {
        occupied.add(cell.$1 * level.cols + cell.$2);
      }
    }

    final spawned = <ArrowTile>[];
    for (var i = 0; i < activeTunnels.length; i++) {
      final t = activeTunnels[i];
      if (t.queue.isEmpty) continue;
      final sr = t.spawnRow;
      final sc = t.spawnCol;
      if (sr < 0 || sr >= level.rows || sc < 0 || sc >= level.cols) continue;
      if (occupied.contains(sr * level.cols + sc)) continue;

      final arrow = t.queue.first.copyWith(
        row: sr,
        col: sc,
        direction: t.exitDirection,
      );
      activeTunnels[i] = t.copyWith(queue: t.queue.sublist(1));
      activeArrows.add(arrow);
      occupied.add(sr * level.cols + sc);
      spawned.add(arrow);
      _tunnelPulseTimers[t.id] = 0.34;

      if (hasLayout) {
        final tunnelPos = _cellCenter(t.row, t.col);
        final spawnPos = _cellCenter(sr, sc);
        _visuals[arrow.id] = _ArrowVisual(
          tile: arrow,
          pos: reducedAnimations ? spawnPos : tunnelPos,
          originPos: spawnPos,
          slideFromPos: reducedAnimations ? null : tunnelPos,
          slideProgress: reducedAnimations ? 1.0 : 0.0,
          spawnProgress: 1.0,
        )..flashTimer = 0.30;
        _rings.add(_ShockwaveRing(
          center: spawnPos,
          color: const Color(0xFF22D3EE),
          maxRadius: _cellSize * 0.80,
          life: 0.28,
        ));
        _spawnParticles(
          spawnPos,
          arrow.arrowColor.color,
          count: 6,
          speedScale: 0.65,
          shape: _ParticleShape.shard,
        );
      }
    }
    return spawned;
  }

  void _spawnLockedFeedback(
    ArrowTile lockedArrow,
    _ArrowVisual vis, {
    _ArrowVisual? partnerVis,
  }) {
    vis.wobbleTimer = 0.30;
    vis.flashTimer = 0.32;
    if (partnerVis != null) {
      partnerVis.wobbleTimer = 0.30;
      partnerVis.flashTimer = 0.32;
    }
    _rings.add(_ShockwaveRing(
      center: vis.pos,
      color: const Color(0xFFFFD02C),
      maxRadius: _cellSize * 0.72,
      life: 0.24,
    ));
    ArrowTile? keyArrow;
    for (final a in activeArrows) {
      if (a.isKey) {
        keyArrow = a;
        break;
      }
    }
    if (keyArrow != null) {
      final keyVis = _visuals[keyArrow.id];
      if (keyVis != null) {
        keyVis.flashTimer = 0.55;
        keyVis.wobbleTimer = 0.36;
        _blockedRays.add(_BlockedRay(
          start: vis.pos,
          end: keyVis.pos,
          color: const Color(0xFFFFD02C),
          targetRingCenter: keyVis.pos,
        ));
      }
    }
    _spawnParticles(vis.pos, const Color(0xFFFFD02C), count: 6, speedScale: 0.58, shape: _ParticleShape.shard);
    onLockedBump?.call(lockedArrow);
  }

  void _crackIceOnArrow(ArrowTile arrow, _ArrowVisual vis) {
    final preCrack = arrow;
    final cracked = arrow.copyWith(
      iceHitsRemaining: max(0, arrow.iceHitsRemaining - 1),
    );
    final idx = activeArrows.indexWhere((e) => e.id == arrow.id);
    if (idx != -1) {
      activeArrows[idx] = cracked;
    }
    vis.tile = cracked;
    vis.wobbleTimer = 0.24;
    vis.flashTimer = 0.34;
    _rings.add(_ShockwaveRing(
      center: vis.pos,
      color: const Color(0xFF7CE8FF),
      maxRadius: _cellSize * 1.02,
      life: 0.34,
    ));
    if (!reducedAnimations) {
      _rings.add(_ShockwaveRing(
        center: vis.pos,
        color: Colors.white,
        maxRadius: _cellSize * 0.64,
        life: 0.24,
      ));
    }
    _spawnParticles(
      vis.pos,
      const Color(0xFFB5F5FF),
      count: 11,
      speedScale: 0.92,
      shape: _ParticleShape.shard,
    );
    _spawnParticles(
      vis.pos,
      Colors.white,
      count: 7,
      speedScale: 0.78,
      shape: _ParticleShape.shard,
    );
    onIceCracked?.call(preCrack);
  }

  void _emitLaunchVfx(
    ArrowTile arrow,
    _ArrowVisual vis,
    List<({PortalPair portal, bool enteredA})> warps,
  ) {
    vis.isExiting = true;
    vis.exitElapsed = 0;
    vis.originPos = vis.pos;
    vis.trail.clear();
    if (warps.isNotEmpty) {
      _spawnWarpBeams(vis.pos, arrow.direction, arrow.arrowColor.color, warps);
      onPortalUsed?.call(warps.first.portal);
    } else {
      _beams.add(_LaneBeam(
        start: vis.pos,
        end: _edgeExitPoint(vis.pos, arrow.direction),
        color: arrow.arrowColor.color,
      ));
    }
    _rings.add(_ShockwaveRing(
      center: vis.pos,
      color: arrow.arrowColor.color,
      maxRadius: _cellSize * 0.96,
      life: 0.30,
    ));
    _spawnLaneCellFlashes(arrow);
    _spawnParticles(vis.pos, arrow.arrowColor.color, count: 14);
    _spawnParticles(
      vis.pos,
      _lighten(arrow.arrowColor.color, 0.28),
      count: 5,
      speedScale: 1.15,
      shape: _ParticleShape.shard,
    );
  }

  void _emitBlockedRay(
    ArrowTile arrow,
    _ArrowVisual vis,
    ({ArrowTile? arrow, StoneBlocker? stone}) blocker,
  ) {
    vis.bumpTimer = 0.26;
    final unit = _directionUnit(arrow.direction);
    if (blocker.arrow != null) {
      final blockerVis = _visuals[blocker.arrow!.id];
      if (blockerVis != null) {
        blockerVis.flashTimer = 0.48;
        blockerVis.wobbleTimer = 0.32;
        _blockedRays.add(_BlockedRay(
          start: vis.pos + unit * (_cellSize * 0.34),
          end: blockerVis.pos - unit * (_cellSize * 0.34),
          targetRingCenter: blockerVis.pos,
        ));
      }
    } else if (blocker.stone != null) {
      final sv = _stoneVisuals[_stoneKey(blocker.stone!.row, blocker.stone!.col)];
      if (sv != null) {
        sv.flashTimer = 0.48;
        sv.wobbleTimer = 0.30;
        _blockedRays.add(_BlockedRay(
          start: vis.pos + unit * (_cellSize * 0.34),
          end: sv.pos - unit * (_cellSize * 0.34),
          color: const Color(0xFFE2E8F0),
          targetRingCenter: sv.pos,
        ));
      } else {
        for (final t in activeTunnels) {
          if (t.row == blocker.stone!.row && t.col == blocker.stone!.col) {
            _tunnelPulseTimers[t.id] = 0.42;
            final tCenter = _cellCenter(t.row, t.col);
            _blockedRays.add(_BlockedRay(
              start: vis.pos + unit * (_cellSize * 0.34),
              end: tCenter - unit * (_cellSize * 0.34),
              color: const Color(0xFF22D3EE),
              targetRingCenter: tCenter,
            ));
            break;
          }
        }
      }
    }
    final sparkPos = vis.pos + unit * (_cellSize * 0.42);
    final sparkColor =
        blocker.stone != null ? const Color(0xFFCBD5E1) : const Color(0xFFFF4F64);
    _rings.add(_ShockwaveRing(
      center: sparkPos,
      color: sparkColor,
      maxRadius: _cellSize * 0.56,
      life: 0.22,
    ));
    _spawnParticles(
      sparkPos,
      sparkColor,
      count: 6,
      speedScale: 0.72,
      shape: _ParticleShape.shard,
    );
    _spawnParticles(sparkPos, Colors.white, count: 5, speedScale: 0.58);
  }

  void _handleArrowTap(ArrowTile arrow, _ArrowVisual vis) {
    if (guidedArrowId != null && !_isTargetOrLinkedPartner(arrow, guidedArrowId)) {
      final targetVis = _visuals[guidedArrowId!];
      if (targetVis != null) {
        targetVis.flashTimer = 0.35;
        targetVis.wobbleTimer = 0.26;
      }
      return;
    }

    // Stage 11 Linked Pair: validate & launch BOTH orthogonally coupled arrows atomically!
    if (arrow.isLinked) {
      final partner = _findLinkedPartner(arrow);
      if (partner != null) {
        final partnerVis = _visuals[partner.id];
        if (arrow.isLocked || partner.isLocked) {
          final lockedTile = arrow.isLocked ? arrow : partner;
          final lockedVis = arrow.isLocked ? vis : (partnerVis ?? vis);
          final otherVis = arrow.isLocked ? partnerVis : vis;
          _spawnLockedFeedback(lockedTile, lockedVis, partnerVis: otherVis);
          return;
        }
        if (arrow.isFrozen) {
          _crackIceOnArrow(arrow, vis);
          return;
        }

        final traceA = _traceBlockerAndWarps(arrow);
        final traceB = _traceBlockerAndWarps(partner);
        final blockerA = (traceA.arrow == null && traceA.stone == null)
            ? null
            : (arrow: traceA.arrow, stone: traceA.stone);
        final blockerB = (traceB.arrow == null && traceB.stone == null)
            ? null
            : (arrow: traceB.arrow, stone: traceB.stone);

        if (blockerA != null || blockerB != null) {
          lastBlockedByStone =
              (blockerA?.stone != null) || (blockerB?.stone != null);
          vis.wobbleTimer = 0.28;
          if (partnerVis != null) partnerVis.wobbleTimer = 0.28;
          if (blockerA != null) {
            _emitBlockedRay(arrow, vis, blockerA);
          }
          if (blockerB != null && partnerVis != null) {
            _emitBlockedRay(partner, partnerVis, blockerB);
          }
          final axisUnit = _directionUnit(
            blockerA != null ? arrow.direction : partner.direction,
          );
          _shakeTime = 0.17;
          _shakeAxis = Offset(
            axisUnit.dx != 0 ? 1.0 : 0.25,
            axisUnit.dy != 0 ? 1.0 : 0.25,
          );
          onArrowBlocked();
          return;
        }

        if (partner.isFrozen && partnerVis != null) {
          _crackIceOnArrow(partner, partnerVis);
          return;
        }

        hintedArrowId = null;
        lastBlockedByStone = false;
        activeArrows.removeWhere((e) => e.id == arrow.id || e.id == partner.id);
        _emitLaunchVfx(arrow, vis, traceA.warps);
        if (partnerVis != null) {
          _emitLaunchVfx(partner, partnerVis, traceB.warps);
        }
        if (onLinkedPairCleared != null) {
          onLinkedPairCleared!(arrow, partner);
        } else {
          onArrowCleared(arrow);
          onArrowCleared(partner);
        }
        if (arrow.isKey || partner.isKey) {
          _unlockAllLockedArrows();
        }
        if (!inputLocked) {
          _tickBombsAfterLaunch();
        }
        if (!inputLocked) {
          _revealNewlyUnblockedMysteries(silent: false);
        }
        return;
      }
    }

    // Locked arrows rattle with brass flash and link visually to the Key arrow!
    if (arrow.isLocked) {
      _spawnLockedFeedback(arrow, vis);
      return;
    }

    final trace = _traceBlockerAndWarps(arrow);
    final blocker = (trace.arrow == null && trace.stone == null)
        ? null
        : (arrow: trace.arrow, stone: trace.stone);

    if (blocker == null) {
      // Ice 2-Tap Arrow: first unblocked tap cracks the frost shell; 2nd tap launches!
      if (arrow.isFrozen) {
        _crackIceOnArrow(arrow, vis);
        return;
      }

      hintedArrowId = null;
      lastBlockedByStone = false;
      activeArrows.removeWhere((e) => e.id == arrow.id);
      _emitLaunchVfx(arrow, vis, trace.warps);
      // Fire onArrowCleared BEFORE key-unlock, bomb-tick & mystery reveal so Undo snapshots preserve exact pre-move state!
      onArrowCleared(arrow);
      if (arrow.isKey) {
        _unlockAllLockedArrows();
      }
      if (!inputLocked) {
        _tickBombsAfterLaunch();
      }
      if (!inputLocked) {
        _revealNewlyUnblockedMysteries(silent: false);
      }
    } else {
      // Blocked by Arrow or Stone: tactile bonk + dashed laser ray + micro-shake!
      final unit = _directionUnit(arrow.direction);
      lastBlockedByStone = blocker.stone != null;
      _emitBlockedRay(arrow, vis, blocker);
      _shakeTime = 0.17;
      _shakeAxis = Offset(
        unit.dx != 0 ? 1.0 : 0.25,
        unit.dy != 0 ? 1.0 : 0.25,
      );
      onArrowBlocked();
    }
  }

  void _spawnParticles(
    Offset origin,
    Color color, {
    int count = 12,
    double speedScale = 1.0,
    _ParticleShape shape = _ParticleShape.circle,
  }) {
    final effectiveCount = reducedAnimations ? (count ~/ 3).clamp(1, 6) : count;
    if (_particles.length + effectiveCount > _maxParticles) {
      final drop = (_particles.length + effectiveCount) - _maxParticles;
      if (drop >= _particles.length) {
        _particles.clear();
      } else {
        _particles.removeRange(0, drop);
      }
    }
    for (var i = 0; i < effectiveCount; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = (70 + _rng.nextDouble() * 175) * speedScale;
      final life = 0.30 + _rng.nextDouble() * 0.25;
      _particles.add(_BurstParticle(
        pos: origin,
        vel: Offset(cos(angle) * speed, sin(angle) * speed),
        color: color,
        life: life,
        maxLife: life,
        radius: 2.8 + _rng.nextDouble() * 3.8,
        shape: shape,
        rotation: _rng.nextDouble() * pi * 2,
        spin: (_rng.nextDouble() - 0.5) * 12.0,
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
      if (reducedAnimations || _shakeTime == 0) {
        _shakeOffset = Offset.zero;
      } else {
        final strength = (_shakeTime / 0.17) * 7.5;
        _shakeOffset = Offset(
          (_rng.nextDouble() - 0.5) * strength * _shakeAxis.dx,
          (_rng.nextDouble() - 0.5) * strength * _shakeAxis.dy,
        );
      }
    } else if (_shakeOffset != Offset.zero) {
      _shakeOffset = Offset.zero;
    }
    if (_zoomPulse > 0) {
      _zoomPulse = max(0, _zoomPulse - safeDt * 3.8);
    }
    if (_victoryWaveTime >= 0) {
      _victoryWaveTime += safeDt;
      if (_victoryWaveTime > 1.2) {
        _victoryWaveTime = -1;
      }
    }

    for (final sv in _stoneVisuals.values) {
      if (sv.flashTimer > 0) sv.flashTimer = max(0, sv.flashTimer - safeDt);
      if (sv.wobbleTimer > 0) sv.wobbleTimer = max(0, sv.wobbleTimer - safeDt);
    }

    if (_tunnelPulseTimers.isNotEmpty) {
      final done = <int>[];
      _tunnelPulseTimers.forEach((id, val) {
        final next = val - safeDt;
        if (next <= 0) {
          done.add(id);
        } else {
          _tunnelPulseTimers[id] = next;
        }
      });
      for (final id in done) {
        _tunnelPulseTimers.remove(id);
      }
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

      if (vis.slideProgress < 1.0 && vis.slideFromPos != null && !vis.isExiting) {
        vis.slideProgress = min(1.0, vis.slideProgress + safeDt / 0.22);
        final eased = _easeOutBack(vis.slideProgress);
        vis.pos = Offset.lerp(vis.slideFromPos!, vis.originPos, eased)!;
        if (vis.slideProgress >= 1.0) {
          vis.pos = vis.originPos;
          vis.slideFromPos = null;
        }
      }

      if (vis.spinProgress < 1.0) {
        vis.spinProgress = min(1.0, vis.spinProgress + safeDt / 0.24);
      }

      if (vis.flashTimer > 0) {
        vis.flashTimer = max(0, vis.flashTimer - safeDt);
      }
      if (vis.wobbleTimer > 0) {
        vis.wobbleTimer = max(0, vis.wobbleTimer - safeDt);
      }

      if (vis.isExiting) {
        vis.exitElapsed += safeDt;
        final unit = _directionUnit(vis.tile.direction);

        const windUpDuration = 0.072;
        if (vis.exitElapsed < windUpDuration) {
          final t = vis.exitElapsed / windUpDuration;
          final pull = sin(t * pi) * (_cellSize * 0.20);
          vis.pos = vis.originPos - unit * pull;
          vis.scaleAlong = 1.0 - 0.16 * sin(t * pi);
          vis.scalePerp = 1.0 + 0.14 * sin(t * pi);
        } else {
          final launchT = vis.exitElapsed - windUpDuration;
          final speed = _cellSize * (6.8 + launchT * 46.0);
          vis.pos += unit * (speed * safeDt);
          vis.scaleAlong = min(1.28, 1.06 + launchT * 0.9);
          vis.scalePerp = max(0.80, 0.95 - launchT * 0.48);

          vis.trail.add(vis.pos);
          if (vis.trail.length > 12) {
            vis.trail.removeAt(0);
          }

          vis.sparkCooldown -= safeDt;
          if (vis.sparkCooldown <= 0) {
            vis.sparkCooldown = 0.022;
            _particles.add(_BurstParticle(
              pos: vis.pos - unit * (_cellSize * 0.25),
              vel: Offset(
                (_rng.nextDouble() - 0.5) * 48,
                (_rng.nextDouble() - 0.5) * 48,
              ),
              color: _lighten(vis.tile.arrowColor.color, 0.24),
              life: 0.25,
              maxLife: 0.25,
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

    for (final r in _rings) {
      r.life -= safeDt;
    }
    _rings.removeWhere((r) => r.life <= 0);

    for (final cf in _cellFlashes) {
      if (cf.delay > 0) {
        cf.delay = max(0, cf.delay - safeDt);
      } else {
        cf.life -= safeDt;
      }
    }
    _cellFlashes.removeWhere((cf) => cf.life <= 0);

    for (final ray in _blockedRays) {
      ray.life -= safeDt;
    }
    _blockedRays.removeWhere((ray) => ray.life <= 0);

    final finishedComets = <_FlightComet>[];
    for (final c in _comets) {
      if (c.delay > 0) {
        c.delay = max(0, c.delay - safeDt);
        continue;
      }
      c.elapsed += safeDt;
      final t = (c.elapsed / c.duration).clamp(0.0, 1.0);
      final pos = c.positionAt(t);
      c.trail.add(pos);
      if (c.trail.length > 10) c.trail.removeAt(0);
      if (t >= 1.0) {
        finishedComets.add(c);
        _spawnParticles(c.end, c.color, count: 10, speedScale: 0.72);
        _rings.add(_ShockwaveRing(
          center: c.end,
          color: c.color,
          maxRadius: 34,
          life: 0.24,
        ));
      }
    }
    for (final fc in finishedComets) {
      _comets.remove(fc);
    }

    for (final p in _particles) {
      p.vel = Offset(p.vel.dx, p.vel.dy + p.gravity * safeDt);
      p.pos += p.vel * safeDt;
      p.rotation += p.spin * safeDt;
      p.life -= safeDt;
    }
    _particles.removeWhere((p) => p.life <= 0);

    for (final pop in _popups) {
      pop.life -= safeDt;
      pop.pos = Offset(pop.pos.dx, pop.pos.dy - 50 * safeDt);
    }
    _popups.removeWhere((pop) => pop.life <= 0);
  }

  ui.Picture _buildBoardPicture() {
    final recorder = ui.PictureRecorder();
    final picCanvas = Canvas(recorder);
    final outerRect = Rect.fromLTWH(
      _boardLeft - 10,
      _boardTop - 10,
      _boardWidth + 20,
      _boardHeight + 20,
    );
    final boardRect = RRect.fromRectAndRadius(
      outerRect,
      const Radius.circular(24),
    );
    // Layered ambient drop shadow + beveled depth lip
    picCanvas.drawRRect(
      boardRect.shift(const Offset(0, 9)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 128 : 42),
    );
    picCanvas.drawRRect(
      boardRect.shift(const Offset(0, 4)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 72 : 24),
    );
    picCanvas.drawRRect(
      boardRect,
      Paint()..color = theme.boardBg.withAlpha(theme.isDark ? 236 : 242),
    );
    // Subtle top-left glass studio sheen
    picCanvas.save();
    picCanvas.clipRRect(boardRect);
    picCanvas.drawRect(
      outerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(theme.isDark ? 18 : 65),
            Colors.transparent,
            Colors.black.withAlpha(theme.isDark ? 36 : 10),
          ],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(outerRect),
    );
    picCanvas.restore();

    // Beveled outer border + crisp inner hairline
    picCanvas.drawRRect(
      boardRect,
      Paint()
        ..color = theme.accent.withAlpha(theme.isDark ? 88 : 92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    picCanvas.drawRRect(
      boardRect.deflate(2.0),
      Paint()
        ..color = Colors.white.withAlpha(theme.isDark ? 24 : 78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );

    // Subtle metallic corner accent pins
    const pinInset = 10.0;
    final pinPaint = Paint()
      ..color = theme.accent.withAlpha(theme.isDark ? 110 : 88);
    for (final px in [outerRect.left + pinInset, outerRect.right - pinInset]) {
      for (final py in [outerRect.top + pinInset, outerRect.bottom - pinInset]) {
        picCanvas.drawCircle(Offset(px, py), 1.9, pinPaint);
      }
    }

    final slotPaint = Paint()..color = theme.slotBg;
    final slotEdgePaint = Paint()
      ..color = theme.isDark
          ? Colors.white.withAlpha(16)
          : Colors.black.withAlpha(14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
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
        picCanvas.drawRRect(rect, slotPaint);
        picCanvas.drawRRect(rect, slotEdgePaint);
      }
    }
    return recorder.endRecording();
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (_cellSize <= 0) return;

    canvas.save();
    if (_shakeOffset != Offset.zero) {
      canvas.translate(_shakeOffset.dx, _shakeOffset.dy);
    }
    if (_zoomPulse > 0 && !reducedAnimations) {
      final zoom = 1.0 + sin(_zoomPulse * pi) * _zoomPulseStrength;
      final cx = _boardLeft + _boardWidth * 0.5;
      final cy = _boardTop + _boardHeight * 0.5;
      canvas.translate(cx, cy);
      canvas.scale(zoom, zoom);
      canvas.translate(-cx, -cy);
    }

    _boardPicture ??= _buildBoardPicture();
    canvas.drawPicture(_boardPicture!);

    // Subtle colored border pulse matching live active Exit Gate(s) (dual gradient in Stage 9+!)
    if (_activeGateColors.isNotEmpty) {
      final pulse = reducedAnimations ? 0.50 : (0.38 + 0.35 * sin(_elapsed * 2.8));
      final gateRect = Rect.fromLTWH(
        _boardLeft - 10,
        _boardTop - 10,
        _boardWidth + 20,
        _boardHeight + 20,
      );
      final gateBorder = RRect.fromRectAndRadius(
        gateRect,
        const Radius.circular(24),
      );
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _activeGateColors.length >= 2 ? 3.2 : 2.6;
      if (_activeGateColors.length >= 2) {
        borderPaint.shader = LinearGradient(
          colors: [
            _activeGateColors[0].withAlpha((135 * pulse).round()),
            _activeGateColors[1].withAlpha((135 * pulse).round()),
          ],
        ).createShader(gateRect);
      } else {
        borderPaint.color = _activeGateColors.first.withAlpha((105 * pulse).round());
      }
      canvas.drawRRect(gateBorder, borderPaint);
    }

    // Victory diagonal wave glow (only runs during active win celebration)
    if (_victoryWaveTime >= 0) {
      final wavePaint = Paint();
      for (var r = 0; r < level.rows; r++) {
        for (var c = 0; c < level.cols; c++) {
          final waveDist = ((r + c) * 0.055) - _victoryWaveTime;
          if (waveDist.abs() < 0.22) {
            final glow = 1.0 - (waveDist.abs() / 0.22);
            final center = _cellCenter(r, c);
            final rect = RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: center,
                width: _cellSize * 0.84,
                height: _cellSize * 0.84,
              ),
              const Radius.circular(13),
            );
            wavePaint.color = theme.accent.withAlpha((135 * glow).round());
            canvas.drawRRect(rect, wavePaint);
          }
        }
      }
    }

    // Illuminated lane cell flashes along launch path
    for (final cf in _cellFlashes) {
      if (cf.delay > 0) continue;
      final t = (cf.life / cf.maxLife).clamp(0.0, 1.0);
      final center = _cellCenter(cf.row, cf.col);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center,
          width: _cellSize * 0.84,
          height: _cellSize * 0.84,
        ),
        const Radius.circular(13),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = cf.color.withAlpha((115 * t).round()),
      );
    }

    // Glowing escape lane beams
    for (final b in _beams) {
      final t = (b.life / b.maxLife).clamp(0.0, 1.0);
      final beamPaint = Paint()
        ..color = b.color.withAlpha((125 * t).round())
        ..strokeWidth = _cellSize * 0.44 * t
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(b.start, b.end, beamPaint);
    }

    // Expanding shockwave rings
    for (final r in _rings) {
      final progress = 1.0 - (r.life / r.maxLife).clamp(0.0, 1.0);
      final radius = _cellSize * 0.24 + (r.maxRadius - _cellSize * 0.24) * progress;
      canvas.drawCircle(
        r.center,
        radius,
        Paint()
          ..color = r.color.withAlpha((190 * (1.0 - progress)).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.5, 4.2 * (1.0 - progress)),
      );
    }

    // Twin Warp Portals (Stage 7+ mechanic)
    if (level.portals.isNotEmpty) {
      _drawPortals(canvas);
    }

    // Immovable Stone Blockers (Stage 2+ mechanic)
    for (final sv in _stoneVisuals.values) {
      _drawStoneTile(canvas, sv);
    }

    // One-Way Dispenser Tunnels (Stage 13+ mechanic)
    for (final t in activeTunnels) {
      _drawTunnelBlock(canvas, t);
    }

    // Turntable Compass Dial plates beneath stationary turntable arrows (Stage 12+)
    for (final vis in _visuals.values) {
      if (!vis.isExiting && vis.tile.isTurntable) {
        _drawTurntableDial(canvas, vis);
      }
    }

    // Stationary tiles first, then exiting rockets on top
    for (final vis in _visuals.values) {
      if (!vis.isExiting) {
        _drawArrowTile(canvas, vis);
      }
    }

    // Metallic titanium/cyan couplers spanning orthogonally adjacent Linked Pairs (Stage 11+)
    _drawLinkCouplers(canvas);

    for (final vis in _visuals.values) {
      if (vis.isExiting) {
        _drawExitTrail(canvas, vis);
        _drawArrowTile(canvas, vis);
      }
    }

    // Dashed warning laser rays & pulsing blocker/key highlight rings
    for (final ray in _blockedRays) {
      final t = (ray.life / ray.maxLife).clamp(0.0, 1.0);
      _drawDashedLine(
        canvas,
        ray.start,
        ray.end,
        Paint()
          ..color = ray.color.withAlpha((235 * t).round())
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round,
      );
      if (ray.targetRingCenter != null) {
        final ringRadius = _cellSize * (0.50 + 0.16 * (1.0 - t));
        canvas.drawCircle(
          ray.targetRingCenter!,
          ringRadius,
          Paint()
            ..color = ray.color.withAlpha((210 * t).round())
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2,
        );
      }
    }

    // Magnetic arc flight comets (into Exit Gates & Waiting Dock)
    for (final c in _comets) {
      if (c.delay > 0 || c.trail.isEmpty) continue;
      for (var i = 0; i < c.trail.length - 1; i++) {
        final frac = (i + 1) / c.trail.length;
        // Wide luminous outer bloom
        canvas.drawLine(
          c.trail[i],
          c.trail[i + 1],
          Paint()
            ..color = c.color.withAlpha((115 * frac).round())
            ..strokeWidth = 17.5 * frac
            ..strokeCap = StrokeCap.round,
        );
        // Crisp colored ribbon body
        canvas.drawLine(
          c.trail[i],
          c.trail[i + 1],
          Paint()
            ..color = c.color.withAlpha((218 * frac).round())
            ..strokeWidth = 9.5 * frac
            ..strokeCap = StrokeCap.round,
        );
        // Hot white inner core ribbon
        canvas.drawLine(
          c.trail[i],
          c.trail[i + 1],
          Paint()
            ..color = Colors.white.withAlpha((195 * frac).round())
            ..strokeWidth = 3.6 * frac
            ..strokeCap = StrokeCap.round,
        );
      }
      final head = c.trail.last;
      canvas.drawCircle(
        head,
        14,
        Paint()..color = c.color.withAlpha(90),
      );
      canvas.drawCircle(
        head,
        8.5,
        Paint()..color = c.color.withAlpha(190),
      );
      canvas.drawCircle(
        head,
        5.0,
        Paint()..color = Colors.white,
      );
    }

    // Sparkle, crystalline shard & golden confetti ribbon particles
    for (final p in _particles) {
      final t = (p.life / p.maxLife).clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withAlpha((255 * t).round());
      final r = p.radius * (0.4 + 0.6 * t);
      switch (p.shape) {
        case _ParticleShape.circle:
          canvas.drawCircle(p.pos, r, paint);
        case _ParticleShape.shard:
          canvas.save();
          canvas.translate(p.pos.dx, p.pos.dy);
          canvas.rotate(p.rotation);
          final shard = Path()
            ..moveTo(0, -r * 1.45)
            ..lineTo(r * 0.72, 0)
            ..lineTo(0, r * 1.45)
            ..lineTo(-r * 0.72, 0)
            ..close();
          canvas.drawPath(shard, paint);
          canvas.restore();
        case _ParticleShape.confetti:
          canvas.save();
          canvas.translate(p.pos.dx, p.pos.dy);
          canvas.rotate(p.rotation);
          final flutter = cos(p.rotation * 1.6);
          canvas.scale(1.0, flutter.abs().clamp(0.28, 1.0));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: r * 2.2, height: r * 0.92),
              Radius.circular(r * 0.25),
            ),
            paint,
          );
          canvas.restore();
      }
    }

    // Floating combo popups
    for (final pop in _popups) {
      final t = (pop.life / pop.maxLife).clamp(0.0, 1.0);
      final scale = t > 0.75 ? 1.0 + (1.0 - t) * 0.85 : 1.0;
      final alpha = (255 * min(1.0, t * 1.6)).round();
      final tp = TextPainter(
        text: TextSpan(
          text: pop.text,
          style: TextStyle(
            fontFamily: 'Lato',
            color: pop.color.withAlpha(alpha),
            fontSize: pop.baseFontSize * scale,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.7,
            shadows: [
              Shadow(
                color: Colors.black.withAlpha((alpha * 0.72).round()),
                blurRadius: 8,
                offset: const Offset(0, 2.5),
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

  void _drawStoneTile(Canvas canvas, _StoneVisual sv) {
    final tileSize = _cellSize * 0.84;
    final radius = Radius.circular(tileSize * 0.20);
    final depth = tileSize * 0.10;

    canvas.save();
    canvas.translate(sv.pos.dx, sv.pos.dy);
    if (sv.wobbleTimer > 0) {
      final wobble = sin(sv.wobbleTimer * 48.0) * 0.09 * (sv.wobbleTimer / 0.28);
      canvas.rotate(wobble);
    }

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

    // Shadow & deep granite lip
    canvas.drawRRect(
      lipRRect.shift(const Offset(0, 3.0)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 125 : 65),
    );
    canvas.drawRRect(
      lipRRect,
      Paint()..color = const Color(0xFF1E293B),
    );

    // Carved slate face gradient
    canvas.drawRRect(
      faceRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF64748B),
            Color(0xFF475569),
            Color(0xFF334155),
          ],
        ).createShader(faceRect),
    );

    // Inner beveled stone plateau
    final innerRect = RRect.fromRectAndRadius(
      faceRect.deflate(tileSize * 0.13),
      Radius.circular(tileSize * 0.11),
    );
    canvas.drawRRect(
      innerRect,
      Paint()..color = const Color(0xFF1E293B).withAlpha(110),
    );
    canvas.drawRRect(
      innerRect,
      Paint()
        ..color = Colors.white.withAlpha(55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // Subtle carved X-chisel mark (colorblind-clear obstacle symbol)
    final cs = tileSize * 0.16;
    final cy = -depth * 0.35;
    final chiselPaint = Paint()
      ..color = const Color(0xFFCBD5E1).withAlpha(175)
      ..strokeWidth = max(2.0, tileSize * 0.055)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(-cs, cy - cs), Offset(cs, cy + cs), chiselPaint);
    canvas.drawLine(Offset(cs, cy - cs), Offset(-cs, cy + cs), chiselPaint);

    // 4 subtle metallic corner rivets
    final rivetOffset = tileSize * 0.31;
    final rivetPaint = Paint()..color = const Color(0xFF94A3B8).withAlpha(170);
    for (final dx in [-rivetOffset, rivetOffset]) {
      for (final dy in [-rivetOffset, rivetOffset]) {
        canvas.drawCircle(Offset(dx, cy + dy), max(1.6, tileSize * 0.036), rivetPaint);
      }
    }

    // Crisp rim border + bump flash
    canvas.drawRRect(
      faceRRect.deflate(0.8),
      Paint()
        ..color = Colors.white.withAlpha(70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    if (sv.flashTimer > 0) {
      final ft = (sv.flashTimer / 0.36).clamp(0.0, 1.0);
      canvas.drawRRect(
        faceRRect.inflate(2.0),
        Paint()
          ..color = const Color(0xFFFF595E).withAlpha((210 * ft).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2,
      );
    }

    canvas.restore();
  }

  void _drawTunnelBlock(Canvas canvas, DispenserTunnel t) {
    final center = _cellCenter(t.row, t.col);
    final tileSize = _cellSize * 0.86;
    final radius = Radius.circular(tileSize * 0.20);
    final depth = tileSize * 0.10;
    final cy = -depth * 0.35;
    final dirUnit = _directionUnit(t.exitDirection);
    final pulseRaw = (_tunnelPulseTimers[t.id] ?? 0.0).clamp(0.0, 0.42);
    final pulseT = pulseRaw / 0.42;
    final active = !t.isEmpty;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (pulseT > 0 && !reducedAnimations) {
      final s = 1.0 + sin(pulseT * pi) * 0.06;
      canvas.scale(s, s);
    }

    final faceRect = Rect.fromCenter(
      center: Offset(0, cy),
      width: tileSize,
      height: tileSize - depth * 0.4,
    );
    final faceRRect = RRect.fromRectAndRadius(faceRect, radius);
    final lipRRect = RRect.fromRectAndRadius(
      faceRect.shift(Offset(0, depth)),
      radius,
    );

    // Shadow & heavy steel base lip
    canvas.drawRRect(
      lipRRect.shift(const Offset(0, 3.0)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 140 : 72),
    );
    canvas.drawRRect(
      lipRRect,
      Paint()..color = const Color(0xFF0F172A),
    );

    // Gunmetal steel housing gradient
    canvas.drawRRect(
      faceRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF52637A),
            Color(0xFF334155),
            Color(0xFF1E293B),
          ],
        ).createShader(faceRect),
    );

    // Inner recessed bay window
    final baySize = tileSize * 0.56;
    final bayCenter = Offset(0, cy);
    final bayRect = Rect.fromCenter(
      center: bayCenter,
      width: baySize,
      height: baySize,
    );
    final bayRRect = RRect.fromRectAndRadius(
      bayRect,
      Radius.circular(tileSize * 0.12),
    );
    canvas.drawRRect(
      bayRRect,
      Paint()..color = const Color(0xFF0B1120),
    );
    canvas.drawRRect(
      bayRRect,
      Paint()
        ..color = (active ? const Color(0xFF22D3EE) : const Color(0xFF475569))
            .withAlpha(active ? 150 : 120)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Directional exit mouth lip + glowing chevron track facing exitDirection
    final perp = Offset(-dirUnit.dy, dirUnit.dx);
    final mouthCenter = Offset(
      dirUnit.dx * (faceRect.width * 0.43),
      cy + dirUnit.dy * (faceRect.height * 0.43),
    );
    final mouthWidth = tileSize * 0.46;
    final mouthStroke = max(3.0, tileSize * 0.085);
    canvas.drawLine(
      mouthCenter - perp * (mouthWidth * 0.5),
      mouthCenter + perp * (mouthWidth * 0.5),
      Paint()
        ..color = active ? const Color(0xFF22D3EE) : const Color(0xFF475569)
        ..strokeWidth = mouthStroke
        ..strokeCap = StrokeCap.round,
    );
    if (active) {
      final glowBreath = reducedAnimations ? 0.6 : (0.45 + 0.55 * sin(_elapsed * 4.5));
      canvas.drawLine(
        mouthCenter - perp * (mouthWidth * 0.45),
        mouthCenter + perp * (mouthWidth * 0.45),
        Paint()
          ..color = const Color(0xFF67E8F9).withAlpha((110 + 95 * glowBreath).round())
          ..strokeWidth = mouthStroke * 0.5
          ..strokeCap = StrokeCap.round,
      );
      // Outward chevron arrow at exit mouth
      final chevTip = mouthCenter + dirUnit * (tileSize * 0.06);
      final chevBase = mouthCenter - dirUnit * (tileSize * 0.08);
      final chevPath = Path()
        ..moveTo(chevBase.dx - perp.dx * (tileSize * 0.095), chevBase.dy - perp.dy * (tileSize * 0.095))
        ..lineTo(chevTip.dx, chevTip.dy)
        ..lineTo(chevBase.dx + perp.dx * (tileSize * 0.095), chevBase.dy + perp.dy * (tileSize * 0.095));
      canvas.drawPath(
        chevPath,
        Paint()
          ..color = const Color(0xFFE0FCFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.8, tileSize * 0.042)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (active) {
      // Preview next queued arrow's color + colorblind shape inside bay
      final next = t.nextArrow!;
      final previewR = tileSize * 0.165;
      final previewColor = next.arrowColor.color;
      canvas.drawCircle(
        bayCenter,
        previewR * 1.18,
        Paint()..color = previewColor.withAlpha(72),
      );
      canvas.drawCircle(
        bayCenter,
        previewR,
        Paint()..color = previewColor,
      );
      canvas.drawCircle(
        bayCenter,
        previewR,
        Paint()
          ..color = Colors.white.withAlpha(185)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      if (showColorBlindSymbols) {
        _drawColorblindShape(
          canvas,
          bayCenter,
          previewR * 0.56,
          next.arrowColor.shape,
        );
      }
    } else {
      // Closed steel garage shutter slats when dispenser is empty
      final slatPaint = Paint()
        ..color = const Color(0xFF475569).withAlpha(180)
        ..strokeWidth = max(1.6, tileSize * 0.038)
        ..strokeCap = StrokeCap.round;
      for (var s = -1; s <= 1; s++) {
        final y = bayCenter.dy + s * (baySize * 0.24);
        canvas.drawLine(
          Offset(bayRect.left + baySize * 0.16, y),
          Offset(bayRect.right - baySize * 0.16, y),
          slatPaint,
        );
      }
    }

    // 4 subtle steel corner rivets
    final rivetOffset = tileSize * 0.34;
    final rivetPaint = Paint()..color = const Color(0xFF94A3B8).withAlpha(175);
    for (final dx in [-rivetOffset, rivetOffset]) {
      for (final dy in [-rivetOffset, rivetOffset]) {
        canvas.drawCircle(
          Offset(dx, cy + dy),
          max(1.5, tileSize * 0.032),
          rivetPaint,
        );
      }
    }

    // Crisp rim border & pulse flash
    canvas.drawRRect(
      faceRRect.deflate(0.8),
      Paint()
        ..color = (active ? const Color(0xFF67E8F9) : Colors.white)
            .withAlpha(active ? 105 : 65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    if (pulseT > 0) {
      canvas.drawRRect(
        faceRRect.inflate(2.2),
        Paint()
          ..color = const Color(0xFF22D3EE).withAlpha((230 * pulseT).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2,
      );
    }

    // High-contrast queue counter badge placed on top-right corner
    // (or top-left if exitDirection is right/up so it never sits over the mouth chevron)
    final badgeOffset = switch (t.exitDirection) {
      ArrowDirection.right => Offset(-tileSize * 0.31, cy - tileSize * 0.31),
      ArrowDirection.up => Offset(tileSize * 0.31, cy + tileSize * 0.31),
      _ => Offset(tileSize * 0.31, cy - tileSize * 0.31),
    };
    final br = tileSize * 0.165;
    canvas.drawCircle(
      badgeOffset,
      br,
      Paint()..color = active ? const Color(0xFF0B1120) : const Color(0xFF1E293B),
    );
    canvas.drawCircle(
      badgeOffset,
      br,
      Paint()
        ..color = active ? const Color(0xFF22D3EE) : const Color(0xFF64748B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: '${t.remaining}',
        style: TextStyle(
          fontFamily: 'Lato',
          fontSize: tileSize * 0.19,
          fontWeight: FontWeight.w900,
          color: active ? const Color(0xFFE0FCFF) : const Color(0xFF94A3B8),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(badgeOffset.dx - tp.width / 2, badgeOffset.dy - tp.height / 2));

    canvas.restore();
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final total = (b - a).distance;
    if (total <= 2) return;
    final dir = (b - a) / total;
    const dash = 8.0;
    const gap = 6.0;
    var dist = 0.0;
    while (dist < total) {
      final segEnd = min(total, dist + dash);
      canvas.drawLine(a + dir * dist, a + dir * segEnd, paint);
      dist += dash + gap;
    }
  }

  void _drawExitTrail(Canvas canvas, _ArrowVisual vis) {
    if (vis.trail.length < 2) return;
    final tileSize = _cellSize * 0.76;
    for (var i = 0; i < vis.trail.length - 1; i++) {
      final frac = (i + 1) / vis.trail.length;
      canvas.drawLine(
        vis.trail[i],
        vis.trail[i + 1],
        Paint()
          ..color = vis.tile.arrowColor.color.withAlpha((85 * frac).round())
          ..strokeWidth = tileSize * 0.76 * frac
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        vis.trail[i],
        vis.trail[i + 1],
        Paint()
          ..color = vis.tile.arrowColor.color.withAlpha((175 * frac).round())
          ..strokeWidth = tileSize * 0.44 * frac
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        vis.trail[i],
        vis.trail[i + 1],
        Paint()
          ..color = Colors.white.withAlpha((175 * frac).round())
          ..strokeWidth = tileSize * 0.16 * frac
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawPortals(Canvas canvas) {
    for (final p in level.portals) {
      final aCenter = _cellCenter(p.rowA, p.colA);
      final bCenter = _cellCenter(p.rowB, p.colB);
      final col = p.color;

      // Subtle dashed energy tether linking twin portals
      _drawDashedLine(
        canvas,
        aCenter,
        bCenter,
        Paint()
          ..color = col.withAlpha(theme.isDark ? 62 : 48)
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );

      for (final pair in [(aCenter, 'A'), (bCenter, 'B')]) {
        final center = pair.$1;
        final label = pair.$2;
        final outerR = _cellSize * 0.40;
        final pulse = reducedAnimations ? 0.5 : (0.5 + 0.5 * sin(_elapsed * 3.6));

        canvas.save();
        canvas.translate(center.dx, center.dy);

        // Soft outer luminous halo
        canvas.drawCircle(
          Offset.zero,
          outerR * (1.06 + pulse * 0.08),
          Paint()..color = col.withAlpha(theme.isDark ? 55 : 42),
        );

        // Deep void core
        canvas.drawCircle(
          Offset.zero,
          outerR * 0.86,
          Paint()
            ..shader = RadialGradient(
              colors: [
                col.withAlpha(210),
                const Color(0xFF0F172A),
                col.withAlpha(180),
              ],
              stops: const [0.0, 0.56, 1.0],
            ).createShader(Rect.fromCircle(center: Offset.zero, radius: outerR * 0.86)),
        );

        // Counter-rotating swirling energy arcs
        canvas.save();
        if (!reducedAnimations) canvas.rotate(_elapsed * 2.4);
        final arcPaint = Paint()
          ..color = Colors.white.withAlpha(210)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(2.0, _cellSize * 0.048)
          ..strokeCap = StrokeCap.round;
        final arcRect = Rect.fromCircle(center: Offset.zero, radius: outerR * 0.72);
        canvas.drawArc(arcRect, 0, pi * 0.65, false, arcPaint);
        canvas.drawArc(arcRect, pi, pi * 0.65, false, arcPaint);
        canvas.restore();

        canvas.save();
        if (!reducedAnimations) canvas.rotate(-_elapsed * 1.8);
        final innerArc = Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.8, _cellSize * 0.042)
          ..strokeCap = StrokeCap.round;
        final innerRect = Rect.fromCircle(center: Offset.zero, radius: outerR * 0.48);
        canvas.drawArc(innerRect, 0.4, pi * 0.75, false, innerArc);
        canvas.drawArc(innerRect, pi + 0.4, pi * 0.75, false, innerArc);
        canvas.restore();

        // Accessible A/B diamond glyph
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontFamily: 'Lato',
              fontSize: _cellSize * 0.22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));

        canvas.restore();
      }
    }
  }

  void _drawArrowTile(Canvas canvas, _ArrowVisual vis) {
    if (vis.spawnProgress <= 0.01) return;

    final dirUnit = _directionUnit(vis.tile.direction);
    var center = vis.pos;
    if (vis.bumpTimer > 0) {
      final bump = sin(vis.bumpTimer * pi / 0.26) * (_cellSize * 0.18);
      center += dirUnit * bump;
    }

    final sp = vis.spawnProgress;
    final popScale = sp < 1.0 ? _easeOutBack(sp) : 1.0;

    final isHorizontal = vis.tile.direction == ArrowDirection.left ||
        vis.tile.direction == ArrowDirection.right;
    final sx = popScale * (isHorizontal ? vis.scaleAlong : vis.scalePerp);
    final sy = popScale * (isHorizontal ? vis.scalePerp : vis.scaleAlong);

    final tileSize = _cellSize * 0.85;
    final isLong2 = vis.tile.length >= 2;
    final radius = Radius.circular(tileSize * (isLong2 ? 0.28 : 0.24));
    final depth = tileSize * 0.10;
    final isHiddenMystery = vis.tile.isHiddenMystery;
    final baseColor = isHiddenMystery
        ? const Color(0xFF24344D)
        : vis.tile.arrowColor.color;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (vis.wobbleTimer > 0) {
      final wobble = sin(vis.wobbleTimer * 44.0) * 0.12 * (vis.wobbleTimer / 0.30);
      canvas.rotate(wobble);
    }
    canvas.scale(sx, sy);

    final headRect = Rect.fromCenter(
      center: Offset(0, -depth * 0.35),
      width: tileSize,
      height: tileSize - depth * 0.4,
    );
    final faceRect = isLong2
        ? headRect.expandToInclude(headRect.shift(-dirUnit * _cellSize))
        : headRect;
    final faceRRect = RRect.fromRectAndRadius(faceRect, radius);
    final lipRRect = RRect.fromRectAndRadius(
      faceRect.shift(Offset(0, depth)),
      radius,
    );

    canvas.drawRRect(
      lipRRect.shift(const Offset(0, 3.5)),
      Paint()..color = Colors.black.withAlpha(theme.isDark ? 115 : 54),
    );

    canvas.drawRRect(
      lipRRect,
      Paint()..color = _darken(baseColor, 0.24),
    );

    final faceGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        _lighten(baseColor, 0.16),
        baseColor,
        _darken(baseColor, 0.08),
      ],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(faceRect);
    canvas.drawRRect(faceRRect, Paint()..shader = faceGradient);

    final sheenRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        faceRect.left + tileSize * 0.12,
        faceRect.top + tileSize * 0.06,
        faceRect.width - tileSize * 0.24,
        tileSize * 0.22,
      ),
      Radius.circular(tileSize * 0.14),
    );
    canvas.drawRRect(
      sheenRect,
      Paint()..color = Colors.white.withAlpha(72),
    );

    // Occasional subtle diagonal specular glint sweeping across idle keycaps
    final glintCycle = ((_elapsed * 0.55 + (vis.tile.row + vis.tile.col) * 0.14) % 4.5);
    if (!vis.isExiting && glintCycle < 0.45) {
      final gp = glintCycle / 0.45;
      final gx = faceRect.left - tileSize * 0.3 + gp * (tileSize * 1.6);
      canvas.save();
      canvas.clipRRect(faceRRect);
      canvas.drawLine(
        Offset(gx, faceRect.top - 8),
        Offset(gx - tileSize * 0.35, faceRect.bottom + 8),
        Paint()
          ..color = Colors.white.withAlpha(55)
          ..strokeWidth = tileSize * 0.16,
      );
      canvas.restore();
    }

    canvas.drawRRect(
      faceRRect.deflate(0.8),
      Paint()
        ..color = isHiddenMystery
            ? const Color(0xFF94A3B8).withAlpha(190)
            : Colors.white.withAlpha(75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHiddenMystery ? 1.6 : 1.2,
    );

    if (vis.flashTimer > 0) {
      final ft = (vis.flashTimer / 0.36).clamp(0.0, 1.0);
      canvas.drawRRect(
        faceRRect.inflate(2.5),
        Paint()
          ..color = Colors.white.withAlpha((240 * ft).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.8,
      );
    }

    final matchesGuided = _isTargetOrLinkedPartner(vis.tile, guidedArrowId);
    final matchesHint = _isTargetOrLinkedPartner(vis.tile, hintedArrowId);
    if (guidedArrowId != null && !matchesGuided && !vis.isExiting) {
      canvas.drawRRect(
        faceRRect,
        Paint()..color = Colors.black.withAlpha(115),
      );
    }

    if (matchesGuided && !vis.isExiting) {
      final pulse = 0.5 + 0.5 * sin(_elapsed * 6.5);
      canvas.drawRRect(
        faceRRect.inflate(3.0 + pulse * 4.5),
        Paint()
          ..color = const Color(0xFFFFCA3A).withAlpha((185 + 70 * pulse).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.0,
      );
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
    } else if (matchesHint && !vis.isExiting) {
      final pulse = 0.5 + 0.5 * sin(_elapsed * 7.5);
      canvas.drawRRect(
        faceRRect.inflate(2.5 + pulse * 3.0),
        Paint()
          ..color = Colors.white.withAlpha((165 + 90 * pulse).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }

    // Directional arrow stays visible even on Mystery `?` so geometry stays fair!
    canvas.save();
    canvas.translate(
      isLong2 ? -dirUnit.dx * _cellSize * 0.5 : 0.0,
      (isLong2 ? -dirUnit.dy * _cellSize * 0.5 : 0.0) - depth * 0.35,
    );
    final baseAngle = switch (vis.tile.direction) {
      ArrowDirection.up => -pi / 2,
      ArrowDirection.down => pi / 2,
      ArrowDirection.left => pi,
      ArrowDirection.right => 0.0,
    };
    final spinDelta = vis.spinProgress >= 1.0
        ? 0.0
        : vis.spinStartAngle * (1.0 - _easeOutBack(vis.spinProgress));
    canvas.rotate(baseAngle + spinDelta);

    final s = tileSize * 0.26;
    final tailExt = isLong2 ? _cellSize * 0.58 : 0.0;
    final headOff = isLong2 ? _cellSize * 0.22 : 0.0;
    final arrowPath = Path()
      ..moveTo(-s * 0.92 - tailExt, -s * 0.33)
      ..lineTo(s * 0.02 + headOff, -s * 0.33)
      ..lineTo(s * 0.02 + headOff, -s * 0.84)
      ..lineTo(s * 0.98 + headOff, 0)
      ..lineTo(s * 0.02 + headOff, s * 0.84)
      ..lineTo(s * 0.02 + headOff, s * 0.33)
      ..lineTo(-s * 0.92 - tailExt, s * 0.33)
      ..close();

    canvas.save();
    canvas.translate(0, 2.2);
    canvas.drawPath(
      arrowPath,
      Paint()..color = Colors.black.withAlpha(65),
    );
    canvas.restore();

    canvas.drawPath(
      arrowPath,
      Paint()..color = isHiddenMystery ? Colors.white.withAlpha(195) : Colors.white,
    );
    canvas.drawPath(
      arrowPath,
      Paint()
        ..color = isHiddenMystery ? Colors.white.withAlpha(195) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.8, tileSize * 0.04)
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    final badgePos = Offset(
      faceRect.right - tileSize * 0.18,
      faceRect.top + tileSize * 0.18,
    );
    if (isHiddenMystery) {
      // Glowing `?` Mystery badge (replaces colorblind shape until unblocked)
      final badgeR = tileSize * 0.145;
      canvas.drawCircle(
        badgePos,
        badgeR,
        Paint()..color = const Color(0xFF1E1B4B).withAlpha(225),
      );
      canvas.drawCircle(
        badgePos,
        badgeR,
        Paint()
          ..color = const Color(0xFFFFD84D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      final qFontSize = tileSize * 0.22;
      if (_questionPainter == null ||
          (_cachedQuestionFontSize - qFontSize).abs() > 0.5) {
        _cachedQuestionFontSize = qFontSize;
        _questionPainter = TextPainter(
          text: TextSpan(
            text: '?',
            style: TextStyle(
              fontFamily: 'Lato',
              fontSize: qFontSize,
              fontWeight: FontWeight.w900,
              color: const Color(0xFFFFE066),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      }
      final qTp = _questionPainter!;
      qTp.paint(
        canvas,
        Offset(badgePos.dx - qTp.width / 2, badgePos.dy - qTp.height / 2),
      );
    } else if (showColorBlindSymbols) {
      _drawColorblindShape(
        canvas,
        badgePos,
        tileSize * 0.085,
        vis.tile.arrowColor.shape,
      );
    }

    // Ice 2-Tap & Reinforced Glacier 3-Tap Frost Shell Overlay (Stage 4+ / 14+)
    if (vis.tile.isFrozen && !vis.isExiting) {
      _drawIceShellOverlay(
        canvas,
        faceRect,
        faceRRect,
        tileSize,
        iceHits: vis.tile.iceHitsRemaining,
      );
    }

    // Lock Overlay with crossed metallic chains & brass padlock (Stage 5+ mechanic)
    if (vis.tile.isLocked && !vis.isExiting) {
      _drawLockOverlay(canvas, faceRect, faceRRect, tileSize);
    }

    // Golden Key Medallion (Stage 5+ mechanic)
    if (vis.tile.isKey && !vis.isExiting) {
      _drawKeyBadge(canvas, faceRect, faceRRect, tileSize);
    }

    // Countdown Bomb Timer Ring & Urgent Sparking Fuse (Stage 8+ mechanic)
    if (vis.tile.isBomb && !vis.isExiting) {
      _drawBombBadge(canvas, faceRect, faceRRect, tileSize, vis.tile.bombMovesRemaining!);
    }

    // Rotating Turntable Compass Clockwise Badge (Stage 12+ mechanic)
    if (vis.tile.isTurntable && !vis.isExiting) {
      _drawTurntableCornerBadge(canvas, faceRect, faceRRect, tileSize);
    }

    canvas.restore();
  }

  /// Renders the circular brass & cyan compass dial resting beneath a Stage 12 Turntable tile.
  void _drawTurntableDial(Canvas canvas, _ArrowVisual vis) {
    final center = vis.pos;
    final dialR = _cellSize * 0.47;
    final pulse = reducedAnimations ? 0.5 : (0.5 + 0.5 * sin(_elapsed * 3.2));

    canvas.save();
    canvas.translate(center.dx, center.dy);

    // Outer recessed brushed-steel bezel ring
    canvas.drawCircle(
      Offset.zero,
      dialR,
      Paint()..color = const Color(0xFF0F172A).withAlpha(theme.isDark ? 195 : 155),
    );
    canvas.drawCircle(
      Offset.zero,
      dialR,
      Paint()
        ..color = const Color(0xFF22D3EE).withAlpha((130 + 65 * pulse).round())
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(2.2, _cellSize * 0.048),
    );

    // 4 cardinal brass compass ticks (N / E / S / W)
    final tickPaint = Paint()
      ..color = const Color(0xFFFBBF24)
      ..strokeWidth = max(2.0, _cellSize * 0.042)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final a = i * (pi / 2);
      final p0 = Offset(cos(a) * (dialR - 3.5), sin(a) * (dialR - 3.5));
      final p1 = Offset(cos(a) * (dialR + 2.5), sin(a) * (dialR + 2.5));
      canvas.drawLine(p0, p1, tickPaint);
    }

    canvas.restore();
  }

  /// Renders the subtle corner clockwise rotation arc on Stage 12 Turntable tiles.
  void _drawTurntableCornerBadge(
    Canvas canvas,
    Rect faceRect,
    RRect faceRRect,
    double tileSize,
  ) {
    final pulse = reducedAnimations ? 0.5 : (0.5 + 0.5 * sin(_elapsed * 3.8));
    canvas.drawRRect(
      faceRRect.inflate(1.2),
      Paint()
        ..color = const Color(0xFF22D3EE).withAlpha((135 + 65 * pulse).round())
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.8, tileSize * 0.042),
    );

    final c = Offset(
      faceRect.left + tileSize * 0.21,
      faceRect.bottom - tileSize * 0.21,
    );
    final r = tileSize * 0.14;
    canvas.drawCircle(
      c,
      r * 1.15,
      Paint()..color = const Color(0xFF0F172A).withAlpha(225),
    );
    canvas.drawCircle(
      c,
      r * 1.15,
      Paint()
        ..color = const Color(0xFF22D3EE)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    // Clockwise curved arc + arrowhead tip
    final arcRect = Rect.fromCircle(center: c, radius: r * 0.62);
    final arcPaint = Paint()
      ..color = const Color(0xFFFDE047)
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.6, tileSize * 0.036)
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -pi * 0.8, pi * 1.45, false, arcPaint);
    final tipAngle = pi * 0.65;
    final tip = Offset(c.dx + cos(tipAngle) * r * 0.62, c.dy + sin(tipAngle) * r * 0.62);
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + r * 0.34, tip.dy - r * 0.04)
      ..lineTo(tip.dx + r * 0.10, tip.dy - r * 0.34)
      ..close();
    canvas.drawPath(head, Paint()..color = const Color(0xFFFDE047));
  }

  /// Renders titanium/cyan (or warm amber when blocked) coupler bars bridging Stage 11 Linked Pairs.
  void _drawLinkCouplers(Canvas canvas) {
    final seenGroups = <int>{};
    for (final a in activeArrows) {
      final gid = a.linkGroupId;
      if (gid == null || !seenGroups.add(gid)) continue;
      final b = _findLinkedPartner(a);
      if (b == null) continue;
      final visA = _visuals[a.id];
      final visB = _visuals[b.id];
      if (visA == null || visB == null || visA.isExiting || visB.isExiting) {
        continue;
      }

      final bothClear = !a.isLocked &&
          !b.isLocked &&
          _findFirstBlocker(a) == null &&
          _findFirstBlocker(b) == null;
      final coreColor =
          bothClear ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B);
      final pulse = reducedAnimations ? 0.5 : (0.5 + 0.5 * sin(_elapsed * 5.0));

      final mid = (visA.pos + visB.pos) / 2;
      final diff = visB.pos - visA.pos;
      final angle = atan2(diff.dy, diff.dx);
      final barLen = _cellSize * 0.56;
      final barThick = max(9.0, _cellSize * 0.19);

      canvas.save();
      canvas.translate(mid.dx, mid.dy);
      canvas.rotate(angle);

      // Subtle glowing halo behind the metallic coupler bar
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: barLen + 4, height: barThick + 5),
          Radius.circular(barThick * 0.6),
        ),
        Paint()..color = coreColor.withAlpha((72 + 55 * pulse).round()),
      );

      // Brushed titanium steel housing
      final barRect = Rect.fromCenter(center: Offset.zero, width: barLen, height: barThick);
      final barRRect = RRect.fromRectAndRadius(barRect, Radius.circular(barThick * 0.42));
      canvas.drawRRect(
        barRRect.shift(const Offset(0, 2.0)),
        Paint()..color = Colors.black.withAlpha(115),
      );
      canvas.drawRRect(
        barRRect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFE2E8F0),
              Color(0xFF94A3B8),
              Color(0xFF475569),
            ],
          ).createShader(barRect),
      );
      canvas.drawRRect(
        barRRect,
        Paint()
          ..color = const Color(0xFF0F172A).withAlpha(185)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );

      // Center energy core LED strip (cyan = tandem ready, amber = partner blocked)
      final ledRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: barLen * 0.44, height: barThick * 0.42),
        Radius.circular(barThick * 0.2),
      );
      canvas.drawRRect(ledRect, Paint()..color = coreColor);
      canvas.drawRRect(
        ledRect.deflate(barThick * 0.10),
        Paint()..color = Colors.white.withAlpha(190),
      );

      // Dual steel rivets anchoring into each arrow cap
      final rivetX = barLen * 0.34;
      for (final x in [-rivetX, rivetX]) {
        canvas.drawCircle(Offset(x, 0), max(2.2, barThick * 0.21), Paint()..color = const Color(0xFF1E293B));
        canvas.drawCircle(Offset(x - 0.5, -0.5), max(1.1, barThick * 0.10), Paint()..color = Colors.white.withAlpha(180));
      }

      canvas.restore();
    }
  }

  void _drawLockOverlay(
    Canvas canvas,
    Rect faceRect,
    RRect faceRRect,
    double tileSize,
  ) {
    canvas.save();
    canvas.clipRRect(faceRRect);
    final chainPaint = Paint()
      ..color = const Color(0xFF1E293B).withAlpha(180)
      ..strokeWidth = max(3.6, tileSize * 0.11)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(faceRect.topLeft, faceRect.bottomRight, chainPaint);
    canvas.drawLine(faceRect.topRight, faceRect.bottomLeft, chainPaint);
    final chainGlint = Paint()
      ..color = const Color(0xFF94A3B8).withAlpha(175)
      ..strokeWidth = max(1.4, tileSize * 0.036)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(faceRect.topLeft, faceRect.bottomRight, chainGlint);
    canvas.drawLine(faceRect.topRight, faceRect.bottomLeft, chainGlint);
    canvas.restore();

    canvas.drawRRect(
      faceRRect.deflate(0.8),
      Paint()
        ..color = const Color(0xFFFFD02C).withAlpha(205)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(2.0, tileSize * 0.05),
    );

    // Crisp brass padlock badge at bottom-left
    final c = Offset(
      faceRect.left + tileSize * 0.24,
      faceRect.bottom - tileSize * 0.24,
    );
    final r = tileSize * 0.17;
    canvas.drawCircle(c, r * 1.12, Paint()..color = const Color(0xFF0F172A).withAlpha(235));
    canvas.drawCircle(
      c,
      r * 1.12,
      Paint()
        ..color = const Color(0xFFFFD02C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawArc(
      Rect.fromCenter(center: c.translate(0, -r * 0.22), width: r * 0.9, height: r * 0.95),
      pi,
      pi,
      false,
      Paint()
        ..color = const Color(0xFFFFE57F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.8, tileSize * 0.045)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c.translate(0, r * 0.20), width: r * 1.15, height: r * 0.88),
        Radius.circular(r * 0.22),
      ),
      Paint()..color = const Color(0xFFFFC107),
    );
    canvas.drawCircle(c.translate(0, r * 0.20), r * 0.16, Paint()..color = const Color(0xFF1E293B));
  }

  void _drawKeyBadge(
    Canvas canvas,
    Rect faceRect,
    RRect faceRRect,
    double tileSize,
  ) {
    final pulse = reducedAnimations ? 0.5 : (0.5 + 0.5 * sin(_elapsed * 5.2));
    canvas.drawRRect(
      faceRRect.inflate(1.5 + pulse * 1.5),
      Paint()
        ..color = const Color(0xFFFFD02C).withAlpha((165 + 70 * pulse).round())
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    final c = Offset(
      faceRect.left + tileSize * 0.22,
      faceRect.top + tileSize * 0.22,
    );
    final r = tileSize * 0.17;
    canvas.drawCircle(c, r * 1.1, Paint()..color = const Color(0xFF422006).withAlpha(235));
    canvas.drawCircle(
      c,
      r * 1.1,
      Paint()
        ..color = const Color(0xFFFFE066)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final keyPaint = Paint()
      ..color = const Color(0xFFFFD02C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(2.0, tileSize * 0.048)
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c.translate(-r * 0.28, 0), r * 0.34, keyPaint);
    canvas.drawLine(c.translate(r * 0.06, 0), c.translate(r * 0.65, 0), keyPaint);
    canvas.drawLine(c.translate(r * 0.44, 0), c.translate(r * 0.44, r * 0.32), keyPaint);
    canvas.drawLine(c.translate(r * 0.64, 0), c.translate(r * 0.64, r * 0.26), keyPaint);
  }

  void _drawBombBadge(
    Canvas canvas,
    Rect faceRect,
    RRect faceRRect,
    double tileSize,
    int movesLeft,
  ) {
    final urgent = movesLeft <= 2;
    final pulse = reducedAnimations
        ? 0.5
        : (0.5 + 0.5 * sin(_elapsed * (urgent ? 12.0 : 4.5)));
    final ringColor = urgent ? const Color(0xFFFF4F64) : const Color(0xFFFFB020);
    canvas.drawRRect(
      faceRRect.inflate(urgent ? (2.0 + pulse * 3.0) : 1.5),
      Paint()
        ..color = ringColor.withAlpha(urgent ? (185 + 70 * pulse).round() : 200)
        ..style = PaintingStyle.stroke
        ..strokeWidth = urgent ? 3.4 : 2.2,
    );

    final c = Offset(
      faceRect.left + tileSize * 0.23,
      faceRect.top + tileSize * 0.23,
    );
    final r = tileSize * 0.19;
    canvas.drawCircle(c, r, Paint()..color = urgent ? const Color(0xFF991B1B) : const Color(0xFF1E293B));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    if (urgent && !reducedAnimations) {
      canvas.drawCircle(
        c.translate(r * 0.65, -r * 0.72),
        tileSize * (0.06 + 0.04 * pulse),
        Paint()..color = const Color(0xFFFFE066),
      );
    }
    final tp = TextPainter(
      text: TextSpan(
        text: '$movesLeft',
        style: TextStyle(
          fontFamily: 'Lato',
          fontSize: tileSize * 0.22,
          fontWeight: FontWeight.w900,
          color: urgent ? const Color(0xFFFFE4E6) : const Color(0xFFFFE066),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy - tp.height / 2));
  }

  void _drawIceShellOverlay(
    Canvas canvas,
    Rect faceRect,
    RRect faceRRect,
    double tileSize, {
    int iceHits = 1,
  }) {
    final isGlacier = iceHits >= 2;
    // Translucent frost glaze keeping underlying color & arrow clearly readable
    canvas.drawRRect(
      faceRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isGlacier
              ? [
                  const Color(0xFFBAE6FD).withAlpha(158),
                  const Color(0xFF0284C7).withAlpha(108),
                  const Color(0xFF0369A1).withAlpha(132),
                ]
              : [
                  const Color(0xFFE0FCFF).withAlpha(118),
                  const Color(0xFF7CE8FF).withAlpha(64),
                  const Color(0xFFC8F7FF).withAlpha(104),
                ],
        ).createShader(faceRect),
    );

    // Crystalline diagonal ice facet lines (& jagged fracture seams on Glacier Ice)
    canvas.save();
    canvas.clipRRect(faceRRect);
    final crystalPaint = Paint()
      ..color = Colors.white.withAlpha(isGlacier ? 195 : 155)
      ..strokeWidth = max(1.3, tileSize * (isGlacier ? 0.038 : 0.032))
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(faceRect.left + tileSize * 0.14, faceRect.top + tileSize * 0.42),
      Offset(faceRect.left + tileSize * 0.42, faceRect.top + tileSize * 0.14),
      crystalPaint,
    );
    canvas.drawLine(
      Offset(faceRect.right - tileSize * 0.36, faceRect.bottom - tileSize * 0.12),
      Offset(faceRect.right - tileSize * 0.12, faceRect.bottom - tileSize * 0.36),
      crystalPaint,
    );
    if (isGlacier) {
      final fracPaint = Paint()
        ..color = const Color(0xFFE0F2FE).withAlpha(205)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.2, tileSize * 0.026)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final fracPath = Path()
        ..moveTo(faceRect.left + tileSize * 0.08, faceRect.bottom - tileSize * 0.24)
        ..lineTo(faceRect.left + tileSize * 0.28, faceRect.bottom - tileSize * 0.34)
        ..lineTo(faceRect.left + tileSize * 0.34, faceRect.bottom - tileSize * 0.14);
      canvas.drawPath(fracPath, fracPaint);
      final fracPath2 = Path()
        ..moveTo(faceRect.right - tileSize * 0.08, faceRect.top + tileSize * 0.26)
        ..lineTo(faceRect.right - tileSize * 0.26, faceRect.top + tileSize * 0.30)
        ..lineTo(faceRect.right - tileSize * 0.32, faceRect.top + tileSize * 0.10);
      canvas.drawPath(fracPath2, fracPaint);
    }
    canvas.restore();

    // Thick frosted crystal rim (double-bevel sapphire shell when iceHits >= 2)
    if (isGlacier) {
      canvas.drawRRect(
        faceRRect.inflate(1.2),
        Paint()
          ..color = const Color(0xFF0C4A6E).withAlpha(220)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(2.8, tileSize * 0.070),
      );
      canvas.drawRRect(
        faceRRect.deflate(2.0),
        Paint()
          ..color = const Color(0xFF7DD3FC).withAlpha(235)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.8, tileSize * 0.042),
      );
    } else {
      canvas.drawRRect(
        faceRRect.deflate(0.9),
        Paint()
          ..color = const Color(0xFFE6FDFF).withAlpha(235)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(2.2, tileSize * 0.055),
      );
    }

    // Top-left emblem: snowflake (1 hit left) or crisp '2' Glacier badge (2 hits left)
    final flakePos = Offset(
      faceRect.left + tileSize * 0.19,
      faceRect.top + tileSize * 0.19,
    );
    final fr = tileSize * (isGlacier ? 0.145 : 0.115);
    canvas.drawCircle(
      flakePos,
      fr * (isGlacier ? 1.08 : 1.18),
      Paint()
        ..color = (isGlacier ? const Color(0xFF0C4A6E) : const Color(0xFF0B3A53))
            .withAlpha(isGlacier ? 235 : 175),
    );
    if (isGlacier) {
      canvas.drawCircle(
        flakePos,
        fr * 1.08,
        Paint()
          ..color = const Color(0xFFBAE6FD)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '$iceHits',
          style: TextStyle(
            fontFamily: 'Lato',
            fontSize: tileSize * 0.19,
            fontWeight: FontWeight.w900,
            color: const Color(0xFFE0F2FE),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(flakePos.dx - tp.width / 2, flakePos.dy - tp.height / 2));
    } else {
      final fp = Paint()
        ..color = const Color(0xFFE0FCFF)
        ..strokeWidth = max(1.2, tileSize * 0.028)
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 3; i++) {
        final a = i * pi / 3;
        final dx = cos(a) * fr * 0.85;
        final dy = sin(a) * fr * 0.85;
        canvas.drawLine(
          Offset(flakePos.dx - dx, flakePos.dy - dy),
          Offset(flakePos.dx + dx, flakePos.dy + dy),
          fp,
        );
      }
    }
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
  ArrowTile tile;
  Offset pos;
  Offset originPos;
  bool isExiting = false;
  double exitElapsed = 0;
  double bumpTimer = 0;
  double flashTimer = 0;
  double wobbleTimer = 0;
  double spinStartAngle = 0;
  double spinProgress = 1.0;
  Offset? slideFromPos;
  double slideProgress;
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
    this.slideFromPos,
    this.slideProgress = 1.0,
    this.spawnDelay = 0,
    this.spawnProgress = 1.0,
  });
}

class _StoneVisual {
  final StoneBlocker stone;
  Offset pos;
  double flashTimer = 0;
  double wobbleTimer = 0;

  _StoneVisual({
    required this.stone,
    required this.pos,
  });
}

class _LaneBeam {
  final Offset start;
  final Offset end;
  final Color color;
  double life = 0.25;
  final double maxLife = 0.25;

  _LaneBeam({required this.start, required this.end, required this.color});
}

class _ShockwaveRing {
  final Offset center;
  final Color color;
  final double maxRadius;
  double life;
  final double maxLife;

  _ShockwaveRing({
    required this.center,
    required this.color,
    required this.maxRadius,
    required this.life,
  }) : maxLife = life;
}

class _LaneCellFlash {
  final int row;
  final int col;
  final Color color;
  double delay;
  double life;
  final double maxLife;

  _LaneCellFlash({
    required this.row,
    required this.col,
    required this.color,
    required this.delay,
    required this.life,
  }) : maxLife = life;
}

class _BlockedRay {
  final Offset start;
  final Offset end;
  final Color color;
  final Offset? targetRingCenter;
  double life = 0.55;
  final double maxLife = 0.55;

  _BlockedRay({
    required this.start,
    required this.end,
    this.color = const Color(0xFFFF595E),
    this.targetRingCenter,
  });
}

class _FlightComet {
  final Offset start;
  final Offset control;
  final Offset end;
  final Color color;
  final double duration;
  double delay;
  double elapsed = 0;
  final List<Offset> trail = [];

  _FlightComet({
    required this.start,
    required this.control,
    required this.end,
    required this.color,
    required this.duration,
    required this.delay,
  });

  Offset positionAt(double t) {
    final u = 1.0 - t;
    return Offset(
      u * u * start.dx + 2 * u * t * control.dx + t * t * end.dx,
      u * u * start.dy + 2 * u * t * control.dy + t * t * end.dy,
    );
  }
}

enum _ParticleShape { circle, shard, confetti }

class _BurstParticle {
  Offset pos;
  Offset vel;
  Color color;
  double life;
  final double maxLife;
  double radius;
  final double gravity;
  final _ParticleShape shape;
  double rotation;
  final double spin;

  _BurstParticle({
    required this.pos,
    required this.vel,
    required this.color,
    required this.life,
    required this.maxLife,
    required this.radius,
    this.gravity = 0,
    this.shape = _ParticleShape.circle,
    this.rotation = 0,
    this.spin = 0,
  });
}

class _FloatingPopup {
  final String text;
  Offset pos;
  final Color color;
  final double baseFontSize;
  double life = 0.78;
  final double maxLife = 0.78;

  _FloatingPopup({
    required this.text,
    required this.pos,
    required this.color,
    this.baseFontSize = 20,
  });
}
