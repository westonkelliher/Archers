#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy", "scipy", "soundfile"]
# ///
"""Build the "hardcore" music from ../*.ogg.   Usage: uv run remix.py [--stems DIR] [name ...]

Per track: original (sidechained, saturated) + distorted layer of its own mids +
synth bass that follows the original bass line + kick/snare/hat on the beat grid,
then soft clip + look-ahead true-peak limiter. Needs ffmpeg for encoding.
The originals are fixed-tempo renders with beat 0 at t=0, so the grid is exact.
"""
import subprocess, sys, tempfile
from pathlib import Path
import numpy as np, soundfile as sf
from scipy.ndimage import maximum_filter1d, minimum_filter1d, uniform_filter1d
from scipy.signal import butter, resample_poly, sosfilt, sosfiltfilt, stft

HERE = Path(__file__).resolve().parent
SR = 44100
LOW_NOTE, HIGH_NOTE = 28, 55        # MIDI search range for the original bass line
TRACKS = {                          # gains in dB, relative to the levelled original
    "Scape Main":   dict(bpm=135, kick=-8.5, snare=-9.5, hat=-22, bass=-6, dist=-5.5, lufs=-11.5),
    "Mage Arena":   dict(bpm=100, kick=-7.0, snare=-7,  hat=-20, bass=-4.5, dist=-3.5, lufs=-10.5),
    "VictoryJaunt": dict(bpm=130, kick=-8.5, snare=-9,  hat=-22, bass=-6, dist=-5.5, lufs=-11.5),
}
CEILING_DB = -2.6                   # leaves room for Vorbis overshoot below -1 dBTP

db = lambda x: 10 ** (x / 20)

def filt(x, kind, f, order=4, zero=True):
    s = butter(order, f, kind, fs=SR, output="sos")
    return (sosfiltfilt if zero else sosfilt)(s, x, axis=0)

def drive(x, amount):
    """Oversampled tanh (no aliasing). amount = linear pre-gain."""
    return resample_poly(np.tanh(resample_poly(x, 4, 1, axis=0) * amount), 1, 4, axis=0)[: len(x)]

def rms_env(x, ms):
    p = x ** 2 if x.ndim == 1 else (x ** 2).mean(1)
    return np.sqrt(np.maximum(uniform_filter1d(p, int(SR * ms / 1000)), 1e-12))

def lufs(x):
    """Integrated loudness from ffmpeg's EBU R128 meter."""
    with tempfile.NamedTemporaryFile(suffix=".wav") as t:
        sf.write(t.name, x, SR, subtype="FLOAT")
        e = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", t.name, "-af", "ebur128",
                            "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(e.rsplit("I:", 1)[1].split("LUFS")[0])

# ---------- analysis ----------
def attack_strength(mono):
    f, t, Z = stft(mono, SR, nperseg=1024, noverlap=1024 - 128)
    L = np.log1p(100 * np.abs(Z) / np.abs(Z).max())[(f > 150) & (f < 8000)]
    e = np.zeros(L.shape[1]); e[1:-1] = np.maximum(0, L[:, 2:] - L[:, :-2]).sum(0)
    return t, maximum_filter1d(e, 9)

def is_triplet_bar(t, e, start, beat):
    at = lambda fr: np.mean([np.interp(start + (k + p) * beat, t, e) for k in range(4) for p in fr])
    return at((1/3, 2/3)) > at((.25, .75))

