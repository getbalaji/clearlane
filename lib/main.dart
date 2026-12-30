import 'dart:async';
import 'dart:math';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/theme_catalog.dart';
import 'game/clearlane_game.dart';
import 'game/difficulty_assessor.dart';
import 'game/level_generator.dart';
import 'game/models.dart';
import 'game/solver.dart';
import 'game/stage_blueprint.dart';
import 'game/training_levels.dart';
import 'l10n/app_strings.dart';
import 'services/ad_policy.dart';
import 'services/account_service.dart';
import 'services/progress_service.dart';
import 'services/share_card_service.dart';
import 'services/sound_service.dart';
import 'ui/compliance_and_account_sheets.dart';
import 'ui/endless_modal.dart';
import 'ui/home_screen.dart';
import 'ui/liquid_lanes_opening.dart';
import 'ui/live_move_strip.dart';
import 'ui/modals.dart';
import 'ui/win_modal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ClearLaneApp());
}

class ClearLaneApp extends StatefulWidget {
  final Locale? initialLocaleOverride;
  final bool startOnBoard;
  final bool skipOpening;
  final int? initialGlobalLevel;

  const ClearLaneApp({
    super.key,
    this.initialLocaleOverride,
    this.startOnBoard = false,
    this.skipOpening = false,
    this.initialGlobalLevel,
  });

  @override
  State<ClearLaneApp> createState() => _ClearLaneAppState();
}

