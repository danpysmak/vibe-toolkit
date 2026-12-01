"""Synthesize the typing-nag sound pack from scratch (no samples, no licensing).

Writes sounds/<name>.mp3 (+ .wav for inspection). Run: python make_sounds.py
"""
import pathlib
import numpy as np
import lameenc

SR = 44100
OUT = pathlib.Path(__file__).parent / "sounds"
rng = np.random.default_rng(7)


# ---------- primitives ----------
def tt(dur):
    return np.arange(int(SR * dur)) / SR


def phase(freq):
    return 2 * np.pi * np.cumsum(np.broadcast_to(freq, freq.shape)) / SR


def sine(f):
    return np.sin(phase(f))


def square(f, duty=0.5):
    p = (phase(f) / (2 * np.pi)) % 1
    return np.where(p < duty, 1.0, -1.0)


def saw(f):
    return 2 * ((phase(f) / (2 * np.pi)) % 1) - 1


def tri(f):
    return 2 * np.abs(saw(f)) - 1


def svf(x, cutoff, q=0.7, mode="lp"):
    """Chamberlin state-variable filter with per-sample cutoff."""
    cutoff = np.broadcast_to(np.asarray(cutoff, float), x.shape)
    low = band = 0.0
    out = np.empty_like(x)
    damp = 1 / q
    for i, s in enumerate(x):
        f = 2 * np.sin(np.pi * min(cutoff[i], SR / 6) / SR)
        high = s - low - damp * band
        band += f * high
        low += f * band
        out[i] = low if mode == "lp" else band if mode == "bp" else high
    return out


def echo(x, delay=0.12, fb=0.35, mix=0.35, tail=0.6):
    d = int(SR * delay)
    y = np.concatenate([x, np.zeros(int(SR * tail))])
    out = y.copy()
    for i in range(d, len(out)):
        out[i] += fb * out[i - d]
    return (1 - mix) * y + mix * out


def reverb(x, mix=0.25, tail=0.8):
    y = np.concatenate([x, np.zeros(int(SR * tail))])
    wet = np.zeros_like(y)
    for ms, g in [(29.7, 0.77), (37.1, 0.75), (41.1, 0.73), (43.7, 0.71)]:
        d = int(SR * ms / 1000)
        c = y.copy()
        for i in range(d, len(c)):
            c[i] += g * c[i - d]
        wet += c
    return (1 - mix) * y + mix * wet / 4


def env(n, a=0.005, r=0.05):
    e = np.ones(n)
    na, nr = int(SR * a), int(SR * r)
    if na:
        e[:na] = np.linspace(0, 1, na)
    if nr:
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


def seq(*parts):
    return np.concatenate(parts)


def gap(d):
    return np.zeros(int(SR * d))


# ---------- sounds ----------
def power_down():
    t = tt(1.1)
    f = 900 * np.exp(-t * 4.0) + 38
    f = f * (1 + 0.03 * np.sin(2 * np.pi * 7 * t) * t)
    x = saw(f) + 0.5 * square(f * 1.01) + 0.6 * sine(f / 2)
    x = svf(x, 7000 * np.exp(-t * 3) + 180, q=2.5)
    x = np.tanh(2.5 * x) * env(len(t), 0.003, 0.25)
    return reverb(x, 0.2, 0.5)


def sad_trombone():
    notes = [(293.66, 0.33), (277.18, 0.33), (261.63, 0.33), (246.94, 1.15)]
    out = []
    for i, (hz, d) in enumerate(notes):
        t = tt(d)
        vib = 1 + (0.025 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t * 3, 0, 1) if i == 3 else 0)
        f = hz * vib * np.ones_like(t)
        x = saw(f) + 0.3 * saw(f * 2.003)
        wah = 350 + 2400 * np.sin(np.pi * np.clip(t / min(d, 0.35), 0, 1)) ** 2
        if i == 3:
            wah = 350 + 1800 * (0.5 + 0.5 * np.sin(2 * np.pi * 5.5 * t)) * np.exp(-t * 1.2)
        x = svf(x, wah, q=3) * env(len(t), 0.02, 0.06 if i < 3 else 0.35)
        out.append(x)
        out.append(gap(0.03))
    return reverb(np.tanh(1.5 * seq(*out)), 0.25, 0.7)


def buzzer():
    t = tt(0.75)
    x = saw(np.full_like(t, 110)) + saw(np.full_like(t, 116.5)) + 0.8 * square(np.full_like(t, 55.0))
    x = np.tanh(4 * svf(x, 2500, q=1.5)) * env(len(t), 0.005, 0.08)
    return x


def red_alert():
    out = []
    for _ in range(2):
        t = tt(0.55)
        f = 330 + 700 * (t / t[-1]) ** 1.6
        x = square(f) + 0.7 * saw(f * 1.005)
        x = np.tanh(2 * svf(x, 3500, q=1.2)) * env(len(t), 0.01, 0.06)
        out += [x, gap(0.08)]
    return reverb(seq(*out), 0.3, 0.8)


def laser():
    out = []
    for f0 in (2600, 2200):
        t = tt(0.2)
        f = f0 * np.exp(-t * 16) + 140
        x = square(f, 0.3) * np.exp(-t * 9)
        out += [x, gap(0.06)]
    return echo(seq(*out), 0.09, 0.3, 0.3, 0.4)