def bass_line(mono, slot):
    """One MIDI note (0 = none) per slot, Viterbi-smoothed harmonic salience."""
    n = int(len(mono) / SR / slot) + 1
    w, N = int(.30 * SR), 1 << 16
    win, fr = np.hanning(w), np.fft.rfftfreq(N, 1 / SR)
    pad = np.pad(mono, (w, w * 2))
    notes = np.arange(LOW_NOTE, HIGH_NOTE + 1)
    sal = np.zeros((n, len(notes))); level = np.zeros(n)
    for i in range(n):
        a = w + int(i * slot * SR) - int(.05 * SR)
        S = np.abs(np.fft.rfft(pad[a:a + w] * win, N))
        level[i] = np.sqrt((S[(fr > 35) & (fr < 220)] ** 2).sum())
        for j, m in enumerate(notes):
            f0 = 440 * 2 ** ((m - 69) / 12)
            pk = lambda h: S[(fr > f0 * h * .985) & (fr < f0 * h * 1.015)].max()
            sal[i, j] = pk(1) + .5 * pk(2) + .25 * pk(3)
        sal[i] *= np.exp(-.02 * np.arange(len(notes)))      # prefer the lowest voice
        sal[i] /= sal[i].max() + 1e-9
    cost, back = np.zeros(len(notes)), []
    for i in range(n):
        move = cost.max() - .3
        back.append(np.where(cost >= move, np.arange(len(notes)), cost.argmax()))
        cost = np.maximum(cost, move) + sal[i]
    path = [int(cost.argmax())]
    for b in back[:0:-1]: path.append(int(b[path[-1]]))
    out = notes[np.array(path[::-1])]
    while (out >= 40).any(): out = np.where(out >= 40, out - 12, out)   # fold to E1..D#2 = 41..78 Hz
    for i in range(1, n - 1):                               # absorb one-slot blips
        if out[i] != out[i - 1] and out[i] != out[i + 1]: out[i] = out[i - 1]
    out[level < .12 * np.percentile(level, 90)] = 0
    return out

# ---------- synthesis ----------
def kick(tail_hz, dur):
    t = np.arange(int(dur * SR)) / SR
    f = tail_hz + 110 * np.exp(-t / .022) + 900 * np.exp(-t / .0035)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (dur * .42))
    body = np.tanh(2.6 * body) / np.tanh(2.6)
    click = filt(np.random.default_rng(1).standard_normal(len(t)) * np.exp(-t / .003), "band", [1500, 7000], 2, False)
    return (body + .35 * click) * np.minimum(1, (dur - t) / .02) * np.minimum(1, t / .0005)

def snare():
    t = np.arange(int(.28 * SR)) / SR
    n = filt(np.random.default_rng(2).standard_normal(len(t)), "band", [900, 8500], 2, False)
    tone = np.sin(2 * np.pi * np.cumsum(185 + 120 * np.exp(-t / .012)) / SR) * np.exp(-t / .06)
    s = np.tanh(1.8 * (.7 * tone + .55 * n * (np.exp(-t / .055) + .15 * np.exp(-t / .12))))
    return s * np.minimum(1, (.28 - t) / .02)

def hat():
    t = np.arange(int(.06 * SR)) / SR
    return filt(np.random.default_rng(3).standard_normal(len(t)), "high", 7000, 4, False) * np.exp(-t / .014)

def place(n, hits, sample):
    out = np.zeros(n)
    for time, vel in hits:
        a = int(round(time * SR)); k = min(len(sample), n - a)
        if k > 0: out[a:a + k] += vel * sample[:k]
    return out

def synth_bass(n, line, slot, level_env):
    """Mono: clean sub + separately distorted growl, so small speakers hear the bass too."""
    f, amp = np.zeros(n), np.zeros(n); last = 48.
    for i, m in enumerate(line):
        a, b = int(i * slot * SR), min(n, int((i + 1) * slot * SR))
        if m:
            last = 440 * 2 ** ((m - 69) / 12); amp[a:b] = 1
        f[a:b] = last
    f = uniform_filter1d(f, int(.012 * SR)); amp = uniform_filter1d(amp, int(.02 * SR)) * level_env
    ph = np.cumsum(f) / SR
    sub = np.sin(2 * np.pi * ph)
    saw = sum(np.sin(2 * np.pi * h * ph * d) / h for h in range(1, 13) for d in (1, 1.004)) / 2
    growl = filt(filt(drive(saw, 3.0), "high", 110), "low", 1400, 2)
    return amp * (sub + .33 * growl)

