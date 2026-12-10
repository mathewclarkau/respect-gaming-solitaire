#!/usr/bin/env python3
"""Synthesise every SFX and the two looping chip melodies. Pure Python, no numpy.

    python tools/gen_sfx.py --out assets --seed 20261210

22050 Hz, mono, 16-bit. Deterministic: noise comes from a seeded random.Random.
"""

import argparse
import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
DEFAULT_SEED = 20261210
TAU = 2.0 * math.pi

NOTE = {
    "C2": 65.41, "E2": 82.41, "G2": 98.00,
    "A2": 110.00, "B2": 123.47,
    "C3": 130.81, "D3": 146.83, "E3": 164.81, "F3": 174.61, "G3": 196.00,
    "G#3": 207.65, "A3": 220.00, "B3": 246.94,
    "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.00,
    "A4": 440.00, "B4": 493.88,
    "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46, "G5": 783.99,
    "A5": 880.00, "C6": 1046.50, "E6": 1318.51,
}


def envelope(index, total, attack=0.006, release=0.025):
    attack_n = max(1, int(attack * SAMPLE_RATE))
    release_n = max(1, int(release * SAMPLE_RATE))
    if index < attack_n:
        return index / attack_n
    if index >= total - release_n:
        return max(0.0, (total - index) / release_n)
    return 1.0


def shape(kind, phase, duty, rng):
    if kind == "square":
        return 1.0 if (phase % 1.0) < duty else -1.0
    if kind == "triangle":
        return 4.0 * abs((phase % 1.0) - 0.5) - 1.0
    if kind == "sine":
        return math.sin(TAU * phase)
    if kind == "noise":
        return rng.uniform(-1.0, 1.0)
    raise ValueError("unknown voice: %s" % kind)


def voice(kind, freq, dur, amp=0.30, duty=0.5, rng=None, end_freq=None,
          vibrato=0.0, wobble=0.0):
    """One note / sweep. ``end_freq`` glides from freq; vibrato is in Hz depth."""
    total = max(1, int(dur * SAMPLE_RATE))
    out = []
    phase = 0.0
    for i in range(total):
        t = i / float(total)
        target = freq if end_freq is None else freq + (end_freq - freq) * t
        if vibrato:
            target *= 1.0 + vibrato * math.sin(TAU * 5.0 * (i / float(SAMPLE_RATE)))
        phase += target / SAMPLE_RATE
        level = amp * envelope(i, total)
        if wobble:
            level *= 0.55 + 0.45 * math.sin(TAU * wobble * (i / float(SAMPLE_RATE)))
        out.append(level * shape(kind, phase, duty, rng))
    return out


def silence(dur):
    return [0.0] * max(1, int(dur * SAMPLE_RATE))


def concat(*parts):
    out = []
    for part in parts:
        out.extend(part)
    return out


def mix_into(buffer, samples, start_sample):
    for i, value in enumerate(samples):
        index = start_sample + i
        if 0 <= index < len(buffer):
            buffer[index] += value


def arpeggio(freqs, step, amp, kind="square", duty=0.5, rng=None):
    parts = []
    for freq in freqs:
        parts.append(voice(kind, freq, step, amp, duty, rng))
    return concat(*parts)


def sfx_flip(rng):
    return voice("square", 660.0, 0.060, 0.28, 0.5, rng, end_freq=880.0)


def sfx_move(rng):
    return concat(voice("triangle", 330.0, 0.040, 0.30, 0.5, rng),
                  voice("triangle", 440.0, 0.040, 0.30, 0.5, rng))


def sfx_foundation(rng):
    return arpeggio([523.25, 659.25, 783.99], 0.050, 0.26, "square", 0.35, rng)


def sfx_shuffle(rng):
    return voice("noise", 1.0, 0.180, 0.22, 0.5, rng, wobble=30.0)


def sfx_undo(rng):
    return voice("triangle", 440.0, 0.090, 0.28, 0.5, rng, end_freq=220.0)


def sfx_hint(rng):
    beep = voice("square", 880.0, 0.030, 0.24, 0.5, rng)
    return concat(beep, silence(0.020), beep)


def sfx_error(rng):
    return voice("square", 110.0, 0.080, 0.30, 0.5, rng)


def sfx_click(rng):
    return voice("square", 1200.0, 0.015, 0.22, 0.5, rng)


def sfx_reveal(rng):
    return arpeggio([1046.50, 1318.51, 1568.00], 0.060, 0.22, "sine", 0.5, rng)


def sfx_drain(rng):
    return voice("square", 220.0, 0.150, 0.30, 0.5, rng, end_freq=110.0)


