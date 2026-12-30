package com.balaji.clearlane

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Bundle
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Owns looping background music (`ambient_loop.ogg`) natively on Android so
 * playback is synchronously paused/abandoned inside `onUserLeaveHint`,
 * `onWindowFocusChanged(false)`, `onPause`, `onStop`, and `onDestroy` without
 * relying on delayed/dropped Dart MethodChannel messages or `audioplayers`'s
 * background-unaware `MediaPlayer`.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.balaji.clearlane/music"
        private const val MUSIC_ASSET = "assets/audio/ambient_loop.ogg"
    }

    private var musicChannel: MethodChannel? = null
    private var audioManager: AudioManager? = null
    private var mediaPlayer: MediaPlayer? = null
    private var focusRequest: AudioFocusRequest? = null
    private var noisyReceiverRegistered = false

    @Volatile private var isActivityResumed = false
    @Volatile private var hasWindowFocus = false
    @Volatile private var hasAudioFocus = false
    @Volatile private var isDucked = false
    @Volatile private var desiredPlaying = false
    @Volatile private var desiredVolume = 0.42f

    private var prepared = false
    private var preparing = false

    private val audioAttributes: AudioAttributes by lazy {
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()
    }

    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> {
                hasAudioFocus = true
                isDucked = false
                applyVolume()
                if (canPlayNow()) {
                    startPlayerSafely()
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                hasAudioFocus = false
                pausePlayerOnly()
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                isDucked = true
                applyVolume()
            }
            AudioManager.AUDIOFOCUS_LOSS -> {
                hasAudioFocus = false
                isDucked = false
                pausePlayerOnly()
            }
        }
    }

    private val becomingNoisyReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) {
                pauseAndAbandonFocus(notifyDart = false)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        registerNoisyReceiver()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        musicChannel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "setState" -> {
                    val shouldPlay = call.argument<Boolean>("playing") ?: false
                    val vol = (call.argument<Double>("volume") ?: 0.42)
                        .toFloat()
                        .coerceIn(0f, 1f)
                    desiredPlaying = shouldPlay
                    desiredVolume = vol
                    applyVolume()
                    if (shouldPlay) {
                        syncPlayback()
                    } else {
                        pauseAndAbandonFocus(notifyDart = false)
                    }
                    result.success(true)
                }
                "lifecyclePause" -> {
                    pauseAndAbandonFocus(notifyDart = false)
                    result.success(true)
                }
                "stop" -> {
                    desiredPlaying = false
                    stopAndResetPlayer()
                    result.success(true)
                }
                "isForeground" -> {
                    result.success(isActivityResumed && hasWindowFocus && !isFinishing && !isDestroyed)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        isActivityResumed = true
        notifyDartLifecycle("foreground")
        // Some OEM launchers deliver onResume slightly after onWindowFocusChanged(true).
        if (hasWindowFocus) {
            syncPlayback()
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        hasWindowFocus = hasFocus
        if (!hasFocus) {
            // Pause immediately on notification shade, split-screen unfocus, assistant, calls, etc.
            pauseAndAbandonFocus(notifyDart = false)
        } else if (isActivityResumed) {
            syncPlayback()
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Fires the instant Home / Recents / app switch begins, ahead of onPause().
        isActivityResumed = false
        pauseAndAbandonFocus(notifyDart = true)
    }

    override fun onPause() {
        isActivityResumed = false
        pauseAndAbandonFocus(notifyDart = true)
        super.onPause()
    }

    override fun onStop() {
        isActivityResumed = false
        pauseAndAbandonFocus(notifyDart = true)
        super.onStop()
    }

    override fun onDestroy() {
        isActivityResumed = false
        hasWindowFocus = false
        abandonAudioFocus()
        releasePlayer()
        unregisterNoisyReceiver()
        musicChannel?.setMethodCallHandler(null)
        musicChannel = null
        super.onDestroy()
    }

    private fun canPlayNow(): Boolean {
        return isActivityResumed &&
            hasWindowFocus &&
            desiredPlaying &&
            desiredVolume > 0.01f &&
            !isFinishing &&
            !isDestroyed
    }

    private fun syncPlayback() {
        if (!canPlayNow()) {
            pauseAndAbandonFocus(notifyDart = false)
            return
        }
        val mp = ensurePlayerCreated() ?: return
        if (!prepared) {
            if (!preparing) {
                preparePlayerAsync(mp)
            }
            return
        }
        requestFocusAndStart()
    }

    private fun ensurePlayerCreated(): MediaPlayer? {
        mediaPlayer?.let { return it }
        return runCatching {
            val mp = MediaPlayer().apply {
                setAudioAttributes(audioAttributes)
                isLooping = true
                val eff = effectiveVolume()
                setVolume(eff, eff)
                setOnPreparedListener { readyMp ->
                    preparing = false
                    prepared = true
                    if (readyMp !== mediaPlayer) {
                        runCatching { readyMp.release() }
                        return@setOnPreparedListener
                    }
                    // Double-check foreground state right after async prepare completes!
                    if (canPlayNow()) {
                        requestFocusAndStart()
                    } else {
                        pausePlayerOnly()
                        abandonAudioFocus()
                    }
                }
                setOnErrorListener { _, _, _ ->
                    preparing = false
                    prepared = false
                    releasePlayer()
                    true
                }
            }
            val assetKey = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(MUSIC_ASSET)
            assets.openFd(assetKey).use { afd ->
                mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            }
            mediaPlayer = mp
            preparePlayerAsync(mp)
            mp
        }.getOrNull()
    }

    private fun preparePlayerAsync(mp: MediaPlayer) {
        preparing = true
        prepared = false
        runCatching {
            mp.prepareAsync()
        }.onFailure {
            preparing = false
            prepared = false
            releasePlayer()
        }
    }

    private fun requestFocusAndStart() {
        if (!canPlayNow()) {
            pauseAndAbandonFocus(notifyDart = false)
            return
        }
        if (!hasAudioFocus) {
            val granted = requestAudioFocus()
            if (!granted) {
                pausePlayerOnly()
                return
            }
            hasAudioFocus = true
        }
        isDucked = false
        applyVolume()
        startPlayerSafely()
    }

    private fun startPlayerSafely() {
        val mp = mediaPlayer ?: return
        if (!prepared || !canPlayNow()) return
        runCatching {
            if (!mp.isPlaying) {
                mp.start()
            }
        }
    }

    private fun pausePlayerOnly() {
        val mp = mediaPlayer ?: return
        runCatching {
            if (prepared && mp.isPlaying) {
                mp.pause()
            }
        }
    }

    private fun pauseAndAbandonFocus(notifyDart: Boolean) {
        pausePlayerOnly()
        abandonAudioFocus()
        if (notifyDart) {
            notifyDartLifecycle("background")
        }
    }

    private fun stopAndResetPlayer() {
        abandonAudioFocus()
        val mp = mediaPlayer ?: return
        runCatching {
            if (prepared && mp.isPlaying) {
                mp.pause()
            }
            if (prepared) {
                mp.seekTo(0)
            }
        }
    }

    private fun releasePlayer() {
        val mp = mediaPlayer
        mediaPlayer = null
        prepared = false
        preparing = false
        if (mp != null) {
            runCatching {
                if (mp.isPlaying) mp.stop()
            }
            runCatching { mp.reset() }
            runCatching { mp.release() }
        }
    }

    private fun effectiveVolume(): Float {
        val base = desiredVolume.coerceIn(0f, 1f)
        return if (isDucked) base * 0.25f else base
    }

    private fun applyVolume() {
        val mp = mediaPlayer ?: return
        val eff = effectiveVolume()
        runCatching { mp.setVolume(eff, eff) }
    }

    private fun requestAudioFocus(): Boolean {
        val am = audioManager ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(audioAttributes)
                .setWillPauseWhenDucked(false)
                .setAcceptsDelayedFocusGain(false)
                .setOnAudioFocusChangeListener(focusChangeListener)
                .build()
                .also { focusRequest = it }
            am.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        } else {
            @Suppress("DEPRECATION")
            am.requestAudioFocus(
                focusChangeListener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN,
            ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
    }

    private fun abandonAudioFocus() {
        val am = audioManager ?: return
        hasAudioFocus = false
        isDucked = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { runCatching { am.abandonAudioFocusRequest(it) } }
        } else {
            @Suppress("DEPRECATION")
            runCatching { am.abandonAudioFocus(focusChangeListener) }
        }
    }

    private fun registerNoisyReceiver() {
        if (noisyReceiverRegistered) return
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(becomingNoisyReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(becomingNoisyReceiver, filter)
            }
            noisyReceiverRegistered = true
        }
    }

    private fun unregisterNoisyReceiver() {
        if (!noisyReceiverRegistered) return
        noisyReceiverRegistered = false
        runCatching { unregisterReceiver(becomingNoisyReceiver) }
    }

    private fun notifyDartLifecycle(state: String) {
        runCatching {
            musicChannel?.invokeMethod("onLifecycle", state)
        }
    }
}
