#!/usr/bin/env python3
"""Makes the music and the applause of the award ceremony from nothing but arithmetic, so both are our own.

    tools/make_ceremony_sound.py        writes godot_game/assets/sound/ceremony.ogg and applause.ogg

Needs numpy and ffmpeg.
"""
import subprocess
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "godot_game/assets/sound"
BEAT = 60 / 104
rng = np.random.default_rng(7)


def pitch(note: int) -> float:
    return 440 * 2 ** ((note - 69) / 12)


def add(track: np.ndarray, at: float, sound: np.ndarray, side: float = 0.0, loud: float = 1.0) -> None:
    """Mixes in a sound; what runs over the end comes back at the start, so that the loop has no seam."""
    where = (int(at * RATE) + np.arange(len(sound))) % len(track)
    track[where, 0] += sound * loud * np.sqrt((1 - side) / 2)
    track[where, 1] += sound * loud * np.sqrt((1 + side) / 2)


def brass(note: int, beats: float, bright: float = 1.0) -> np.ndarray:
    t = np.arange(int((beats * BEAT + 0.25) * RATE)) / RATE
    hold = beats * BEAT
    swell = np.minimum(t / 0.045, 1) * np.where(t < hold, 1 - 0.25 * t / hold, 0.75 * np.exp(-(t - hold) * 18))
    tone = np.zeros_like(t)
    for detune in (-0.0025, 0.0, 0.003):
        f = pitch(note) * (1 + detune)
        wobble = 0.0035 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(t / 0.4, 1)
        phase = 2 * np.pi * f * (t + np.cumsum(wobble) / RATE)
        for k in range(1, 11):
            if f * k < 9000:
                # Higher parts come in later and leave sooner, as with real brass.
                tone += np.sin(k * phase) / k * np.minimum(t / (0.02 + 0.008 * k), 1) * np.exp(-k * 0.16 / bright)
    return tone * swell / 3


def strings(note: int, beats: float) -> np.ndarray:
    t = np.arange(int((beats * BEAT + 0.6) * RATE)) / RATE
    hold = beats * BEAT
    swell = np.minimum(t / 0.35, 1) * np.where(t < hold, 1, np.exp(-(t - hold) * 5))
    tone = sum(np.sin(2 * np.pi * pitch(note) * (1 + d) * k * t + d * 900) / k ** 1.4 for d in (-0.004, -0.0015, 0.002, 0.0045) for k in range(1, 7))
    return tone * swell / 4


def drum(low: float, seconds: float, noise: float) -> np.ndarray:
    t = np.arange(int(seconds * RATE)) / RATE
    return (np.sin(2 * np.pi * (low * t + 9 * (1 - np.exp(-t * 14)) / 14)) + noise * rng.uniform(-1, 1, len(t)) * np.exp(-t * 22)) * np.exp(-t * 4.5 / seconds)


def snare(loud: float) -> np.ndarray:
    t = np.arange(int(0.16 * RATE)) / RATE
    hiss = np.diff(rng.uniform(-1, 1, len(t) + 1))
    return (hiss * 0.6 + 0.4 * np.sin(2 * np.pi * 190 * t)) * np.exp(-t * 30) * loud


def cymbal() -> np.ndarray:
    t = np.arange(int(2.4 * RATE)) / RATE
    hiss = np.diff(np.diff(rng.uniform(-1, 1, len(t) + 2)))
    return hiss * np.exp(-t * 2.2) * 0.35