def sfx_win(rng):
    melody = [("C5", 0.16), ("E5", 0.16), ("G5", 0.16), ("C6", 0.26),
              ("G5", 0.16), ("E6", 0.42)]
    bass = [("C3", 0.32), ("C3", 0.32), ("G3", 0.32), ("C3", 0.32),
            ("G3", 0.32), ("C3", 0.46)]
    lead = []
    low = []
    for name, dur in melody:
        lead.append(voice("square", NOTE[name], dur, 0.26, 0.5, rng, vibrato=0.004))
    for name, dur in bass:
        low.append(voice("triangle", NOTE[name], dur, 0.20, 0.5, rng))
    body = concat(*lead)
    low_end = sum(len(part) for part in low)
    total = max(len(body), low_end) + int(0.45 * SAMPLE_RATE)
    buffer = [0.0] * total
    mix_into(buffer, body, 0)
    cursor = 0
    for part in low:
        mix_into(buffer, part, cursor)
        cursor += len(part)
    return buffer


SFX = {
    "flip": sfx_flip,
    "move": sfx_move,
    "foundation": sfx_foundation,
    "shuffle": sfx_shuffle,
    "undo": sfx_undo,
    "hint": sfx_hint,
    "error": sfx_error,
    "click": sfx_click,
    "reveal": sfx_reveal,
    "drain": sfx_drain,
    "win": sfx_win,
}


def track(progression, bpm, lead_kind, lead_duty, lead_pattern, pad_kind=None,
          hats=False, vibrato=0.0, rng=None):
    """Four bars of 4/4, filling exactly 4 bars so the loop has no trailing silence."""
    beat = 60.0 / bpm
    bar = beat * 4
    total = int(round(bar * 4 * SAMPLE_RATE))
    buffer = [0.0] * total
    for bar_index, chord in enumerate(progression):
        root, third, fifth = (NOTE[name] for name in chord)
        start = int(round(bar_index * bar * SAMPLE_RATE))
        if pad_kind is not None:
            for freq in (root / 2.0, third / 2.0, fifth / 2.0):
                pad = voice(pad_kind, freq, bar, 0.055, 0.5, rng)
                mix_into(buffer, pad, start)
        bass_step = int(round(beat / 2.0 * SAMPLE_RATE))
        bass = voice("triangle", root / 2.0, beat / 2.0, 0.17, 0.5, rng)
        for step in range(8):
            mix_into(buffer, bass, start + step * bass_step)
        pattern = lead_pattern(root, third, fifth)
        cursor = start
        for freq, dur in pattern:
            lead = voice(lead_kind, freq, dur, 0.16, lead_duty, rng, vibrato=vibrato)
            mix_into(buffer, lead, cursor)
            cursor += int(round(dur * SAMPLE_RATE))
        if hats:
            hat = voice("noise", 1.0, 0.035, 0.055, 0.5, rng)
            for off in (0.5, 1.5, 2.5, 3.5):
                mix_into(buffer, hat, start + int(round(off * beat * SAMPLE_RATE)))
    return buffer


def classic_pattern(root, third, fifth):
    quarter = 0.6
    return [(root, quarter), (third, quarter), (fifth, quarter), (third * 2, quarter)]


def midnight_pattern(root, third, fifth):
    eighth = 60.0 / 92.0 / 2.0
    return [(root * 2, eighth), (third * 2, eighth), (fifth * 2, eighth),
            (third * 2, eighth), (root * 2, eighth), (fifth * 2, eighth),
            (third * 2, eighth), (root * 2, eighth)]


def music_classic(rng):
    return track([("C3", "E3", "G3"), ("A2", "C3", "E3"), ("F3", "A3", "C4"),
                  ("G3", "B3", "D4")], 100.0, "square", 0.5, classic_pattern,
                 hats=True, rng=rng)


def music_midnight(rng):
    return track([("A2", "C3", "E3"), ("F3", "A3", "C4"), ("D3", "F3", "A3"),
                  ("E3", "G#3", "B3")], 92.0, "square", 0.25, midnight_pattern,
                 pad_kind="sine", vibrato=0.006, rng=rng)


def write_wav(path, samples):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    frames = bytearray()
    for value in samples:
        clipped = max(-1.0, min(1.0, value))
        frames.extend(struct.pack("<h", int(round(clipped * 32767.0))))
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(bytes(frames))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default="assets", help="output root (default: assets)")
    parser.add_argument("--seed", type=int, default=DEFAULT_SEED)
    args = parser.parse_args()
    rng = random.Random(args.seed)
    audio = os.path.join(args.out, "audio")
    for name in SFX:
        write_wav(os.path.join(audio, "sfx_%s.wav" % name), SFX[name](rng))
    write_wav(os.path.join(audio, "music_classic.wav"), music_classic(rng))
    write_wav(os.path.join(audio, "music_midnight.wav"), music_midnight(rng))
    print("gen_sfx: %d SFX + 2 music loops -> %s" % (len(SFX), args.out))


if __name__ == "__main__":
    main()