# ---------- mastering ----------
def limit(x, ceiling):
    up = np.abs(resample_poly(x, 4, 1, axis=0)).max(1)[: len(x) * 4].reshape(-1, 4).max(1)
    need = np.minimum(1, ceiling / np.maximum(up, 1e-9))
    la = int(.004 * SR)
    g = minimum_filter1d(need, 2 * la + 1)                  # hold +-4 ms
    rel = minimum_filter1d(need, int(.03 * SR))
    g = np.minimum(uniform_filter1d(g, la), uniform_filter1d(rel, int(.03 * SR)))
    return x * g[:, None], g

def master(x, target):
    x = filt(x, "high", 28, 2, False)
    g = db(target - lufs(x))
    for _ in range(4):
        y = resample_poly(x * g, 4, 1, axis=0); c = db(CEILING_DB + .8); k = .6 * c
        a = np.abs(y); clip = np.where(a > k, a / (k + (c - k) * np.tanh(np.maximum(0, a - k) / (c - k))), 1).max(1); y = np.where(a > k, np.sign(y) * (k + (c - k) * np.tanh((a - k) / (c - k))), y)
        y, gr = limit(resample_poly(y, 1, 4, axis=0)[: len(x)], db(CEILING_DB))
        g *= db(target - lufs(y))
    return y, gr, clip

