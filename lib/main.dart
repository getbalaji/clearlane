import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'game/clearlane_game.dart';
import 'game/level_generator.dart';
import 'game/models.dart';
import 'game/solver.dart';
import 'services/ad_policy.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ClearLaneApp());
}

class ClearLaneApp extends StatefulWidget {
  const ClearLaneApp({super.key});

  @override
  State<ClearLaneApp> createState() => _ClearLaneAppState();
}

class _ClearLaneAppState extends State<ClearLaneApp> {
  bool _darkMode = true;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _darkMode = prefs.getBool('dark_mode') ?? true;
    });
  }

  Future<void> _toggleTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _darkMode = !_darkMode);
    await prefs.setBool('dark_mode', _darkMode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ClearLane',
      debugShowCheckedModeBanner: false,
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1982C4),
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF6F8FC),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2EC4B6),
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF10131A),
      ),
      home: ClearLaneScreen(
        isDarkMode: _darkMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class _MoveSnapshot {
  final List<ArrowTile> arrows;
  final List<ArrowColor> buffer;
  final List<ColorGate> gates;
  final int activeGateIndex;
  final int combo;

  _MoveSnapshot({
    required this.arrows,
    required this.buffer,
    required this.gates,
    required this.activeGateIndex,
    required this.combo,
  });
}

class ClearLaneScreen extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  const ClearLaneScreen({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  @override
  State<ClearLaneScreen> createState() => _ClearLaneScreenState();
}

class _ClearLaneScreenState extends State<ClearLaneScreen> {
  final AdPolicy _adPolicy = AdPolicy();

  int _stageNumber = 1;
  bool _isDailyMode = false;
  bool _hapticsEnabled = true;
  int _bufferCapacity = 5;

  late ClearLaneLevel _level;
  late ClearLaneGame _game;
  late List<ColorGate> _gates;
  int _activeGateIndex = 0;
  List<ArrowColor> _buffer = [];
  int _combo = 0;
  int _movesMade = 0;
  final List<_MoveSnapshot> _undoStack = [];

  @override
  void initState() {
    super.initState();
    _level = LevelGenerator.generateStage(_stageNumber);
    _gates = _level.gates.map((g) => g.clone()).toList();
    _game = ClearLaneGame(
      level: _level,
      isDarkMode: widget.isDarkMode,
      onArrowCleared: _onArrowCleared,
      onArrowBlocked: _onArrowBlocked,
    );
    _loadProgress();
  }

  @override
  void didUpdateWidget(covariant ClearLaneScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDarkMode != widget.isDarkMode) {
      _game.setDarkMode(widget.isDarkMode);
    }
  }

  Future<void> _loadProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final savedStage = prefs.getInt('stage_number') ?? 1;
    final haptics = prefs.getBool('haptics_enabled') ?? true;
    setState(() {
      _stageNumber = savedStage;
      _hapticsEnabled = haptics;
    });
    _startLevel(stage: _stageNumber, daily: false);
  }

  Future<void> _saveStage(int stage) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('stage_number', stage);
  }

  void _startLevel({required int stage, required bool daily}) {
    final nextLevel = daily
        ? LevelGenerator.generateDaily(DateTime.now().toUtc())
        : LevelGenerator.generateStage(stage);

    setState(() {
      _isDailyMode = daily;
      _bufferCapacity = nextLevel.bufferCapacity;
      _level = nextLevel;
      _gates = nextLevel.gates.map((g) => g.clone()).toList();
      _activeGateIndex = 0;
      _buffer = [];
      _combo = 0;
      _movesMade = 0;
      _undoStack.clear();
    });
    _game.loadLevel(nextLevel, darkMode: widget.isDarkMode);
  }

  void _onArrowBlocked() {
    if (_hapticsEnabled) {
      HapticFeedback.heavyImpact();
    }
  }

  void _onArrowCleared(ArrowTile arrow) {
    // Save snapshot BEFORE applying move (including the arrow that just exited)
    final prevArrows = [arrow, ..._game.activeArrows];
    _undoStack.add(
      _MoveSnapshot(
        arrows: prevArrows,
        buffer: List<ArrowColor>.from(_buffer),
        gates: _gates.map((g) => g.clone()).toList(),
        activeGateIndex: _activeGateIndex,
        combo: _combo,
      ),
    );

    if (_hapticsEnabled) {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _movesMade++;
      if (_activeGateIndex < _gates.length &&
          arrow.arrowColor == _gates[_activeGateIndex].arrowColor) {
        _gates[_activeGateIndex].filledCount++;
        _combo++;
        if (_hapticsEnabled) HapticFeedback.mediumImpact();
        _advanceCompletedGates();
      } else {
        _buffer.add(arrow.arrowColor);
        _combo = 0;
      }
      _drainMatchingBuffer();
    });

    // Check Win / Soft Fail
    if (_game.activeArrows.isEmpty && _buffer.isEmpty) {
      _handleWin();
    } else if (_buffer.length >= _bufferCapacity) {
      _handleSoftFail();
    }
  }

  void _advanceCompletedGates() {
    while (_activeGateIndex < _gates.length &&
        _gates[_activeGateIndex].isComplete) {
      _activeGateIndex++;
    }
  }

  void _drainMatchingBuffer() {
    while (_activeGateIndex < _gates.length) {
      final activeColor = _gates[_activeGateIndex].arrowColor;
      final idx = _buffer.indexOf(activeColor);
      if (idx == -1) break;
      _buffer.removeAt(idx);
      _gates[_activeGateIndex].filledCount++;
      _combo++;
      _advanceCompletedGates();
    }
  }

  void _handleUndo() {
    if (_undoStack.isEmpty) return;
    final snap = _undoStack.removeLast();
    if (_hapticsEnabled) HapticFeedback.selectionClick();
    setState(() {
      _buffer = snap.buffer;
      _gates = snap.gates;
      _activeGateIndex = snap.activeGateIndex;
      _combo = snap.combo;
    });
    _game.restoreArrows(snap.arrows);
  }

  void _handleHint() {
    final hintId = LevelSolver.findHintArrowId(
      remaining: _game.activeArrows,
      buffer: _buffer,
      gates: _gates,
      activeGateIndex: _activeGateIndex,
      rows: _level.rows,
      cols: _level.cols,
    );
    if (hintId != null) {
      if (_hapticsEnabled) HapticFeedback.selectionClick();
      _game.setHint(hintId);
    }
  }

  void _handleAddSlot() {
    if (_bufferCapacity >= 6) return;
    if (_hapticsEnabled) HapticFeedback.mediumImpact();
    setState(() => _bufferCapacity++);
  }

  void _handleWin() {
    if (_hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
    final completed = _stageNumber;
    if (!_isDailyMode) {
      _stageNumber++;
      _saveStage(_stageNumber);
    }

    // Hook point for Milestone 4 AdMob interstitial (enforces Level 1-5 ad-free ramp)
    final shouldShowInterstitial = _adPolicy.canShowInterstitialBetweenLevels(
      completedLevel: completed,
      isAdFreeOrVip: false,
      now: DateTime.now(),
    );
    if (shouldShowInterstitial) {
      _adPolicy.markInterstitialShown(DateTime.now());
    }

    final shareText = _isDailyMode
        ? 'ClearLane Daily ${_level.dailyLabel}\n'
            '${_gates.map((g) => g.arrowColor.emoji).join()} Cleared in $_movesMade moves!\n'
            'Play ClearLane: Arrow Jam Puzzle'
        : null;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(_isDailyMode ? 'Daily Cleared!' : 'Stage $completed Cleared!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Moves: $_movesMade'),
            if (shareText != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(shareText, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ],
        ),
        actions: [
          if (shareText != null)
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: shareText));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Daily result copied!')),
                );
              },
              child: const Text('Copy Share Card'),
            ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _startLevel(stage: _stageNumber, daily: false);
            },
            child: Text(_isDailyMode ? 'Back to Stage $_stageNumber' : 'Next Stage'),
          ),
        ],
      ),
    );
  }

  void _handleSoftFail() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Lane Jammed!'),
        content: const Text(
          'Your buffer dock is full. Add an extra slot to keep going or retry cleanly.',
        ),
        actions: [
          if (_bufferCapacity < 6)
            FilledButton.tonal(
              onPressed: () {
                Navigator.of(context).pop();
                _handleAddSlot();
              },
              child: const Text('+1 Slot (Revive)'),
            ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _startLevel(stage: _stageNumber, daily: _isDailyMode);
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dangerBuffer = _buffer.length >= _bufferCapacity - 1;
    final upcomingGates = _gates.skip(_activeGateIndex).take(3).toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Top HUD
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isDailyMode
                            ? 'Daily ${_level.dailyLabel}'
                            : 'Stage $_stageNumber',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (_level.difficulty == LevelDifficulty.hard)
                        const Text(
                          'HARD STAGE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFF595E),
                          ),
                        )
                      else if (_level.difficulty == LevelDifficulty.relief)
                        const Text(
                          'FLOW RELIEF',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF2EC4B6),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  if (_combo >= 2)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFCA3A).withOpacity(0.22),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'x$_combo FLOW',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFFFCA3A),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Global Daily Challenge',
                    onPressed: () =>
                        _startLevel(stage: _stageNumber, daily: !_isDailyMode),
                    icon: Icon(
                      _isDailyMode ? Icons.grid_view_rounded : Icons.calendar_today_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Toggle Haptics',
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      setState(() => _hapticsEnabled = !_hapticsEnabled);
                      await prefs.setBool('haptics_enabled', _hapticsEnabled);
                    },
                    icon: Icon(
                      _hapticsEnabled ? Icons.vibration : Icons.smartphone,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Toggle Theme',
                    onPressed: widget.onToggleTheme,
                    icon: Icon(
                      widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                    ),
                  ),
                ],
              ),
            ),

            // Active & Upcoming Exit Gates
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < upcomingGates.length; i++)
                    _GateBadge(
                      gate: upcomingGates[i],
                      isActive: i == 0,
                    ),
                ],
              ),
            ),

            // Interactive Flame Board
            Expanded(
              child: GameWidget(game: _game),
            ),

            // Buffer Dock
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: widget.isDarkMode
                    ? const Color(0xFF1A1D26)
                    : const Color(0xFFE9EEF5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: dangerBuffer
                      ? const Color(0xFFFF595E)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(_bufferCapacity, (index) {
                  final hasItem = index < _buffer.length;
                  return Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: hasItem
                          ? _buffer[index].color
                          : (widget.isDarkMode
                              ? const Color(0xFF262B3A)
                              : const Color(0xFFD5DCE8)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: hasItem
                        ? const Icon(Icons.arrow_upward_rounded,
                            color: Colors.white, size: 22)
                        : null,
                  );
                }),
              ),
            ),

            // Bottom Booster Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _BoosterButton(
                    icon: Icons.undo_rounded,
                    label: 'Undo',
                    onTap: _undoStack.isEmpty ? null : _handleUndo,
                  ),
                  _BoosterButton(
                    icon: Icons.lightbulb_outline_rounded,
                    label: 'Hint',
                    onTap: _handleHint,
                  ),
                  _BoosterButton(
                    icon: Icons.add_box_outlined,
                    label: '+1 Slot',
                    onTap: _bufferCapacity >= 6 ? null : _handleAddSlot,
                  ),
                  _BoosterButton(
                    icon: Icons.refresh_rounded,
                    label: 'Retry',
                    onTap: () =>
                        _startLevel(stage: _stageNumber, daily: _isDailyMode),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GateBadge extends StatelessWidget {
  final ColorGate gate;
  final bool isActive;

  const _GateBadge({required this.gate, required this.isActive});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(horizontal: 6),
      padding: EdgeInsets.symmetric(
        horizontal: isActive ? 16 : 10,
        vertical: isActive ? 10 : 6,
      ),
      decoration: BoxDecoration(
        color: gate.arrowColor.color.withOpacity(isActive ? 1.0 : 0.45),
        borderRadius: BorderRadius.circular(14),
        border: isActive ? Border.all(color: Colors.white, width: 2.5) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < gate.requiredCount; i++)
            Container(
              width: isActive ? 12 : 8,
              height: isActive ? 12 : 8,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < gate.filledCount
                    ? Colors.white
                    : Colors.white.withOpacity(0.32),
              ),
            ),
        ],
      ),
    );
  }
}

class _BoosterButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _BoosterButton({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.4 : 1.0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
