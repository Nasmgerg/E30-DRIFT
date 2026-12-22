"""Turns the SCIBSOUND "BMW M3 E30 Drift" sound mod into loops for the game (F6.1).

The mod (https://www.overtake.gg/downloads/scibsound-bmw_m3_e30_drift-sound-mod.38591/, free download, author SCIBSOUND) is an
FMOD bank for Assetto Corsa. Its files are NOT part of this repository: download it
yourself, then run this from the repo root:

    pip install fsb5 numpy
    python tools/audio/import_scibsound.py path/to/bmw_m3_e30_drift.bank

It writes godot/assets/audio/scibsound/*.wav (git-ignored). When these files exist, the
Settings page offers the "SCIBSOUND E30" engine sound next to the synthesised one.
"""
import sys
import wave
from pathlib import Path

import numpy as np

OUT = Path("godot/assets/audio/scibsound")
# Engine speed of each recording, measured from its firing frequency (rpm / 30).
# "pot" = exhaust. The "b" series is bright (on throttle), the "Insert" series is dull
# (off throttle). The numbers must match the lists in scripts/fx/car_audio.gd.
ON = {k + 1: r for k, r in enumerate([1555, 1860, 2090, 2385, 2630, 2880, 3155, 3440,
                                      3705, 4040, 4305, 4685, 5010, 5400, 5645, 5930])}
OFF = {k + 3: r for k, r in enumerate([790, 950, 1155, 1380, 1620, 1920, 2260, 2650,
                                       3110, 3585, 4105, 4660, 5230, 5770, 6300, 6850])}
POPS = ["E60 pet2", "E60 pet3", "E60 pet5"]


def read_bank(path):
    import fsb5
    data = Path(path).read_bytes()
    bank = fsb5.FSB5(data[data.index(b"FSB5"):])
    out = {}
    for s in bank.samples:
        a = np.frombuffer(s.data[:len(s.data) // 2 * 2], "<i2").astype(np.float64) / 32768
        a = a[:len(a) // s.channels * s.channels].reshape(-1, s.channels)[:s.samples]
        out[s.name] = (s.frequency, a.mean(axis=1))
    return out


def seamless(x, rate, seconds):
    """Cuts a loop: finds the length where the wave repeats best, then crossfades."""
    w = int(0.12 * rate)
    hi = min(int(seconds * rate), len(x) - w - 1)
    lo = int(hi * 0.8)
    head = x[:w] - x[:w].mean()
    part = x[lo:hi + w]
    n = 1 << int(np.ceil(np.log2(len(part) + w)))
    corr = np.fft.irfft(np.fft.rfft(part, n) * np.conj(np.fft.rfft(head, n)), n)[:hi - lo]
    c = np.cumsum(np.r_[0.0, part ** 2])
    norm = np.sqrt((c[w:w + hi - lo] - c[:hi - lo]) * (head ** 2).sum()) + 1e-9
    k = int(np.argmax(corr / norm))
    rho = float(np.clip((corr / norm)[k], 0.0, 1.0))
    length = lo + k
    t = np.linspace(0.0, 1.0, w)
    fade_in, fade_out = t, 1.0 - t
    gain = 1.0 / np.sqrt(fade_in ** 2 + fade_out ** 2 + 2 * rho * fade_in * fade_out)   # keeps the level even
    loop = x[:length].copy()
    loop[:w] = (x[:w] * fade_in + x[length:length + w] * fade_out) * gain
    return loop, rho


def save(name, x, rate, rms_db=None, peak=0.95):
    x = x - x.mean()
    if rms_db is not None:
        x = x * 10 ** (rms_db / 20) / np.sqrt((x ** 2).mean())
    top = np.abs(x).max()
    if top > peak:
        x = x * peak / top
    with wave.open(str(OUT / (name + ".wav")), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(rate)
        f.writeframes((x * 32767).round().astype("<i2").tobytes())


def main():
    s = read_bank(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    for kind, table, pattern, base in [("on", ON, "E30dr_pot_%02db", -13.0), ("off", OFF, "V6-12_4_E30dr_pot_Insert %d", -19.5)]:
        for k, rpm in table.items():
            rate, x = s[pattern % k]
            loop, rho = seamless(x, rate, 2.5)
            save("engine_%s_%d" % (kind, rpm), loop, rate, base + 4.0 * (rpm - 800) / 6000)
            print("%s %d rpm: %.2f s, match at the seam %.2f" % (kind, rpm, len(loop) / rate, rho))
    rate, x = s["Skid"]
    loop, rho = seamless(x, rate, 3.0)
    save("tyre_squeal", loop, rate, -12.0)
    print("tyre squeal: match at the seam %.2f" % rho)
    for k, name in enumerate(POPS):
        rate, x = s[name]
        save("pop_%d" % (k + 1), x, rate, None, 0.9)


if __name__ == "__main__":
    main()
