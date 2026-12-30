import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Abstraction for looping background music playback so Android uses the
/// synchronous native `MainActivity.kt` MediaPlayer controller, non-Android
/// platforms use a single mutex-serialized `AudioPlayer`, and unit tests can
/// verify exact concurrency/lifecycle behavior without platform channels.
abstract class MusicBackend {
  Future<void> sync({required bool shouldPlay, required double volume});
  Future<void> pauseForLifecycle();
  Future<void> dispose();
}

class _AndroidNativeMusicBackend implements MusicBackend {
  static const MethodChannel _channel =
      MethodChannel('com.balaji.clearlane/music');

  final void Function(String state) onNativeLifecycle;
  bool _handlerInstalled = false;

  _AndroidNativeMusicBackend({required this.onNativeLifecycle});

  void ensureHandlerInstalled() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onLifecycle' && call.arguments is String) {
        onNativeLifecycle(call.arguments as String);
      }
      return null;
    });
  }

  @override
  Future<void> sync({required bool shouldPlay, required double volume}) async {
    ensureHandlerInstalled();
    try {
      await _channel.invokeMethod<bool>('setState', {
        'playing': shouldPlay,
        'volume': volume.clamp(0.0, 1.0),
      });
    } catch (e) {
      debugPrint('ClearLane native music sync warning: $e');
    }
  }

  @override
  Future<void> pauseForLifecycle() async {
    try {
      await _channel.invokeMethod<bool>('lifecyclePause');
    } catch (e) {
      debugPrint('ClearLane native music pause warning: $e');
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (e) {
      debugPrint('ClearLane native music stop warning: $e');
    }
  }
}

class _AudioPlayerMusicBackend implements MusicBackend {
  final AudioContext audioContext;
  final String assetPath;

  AudioPlayer? _player;
  bool _started = false;
  bool _disposed = false;

  _AudioPlayerMusicBackend({
    required this.audioContext,
    required this.assetPath,
  });

  @override
  Future<void> sync({required bool shouldPlay, required double volume}) async {
    if (_disposed) return;
    if (!shouldPlay) {
      await pauseForLifecycle();
      return;
    }
    try {
      var mp = _player;
      if (mp == null) {
        final created = AudioPlayer();
        await created.setAudioContext(audioContext);
        await created.setReleaseMode(ReleaseMode.loop);
        if (_disposed) {
          await created.dispose().catchError((Object _) {});
          return;
        }
        _player = created;
        mp = created;
      }
      await mp.setVolume(volume.clamp(0.0, 1.0));
      if (_disposed) {
        await mp.pause().catchError((Object _) {});
        return;
      }
      if (!_started) {
        await mp.play(AssetSource(assetPath));
        _started = true;
      } else {
        await mp.resume();
      }
    } catch (e) {
      debugPrint('ClearLane music playback warning: $e');
    }
  }

  @override
  Future<void> pauseForLifecycle() async {
    final mp = _player;
    if (mp == null) return;
    try {
      await mp.pause();
    } catch (e) {
      debugPrint('ClearLane music pause warning: $e');
      try {
        await mp.stop();
        _started = false;
      } catch (_) {}
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final mp = _player;
    _player = null;
    _started = false;
    if (mp != null) {
      try {
        await mp.stop();
      } catch (_) {}
      try {
        await mp.dispose();
      } catch (_) {}
    }
  }
}

/// Studio audio + synchronized haptics engine.
/// - Dedicated low-latency SFX pool (6 channels + dedicated combo channel) with
///   serialized play/stop chains so drain chimes never cut off and backgrounding
///   immediately halts queued SFX.
/// - Dedicated looping background music (`ambient_loop.ogg`) strictly serialized
///   via `_musicChain` (prevents duplicate/orphaned players on cold launch or
///   rapid slider/lifecycle transitions). On Android, music runs natively inside
///   `MainActivity.kt` with synchronous `onUserLeaveHint`/`onPause`/`onStop`/
///   `onWindowFocusChanged(false)`/`AudioFocus` enforcement.
/// - Stays 100% safe when `disableForTests == true` inside `flutter test`.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  /// Set to true in automated `flutter test` suites to skip platform channels.
  static bool disableForTests = false;