def remix(name, stems=None):
    p = TRACKS[name]
    x, sr = sf.read(HERE.parent / f"{name}.ogg", always_2d=True); assert sr == SR and x.shape[1] == 2
    n = len(x); beat = 60 / p["bpm"]; bar = 4 * beat
    x = x * db(-18 - lufs(x)); mono = x.mean(1)

    # which bars get drums: the longest unbroken stretch where the music is going (skips quiet intro/outro)
    nb = int(np.ceil(n / SR / bar)); lev = [np.sqrt(np.mean(mono[int(b*bar*SR):int((b+1)*bar*SR)] ** 2)) for b in range(nb)]
    loud = np.array(lev) > .5 * np.median(lev)
    runs = np.split(np.arange(nb), np.nonzero(np.diff(loud))[0] + 1)
    on = np.zeros(nb, bool); on[max((r for r in runs if loud[r[0]]), key=len)] = True
    last_sound = np.nonzero(rms_env(x, 50) > .01)[0][-1] / SR
    t, e = attack_strength(mono)
    kicks, snares, hats, trip = [], [], [], []
    for b in range(nb):
        s = b * bar; tr = is_triplet_bar(t, e, s, beat); trip.append(tr)
        if not on[b]: continue
        kicks += [(s + k * beat, 1) for k in range(4)]
        snares += [(s + k * beat, 1) for k in (1, 3)]
        hats += [(s + (k + o) * beat, v) for k in range(4) for o, v in (((1/3, .5), (2/3, 1)) if tr else ((.25, .4), (.5, 1), (.75, .5)))]
        if b % 2: kicks.append((s + (3 + (2/3 if tr else .5)) * beat, .8))
        if b % 4 == 3: kicks.append((s + (3 + (1/3 if tr else .75)) * beat, .7)); snares.append((s + (3 + (2/3 if tr else .75)) * beat, .6))
    kicks, snares, hats = (sorted(h for h in hs if h[0] < last_sound - .1) for hs in (kicks, snares, hats))

    # bass line on a grid that fits both 16ths-pairs and triplets of the beat
    slot = beat / 6
    line = bass_line(mono, slot)
    low = rms_env(filt(mono, "band", [35, 220]), 90)
    level = np.clip(low / np.percentile(low, 70), 0, 1) ** .6
    bass = synth_bass(n, line, slot, level)

    root = np.bincount(line[line > 0] % 12, minlength=12).argmax()
    tail = 440 * 2 ** ((root + 24 - 69) / 12); tail *= 2 if tail < 41 else 1
    K = place(n, kicks, kick(tail, min(.30, beat * .62)))
    S, Hh = place(n, snares, snare()), place(n, hats, hat())

    # sidechain: fast dip at each kick, recovers before the next 8th
    dip_t = np.arange(int(.24 * SR)) / SR
    dip = np.where(dip_t < .05, 1, .5 + .5 * np.cos(np.pi * np.clip((dip_t - .05) / .19, 0, 1)))
    duck = np.zeros(n)
    for time, v in kicks:
        a = int(round(time * SR)); k = min(len(dip), n - a); duck[a:a + k] = np.maximum(duck[a:a + k], v * dip[:k])
    duck = uniform_filter1d(duck, int(.004 * SR))

    # original: mono lows, saturated, its own mids through a band-split "amp"
    lo = filt(mono, "low", 130)[:, None]; hi = x - filt(x, "low", 130)
    body = lo * .8 + drive(hi, 2.2) / 2.2 * 1.15
    comp = lambda b: b / rms_env(b, 120)[:, None] ** .5 * .3
    fuzz = 0
    for band in ([150, 420], [420, 1100], [1100, 3000]):
        fuzz = fuzz + drive(comp(filt(x, "band", band, 2)), 5) * (.8 if band[0] < 1000 else .55)
    fuzz = filt(filt(fuzz, "high", 140), "low", 5000, 2)
    ref = np.sqrt(np.mean(x ** 2))
    fuzz *= ref / np.sqrt(np.mean(fuzz ** 2)) * np.clip(rms_env(x, 60) / ref, 0, 1)[:, None]
    air = filt(drive(filt(x, "high", 2500), 4), "high", 3500) * .35     # presence, the sources are dull

    stem = {"body": body * (1 - .35 * duck[:, None]), "fuzz": fuzz * db(p["dist"] + 3) * (1 - .45 * duck[:, None]), "air": air,
            "bass": (.32 * db(p["bass"] + 5) * bass * (1 - .9 * duck))[:, None] * [1, 1],
            "kick": (.62 * db(p["kick"] + 2) * K)[:, None] * [1, 1],
            "snare": (.62 * db(p["snare"] + 2) * S)[:, None] * [1, 1], "hat": (db(p["hat"] + 6) * Hh)[:, None] * [.8, 1]}
    y, gr, clip = master(sum(stem.values()), p["lufs"])
    fade = int(.01 * SR); y[-fade:] *= np.linspace(1, 0, fade)[:, None]

    with tempfile.NamedTemporaryFile(suffix=".wav") as tmp:
        sf.write(tmp.name, y, SR, subtype="FLOAT")
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", tmp.name, "-map_metadata", "-1", "-fflags", "+bitexact",
                        "-c:a", "libvorbis", "-q:a", "6", str(HERE / f"{name}.ogg")], check=True)
    r = lambda v: 20 * np.log10(np.sqrt(np.mean(v ** 2)))
    print(f"{name}: drums on {on.sum()}/{nb} bars, triplet bars {sum(trip)}, {len(kicks)} kicks, kick tail {tail:.1f} Hz, "
          f"bass active {np.mean(line > 0):.0%}, limiter mean {20*np.log10(gr.mean()):.1f} dB / 1% worst {20*np.log10(np.percentile(gr, 1)):.1f} dB")
    print(f"   soft clip: >1 dB on {np.mean(clip > db(1)):.1%} of samples, >3 dB on {np.mean(clip > db(3)):.1%}, max {20*np.log10(clip.max()):.1f} dB")
    print("   stem RMS:", ", ".join(f"{k} {r(v):.1f}" for k, v in stem.items()))
    if stems:
        np.savez(Path(stems) / f"{name}.npz", kicks=np.array(kicks), on=on, trip=trip, line=line, slot=slot, gr=gr[::64])
        for k, v in stem.items(): sf.write(Path(stems) / f"{name}.{k}.wav", v, SR, subtype="FLOAT")

if __name__ == "__main__":
    a = sys.argv[1:]; stems = None
    if a[:1] == ["--stems"]: stems, a = a[1], a[2:]
    for nm in a or TRACKS: remix(nm, stems)
