"""Synthesize Look Away's chime from scratch (no samples, no licensing), like Typing Nag's sounds.

The chime plays when a break is over, while your eyes are still out the window: two soft
mallet notes a fifth apart, rising (C5, then G5), quiet and warm rather than an alert.

Writes sounds/chime.mp3. Run: python3 make_sound.py   (needs numpy and lameenc)
"""
import pathlib
import numpy as np
import lameenc

SR = 44100
OUT = pathlib.Path(__file__).parent / "sounds"


def note(freq, start, length, decay):
    """A soft mallet note: a sine with a faint octave and a quick, slightly inharmonic strike."""
    t = np.arange(int(SR * length)) / SR
    body = np.sin(2 * np.pi * freq * t) * np.exp(-t / decay)
    body += 0.10 * np.sin(2 * np.pi * 2 * freq * t) * np.exp(-t / (decay * 0.5))
    body += 0.04 * np.sin(2 * np.pi * 2.76 * freq * t) * np.exp(-t / 0.12)  # the strike, gone fast
    attack = int(SR * 0.008)
    body[:attack] *= (1 - np.cos(np.linspace(0, np.pi, attack))) / 2  # no click
    out = np.zeros(int(SR * (start + length)))
    out[int(SR * start):int(SR * start) + len(body)] += body
    return out


def chime():
    a = note(523.25, 0.00, 1.6, 0.45)   # C5
    b = note(783.99, 0.17, 2.0, 0.60)   # G5, a little longer: it's the one that stays
    x = np.zeros(max(len(a), len(b)))
    x[:len(a)] += a
    x[:len(b)] += 0.85 * b
    tail = int(SR * 0.4)
    x[-tail:] *= np.linspace(1, 0, tail)
    return x / np.max(np.abs(x)) * 0.5  # about -6 dBFS: a soft cue, not an alert


def main():
    OUT.mkdir(exist_ok=True)
    pcm = (chime() * 32767).astype(np.int16)
    enc = lameenc.Encoder()
    enc.set_bit_rate(96), enc.set_in_sample_rate(SR), enc.set_channels(1), enc.set_quality(2)
    (OUT / "chime.mp3").write_bytes(enc.encode(pcm.tobytes()) + enc.flush())
    print(f"chime  {len(pcm) / SR:4.2f}s  {(OUT / 'chime.mp3').stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