class _ClearLaneAppState extends State<ClearLaneApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final ProgressService _progress = ProgressService();
  final AccountService _account = AccountService();
  // Hoisted so interstitial cooldown survives Home <-> Play navigation.
  final AdPolicy _adPolicy = AdPolicy();
  bool _ageGatePrompted = false;
  bool _loaded = false;
  late bool _showHome;
  bool _openingActive = false;
  bool _openingFullDaily = true;
  int _openingRunId = 0;

  int _launchGlobalLevel = 1;
  bool _launchDaily = false;
  bool _launchEndless = false;
  bool _launchPractice = false;
  int _launchPracticeStage = 1;
  PausedRunSnapshot? _pausedRun;
  bool _resumeFromPaused = false;
  int _sessionCounter = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SoundService.instance.initPlatformBridge();
    _showHome = !widget.startOnBoard;
    _launchGlobalLevel = max(1, widget.initialGlobalLevel ?? 1);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(SoundService.instance.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        SoundService.instance.resumeFromLifecycle();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        SoundService.instance.pauseForLifecycle();
    }
  }

  Future<void> _init() async {
    await _progress.load();
    await _account.load();
    final lifeState = WidgetsBinding.instance.lifecycleState;
    if (lifeState != null && lifeState != AppLifecycleState.resumed) {
      SoundService.instance.pauseForLifecycle();
    }
    SoundService.instance.syncPreferences(
      sfx: _progress.sfxEnabled,
      haptics: _progress.hapticsEnabled,
      music: _progress.musicEnabled,
      newSfxVolume: _progress.sfxVolume,
      newMusicVolume: _progress.musicVolume,
    );
    unawaited(SoundService.instance.preload());
    final playOpening = !widget.startOnBoard && !widget.skipOpening;
    final fullDaily = playOpening ? _progress.consumeFullOpeningForToday() : false;

    if (mounted) {
      setState(() {
        _loaded = true;
        _launchGlobalLevel = widget.initialGlobalLevel ?? _progress.currentGlobalLevel;
        _openingActive = playOpening;
        _openingFullDaily = fullDaily;
      });
      if (!playOpening) {
        _maybePromptAgeGate();
      }
    }
  }

  void _maybePromptAgeGate() {
    if (!_progress.ageGateCompleted && !_ageGatePrompted && !widget.startOnBoard) {
      _ageGatePrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showAgeGate());
    }
  }

  void _onOpeningComplete() {
    if (!mounted) return;
    setState(() => _openingActive = false);
    _maybePromptAgeGate();
  }

  void _replayFullOpening() {
    if (!mounted) return;
    setState(() {
      _openingRunId++;
      _openingFullDaily = true;
      _openingActive = true;
    });
  }

  Future<void> _showAgeGate() async {
    final ctx = _navKey.currentContext;
    if (ctx == null || _progress.ageGateCompleted) return;
    final t = ThemeCatalog.byId(_progress.selectedThemeId);
    await showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: NeutralAgeGateDialog(
          theme: t,
          onSelectedIsMinor: (isMinor) {
            _progress.setAgeGateResult(isMinor: isMinor);
            Navigator.of(dialogCtx).pop();
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  void _openGame({
    required int globalLevel,
    bool daily = false,
    bool endless = false,
    bool practice = false,
    int practiceStage = 1,
    bool resumePaused = false,
  }) {
    setState(() {
      _launchGlobalLevel = max(1, globalLevel);
      _launchDaily = daily;
      _launchEndless = endless;
      _launchPractice = practice;
      _launchPracticeStage = practiceStage;
      _resumeFromPaused = resumePaused;
      if (!resumePaused) {
        _pausedRun = null;
      }
      _sessionCounter++;
      _showHome = false;
    });
  }

  void _returnToHome(PausedRunSnapshot? snapshot) {
    setState(() {
      _pausedRun = snapshot;
      _resumeFromPaused = false;
      _showHome = true;
    });
  }

  /// Closes the infinite Stage-selector replay loophole!
  /// Starting a brand-new frontier level is FREE.
  /// Replaying ANY previously cleared level (from Stages, Replay Previous, or
  /// wiping a paused run with Retry) MUST consume 1 Retry from the Stage pool,
  /// or open RetryCapDialog (Watch Ad +2 OR Coins 50/90) when retries are 0.
  Future<void> _openWithRetryGate(
    int targetGlobalLevel, {
    bool forceConsumeRetry = false,
  }) async {
    final safeLv = max(1, targetGlobalLevel);
    final vipUnlimited = _progress.hasUnlimitedReplayFor(safeLv);
    final needsRetry =
        (forceConsumeRetry || _progress.isReplayLevel(safeLv)) && !vipUnlimited;

    if (!needsRetry) {
      _openGame(globalLevel: safeLv);
      return;
    }

    final activeStage = _progress.currentStage;
    if (_progress.consumeFreeRetryForStage(activeStage)) {
      _openGame(globalLevel: safeLv);
      return;
    }

    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final activeTheme = ThemeCatalog.byId(_progress.selectedThemeId);

    final granted = await showDialog<bool>(
      context: ctx,
      builder: (dialogCtx) => RetryCapDialog(
        theme: activeTheme,
        stage: activeStage,
        coins: _progress.coins,
        onWatchAd: () {
          _progress.grantRetries(EconomyConfig.retryAdGrantCount);
          Navigator.of(dialogCtx).pop(true);
        },
        onBuyOne: () {
          if (_progress.spendCoins(EconomyConfig.retrySingleCoinCost)) {
            _progress.grantRetries(1);
            Navigator.of(dialogCtx).pop(true);
          }
        },
        onBuyThree: () {
          if (_progress.spendCoins(EconomyConfig.retryPack3CoinCost)) {
            _progress.grantRetries(3);
            Navigator.of(dialogCtx).pop(true);
          }
        },
      ),
    );

    if (granted == true && _progress.consumeFreeRetryForStage(activeStage)) {
      _openGame(globalLevel: safeLv);
    } else if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTheme = ThemeCatalog.byId(_progress.selectedThemeId);
    final resolvedOverride = widget.initialLocaleOverride ??
        AppStrings.localeFromCode(_progress.languageCode);

    return MaterialApp(
      navigatorKey: _navKey,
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
        fontFamily: 'Lato',
        brightness: activeTheme.isDark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: activeTheme.accent,
        scaffoldBackgroundColor: activeTheme.bgTop,
      ),
      home: AnimatedSwitcher(
        duration: _progress.reducedAnimations
            ? Duration.zero
            : const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _showHome
            ? Stack(
                key: const ValueKey('home_hub_root'),
                children: [
                  ClearLaneHomeScreen(
                    progress: _progress,
                    account: _account,
                    pausedRun: _pausedRun,
                    onPlayFrontier: () => _openGame(
                      globalLevel: _progress.currentGlobalLevel,
                    ),
                    onResumePaused: () {
                      final snap = _pausedRun;
                      if (snap == null) {
                        _openGame(globalLevel: _progress.currentGlobalLevel);
                      } else {
                        _openGame(
                          globalLevel: snap.globalLevel,
                          daily: snap.isDaily,
                          resumePaused: true,
                        );
                      }
                    },
                    onPlaySpecificLevel: (lv) => _openWithRetryGate(lv),
                    onRetryPaused: () {
                      final snap = _pausedRun;
                      if (snap != null) {
                        _openWithRetryGate(
                          snap.globalLevel,
                          forceConsumeRetry: true,
                        );
                      }
                    },
                    onPlayDaily: () => _openGame(
                      globalLevel: _progress.currentGlobalLevel,
                      daily: true,
                    ),
                    onPlayEndless: () => _openGame(
                      globalLevel: _progress.currentGlobalLevel,
                      endless: true,
                    ),
                    onStartPractice: (stage) => _openGame(
                      globalLevel: (stage - 1) * 10 + 1,
                      practice: true,
                      practiceStage: stage,
                    ),
                    onLanguageChanged: (code) {
                      _progress.languageCode = code;
                      _progress.save();
                      if (mounted) setState(() {});
                    },
                    onStateChanged: () {
                      if (mounted) setState(() {});
                    },
                    onAccountDeleted: () async {
                      await _account.signOutToGuest();
                      await _progress.wipeAllData();
                      SoundService.instance.syncPreferences(
                        sfx: _progress.sfxEnabled,
                        haptics: _progress.hapticsEnabled,
                        music: _progress.musicEnabled,
                        newSfxVolume: _progress.sfxVolume,
                        newMusicVolume: _progress.musicVolume,
                      );
                      if (mounted) {
                        setState(() {
                          _pausedRun = null;
                          _launchGlobalLevel = 1;
                          _ageGatePrompted = false;
                        });
                      }
                    },
                    onReplayOpening: _replayFullOpening,
                  ),
                  if (_openingActive)
                    Positioned.fill(
                      child: LiquidLanesOpening(
                        key: ValueKey('liquid_lanes_$_openingRunId'),
                        theme: activeTheme,
                        isFullDaily: _openingFullDaily,
                        onComplete: _onOpeningComplete,
                      ),
                    ),
                ],
              )
            : ClearLaneScreen(
                key: ValueKey('clearlane_session_$_sessionCounter'),
                progress: _progress,
                adPolicy: _adPolicy,
                isProgressLoaded: _loaded,
                initialGlobalLevel: _launchGlobalLevel,
                initialDaily: _launchDaily,
                initialEndless: _launchEndless,
                initialPractice: _launchPractice,
                initialPracticeStage: _launchPracticeStage,
                resumeSnapshot: _resumeFromPaused ? _pausedRun : null,
                onReturnHome: _returnToHome,
                onAppStateChanged: () {
                  if (mounted) setState(() {});
                },
              ),
      ),
    );
  }
}

class _MoveSnapshot {
  final List<ArrowTile> arrows;
  final List<DispenserTunnel> tunnels;
  final List<ArrowColor> buffer;
  final List<ColorGate> gates;
  final int activeGateIndex;
  final int combo;
  final int bufferParks;
  final int trainingStepIndex;

  _MoveSnapshot({
    required this.arrows,
    this.tunnels = const [],
    required this.buffer,
    required this.gates,
    required this.activeGateIndex,
    required this.combo,
    required this.bufferParks,
    this.trainingStepIndex = 0,
  });
}

class ClearLaneScreen extends StatefulWidget {
  final ProgressService progress;
  final AdPolicy? adPolicy;
  final bool isProgressLoaded;
  final int initialGlobalLevel;
  final bool initialDaily;
  final bool initialEndless;
  final bool initialPractice;
  final int initialPracticeStage;
  final PausedRunSnapshot? resumeSnapshot;
  final ValueChanged<PausedRunSnapshot?> onReturnHome;
  final VoidCallback onAppStateChanged;

  const ClearLaneScreen({
    super.key,
    required this.progress,
    this.adPolicy,
    required this.isProgressLoaded,
    required this.initialGlobalLevel,
    required this.initialDaily,
    this.initialEndless = false,
    required this.initialPractice,
    required this.initialPracticeStage,
    required this.resumeSnapshot,
    required this.onReturnHome,
    required this.onAppStateChanged,
  });

  @override
  State<ClearLaneScreen> createState() => _ClearLaneScreenState();
}

class _ClearLaneScreenState extends State<ClearLaneScreen>
    with WidgetsBindingObserver {
  late final AdPolicy _adPolicy = widget.adPolicy ?? AdPolicy();
  int _runGeneration = 0;
  Timer? _endDelayTimer;
  Timer? _chestPopTimer;
  Timer? _hintToastTimer;
  final List<Timer> _drainChimeTimers = [];
  bool _boosterBusy = false;

  void _cancelPendingTimers() {
    _runGeneration++;
    _endDelayTimer?.cancel();
    _endDelayTimer = null;
    _chestPopTimer?.cancel();
    _chestPopTimer = null;
    _hintToastTimer?.cancel();
    _hintToastTimer = null;
    for (final t in _drainChimeTimers) {
      t.cancel();
    }
    _drainChimeTimers.clear();
  }

  bool _isDailyMode = false;
  bool _isEndlessMode = false;
  bool _isTrainingMode = false;
  int _endlessWave = 1;
  int _endlessRunSeed = 0;
  int _endlessRunScore = 0;
  int _endlessStreak = 0;
  HintReason? _activeHintReason;
  late DifficultyAssessment _difficulty;
  StageTrainingLevel? _activeTraining;
  int _trainingStepIndex = 0;
  int _playingGlobalLevel = 1;
  int _bufferCapacity = 5;
  bool _levelEnded = false;
  bool _pauseDialogOpen = false;
  bool _didInitSession = false;
  bool _blindStartActive = false;
  bool _blindStartRevealed = false;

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
    _playingGlobalLevel = max(1, widget.initialGlobalLevel);
    _level = LevelGenerator.generateStage(_playingGlobalLevel);
    _address = StageBlueprint.forGlobalLevel(
      _playingGlobalLevel,
      arrowCount: _level.totalArrowCount,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    _par = LevelSolver.calculateParEffort(_level);
    _difficulty = DifficultyAssessor.assess(_level);
    _timeLimitSeconds = _address.recommendedTimeSeconds;
    _gates = _level.gates.map((g) => g.clone()).toList();
    _blindStartActive = LiveMoveTrackerLogic.shouldUseBlindStart(
      isDaily: false,
      isTraining: false,
      address: _address,
      bestStars: widget.progress.bestStars,
    );
    _blindStartRevealed = false;
    _game = ClearLaneGame(
      level: _level,
      theme: _theme,
      onArrowCleared: _onArrowCleared,
      onLinkedPairCleared: _onLinkedPairCleared,
      onArrowBlocked: _onArrowBlocked,
      onStoneBump: _onStoneBump,
      onIceCracked: _onIceCracked,
      onMysteryRevealed: _onMysteryRevealed,
      onKeyUnlocked: _onKeyUnlocked,
      onLockedBump: _onLockedBump,
      onPortalUsed: _onPortalUsed,
      onBombTick: _onBombTick,
      onBombExploded: _onBombExploded,
    );

    if (widget.isProgressLoaded) {
      _didInitSession = true;
      _bootstrapSession(notify: false);
    }
  }

  void _bootstrapSession({bool notify = true}) {
    final snap = widget.resumeSnapshot;
    if (snap != null) {
      _restoreFromPausedSnapshot(snap, notify: notify);
      return;
    }
    if (widget.initialEndless) {
      _startEndlessRun(notify: notify);
      return;
    }
    if (widget.initialPractice) {
      _startTrainingForStage(widget.initialPracticeStage, notify: notify);
      return;
    }
    _startLevel(
      globalLevel: widget.initialGlobalLevel,
      daily: widget.initialDaily,
      notify: notify,
    );
  }

  void _startEndlessRun({bool notify = true}) {
    _endlessRunSeed = DateTime.now().millisecondsSinceEpoch % 99991;
    _endlessWave = 1;
    _endlessRunScore = 0;
    _endlessStreak = 0;
    _startEndlessWave(_endlessWave, notify: notify);
  }

  void _startEndlessWave(int wave, {bool notify = true}) {
    _cancelPendingTimers();
    _clockTimer?.cancel();
    final nextLevel = LevelGenerator.generateEndlessWave(
      wave,
      runSeed: _endlessRunSeed,
    );
    final nextAddress = StageBlueprint.forGlobalLevel(
      1,
      arrowCount: nextLevel.totalArrowCount,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    _isDailyMode = false;
    _isEndlessMode = true;
    _isTrainingMode = false;
    _endlessWave = max(1, wave);
    _activeTraining = null;
    _trainingStepIndex = 0;
    _activeHintReason = null;
    _bufferCapacity = nextLevel.bufferCapacity;
    _level = nextLevel;
    _address = nextAddress;
    _par = LevelSolver.calculateParEffort(nextLevel);
    _difficulty = DifficultyAssessor.assess(nextLevel);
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
    _timeLimitSeconds = null;
    _levelEnded = false;
    _blindStartActive = false;
    _blindStartRevealed = false;
    _undoStack.clear();

    _game.setAccessibility(
      colorBlindSymbols: widget.progress.colorBlindSymbols,
      reduceMotion: widget.progress.reducedAnimations,
    );
    _game.loadLevel(nextLevel, newTheme: _theme);
    _syncBoardGateRim();
    _game.setInputLocked(false);
    _game.setGuidedArrow(null);
    if (notify && mounted) setState(() {});
  }

  void _restoreFromPausedSnapshot(
    PausedRunSnapshot snap, {
    bool notify = true,
  }) {
    _cancelPendingTimers();
    _clockTimer?.cancel();
    final addr = StageBlueprint.forGlobalLevel(
      snap.isDaily ? 1 : snap.globalLevel,
      arrowCount: snap.level.totalArrowCount,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    final par = LevelSolver.calculateParEffort(snap.level);

    _isDailyMode = snap.isDaily;
    _isEndlessMode = false;
    _isTrainingMode = false;
    _activeTraining = null;
    _trainingStepIndex = 0;
    _activeHintReason = null;
    _playingGlobalLevel = snap.globalLevel;
    _bufferCapacity = snap.bufferCapacity;
    _level = snap.level;
    _address = addr;
    _par = par;
    _difficulty = DifficultyAssessor.assess(snap.level);
    _gates = snap.gates.map((g) => g.clone()).toList();
    _activeGateIndex = snap.activeGateIndex;
    _buffer = List<ArrowColor>.from(snap.buffer);
    _combo = snap.combo;
    _maxCombo = snap.maxCombo;
    _bufferParks = snap.bufferParks;
    _blockedTaps = snap.blockedTaps;
    _undosUsed = snap.undosUsed;
    _maxDrainChain = snap.maxDrainChain;
    _peakBufferCount = snap.peakBufferCount;
    _elapsedSeconds = snap.elapsedSeconds;
    _timeLimitSeconds = snap.timeLimitSeconds;
    _timerStarted = false;
    _timerPaused = false;
    _levelEnded = false;
    _blindStartActive = LiveMoveTrackerLogic.shouldUseBlindStart(
      isDaily: snap.isDaily,
      isTraining: false,
      address: addr,
      bestStars: widget.progress.bestStars,
    );
    final remainingNow = snap.activeArrows.length +
        snap.activeTunnels.fold<int>(0, (s, t) => s + t.queue.length);
    _blindStartRevealed = snap.elapsedSeconds > 0 ||
        remainingNow < snap.level.totalArrowCount ||
        snap.blockedTaps > 0;
    _undoStack.clear();

    _game.setAccessibility(
      colorBlindSymbols: widget.progress.colorBlindSymbols,
      reduceMotion: widget.progress.reducedAnimations,
    );
    _game.loadLevel(snap.level, newTheme: _theme);
    _game.restoreArrows(snap.activeArrows, tunnels: snap.activeTunnels);
    _syncBoardGateRim();
    _game.setInputLocked(false);

    if (_elapsedSeconds > 0) {
      _ensureTimerStarted();
    }
    if (notify && mounted) setState(() {});
  }

  PausedRunSnapshot _buildPausedSnapshot() {
    return PausedRunSnapshot(
      globalLevel: _playingGlobalLevel,
      isDaily: _isDailyMode,
      level: _level,
      activeArrows: List<ArrowTile>.from(_game.activeArrows),
      activeTunnels: _game.activeTunnels.map((t) => t.clone()).toList(),
      buffer: List<ArrowColor>.from(_buffer),
      gates: _gates.map((g) => g.clone()).toList(),
      activeGateIndex: _activeGateIndex,
      bufferCapacity: _bufferCapacity,
      combo: _combo,
      maxCombo: _maxCombo,
      bufferParks: _bufferParks,
      blockedTaps: _blockedTaps,
      undosUsed: _undosUsed,
      maxDrainChain: _maxDrainChain,
      peakBufferCount: _peakBufferCount,
      elapsedSeconds: _elapsedSeconds,
      timeLimitSeconds: _timeLimitSeconds,
    );
  }

  @override
  void didUpdateWidget(covariant ClearLaneScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _game.setTheme(_theme);
    _game.setAccessibility(
      colorBlindSymbols: widget.progress.colorBlindSymbols,
      reduceMotion: widget.progress.reducedAnimations,
    );
    if (widget.isProgressLoaded && !_didInitSession) {
      _didInitSession = true;
      _bootstrapSession(notify: false);
    }
  }

  @override
  void dispose() {
    _cancelPendingTimers();
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _timerPaused = true;
      _chestPopTimer?.cancel();
      _chestPopTimer = null;
      for (final t in _drainChimeTimers) {
        t.cancel();
      }
      _drainChimeTimers.clear();
    } else if (state == AppLifecycleState.resumed) {
      if (!_levelEnded && !_pauseDialogOpen) _timerPaused = false;
    }
  }

  void _ensureTimerStarted() {
    if (_blindStartActive && !_blindStartRevealed && !_isTrainingMode) {
      if (mounted) {
        setState(() => _blindStartRevealed = true);
      } else {
        _blindStartRevealed = true;
      }
    }
    if (_timerStarted || _levelEnded || _isTrainingMode) return;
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
        _game.setInputLocked(true);
        _clockTimer?.cancel();
        _handleTimeout();
      }
    });
  }

  void _startTrainingForStage(int stage, {bool notify = true}) {
    _cancelPendingTimers();
    _clockTimer?.cancel();
    final training = TrainingLevels.forStage(stage);
    final addr = StageBlueprint.forGlobalLevel(
      (stage - 1) * 10 + 1,
      arrowCount: training.level.totalArrowCount,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    _isDailyMode = false;
    _isEndlessMode = false;
    _isTrainingMode = true;
    _activeTraining = training;
    _trainingStepIndex = 0;
    _activeHintReason = null;
    _playingGlobalLevel = (stage - 1) * 10 + 1;
    _bufferCapacity = training.level.bufferCapacity;
    _level = training.level;
    _address = addr;
    _par = ParEstimate(parEffort: training.level.totalArrowCount, parParks: 0);
    _difficulty = DifficultyAssessor.assess(training.level);
    _gates = training.level.gates.map((g) => g.clone()).toList();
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
    _timeLimitSeconds = null;
    _levelEnded = false;
    _blindStartActive = false;
    _blindStartRevealed = false;
    _undoStack.clear();

    _game.setAccessibility(
      colorBlindSymbols: widget.progress.colorBlindSymbols,
      reduceMotion: widget.progress.reducedAnimations,
    );
    _game.loadLevel(training.level, newTheme: _theme);
    _syncBoardGateRim();
    _game.setInputLocked(false);
    _game.setGuidedArrow(
      training.guidedSteps.isNotEmpty ? training.guidedSteps.first.arrowId : null,
    );
    if (notify && mounted) setState(() {});
  }

  void _skipOrFinishTraining() {
    final stage = _activeTraining?.stage ?? _address.stage;
    widget.progress.markTrainingDoneForStage(stage);
    _startLevel(
      globalLevel: _playingGlobalLevel,
      daily: false,
      allowAutoTraining: false,
    );
  }

  void _startLevel({
    required int globalLevel,
    required bool daily,
    bool allowAutoTraining = true,
    bool notify = true,
  }) {
    if (!daily && allowAutoTraining) {
      final levelInStage = (max(1, globalLevel) - 1) % 10 + 1;
      final stage = (max(1, globalLevel) - 1) ~/ 10 + 1;
      if (levelInStage == 1 && !widget.progress.hasSeenTrainingForStage(stage)) {
        _startTrainingForStage(stage, notify: notify);
        return;
      }
    }
    _cancelPendingTimers();
    _clockTimer?.cancel();
    final nextLevel = daily
        ? LevelGenerator.generateDaily(DateTime.now().toUtc())
        : LevelGenerator.generateStage(globalLevel);
    final nextAddress = StageBlueprint.forGlobalLevel(
      daily ? 1 : globalLevel,
      arrowCount: nextLevel.totalArrowCount,
      lifetimeStars: widget.progress.lifetimeStars,
    );
    if (!daily) {
      widget.progress.syncRetryPoolForStage(nextAddress.stage);
    }
    final nextPar = LevelSolver.calculateParEffort(nextLevel);

    _isDailyMode = daily;
    _isEndlessMode = false;
    _isTrainingMode = false;
    _activeTraining = null;
    _trainingStepIndex = 0;
    _activeHintReason = null;
    _playingGlobalLevel = daily ? _playingGlobalLevel : globalLevel;
    _bufferCapacity = nextLevel.bufferCapacity;
    _level = nextLevel;
    _address = nextAddress;
    _par = nextPar;
    _difficulty = DifficultyAssessor.assess(nextLevel);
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
    _blindStartActive = LiveMoveTrackerLogic.shouldUseBlindStart(
      isDaily: daily,
      isTraining: false,
      address: nextAddress,
      bestStars: widget.progress.bestStars,
    );
    _blindStartRevealed = false;
    _undoStack.clear();

    _game.setAccessibility(
      colorBlindSymbols: widget.progress.colorBlindSymbols,
      reduceMotion: widget.progress.reducedAnimations,
    );
    _game.loadLevel(nextLevel, newTheme: _theme);
    _syncBoardGateRim();
    _game.setInputLocked(false);
    if (notify && mounted) setState(() {});
  }

  /// Handles Android back-swipe or top-left Home tap without EVER leaving a blank screen!
  void _handleBackOrHome() {
    if (_pauseDialogOpen) return;
    if (_isTrainingMode) {
      _clockTimer?.cancel();
      widget.onReturnHome(null);
      return;
    }
    if (_levelEnded) {
      _clockTimer?.cancel();
      widget.onReturnHome(null);
      return;
    }
    _showPauseDialog();
  }

  Future<void> _showPauseDialog() async {
    if (_pauseDialogOpen) return;
    final l10n = AppStrings.of(context);
    final canSkipToNext = !_isDailyMode &&
        _playingGlobalLevel < widget.progress.currentGlobalLevel;
    _pauseDialogOpen = true;
    _timerPaused = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          scrollable: true,
          backgroundColor: _theme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ClearLaneTheme.dialogRadius),
            side: BorderSide(color: _theme.surfaceBorder, width: 1.4),
          ),
          title: Row(
            children: [
              Icon(Icons.pause_circle_rounded, color: _theme.accent, size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.t('paused'),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: _theme.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Quick Audio & Haptics Controls inside Pause
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: _theme.boardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _theme.surfaceBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _QuickToggleIcon(
                      icon: widget.progress.musicEnabled
                          ? Icons.music_note_rounded
                          : Icons.music_off_rounded,
                      active: widget.progress.musicEnabled,
                      theme: _theme,
                      tooltip: 'Music',
                      onTap: () {
                        final next = !widget.progress.musicEnabled;
                        widget.progress.musicEnabled = next;
                        SoundService.instance.syncPreferences(
                          sfx: widget.progress.sfxEnabled,
                          haptics: widget.progress.hapticsEnabled,
                          music: next,
                          newSfxVolume: widget.progress.sfxVolume,
                          newMusicVolume: widget.progress.musicVolume,
                        );
                        widget.progress.save();
                        SoundService.instance.playUiClick();
                        setDialogState(() {});
                        if (mounted) setState(() {});
                      },
                    ),
                    _QuickToggleIcon(
                      icon: widget.progress.sfxEnabled
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      active: widget.progress.sfxEnabled,
                      theme: _theme,
                      tooltip: l10n.t('soundEffects'),
                      onTap: () {
                        final next = !widget.progress.sfxEnabled;
                        widget.progress.sfxEnabled = next;
                        SoundService.instance.syncPreferences(
                          sfx: next,
                          haptics: widget.progress.hapticsEnabled,
                          music: widget.progress.musicEnabled,
                          newSfxVolume: widget.progress.sfxVolume,
                          newMusicVolume: widget.progress.musicVolume,
                        );
                        widget.progress.save();
                        if (next) SoundService.instance.playUiClick();
                        setDialogState(() {});
                        if (mounted) setState(() {});
                      },
                    ),
                    _QuickToggleIcon(
                      icon: widget.progress.hapticsEnabled
                          ? Icons.vibration_rounded
                          : Icons.smartphone_rounded,
                      active: widget.progress.hapticsEnabled,
                      theme: _theme,
                      tooltip: l10n.t('haptics'),
                      onTap: () {
                        final next = !widget.progress.hapticsEnabled;
                        widget.progress.hapticsEnabled = next;
                        SoundService.instance.syncPreferences(
                          sfx: widget.progress.sfxEnabled,
                          haptics: next,
                          music: widget.progress.musicEnabled,
                          newSfxVolume: widget.progress.sfxVolume,
                          newMusicVolume: widget.progress.musicVolume,
                        );
                        widget.progress.save();
                        SoundService.instance.playUiClick();
                        setDialogState(() {});
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('pause_resume_btn'),
                onPressed: () => Navigator.of(dialogCtx).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: _theme.accent,
                  foregroundColor: _theme.onAccent,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l10n.t('resume'),
                    maxLines: 1,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () async {
                  Navigator.of(dialogCtx).pop();
                  await _attemptRetry();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _isDailyMode
                        ? l10n.t('retry')
                        : l10n.t('retryLeft', {
                            'left': widget.progress.retryPoolRemaining,
                          }),
                    maxLines: 1,
                  ),
                ),
              ),
              if (canSkipToNext) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () {
                    Navigator.of(dialogCtx).pop();
                    _startLevel(
                      globalLevel: _playingGlobalLevel + 1,
                      daily: false,
                    );
                  },
                  icon: const Icon(Icons.skip_next_rounded, size: 19),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l10n.t('nextLevel'), maxLines: 1),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('pause_home_btn'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  _clockTimer?.cancel();
                  final remainingTotal = _game.activeArrows.length +
                      _game.activeTunnels.fold<int>(0, (sum, t) => sum + t.queue.length);
                  final hasProgress = remainingTotal < _level.totalArrowCount ||
                      _elapsedSeconds > 0;
                  widget.onReturnHome(
                    (_isEndlessMode || !hasProgress) ? null : _buildPausedSnapshot(),
                  );
                },
                icon: const Icon(Icons.home_rounded, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(l10n.t('home'), maxLines: 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    _pauseDialogOpen = false;
    if (mounted && !_levelEnded) {
      _timerPaused = false;
    }
  }

  List<int> get _openGateIndices =>
      LevelSolver.activeGateIndicesFor(
        _gates,
        [for (final g in _gates) g.filledCount],
        _level.dualGateMode,
      );

  void _syncBoardGateRim() {
    final open = _openGateIndices;
    _game.setActiveGateColors([
      for (final gi in open) _gates[gi].arrowColor.color,
    ]);
  }

  double _panForCol(int? col) =>
      SoundService.panForColumn(col ?? (_level.cols ~/ 2), _level.cols);

  void _onKeyUnlocked(int unlockedCount) {
    if (_levelEnded) return;
    SoundService.instance.playKeyUnlock(pan: _panForCol(_game.lastTappedCol));
    _game.triggerBoardPulse(strength: 0.024);
  }

  void _onLockedBump(ArrowTile lockedArrow) {
    if (_levelEnded) return;
    SoundService.instance.playStoneBump(pan: _panForCol(lockedArrow.col));
  }

  void _onPortalUsed(PortalPair portal) {
    if (_levelEnded) return;
    SoundService.instance.playPortalWarp(pan: _panForCol(portal.colB));
  }

  void _onBombTick(int minRemaining) {
    if (_levelEnded) return;
    if (minRemaining <= 2) {
      SoundService.instance.playBombTick(pan: _panForCol(_game.lastTappedCol));
    }
  }

  void _onBombExploded(ArrowTile bombArrow) {
    if (_levelEnded) return;
    _levelEnded = true;
    _game.setInputLocked(true);
    _timerPaused = true;
    _clockTimer?.cancel();
    SoundService.instance.playBombExplode(pan: _panForCol(bombArrow.col));
    final gen = _runGeneration;
    _endDelayTimer?.cancel();
    _endDelayTimer = Timer(const Duration(milliseconds: 360), () {
      if (!mounted || gen != _runGeneration || !_levelEnded) return;
      final l10n = AppStrings.of(context);
      final t = _theme;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          backgroundColor: t.cardBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF4F64)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('bombExplodedTitle'),
                  style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          content: Text(
            l10n.t('bombExplodedDesc'),
            style: TextStyle(color: t.textMuted, fontSize: 13.5),
          ),
          actions: [
            if (_undoStack.isNotEmpty)
              TextButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final allowed = await _authorizeBooster(
                    coinCost: EconomyConfig.undoCost,
                    hasFreeToken: widget.progress.freeUndos > 0,
                    consumeFreeToken: () {
                      widget.progress.freeUndos--;
                    },
                  );
                  if (!mounted || !allowed || _undoStack.isEmpty) {
                    if (mounted && !allowed) {
                      if (_isTrainingMode) {
                        _startTrainingForStage(_activeTraining?.stage ?? _address.stage);
                      } else {
                        _handleSoftFail();
                      }
                    }
                    return;
                  }
                  final snap = _undoStack.removeLast();
                  setState(() {
                    _levelEnded = false;
                    _timerPaused = false;
                    _undosUsed++;
                    _buffer = snap.buffer;
                    _gates = snap.gates;
                    _activeGateIndex = snap.activeGateIndex;
                    _combo = snap.combo;
                    _bufferParks = snap.bufferParks;
                    _trainingStepIndex = snap.trainingStepIndex;
                  });
                  _game.restoreArrows(snap.arrows, tunnels: snap.tunnels);
                  _syncBoardGateRim();
                  _game.setInputLocked(false);
                },
                child: Text(l10n.t('undo'), style: TextStyle(color: t.accent, fontWeight: FontWeight.w800)),
              ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                if (_isTrainingMode) {
                  _startTrainingForStage(_activeTraining?.stage ?? _address.stage);
                } else {
                  _handleSoftFail();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF4F64),
                foregroundColor: Colors.white,
              ),
              child: Text(l10n.t('retry'), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      );
    });
  }

  void _onArrowBlocked() {
    if (_levelEnded) return;
    _ensureTimerStarted();
    setState(() => _blockedTaps++);
    final pan = _panForCol(_game.lastTappedCol);
    if (_game.lastBlockedByStone) {
      SoundService.instance.playStoneBump(pan: pan);
    } else {
      SoundService.instance.playBlockedBonk(pan: pan);
    }
  }

  void _onStoneBump() {
    if (_levelEnded) return;
    SoundService.instance.playStoneBump(pan: _panForCol(_game.lastTappedCol));
  }

  void _onIceCracked(ArrowTile beforeCrackArrow) {
    if (_levelEnded) return;
    _ensureTimerStarted();
    final prevArrows = [
      for (final a in _game.activeArrows)
        a.id == beforeCrackArrow.id ? beforeCrackArrow : a,
    ];
    _undoStack.add(
      _MoveSnapshot(
        arrows: prevArrows,
        tunnels: _game.activeTunnels.map((t) => t.clone()).toList(),
        buffer: List<ArrowColor>.from(_buffer),
        gates: _gates.map((g) => g.clone()).toList(),
        activeGateIndex: _activeGateIndex,
        combo: _combo,
        bufferParks: _bufferParks,
        trainingStepIndex: _trainingStepIndex,
      ),
    );
    final pan = _panForCol(beforeCrackArrow.col);
    if (beforeCrackArrow.iceHitsRemaining >= 2) {
      SoundService.instance.playGlacierCrack(pan: pan);
    } else {
      SoundService.instance.playIceCrack(pan: pan);
    }
    if (mounted) setState(() {});
  }

  void _onMysteryRevealed(ArrowTile revealedArrow) {
    if (_levelEnded) return;
    SoundService.instance.playMysteryReveal(pan: _panForCol(revealedArrow.col));
  }

  void _onLiveMoveStripOpenTap() {
    if (_levelEnded) return;
    SoundService.instance.playUiClick();
    _timerPaused = true;
    showDialog<void>(
      context: context,
      builder: (_) => MoveLegendDialog(theme: _theme),
    ).whenComplete(() {
      if (mounted && !_levelEnded && !_pauseDialogOpen) {
        _timerPaused = false;
      }
    });
  }

  void _onBlindStartSealedTap() {
    if (_levelEnded) return;
    SoundService.instance.playUiClick();
    if (widget.progress.isVip) {
      // Opt-in VIP Pre-Scan: reveals GOAL | YOU | ±Δ WITHOUT starting _timerStarted!
      setState(() => _blindStartRevealed = true);
      return;
    }
    _timerPaused = true;
    showDialog<void>(
      context: context,
      builder: (_) => BlindStartInfoDialog(theme: _theme),
    ).whenComplete(() {
      if (mounted && !_levelEnded && !_pauseDialogOpen) {
        _timerPaused = false;
      }
    });
  }

  void _onArrowCleared(ArrowTile arrow) => _processClearedBatch([arrow]);

  void _onLinkedPairCleared(ArrowTile arrowA, ArrowTile arrowB) {
    final ordered = [arrowA, arrowB]..sort((a, b) => a.id.compareTo(b.id));
    _processClearedBatch(ordered);
  }

  void _processClearedBatch(List<ArrowTile> batch) {
    if (_levelEnded || batch.isEmpty) return;
    _ensureTimerStarted();

    // Capture full pre-move state (linked arrows + pre-rotation turntables + tunnel queues) in ONE snapshot!
    final prevArrows = [...batch, ..._game.activeArrows];
    final prevTunnels = _game.activeTunnels.map((t) => t.clone()).toList();
    _undoStack.add(
      _MoveSnapshot(
        arrows: prevArrows,
        tunnels: prevTunnels,
        buffer: List<ArrowColor>.from(_buffer),
        gates: _gates.map((g) => g.clone()).toList(),
        activeGateIndex: _activeGateIndex,
        combo: _combo,
        bufferParks: _bufferParks,
        trainingStepIndex: _trainingStepIndex,
      ),
    );

    final matchedDirect = List<bool>.filled(batch.length, false);
    final parkedSlots = List<int>.filled(batch.length, 0);
    var anyDirectMatch = false;
    var anySecondaryGate = false;
    var completedGatesDelta = 0;
    var drainedColors = <ArrowColor>[];
    final prevCompletedCount = _gates.where((g) => g.isComplete).length;

    setState(() {
      for (var i = 0; i < batch.length; i++) {
        final arrow = batch[i];
        final open = _openGateIndices;
        int? matchedIdx;
        for (final gi in open) {
          if (_gates[gi].arrowColor == arrow.arrowColor) {
            matchedIdx = gi;
            break;
          }
        }
        if (matchedIdx != null) {
          matchedDirect[i] = true;
          anyDirectMatch = true;
          if (open.length > 1 && matchedIdx != open.first) {
            anySecondaryGate = true;
          }
          _gates[matchedIdx].filledCount++;
          _combo++;
          _advanceCompletedGates();
        } else {
          parkedSlots[i] = _buffer.length;
          _buffer.add(arrow.arrowColor);
          _bufferParks++;
          _combo = 0;
        }
      }
      _peakBufferCount = max(_peakBufferCount, _buffer.length);
      drainedColors = _drainMatchingBufferColors();
      completedGatesDelta =
          _gates.where((g) => g.isComplete).length - prevCompletedCount;
      _maxDrainChain = max(_maxDrainChain, drainedColors.length);
      _maxCombo = max(_maxCombo, _combo);
    });
    _syncBoardGateRim();

    // Stage 12+: deterministically spin all remaining Turntable arrows 90° CW per completed gate!
    if (completedGatesDelta > 0) {
      final spunCount = _game.rotateTurntables(completedGatesDelta);
      if (spunCount > 0) {
        SoundService.instance.playTurntableSpin();
      }
    }

    // Stage 13+: dispense next queued arrow from any Dispenser Tunnel whose exit mouth just emptied!
    final dispensed = _game.dispenseReadyTunnels();
    if (dispensed.isNotEmpty) {
      SoundService.instance.playTunnelDispense(
        pan: _panForCol(dispensed.first.col),
      );
    }

    // Studio SFX + spatial stereo panning + synchronized haptics!
    if (batch.length == 2) {
      final panA = _panForCol(batch[0].col);
      final panB = _panForCol(batch[1].col);
      SoundService.instance.playLinkedLaunch(panA: panA, panB: panB);
      if (anySecondaryGate) {
        SoundService.instance.playDualGate(pan: panB);
      } else if (anyDirectMatch) {
        SoundService.instance.playComboChime(_combo, pan: (panA + panB) / 2);
      }
      if (completedGatesDelta > 0) {
        SoundService.instance.playGateComplete(pan: (panA + panB) / 2);
        _game.triggerBoardPulse(strength: 0.028);
      }
    } else {
      final arrow = batch.first;
      final pan = _panForCol(arrow.col);
      if (matchedDirect.first) {
        if (anySecondaryGate) {
          SoundService.instance.playDualGate(pan: pan);
        } else {
          SoundService.instance.playComboChime(_combo, pan: pan);
        }
        if (completedGatesDelta > 0) {
          SoundService.instance.playGateComplete(pan: pan);
          _game.triggerBoardPulse(strength: 0.024);
        }
      } else {
        SoundService.instance.playTapLaunch(pan: pan);
        SoundService.instance.playDockPark(pan: pan);
      }
    }

    for (var i = 0; i < batch.length; i++) {
      _game.triggerFlightComet(
        batch[i],
        toGate: matchedDirect[i],
        dockSlotIndex: parkedSlots[i],
        dockCapacity: _bufferCapacity,
      );
    }
    if (drainedColors.isNotEmpty) {
      _game.triggerDockAutoDrain(drainedColors);
      final gen = _runGeneration;
      for (var i = 0; i < drainedColors.length; i++) {
        final stepCombo = max(1, _combo - drainedColors.length + i + 1);
        final timer = Timer(Duration(milliseconds: 110 * (i + 1)), () {
          if (mounted && !_levelEnded && gen == _runGeneration) {
            SoundService.instance.playComboChime(stepCombo);
          }
        });
        _drainChimeTimers.add(timer);
      }
    }

    if (_combo >= 2) {
      final l10n = AppStrings.of(context);
      final comboText = switch (_combo) {
        2 => l10n.t('comboNice'),
        3 => l10n.t('comboFlow'),
        4 => l10n.t('comboSuper'),
        5 => l10n.t('comboBlaze'),
        _ => l10n.t('comboFire', {'combo': _combo}),
      };
      _game.triggerComboPopup(_combo, batch.last, customLabel: comboText);
    }

    if (_isTrainingMode && _activeTraining != null) {
      final steps = _activeTraining!.guidedSteps;
      if (_trainingStepIndex < steps.length &&
          batch.any((a) => a.id == steps[_trainingStepIndex].arrowId)) {
        setState(() => _trainingStepIndex++);
        _game.setGuidedArrow(
          _trainingStepIndex < steps.length
              ? steps[_trainingStepIndex].arrowId
              : null,
        );
      }
    }

    final allTunnelsEmpty = _game.activeTunnels.every((t) => t.isEmpty);
    if (_game.activeArrows.isEmpty && allTunnelsEmpty && _buffer.isEmpty) {
      _levelEnded = true;
      _game.setInputLocked(true);
      _clockTimer?.cancel();
      SoundService.instance.playWinFanfare();
      _game.triggerWinCelebration(
        clearText: AppStrings.of(context).t('boardClearPopup'),
      );
      _endDelayTimer?.cancel();
      final gen = _runGeneration;
      _endDelayTimer = Timer(const Duration(milliseconds: 480), () {
        if (!mounted || gen != _runGeneration || !_levelEnded) return;
        if (_isTrainingMode) {
          _handleTrainingComplete();
        } else {
          _handleWin();
        }
      });
    } else if (_buffer.length >= _bufferCapacity) {
      _levelEnded = true;
      _game.setInputLocked(true);
      _timerPaused = true;
      _endDelayTimer?.cancel();
      final gen = _runGeneration;
      _endDelayTimer = Timer(const Duration(milliseconds: 340), () {
        if (!mounted || gen != _runGeneration || !_levelEnded) return;
        if (_isTrainingMode) {
          _startTrainingForStage(_activeTraining?.stage ?? _address.stage);
        } else {
          SoundService.instance.playSoftFail();
          _handleSoftFail();
        }
      });
    }
  }

  void _advanceCompletedGates() {
    while (_activeGateIndex < _gates.length &&
        _gates[_activeGateIndex].isComplete) {
      _activeGateIndex++;
    }
  }

  List<ArrowColor> _drainMatchingBufferColors() {
    final drained = <ArrowColor>[];
    var progressed = true;
    while (progressed) {
      progressed = false;
      final open = _openGateIndices;
      for (final gi in open) {
        final targetColor = _gates[gi].arrowColor;
        final idx = _buffer.indexOf(targetColor);
        if (idx != -1) {
          _buffer.removeAt(idx);
          _gates[gi].filledCount++;
          _combo++;
          drained.add(targetColor);
          _advanceCompletedGates();
          progressed = true;
          break;
        }
      }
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
      await widget.progress.save();
      return true;
    }
    final l10n = AppStrings.of(context);
    _timerPaused = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        scrollable: true,
        backgroundColor: _theme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _theme.surfaceBorder),
        ),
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
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: widget.progress.coins >= coinCost
                  ? () => Navigator.of(dialogCtx).pop('coins')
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
            if (widget.progress.skipAdTicketsLeft > 0) ...[
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.of(dialogCtx).pop('skip_ticket'),
                icon: const Icon(Icons.confirmation_number_rounded, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l10n.t('skipAdTicket', {
                      'left': widget.progress.skipAdTicketsLeft,
                    }),
                    maxLines: 1,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => Navigator.of(dialogCtx).pop('ad'),
              icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${l10n.t('watchAdFree')} · ${l10n.t('previewTag')}',
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(l10n.t('close')),
          ),
        ],
      ),
    );
    if (!mounted) return false;
    if (!_levelEnded) _timerPaused = false;
    if (choice == 'coins') {
      final ok = widget.progress.spendCoins(coinCost);
      await widget.progress.save();
      if (mounted) setState(() {});
      return ok;
    }
    if (choice == 'skip_ticket') {
      final ok = widget.progress.consumeSkipAdTicket();
      await widget.progress.save();
      if (mounted) setState(() {});
      return ok;
    }
    return choice == 'ad';
  }

  Future<void> _handleUndo() async {
    if (_boosterBusy || _levelEnded || _undoStack.isEmpty) return;
    _boosterBusy = true;
    try {
      final allowed = await _authorizeBooster(
        coinCost: EconomyConfig.undoCost,
        hasFreeToken: widget.progress.freeUndos > 0,
        consumeFreeToken: () {
          widget.progress.freeUndos--;
        },
      );
      if (!mounted || !allowed || _levelEnded || _undoStack.isEmpty) return;

      _cancelPendingTimers();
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
        _trainingStepIndex = snap.trainingStepIndex;
      });
      _game.restoreArrows(snap.arrows, tunnels: snap.tunnels);
      _syncBoardGateRim();
      if (_isTrainingMode && _activeTraining != null) {
        final steps = _activeTraining!.guidedSteps;
        _game.setGuidedArrow(
          _trainingStepIndex < steps.length
              ? steps[_trainingStepIndex].arrowId
              : null,
        );
      }
      _game.setInputLocked(false);
    } finally {
      _boosterBusy = false;
    }
  }

  Future<void> _handleHint() async {
    if (_boosterBusy || _levelEnded) return;
    _boosterBusy = true;
    try {
      final hint = LevelSolver.findSafeHint(
        remaining: _game.activeArrows,
        buffer: _buffer,
        gates: _gates,
        activeGateIndex: _activeGateIndex,
        rows: _level.rows,
        cols: _level.cols,
        bufferCapacity: _bufferCapacity,
        stones: _level.stones,
        portals: _level.portals,
        dualGateMode: _level.dualGateMode,
        tunnels: _game.activeTunnels,
      );
      if (hint == null) return;

      final allowed = await _authorizeBooster(
        coinCost: EconomyConfig.hintCost,
        hasFreeToken: widget.progress.freeHints > 0,
        consumeFreeToken: () {
          widget.progress.freeHints--;
        },
      );
      if (!mounted || !allowed || _levelEnded) return;

      if (widget.progress.hapticsEnabled) HapticFeedback.selectionClick();
      _game.setHint(hint.arrowId);
      _hintToastTimer?.cancel();
      _activeHintReason = hint.reason;
      final gen = _runGeneration;
      _hintToastTimer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted && gen == _runGeneration) {
          setState(() => _activeHintReason = null);
        }
      });
      setState(() {});
    } finally {
      _boosterBusy = false;
    }
  }

  Future<bool> _handleAddSlot({bool allowWhenJammed = false}) async {
    if (_boosterBusy || _bufferCapacity >= 6) return false;
    if (_levelEnded && !allowWhenJammed) return false;
    _boosterBusy = true;
    try {
      final allowed = await _authorizeBooster(
        coinCost: EconomyConfig.extraSlotCost,
        hasFreeToken: false,
        consumeFreeToken: () {},
      );
      if (!mounted || !allowed || _bufferCapacity >= 6) return false;

      _cancelPendingTimers();
      if (widget.progress.hapticsEnabled) HapticFeedback.mediumImpact();
      setState(() {
        _levelEnded = false;
        _timerPaused = false;
        _bufferCapacity++;
      });
      _game.setInputLocked(false);
      return true;
    } finally {
      _boosterBusy = false;
    }
  }

  void _handleTrainingComplete() {
    final l10n = AppStrings.of(context);
    final stage = _activeTraining?.stage ?? _address.stage;
    widget.progress.markTrainingDoneForStage(stage);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: AlertDialog(
          scrollable: true,
          backgroundColor: _theme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: _theme.surfaceBorder),
          ),
          title: Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: _theme.successColor,
                size: 28,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.t('practiceDone'),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: _theme.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            l10n.t('goalRule'),
            style: TextStyle(color: _theme.textMuted, fontSize: 14.5),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                widget.onReturnHome(null);
              },
              child: Text(l10n.t('home')),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                _skipOrFinishTraining();
              },
              style: FilledButton.styleFrom(
                backgroundColor: _theme.accent,
                foregroundColor: _theme.onAccent,
                minimumSize: const Size(0, 48),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.t('startStage', {'stage': stage}),
                      maxLines: 1,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _attemptRetry({bool fromWinModal = false}) async {
    if (_isTrainingMode) {
      _startTrainingForStage(_activeTraining?.stage ?? _address.stage);
      return true;
    }
    if (_isEndlessMode) {
      _startEndlessWave(_endlessWave);
      return true;
    }
    if (_isDailyMode) {
      _startLevel(globalLevel: _playingGlobalLevel, daily: true);
      return true;
    }

    if (widget.progress.hasUnlimitedReplayFor(_playingGlobalLevel)) {
      _startLevel(globalLevel: _playingGlobalLevel, daily: false);
      return true;
    }
    final stage = widget.progress.currentStage;
    if (widget.progress.consumeFreeRetryForStage(stage)) {
      _startLevel(globalLevel: _playingGlobalLevel, daily: false);
      return true;
    }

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
      return true;
    }
    if (!fromWinModal && !_levelEnded) {
      _timerPaused = false;
    }
    if (mounted) setState(() {});
    return false;
  }

  void _handleWin() {
    if (widget.progress.hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }

    final remainingSec = _timeLimitSeconds != null
        ? max(0, _timeLimitSeconds! - _elapsedSeconds)
        : null;

    final telemetry = RunTelemetry(
      arrowCount: _level.totalArrowCount,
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
      arrowCount: _level.totalArrowCount,
      parEffort: _par.parEffort,
      playerEffort: telemetry.playerEffort,
      elapsedSeconds: telemetry.elapsedSeconds,
      maxCombo: _maxCombo,
      stars: stars,
    );

    if (_isEndlessMode) {
      final waveCleared = _endlessWave;
      _endlessStreak++;
      _endlessRunScore += score;
      final coinsEarned = widget.progress.recordEndlessWaveClear(
        wave: waveCleared,
        runScore: _endlessRunScore,
        streak: _endlessStreak,
      );
      setState(() {});
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            Navigator.of(dialogCtx).pop();
            widget.onReturnHome(null);
          },
          child: EndlessWaveModal(
            theme: _theme,
            wave: waveCleared,
            streak: _endlessStreak,
            waveScore: score,
            runScore: _endlessRunScore,
            bestWave: widget.progress.endlessBestWave,
            coinsEarned: coinsEarned,
            isGameOver: false,
            difficulty: _difficulty,
            onHome: () {
              Navigator.of(dialogCtx).pop();
              widget.onReturnHome(null);
            },
            onNewRun: () {
              Navigator.of(dialogCtx).pop();
              _startEndlessRun();
            },
            onNextWave: () {
              Navigator.of(dialogCtx).pop();
              _startEndlessWave(waveCleared + 1);
            },
          ),
        ),
      );
      return;
    }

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
    if (settlement.stageChestCoinsEarned > 0) {
      _chestPopTimer?.cancel();
      final gen = _runGeneration;
      _chestPopTimer = Timer(const Duration(milliseconds: 220), () {
        if (mounted && gen == _runGeneration) {
          SoundService.instance.playChestPop();
        }
      });
    }
    setState(() {});

    final shouldShowInterstitial = _adPolicy.canShowInterstitialBetweenLevels(
      completedLevel: _address.globalLevel,
      isAdFreeOrVip: widget.progress.isAdFreeOrVip,
      now: DateTime.now(),
    );

    final l10n = AppStrings.of(context);
    final starGlyphs = List.generate(5, (i) => i < stars ? '★' : '☆').join();
    final shareText = _isDailyMode
        ? 'ClearLane ${l10n.t('dailyTitle', {'date': _level.dailyLabel ?? ''})}\n'
            '${_gates.map((g) => g.arrowColor.emoji).join()}\n'
            '$starGlyphs${isGenius ? ' 👑' : ''} · ${l10n.t('you')} ${telemetry.playerEffort} / ${l10n.t('par')} ${_par.parEffort} · ${_formatClock(telemetry.elapsedSeconds)}\n'
            '${l10n.t('dailySharePlay', {'url': ShareCardService.playStoreUrl})}'
        : null;

    final benchmarks = StageBlueprint.targetBenchmarks(
      arrowCount: _level.totalArrowCount,
      parEffort: _par.parEffort,
      role: _isDailyMode ? LevelRole.hard : _address.role,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          // Back swipe on Win Modal cleanly returns to Home Hub instead of blank screen!
          Navigator.of(dialogCtx).pop();
          widget.onReturnHome(null);
        },
        child: WinAchievementModal(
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
          skipAdTicketsLeft: widget.progress.skipAdTicketsLeft,
          dailyShareText: shareText,
          reducedAnimations: widget.progress.reducedAnimations,
          onDoubleBaseAd: () {
            if (widget.progress.skipAdTicketsLeft > 0) {
              widget.progress.consumeSkipAdTicket();
            }
            widget.progress.addCoins(settlement.baseCoinsEarned);
            setState(() {});
          },
          onHome: () {
            Navigator.of(dialogCtx).pop();
            widget.onReturnHome(null);
          },
          onRetry: () async {
            final restarted = await _attemptRetry(fromWinModal: true);
            if (restarted && dialogCtx.mounted) {
              Navigator.of(dialogCtx).pop();
            }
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
      ),
    );
  }

  void _handleSoftFail() {
    if (_isEndlessMode) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            Navigator.of(dialogCtx).pop();
            widget.onReturnHome(null);
          },
          child: EndlessWaveModal(
            theme: _theme,
            wave: _endlessWave,
            streak: _endlessStreak,
            waveScore: 0,
            runScore: _endlessRunScore,
            bestWave: widget.progress.endlessBestWave,
            coinsEarned: 0,
            isGameOver: true,
            difficulty: _difficulty,
            onHome: () {
              Navigator.of(dialogCtx).pop();
              widget.onReturnHome(null);
            },
            onNewRun: () {
              Navigator.of(dialogCtx).pop();
              _startEndlessRun();
            },
          ),
        ),
      );
      return;
    }
    final l10n = AppStrings.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          Navigator.of(dialogCtx).pop();
          widget.onReturnHome(null);
        },
        child: AlertDialog(
          scrollable: true,
          backgroundColor: _theme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: _theme.surfaceBorder),
          ),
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
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                widget.onReturnHome(null);
              },
              child: Text(l10n.t('home')),
            ),
            if (_bufferCapacity < 6)
              FilledButton.tonal(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () async {
                  final revived = await _handleAddSlot(allowWhenJammed: true);
                  if (revived && dialogCtx.mounted) {
                    Navigator.of(dialogCtx).pop();
                  }
                },
                child: Text(l10n.t('addSlot')),
              ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () async {
                final restarted = await _attemptRetry();
                if (restarted && dialogCtx.mounted) {
                  Navigator.of(dialogCtx).pop();
                }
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
      ),
    );
  }

  void _handleTimeout() {
    final l10n = AppStrings.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          Navigator.of(dialogCtx).pop();
          widget.onReturnHome(null);
        },
        child: AlertDialog(
          scrollable: true,
          backgroundColor: _theme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: _theme.surfaceBorder),
          ),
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
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                widget.onReturnHome(null);
              },
              child: Text(l10n.t('home')),
            ),
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () async {
                final ok = await _authorizeBooster(
                  coinCost: EconomyConfig.timeoutContinueCoinCost,
                  hasFreeToken: false,
                  consumeFreeToken: () {},
                );
                if (ok && mounted) {
                  if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                  setState(() {
                    _timeLimitSeconds =
                        (_timeLimitSeconds ?? _elapsedSeconds) +
                            EconomyConfig.timeoutExtraSeconds;
                    _levelEnded = false;
                    _timerStarted = false;
                  });
                  _game.setInputLocked(false);
                  _ensureTimerStarted();
                }
              },
              child: Text(l10n.t('addTime')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () async {
                final restarted = await _attemptRetry();
                if (restarted && dialogCtx.mounted) {
                  Navigator.of(dialogCtx).pop();
                }
              },
              child: Text(l10n.t('retry')),
            ),
          ],
        ),
      ),
    );
  }

  void _openThemeShop() {
    _timerPaused = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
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
      if (!_levelEnded && !_pauseDialogOpen) _timerPaused = false;
    });
  }

  void _openProfileVaults() {
    _timerPaused = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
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
      if (!_levelEnded && !_pauseDialogOpen) _timerPaused = false;
    });
  }

  String _trainingTipText(AppStrings l10n) {
    final tr = _activeTraining;
    if (tr == null) return '';
    if (_trainingStepIndex < tr.guidedSteps.length) {
      return l10n.t(tr.guidedSteps[_trainingStepIndex].tipKey);
    }
    return l10n.t('trainFreeFinish');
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
    final upcomingGates = _gates.where((g) => !g.isComplete).take(3).toList();

    final isCountdown = _timeLimitSeconds != null;
    final displaySeconds = isCountdown
        ? max(0, _timeLimitSeconds! - _elapsedSeconds)
        : _elapsedSeconds;
    final sprintRatio = (isCountdown && _timeLimitSeconds! > 0)
        ? displaySeconds / _timeLimitSeconds!
        : 1.0;
    final sprintLowClock =
        !_isDailyMode && _address.role == LevelRole.sprint && isCountdown && sprintRatio < 0.20;
    final urgentClock = isCountdown && (displaySeconds <= 15 || sprintLowClock);
    final clockWarnColor = (isCountdown && (displaySeconds <= 15 || sprintRatio < 0.10))
        ? const Color(0xFFFF595E)
        : const Color(0xFFFFB347);
    final liveMetrics = LiveMoveTrackerLogic.computeMetrics(
      totalArrows: _level.totalArrowCount,
      activeArrows: _game.activeArrows.length +
          _game.activeTunnels.fold<int>(0, (sum, t) => sum + t.queue.length),
      bufferParks: _bufferParks,
      blockedTaps: _blockedTaps,
      undosUsed: _undosUsed,
      goal: _par.parEffort,
    );

    final roleTag = switch (_address.role) {
      LevelRole.boss => (l10n.t('bossTag'), const Color(0xFFFF595E)),
      LevelRole.hard => (l10n.t('hardTag'), const Color(0xFFFF595E)),
      LevelRole.sprint => (l10n.t('sprintTag'), const Color(0xFFFFCA3A)),
      LevelRole.relief => (l10n.t('reliefTag'), const Color(0xFF2EC4B6)),
      _ => null,
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackOrHome();
      },
      child: Scaffold(
        body: ProceduralThemeBackdrop(
          theme: t,
          comboLevel: _combo,
          dangerAlert: dangerBuffer && !_isTrainingMode,
          animate: !widget.progress.reducedAnimations,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
              children: [
                // Top HUD (Practice Bar OR Standard Game Bar with Home button)
                if (_isTrainingMode)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 42,
                                minHeight: 42,
                              ),
                              tooltip: l10n.t('home'),
                              onPressed: _handleBackOrHome,
                              icon: Icon(
                                Icons.home_rounded,
                                color: t.textPrimary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: t.goldText.withAlpha(t.isDark ? 38 : 24),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: t.goldText.withAlpha(150),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.school_rounded,
                                        size: 15,
                                        color: t.goldText,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        l10n.t('practiceStage', {
                                          'stage': _activeTraining?.stage ??
                                              _address.stage,
                                        }),
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: t.goldText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              key: const ValueKey('skip_training_btn'),
                              onPressed: _skipOrFinishTraining,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                minimumSize: const Size(0, 40),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      l10n.t('skip'),
                                      maxLines: 1,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: t.boardBg.withAlpha(220),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: t.accent.withAlpha(90)),
                          ),
                          child: Text(
                            _trainingTipText(l10n),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: t.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                    child: Row(
                      children: [
                        IconButton(
                          key: const ValueKey('hud_home_btn'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 44,
                          ),
                          tooltip: l10n.t('home'),
                          onPressed: _handleBackOrHome,
                          icon: Icon(
                            Icons.home_rounded,
                            color: t.textPrimary,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  _isEndlessMode
                                      ? l10n.t('endlessWaveHud', {
                                          'wave': _endlessWave,
                                        })
                                      : (_isDailyMode
                                          ? l10n.t('dailyTitle', {
                                              'date': _level.dailyLabel ?? '',
                                            })
                                          : l10n.t('stageHud', {
                                              'stage': _address.stage,
                                              'level': _address.levelInStage,
                                            })),
                                  style: TextStyle(
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w900,
                                    color: t.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: urgentClock
                                            ? clockWarnColor.withAlpha(55)
                                            : t.boardBg.withAlpha(180),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: urgentClock
                                              ? clockWarnColor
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
                                                ? clockWarnColor
                                                : t.textMuted,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            _formatClock(displaySeconds),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: urgentClock
                                                  ? clockWarnColor
                                                  : t.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!_isTrainingMode) ...[
                                      const SizedBox(width: 5),
                                      DifficultyTierPill(
                                        key: const ValueKey('hud_difficulty_pill'),
                                        assessment: _difficulty,
                                        theme: t,
                                      ),
                                    ],
                                    if (!_isDailyMode && !_isEndlessMode && roleTag != null) ...[
                                      const SizedBox(width: 5),
                                      Text(
                                        roleTag.$1,
                                        style: TextStyle(
                                          fontSize: 11.5,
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
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          color: t.goldText,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        RollingCoinPill(
                          coins: widget.progress.coins,
                          theme: t,
                          reducedAnimations: widget.progress.reducedAnimations,
                          onTap: _openThemeShop,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 44,
                          ),
                          tooltip: l10n.t('profileVaults'),
                          onPressed: _openProfileVaults,
                          icon: Icon(
                            Icons.emoji_events_rounded,
                            color: t.textPrimary,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 44,
                          ),
                          tooltip: l10n.t('themesShop'),
                          onPressed: _openThemeShop,
                          icon: Icon(
                            Icons.palette_outlined,
                            color: t.accent,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 44,
                          ),
                          tooltip: l10n.t('practice'),
                          onPressed: () =>
                              _startTrainingForStage(_address.stage),
                          icon: Icon(
                            Icons.help_outline_rounded,
                            color: t.textMuted,
                            size: 19,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Active & Upcoming Exit Gates (LTR locked, with color-blind shape glyphs)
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
                            isActive: i == 0 || (_level.dualGateMode && i == 1),
                            showShapeGlyph: widget.progress.colorBlindSymbols,
                            reduceMotion: widget.progress.reducedAnimations ||
                                (MediaQuery.maybeOf(context)?.disableAnimations ?? false),
                          ),
                      ],
                    ),
                  ),
                ),

                // Interactive Flame Board — strictly LTR even in Arabic RTL locale
                Expanded(
                  child: Stack(
                    children: [
                      Directionality(
                        key: const ValueKey('clearlane_board_ltr'),
                        textDirection: TextDirection.ltr,
                        child: GameWidget(game: _game),
                      ),
                      if (_activeHintReason != null)
                        Positioned(
                          top: 8,
                          left: 16,
                          right: 16,
                          child: IgnorePointer(
                            child: Center(
                              child: Container(
                                key: const ValueKey('hint_reason_pill'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: t.cardBg.withAlpha(235),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: t.goldText.withAlpha(185),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(95),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.lightbulb_rounded,
                                        size: 15,
                                        color: t.goldText,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        l10n.t(switch (_activeHintReason!) {
                                          HintReason.defuseBomb => 'hintDefuseBomb',
                                          HintReason.unlockKey => 'hintUnlockKey',
                                          HintReason.crackIce => 'hintCrackIce',
                                          HintReason.clearGate => 'hintClearGate',
                                          HintReason.stageNextGate => 'hintStageNext',
                                          HintReason.safeOpener => 'hintSafeOpener',
                                        }),
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: t.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Unified Below-Board Live Move & Genius Capsule + Stage 3+ Blind Start
                if (!_isTrainingMode && widget.progress.showLiveMovesHud)
                  LiveMoveTrackerStrip(
                    theme: t,
                    goal: _par.parEffort,
                    liveYou: liveMetrics.liveYou,
                    liveDelta: liveMetrics.liveDelta,
                    isSealed: _blindStartActive && !_blindStartRevealed,
                    isVip: widget.progress.isVip,
                    onOpenTap: _onLiveMoveStripOpenTap,
                    onSealedTap: _onBlindStartSealedTap,
                  ),

                // Buffer Dock (LTR locked, with color-blind shape glyphs)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: AnimatedContainer(
                    duration: (widget.progress.reducedAnimations ||
                            (MediaQuery.maybeOf(context)?.disableAnimations ?? false))
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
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
                            ? t.dangerColor
                            : t.accent.withAlpha(55),
                        width: dangerBuffer ? 2.2 : 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: List.generate(_bufferCapacity, (index) {
                        final hasItem = index < _buffer.length;
                        final itemColor = hasItem ? _buffer[index] : null;
                        final slotColor = itemColor?.color;
                        return AnimatedContainer(
                          duration: (widget.progress.reducedAnimations ||
                                  (MediaQuery.maybeOf(context)?.disableAnimations ?? false))
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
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
                              ? (widget.progress.colorBlindSymbols
                                  ? Center(
                                      child: _ColorShapeGlyph(
                                        shape: itemColor!.shape,
                                        size: 20,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.arrow_upward_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ))
                              : null,
                        );
                      }),
                    ),
                  ),
                ),

                // Bottom Booster Bar (disabled during win/fail transition to prevent races)
                if (!_isTrainingMode)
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
                          onAccent: t.onAccent,
                          onTap: (_levelEnded || _undoStack.isEmpty)
                              ? null
                              : _handleUndo,
                        ),
                        _BoosterButton(
                          icon: Icons.lightbulb_outline_rounded,
                          label: l10n.t('hint'),
                          badge: widget.progress.freeHints > 0
                              ? '${widget.progress.freeHints}'
                              : '${EconomyConfig.hintCost}',
                          color: t.textPrimary,
                          accent: t.accent,
                          onAccent: t.onAccent,
                          onTap: _levelEnded ? null : _handleHint,
                        ),
                        _BoosterButton(
                          icon: Icons.add_box_outlined,
                          label: l10n.t('addSlot'),
                          badge: '${EconomyConfig.extraSlotCost}',
                          color: t.textPrimary,
                          accent: t.accent,
                          onAccent: t.onAccent,
                          onTap: (_levelEnded || _bufferCapacity >= 6)
                              ? null
                              : () => _handleAddSlot(),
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
                          onAccent: t.onSecondaryAccent,
                          onTap: _levelEnded ? null : () => _attemptRetry(),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GateBadge extends StatelessWidget {
  final ColorGate gate;
  final bool isActive;
  final bool showShapeGlyph;
  final bool reduceMotion;

  const _GateBadge({
    required this.gate,
    required this.isActive,
    this.showShapeGlyph = true,
    this.reduceMotion = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = gate.arrowColor.color;
    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(horizontal: 5),
      padding: EdgeInsets.symmetric(
        horizontal: isActive ? 13 : 9,
        vertical: isActive ? 8 : 5,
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
                .withAlpha(isActive ? 255 : 145),
            c.withAlpha(isActive ? 255 : 145),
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
          if (showShapeGlyph) ...[
            _ColorShapeGlyph(
              shape: gate.arrowColor.shape,
              size: isActive ? 14 : 10,
              color: Colors.white,
            ),
            SizedBox(width: isActive ? 7 : 5),
          ],
          for (var i = 0; i < gate.requiredCount; i++)
            AnimatedContainer(
              duration:
                  reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
              width: isActive ? 11 : 7,
              height: isActive ? 11 : 7,
              margin: const EdgeInsets.symmetric(horizontal: 2),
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
  final Color onAccent;
  final VoidCallback? onTap;

  const _BoosterButton({
    required this.icon,
    required this.label,
    required this.badge,
    required this.color,
    required this.accent,
    this.onAccent = Colors.black,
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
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
                              color: accent.withAlpha(235),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              badge!,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: onAccent,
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
                        fontSize: 12,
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
      ),
    );
  }
}

class _QuickToggleIcon extends StatelessWidget {
  final IconData icon;
  final bool active;
  final ClearLaneTheme theme;
  final String tooltip;
  final VoidCallback onTap;

  const _QuickToggleIcon({
    required this.icon,
    required this.active,
    required this.theme,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(
        backgroundColor: active
            ? theme.accent.withAlpha(theme.isDark ? 45 : 30)
            : theme.slotBg.withAlpha(120),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: active ? theme.accent.withAlpha(140) : Colors.transparent,
          ),
        ),
      ),
      onPressed: onTap,
      icon: Icon(
        icon,
        color: active ? theme.accent : theme.textMuted,
        size: 22,
      ),
    );
  }
}

class _ColorShapeGlyph extends StatelessWidget {
  final ArrowShape shape;
  final double size;
  final Color color;

  const _ColorShapeGlyph({
    required this.shape,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _ColorShapePainter(shape: shape, color: color),
    );
  }
}

class _ColorShapePainter extends CustomPainter {
  final ArrowShape shape;
  final Color color;

  const _ColorShapePainter({required this.shape, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.44;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (shape) {
      case ArrowShape.circle:
        canvas.drawCircle(c, r, p);
      case ArrowShape.triangle:
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r, c.dy + r * 0.85)
          ..lineTo(c.dx - r, c.dy + r * 0.85)
          ..close();
        canvas.drawPath(path, p);
      case ArrowShape.square:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: r * 1.7, height: r * 1.7),
            Radius.circular(r * 0.22),
          ),
          p,
        );
      case ArrowShape.star:
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final ang = -pi / 2 + i * pi / 5;
          final rad = i.isEven ? r * 1.08 : r * 0.48;
          final pt = Offset(c.dx + cos(ang) * rad, c.dy + sin(ang) * rad);
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, p);
      case ArrowShape.diamond:
        final path = Path()
          ..moveTo(c.dx, c.dy - r * 1.05)
          ..lineTo(c.dx + r * 0.92, c.dy)
          ..lineTo(c.dx, c.dy + r * 1.05)
          ..lineTo(c.dx - r * 0.92, c.dy)
          ..close();
        canvas.drawPath(path, p);
      case ArrowShape.hexagon:
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final ang = -pi / 6 + i * pi / 3;
          final pt = Offset(c.dx + cos(ang) * r, c.dy + sin(ang) * r);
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

  @override
  bool shouldRepaint(covariant _ColorShapePainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.color != color;
}
