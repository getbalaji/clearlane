import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Studio-grade procedural SFX + synchronized haptics engine.
/// Uses a small pool of low-latency AudioPlayers so ascending pentatonic combo
/// chimes overlap smoothly without clipping, and stays 100% safe in widget tests.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  /// Set to true in automated `flutter test` suites to skip platform channels.
  static bool disableForTests = false;

  bool sfxEnabled = true;
  bool hapticsEnabled = true;

  static const int _poolSize = 4;
  final List<AudioPlayer> _pool = [];
  int _nextIdx = 0;

  void syncPreferences({required bool sfx, required bool haptics}) {
    sfxEnabled = sfx;
    hapticsEnabled = haptics;
  }

  AudioPlayer? _acquirePlayer() {
    if (disableForTests || !sfxEnabled) return null;
    try {
      if (_pool.length < _poolSize) {
        final p = AudioPlayer();
        p.setPlayerMode(PlayerMode.lowLatency);
        p.setReleaseMode(ReleaseMode.stop);
        _pool.add(p);
        return p;
      }
      final p = _pool[_nextIdx % _pool.length];
      _nextIdx = (_nextIdx + 1) % _pool.length;
      return p;
    } catch (_) {
      return null;
    }
  }

  void _playAsset(String assetFile, {double volume = 0.85}) {
    if (disableForTests || !sfxEnabled) return;
    final player = _acquirePlayer();
    if (player == null) return;
    () async {
      try {
        await player.stop();
        await player.setVolume(volume.clamp(0.0, 1.0));
        await player.play(AssetSource('audio/$assetFile'));
      } catch (_) {
        // Never interrupt gameplay if a device audio route is busy
      }
    }();
  }

  void playTapLaunch() {
    _playAsset('tap_launch.wav', volume: 0.72);
    if (hapticsEnabled) HapticFeedback.lightImpact();
  }

  void playDockPark() {
    _playAsset('dock_park.wav', volume: 0.75);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playBlockedBonk() {
    _playAsset('blocked_bonk.wav', volume: 0.85);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  /// Plays ascending C-major pentatonic chime (chime_1..chime_8) as FLOW combo climbs!
  void playComboChime(int combo) {
    final idx = combo.clamp(1, 8);
    _playAsset('chime_$idx.wav', volume: 0.82);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playGateComplete() {
    _playAsset('gate_complete.wav', volume: 0.88);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playWinFanfare() {
    _playAsset('win_fanfare.wav', volume: 0.92);
    if (hapticsEnabled) {
      HapticFeedback.mediumImpact();
      Future.delayed(const Duration(milliseconds: 140), () {
        if (hapticsEnabled) HapticFeedback.lightImpact();
      });
    }
  }

  void playSoftFail() {
    _playAsset('soft_fail.wav', volume: 0.80);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  void playCoinGain() {
    _playAsset('coin_gain.wav', volume: 0.78);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playUiClick() {
    _playAsset('ui_click.wav', volume: 0.55);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playSpinTick() {
    _playAsset('spin_tick.wav', volume: 0.52);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }


  void playStoneBump() {
    _playAsset('stone_bump.wav', volume: 0.85);
    if (hapticsEnabled) HapticFeedback.heavyImpact();
  }

  void playIceCrack() {
    _playAsset('ice_crack.wav', volume: 0.84);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  void playMysteryReveal() {
    _playAsset('mystery_reveal.wav', volume: 0.78);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playCoinFly() {
    _playAsset('coin_fly.wav', volume: 0.72);
    if (hapticsEnabled) HapticFeedback.selectionClick();
  }

  void playChestPop() {
    _playAsset('chest_pop.wav', volume: 0.88);
    if (hapticsEnabled) HapticFeedback.mediumImpact();
  }

  Future<void> dispose() async {
    for (final p in _pool) {
      try {
        await p.dispose();
      } catch (_) {}
    }
    _pool.clear();
  }
}
