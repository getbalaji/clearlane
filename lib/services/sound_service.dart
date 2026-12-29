import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Studio audio + synchronized haptics engine.
/// - Dedicated low-latency SFX pool (6 channels + dedicated combo channel) with
///   awaited player setup, preloading, and serialized play calls so drain chains
///   never cut off overlapping chimes.
/// - Dedicated looping ambient background music channel (`ambient_loop.ogg`)
///   with independent Music & SFX enable/volume controls.
/// - Mixes cleanly with external media (Android AudioFocus gain-mix).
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

  AudioPlayer? _musicPlayer;
  bool _musicStarted = false;
  bool _musicPausedByLifecycle = false;
  int _musicSyncToken = 0;
  bool _preloaded = false;

  Timer? _winHapticTimer;

  /// Exposed for unit tests to verify lifecycle gating cleanly without platform channels.
  @visibleForTesting
  bool get isMusicPausedForLifecycle => _musicPausedByLifecycle;

  @visibleForTesting
  bool get shouldPlayMusic =>
      musicEnabled && musicVolume > 0.01 && !_musicPausedByLifecycle;

  static final AudioContext _mixAudioContext = AudioContext(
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

    if (disableForTests) return;
    _syncMusicPlayback();
  }

  /// Pre-warms SFX assets into AudioCache on app launch for zero first-tap lag.
  Future<void> preload() async {
    if (disableForTests || _preloaded) return;
    _preloaded = true;
    try {
      await AudioPlayer.global.setAudioContext(_mixAudioContext);
      for (final file in _preloadAssets) {
        await AudioCache.instance.load('audio/$file');
      }
    } catch (e) {
      debugPrint('ClearLane SoundService.preload warning: $e');
    }
  }

  void ensureMusicPlaying() {
    _musicPausedByLifecycle = false;
    if (disableForTests) return;
    _syncMusicPlayback();
  }

  void pauseForLifecycle() {
    _musicPausedByLifecycle = true;
    _musicSyncToken++;
    if (disableForTests) return;
    final mp = _musicPlayer;
    if (mp != null) {
      unawaited(
        mp.pause().catchError((Object e) {
          debugPrint('ClearLane music pause warning: $e');
        }),
      );
    }
    // Also halt any trailing win/chime SFX when switching apps.
    _winHapticTimer?.cancel();
    _winHapticTimer = null;
    for (final p in _pool) {
      unawaited(p.stop().catchError((Object _) {}));
    }
    final cp = _comboPlayer;
    if (cp != null) {
      unawaited(cp.stop().catchError((Object _) {}));
    }
  }

  void resumeFromLifecycle() {
    _musicPausedByLifecycle = false;
    if (disableForTests) return;
    _syncMusicPlayback();
  }

  void _syncMusicPlayback() {
    if (disableForTests) return;
    final token = ++_musicSyncToken;
    if (!shouldPlayMusic) {
      final mp = _musicPlayer;
      if (mp != null) {
        unawaited(
          mp.pause().catchError((Object e) {
            debugPrint('ClearLane music pause warning: $e');
          }),
        );
      }
      return;
    }
    unawaited(_startOrUpdateMusic(token));
  }

  Future<void> _startOrUpdateMusic(int token) async {
    bool isStale() => token != _musicSyncToken || !shouldPlayMusic;
    try {
      if (_musicPlayer == null) {
        final mp = AudioPlayer();
        await mp.setAudioContext(_mixAudioContext);
        await mp.setReleaseMode(ReleaseMode.loop);
        _musicPlayer = mp;
        if (isStale()) return;
      }
      final mp = _musicPlayer!;
      await mp.setVolume(musicVolume.clamp(0.0, 1.0));
      if (isStale()) {
        await mp.pause().catchError((Object _) {});
        return;
      }
      if (!_musicStarted) {
        _musicStarted = true;
        await mp.play(AssetSource(_musicAsset));
        if (isStale()) {
          await mp.pause().catchError((Object _) {});
        }
      } else {
        await mp.resume();
        if (isStale()) {
          await mp.pause().catchError((Object _) {});
        }
      }
    } catch (e) {
      debugPrint('ClearLane music playback warning: $e');
    }
  }

  void _playAsset(
    String assetFile, {
    double volume = 0.85,
    double pan = 0.0,
    bool isCombo = false,
  }) {
    if (disableForTests || !sfxEnabled || sfxVolume <= 0.01) return;
    final effectiveVolume = (volume * sfxVolume).clamp(0.0, 1.0);
    final effectiveBalance = pan.clamp(-0.85, 0.85);

    if (isCombo) {
      _comboChain = _comboChain.then((_) async {
        try {
          if (_comboPlayer == null) {
            final p = AudioPlayer();
            await p.setAudioContext(_mixAudioContext);
            await p.setPlayerMode(PlayerMode.lowLatency);
            await p.setReleaseMode(ReleaseMode.stop);
            _comboPlayer = p;
            _comboReady = true;
          } else if (!_comboReady) {
            await _comboPlayer!.setPlayerMode(PlayerMode.lowLatency);
            await _comboPlayer!.setReleaseMode(ReleaseMode.stop);
            _comboReady = true;
          }
          await _comboPlayer!.stop();
          await _comboPlayer!.setVolume(effectiveVolume);
          await _comboPlayer!.setBalance(effectiveBalance);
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
      try {
        if (!_poolReady.contains(slot)) {
          await player.setAudioContext(_mixAudioContext);
          await player.setPlayerMode(PlayerMode.lowLatency);
          await player.setReleaseMode(ReleaseMode.stop);
          _poolReady.add(slot);
        }
        await player.stop();
        await player.setVolume(effectiveVolume);
        await player.setBalance(effectiveBalance);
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
        if (hapticsEnabled) HapticFeedback.lightImpact();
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

  void playCoinFly() {
    _playAsset('coin_fly.wav', volume: 0.72);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playChestPop() {
    _playAsset('chest_pop.wav', volume: 0.90);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  Future<void> dispose() async {
    _winHapticTimer?.cancel();
    _winHapticTimer = null;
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

    try {
      await _musicPlayer?.dispose();
    } catch (_) {}
    _musicPlayer = null;
    _musicStarted = false;
    _preloaded = false;
  }
}
