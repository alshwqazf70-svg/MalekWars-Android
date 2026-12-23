#!/usr/bin/env python3
"""Synthesises every sound effect and the music loop from scratch (original,
no samples), writing 22.05 kHz mono 16-bit WAV files to assets/audio."""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
random.seed(7)


def write(name, samples, peak=0.8):
    top = max(1e-6, max(abs(s) for s in samples))
    data = b"".join(struct.pack("<h", int(s / top * peak * 32767)) for s in samples)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)


def tone(dur, f0, f1=None, decay=6.0, wave_fn="sine", noise=0.0, attack=0.004):
    n = int(dur * RATE)
    out, ph, lp = [], 0.0, 0.0
    f1 = f0 if f1 is None else f1
    for i in range(n):
        t = i / RATE
        k = i / n
        f = f0 * (f1 / f0) ** k
        ph += f / RATE
        if wave_fn == "square":
            v = 0.5 if ph % 1 < 0.5 else -0.5
        elif wave_fn == "tri":
            v = 4 * abs(ph % 1 - 0.5) - 1
        else:
            v = math.sin(math.tau * ph)
        if noise:
            lp += (random.uniform(-1, 1) - lp) * 0.35
            v = v * (1 - noise) + lp * noise * 2
        env = min(1.0, t / attack) * math.exp(-decay * t) * min(1.0, (dur - t) / 0.01)
        out.append(v * env)
    return out


def mix(*layers):
    n = max(len(start_layer[1]) + int(start_layer[0] * RATE) for start_layer in layers)
    out = [0.0] * n
    for start, layer in layers:
        o = int(start * RATE)
        for i, v in enumerate(layer):
            out[o + i] += v
    return out


def arpeggio(notes, step, dur, kind="tri"):
    return mix(*[(i * step, tone(dur, f, decay=5, wave_fn=kind)) for i, f in enumerate(notes)])


def music():
    bpm = 112
    beat = 60.0 / bpm
    bars = 8
    total = int(bars * 4 * beat * RATE)
    out = [0.0] * total

    def add(start, layer, gain):
        o = int(start * RATE)
        for i, v in enumerate(layer):
            out[(o + i) % total] += v * gain

    hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)
    # Original progression in D (hijaz-flavoured): D, Eb, Cm, D.
    chords = [[50, 54, 57], [51, 55, 58], [48, 51, 55], [50, 54, 57]] * 2
    melody = [
        [74, None, 75, 78, None, 75, 74, None], [75, None, 79, 82, None, 79, 75, None],
        [72, None, 75, 79, 75, None, 72, None], [74, 75, 78, 75, 74, None, None, None],
        [78, None, 79, 81, None, 79, 78, None], [79, None, 82, 79, 75, None, 79, None],
        [75, 72, 75, 79, None, 75, 72, None], [74, None, 78, 75, 74, None, None, None],
    ]
    kick = tone(0.18, 120, 45, decay=18)
    tek = tone(0.07, 900, 600, decay=50, noise=0.8)
    hat = tone(0.03, 5000, decay=90, noise=1.0)
    for bar in range(bars):
        start = bar * 4 * beat
        chord = chords[bar]
        for b in range(4):
            add(start + b * beat, tone(beat * 0.9, hz(chord[0] - 12), decay=4, wave_fn="tri"), 0.34)
        # Maqsum-like frame drum: D T _ T D _ T _
        for i, hit in enumerate(["D", "T", "", "T", "D", "", "T", ""]):
            at = start + i * beat / 2
            if hit == "D":
                add(at, kick, 0.7)
            elif hit == "T":
                add(at, tek, 0.25)
            add(at + beat / 4, hat, 0.07)
        for i, note in enumerate(melody[bar]):
            if note:
                add(start + i * beat / 2, tone(beat * 0.7, hz(note), decay=5, wave_fn="tri"), 0.2)
        for n in chord:
            add(start, tone(beat * 3.8, hz(n + 12), decay=0.6, attack=0.2), 0.05)
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    write("fire", tone(0.07, 520, 260, decay=30, noise=0.15), 0.35)
    write("gate", tone(0.12, 660, 1320, decay=16, wave_fn="tri"), 0.5)
    write("gate_bad", tone(0.16, 330, 150, decay=12, wave_fn="square"), 0.35)
    write("hit", tone(0.08, 220, 90, decay=30, noise=0.6), 0.45)
    write("pop", tone(0.09, 380, 900, decay=28), 0.35)
    write("tower_hit", tone(0.1, 160, 70, decay=22, noise=0.45), 0.55)
    write("tower_down", mix((0, tone(0.9, 120, 30, decay=3.5, noise=0.7)), (0.05, tone(0.6, 80, 40, decay=4))), 0.9)
    write("base_hit", tone(0.22, 130, 55, decay=12, wave_fn="square", noise=0.25), 0.6)
    write("champion", mix((0, arpeggio([294, 370, 440, 587], 0.07, 0.4, "square")), (0, tone(0.5, 100, 300, decay=4, noise=0.3))), 0.6)
    write("ult", mix((0, tone(1.0, 900, 60, decay=2.5, noise=0.55)), (0.1, tone(0.7, 70, 35, decay=3))), 0.85)
    write("boss", mix((0, tone(1.0, 98, 73, decay=2, wave_fn="square")), (0.25, tone(0.8, 92, 69, decay=2.5, wave_fn="square"))), 0.55)
    write("win", arpeggio([587, 740, 880, 1175, 880, 1175], 0.11, 0.55), 0.7)
    write("lose", arpeggio([440, 415, 370, 294], 0.2, 0.6), 0.6)
    write("click", tone(0.05, 900, 700, decay=50), 0.4)
    write("coin", arpeggio([988, 1319], 0.06, 0.2, "sine"), 0.45)
    write("music", music(), 0.55)


if __name__ == "__main__":
    main()
