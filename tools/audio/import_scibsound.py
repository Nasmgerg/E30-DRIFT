"""Turns the SCIBSOUND "BMW M3 E30 Drift" sound mod into loops for the game (F6.1).

The mod (https://www.overtake.gg/downloads/scibsound-bmw_m3_e30_drift-sound-mod.38591/, free download, author SCIBSOUND) is an
FMOD bank for Assetto Corsa. Its files are NOT part of this repository: download it
yourself, then run this from the repo root:

    pip install fsb5 numpy
    python tools/audio/import_scibsound.py path/to/bmw_m3_e30_drift.bank

The bank does not hold finished engine sounds. Its events mix up to eight layers (intake,
exhaust, reverb; on and off throttle), each with its own volume curves and EQ. This
script reads that recipe from the bank and renders it at fixed engine speeds, once with
full throttle and once with none, as seen from behind the car (ext) and from the
driver's seat (int), plus the soft exhaust pops of the lift-off layer.

It writes godot/assets/audio/scibsound/*.wav (git-ignored). When these files exist, the
Settings page offers the "SCIBSOUND E30" engine sound next to the synthesised one. For a
build to give away, let the editor import them once, then run

    Godot --headless --path godot -s res://tools/pack_sounds.gd

which puts them into one encrypted file. The export contains only that file: the author
allows the sounds in the game, but not as files that are easy to take out.
"""
import re
import struct
import sys
import wave
from pathlib import Path

import numpy as np

OUT = Path("godot/assets/audio/scibsound")
RATE = 44100
# Engine speeds of the loops; must match PACKS in scripts/fx/car_audio.gd.
RPMS = [750, 1000, 1300, 1650, 2050, 2500, 3000, 3500, 4000, 4500, 5000, 5500, 6000, 6500, 7000, 7500, 8000]
LOOP_SECONDS = 2.5
CONE_BEHIND = 10.0   # "Event Cone Angle": 0 = behind the car (exhaust), 180 = in front (intake)
# Loudness of the loops (dB, weighted) at the lowest and the highest speed. The mod spans
# about 27 dB, far too much for a game on speakers; the timbre is not touched. Lifting off
# keeps the mod's distance, about 15 dB below full throttle: any closer and the low tone
# of the coasting engine hums through everything and covers the pops.
LEVEL_ON = (-24.0, -17.0)
LEVEL_OFF = (-40.0, -32.0)
# Idling and coasting recordings are little more than one low tone (100-200 Hz), which
# sounds like a transformer. No tone may hold more than this share of the energy (dB).
HUM_LIMIT = -12.0

LOWPASS, HIGHPASS, PARAM_EQ, THREE_EQ = 3, 5, 12, 28


