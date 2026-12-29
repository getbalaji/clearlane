#!/usr/bin/env python3
"""
ClearLane Studio Audio Generator (44.1 kHz Stereo Mastered)
Generates cohesive warm marimba / ceramic / glass-harp SFX WAVs and a
seamless 32-second looping ambient puzzle music track (OGG Vorbis via ffmpeg).
"""
import math
import os
import random
import struct
import subprocess
import wave

SR = 44100
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")
os.makedirs(OUT_DIR, exist_ok=True)


def clamp(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if x < lo else (hi if x > hi else x)


def soft_limit(x: float, drive: float = 1.15) -> float:
    return math.tanh(x * drive) / math.tanh(drive)


def make_buf(seconds: float):
    n = max(1, int(round(seconds * SR)))
    return [0.0] * n, [0.0] * n


def add_mono_stereo_reverb(left, right, wet: float = 0.22):
    """Lightweight Schroeder-style early reflections + stereo comb tail."""
    n = len(left)
    out_l = list(left)
    out_r = list(right)
    # Prime-spaced comb delays (ms) offset between L and R for plush stereo width
    delays_l = [int(0.0297 * SR), int(0.0371 * SR), int(0.0533 * SR)]
    delays_r = [int(0.0319 * SR), int(0.0413 * SR), int(0.0591 * SR)]
    gains = [0.46, 0.36, 0.28]

    for ch_in, ch_out, delays in ((left, out_l, delays_l), (right, out_r, delays_r)):
        for d, g in zip(delays, gains):
            if d >= n:
                continue
            buf = [0.0] * n
            for i in range(n):
                prev = buf[i - d] if i >= d else 0.0
                # Gentle 1-pole damping inside feedback loop for warm wooden air
                buf[i] = ch_in[i] + g * prev
            for i in range(n):
                ch_out[i] += buf[i] * wet / len(delays)
    # Tiny stereo cross-blend
    for i in range(n):
        nl = out_l[i] * 0.92 + out_r[i] * 0.08
        nr = out_r[i] * 0.92 + out_l[i] * 0.08
        out_l[i], out_r[i] = nl, nr
    return out_l, out_r


def normalize_and_write_wav(filename: str, left, right, peak_db: float = -1.2):
    peak = 1e-6
    for l, r in zip(left, right):
        a = max(abs(l), abs(r))
        if a > peak:
            peak = a
    target = 10.0 ** (peak_db / 20.0)
    scale = target / peak
    n = len(left)
    # Tiny 3ms fade-out at boundary to eliminate any DC/zero-crossing clicks
    fade_out = min(int(0.003 * SR), n // 6)
    fade_in = min(int(0.0012 * SR), n // 12)
    frames = bytearray(n * 4)
    for i in range(n):
        env = 1.0
        if i < fade_in:
            env = i / max(1, fade_in)
        elif i >= n - fade_out:
            env = (n - 1 - i) / max(1, fade_out)
        lv = int(clamp(soft_limit(left[i] * scale * env, 1.08), -0.999, 0.999) * 32767.0)
        rv = int(clamp(soft_limit(right[i] * scale * env, 1.08), -0.999, 0.999) * 32767.0)
        struct.pack_into("<hh", frames, i * 4, lv, rv)

    path = os.path.join(OUT_DIR, filename)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)
    print(f"wrote {filename:22s} {n/SR*1000:6.0f} ms  ({os.path.getsize(path)//1024:3d} KB)")


def pan_gains(pan: float):
    # pan in [-1, 1]
    a = (pan + 1.0) * math.pi * 0.25
    return math.cos(a), math.sin(a)


def add_marimba_bell(left, right, start_s: float, freq: float, dur_s: float, amp: float = 0.7, pan: float = 0.0, bright: float = 0.35):
    """Warm layered marimba fundamental + tuned overtone + tiny mallet transient."""
    n = len(left)
    i0 = int(start_s * SR)
    length = int(dur_s * SR)
    gl, gr = pan_gains(pan)
    rng = random.Random(int(freq * 100) + i0)
    attack = max(1, int(0.0028 * SR))
    for k in range(length):
        idx = i0 + k
        if idx >= n:
            break
        t = k / SR
        att = (k / attack) if k < attack else 1.0
        # Warm body (1x), marimba 4th/octave (2x), bell shimmer (3x & 4x)
        e1 = math.exp(-t / (dur_s * 0.42))
        e2 = math.exp(-t / (dur_s * 0.24))
        e3 = math.exp(-t / (dur_s * 0.14))
        s = (
            math.sin(2 * math.pi * freq * t) * e1 * 1.0
            + math.sin(2 * math.pi * freq * 2.0 * t + 0.2) * e2 * (0.28 + 0.16 * bright)
            + math.sin(2 * math.pi * freq * 3.0 * t + 0.7) * e3 * (0.11 * bright)
            + math.sin(2 * math.pi * freq * 3.98 * t) * math.exp(-t / (dur_s * 0.08)) * (0.06 * bright)
        )
        # Soft wooden mallet click (first ~6 ms)
        if t < 0.007:
            click = (rng.random() * 2.0 - 1.0) * math.exp(-t / 0.0018) * 0.14
            s += click
        val = s * att * amp
        left[idx] += val * gl
        right[idx] += val * gr


def add_sine_pitch_sweep(left, right, start_s: float, f0: float, f1: float, dur_s: float, amp: float = 0.5, pan: float = 0.0):
    n = len(left)
    i0 = int(start_s * SR)
    length = int(dur_s * SR)
    gl, gr = pan_gains(pan)
    phase = 0.0
    for k in range(length):
        idx = i0 + k
        if idx >= n:
            break
        u = k / max(1, length - 1)
        freq = f0 * ((f1 / f0) ** u)
        phase += 2 * math.pi * freq / SR
        env = math.sin(math.pi * u) ** 0.75 * math.exp(-u * 1.6)
        v = math.sin(phase) * env * amp
        left[idx] += v * gl
        right[idx] += v * gr


def add_filtered_noise(left, right, start_s: float, dur_s: float, amp: float, cutoff_hz_start: float, cutoff_hz_end: float, pan_start: float = 0.0, pan_end: float = 0.0, seed: int = 42):
    rng = random.Random(seed)
    n = len(left)
    i0 = int(start_s * SR)
    length = int(dur_s * SR)
    lp = 0.0
    hp = 0.0
    prev_x = 0.0
    for k in range(length):
        idx = i0 + k
        if idx >= n:
            break
        u = k / max(1, length - 1)
        fc = cutoff_hz_start + (cutoff_hz_end - cutoff_hz_start) * u
        alpha = min(0.95, 2 * math.pi * fc / (SR + 2 * math.pi * fc))
        x = rng.random() * 2.0 - 1.0
        lp = lp + alpha * (x - lp)
        hp = 0.85 * (hp + lp - prev_x)
        prev_x = lp
        env = (math.sin(math.pi * u) ** 0.8)
        gl, gr = pan_gains(pan_start + (pan_end - pan_start) * u)
        v = hp * env * amp
        left[idx] += v * gl
        right[idx] += v * gr


def generate_sfx():
    # 1. UI Click — crisp ceramic pop
    l, r = make_buf(0.085)
    add_marimba_bell(l, r, 0.0, 920.0, 0.055, amp=0.55, bright=0.3)
    add_sine_pitch_sweep(l, r, 0.0, 1400.0, 620.0, 0.032, amp=0.45)
    normalize_and_write_wav("ui_click.wav", l, r, peak_db=-3.5)

    # 2. Tap Launch — snappy tactile wood tick + airy slide whoosh
    l, r = make_buf(0.20)
    add_sine_pitch_sweep(l, r, 0.0, 420.0, 880.0, 0.09, amp=0.42)
    add_marimba_bell(l, r, 0.0, 587.33, 0.11, amp=0.28, bright=0.25)
    add_filtered_noise(l, r, 0.01, 0.17, 0.46, 900.0, 3200.0, pan_start=-0.18, pan_end=0.18, seed=11)
    l, r = add_mono_stereo_reverb(l, r, wet=0.14)
    normalize_and_write_wav("tap_launch.wav", l, r, peak_db=-2.2)

    # 3. Dock Park — cushioned soft thud + tiny ceramic settle
    l, r = make_buf(0.15)
    add_sine_pitch_sweep(l, r, 0.0, 290.0, 130.0, 0.085, amp=0.72)
    add_marimba_bell(l, r, 0.018, 392.0, 0.11, amp=0.32, bright=0.15)
    l, r = add_mono_stereo_reverb(l, r, wet=0.12)
    normalize_and_write_wav("dock_park.wav", l, r, peak_db=-2.8)

    # 4. Blocked Bonk — warm muted wooden double-knock
    l, r = make_buf(0.23)
    add_sine_pitch_sweep(l, r, 0.0, 220.0, 108.0, 0.085, amp=0.80, pan=-0.08)
    add_sine_pitch_sweep(l, r, 0.068, 178.0, 92.0, 0.10, amp=0.58, pan=0.08)
    add_filtered_noise(l, r, 0.0, 0.045, 0.20, 650.0, 280.0, seed=21)
    l, r = add_mono_stereo_reverb(l, r, wet=0.14)
    normalize_and_write_wav("blocked_bonk.wav", l, r, peak_db=-2.2)

    # 5. Stone Bump — deep dense slate knock
    l, r = make_buf(0.19)
    add_sine_pitch_sweep(l, r, 0.0, 185.0, 78.0, 0.11, amp=0.85)
    add_marimba_bell(l, r, 0.0, 260.0, 0.075, amp=0.35, bright=0.12)
    add_filtered_noise(l, r, 0.0, 0.055, 0.26, 480.0, 190.0, seed=31)
    l, r = add_mono_stereo_reverb(l, r, wet=0.18)
    normalize_and_write_wav("stone_bump.wav", l, r, peak_db=-2.0)

    # 6. Ice Crack — crisp crystalline glass shatter + high shimmer
    l, r = make_buf(0.26)
    add_filtered_noise(l, r, 0.0, 0.095, 0.65, 4800.0, 2200.0, pan_start=-0.22, pan_end=0.22, seed=41)
    for t_off, freq, p in [(0.005, 2480.0, -0.3), (0.024, 3120.0, 0.28), (0.048, 2840.0, -0.1), (0.078, 3760.0, 0.18)]:
        add_marimba_bell(l, r, t_off, freq, 0.16, amp=0.28, pan=p, bright=0.85)
    l, r = add_mono_stereo_reverb(l, r, wet=0.24)
    normalize_and_write_wav("ice_crack.wav", l, r, peak_db=-2.0)

    # 7. Mystery Reveal — airy sparkle Harp-Bell dyad
    l, r = make_buf(0.46)
    add_marimba_bell(l, r, 0.0, 659.25, 0.34, amp=0.52, pan=-0.25, bright=0.65)
    add_marimba_bell(l, r, 0.055, 987.77, 0.36, amp=0.55, pan=0.25, bright=0.72)
    add_marimba_bell(l, r, 0.115, 1318.51, 0.32, amp=0.38, pan=0.0, bright=0.80)
    add_filtered_noise(l, r, 0.02, 0.26, 0.18, 2600.0, 6200.0, pan_start=-0.35, pan_end=0.35, seed=51)
    l, r = add_mono_stereo_reverb(l, r, wet=0.30)
    normalize_and_write_wav("mystery_reveal.wav", l, r, peak_db=-1.8)

    # 8. Ascending C-major pentatonic chimes (chime_1..chime_8)
    pent = [523.25, 587.33, 659.25, 783.99, 880.00, 1046.50, 1174.66, 1318.51]
    for i, f in enumerate(pent, start=1):
        l, r = make_buf(0.44)
        pan = -0.28 + (i - 1) * (0.56 / 7.0)
        add_marimba_bell(l, r, 0.0, f, 0.38, amp=0.78, pan=pan, bright=0.42 + i * 0.04)
        add_marimba_bell(l, r, 0.008, f * 2.0, 0.22, amp=0.14, pan=-pan * 0.5, bright=0.75)
        l, r = add_mono_stereo_reverb(l, r, wet=0.24)
        normalize_and_write_wav(f"chime_{i}.wav", l, r, peak_db=-1.8)

    # 9. Gate Complete — lush Cmaj9 arpeggiated bell flourish
    l, r = make_buf(0.62)
    notes = [(0.0, 523.25, -0.30), (0.06, 659.25, -0.10), (0.12, 783.99, 0.12), (0.18, 1046.50, 0.30)]
    for t_off, f, p in notes:
        add_marimba_bell(l, r, t_off, f, 0.42, amp=0.55, pan=p, bright=0.62)
    l, r = add_mono_stereo_reverb(l, r, wet=0.30)
    normalize_and_write_wav("gate_complete.wav", l, r, peak_db=-1.5)

    # 10. Coin Fly — crisp tiny metallic glint
    l, r = make_buf(0.20)
    add_marimba_bell(l, r, 0.0, 1760.0, 0.14, amp=0.55, pan=-0.12, bright=0.90)
    add_marimba_bell(l, r, 0.028, 2349.32, 0.14, amp=0.40, pan=0.12, bright=0.92)
    l, r = add_mono_stereo_reverb(l, r, wet=0.18)
    normalize_and_write_wav("coin_fly.wav", l, r, peak_db=-2.8)

    # 11. Coin Gain — classic sparkling B5 -> E6 reward chime
    l, r = make_buf(0.45)
    add_marimba_bell(l, r, 0.0, 987.77, 0.22, amp=0.68, pan=-0.16, bright=0.82)
    add_marimba_bell(l, r, 0.072, 1318.51, 0.36, amp=0.78, pan=0.16, bright=0.88)
    add_marimba_bell(l, r, 0.088, 2637.02, 0.26, amp=0.16, pan=0.0, bright=0.95)
    l, r = add_mono_stereo_reverb(l, r, wet=0.25)
    normalize_and_write_wav("coin_gain.wav", l, r, peak_db=-1.8)

    # 12. Chest Pop — warm cork pop + sparkling upward cascade
    l, r = make_buf(0.56)
    add_sine_pitch_sweep(l, r, 0.0, 260.0, 620.0, 0.075, amp=0.68)
    for t_off, f, p in [(0.055, 659.25, -0.3), (0.105, 783.99, -0.1), (0.155, 1046.50, 0.1), (0.205, 1318.51, 0.3), (0.255, 1567.98, 0.0)]:
        add_marimba_bell(l, r, t_off, f, 0.30, amp=0.45, pan=p, bright=0.78)
    l, r = add_mono_stereo_reverb(l, r, wet=0.30)
    normalize_and_write_wav("chest_pop.wav", l, r, peak_db=-1.5)

    # 13. Soft Fail — gentle warm descending Am7 Rhodes-style chord
    l, r = make_buf(0.76)
    for t_off, f, p in [(0.0, 440.0, -0.22), (0.095, 392.0, 0.05), (0.19, 329.63, 0.22), (0.285, 261.63, 0.0)]:
        add_marimba_bell(l, r, t_off, f, 0.44, amp=0.46, pan=p, bright=0.18)
    l, r = add_mono_stereo_reverb(l, r, wet=0.28)
    normalize_and_write_wav("soft_fail.wav", l, r, peak_db=-2.2)

    # 14. Win Fanfare — triumphant 1.9s Cmaj9 studio victory flourish!
    l, r = make_buf(1.90)
    # Warm bass root pad foundation
    add_marimba_bell(l, r, 0.0, 130.81, 1.45, amp=0.34, pan=0.0, bright=0.08)
    add_marimba_bell(l, r, 0.34, 196.00, 1.40, amp=0.28, pan=0.0, bright=0.10)
    # Ascending joyful melody
    melody = [
        (0.00, 523.25, 0.38, -0.28, 0.62),  # C5
        (0.11, 659.25, 0.40, -0.10, 0.62),  # E5
        (0.22, 783.99, 0.42, 0.10, 0.65),   # G5
        (0.36, 1046.50, 1.15, 0.0, 0.85),   # C6
        (0.36, 659.25, 1.10, -0.35, 0.44),  # E5 harmony
        (0.36, 783.99, 1.10, 0.35, 0.44),   # G5 harmony
        (0.36, 1174.66, 1.15, 0.22, 0.30),  # D6 (Maj9 lift)
        (0.54, 1318.51, 1.05, -0.18, 0.36), # E6 shimmer
        (0.68, 1567.98, 1.00, 0.18, 0.28),  # G6 sparkle
    ]
    for t_off, f, dur, p, a in melody:
        add_marimba_bell(l, r, t_off, f, dur, amp=a, pan=p, bright=0.68)
    # Subtle celebration air sweep
    add_filtered_noise(l, r, 0.30, 0.55, 0.13, 1800.0, 5200.0, pan_start=-0.45, pan_end=0.45, seed=91)
    l, r = add_mono_stereo_reverb(l, r, wet=0.34)
    normalize_and_write_wav("win_fanfare.wav", l, r, peak_db=-1.2)


def generate_ambient_music():
    """
    Seamless 32-second looping warm ambient puzzle bed (90 BPM, 12 bars -> 32.0s).
    Cmaj7 -> Am9 -> Fmaj7 -> G6sus4 repeated gently with evolving kalimba arpeggios.
    Uses modular wrap-around indexing so the loop boundary is click-free.
    """
    dur = 32.0
    n = int(dur * SR)
    l = [0.0] * n
    r = [0.0] * n

    chords = [
        # (bass, pad notes, pluck notes)
        (130.81, [246.94, 329.63, 392.00], [523.25, 659.25, 783.99, 987.77]),  # Cmaj7
        (110.00, [246.94, 329.63, 392.00], [493.88, 659.25, 880.00, 987.77]),  # Am9
        (87.31,  [220.00, 261.63, 329.63], [523.25, 659.25, 698.46, 880.00]),  # Fmaj7
        (98.00,  [220.00, 261.63, 329.63], [587.33, 659.25, 783.99, 1046.50]), # G6sus4
    ]

    bar_s = 4.0
    # 8 bars * 4.0s = 32.0s (2 full cycles of the 4-chord progression)
    for bar in range(8):
        chord = chords[bar % 4]
        bass_f, pad_fs, plucks = chord
        t0 = bar * bar_s

        # Soft breathing warm sine pad (wrapped circularly across loop seam)
        pad_len = int((bar_s + 1.2) * SR)
        start_idx = int(t0 * SR)
        for k in range(pad_len):
            idx = (start_idx + k) % n
            u = k / max(1, pad_len - 1)
            t = k / SR
            # Smooth raised-cosine swell
            env = math.sin(math.pi * u) ** 1.35
            s_l = math.sin(2 * math.pi * bass_f * t) * 0.22
            s_r = s_l
            for j, pf in enumerate(pad_fs):
                det = 1.0 + (j - 1) * 0.0018
                w = math.sin(2 * math.pi * pf * det * t + j * 1.1)
                w2 = math.sin(2 * math.pi * pf / det * t + j * 0.4)
                s_l += (w * 0.7 + w2 * 0.3) * 0.075
                s_r += (w * 0.3 + w2 * 0.7) * 0.075
            l[idx] += s_l * env
            r[idx] += s_r * env

        # Gentle kalimba/marimba arpeggio plucks (cycle 2 adds subtle octave harmony)
        rng = random.Random(700 + bar)
        pattern = [0, 2, 1, 3, 2, 0, 3, 1]
        for step in range(8):
            if step in (3, 7) and bar % 2 == 0:
                continue  # Leave airy breathing space
            pf = plucks[pattern[(step + bar) % len(pattern)]]
            if bar >= 4 and step == 4:
                pf *= 2.0  # Gentle sparkle lift in second half
            note_t0 = t0 + step * 0.5 + (rng.random() * 0.015)
            pan = -0.35 + (step % 4) * 0.23
            gl, gr = pan_gains(pan)
            note_len = int(1.35 * SR)
            ns = int(note_t0 * SR)
            amp = 0.095 if pf < 1200 else 0.055
            for k in range(note_len):
                idx = (ns + k) % n
                nt = k / SR
                att = min(1.0, nt / 0.006)
                env = att * math.exp(-nt / 0.48)
                v = (
                    math.sin(2 * math.pi * pf * nt)
                    + 0.22 * math.sin(2 * math.pi * pf * 2.0 * nt) * math.exp(-nt / 0.22)
                ) * env * amp
                l[idx] += v * gl
                r[idx] += v * gr

    # Soft circular stereo reverb pass (wrap seam manually by running reverb on doubled pad? Simple single pass + small crossfade tail works cleanly)
    # Apply gentle circular delay echo for lush floating feel
    d_l = int(0.375 * SR)
    d_r = int(0.500 * SR)
    el = [0.0] * n
    er = [0.0] * n
    for i in range(n):
        el[i] = l[i] + r[(i - d_l) % n] * 0.22
        er[i] = r[i] + l[(i - d_r) % n] * 0.22

    wav_path = os.path.join(OUT_DIR, "_ambient_loop_tmp.wav")
    normalize_and_write_wav("_ambient_loop_tmp.wav", el, er, peak_db=-3.0)

    # Encode compact high-quality stereo OGG Vorbis (q=4 -> ~320-450 KB)
    ogg_path = os.path.join(OUT_DIR, "ambient_loop.ogg")
    subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error",
            "-i", wav_path,
            "-c:a", "libvorbis", "-q:a", "4",
            ogg_path,
        ],
        check=True,
    )
    os.remove(wav_path)
    print(f"wrote {'ambient_loop.ogg':22s} {dur*1000:6.0f} ms  ({os.path.getsize(ogg_path)//1024:3d} KB)")


if __name__ == "__main__":
    # Remove unused legacy spin_tick.wav
    legacy = os.path.join(OUT_DIR, "spin_tick.wav")
    if os.path.exists(legacy):
        os.remove(legacy)
        print("removed unused spin_tick.wav")
    generate_sfx()
    generate_ambient_music()
