"""Synthesises the game's sound effects into assets/sounds/*.wav.

Everything is generated from scratch (no samples), so the audio is original
and reproducible: `python3 tool/gen_sounds.py` from the app directory.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"


def env_exp(t: float, decay: float) -> float:
    return math.exp(-t / decay)


def write(name: str, samples: list[float], gain: float = 0.9) -> None:
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = gain / peak
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
        w.writeframes(frames)


def fade_out(samples: list[float], ms: float = 8.0) -> list[float]:
    n = min(len(samples), int(RATE * ms / 1000))
    for i in range(n):
        samples[-1 - i] *= i / n
    return samples


def ball_hit(rng: random.Random) -> list[float]:
    """Phenolic balls: a bright, very short 'clack' with inharmonic partials."""
    n = int(RATE * 0.09)
    partials = [(2350.0, 1.0, 0.011), (3720.0, 0.6, 0.008), (5180.0, 0.35, 0.006), (1240.0, 0.35, 0.02)]
    out = []
    for i in range(n):
        t = i / RATE
        s = sum(a * math.sin(2 * math.pi * f * t) * env_exp(t, d) for f, a, d in partials)
        s += (rng.random() * 2 - 1) * 0.5 * env_exp(t, 0.0018)
        out.append(s)
    return fade_out(out)


def cushion(rng: random.Random) -> list[float]:
    """Rubber cushion: a muted low thud with a little cloth noise."""
    n = int(RATE * 0.16)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / RATE
        f = 170 - 60 * min(1.0, t / 0.05)
        s = math.sin(2 * math.pi * f * t) * env_exp(t, 0.035)
        s += 0.4 * math.sin(2 * math.pi * 92 * t) * env_exp(t, 0.05)
        lp += 0.08 * ((rng.random() * 2 - 1) - lp)
        s += lp * 1.6 * env_exp(t, 0.02)
        out.append(s)
    return fade_out(out)


def pocket(rng: random.Random) -> list[float]:
    """Drop into the pocket: a hollow thunk, then a short roll/rattle."""
    n = int(RATE * 0.42)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / RATE
        s = math.sin(2 * math.pi * 118 * t) * env_exp(t, 0.06)
        s += 0.5 * math.sin(2 * math.pi * 236 * t + 0.3) * env_exp(t, 0.04)
        lp += 0.15 * ((rng.random() * 2 - 1) - lp)
        roll = 0.0
        if t > 0.06:
            tt = t - 0.06
            roll = lp * 0.9 * env_exp(tt, 0.12) * (0.6 + 0.4 * math.sin(2 * math.pi * 26 * tt))
        out.append(s + roll)
    return fade_out(out, 20)


def cue_strike(rng: random.Random) -> list[float]:
    """Leather tip on the cue ball: a soft woody 'tok'."""
    n = int(RATE * 0.07)
    out = []
    for i in range(n):
        t = i / RATE
        s = math.sin(2 * math.pi * 1180 * t) * env_exp(t, 0.008)
        s += 0.6 * math.sin(2 * math.pi * 2650 * t) * env_exp(t, 0.005)
        s += 0.5 * math.sin(2 * math.pi * 420 * t) * env_exp(t, 0.014)
        s += (rng.random() * 2 - 1) * 0.35 * env_exp(t, 0.0015)
        out.append(s)
    return fade_out(out)


def tone(freq: float, dur: float, decay: float, bright: float = 0.3) -> list[float]:
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        attack = min(1.0, t / 0.004)
        s = math.sin(2 * math.pi * freq * t) + bright * math.sin(2 * math.pi * freq * 2.01 * t) * env_exp(t, decay * 0.5)
        s += 0.12 * math.sin(2 * math.pi * freq * 3.0 * t) * env_exp(t, decay * 0.3)
        out.append(s * attack * env_exp(t, decay))
    return out


def mix(parts: list[tuple[float, list[float]]], total: float) -> list[float]:
    out = [0.0] * int(RATE * total)
    for start, samples in parts:
        o = int(RATE * start)
        for i, s in enumerate(samples):
            if o + i < len(out):
                out[o + i] += s
    return fade_out(out, 30)


def win() -> list[float]:
    notes = [523.25, 659.25, 783.99, 1046.5]
    parts = [(k * 0.11, tone(f, 0.9, 0.32)) for k, f in enumerate(notes)]
    parts.append((0.44, tone(1318.5, 0.8, 0.4, 0.2)))
    return mix(parts, 1.3)


def lose() -> list[float]:
    notes = [392.0, 311.13, 261.63]
    return mix([(k * 0.18, tone(f, 0.8, 0.3, 0.15)) for k, f in enumerate(notes)], 1.2)


def turn() -> list[float]:
    return mix([(0.0, tone(659.25, 0.4, 0.14)), (0.09, tone(880.0, 0.45, 0.16))], 0.6)


def tap() -> list[float]:
    return fade_out(tone(1760.0, 0.05, 0.012, 0.1))


def coins(rng: random.Random) -> list[float]:
    parts = []
    t = 0.0
    for _ in range(6):
        f = rng.uniform(2600, 3600)
        n = int(RATE * 0.25)
        samples = [
            (math.sin(2 * math.pi * f * (i / RATE)) + 0.5 * math.sin(2 * math.pi * f * 1.47 * (i / RATE)))
            * env_exp(i / RATE, 0.05)
            for i in range(n)
        ]
        parts.append((t, samples))
        t += rng.uniform(0.04, 0.08)
    return mix(parts, 0.75)


def main() -> None:
    rng = random.Random(8)
    write("ball_hit", ball_hit(rng))
    write("cushion", cushion(rng), 0.85)
    write("pocket", pocket(rng))
    write("cue_strike", cue_strike(rng), 0.8)
    write("tap", tap(), 0.6)
    write("win", win(), 0.75)
    write("lose", lose(), 0.7)
    write("turn", turn(), 0.6)
    write("coins", coins(rng), 0.7)
    for p in sorted(OUT.glob("*.wav")):
        print(f"{p.name:16s} {p.stat().st_size / 1024:6.1f} KiB")


if __name__ == "__main__":
    main()
