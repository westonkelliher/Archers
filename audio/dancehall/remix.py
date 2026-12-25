#!/usr/bin/env python3
"""Regenerate the dancehall remixes in this directory from ../*.ogg.

Needs: ffmpeg + python3-numpy.   Run: nice -n 19 python3 remix.py [track ...]
Set STEMS=/some/dir to also dump the tune/drums/bass/skank stems as WAV.

Each source is a MIDI-style render with one fixed tempo and 4-beat bars, so the
grid is just (bpm, time of first downbeat); see TRACKS. Positions are in ticks,
12 per beat / 48 per bar, so straight 16ths (3) and triplets (4) are both exact.
"""
import os, subprocess, sys, wave
import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.dirname(HERE)
AIRHORN = True
rng = None

# ---------------------------------------------------------------- riddims
# (tick, velocity). Straight and swung-100 have a 2-beat dem bow cycle; "half" is
# one dem bow cycle spread over the bar, for the shuffled 135 BPM tune.
RIDDIM = {
    "straight": dict(                     # 3-3-2 in 16ths: snare on 3 and 6 of 8
        kick=[(0, 1), (12, .75), (24, .95), (36, .75)],
        snare=[(9, .8), (18, 1), (33, .8), (42, 1)],
        hat=[(0, .5), (6, 1), (12, .5), (18, .8), (24, .5), (30, 1), (36, .5), (42, .8)],
        shaker=[(t, (1, .45, .75, .5)[t // 3 % 4]) for t in range(0, 48, 3)],
        conga=[(15, .6), (21, .8), (39, .6), (45, .9)],
        bass=[(0, 8, 0), (9, 7, 0), (18, 5, 12), (24, 8, 0), (33, 7, 0), (42, 5, 0)],
        skank=[6, 18, 30, 42], fill=[36, 39, 42, 45], echo=9),
    "triplet": dict(                      # 3-3-2 rounded onto the triplet grid
        kick=[(0, 1), (12, .55), (24, .95), (36, .55)],
        snare=[(8, .8), (16, 1), (32, .8), (40, 1)],
        hat=[(0, .5), (8, 1), (12, .5), (20, .9), (24, .5), (32, 1), (36, .5), (44, .9)],
        shaker=[(t, (1, .4, .7)[t // 4 % 3]) for t in range(0, 48, 4)],
        conga=[(20, .8), (44, .9)],
        bass=[(0, 7, 0), (8, 7, 0), (16, 6, 12), (24, 7, 0), (32, 7, 0), (40, 6, 0)],
        skank=[8, 20, 32, 44], fill=[36, 40, 44], echo=8),
    "half": dict(                         # swung 8ths, 3-3-2 across four beats
        kick=[(0, 1), (24, .9)],
        snare=[(20, .85), (36, 1)],
        hat=[(0, .5), (8, .9), (12, .6), (20, .9), (24, .5), (32, .9), (36, .6), (44, .9)],
        shaker=[(t, (1, .4, .7)[t // 4 % 3]) for t in range(0, 48, 4)],
        conga=[(8, .6), (32, .7), (44, .9)],
        bass=[(0, 16, 0), (20, 13, 0), (36, 10, 0)],
        skank=[12, 36], fill=[36, 40, 44], echo=8),
}

# ---------------------------------------------------------------- arrangement
# sections: (first bar, last bar + 1, riddim, layers)
#   layers: k kick, s snare, r rim only (quiet), h hats, a shaker, c conga,
#           b sub bass, o skank, x four-on-the-floor lift, F tom fill in last bar
# roots: first bar -> list of bars, repeating; each bar = root per beat ("-" = no sub)
F, G, C = "F F F F", "G G G G", "C C C C"
FD, FD1 = "F F Db Db", "F Db Db Db"
DA, DA1 = "Db Db A A", "Db A A A"
G7, GE, C5 = "G G G F", "G G G Eb", "C C C G"
NO = "- - - -"
TRACKS = {
    "Scape Main": dict(
        bpm=135.0, first=0.003, sections=[
            (4, 6, "half", "ra"), (6, 8, "half", "rah"), (8, 10, "half", "srahF"),
            (10, 14, "half", "kshb"), (14, 22, "half", "kshabF"), (22, 30, "half", "kshaboF"),
            (30, 38, "half", "kshabocxF"), (38, 46, "half", "kshabF"), (46, 54, "half", "kshabocF"),
            (54, 62, "half", "kshbo"), (62, 70, "half", "kshbocF"),
            (70, 77, "half", "ra"), (77, 78, "half", "raF"),
            (78, 86, "half", "kshaboF"), (86, 94, "half", "kshabocF"), (94, 102, "half", "kshabocxF")],
        roots={8: [NO], 10: [G, G7, G, GE], 14: [G, G7, G, G], 22: [C, C5, C, C],
               30: [G, G7, G, G], 46: [C, C5, C, C], 54: [G, G, C, C], 69: ["C C - -"], 70: [NO],
               78: [G, G7, G, G], 86: [C, C5, C, C], 94: [G, G7, G, GE]},
        end=(102, "G"), horn=[9.5]),
    "Mage Arena": dict(
        bpm=100.0, first=0.003, sections=[
            (0, 2, "straight", "ra"), (2, 4, "straight", "srahF"),
            (4, 12, "straight", "kshabF"), (12, 20, "straight", "kshabocF"),
            (20, 29, "straight", "kshabo"), (29, 30, "straight", "kshabF"),
            (30, 38, "triplet", "kshbF"), (38, 46, "triplet", "kshaboF"), (46, 54, "triplet", "kshabocF"),
            (54, 62, "straight", "kshabF"), (62, 70, "straight", "kshabocF"),
            (70, 78, "straight", "kshabocF"),
            (78, 86, "triplet", "kshbF"), (86, 94, "triplet", "kshabcF"),
            (94, 102, "triplet", "kshaboF"), (102, 110, "triplet", "kshabocF"),
            (110, 114, "triplet", "kshab"), (114, 116, "triplet", "srah"), (116, 117, "triplet", "ra")],
        roots={0: [NO], 4: [F], 30: [FD, FD, FD, FD1], 38: [DA, DA, DA, DA1], 46: [FD, FD, FD, FD1],
               54: [F], 78: [F, "F F Gb F", F, "F F F Gb", "F Gb F F", "F F Gb F", F, "F F Gb F"],
               94: [FD, FD, FD, FD1], 102: [DA, DA, DA, DA1], 110: [FD, FD, FD, FD1]},
        end=None, horn=[3.5]),
    "VictoryJaunt": dict(
        bpm=130.0, first=0.003, sections=[
            (0, 1, "straight", "rahF"), (1, 5, "straight", "kshab"), (5, 9, "straight", "kshabocF"),
            (9, 13, "straight", "kshabF"), (13, 17, "straight", "kshabocF"),
            (17, 21, "straight", "kshaboc")],
        roots={0: [NO], 1: [C], 13: [F], 17: [C]},
        end=None, horn=[0.5]),
}
PC = dict(C=0, Db=1, D=2, Eb=3, E=4, F=5, Gb=6, G=7, Ab=8, A=9, Bb=10, B=11)

# stem trims in dB; the tune itself is first normalised to -20 LUFS
MIX = dict(drums=-4.0, bass=-6.5, skank=3.0)
if os.environ.get("MIX"):
    MIX.update({k: float(v) for k, v in (p.split("=") for p in os.environ["MIX"].split(","))})


# ---------------------------------------------------------------- dsp helpers
db = lambda x: 10 ** (x / 20)
secs = lambda d: np.arange(int(d * SR)) / SR


def fast(n):
    """Next 2^a * {1, 3, 5, 9, 15} >= n, so the FFTs stay quick."""
    return min(k << max(0, int(np.ceil(np.log2(n / k)))) for k in (1, 3, 5, 9, 15))


def filt(x, lo=None, hi=None, order=4):
    """Zero-phase Butterworth-magnitude band filter via FFT (lo = highpass, hi = lowpass)."""
    n = fast(len(x) + 4096)
    f = np.fft.rfftfreq(n, 1 / SR)
    h = np.ones_like(f)
    if lo:
        h *= 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    if hi:
        h *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x.T, n) * h, n).T[:len(x)]


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def causal(burst, a=.0008):
    """Fade the very start so filtered noise does not click."""
    n = int(a * SR)
    burst[:n] *= np.linspace(0, 1, n)
    m = min(len(burst) // 4, int(.01 * SR))
    burst[-m:] *= np.linspace(1, 0, m)
    return burst


def noise(d, lo, hi):
    pad = 2048
    return filt(rng.standard_normal(int(d * SR) + 2 * pad), lo, hi, 2)[pad:-pad]


def norm(x):
    return x / np.abs(x).max()


# ---------------------------------------------------------------- instruments
def kick():
    t = secs(.30)
    f = 50 + 110 * np.exp(-t / .018) + 35 * np.exp(-t / .06)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .10)
    x = np.tanh(1.8 * x)
    x += .18 * noise(.30, 1500, 6000) * np.exp(-t / .004)
    return norm(causal(x, .0005))


def snare():        # dry, high, timbale-ish dem bow snare
    t = secs(.20)
    bend = 1 + .25 * np.exp(-t / .008)
    ph = 2 * np.pi * np.cumsum(bend) / SR
    x = .8 * np.sin(235 * ph) * np.exp(-t / .045) + .45 * np.sin(392 * ph) * np.exp(-t / .03)
    x += .42 * noise(.20, 1400, 9000) * np.exp(-t / .055)
    return norm(causal(np.tanh(1.3 * x), .0004))


def rim():
    t = secs(.09)
    x = np.sin(2 * np.pi * 1720 * t) * np.exp(-t / .007) + .7 * np.sin(2 * np.pi * 540 * t) * np.exp(-t / .012)
    x += .25 * noise(.09, 2000, 8000) * np.exp(-t / .004)
    return norm(causal(x, .0003))


def clap():
    t = secs(.20)
    env = sum(np.where(t >= d, np.exp(-(t - d) / k), 0) * g for d, k, g in
              [(0, .004, .7), (.009, .004, .7), (.018, .045, 1)])
    return norm(causal(noise(.20, 900, 5200) * env))


def hat(open_=False):
    d = .22 if open_ else .06
    t = secs(d)
    return norm(causal(noise(d, 7000, 13000) * np.exp(-t / (.07 if open_ else .014))))


def shaker():
    t = secs(.07)
    return norm(causal(noise(.07, 4500, 11000) * np.minimum(t / .010, 1) * np.exp(-np.maximum(t - .010, 0) / .016)))


def tom(f0, d=.28):
    t = secs(d)
    f = f0 * (1 + .35 * np.exp(-t / .02))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (d / 3.2)) + .08 * noise(d, 1000, 5000) * np.exp(-t / .006)
    return norm(causal(x, .0006))


def crash():
    t = secs(1.6)
    return norm(causal(noise(1.6, 4000, 12000) * np.exp(-t / .40)))


def bassnote(f, d):
    """Round sub: sine plus a little 2nd/3rd harmonic so small speakers still hear it."""
    t = secs(d)
    glide = 1 + .06 * np.exp(-t / .015)
    ph = 2 * np.pi * np.cumsum(f * glide) / SR
    x = np.sin(ph) + .30 * np.sin(2 * ph) * np.exp(-t / .25) + .14 * np.sin(3 * ph) * np.exp(-t / .15)
    a, r = int(.006 * SR), int(.035 * SR)
    env = np.exp(-t / .9)
    env[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    env[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return np.tanh(1.1 * x) * env


def stab(freqs, d=.13):
    """Short organ/piano-ish off-beat chop."""
    t = secs(d)
    x = sum(np.sin(2 * np.pi * f * t + i) + .45 * np.sin(4 * np.pi * f * t) + .2 * np.sin(6 * np.pi * f * t)
            for i, f in enumerate(freqs)) / len(freqs)
    env = np.minimum(t / .004, 1) * np.exp(-t / .07)
    r = int(.02 * SR)
    env[-r:] *= np.linspace(1, 0, r)
    return x * env


def airhorn(f, d):
    t = secs(d)
    pitch = f * (1 - .05 * np.exp(-t / .03))
    x = 0
    for m in (1, 1.006, 1.5):
        ph = np.cumsum(pitch * m) / SR
        x = x + sum(np.sin(2 * np.pi * k * ph) / k for k in range(1, 9))
    env = np.minimum(t / .008, 1) * np.minimum((d - t) / .03, 1)
    return norm(filt(np.tanh(.9 * x) * env, 350, 4200, 2))


# ---------------------------------------------------------------- arranging
class Bus:
    def __init__(self, n):
        self.x = np.zeros((n, 2))

    def add(self, t, s, g=1.0, pan=0.0):
        i = int(round(t * SR))
        if i < 0 or i >= len(self.x):
            return
        s = s[:len(self.x) - i]
        a = (pan + 1) * np.pi / 4
        self.x[i:i + len(s), 0] += s * g * np.cos(a) * 1.414
        self.x[i:i + len(s), 1] += s * g * np.sin(a) * 1.414


def echo(x, delay, fb, n=6):
    d = int(round(delay * SR))
    y = np.zeros_like(x)
    for k in range(1, n + 1):
        w = x[:len(x) - d * k] * fb ** k
        y[d * k:] += w[:, ::-1] if k % 2 else w     # ping-pong
    return filt(y, 450, 3800, 2)


def reverb(x, rt=.5):
    n = int(rt * 1.5 * SR)
    ir = filt(rng.standard_normal((n, 2)), 400, 5000, 2) * np.exp(-6.9 * np.arange(n) / SR / rt)[:, None]
    ir /= np.sqrt((ir ** 2).sum(0))
    m = fast(len(x) + n)
    return np.fft.irfft(np.fft.rfft(x.T, m) * np.fft.rfft(ir.T, m), m).T[:len(x)]


def envelope_db(x):
    """Block peak level in dB, one value per 64 samples."""
    n = len(x) // 64 + 1
    p = np.pad(np.abs(x).max(1), (0, n * 64 - len(x))).reshape(n, 64).max(1)
    return 20 * np.log10(p + 1e-9)


def dynamics(x, thresh, ratio, att, rel, knee=6., look=0):
    """Feed-forward stereo-linked compressor; high ratio + lookahead = limiter."""
    e = envelope_db(x)
    if look:
        e = np.max([np.roll(e, -k) for k in range(look + 1)], axis=0)
    o = e - thresh
    over = np.where(o > knee / 2, o, np.where(o < -knee / 2, 0, (o + knee / 2) ** 2 / (2 * knee)))
    want = over * (1 - 1 / ratio)
    ca, cr = np.exp(-64 / SR / att), np.exp(-64 / SR / rel)
    g, s = np.empty_like(want), 0.0
    for i, w in enumerate(want):
        c = ca if w > s else cr
        s = c * s + (1 - c) * w
        g[i] = s
    gain = np.interp(np.arange(len(x)), np.arange(len(g)) * 64 + 32, g)
    return x * db(-gain)[:, None], g.max()


def lufs(x):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                        "-af", "ebur128=framelog=quiet", "-f", "null", "-"],
                       input=x.astype(np.float32).tobytes(), capture_output=True).stderr.decode()
    return float([l for l in p.splitlines() if l.strip().startswith("I:")][-1].split()[1])


def chord_notes(tune, a, b, root):
    """Pitch classes already sounding in tune[a:b], as notes in C4..B4 (root always in)."""
    x = tune[a:b].mean(1)
    X = np.abs(np.fft.rfft(x * np.hanning(len(x)), 1 << 17))
    f = np.fft.rfftfreq(1 << 17, 1 / SR)
    e = np.zeros(12)
    for m in range(55, 80):
        c = 440 * 2 ** ((m - 69) / 12)
        e[m % 12] += X[(f > c * .985) & (f < c * 1.015)].max()
    fifth = (root + 7) % 12
    keep = [root]
    for iv in (3, 4):                                       # whichever third the tune is really using
        p = (root + iv) % 12
        q = (root + 7 - iv) % 12
        if e[p] > 1.6 * e[q] and e[p] > .35 * e.max():
            keep.append(p)
    if e[fifth] > .25 * e.max():
        keep.append(fifth)
    return [440 * 2 ** ((60 + p - 69) / 12) for p in keep]


def build(name):
    global rng
    rng = np.random.default_rng(7)                            # same output whichever tracks are built
    T = TRACKS[name]
    src = decode(os.path.join(SRC, name + ".ogg"))
    n = len(src)
    src_lufs = lufs(src)
    tune = src * db(-20 - src_lufs)
    tick = 60 / T["bpm"] / 12
    at = lambda bar, tk=0: T["first"] + (bar * 48 + tk) * tick

    def root(bar, beat):
        k = max(b for b in T["roots"] if b <= bar)
        r = T["roots"][k][(bar - k) % len(T["roots"][k])].split()[beat]
        return None if r == "-" else PC[r]

    K, S, R, CL = kick(), snare(), rim(), clap()
    H, HO, SH, CR = [hat() for _ in range(4)], hat(True), [shaker() for _ in range(4)], crash()
    CG = [tom(310, .16), tom(235, .18)]
    TOMS = [tom(f, .24) for f in (260, 215, 175, 140)]
    kicks, tops, wet, thrown = Bus(n), Bus(n), Bus(n), Bus(n)
    bass, skank, horn = Bus(n), Bus(n), Bus(n)
    ktimes, sub_on = [], np.zeros(n)
    ref = np.sqrt(np.mean(tune ** 2))

    for si, (b0, b1, kind, L) in enumerate(T["sections"]):
        P = RIDDIM[kind]
        a, b = int(max(at(b0), 0) * SR), int(at(b1) * SR)
        lv = float(np.clip((np.sqrt(np.mean(tune[a:b] ** 2)) / ref) ** .5, .55, 1.15))   # follow the tune's dynamics
        if "k" in L and (si == 0 or "k" not in T["sections"][si - 1][3] or "x" in L):
            tops.add(at(b0), CR, .10 * lv, .2)
        for bar in range(b0, b1):
            last = bar == b1 - 1
            fill = last and "F" in L
            stop = P["fill"][0] if fill else 48
            for tk, v in P["kick"] if "k" in L else []:
                if tk < stop or tk == 36:
                    kicks.add(at(bar, tk), K, .42 * v * lv); ktimes.append(at(bar, tk))
            if "x" in L:
                for tk in (12, 36):
                    kicks.add(at(bar, tk), K, .26 * lv); ktimes.append(at(bar, tk))
            for tk, v in P["snare"]:
                if tk >= stop:
                    continue
                t = at(bar, tk)
                if "s" in L:
                    tops.add(t, S, .30 * v * lv, .05); wet.add(t, S, .16 * v * lv)
                    if v == 1:
                        tops.add(t, CL, .15 * lv, -.1); wet.add(t, CL, .10 * lv)
                if "r" in L or "s" in L:
                    tops.add(t, R, (.13 if "s" in L else .22) * v * lv, -.25); wet.add(t, R, .10 * v * lv)
            for i, (tk, v) in enumerate(P["hat"]) if "h" in L else []:
                if tk < stop:
                    op = tk == P["hat"][-1][0] and bar % 2
                    tops.add(at(bar, tk), HO if op else H[i % 4], (.07 if op else .11) * v * lv, .3)
            for i, (tk, v) in enumerate(P["shaker"]) if "a" in L else []:
                tops.add(at(bar, tk), SH[i % 4], .075 * v * lv, -.4)
            for i, (tk, v) in enumerate(P["conga"]) if "c" in L else []:
                if tk < stop:
                    tops.add(at(bar, tk), CG[i % 2], .13 * v * lv, .45); wet.add(at(bar, tk), CG[i % 2], .05 * v * lv)
            if fill:
                k = len(P["fill"])
                for i, tk in enumerate(P["fill"]):
                    s, g = TOMS[i + 4 - k], (.20 + .04 * i) * lv
                    tops.add(at(bar, tk), s, g, .4 - .25 * i); wet.add(at(bar, tk), s, .4 * g)
                    tops.add(at(bar, tk), S, .10 * lv)
                thrown.add(at(bar, P["fill"][-1]), S, .16 * lv)
            elif bar % 4 == 3 and "s" in L:                  # small dub echo throw
                thrown.add(at(bar, P["snare"][-1][0]), R, .14 * lv)
            if "b" in L:
                for tk, ln, up in P["bass"]:
                    r = root(bar, tk // 12)
                    if r is None:
                        continue
                    m = 29 + (r - 5) % 12                     # F1 (43.7 Hz) .. E2 (82 Hz)
                    if up and m <= 34 and bar % 2:
                        m += up                               # octave pop on alternate bars
                    bass.add(at(bar, tk), bassnote(440 * 2 ** ((m - 69) / 12), ln * tick), .34 * lv)
                a, b = int(at(bar) * SR), int(at(bar + 1) * SR)
                if root(bar, 0) is not None:
                    sub_on[max(a, 0):b] = 1
            if "o" in L:
                for tk in P["skank"]:
                    r = root(bar, tk // 12)
                    if r is None or tk >= stop:
                        continue
                    c = at(bar, tk)
                    fr = chord_notes(tune, int((c - .02) * SR), int((c + .33) * SR), r)
                    skank.add(c, stab(fr), .15 * lv, .3)
    if T["end"]:
        bar, r = T["end"]
        t = at(bar)
        kicks.add(t, K, .42); ktimes.append(t)
        tops.add(t, S, .22); thrown.add(t, S, .22); tops.add(t, CR, .10)
        bass.add(t, bassnote(440 * 2 ** ((29 + (PC[r] - 5) % 12 - 69) / 12), 14 * tick), .3)
    if AIRHORN:
        for pos in T["horn"]:
            bar = int(pos)
            r = next(root(b, 0) for b in range(bar + 1, bar + 9) if root(b, 0) is not None)
            f = 440 * 2 ** ((60 + r - 69) / 12)
            st = 4 if T["sections"][0][2] == "half" else 3
            for tk, d in ((24, 1.5 * st), (24 + 2 * st, 1.5 * st), (24 + 4 * st, 3.2 * st)):
                horn.add(at(bar, tk), airhorn(f, d * tick), .085, -.15)

    # tune: swap its low end for the new sub while the sub plays, and duck it a touch on kicks
    ramp = np.ones(int(.06 * SR)) / int(.06 * SR)
    m = fast(len(sub_on) + len(ramp))
    on = np.clip(np.fft.irfft(np.fft.rfft(sub_on, m) * np.fft.rfft(ramp, m), m)[:n], 0, 1)[:, None]
    thin = filt(tune, lo=105, order=2)
    t2 = tune * (1 - on) + thin * on
    duck = np.zeros(n)
    dt = secs(.16)
    shape = np.minimum(dt / .004, 1) * np.exp(-dt / .055)
    for t in ktimes:
        i = int(t * SR)
        if 0 <= i < n:
            s = shape[:n - i]
            duck[i:i + len(s)] = np.maximum(duck[i:i + len(s)], s)
    t2 = t2 * (1 - .16 * duck)[:, None]
    bx = filt(bass.x, hi=420, order=2) * (1 - .45 * duck)[:, None]
    sk = filt(skank.x, 250, 3500, 2)
    e = RIDDIM[T["sections"][0][2]]["echo"]
    space = reverb(wet.x + .5 * sk + 1.2 * horn.x) * .35 + echo(thrown.x + .5 * horn.x, e * tick, .55)
    drums = (kicks.x + tops.x + space) * db(MIX["drums"])
    bx, sk = bx * db(MIX["bass"]), sk * db(MIX["skank"])
    mix = t2 + drums + bx + sk + horn.x
    if os.environ.get("STEMS"):
        os.makedirs(os.environ["STEMS"], exist_ok=True)
        for k, v in dict(tune=t2, drums=drums, bass=bx, skank=sk, dry=kicks.x + tops.x).items():
            write(os.path.join(os.environ["STEMS"], f"{name}.{k}.wav"), v)
    mix, gr = dynamics(mix, -11, 1.8, .012, .16)              # gentle bus glue
    mix = mix * db(src_lufs - lufs(mix))                      # same loudness as the original
    mix, lr = dynamics(mix, -3.0, 50, .0006, .08, knee=1, look=3)
    fade = int(.01 * SR)
    mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
    print(f"{name}: bus comp max {gr:.1f} dB, limiter max {lr:.1f} dB, sample peak {20*np.log10(np.abs(mix).max()):.1f} dBFS")
    out = os.path.join(HERE, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "6", "-metadata", "title=" + name + " (Dancehall)", out],
                   input=mix.astype(np.float32).tobytes(), check=True)


def write(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    for nm in sys.argv[1:] or TRACKS:
        build(nm)