  bool sfxEnabled = true;
  bool hapticsEnabled = true;
  bool musicEnabled = true;
  double sfxVolume = 1.0;
  double musicVolume = 0.42;

  static const int _poolSize = 6;
  static const String _musicAsset = 'audio/ambient_loop.ogg';
  static const List<String> _preloadAssets = [
    'tap_launch.wav',
    'dock_park.wav',
    'blocked_bonk.wav',
    'gate_complete.wav',
    'ui_click.wav',
    'coin_gain.wav',
    'coin_fly.wav',
    'ice_crack.wav',
    'mystery_reveal.wav',
    'stone_bump.wav',
    'chest_pop.wav',
    'soft_fail.wav',
    'win_fanfare.wav',
    'chime_1.wav',
    'chime_2.wav',
    'chime_3.wav',
    'chime_4.wav',
    'chime_5.wav',
    'chime_6.wav',
    'chime_7.wav',
    'chime_8.wav',
    'key_unlock.wav',
    'portal_warp.wav',
    'bomb_tick.wav',
    'bomb_explode.wav',
    'dual_gate.wav',
  ];

  final List<AudioPlayer> _pool = [];
  final List<Future<void>> _poolChains = [];
  final Set<int> _poolReady = {};
  int _nextIdx = 0;

  AudioPlayer? _comboPlayer;
  Future<void> _comboChain = Future.value();
  bool _comboReady = false;

  MusicBackend? _musicBackend;
  Future<void> _musicChain = Future.value();
  bool _musicPausedByLifecycle = false;
  bool _disposed = false;
  int _musicSyncToken = 0;
  bool _preloaded = false;
  bool _allowBackendInTests = false;

  Timer? _winHapticTimer;

  /// Exposed for unit tests to verify lifecycle gating cleanly without platform channels.
  @visibleForTesting
  bool get isMusicPausedForLifecycle => _musicPausedByLifecycle;

  @visibleForTesting
  bool get shouldPlayMusic =>
      !_disposed && musicEnabled && musicVolume > 0.01 && !_musicPausedByLifecycle;

  bool get _skipPlatform => disableForTests && !_allowBackendInTests;