def glitch():
    parts = []
    for _ in range(14):
        d = rng.uniform(0.02, 0.055)
        t = tt(d)
        kind = rng.integers(0, 3)
        if kind == 0:
            x = square(np.full_like(t, rng.choice([110, 220, 880, 1760, 3520])))
        elif kind == 1:
            x = rng.uniform(-1, 1, len(t))
        else:
            x = sine(np.full_like(t, rng.uniform(60, 120))) * 1.5
        parts.append(x * env(len(t), 0.001, 0.004))
    x = seq(*parts)
    x = np.round(x * 7) / 7                       # 3-bit crush
    x = np.repeat(x[::6], 6)[: len(x)]            # sample-rate crush
    return x * 0.8


def sonar():
    t = tt(0.9)
    x = (sine(np.full_like(t, 1450.0)) + 0.3 * sine(np.full_like(t, 2900.0))) * np.exp(-t * 6)
    x *= env(len(t), 0.002, 0.05)
    return reverb(echo(x, 0.28, 0.45, 0.5, 1.0), 0.35, 0.6)


def boing():
    t = tt(0.75)
    f = 140 + 260 * (1 - np.exp(-14 * t)) + 70 * np.sin(2 * np.pi * 11 * t) * np.exp(-3 * t)
    x = tri(f) + 0.4 * sine(f * 2)
    return x * np.exp(-t * 3.5) * env(len(t), 0.003, 0.08)


def club_bonk():
    """Stone-age club on the head: thump + wooden knock + a little cartoon ring."""
    t = tt(0.7)
    thump = sine(110 * np.exp(-t * 18) + 50) * np.exp(-t * 14)
    knock = svf(rng.uniform(-1, 1, len(t)), 650, q=8, mode="bp") * np.exp(-t * 35) * 6
    ring = sine(np.full_like(t, 1900.0)) * 0.25 * np.exp(-t * 5) * np.clip((t - 0.04) * 50, 0, 1)
    x = np.tanh(1.8 * (thump + knock)) + ring
    return reverb(x * env(len(t), 0.001, 0.1), 0.15, 0.4)


def club_bonk_double():
    """Bonk-bonk: two club hits, the second a touch lower. Own RNG so the rest of the pack is unchanged."""
    r = np.random.default_rng(11)

    def hit(dur, pitch):
        t = tt(dur)
        thump = sine((110 * np.exp(-t * 18) + 50) * pitch) * np.exp(-t * 14)
        knock = svf(r.uniform(-1, 1, len(t)), 650 * pitch, q=8, mode="bp") * np.exp(-t * 35) * 6
        ring = sine(np.full_like(t, 1900.0 * pitch)) * 0.25 * np.exp(-t * 5) * np.clip((t - 0.04) * 50, 0, 1)
        return (np.tanh(1.8 * (thump + knock)) + ring) * env(len(t), 0.001, 0.05)

    return reverb(seq(hit(0.26, 1.0), gap(0.04), hit(0.7, 0.88)), 0.15, 0.4)


def ook_ook():
    """Synthetic chimp pant-hoot: hoots that speed up and rise, ending in a scream."""
    def vowel(dur, f_from, f_to, formants, breath=0.15):
        t = tt(dur)
        f0 = np.geomspace(f_from, f_to, len(t)) * (1 + 0.02 * np.sin(2 * np.pi * 6 * t))
        src = saw(f0) + breath * rng.uniform(-1, 1, len(t))
        x = sum(g * svf(src, fc, q=9, mode="bp") for fc, g in formants)
        return x * env(len(t), 0.02, dur * 0.4)

    oo = [(330, 1.0), (850, 0.5), (2400, 0.12)]
    ah = [(800, 1.0), (1250, 0.7), (2700, 0.25)]
    parts = []
    for i, (d, g, a, b) in enumerate([(0.2, 0.12, 300, 380), (0.17, 0.09, 340, 430),
                                      (0.14, 0.06, 390, 500), (0.12, 0.05, 450, 580)]):
        parts += [vowel(d, a, b, oo), gap(g)]
    parts.append(vowel(0.55, 700, 1050, ah, breath=0.35))
    x = np.tanh(1.6 * seq(*parts) / 3)
    return reverb(x, 0.2, 0.5)


SOUNDS = {
    "club-bonk": club_bonk,
    "ook-ook": ook_ook,
    "sad-trombone": sad_trombone,
    "buzzer": buzzer,
    "power-down": power_down,
    "red-alert": red_alert,
    "laser": laser,
    "glitch": glitch,
    "boing": boing,
    "sonar": sonar,
    "club-bonk-double": club_bonk_double,  # appended last: keeps the shared RNG sequence for the others
}


def finish(x):
    x = x - np.mean(x)
    fade = int(SR * 0.004)
    x[:fade] *= np.linspace(0, 1, fade)
    x[-fade * 5:] *= np.linspace(1, 0, fade * 5)
    return x / (np.max(np.abs(x)) + 1e-9) * 0.89  # about -1 dBFS


def main():
    import wave
    OUT.mkdir(exist_ok=True)
    for name, fn in SOUNDS.items():
        pcm = (finish(fn()) * 32767).astype(np.int16)
        with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
            w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR), w.writeframes(pcm.tobytes())
        enc = lameenc.Encoder()
        enc.set_bit_rate(64), enc.set_in_sample_rate(SR), enc.set_channels(1), enc.set_quality(2)
        (OUT / f"{name}.mp3").write_bytes(enc.encode(pcm.tobytes()) + enc.flush())
        print(f"{name:13s} {len(pcm) / SR:4.2f}s  {(OUT / f'{name}.mp3').stat().st_size // 1024:3d} KB")


if __name__ == "__main__":
    main()
