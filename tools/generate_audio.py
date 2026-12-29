#!/usr/bin/env python3
"""
ClearLane Studio Audio Pipeline v2 (44.1 kHz Stereo Mastered)
- Layers verified CC0 1.0 Public Domain Kenney foley recordings (optional local cache,
  gracefully falls back to pure synthesis) with warm harmonic marimba/glass-harp synthesis.
- Adds true stereo ping-pong echo delays, offset-prime Schroeder room reverb, subtle
  stereo widening, highpass/lowpass mastering EQ, and soft limiting via ffmpeg/wave.
- Generates all existing SFX + 5 new Phase 2 mechanic SFX + a seamless 48-second
  stereo ambient music loop (ambient_loop.ogg).
"""
import math
import os
import random
import struct
import subprocess
import sys
import wave

SR = 44100
ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT_DIR, "assets", "audio")
os.makedirs(OUT_DIR, exist_ok=True)

DEFAULT_KENNEY_DIR = (
    "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/"
    "8565c9d0-ae73-4993-a255-941cdf76babd/scratch/kenney_cc0"
)
KENNEY_DIR = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("KENNEY_CC0_DIR", DEFAULT_KENNEY_DIR)


def clamp(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if x < lo else (hi if x > hi else x)


def soft_limit(x: float, drive: float = 1.12) -> float:
    return math.tanh(x * drive) / math.tanh(drive)


def make_buf(seconds: float):
    n = max(1, int(round(seconds * SR)))
    return [0.0] * n, [0.0] * n


def pan_gains(pan: float):
    a = (clamp(pan, -1.0, 1.0) + 1.0) * math.pi * 0.25
    return math.cos(a), math.sin(a)


def load_foley(filename: str):
    """Loads a CC0 Kenney .wav/.ogg clip as normalized stereo float arrays at 44.1 kHz."""
    path = os.path.join(KENNEY_DIR, filename)
    if not os.path.isfile(path):
        return None
    tmp_wav = os.path.join(OUT_DIR, f"_tmp_{filename}.wav")
    try:
        subprocess.run(
            [
                "ffmpeg", "-y", "-loglevel", "error",
                "-i", path,
                "-ar", str(SR), "-ac", "2", "-sample_fmt", "s16",
                tmp_wav,
            ],
            check=True,
        )
        with wave.open(tmp_wav, "rb") as w:
            raw = w.readframes(w.getnframes())
        samples = struct.unpack(f"<{len(raw)//2}h", raw)
        fl = [samples[i] / 32768.0 for i in range(0, len(samples), 2)]
        fr = [samples[i + 1] / 32768.0 for i in range(0, len(samples), 2)]
        peak = max((max(abs(a), abs(b)) for a, b in zip(fl, fr)), default=1.0)
        if peak > 1e-4:
            inv = 1.0 / peak
            fl = [x * inv for x in fl]
            fr = [x * inv for x in fr]
        return fl, fr
    except Exception as exc:
        print(f"warn: skipping foley {filename}: {exc}")
        return None
    finally:
        if os.path.exists(tmp_wav):
            os.remove(tmp_wav)


def mix_foley(left, right, foley, start_s: float = 0.0, amp: float = 0.45, pan: float = 0.0, speed: float = 1.0):
    """Overlays a loaded foley clip with optional pitch/speed shift and stereo pan."""
    if foley is None:
        return
    fl, fr = foley
    src_n = len(fl)
    i0 = int(start_s * SR)
    n = len(left)
    gl, gr = pan_gains(pan)
    # Center-preserved blend so stereo recordings keep their width while shifting toward pan
    out_pos = 0
    src_pos = 0.0
    while src_pos < src_n - 1 and i0 + out_pos < n:
        si = int(src_pos)
        frac = src_pos - si
        sl = fl[si] * (1.0 - frac) + fl[si + 1] * frac
        sr = fr[si] * (1.0 - frac) + fr[si + 1] * frac
        mid = (sl + sr) * 0.5
        side = (sl - sr) * 0.5
        left[i0 + out_pos] += (mid * gl * 1.414 + side) * amp
        right[i0 + out_pos] += (mid * gr * 1.414 - side) * amp
        src_pos += speed
        out_pos += 1


def add_stereo_ping_pong_echo(left, right, delay_ms_l: float = 95.0, delay_ms_r: float = 142.0, feedback: float = 0.34, wet: float = 0.28, damp: float = 0.65):
    """True stereo ping-pong echo bouncing reflections gently between Left and Right speakers."""
    n = len(left)
    dl = max(1, int(delay_ms_l * 0.001 * SR))
    dr = max(1, int(delay_ms_r * 0.001 * SR))
    buf_l = [0.0] * n
    buf_r = [0.0] * n
    lp_l = 0.0
    lp_r = 0.0
    for i in range(n):
        prev_r = buf_r[i - dr] if i >= dr else 0.0
        prev_l = buf_l[i - dl] if i >= dl else 0.0
        lp_l = lp_l * (1.0 - damp) + prev_r * damp
        lp_r = lp_r * (1.0 - damp) + prev_l * damp
        buf_l[i] = left[i] + lp_l * feedback
        buf_r[i] = right[i] + lp_r * feedback
    out_l = [left[i] + buf_l[i] * wet - left[i] * wet * 0.35 for i in range(n)]
    out_r = [right[i] + buf_r[i] * wet - right[i] * wet * 0.35 for i in range(n)]
    return out_l, out_r


def add_stereo_reverb(left, right, wet: float = 0.24, width: float = 1.25):
    """Offset-prime Schroeder comb reverb with low-pass air damping and subtle M/S width."""
    n = len(left)
    out_l = list(left)
    out_r = list(right)
    delays_l = [int(0.0297 * SR), int(0.0411 * SR), int(0.0593 * SR), int(0.0719 * SR)]
    delays_r = [int(0.0323 * SR), int(0.0449 * SR), int(0.0641 * SR), int(0.0787 * SR)]
    gains = [0.48, 0.40, 0.32, 0.24]
    for ch_in, ch_out, delays in ((left, out_l, delays_l), (right, out_r, delays_r)):
        for d, g in zip(delays, gains):
            if d >= n:
                continue
            buf = [0.0] * n
            lp = 0.0
            for i in range(n):
                prev = buf[i - d] if i >= d else 0.0
                lp = lp * 0.32 + prev * 0.68
                buf[i] = ch_in[i] + g * lp
            scale = wet / len(delays)
            for i in range(n):
                ch_out[i] += buf[i] * scale
    # Subtle mid/side stereo widening
    w_clamped = clamp(width, 0.8, 1.65)
    for i in range(n):
        mid = (out_l[i] + out_r[i]) * 0.5
        side = (out_l[i] - out_r[i]) * 0.5 * w_clamped
        out_l[i] = mid + side
        out_r[i] = mid - side
    return out_l, out_r


def add_marimba_bell(left, right, start_s: float, freq: float, dur_s: float, amp: float = 0.7, pan: float = 0.0, bright: float = 0.35):
    n = len(left)
    i0 = int(start_s * SR)
    length = int(dur_s * SR)
    gl, gr = pan_gains(pan)
    rng = random.Random(int(freq * 100) + i0)
    attack = max(1, int(0.0026 * SR))
    for k in range(length):
        idx = i0 + k
        if idx >= n:
            break
        t = k / SR
        att = (k / attack) if k < attack else 1.0
        e1 = math.exp(-t / (dur_s * 0.44))
        e2 = math.exp(-t / (dur_s * 0.25))
        e3 = math.exp(-t / (dur_s * 0.14))
        s = (
            math.sin(2 * math.pi * freq * t) * e1
            + math.sin(2 * math.pi * freq * 2.0 * t + 0.18) * e2 * (0.28 + 0.16 * bright)
            + math.sin(2 * math.pi * freq * 3.0 * t + 0.65) * e3 * (0.12 * bright)
            + math.sin(2 * math.pi * freq * 3.99 * t) * math.exp(-t / (dur_s * 0.09)) * (0.06 * bright)
        )
        if t < 0.006:
            s += (rng.random() * 2.0 - 1.0) * math.exp(-t / 0.0016) * 0.10
        val = s * att * amp
        left[idx] += val * gl
        right[idx] += val * gr


def add_sine_pitch_sweep(left, right, start_s: float, f0: float, f1: float, dur_s: float, amp: float = 0.5, pan_start: float = 0.0, pan_end: float = None):
    n = len(left)
    i0 = int(start_s * SR)
    length = int(dur_s * SR)
    pe = pan_start if pan_end is None else pan_end
    phase = 0.0
    for k in range(length):
        idx = i0 + k
        if idx >= n:
            break
        u = k / max(1, length - 1)
        freq = f0 * ((f1 / f0) ** u)
        phase += 2 * math.pi * freq / SR
        env = (math.sin(math.pi * u) ** 0.72) * math.exp(-u * 1.45)
        gl, gr = pan_gains(pan_start + (pe - pan_start) * u)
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
        env = math.sin(math.pi * u) ** 0.78
        gl, gr = pan_gains(pan_start + (pan_end - pan_start) * u)
        v = hp * env * amp
        left[idx] += v * gl
        right[idx] += v * gr


def normalize_and_write_wav(filename: str, left, right, peak_db: float = -1.2, highpass_hz: int = 35):
    peak = max((max(abs(l), abs(r)) for l, r in zip(left, right)), default=1e-6)
    peak = max(peak, 1e-6)
    target = 10.0 ** (peak_db / 20.0)
    scale = target / peak
    n = len(left)
    fade_out = min(int(0.008 * SR), n // 6)
    fade_in = min(int(0.0015 * SR), n // 12)
    frames = bytearray(n * 4)
    for i in range(n):
        env = 1.0
        if i < fade_in:
            env = i / max(1, fade_in)
        elif i >= n - fade_out:
            env = (n - 1 - i) / max(1, fade_out)
        lv = int(clamp(soft_limit(left[i] * scale * env, 1.06), -0.999, 0.999) * 32767.0)
        rv = int(clamp(soft_limit(right[i] * scale * env, 1.06), -0.999, 0.999) * 32767.0)
        struct.pack_into("<hh", frames, i * 4, lv, rv)

    tmp_path = os.path.join(OUT_DIR, f"_raw_{filename}")
    path = os.path.join(OUT_DIR, filename)
    with wave.open(tmp_path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)

    # Light mastering pass via ffmpeg: sub-rumble highpass + gentle limiter
    subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error",
            "-i", tmp_path,
            "-af", f"highpass=f={highpass_hz},alimiter=limit=0.92:level=false",
            "-ar", str(SR), "-ac", "2", "-sample_fmt", "s16",
            path,
        ],
        check=True,
    )
    os.remove(tmp_path)
    print(f"wrote {filename:22s} {n/SR*1000:6.0f} ms  ({os.path.getsize(path)//1024:3d} KB)")


def generate_sfx():
    print(f"Kenney CC0 foley dir: {KENNEY_DIR} (exists={os.path.isdir(KENNEY_DIR)})")
    f_click2 = load_foley("click_002.wav")
    f_click4 = load_foley("click_004.wav")
    f_drop2 = load_foley("drop_002.wav")
    f_err4 = load_foley("error_004.wav")
    f_glass2 = load_foley("glass_002.wav")
    f_glass4 = load_foley("glass_004.wav")
    f_conf2 = load_foley("confirmation_002.wav")
    f_conf3 = load_foley("confirmation_003.wav")
    f_conf4 = load_foley("confirmation_004.wav")
    f_open2 = load_foley("open_002.wav")
    f_bong1 = load_foley("bong_001.wav")
    f_pluck1 = load_foley("pluck_001.wav")
    f_tick2 = load_foley("tick_002.wav")
    f_imp_glass = load_foley("impactGlass_heavy_002.ogg")
    f_imp_mine = load_foley("impactMining_001.ogg")
    f_imp_plate = load_foley("impactPlate_heavy_001.ogg")
    f_imp_metal = load_foley("impactMetal_light_002.ogg")
    f_slide2 = load_foley("card-slide-2.ogg")
    f_chip_lay = load_foley("chip-lay-2.ogg")
    f_chips_col = load_foley("chips-collide-1.ogg")
    f_pack_open = load_foley("cards-pack-open-1.ogg")
    f_pizzi = load_foley("jingles_PIZZI02.ogg")

    # 1. UI Click — tactile studio switch + subtle ceramic tone
    l, r = make_buf(0.11)
    mix_foley(l, r, f_click2, amp=0.58, speed=1.08)
    add_marimba_bell(l, r, 0.0, 980.0, 0.05, amp=0.28, bright=0.32)
    l, r = add_stereo_reverb(l, r, wet=0.12, width=1.08)
    normalize_and_write_wav("ui_click.wav", l, r, peak_db=-3.8)

    # 2. Tap Launch — crisp snap + real card slide + L->R airy sweep
    l, r = make_buf(0.28)
    mix_foley(l, r, f_click4, amp=0.44, pan=-0.12, speed=1.10)
    mix_foley(l, r, f_slide2, start_s=0.008, amp=0.48, pan=0.08, speed=1.05)
    add_sine_pitch_sweep(l, r, 0.0, 420.0, 960.0, 0.11, amp=0.28, pan_start=-0.35, pan_end=0.35)
    add_filtered_noise(l, r, 0.01, 0.18, 0.34, 950.0, 3600.0, pan_start=-0.45, pan_end=0.45, seed=11)
    l, r = add_stereo_reverb(l, r, wet=0.18, width=1.22)
    normalize_and_write_wav("tap_launch.wav", l, r, peak_db=-2.2)

    # 3. Dock Park — soft weighted cushion + woody settle
    l, r = make_buf(0.24)
    mix_foley(l, r, f_drop2, amp=0.54, speed=1.0)
    add_sine_pitch_sweep(l, r, 0.0, 270.0, 118.0, 0.095, amp=0.48)
    add_marimba_bell(l, r, 0.016, 392.0, 0.12, amp=0.24, bright=0.18)
    l, r = add_stereo_reverb(l, r, wet=0.18, width=1.15)
    normalize_and_write_wav("dock_park.wav", l, r, peak_db=-2.6)

    # 4. Blocked Bonk — tactile double wood knock + subtle error cue
    l, r = make_buf(0.32)
    mix_foley(l, r, f_err4, amp=0.40, pan=-0.12, speed=0.92)
    add_sine_pitch_sweep(l, r, 0.0, 210.0, 100.0, 0.09, amp=0.58, pan_start=-0.22, pan_end=-0.04)
    add_sine_pitch_sweep(l, r, 0.072, 168.0, 86.0, 0.11, amp=0.44, pan_start=0.06, pan_end=0.24)
    l, r = add_stereo_ping_pong_echo(l, r, 85, 128, feedback=0.22, wet=0.18)
    l, r = add_stereo_reverb(l, r, wet=0.18, width=1.2)
    normalize_and_write_wav("blocked_bonk.wav", l, r, peak_db=-2.2)

    # 5. Stone Bump — real dense mining/slate impact + deep room echo
    l, r = make_buf(0.38)
    mix_foley(l, r, f_imp_mine, amp=0.62, speed=0.92)
    mix_foley(l, r, f_imp_plate, start_s=0.004, amp=0.32, speed=0.82)
    add_sine_pitch_sweep(l, r, 0.0, 165.0, 68.0, 0.13, amp=0.54)
    l, r = add_stereo_ping_pong_echo(l, r, 90, 138, feedback=0.26, wet=0.20)
    l, r = add_stereo_reverb(l, r, wet=0.28, width=1.3)
    normalize_and_write_wav("stone_bump.wav", l, r, peak_db=-1.8)

    # 6. Ice Crack — real heavy glass impact + sparkling crystalline ping-pong shatter!
    l, r = make_buf(0.56)
    mix_foley(l, r, f_imp_glass, amp=0.60, pan=-0.12, speed=1.08)
    mix_foley(l, r, f_glass4, start_s=0.015, amp=0.42, pan=0.16, speed=1.18)
    for t_off, freq, p in [(0.004, 2480.0, -0.55), (0.032, 3120.0, 0.52), (0.064, 2790.0, -0.32), (0.095, 3760.0, 0.36)]:
        add_marimba_bell(l, r, t_off, freq, 0.19, amp=0.22, pan=p, bright=0.88)
    l, r = add_stereo_ping_pong_echo(l, r, 88, 132, feedback=0.36, wet=0.28)
    l, r = add_stereo_reverb(l, r, wet=0.30, width=1.42)
    normalize_and_write_wav("ice_crack.wav", l, r, peak_db=-1.8)

    # 7. Mystery Reveal — airy shimmer + magic harp triad + stereo L<->R echo sweep!
    l, r = make_buf(0.78)
    mix_foley(l, r, f_glass2, amp=0.38, pan=-0.28, speed=1.12)
    mix_foley(l, r, f_conf3, start_s=0.03, amp=0.32, pan=0.24, speed=1.02)
    add_marimba_bell(l, r, 0.0, 659.25, 0.38, amp=0.44, pan=-0.45, bright=0.68)
    add_marimba_bell(l, r, 0.065, 987.77, 0.42, amp=0.48, pan=0.42, bright=0.76)
    add_marimba_bell(l, r, 0.135, 1318.51, 0.40, amp=0.36, pan=0.0, bright=0.86)
    add_filtered_noise(l, r, 0.01, 0.32, 0.18, 2400.0, 6800.0, pan_start=-0.65, pan_end=0.65, seed=51)
    l, r = add_stereo_ping_pong_echo(l, r, 108, 162, feedback=0.40, wet=0.34)
    l, r = add_stereo_reverb(l, r, wet=0.34, width=1.45)
    normalize_and_write_wav("mystery_reveal.wav", l, r, peak_db=-1.8)

    # 8. Ascending C-major pentatonic chimes (chime_1..chime_8) with speaker ping-pong echo!
    pent = [523.25, 587.33, 659.25, 783.99, 880.00, 1046.50, 1174.66, 1318.51]
    for i, f in enumerate(pent, start=1):
        l, r = make_buf(0.68)
        pan = -0.42 + (i - 1) * (0.84 / 7.0)
        mix_foley(l, r, f_pluck1, amp=0.20, pan=pan * 0.7, speed=0.85 + i * 0.08)
        add_marimba_bell(l, r, 0.0, f, 0.42, amp=0.68, pan=pan, bright=0.45 + i * 0.05)
        add_marimba_bell(l, r, 0.010, f * 2.0, 0.25, amp=0.14, pan=-pan * 0.65, bright=0.80)
        l, r = add_stereo_ping_pong_echo(l, r, 92, 138, feedback=0.32, wet=0.26)
        l, r = add_stereo_reverb(l, r, wet=0.28, width=1.35)
        normalize_and_write_wav(f"chime_{i}.wav", l, r, peak_db=-1.8)

    # 9. Gate Complete — lush Cmaj9 arpeggio + confirmation chime + wide stereo echo swell
    l, r = make_buf(0.98)
    mix_foley(l, r, f_conf2, amp=0.36, speed=1.0)
    notes = [(0.0, 523.25, -0.55), (0.065, 659.25, -0.18), (0.13, 783.99, 0.20), (0.195, 1046.50, 0.55)]
    for t_off, f, p in notes:
        add_marimba_bell(l, r, t_off, f, 0.48, amp=0.48, pan=p, bright=0.66)
    l, r = add_stereo_ping_pong_echo(l, r, 115, 172, feedback=0.38, wet=0.32)
    l, r = add_stereo_reverb(l, r, wet=0.34, width=1.45)
    normalize_and_write_wav("gate_complete.wav", l, r, peak_db=-1.4)

    # 10. Coin Fly — real casino chip glint + sparkle bell
    l, r = make_buf(0.28)
    mix_foley(l, r, f_chips_col, amp=0.48, pan=-0.18, speed=1.18)
    add_marimba_bell(l, r, 0.0, 1760.0, 0.14, amp=0.40, pan=-0.22, bright=0.92)
    add_marimba_bell(l, r, 0.028, 2349.32, 0.15, amp=0.30, pan=0.22, bright=0.95)
    l, r = add_stereo_reverb(l, r, wet=0.20, width=1.25)
    normalize_and_write_wav("coin_fly.wav", l, r, peak_db=-2.8)

    # 11. Coin Gain — real chip clink + wide B5->E6 reward bell + echo
    l, r = make_buf(0.64)
    mix_foley(l, r, f_chip_lay, amp=0.46, pan=-0.14, speed=1.12)
    add_marimba_bell(l, r, 0.0, 987.77, 0.24, amp=0.58, pan=-0.34, bright=0.84)
    add_marimba_bell(l, r, 0.072, 1318.51, 0.40, amp=0.66, pan=0.34, bright=0.90)
    add_marimba_bell(l, r, 0.092, 2637.02, 0.28, amp=0.14, pan=0.0, bright=0.96)
    l, r = add_stereo_ping_pong_echo(l, r, 98, 148, feedback=0.30, wet=0.26)
    l, r = add_stereo_reverb(l, r, wet=0.28, width=1.35)
    normalize_and_write_wav("coin_gain.wav", l, r, peak_db=-1.8)

    # 12. Chest Pop — real pack open + ascending stereo treasure cascade
    l, r = make_buf(0.86)
    mix_foley(l, r, f_open2, amp=0.42, speed=1.05)
    mix_foley(l, r, f_pack_open, start_s=0.02, amp=0.38, speed=1.08)
    add_sine_pitch_sweep(l, r, 0.0, 260.0, 660.0, 0.08, amp=0.48)
    for t_off, f, p in [(0.055, 659.25, -0.55), (0.105, 783.99, -0.25), (0.155, 1046.50, 0.12), (0.205, 1318.51, 0.45), (0.255, 1567.98, 0.0)]:
        add_marimba_bell(l, r, t_off, f, 0.34, amp=0.42, pan=p, bright=0.80)
    l, r = add_stereo_ping_pong_echo(l, r, 105, 158, feedback=0.36, wet=0.30)
    l, r = add_stereo_reverb(l, r, wet=0.32, width=1.42)
    normalize_and_write_wav("chest_pop.wav", l, r, peak_db=-1.4)

    # 13. Soft Fail — warm gentle descending Am7 pad + soft bong echo
    l, r = make_buf(1.05)
    mix_foley(l, r, f_bong1, amp=0.34, speed=0.78)
    for t_off, f, p in [(0.0, 440.0, -0.36), (0.10, 392.0, 0.08), (0.20, 329.63, 0.36), (0.31, 261.63, 0.0)]:
        add_marimba_bell(l, r, t_off, f, 0.50, amp=0.42, pan=p, bright=0.18)
    l, r = add_stereo_ping_pong_echo(l, r, 135, 202, feedback=0.34, wet=0.28)
    l, r = add_stereo_reverb(l, r, wet=0.34, width=1.35)
    normalize_and_write_wav("soft_fail.wav", l, r, peak_db=-2.2)

    # 14. Win Fanfare — triumphant 2.45s Cmaj9 studio celebration with Kenney pizzicato + wide L<->R echo!
    l, r = make_buf(2.45)
    mix_foley(l, r, f_pizzi, start_s=0.0, amp=0.32, speed=1.0)
    mix_foley(l, r, f_conf4, start_s=0.34, amp=0.28, speed=1.0)
    add_marimba_bell(l, r, 0.0, 130.81, 1.75, amp=0.34, pan=0.0, bright=0.10)
    add_marimba_bell(l, r, 0.34, 196.00, 1.65, amp=0.28, pan=0.0, bright=0.12)
    melody = [
        (0.00, 523.25, 0.42, -0.55, 0.56),
        (0.11, 659.25, 0.44, -0.22, 0.58),
        (0.22, 783.99, 0.46, 0.22, 0.62),
        (0.36, 1046.50, 1.35, 0.0, 0.78),
        (0.36, 659.25, 1.25, -0.60, 0.40),
        (0.36, 783.99, 1.25, 0.60, 0.40),
        (0.36, 1174.66, 1.30, 0.34, 0.28),
        (0.55, 1318.51, 1.20, -0.38, 0.32),
        (0.70, 1567.98, 1.15, 0.38, 0.28),
    ]
    for t_off, f, dur, p, a in melody:
        add_marimba_bell(l, r, t_off, f, dur, amp=a, pan=p, bright=0.72)
    add_filtered_noise(l, r, 0.28, 0.65, 0.14, 1600.0, 6200.0, pan_start=-0.78, pan_end=0.78, seed=91)
    l, r = add_stereo_ping_pong_echo(l, r, 145, 218, feedback=0.40, wet=0.34)
    l, r = add_stereo_reverb(l, r, wet=0.38, width=1.50)
    normalize_and_write_wav("win_fanfare.wav", l, r, peak_db=-1.0)

    # 15. Phase 2 — Key Unlock: crisp metallic latch + sparkling golden triad echo
    l, r = make_buf(0.62)
    mix_foley(l, r, f_imp_metal, amp=0.52, pan=-0.16, speed=1.18)
    mix_foley(l, r, f_conf3, start_s=0.04, amp=0.28, pan=0.18, speed=1.10)
    add_marimba_bell(l, r, 0.04, 880.0, 0.28, amp=0.44, pan=-0.3, bright=0.86)
    add_marimba_bell(l, r, 0.10, 1318.51, 0.34, amp=0.46, pan=0.3, bright=0.90)
    l, r = add_stereo_ping_pong_echo(l, r, 95, 142, feedback=0.34, wet=0.28)
    l, r = add_stereo_reverb(l, r, wet=0.28, width=1.35)
    normalize_and_write_wav("key_unlock.wav", l, r, peak_db=-1.8)

    # 16. Phase 2 — Portal Warp: sweeping dimensional stereo whoosh L->R + shimmering ring
    l, r = make_buf(0.72)
    add_sine_pitch_sweep(l, r, 0.0, 260.0, 1180.0, 0.24, amp=0.46, pan_start=-0.80, pan_end=0.20)
    add_sine_pitch_sweep(l, r, 0.14, 1240.0, 340.0, 0.28, amp=0.40, pan_start=-0.20, pan_end=0.82)
    add_filtered_noise(l, r, 0.0, 0.42, 0.30, 500.0, 4800.0, pan_start=-0.85, pan_end=0.85, seed=77)
    add_marimba_bell(l, r, 0.08, 1046.50, 0.40, amp=0.26, pan=0.15, bright=0.92)
    l, r = add_stereo_ping_pong_echo(l, r, 102, 154, feedback=0.42, wet=0.34)
    l, r = add_stereo_reverb(l, r, wet=0.34, width=1.50)
    normalize_and_write_wav("portal_warp.wav", l, r, peak_db=-1.8)

    # 17. Phase 2 — Bomb Tick: crisp subtle clock pulse
    l, r = make_buf(0.14)
    mix_foley(l, r, f_tick2, amp=0.58, speed=1.08)
    add_marimba_bell(l, r, 0.0, 1180.0, 0.04, amp=0.24, bright=0.55)
    l, r = add_stereo_reverb(l, r, wet=0.16, width=1.12)
    normalize_and_write_wav("bomb_tick.wav", l, r, peak_db=-3.0)

    # 18. Phase 2 — Bomb Explode: punchy warm sub-boom + filtered burst + wide echo (non-harsh)
    l, r = make_buf(0.95)
    mix_foley(l, r, f_imp_plate, amp=0.52, speed=0.62)
    add_sine_pitch_sweep(l, r, 0.0, 180.0, 38.0, 0.46, amp=0.88)
    add_filtered_noise(l, r, 0.0, 0.55, 0.62, 1800.0, 180.0, pan_start=-0.35, pan_end=0.35, seed=108)
    l, r = add_stereo_ping_pong_echo(l, r, 125, 188, feedback=0.36, wet=0.28)
    l, r = add_stereo_reverb(l, r, wet=0.36, width=1.45)
    normalize_and_write_wav("bomb_explode.wav", l, r, peak_db=-1.2)

    # 19. Phase 2 — Dual Gate: wide harmonized double-gate chord sweeping stereo
    l, r = make_buf(0.88)
    mix_foley(l, r, f_conf2, amp=0.32, pan=-0.35, speed=1.0)
    mix_foley(l, r, f_conf3, start_s=0.04, amp=0.32, pan=0.35, speed=1.0)
    add_marimba_bell(l, r, 0.0, 523.25, 0.52, amp=0.44, pan=-0.62, bright=0.64)
    add_marimba_bell(l, r, 0.0, 659.25, 0.52, amp=0.44, pan=0.62, bright=0.64)
    add_marimba_bell(l, r, 0.09, 783.99, 0.50, amp=0.40, pan=-0.28, bright=0.72)
    add_marimba_bell(l, r, 0.09, 1046.50, 0.50, amp=0.40, pan=0.28, bright=0.78)
    l, r = add_stereo_ping_pong_echo(l, r, 112, 168, feedback=0.36, wet=0.30)
    l, r = add_stereo_reverb(l, r, wet=0.34, width=1.48)
    normalize_and_write_wav("dual_gate.wav", l, r, peak_db=-1.4)


def generate_ambient_music():
    """
    Seamless 48-second evolved stereo ambient puzzle bed (12 bars * 4.0s).
    Warm breathing Rhodes/pad chords + stereo ping-pong kalimba/celesta arpeggios
    + subtle evolving high sparkle harmonics so loops stay soothing, wide, and fresh.
    """
    dur = 48.0
    n = int(dur * SR)
    l = [0.0] * n
    r = [0.0] * n

    chords = [
        (130.81, [246.94, 329.63, 392.00], [523.25, 659.25, 783.99, 987.77]),  # Cmaj7
        (110.00, [246.94, 329.63, 392.00], [493.88, 659.25, 880.00, 987.77]),  # Am9
        (87.31,  [220.00, 261.63, 329.63], [523.25, 659.25, 698.46, 880.00]),  # Fmaj7
        (98.00,  [220.00, 261.63, 329.63], [587.33, 659.25, 783.99, 1046.50]), # G6sus4
    ]

    bar_s = 4.0
    for bar in range(12):
        chord = chords[bar % 4]
        bass_f, pad_fs, plucks = chord
        t0 = bar * bar_s

        # Soft breathing stereo pad wrapped circularly across loop seam
        pad_len = int((bar_s + 1.4) * SR)
        start_idx = int(t0 * SR)
        for k in range(pad_len):
            idx = (start_idx + k) % n
            u = k / max(1, pad_len - 1)
            t = k / SR
            env = math.sin(math.pi * u) ** 1.32
            # Gentle slow stereo chorus pan motion
            lfo = 0.5 + 0.5 * math.sin(2 * math.pi * (t0 + t) / 16.0)
            s_l = math.sin(2 * math.pi * bass_f * t) * 0.21
            s_r = s_l
            for j, pf in enumerate(pad_fs):
                det = 1.0 + (j - 1) * 0.0020
                w1 = math.sin(2 * math.pi * pf * det * t + j * 1.1)
                w2 = math.sin(2 * math.pi * pf / det * t + j * 0.5)
                s_l += (w1 * (0.65 + 0.15 * lfo) + w2 * (0.35 - 0.15 * lfo)) * 0.072
                s_r += (w1 * (0.35 - 0.15 * lfo) + w2 * (0.65 + 0.15 * lfo)) * 0.072
            l[idx] += s_l * env
            r[idx] += s_r * env

        # Evolving kalimba/celesta arpeggio drifting smoothly across L<->R speakers
        rng = random.Random(900 + bar)
        pattern = [0, 2, 1, 3, 2, 0, 3, 1]
        for step in range(8):
            if bar < 4 and step in (3, 7) and bar % 2 == 0:
                continue
            if bar >= 8 and step == 7:
                continue  # Breath before next cycle
            pf = plucks[pattern[(step + bar) % len(pattern)]]
            if bar >= 4 and step in (4, 6):
                pf *= 2.0  # Gentle celesta octave shimmer in cycle 2 & 3
            note_t0 = t0 + step * 0.5 + rng.random() * 0.018
            # Smooth L <-> R pendulum panning across the bar
            pan = math.sin((bar * 8 + step) * 0.42) * 0.68
            gl, gr = pan_gains(pan)
            note_len = int(1.55 * SR)
            ns = int(note_t0 * SR)
            amp = 0.095 if pf < 1200 else 0.052
            for k in range(note_len):
                idx = (ns + k) % n
                nt = k / SR
                att = min(1.0, nt / 0.006)
                env = att * math.exp(-nt / 0.56)
                v = (
                    math.sin(2 * math.pi * pf * nt)
                    + 0.24 * math.sin(2 * math.pi * pf * 2.0 * nt) * math.exp(-nt / 0.24)
                    + 0.06 * math.sin(2 * math.pi * pf * 3.0 * nt) * math.exp(-nt / 0.12)
                ) * env * amp
                l[idx] += v * gl
                r[idx] += v * gr

    # Circular stereo ping-pong delay (375 ms / 500 ms + secondary 750 ms echo!)
    d1, d2, d3 = int(0.375 * SR), int(0.500 * SR), int(0.750 * SR)
    el = [0.0] * n
    er = [0.0] * n
    for i in range(n):
        el[i] = l[i] + r[(i - d1) % n] * 0.24 + l[(i - d3) % n] * 0.12
        er[i] = r[i] + l[(i - d2) % n] * 0.24 + r[(i - d3) % n] * 0.12

    tmp_wav = os.path.join(OUT_DIR, "_ambient_loop_tmp.wav")
    normalize_and_write_wav("_ambient_loop_tmp.wav", el, er, peak_db=-3.0, highpass_hz=30)

    ogg_path = os.path.join(OUT_DIR, "ambient_loop.ogg")
    subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error",
            "-i", tmp_wav,
            "-af", "extrastereo=m=1.35",
            "-c:a", "libvorbis", "-q:a", "4",
            ogg_path,
        ],
        check=True,
    )
    os.remove(tmp_wav)
    print(f"wrote {'ambient_loop.ogg':22s} {dur*1000:6.0f} ms  ({os.path.getsize(ogg_path)//1024:3d} KB)")


if __name__ == "__main__":
    generate_sfx()
    generate_ambient_music()
