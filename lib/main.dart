import 'dart:async';
import 'dart:math';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/theme_catalog.dart';
import 'game/clearlane_game.dart';
import 'game/level_generator.dart';
import 'game/models.dart';
import 'game/solver.dart';
import 'game/stage_blueprint.dart';
import 'l10n/app_strings.dart';
import 'services/ad_policy.dart';
import 'services/progress_service.dart';
import 'ui/modals.dart';
import 'ui/win_modal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ClearLaneApp());
}

class ClearLaneApp extends StatefulWidget {
  final Locale? initialLocaleOverride;

  const ClearLaneApp({super.key, this.initialLocaleOverride});

  @override
  State<ClearLaneApp> createState() => _ClearLaneAppState();
}

class _ClearLaneAppState extends State<ClearLaneApp> {
  final ProgressService _progress = ProgressService();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _progress.load();
    if (mounted) {
      setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTheme = ThemeCatalog.byId(_progress.selectedThemeId);
    final resolvedOverride = widget.initialLocaleOverride ??
        AppStrings.localeFromCode(_progress.languageCode);

    return MaterialApp(
      title: 'ClearLane',
      debugShowCheckedModeBanner: false,
      locale: resolvedOverride,
      supportedLocales: AppStrings.supportedLocales,
      localeResolutionCallback: AppStrings.resolveLocale,
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: activeTheme.isDark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: activeTheme.accent,
        scaffoldBackgroundColor: activeTheme.bgTop,
      ),
      home: ClearLaneScreen(
        progress: _progress,
        isProgressLoaded: _loaded,
        onAppStateChanged: () {
          if (mounted) setState(() {});
        },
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
  final int bufferParks;

  _MoveSnapshot({
    required this.arrows,
    required this.buffer,
    required this.gates,
    required this.activeGateIndex,
    required this.combo,
    required this.bufferParks,
  });
}

class ClearLaneScreen extends StatefulWidget {
  final ProgressService progress;
  final bool isProgressLoaded;
  final VoidCallback onAppStateChanged;

  const ClearLaneScreen({
    super.key,
    required this.progress,
    required this.isProgressLoaded,
    required this.onAppStateChanged,
  });

  @override
  State<ClearLaneScreen> createState() => _ClearLaneScreenState();
}

class _ClearLaneScreenState extends State<ClearLaneScreen>
    with WidgetsBindingObserver {
  final AdPolicy _adPolicy = AdPolicy();

  bool _isDailyMode = false;
  int _playingGlobalLevel = 1;
  int _bufferCapacity = 5;
  bool _levelEnded = false;
  bool _didLoadInitialSavedLevel = false;

  late ClearLaneLevel _level;
  late StageAddress _address;
  late ParEstimate _par;
  late ClearLaneGame _game;
  late List<ColorGate> _gates;

  int _activeGateIndex = 0;
  List<ArrowColor> _buffer = [];
  int _combo = 0;
  int _maxCombo = 0;
  int _bufferParks = 0;
  int _blockedTaps = 0;
  int _undosUsed = 0;
  int _maxDrainChain = 0;
  int _peakBufferCount = 0;

  Timer? _clockTimer;
  bool _timerStarted = false;
  bool _timerPaused = false;
  int _elapsedSeconds = 0;
  int? _timeLimitSeconds;

  final List<_MoveSnapshot> _undoStack = [];

  ClearLaneTheme get _theme => ThemeCatalog.byId(widget.progress.selectedThemeId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _playingGlobalLevel = widget.progress.currentGlobalLevel;
    _level = LevelGenerator.generateStage(_playingGlobalLevel);
    _address = StageBlueprint.forGlobalLevel(
      _playingGlobalLevel,
      arrowCount: _level.arrows.length,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    _par = LevelSolver.calculateParEffort(_level);
    _timeLimitSeconds = _address.recommendedTimeSeconds;
    _gates = _level.gates.map((g) => g.clone()).toList();
    _game = ClearLaneGame(
      level: _level,
      theme: _theme,
      onArrowCleared: _onArrowCleared,
      onArrowBlocked: _onArrowBlocked,
    );
  }

  @override
  void didUpdateWidget(covariant ClearLaneScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _game.setTheme(_theme);
    if (widget.isProgressLoaded && !_didLoadInitialSavedLevel) {
      _didLoadInitialSavedLevel = true;
      _startLevel(globalLevel: widget.progress.currentGlobalLevel, daily: false);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Auto-pause both count-up stopwatch and countdown whenever app backgrounds
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _timerPaused = true;
    } else if (state == AppLifecycleState.resumed) {
      if (!_levelEnded) _timerPaused = false;
    }
  }

  void _ensureTimerStarted() {
    if (_timerStarted || _levelEnded) return;
    _timerStarted = true;
    _timerPaused = false;
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _levelEnded || _timerPaused) return;
      setState(() {
        _elapsedSeconds++;
      });
      if (_timeLimitSeconds != null && _elapsedSeconds >= _timeLimitSeconds!) {
        _levelEnded = true;
        _clockTimer?.cancel();
        _handleTimeout();
      }
    });
  }