class Bank:
    """The parts of an FMOD Studio bank needed to replay the engine events."""

    def __init__(self, path):
        import fsb5
        self.d = Path(path).read_bytes()
        self.end = self.d.index(b"FSB5")
        self.nodes = []
        self._walk(0, self.end, 0)
        self.wave = {}
        for s in fsb5.FSB5(self.d[self.end:]).samples:
            a = np.frombuffer(s.data[:len(s.data) // 2 * 2], "<i2").astype(np.float64) / 32768
            a = a[:len(a) // s.channels * s.channels].reshape(-1, s.channels)[:s.samples]
            self.wave[s.name] = (s.frequency, a if a.shape[1] == 2 else np.repeat(a, 2, axis=1))
        self.names = list(self.wave)
        self._read()

    def _walk(self, p, e, depth):
        while p + 8 <= e:
            tag, n = self.d[p:p + 4], struct.unpack_from("<I", self.d, p + 4)[0]
            if tag in (b"LIST", b"RIFF"):
                self.nodes.append((depth, self.d[p + 8:p + 12].decode("latin1"), p, n))
                self._walk(p + 12, min(p + 8 + n, e), depth + 1)
            else:
                self.nodes.append((depth, tag.decode("latin1"), p + 8, n))
            p += 8 + n + (n & 1)

    def _body(self, node):
        return self.d[node[2]:node[2] + node[3]]

    def _kids(self, i):
        out = []
        for j in range(i + 1, len(self.nodes)):
            if self.nodes[j][0] <= self.nodes[i][0]:
                break
            out.append(self.nodes[j])
        return out

    def _props(self, kids):
        """[(property id, adds dB?, [controller ids])]"""
        out = []
        for k in kids:
            if k[1] == "PROP":
                b = self._body(k)
                ids = [b[o:o + 16] for o in range(len(b) - 15) if b[o:o + 16] in self.curve_of]
                out.append((struct.unpack_from("<I", b)[0], b[6] == 1, ids))
        return out

    def _read(self):
        curves, self.curve_of, wav, params, layouts = {}, {}, {}, {}, []
        for n in self.nodes:
            b = self._body(n)
            if n[1] == "CURV":
                cnt = struct.unpack_from("<H", b, 32)[0] >> 1
                curves[b[:16]] = [struct.unpack_from("<ff", b, 36 + 16 * k) for k in range(cnt)]
            elif n[1] == "WAV ":
                wav[b[:16]] = self.names[struct.unpack_from("<I", b, 22)[0]]
        for n in self.nodes:
            if n[1] == "CTRL":
                b = self._body(n)
                self.curve_of[b[:16]] = curves.get(b[48:64]) or curves.get(b[:16])
        self.instr, self.bus, self.effect, self.multi = {}, {}, {}, {}
        for i, n in enumerate(self.nodes):
            if n[1] not in ("PARM", "PMLO", "WAIT", "MUIT", "GBUS", "MBUS", "BEFF"):
                continue
            kids = self._kids(i)
            b = self._body(kids[0]) if kids else b""
            if n[1] == "PARM":
                params[b[:16]] = re.search(rb"[A-Za-z][A-Za-z0-9_ ]{2,}", b[16:]).group().decode()
            elif n[1] == "PMLO":
                cnt = struct.unpack_from("<H", b, 48)[0] >> 1
                boxes = [(b[52 + 24 * k:68 + 24 * k], *struct.unpack_from("<ff", b, 68 + 24 * k)) for k in range(cnt)]
                ctl = next((self._body(k) for k in kids if k[1] == "CTRO"), b"\0\0")
                cc = struct.unpack_from("<H", ctl)[0] >> 1
                layouts.append((b[:16], b[32:48], boxes, [ctl[4 + 16 * k:20 + 16 * k] for k in range(cc)]))
            elif n[1] == "WAIT":
                inst = self._body(next(k for k in kids if k[1] == "INST"))
                self.instr[b[:16]] = (wav[b[16:32]], struct.unpack_from("<f", inst, 69)[0], inst, self._props(kids))
            elif n[1] == "MUIT":   # picks one of its recordings at random
                pl = self._body(next(k for k in kids if k[1] == "PLST"))
                cnt = struct.unpack_from("<H", pl, 8)[0] >> 1
                inst = self._body(next(k for k in kids if k[1] == "INST"))
                self.multi[b[:16]] = ([pl[12 + 20 * k:28 + 20 * k] for k in range(cnt)], inst, self._props(kids))
            elif n[1] in ("GBUS", "MBUS"):
                self.bus[b[:16]] = (self._body(next(k for k in kids if k[1] == "BUS ")), self._props(kids), b[18:34])
            elif n[1] == "BEFF":
                pm = self._body(next(k for k in kids if k[1] == "PMEF"))
                vals = [struct.unpack_from("<f", pm, 8 + 8 * k)[0] for k in range((len(pm) - 4) // 8)]
                self.effect[b[:16]] = (struct.unpack_from("<I", b, 20)[0], vals, self._props(kids))
        self.events = {}
        for guid, owner, boxes, ctl in layouts:
            e = self.events.setdefault(owner, {"boxes": [], "param": {}, "throttle": []})
            e["param"].update({c: params[guid] for c in ctl})
            if params[guid] == "rpms":
                e["boxes"] = boxes
            if params[guid] == "throttle":
                e["throttle"] = boxes


def curve(points, x):
    return float(np.interp(x, [p[0] for p in points], [p[1] for p in points]))


def fade(points, x):
    """Volume fades of single recordings: equal power between the two points."""
    return float(np.sin(np.clip(curve(points, x), 0.0, 1.0) * np.pi / 2))


def automated(props, prop_id, base, param_of, state):
    """Base value plus (dB) or times (factors) the value of every curve on it."""
    for pid, adds, ids in props:
        if pid != prop_id:
            continue
        for c in ids:
            if c in param_of and param_of[c] in state:
                v = curve(state["_curves"][c], state[param_of[c]])
                base = base + v if adds else base * v
    return base


def response(kind, vals, props, param_of, state, f):
    """Magnitude response of one FMOD effect."""
    if kind == THREE_EQ:
        low, mid, high = [10 ** (np.clip(automated(props, 1000 + k, vals[k], param_of, state), -80, 10) / 20) for k in range(3)]
        slope = struct.unpack("<I", struct.pack("<f", vals[5]))[0]   # an integer: 0, 1, 2 = 12, 24, 48 dB/octave
        order = 2 << min(slope, 2)
        lo = 1 / (1 + (f / vals[3]) ** order)
        hi = 1 - 1 / (1 + (f / vals[4]) ** order)
        return low * lo + mid * np.clip(1 - lo - hi, 0, 1) + high * hi
    if kind == PARAM_EQ:
        centre, octaves = vals[0], vals[1]
        gain = np.clip(automated(props, 1002, vals[2], param_of, state), -30, 30)
        if abs(gain) < 0.01 or centre > 0.49 * RATE:
            return np.ones_like(f)
        a = 10 ** (gain / 40)
        w0 = 2 * np.pi * centre / RATE
        alpha = np.sin(w0) * np.sinh(np.log(2) / 2 * octaves * w0 / np.sin(w0))
        z = np.exp(-2j * np.pi * f / RATE)
        c = -2 * np.cos(w0)
        return np.abs((1 + alpha * a + c * z + (1 - alpha * a) * z * z) / (1 + alpha / a + c * z + (1 - alpha / a) * z * z))
    if kind == LOWPASS and vals[0] < 20000:
        return 1 / np.sqrt(1 + (f / vals[0]) ** 4)
    if kind == HIGHPASS:
        r = (f / vals[0]) ** 4
        return np.sqrt(r / (1 + r))
    return np.ones_like(f)


def bus_response(bank, event, guid, state, f):
    """Volume and effects of a group bus and of the event's master bus above it."""
    h = np.ones_like(f)
    for g in (guid, bank.bus[guid][2]):
        if g not in bank.bus:
            continue
        body, props, _parent = bank.bus[g]
        static = struct.unpack_from("<f", body, body.rfind(b"\xff\xff\xff\x7f") - 8)[0]
        h = h * 10 ** (np.clip(automated(props, 0, static, event["param"], state), -80, 24) / 20)
        for e in (e for e in bank.effect if e in body):
            kind, vals, eprops = bank.effect[e]
            h = h * response(kind, vals, eprops, event["param"], state, np.maximum(f, 1.0))
    return h


def one_shot(bank, event, name, inst, extra_db=0.0):
    """A single recording through its bus: static volume, pitch and effects."""
    rate, x = bank.wave[name]
    volume, semitones = struct.unpack_from("<ff", inst, 16)
    step = rate / RATE * 2 ** (semitones / 12)
    pos = np.arange(int((len(x) - 1) / step)) * step
    y = np.stack([np.interp(pos, np.arange(len(x)), x[:, c]) for c in (0, 1)], axis=1)
    ramp = int(0.005 * RATE)
    y[:ramp] *= (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, ramp)))[:, None]   # they start abruptly, which clicks
    lead = int(0.01 * RATE)
    y = np.concatenate([np.zeros((lead, 2)), y, np.zeros((RATE // 5, 2))])   # room for the filters to ring
    # The mod starts them at 2-8 % throttle on the way to zero, where their bus is loudest.
    state = {"throttle": 0.0, "rpms": 6500.0, "Event Cone Angle": CONE_BEHIND, "Distance": 6.5, "_curves": bank.curve_of}
    f = np.fft.rfftfreq(len(y), 1 / RATE)
    bus = next((g for g in bank.bus if g in inst), None)
    h = bus_response(bank, event, bus, state, f) if bus else np.ones_like(f)
    y = np.fft.irfft(np.fft.rfft(y, axis=0) * h[:, None], len(y), axis=0) * 10 ** ((volume + extra_db) / 20)
    y[:lead] *= np.linspace(0, 1, lead)[:, None]
    tail = int(0.05 * RATE)
    y[-tail:] *= np.linspace(1, 0, tail)[:, None]
    return y


def render(bank, event, rpm, throttle, seconds):
    """The event's mix at a fixed engine speed and throttle, stereo."""
    state = {"rpms": rpm, "throttle": throttle, "Event Cone Angle": CONE_BEHIND, "Distance": 6.5, "_curves": bank.curve_of}
    n = int(seconds * RATE)
    f = np.fft.rfftfreq(n, 1 / RATE)
    total = np.zeros((n, 2))
    layers = {}
    for guid, start, length in event["boxes"]:
        if guid not in bank.instr or not start <= rpm <= start + length:
            continue
        name, root, inst, props = bank.instr[guid]
        if "E30dr" not in name:
            continue
        gain = 1.0
        for _pid, _adds, ids in props:
            for c in ids:
                if event["param"].get(c) == "rpms":
                    gain *= fade(bank.curve_of[c], rpm)
        rate, x = bank.wave[name]
        pos = np.arange(n) * (rate / RATE) * (rpm / root) % len(x)
        i = pos.astype(int)
        t = (pos - i)[:, None]
        # cubic interpolation, the recordings are loops
        p0, p1, p2, p3 = (x[(i + k) % len(x)] for k in (-1, 0, 1, 2))
        y = p1 + 0.5 * t * (p2 - p0 + t * (2 * p0 - 5 * p1 + 4 * p2 - p3 + t * (3 * (p1 - p2) + p3 - p0)))
        bus = next(g for g in bank.bus if g in inst)
        layers[bus] = layers.get(bus, 0) + gain * y
    for g, y in layers.items():
        h = bus_response(bank, event, g, state, f)
        h = h * np.clip((f - 15.0) / 10.0, 0.0, 1.0)   # the recordings have a DC offset
        total += np.fft.irfft(np.fft.rfft(y, axis=0) * h[:, None], n, axis=0)
    return total


def seamless(x, seconds):
    """Cuts a loop: finds the length where the wave repeats best, then crossfades."""
    w = int(0.15 * RATE)
    m = x.mean(axis=1)
    hi = min(int(seconds * RATE), len(m) - w - 1)
    lo = int(hi * 0.75)
    head, part = m[:w], m[lo:hi + w]
    n = 1 << int(np.ceil(np.log2(len(part) + w)))
    corr = np.fft.irfft(np.fft.rfft(part, n) * np.conj(np.fft.rfft(head, n)), n)[:hi - lo]
    c = np.cumsum(np.r_[0.0, part ** 2])
    corr /= np.sqrt((c[w:w + hi - lo] - c[:hi - lo]) * (head ** 2).sum()) + 1e-9
    k = int(np.argmax(corr))
    rho = float(np.clip(corr[k], 0.0, 1.0))
    length = lo + k
    t = np.linspace(0.0, 1.0, w)
    gain = 1.0 / np.sqrt(t ** 2 + (1 - t) ** 2 + 2 * rho * t * (1 - t))   # keeps the level even
    loop = x[:length].copy()
    loop[:w] = (x[:w] * t[:, None] + x[length:length + w] * (1 - t)[:, None]) * gain[:, None]
    return loop, rho


def without_hum(x, share_db):
    """Caps every single tone of a loop at a share of the whole sound's energy."""
    n = len(x)
    f = np.fft.rfftfreq(n, 1 / RATE)
    s = np.fft.rfft(x, axis=0)
    w = max(1, int(round(3.0 * n / RATE)))   # a tone is about +-3 Hz wide
    limit = 10 ** (share_db / 10)
    for _ in range(40):
        p = (np.abs(s) ** 2).sum(axis=1)
        c = np.r_[0.0, np.cumsum(p)]
        lo, hi = np.maximum(np.arange(len(p)) - w, 0), np.minimum(np.arange(len(p)) + w + 1, len(p))
        band = c[hi] - c[lo]
        k = int(np.argmax(band))
        if band[k] <= limit * c[-1] * 1.05:
            break
        cut = np.sqrt(limit * c[-1] / band[k])
        near = np.clip(2.0 - np.abs(f - f[k]) * n / RATE / w, 0.0, 1.0)   # full depth inside, soft edges
        s *= (1.0 - near * (1.0 - cut))[:, None]
    return np.fft.irfft(s, n, axis=0)


def loudness(x):
    """Level with the low end weighted down the way the ear does (roughly ITU-R BS.1770)."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    weight = f ** 2 / (f ** 2 + 38.0 ** 2) * np.where(f > 1500, 1.58, 1.0)
    y = np.fft.irfft(np.fft.rfft(x, axis=0) * weight[:, None], len(x), axis=0)
    return 20 * np.log10(np.sqrt((y ** 2).mean()) + 1e-9)


def save(name, x, rate=RATE):
    x = x * min(1.0, 0.98 / np.abs(x).max())   # never clip
    with wave.open(str(OUT / (name + ".wav")), "wb") as f:
        f.setnchannels(x.shape[1])
        f.setsampwidth(2)
        f.setframerate(rate)
        f.writeframes((x * 32767).round().astype("<i2").tobytes())


def main():
    bank = Bank(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    engine = sorted((e for e in bank.events.values() if len(e["boxes"]) > 50), key=lambda e: -len(e["boxes"]))
    for view, event in zip(("ext", "int"), engine):
        loops = {}
        for on in (1, 0):
            for rpm in RPMS:
                loops[on, rpm] = seamless(render(bank, event, rpm, float(on), LOOP_SECONDS + 0.4), LOOP_SECONDS)
        reference = loops[1, 6500][0]   # keeps the mod's balance between engine and one-shots
        gain_db = LEVEL_ON[0] + (LEVEL_ON[1] - LEVEL_ON[0]) * (6500 - RPMS[0]) / (RPMS[-1] - RPMS[0]) - loudness(reference)
        for (on, rpm), (x, rho) in loops.items():
            quiet, loud = LEVEL_ON if on else LEVEL_OFF
            if not on:
                x = without_hum(x, HUM_LIMIT)
            target = quiet + (loud - quiet) * (rpm - RPMS[0]) / (RPMS[-1] - RPMS[0])
            y = x * 10 ** ((target - loudness(x)) / 20)
            save("engine_%s_%s_%d" % (view, "on" if on else "off", rpm), y)
            print("%s %-3s %5d rpm  %.2f s  peak %.2f  seam %.2f" % (view, "on" if on else "off", rpm, len(y) / RATE, np.abs(y).max(), rho))
        # The pops: a layer of the outside event that fires when the throttle drops to 2-10 %
        for guid, _start, _length in event["throttle"]:
            if guid in bank.multi:
                names, inst, _props = bank.multi[guid]
                for k, single in enumerate(names):
                    y = one_shot(bank, event, bank.instr[single][0], inst, gain_db)
                    save("pop_%d" % (k + 1), y)
                    print("pop_%d  %s  %.2f s  peak %.2f  %.1f dB" % (k + 1, bank.instr[single][0], len(y) / RATE, np.abs(y).max(), loudness(y)))
    rate, x = bank.wave["Skid"]
    x, _rho = seamless(x, 3.0)
    save("tyre_squeal", x[:, :1] * 0.25 / np.sqrt((x ** 2).mean()), rate)


if __name__ == "__main__":
    main()
