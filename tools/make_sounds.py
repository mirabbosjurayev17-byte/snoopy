#!/usr/bin/env python3
"""Generates Snoopy's start/stop sound variants (44.1 kHz mono 16-bit WAV).

Styles:
  soft  — warm two-note marimba (E5→A5 up, A5→E5 down)
  bell  — soft glass bell (E6→G6 up, C6 down)
  tick  — minimal soft tick (two tiny ticks up, one tick down)
  pop   — water-drop pop (rising blip up, falling blip down)
"""
import math
import os
import struct
import wave

SR = 44100


def note(freq, dur, amp=0.22, attack=0.008, decay=7.5, partials=((1.0, 1.0), (2.0, 0.15))):
    n = int(dur * SR)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / attack) * math.exp(-decay * t)
        tail = min(1.0, (n - i) / (0.012 * SR))
        s = sum(a * math.sin(2 * math.pi * freq * mult * t) for mult, a in partials)
        out.append(amp * env * tail * s)
    return out


def sweep(f0, f1, dur, amp=0.2, attack=0.004, decay=16.0, harmonic=0.1):
    n = int(dur * SR)
    out = []
    phase = 0.0
    ratio = f1 / f0
    for i in range(n):
        t = i / SR
        frac = i / max(1, n - 1)
        f = f0 * (ratio ** frac)
        phase += 2 * math.pi * f / SR
        env = min(1.0, t / attack) * math.exp(-decay * t)
        tail = min(1.0, (n - i) / (0.010 * SR))
        s = math.sin(phase) + harmonic * math.sin(2 * phase)
        out.append(amp * env * tail * s)
    return out


def tick(freq, dur, amp=0.13, decay=85.0):
    n = int(dur * SR)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.002) * math.exp(-decay * t)
        tail = min(1.0, (n - i) / (0.004 * SR))
        out.append(amp * env * tail * math.sin(2 * math.pi * freq * t))
    return out


def silence(dur):
    return [0.0] * int(dur * SR)


def write_wav(path, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    if peak > 0.9:
        samples = [s * 0.9 / peak for s in samples]
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "Resources", "sounds")
    os.makedirs(out_dir, exist_ok=True)

    # Soft marimba
    soft_start = note(659.25, 0.10, amp=0.22, decay=9.0) + note(880.0, 0.22, amp=0.20, decay=7.5)
    soft_stop = note(880.0, 0.09, amp=0.18, decay=10.0) + note(659.25, 0.22, amp=0.19, decay=7.5)

    # Soft glass bell
    bell_partials = ((1.0, 1.0), (2.0, 0.16), (2.76, 0.06), (5.4, 0.025))
    bell_start = note(1318.51, 0.30, amp=0.17, decay=4.6, partials=bell_partials) + \
        note(1567.98, 0.40, amp=0.15, decay=4.2, partials=bell_partials)
    bell_stop = note(1046.5, 0.42, amp=0.16, decay=4.4, partials=bell_partials)

    # Minimal soft ticks
    tick_start = tick(2200, 0.020, amp=0.12) + silence(0.030) + tick(2800, 0.020, amp=0.10) + tick(320, 0.050, amp=0.04)
    tick_stop = tick(1700, 0.025, amp=0.11) + tick(280, 0.050, amp=0.03)

    # Water-drop pop
    pop_start = sweep(380, 920, 0.095, amp=0.20, decay=17.0)
    pop_stop = sweep(900, 360, 0.110, amp=0.17, decay=15.0)

    variants = {
        "soft": (soft_start, soft_stop),
        "bell": (bell_start, bell_stop),
        "tick": (tick_start, tick_stop),
        "pop": (pop_start, pop_stop),
    }
    for style, (start, stop) in variants.items():
        write_wav(os.path.join(out_dir, f"{style}_start.wav"), start)
        write_wav(os.path.join(out_dir, f"{style}_stop.wav"), stop)
    print("wrote", len(variants) * 2, "files to", out_dir)


if __name__ == "__main__":
    main()