  void _startLevel({required int globalLevel, required bool daily}) {
    _clockTimer?.cancel();
    final nextLevel = daily
        ? LevelGenerator.generateDaily(DateTime.now().toUtc())
        : LevelGenerator.generateStage(globalLevel);
    final nextAddress = StageBlueprint.forGlobalLevel(
      daily ? 1 : globalLevel,
      arrowCount: nextLevel.arrows.length,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    if (!daily) {
      widget.progress.syncRetryPoolForStage(nextAddress.stage);
    }
    final nextPar = LevelSolver.calculateParEffort(nextLevel);

    setState(() {
      _isDailyMode = daily;
      _playingGlobalLevel = daily ? _playingGlobalLevel : globalLevel;
      _bufferCapacity = nextLevel.bufferCapacity;
      _level = nextLevel;
      _address = nextAddress;
      _par = nextPar;
      _gates = nextLevel.gates.map((g) => g.clone()).toList();
      _activeGateIndex = 0;
      _buffer = [];
      _combo = 0;
      _maxCombo = 0;
      _bufferParks = 0;
      _blockedTaps = 0;
      _undosUsed = 0;
      _maxDrainChain = 0;
      _peakBufferCount = 0;
      _elapsedSeconds = 0;
      _timerStarted = false;
      _timerPaused = false;
      _timeLimitSeconds = daily ? null : nextAddress.recommendedTimeSeconds;
      _levelEnded = false;
      _undoStack.clear();
    });
    _game.loadLevel(nextLevel, newTheme: _theme);
  }

  void _onArrowBlocked() {
    if (_levelEnded) return;
    _ensureTimerStarted();
    setState(() => _blockedTaps++);
    if (widget.progress.hapticsEnabled) {
      HapticFeedback.heavyImpact();
    }
  }

  void _onArrowCleared(ArrowTile arrow) {
    if (_levelEnded) return;
    _ensureTimerStarted();

    final prevArrows = [arrow, ..._game.activeArrows];
    _undoStack.add(
      _MoveSnapshot(
        arrows: prevArrows,
        buffer: List<ArrowColor>.from(_buffer),
        gates: _gates.map((g) => g.clone()).toList(),
        activeGateIndex: _activeGateIndex,
        combo: _combo,
        bufferParks: _bufferParks,
      ),
    );

    if (widget.progress.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }

    setState(() {
      if (_activeGateIndex < _gates.length &&
          arrow.arrowColor == _gates[_activeGateIndex].arrowColor) {
        _gates[_activeGateIndex].filledCount++;
        _combo++;
        if (widget.progress.hapticsEnabled) HapticFeedback.mediumImpact();
        _advanceCompletedGates();
      } else {
        _buffer.add(arrow.arrowColor);
        _bufferParks++;
        _combo = 0;
      }
      _peakBufferCount = max(_peakBufferCount, _buffer.length);
      final drained = _drainMatchingBuffer();
      _maxDrainChain = max(_maxDrainChain, drained);
      _maxCombo = max(_maxCombo, _combo);
    });

    if (_combo >= 2) {
      _game.triggerComboPopup(_combo, arrow);
    }

    if (_game.activeArrows.isEmpty && _buffer.isEmpty) {
      _levelEnded = true;
      _clockTimer?.cancel();
      _game.triggerWinCelebration();
      Future.delayed(const Duration(milliseconds: 480), () {
        if (mounted) _handleWin();
      });
    } else if (_buffer.length >= _bufferCapacity) {
      _levelEnded = true;
      _timerPaused = true;
      Future.delayed(const Duration(milliseconds: 340), () {
        if (mounted) _handleSoftFail();
      });
    }
  }

  void _advanceCompletedGates() {
    while (_activeGateIndex < _gates.length &&
        _gates[_activeGateIndex].isComplete) {
      _activeGateIndex++;
    }
  }

  int _drainMatchingBuffer() {
    var drained = 0;
    while (_activeGateIndex < _gates.length) {
      final activeColor = _gates[_activeGateIndex].arrowColor;
      final idx = _buffer.indexOf(activeColor);
      if (idx == -1) break;
      _buffer.removeAt(idx);
      _gates[_activeGateIndex].filledCount++;
      _combo++;
      drained++;
      _advanceCompletedGates();
    }
    return drained;
  }

  Future<bool> _authorizeBooster({
    required int coinCost,
    required bool hasFreeToken,
    required VoidCallback consumeFreeToken,
  }) async {
    if (hasFreeToken) {
      consumeFreeToken();
      return true;
    }
    final l10n = AppStrings.of(context);
    _timerPaused = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        scrollable: true,
        backgroundColor: _theme.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l10n.t('useCoinsOrAd'),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: _theme.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: widget.progress.coins >= coinCost
                  ? () => Navigator.of(context).pop('coins')
                  : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  l10n.t('payCoins', {'coins': coinCost}),
                  maxLines: 1,
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop('ad'),
              icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(l10n.t('watchAdFree'), maxLines: 1),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('close')),
          ),
        ],
      ),
    );
    if (!_levelEnded) _timerPaused = false;
    if (choice == 'coins') {
      final ok = widget.progress.spendCoins(coinCost);
      setState(() {});
      return ok;
    }
    return choice == 'ad';
  }

  Future<void> _handleUndo() async {
    if (_undoStack.isEmpty) return;
    final allowed = await _authorizeBooster(
      coinCost: EconomyConfig.undoCost,
      hasFreeToken: widget.progress.freeUndos > 0,
      consumeFreeToken: () {
        widget.progress.freeUndos--;
        widget.progress.save();
      },
    );
    if (!allowed || _undoStack.isEmpty) return;

    final snap = _undoStack.removeLast();
    if (widget.progress.hapticsEnabled) HapticFeedback.selectionClick();
    setState(() {
      _levelEnded = false;
      _timerPaused = false;
      _undosUsed++;
      _buffer = snap.buffer;
      _gates = snap.gates;
      _activeGateIndex = snap.activeGateIndex;
      _combo = snap.combo;
      _bufferParks = snap.bufferParks;
    });
    _game.restoreArrows(snap.arrows);
  }

  Future<void> _handleHint() async {
    final hintId = LevelSolver.findHintArrowId(
      remaining: _game.activeArrows,
      buffer: _buffer,
      gates: _gates,
      activeGateIndex: _activeGateIndex,
      rows: _level.rows,
      cols: _level.cols,
    );
    if (hintId == null) return;

    final allowed = await _authorizeBooster(
      coinCost: EconomyConfig.hintCost,
      hasFreeToken: widget.progress.freeHints > 0,
      consumeFreeToken: () {
        widget.progress.freeHints--;
        widget.progress.save();
      },
    );
    if (!allowed) return;

    if (widget.progress.hapticsEnabled) HapticFeedback.selectionClick();
    _game.setHint(hintId);
    setState(() {});
  }

  Future<void> _handleAddSlot() async {
    if (_bufferCapacity >= 6) return;
    final allowed = await _authorizeBooster(
      coinCost: EconomyConfig.extraSlotCost,
      hasFreeToken: false,
      consumeFreeToken: () {},
    );
    if (!allowed) return;

    if (widget.progress.hapticsEnabled) HapticFeedback.mediumImpact();
    setState(() {
      _levelEnded = false;
      _timerPaused = false;
      _bufferCapacity++;
    });
  }

  Future<void> _attemptRetry({bool fromWinModal = false}) async {
    if (_isDailyMode) {
      _startLevel(globalLevel: _playingGlobalLevel, daily: true);
      return;
    }

    final stage = _address.stage;
    if (widget.progress.consumeFreeRetryForStage(stage)) {
      _startLevel(globalLevel: _playingGlobalLevel, daily: false);
      return;
    }

    // Stage shared retry pool is at 0: let player choose Ad (+2) or Coins
    _timerPaused = true;
    final granted = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => RetryCapDialog(
        theme: _theme,
        stage: stage,
        coins: widget.progress.coins,
        onWatchAd: () {
          widget.progress.grantRetries(EconomyConfig.retryAdGrantCount);
          Navigator.of(dialogCtx).pop(true);
        },
        onBuyOne: () {
          if (widget.progress.spendCoins(EconomyConfig.retrySingleCoinCost)) {
            widget.progress.grantRetries(1);
            Navigator.of(dialogCtx).pop(true);
          }
        },
        onBuyThree: () {
          if (widget.progress.spendCoins(EconomyConfig.retryPack3CoinCost)) {
            widget.progress.grantRetries(3);
            Navigator.of(dialogCtx).pop(true);
          }
        },
      ),
    );

    if (granted == true && widget.progress.consumeFreeRetryForStage(stage)) {
      _startLevel(globalLevel: _playingGlobalLevel, daily: false);
    } else if (!fromWinModal && !_levelEnded) {
      _timerPaused = false;
    }
    setState(() {});
  }

  void _handleWin() {
    if (widget.progress.hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }

    final remainingSec = _timeLimitSeconds != null
        ? max(0, _timeLimitSeconds! - _elapsedSeconds)
        : null;

    final telemetry = RunTelemetry(
      arrowCount: _level.arrows.length,
      bufferParks: _bufferParks,
      blockedTaps: _blockedTaps,
      undosUsed: _undosUsed,
      maxCombo: _maxCombo,
      maxDrainChain: _maxDrainChain,
      peakBufferCount: _peakBufferCount,
      elapsedSeconds: max(1, _elapsedSeconds),
      timeLimitSeconds: _timeLimitSeconds,
      timeRemainingSeconds: remainingSec,
    );

    final stars = StageBlueprint.calculateFiveStars(
      role: _isDailyMode ? LevelRole.hard : _address.role,
      playerEffort: telemetry.playerEffort,
      parEffort: _par.parEffort,
      timeLimitSeconds: _timeLimitSeconds,
      timeRemainingSeconds: remainingSec,
    );
    final isGenius = telemetry.playerEffort < _par.parEffort;
    final score = StageBlueprint.calculateCompositeScore(
      arrowCount: _level.arrows.length,
      parEffort: _par.parEffort,
      playerEffort: telemetry.playerEffort,
      elapsedSeconds: telemetry.elapsedSeconds,
      maxCombo: _maxCombo,
      stars: stars,
    );
    final skillHighlight = StageBlueprint.evaluateSkillHighlight(
      role: _isDailyMode ? LevelRole.hard : _address.role,
      telemetry: telemetry,
      parEffort: _par.parEffort,
      bufferCapacity: _bufferCapacity,
    );

    final scoreKey = _isDailyMode
        ? 'daily_${_level.dailyLabel}'
        : 'lvl_${_address.globalLevel}';

    final settlement = widget.progress.recordWin(
      address: _address,
      isDaily: _isDailyMode,
      scoreKey: scoreKey,
      stars: stars,
      isGenius: isGenius,
      score: score,
      telemetry: telemetry,
      parEffort: _par.parEffort,
      bufferCapacity: _bufferCapacity,
    );
    setState(() {});

    final shouldShowInterstitial = _adPolicy.canShowInterstitialBetweenLevels(
      completedLevel: _address.globalLevel,
      isAdFreeOrVip: false,
      now: DateTime.now(),
    );

    final starGlyphs = List.generate(5, (i) => i < stars ? '★' : '☆').join();
    final shareText = _isDailyMode
        ? 'ClearLane Daily ${_level.dailyLabel}\n'
            '${_gates.map((g) => g.arrowColor.emoji).join()}\n'
            '$starGlyphs${isGenius ? ' 👑G' : ''} · YOU ${telemetry.playerEffort} / PAR ${_par.parEffort} · ${_formatClock(telemetry.elapsedSeconds)}\n'
            'Play ClearLane: https://play.google.com/store/apps/details?id=com.balaji.clearlane'
        : null;

    final benchmarks = StageBlueprint.targetBenchmarks(
      arrowCount: _level.arrows.length,
      parEffort: _par.parEffort,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => WinAchievementModal(
        theme: _theme,
        address: _address,
        isDaily: _isDailyMode,
        dailyLabel: _level.dailyLabel,
        telemetry: telemetry,
        par: _par,
        stars: stars,
        score: score,
        skillHighlight: skillHighlight,
        settlement: settlement,
        personalTopRuns: widget.progress.topRunsForKey(scoreKey),
        benchmarks: benchmarks,
        stageRetriesRemaining: widget.progress.retryPoolRemaining,
        dailyShareText: shareText,
        onDoubleBaseAd: () {
          widget.progress.addCoins(settlement.baseCoinsEarned);
          setState(() {});
        },
        onRetry: () {
          Navigator.of(dialogCtx).pop();
          _attemptRetry(fromWinModal: true);
        },
        onNext: () {
          Navigator.of(dialogCtx).pop();
          if (shouldShowInterstitial) {
            _adPolicy.markInterstitialShown(DateTime.now());
          }
          final nextLvl = _isDailyMode
              ? widget.progress.currentGlobalLevel
              : _address.globalLevel + 1;
          _startLevel(globalLevel: nextLvl, daily: false);
        },
      ),
    );
  }

  void _handleSoftFail() {
    final l10n = AppStrings.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        scrollable: true,
        backgroundColor: _theme.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          l10n.t('laneJammed'),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: _theme.textPrimary,
          ),
        ),
        content: Text(
          l10n.t('jamDesc'),
          style: TextStyle(color: _theme.textMuted),
        ),
        actions: [
          if (_bufferCapacity < 6)
            FilledButton.tonal(
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                _handleAddSlot();
              },
              child: Text(l10n.t('addSlot')),
            ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _attemptRetry();
            },
            child: Text(
              _isDailyMode
                  ? l10n.t('retry')
                  : l10n.t('retryLeft', {
                      'left': widget.progress.retryPoolRemaining,
                    }),
            ),
          ),
        ],
      ),
    );
  }

  void _handleTimeout() {
    final l10n = AppStrings.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        scrollable: true,
        backgroundColor: _theme.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          l10n.t('timeUp'),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: _theme.textPrimary,
          ),
        ),
        content: Text(
          l10n.t('timeUpDesc'),
          style: TextStyle(color: _theme.textMuted),
        ),
        actions: [
          FilledButton.tonal(
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              final ok = await _authorizeBooster(
                coinCost: EconomyConfig.timeoutContinueCoinCost,
                hasFreeToken: false,
                consumeFreeToken: () {},
              );
              if (ok && mounted) {
                setState(() {
                  _timeLimitSeconds =
                      (_timeLimitSeconds ?? _elapsedSeconds) +
                          EconomyConfig.timeoutExtraSeconds;
                  _levelEnded = false;
                  _timerStarted = false;
                });
                _ensureTimerStarted();
              } else if (mounted) {
                _attemptRetry();
              }
            },
            child: Text(l10n.t('addTime')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _attemptRetry();
            },
            child: Text(l10n.t('retry')),
          ),
        ],
      ),
    );
  }

  void _openThemeShop() {
    _timerPaused = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.82,
        child: ThemeShopSheet(
          progress: widget.progress,
          onChanged: () {
            _game.setTheme(_theme);
            widget.onAppStateChanged();
            setState(() {});
          },
        ),
      ),
    ).whenComplete(() {
      if (!_levelEnded) _timerPaused = false;
    });
  }

  void _openProfileVaults() {
    _timerPaused = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: ProfileVaultsSheet(
          progress: widget.progress,
          activeStage: _address.stage,
          onLanguageChanged: (code) {
            widget.progress.languageCode = code;
            widget.progress.save();
            widget.onAppStateChanged();
            setState(() {});
          },
          onChanged: () {
            widget.onAppStateChanged();
            setState(() {});
          },
        ),
      ),
    ).whenComplete(() {
      if (!_levelEnded) _timerPaused = false;
    });
  }

  String _formatClock(int sec) {
    final safe = max(0, sec);
    final m = safe ~/ 60;
    final s = safe % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final t = _theme;
    final dangerBuffer = _buffer.length >= _bufferCapacity - 1;
    final upcomingGates = _gates.skip(_activeGateIndex).take(3).toList();

    final isCountdown = _timeLimitSeconds != null;
    final displaySeconds = isCountdown
        ? max(0, _timeLimitSeconds! - _elapsedSeconds)
        : _elapsedSeconds;
    final urgentClock = isCountdown && displaySeconds <= 15;

    final roleTag = switch (_address.role) {
      LevelRole.boss => (l10n.t('bossTag'), const Color(0xFFFF595E)),
      LevelRole.hard => (l10n.t('hardTag'), const Color(0xFFFF595E)),
      LevelRole.sprint => (l10n.t('sprintTag'), const Color(0xFFFFCA3A)),
      LevelRole.relief => (l10n.t('reliefTag'), const Color(0xFF2EC4B6)),
      _ => null,
    };

    return Scaffold(
      body: ProceduralThemeBackdrop(
        theme: t,
        child: SafeArea(
          child: Column(
            children: [
              // Top HUD
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              _isDailyMode
                                  ? l10n.t('dailyTitle', {
                                      'date': _level.dailyLabel ?? '',
                                    })
                                  : l10n.t('stageHud', {
                                      'stage': _address.stage,
                                      'level': _address.levelInStage,
                                    }),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: t.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              // Uncapped Stopwatch OR Countdown Clock
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: urgentClock
                                      ? const Color(0xFFFF595E).withAlpha(55)
                                      : t.boardBg.withAlpha(180),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: urgentClock
                                        ? const Color(0xFFFF595E)
                                        : t.textMuted.withAlpha(45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isCountdown
                                          ? Icons.hourglass_bottom_rounded
                                          : Icons.timer_outlined,
                                      size: 12,
                                      color: urgentClock
                                          ? const Color(0xFFFF595E)
                                          : t.textMuted,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      _formatClock(displaySeconds),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: urgentClock
                                            ? const Color(0xFFFF595E)
                                            : t.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!_isDailyMode && roleTag != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  roleTag.$1,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: roleTag.$2,
                                  ),
                                ),
                              ],
                              if (_combo >= 2) ...[
                                const SizedBox(width: 6),
                                Text(
                                  'x$_combo',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: t.secondaryAccent,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Coin Balance Pill (tap opens Theme Shop)
                    InkWell(
                      onTap: _openThemeShop,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: t.boardBg.withAlpha(200),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: t.secondaryAccent.withAlpha(110),
                          ),
                        ),
                        child: Text(
                          '🪙 ${widget.progress.coins}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: t.secondaryAccent,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.t('profileVaults'),
                      onPressed: _openProfileVaults,
                      icon: Icon(
                        Icons.emoji_events_rounded,
                        color: t.textPrimary,
                        size: 21,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.t('themesShop'),
                      onPressed: _openThemeShop,
                      icon: Icon(
                        Icons.palette_outlined,
                        color: t.accent,
                        size: 21,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Daily',
                      onPressed: () => _startLevel(
                        globalLevel: widget.progress.currentGlobalLevel,
                        daily: !_isDailyMode,
                      ),
                      icon: Icon(
                        _isDailyMode
                            ? Icons.grid_view_rounded
                            : Icons.calendar_today_rounded,
                        color: t.textPrimary,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),

              // Active & Upcoming Exit Gates (locked LTR so arrow geometry matches)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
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
              ),

              // Interactive Flame Board — strictly LTR even in Arabic RTL locale!
              Expanded(
                child: Directionality(
                  key: const ValueKey('clearlane_board_ltr'),
                  textDirection: TextDirection.ltr,
                  child: GameWidget(game: _game),
                ),
              ),

              // Buffer Dock (LTR)
              Directionality(
                textDirection: TextDirection.ltr,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: t.boardBg.withAlpha(220),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: dangerBuffer
                          ? const Color(0xFFFF595E)
                          : t.accent.withAlpha(55),
                      width: dangerBuffer ? 2.2 : 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(_bufferCapacity, (index) {
                      final hasItem = index < _buffer.length;
                      final slotColor = hasItem ? _buffer[index].color : null;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: _bufferCapacity >= 6 ? 40 : 44,
                        height: _bufferCapacity >= 6 ? 40 : 44,
                        decoration: BoxDecoration(
                          gradient: hasItem
                              ? LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    HSLColor.fromColor(slotColor!)
                                        .withLightness(
                                          (HSLColor.fromColor(slotColor)
                                                      .lightness +
                                                  0.12)
                                              .clamp(0.0, 1.0),
                                        )
                                        .toColor(),
                                    slotColor,
                                  ],
                                )
                              : null,
                          color: hasItem ? null : t.slotBg,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: hasItem
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(65),
                                    offset: const Offset(0, 3),
                                    blurRadius: 4,
                                  ),
                                ]
                              : null,
                        ),
                        child: hasItem
                            ? const Icon(
                                Icons.arrow_upward_rounded,
                                color: Colors.white,
                                size: 22,
                              )
                            : null,
                      );
                    }),
                  ),
                ),
              ),

              // Bottom Booster Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                child: Row(
                  children: [
                    _BoosterButton(
                      icon: Icons.undo_rounded,
                      label: l10n.t('undo'),
                      badge: widget.progress.freeUndos > 0
                          ? '${widget.progress.freeUndos}'
                          : '${EconomyConfig.undoCost}',
                      color: t.textPrimary,
                      accent: t.accent,
                      onTap: _undoStack.isEmpty ? null : _handleUndo,
                    ),
                    _BoosterButton(
                      icon: Icons.lightbulb_outline_rounded,
                      label: l10n.t('hint'),
                      badge: widget.progress.freeHints > 0
                          ? '${widget.progress.freeHints}'
                          : '${EconomyConfig.hintCost}',
                      color: t.textPrimary,
                      accent: t.accent,
                      onTap: _handleHint,
                    ),
                    _BoosterButton(
                      icon: Icons.add_box_outlined,
                      label: l10n.t('addSlot'),
                      badge: '${EconomyConfig.extraSlotCost}',
                      color: t.textPrimary,
                      accent: t.accent,
                      onTap: _bufferCapacity >= 6 ? null : _handleAddSlot,
                    ),
                    _BoosterButton(
                      icon: Icons.refresh_rounded,
                      label: _isDailyMode
                          ? l10n.t('retry')
                          : l10n.t('retryLeft', {
                              'left': widget.progress.retryPoolRemaining,
                            }),
                      badge: null,
                      color: t.textPrimary,
                      accent: t.secondaryAccent,
                      onTap: () => _attemptRetry(),
                    ),
                  ],
                ),
              ),
            ],
          ),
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
    final c = gate.arrowColor.color;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(horizontal: 5),
      padding: EdgeInsets.symmetric(
        horizontal: isActive ? 15 : 10,
        vertical: isActive ? 9 : 5,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HSLColor.fromColor(c)
                .withLightness(
                  (HSLColor.fromColor(c).lightness + 0.12).clamp(0.0, 1.0),
                )
                .toColor()
                .withAlpha(isActive ? 255 : 130),
            c.withAlpha(isActive ? 255 : 130),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: isActive ? Border.all(color: Colors.white, width: 2.2) : null,
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: c.withAlpha(110),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < gate.requiredCount; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: isActive ? 12 : 7,
              height: isActive ? 12 : 7,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < gate.filledCount
                    ? Colors.white
                    : Colors.white.withAlpha(80),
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
  final String? badge;
  final Color color;
  final Color accent;
  final VoidCallback? onTap;

  const _BoosterButton({
    required this.icon,
    required this.label,
    required this.badge,
    required this.color,
    required this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Opacity(
        opacity: onTap == null ? 0.38 : 1.0,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(icon, size: 23, color: color),
                    if (badge != null)
                      Positioned(
                        right: -14,
                        top: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(220),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
