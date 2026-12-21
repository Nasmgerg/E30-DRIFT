"""Synthesises the game's sound effects (F6) as seamless WAV loops.

All sounds are generated from scratch here, so they belong to the project
(no third-party licence). Re-run to regenerate:
    python tools/audio/synth_sounds.py <output folder>

Engine: inline-4, four-stroke (the S14 of the E30 M3). One engine cycle is two
crankshaft revolutions with four firings; the loop length is a whole number of
cycles and everything is built in the frequency domain on that length, so the
loops repeat without a click. "on" = throttle (bright, loud), "off" = coasting
(darker, quieter). Tyre squeal: a wobbling tone around 1 kHz plus hiss.
Impact: a short low thump for wall hits.
Each WAV carries a 'smpl' chunk with the loop points, which Godot's importer
reads ("Detect From WAV").
"""
import struct, sys, os
import numpy as np

SR = 44100
RNG = np.random.default_rng(30)   # fixed seed: same files every run


def write_wav(path, x, loop=True):
    x = np.clip(x, -1.0, 1.0)
    pcm = (x * 32767).astype("<i2").tobytes()
    n = len(x)
    fmt = struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt
    if loop:
        # smpl chunk: manufacturer, product, period, unity note, pitch frac, SMPTE fmt/offset, loops, sampler data
        smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, n - 1, 0, 0)   # cue id, type forward, start, end, fraction, play count (0 = infinite)
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    chunks += b"data" + struct.pack("<I", len(pcm)) + pcm
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def formant_gain(f, peaks):
    g = np.zeros_like(f)
    for centre, width, amp in peaks:
        g += amp * np.exp(-0.5 * (np.log(np.maximum(f, 1.0) / centre) / width) ** 2)
    return g


def engine_loop(rpm, on):
    cycle = 120.0 / rpm                     # seconds per engine cycle (2 revolutions)
    n_cycles = max(4, int(round(1.2 / cycle)))
    L = int(round(n_cycles * cycle * SR))
    fc = SR * n_cycles / L                  # exact cycle frequency for this length
    freqs = np.fft.rfftfreq(L, 1.0 / SR)
    spec = np.zeros(len(freqs), complex)
    cutoff = (2600.0 if on else 900.0) + rpm * (0.25 if on else 0.08)
    peaks = [(110, 0.35, 1.0), (420, 0.30, 0.65), (1300, 0.25, 0.35 if on else 0.12)]
    h_max = int(min(9000.0, SR / 2 - 100) / fc)
    for h in range(1, h_max + 1):
        f = h * fc
        if h % 4 == 0:
            weight = 1.0                    # firing frequency and its harmonics
        elif h % 2 == 0:
            weight = 0.35                   # once per revolution
        else:
            weight = 0.18                   # cylinder-to-cylinder imbalance
        a = weight * formant_gain(np.array([f]), peaks)[0] / (1.0 + (f / cutoff) ** 2)
        # spread each harmonic over neighbouring bins: a little roughness, still loop-periodic
        width = 2.0 + 0.012 * f
        k0 = int(f / (SR / L))
        ks = np.arange(max(1, k0 - 12), min(len(freqs), k0 + 13))
        g = np.exp(-0.5 * ((freqs[ks] - f) / width) ** 2)
        spec[ks] += a * g * np.exp(1j * RNG.uniform(0, 2 * np.pi, len(ks)))
    tone = np.fft.irfft(spec, L)
    tone /= np.max(np.abs(tone)) + 1e-9

    # combustion/intake noise, pulsed by the firings
    nspec = np.exp(1j * RNG.uniform(0, 2 * np.pi, len(freqs))) * formant_gain(freqs, [(1800, 0.5, 1.0), (4000, 0.4, 0.5)])
    noise = np.fft.irfft(nspec, L)
    noise /= np.max(np.abs(noise)) + 1e-9
    t = np.arange(L) / SR
    firing = 4 * fc
    pulse = 0.5 + 0.5 * np.cos(2 * np.pi * firing * t)
    pulse = pulse ** 6
    noise *= 0.25 + 0.75 * pulse

    mix = tone * 0.85 + noise * (0.22 if on else 0.08)
    drive = 2.2 if on else 1.3
    mix = np.tanh(mix * drive) / np.tanh(drive)
    level = (0.55 + 0.35 * (rpm / 8000.0)) if on else (0.30 + 0.15 * (rpm / 8000.0))
    return mix / (np.max(np.abs(mix)) + 1e-9) * level


def squeal_loop(seconds=2.0):
    L = int(SR * seconds)
    t = np.arange(L) / SR
    base = 1050.0
    # vibrato with a whole number of periods in the loop
    vib = 0.03 * np.sin(2 * np.pi * 6.0 * t) + 0.015 * np.sin(2 * np.pi * 2.5 * t)
    phase = 2 * np.pi * np.cumsum(base * (1 + vib)) / SR
    # snap the phase so the loop closes
    phase *= np.round(phase[-1] / (2 * np.pi)) * 2 * np.pi / phase[-1]
    tone = 0.6 * np.sin(phase) + 0.25 * np.sin(2 * phase + 0.4) + 0.1 * np.sin(3 * phase + 1.1)
    freqs = np.fft.rfftfreq(L, 1.0 / SR)
    nspec = np.exp(1j * RNG.uniform(0, 2 * np.pi, len(freqs))) * formant_gain(freqs, [(2500, 0.6, 1.0)])
    hiss = np.fft.irfft(nspec, L)
    hiss /= np.max(np.abs(hiss)) + 1e-9
    amp = 0.75 + 0.25 * np.sin(2 * np.pi * 1.5 * t) ** 2
    x = (tone * amp + 0.35 * hiss)
    return x / np.max(np.abs(x)) * 0.7


def impact(seconds=0.6):
    L = int(SR * seconds)
    t = np.arange(L) / SR
    env = np.exp(-t * 9.0)
    thump = np.sin(2 * np.pi * 70 * t * (1 - 0.3 * t)) * env
    freqs = np.fft.rfftfreq(L, 1.0 / SR)
    nspec = np.exp(1j * RNG.uniform(0, 2 * np.pi, len(freqs))) * formant_gain(freqs, [(350, 0.6, 1.0), (1800, 0.5, 0.4)])
    crunch = np.fft.irfft(nspec, L)
    crunch = crunch / (np.max(np.abs(crunch)) + 1e-9) * np.exp(-t * 18.0)
    x = 0.8 * thump + 0.5 * crunch
    fade = np.minimum(1.0, (L - np.arange(L)) / (0.02 * SR))
    return x / np.max(np.abs(x)) * 0.85 * fade


def main(out):
    os.makedirs(out, exist_ok=True)
    for rpm in range(1000, 9000, 1000):
        write_wav(os.path.join(out, f"engine_on_{rpm}.wav"), engine_loop(rpm, True))
        write_wav(os.path.join(out, f"engine_off_{rpm}.wav"), engine_loop(rpm, False))
    write_wav(os.path.join(out, "tyre_squeal.wav"), squeal_loop())
    write_wav(os.path.join(out, "impact.wav"), impact(), loop=False)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "sounds")