def music() -> np.ndarray:
    bars = 16
    track = np.zeros((int(bars * 4 * BEAT * RATE), 2))
    # Root and third-fifth of each bar: D A Bm G, D/F# G A A, then again to a close on D.
    chords = [(50, 54, 57), (49, 52, 57), (47, 54, 59), (43, 55, 59), (50, 54, 57), (43, 55, 59), (45, 52, 61), (45, 55, 61)] * 2
    chords[-2:] = [(45, 55, 61), (50, 54, 57)]
    # Beats and notes of the melody for 16 bars.
    tune = [(74, 1.5), (69, .5), (74, 1), (78, 1), (76, 1.5), (73, .5), (69, 2), (78, 1.5), (76, .5), (74, 1), (71, 1), (74, 3), (None, 1),
            (81, 1.5), (78, .5), (74, 1), (81, 1), (83, 1.5), (81, .5), (79, 2), (76, 1), (78, 1), (79, 1), (73, 1), (76, 3), (None, 1),
            (74, 1.5), (69, .5), (74, 1), (78, 1), (76, 1.5), (73, .5), (81, 2), (78, 1.5), (76, .5), (74, 1), (78, 1), (83, 3), (None, 1),
            (81, 1.5), (78, .5), (74, 1), (81, 1), (83, 1.5), (81, .5), (79, 1), (83, 1), (81, 1.5), (79, .5), (78, 1), (76, 1), (74, 3), (None, 1)]
    at = 0.0
    for note, beats in tune:
        if note:
            add(track, at * BEAT, brass(note, beats * 0.94), 0.15, 0.34)
            add(track, at * BEAT, brass(note - 12, beats * 0.94, 0.8), -0.3, 0.2)
        at += beats
    assert at == bars * 4, at
    for bar, chord in enumerate(chords):
        start = bar * 4 * BEAT
        for i, note in enumerate(chord):
            add(track, start, strings(note + (12 if i else 0), 4), (-0.5, 0.5, 0.1)[i], 0.11)
            add(track, start, strings(note + 12, 4), (0.4, -0.4, 0.0)[i], 0.07)
        add(track, start, brass(chord[0] - 12 if chord[0] > 47 else chord[0], 1.9, 0.6), 0, 0.3)
        add(track, start + 2 * BEAT, brass(chord[0] - 12 if chord[0] > 47 else chord[0], 1.9, 0.6), 0, 0.24)
        for beat in (0, 2, 2.5):
            add(track, start + beat * BEAT, drum(62, 0.7, 0.25), 0, 0.5 if beat != 2.5 else 0.25)
        for beat, loud in ((1, 1), (1.75, .4), (2, .35), (3, 1), (3.5, .5), (3.75, .6)):
            add(track, start + beat * BEAT, snare(loud), 0.1, 0.22)
        if bar % 8 == 7:
            for k in range(16):
                add(track, start + (2 + k / 8) * BEAT, snare(0.3 + k / 18), 0.1, 0.2)
        if bar % 4 == 0:
            add(track, start, cymbal(), 0.3, 0.5)
    # The echo of a square, wrapped round like everything else.
    wet = np.zeros_like(track)
    for delay, loud in ((0.031, .3), (0.067, .24), (0.113, .2), (0.171, .15), (0.253, .11), (0.37, .07)):
        wet += np.roll(track[:, ::-1], int(delay * RATE), axis=0) * loud
    track = track + wet
    return np.tanh(track / np.abs(track).max() * 1.7) * 0.8


def applause() -> np.ndarray:
    seconds = 9
    track = np.zeros((seconds * RATE, 2))
    for _ in range(90):  # so many people, each clapping steadily in their own way
        beat, tone, side, far = rng.uniform(0.17, 0.27), rng.uniform(800, 2300), rng.uniform(-0.9, 0.9), rng.uniform(0.2, 1)
        t = np.arange(int(0.05 * RATE)) / RATE
        at = rng.uniform(0, beat)
        while at < seconds:
            clap = rng.uniform(-1, 1, len(t)) * np.exp(-t * rng.uniform(90, 170))
            clap = clap * 0.5 + np.sin(2 * np.pi * tone * t + rng.uniform(0, 6)) * np.exp(-t * 190)
            add(track, at, clap, side, far * rng.uniform(0.6, 1))
            at += beat * rng.uniform(0.9, 1.1)
    track += np.roll(track[:, ::-1], int(0.043 * RATE), axis=0) * 0.35
    return np.tanh(track / np.percentile(np.abs(track), 99.7) * 0.9) * 0.75


for name, sound, quality in (("ceremony", music(), "3"), ("applause", applause(), "2")):
    raw = (sound * 32000).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", quality,
                    "-map_metadata", "-1", "-fflags", "+bitexact", OUT / f"{name}.ogg"], input=raw, check=True)
    print(name, f"{len(sound) / RATE:.1f} s, peak {np.abs(sound).max():.2f}, loudness {20 * np.log10(np.sqrt((sound ** 2).mean())):.1f} dB")