  static final AudioContext _sfxAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.ambient,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
  );

  static final AudioContext _musicAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.gain,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.ambient,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
  );

  MusicBackend _ensureMusicBackend() {
    final existing = _musicBackend;
    if (existing != null) return existing;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final android = _AndroidNativeMusicBackend(
        onNativeLifecycle: (state) {
          if (state == 'background') {
            pauseForLifecycle();
          } else if (state == 'foreground') {
            resumeFromLifecycle(fromNative: true);
          }
        },
      )..ensureHandlerInstalled();
      _musicBackend = android;
      return android;
    }
    final fallback = _AudioPlayerMusicBackend(
      audioContext: _musicAudioContext,
      assetPath: _musicAsset,
    );
    _musicBackend = fallback;
    return fallback;
  }

  /// Installs the Android native lifecycle/music MethodChannel handler early
  /// on cold launch so native `onPause`/`onStop` events sync immediately.
  void initPlatformBridge() {
    _disposed = false;
    final lifeState = WidgetsBinding.instance.lifecycleState;
    _musicPausedByLifecycle =
        lifeState != null && lifeState != AppLifecycleState.resumed;
    if (_skipPlatform) return;
    _ensureMusicBackend();
  }

  @visibleForTesting
  void resetForTesting({MusicBackend? musicBackend}) {
    _winHapticTimer?.cancel();
    _winHapticTimer = null;
    _musicBackend = musicBackend;
    _allowBackendInTests = musicBackend != null;
    _musicChain = Future.value();
    _musicPausedByLifecycle = false;
    _disposed = false;
    _musicSyncToken = 0;
  }

  void syncPreferences({
    required bool sfx,
    required bool haptics,
    bool? music,
    double? newSfxVolume,
    double? newMusicVolume,
  }) {
    sfxEnabled = sfx;
    hapticsEnabled = haptics;
    if (music != null) musicEnabled = music;
    if (newSfxVolume != null) sfxVolume = newSfxVolume.clamp(0.0, 1.0);
    if (newMusicVolume != null) musicVolume = newMusicVolume.clamp(0.0, 1.0);

    if (_skipPlatform || _disposed) return;
    _syncMusicPlayback();
  }

  /// Pre-warms SFX assets into AudioCache on app launch for zero first-tap lag.
  Future<void> preload() async {
    if (disableForTests || _preloaded || _disposed) return;
    _preloaded = true;
    try {
      await AudioPlayer.global.setAudioContext(_sfxAudioContext);
      for (final file in _preloadAssets) {
        await AudioCache.instance.load('audio/$file');
      }
    } catch (e) {
      debugPrint('ClearLane SoundService.preload warning: $e');
    }
  }

  /// Requests playback ONLY if the app is already active in the foreground.
  /// Never overrides `_musicPausedByLifecycle`!
  void ensureMusicPlaying() {
    if (_skipPlatform || _disposed || _musicPausedByLifecycle) return;
    _syncMusicPlayback();
  }

  void pauseForLifecycle() {
    _musicPausedByLifecycle = true;
    _musicSyncToken++;
    _winHapticTimer?.cancel();
    _winHapticTimer = null;
    if (_skipPlatform) return;

    final backend = _musicBackend;
    if (backend != null) {
      // Fire pause immediately AND serialize onto _musicChain so no queued play overtakes it.
      unawaited(backend.pauseForLifecycle().catchError((Object _) {}));
      _musicChain = _musicChain.then((_) async {
        if (_musicPausedByLifecycle || _disposed) {
          await backend.pauseForLifecycle().catchError((Object _) {});
        }
      });
    }

    // Halt trailing SFX serialized onto each channel's chain so queued plays don't leak after stop.
    for (var i = 0; i < _pool.length; i++) {
      final p = _pool[i];
      _poolChains[i] = _poolChains[i].then((_) async {
        if (_musicPausedByLifecycle || _disposed) {
          await p.stop().catchError((Object _) {});
        }
      });
    }
    final cp = _comboPlayer;
    if (cp != null) {
      _comboChain = _comboChain.then((_) async {
        if (_musicPausedByLifecycle || _disposed) {
          await cp.stop().catchError((Object _) {});
        }
      });
    }
  }

  void resumeFromLifecycle({bool fromNative = false}) {
    if (_disposed) return;
    if (!fromNative) {
      final bindingState = WidgetsBinding.instance.lifecycleState;
      if (bindingState != null && bindingState != AppLifecycleState.resumed) {
        return;
      }
    }
    _musicPausedByLifecycle = false;
    if (_skipPlatform) return;
    _syncMusicPlayback();
  }

  void _syncMusicPlayback() {
    if (_skipPlatform || _disposed) return;
    final token = ++_musicSyncToken;
    final targetPlay = shouldPlayMusic;
    final targetVolume = musicVolume.clamp(0.0, 1.0);
    final backend = _ensureMusicBackend();

    _musicChain = _musicChain.then((_) async {
      if (token != _musicSyncToken || _disposed) {
        return;
      }
      final liveShouldPlay = targetPlay && shouldPlayMusic;
      await backend.sync(
        shouldPlay: liveShouldPlay,
        volume: targetVolume,
      );
      if (token != _musicSyncToken || !shouldPlayMusic) {
        await backend.pauseForLifecycle().catchError((Object _) {});
      }
    });
  }

  void _playAsset(
    String assetFile, {
    double volume = 0.85,
    double pan = 0.0,
    bool isCombo = false,
  }) {
    if (disableForTests ||
        _disposed ||
        _musicPausedByLifecycle ||
        !sfxEnabled ||
        sfxVolume <= 0.01) {
      return;
    }
    final effectiveVolume = (volume * sfxVolume).clamp(0.0, 1.0);
    final effectiveBalance = pan.clamp(-0.85, 0.85);

    if (isCombo) {
      _comboChain = _comboChain.then((_) async {
        if (_disposed || _musicPausedByLifecycle || !sfxEnabled) return;
        try {
          if (_comboPlayer == null) {
            final p = AudioPlayer();
            await p.setAudioContext(_sfxAudioContext);
            await p.setPlayerMode(PlayerMode.lowLatency);
            await p.setReleaseMode(ReleaseMode.stop);
            if (_disposed) {
              await p.dispose().catchError((Object _) {});
              return;
            }
            _comboPlayer = p;
            _comboReady = true;
          } else if (!_comboReady) {
            await _comboPlayer!.setPlayerMode(PlayerMode.lowLatency);
            await _comboPlayer!.setReleaseMode(ReleaseMode.stop);
            _comboReady = true;
          }
          if (_disposed || _musicPausedByLifecycle) return;
          await _comboPlayer!.stop();
          await _comboPlayer!.setVolume(effectiveVolume);
          await _comboPlayer!.setBalance(effectiveBalance);
          if (_disposed || _musicPausedByLifecycle) return;
          await _comboPlayer!.play(AssetSource('audio/$assetFile'));
        } catch (e) {
          debugPrint('ClearLane combo SFX warning ($assetFile): $e');
        }
      });
      return;
    }

    int slot;
    if (_pool.length < _poolSize) {
      slot = _pool.length;
      _pool.add(AudioPlayer());
      _poolChains.add(Future.value());
    } else {
      slot = _nextIdx % _pool.length;
      _nextIdx = (_nextIdx + 1) % _pool.length;
    }

    final player = _pool[slot];
    _poolChains[slot] = _poolChains[slot].then((_) async {
      if (_disposed || _musicPausedByLifecycle || !sfxEnabled) return;
      try {
        if (!_poolReady.contains(slot)) {
          await player.setAudioContext(_sfxAudioContext);
          await player.setPlayerMode(PlayerMode.lowLatency);
          await player.setReleaseMode(ReleaseMode.stop);
          _poolReady.add(slot);
        }
        if (_disposed || _musicPausedByLifecycle) return;
        await player.stop();
        await player.setVolume(effectiveVolume);
        await player.setBalance(effectiveBalance);
        if (_disposed || _musicPausedByLifecycle) return;
        await player.play(AssetSource('audio/$assetFile'));
      } catch (e) {
        debugPrint('ClearLane SFX warning ($assetFile): $e');
      }
    });
  }

  /// Converts a board column index into a subtle stereo balance (-0.68..+0.68).
  static double panForColumn(int col, int cols) {
    if (cols <= 1) return 0.0;
    return (((col + 0.5) / cols) * 2.0 - 1.0).clamp(-1.0, 1.0) * 0.68;
  }

  void playTapLaunch({double pan = 0.0}) {
    _playAsset('tap_launch.wav', volume: 0.74, pan: pan);
    if (hapticsEnabled) HapticFeedback.lightImpact();
  }

  void playDockPark({double pan = 0.0}) {
    _playAsset('dock_park.wav', volume: 0.74, pan: pan);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playBlockedBonk({double pan = 0.0}) {
    _playAsset('blocked_bonk.wav', volume: 0.85, pan: pan);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  /// Plays ascending C-major pentatonic chime (chime_1..chime_8) alternating
  /// softly between left and right stereo speakers when no explicit pan is passed.
  void playComboChime(int combo, {double? pan}) {
    final idx = combo.clamp(1, 8);
    final autoPan = pan ?? ((idx.isOdd ? -1.0 : 1.0) * (0.20 + idx * 0.055));
    _playAsset('chime_$idx.wav', volume: 0.84, pan: autoPan, isCombo: true);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playGateComplete({double pan = 0.0}) {
    _playAsset('gate_complete.wav', volume: 0.88, pan: pan);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playWinFanfare() {
    _playAsset('win_fanfare.wav', volume: 0.94);
    if (hapticsEnabled) {
      HapticFeedback.mediumImpact();
      _winHapticTimer?.cancel();
      _winHapticTimer = Timer(const Duration(milliseconds: 140), () {
        if (hapticsEnabled && !_musicPausedByLifecycle && !_disposed) {
          HapticFeedback.lightImpact();
        }
      });
    }
  }

  void playSoftFail() {
    _playAsset('soft_fail.wav', volume: 0.80);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  void playCoinGain() {
    _playAsset('coin_gain.wav', volume: 0.80);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playUiClick() {
    _playAsset('ui_click.wav', volume: 0.56);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playStoneBump({double pan = 0.0}) {
    _playAsset('stone_bump.wav', volume: 0.86, pan: pan);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  void playIceCrack({double pan = 0.0}) {
    _playAsset('ice_crack.wav', volume: 0.86, pan: pan);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playMysteryReveal({double pan = 0.0}) {
    _playAsset('mystery_reveal.wav', volume: 0.82, pan: pan);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playKeyUnlock({double pan = 0.0}) {
    _playAsset('key_unlock.wav', volume: 0.86, pan: pan);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playPortalWarp({double pan = 0.0}) {
    _playAsset('portal_warp.wav', volume: 0.86, pan: pan);
    if (hapticsEnabled) HapticFeedback.lightImpact();
  }

  void playBombTick({double pan = 0.0}) {
    _playAsset('bomb_tick.wav', volume: 0.58, pan: pan);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playBombExplode({double pan = 0.0}) {
    _playAsset('bomb_explode.wav', volume: 0.90, pan: pan);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  void playDualGate({double pan = 0.0}) {
    _playAsset('dual_gate.wav', volume: 0.88, pan: pan);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  /// Dual-speaker metallic tandem launch cue for Stage 11 Linked Pair arrows.
  void playLinkedLaunch({required double panA, required double panB}) {
    _playAsset('tap_launch.wav', volume: 0.74, pan: panA);
    _playAsset('key_unlock.wav', volume: 0.48, pan: panB);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  /// Crisp mechanical compass-dial ratchet click for Stage 12 Turntable spins.
  void playTurntableSpin({double pan = 0.0}) {
    _playAsset('bomb_tick.wav', volume: 0.64, pan: pan);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  /// Mechanical slide-out chime when a Stage 13 Dispenser Tunnel spawns an arrow.
  void playTunnelDispense({double pan = 0.0}) {
    _playAsset('dock_park.wav', volume: 0.60, pan: pan);
    _playAsset('ui_click.wav', volume: 0.44, pan: pan);
    if (hapticsEnabled) HapticFeedback.lightImpact();
  }

  /// Deeper double-layered frost shatter cue for Stage 14 Reinforced Glacier Ice (2 -> 1).
  void playGlacierCrack({double pan = 0.0}) {
    _playAsset('ice_crack.wav', volume: 0.90, pan: pan);
    _playAsset('stone_bump.wav', volume: 0.42, pan: pan);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  void playCoinFly() {
    _playAsset('coin_fly.wav', volume: 0.72);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playChestPop() {
    _playAsset('chest_pop.wav', volume: 0.90);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  Future<void> dispose() async {
    _disposed = true;
    _musicPausedByLifecycle = true;
    _musicSyncToken++;
    _winHapticTimer?.cancel();
    _winHapticTimer = null;

    final backend = _musicBackend;
    _musicBackend = null;
    if (backend != null) {
      await backend.pauseForLifecycle().catchError((Object _) {});
      _musicChain = _musicChain.then((_) async {
        await backend.dispose().catchError((Object _) {});
      });
      await _musicChain;
    }

    for (final p in _pool) {
      try {
        await p.dispose();
      } catch (e) {
        debugPrint('ClearLane SFX dispose warning: $e');
      }
    }
    _pool.clear();
    _poolChains.clear();
    _poolReady.clear();

    try {
      await _comboPlayer?.dispose();
    } catch (_) {}
    _comboPlayer = null;
    _comboReady = false;
    _preloaded = false;
  }
}
