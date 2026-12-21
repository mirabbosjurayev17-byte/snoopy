#!/usr/bin/env python3
"""Generates Snoopy's soft start/stop chimes (44.1 kHz mono 16-bit WAV)."""
import math
import os
import struct
import wave

SR = 44100


def note(freq, dur, amp=0.3, attack=0.006, decay=7.0, harmonic=0.12):
    n = int(dur * SR)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / attack) * math.exp(-decay * t)
        # fade the tail to zero to avoid clicks
        tail = min(1.0, (n - i) / (0.012 * SR))
        s = math.sin(2 * math.pi * freq * t) + harmonic * math.sin(2 * math.pi * freq * 2 * t)
        out.append(amp * env * tail * s)
    return out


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
    # Start: gentle ascending two-note chime (A5 -> D6)
    start = note(880.0, 0.10, amp=0.26, decay=9.0) + note(1174.66, 0.17, amp=0.24, decay=8.0)
    # Stop: gentle descending two-note chime (D6 -> A5)
    stop = note(1174.66, 0.09, amp=0.22, decay=10.0) + note(880.0, 0.19, amp=0.22, decay=7.5)
    write_wav(os.path.join(out_dir, "start.wav"), start)
    write_wav(os.path.join(out_dir, "stop.wav"), stop)
    print("wrote", out_dir)


if __name__ == "__main__":
    main()
