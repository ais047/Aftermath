"""Build seamless stereo Ogg loops with numpy, scipy and soundfile."""
from pathlib import Path

import numpy as np
import soundfile as sf

from make_sounds import OUT, RATE, decay, filt, noise, t

BEAT = 0.75
LENGTH = 64 * BEAT


def place(track, sound, start, pan=0.0):
    """Wrap across the bar line so long notes ring into the next loop."""
    stereo = sound[:, None] * np.sqrt([1 - pan, 1 + pan])
    offset = int(start * RATE) % len(track)
    count = min(len(sound), len(track) - offset)
    track[offset:offset + count] += stereo[:count]
    track[:len(sound) - count] += stereo[count:]


def note(midi, duration, attack, sustain, brightness):
    x = t(duration)
    phase = 2 * np.pi * 440 * 2 ** ((midi - 69) / 12) * x
    tone = np.sin(phase + brightness * np.sin(phase * 2.003) * np.exp(-x * 5))
    tone += 0.28 * np.sin(phase * 1.005)
    return tone * decay(duration, sustain, attack) * np.minimum(1, (duration - x) * 6)


def write(name, track):
    track *= 0.8 / np.max(abs(track))
    with sf.SoundFile(Path(OUT) / (name + '.ogg'), 'w', RATE, 2, subtype='VORBIS') as output:
        for start in range(0, len(track), 8192):
            output.write(track[start:start + 8192])


def score():
    rng = np.random.default_rng(52)
    bed = np.zeros((int(LENGTH * RATE), 2))
    pulse = np.zeros_like(bed)
    # D minor, moving the upper voice over a held fifth.
    chords = [(38, 45, 53), (34, 45, 50), (36, 43, 52), (33, 40, 50)]
    for bar in range(8):
        chord = chords[bar % 4]
        start = bar * 8 * BEAT
        for i, pitch in enumerate(chord):
            place(bed, note(pitch, 9, 1.4, 4, 0.38), start, (i - 1) * 0.54)
        for beat, pitch in [(0, 62), (1.5, 69), (3, chord[2] + 12), (6.5, 64 if bar < 4 else 76)]:
            if bar in (2, 7) and beat > 1:
                continue
            pluck = note(pitch, 3.5, 0.008, 0.52, 1.6) * 0.44
            for echo in range(4):
                place(bed, pluck * 0.42 ** echo, start + (beat + echo * 0.75) * BEAT, (-1)**echo * 0.48)
        for step in range(16):
            when = start + step * BEAT / 2
            if step % 4 != 3:
                place(pulse, note(chord[0] + (12 if step % 2 else 0), 0.34, 0.008, 0.105, 0.9), when)
            tick = filt(noise(rng, 0.12), 'band', (3200, 7400)) * decay(0.12, 0.014)
            place(pulse, tick * rng.uniform(0.06, 0.21), when + 0.1875, rng.uniform(-0.7, 0.7))
            if step in (0, 6, 8, 13):
                x = t(0.45)
                place(pulse, np.sin(2*np.pi*(49*x - 1.8*np.exp(-40*x))) * decay(0.45, 0.09), when)
    write('night_watch', bed)
    write('contact_pulse', pulse)


def street():
    rng = np.random.default_rng(74)
    track = np.zeros((int(LENGTH * RATE), 2))
    for i in range(24):
        # Overlapping gusts and distant tyres on pavement.
        envelope = np.sin(np.pi * t(10) / 10) ** 2
        wind = filt(noise(rng, 10), 'band', (65, rng.uniform(180, 520)))
        place(track, wind * envelope, i * 2, rng.uniform(-1, 1))
    for start in (2, 19, 32):
        x = t(9)
        engine = np.sin(2*np.pi*(104*x - 1.7*x*x)) * 0.024
        traffic = engine + filt(noise(rng, 9), 'band', (420, 1400)) * 0.14
        for side in (-1, 1):
            place(track, traffic * np.sin(np.pi*x/9)**2 * (1 + side*(x/4.5-1)), start, side)
    # A two-tone siren several blocks away.
    x = t(12)
    phase = np.cumsum(2*np.pi*(650 + 155*np.sin(2*np.pi*x/3.6))/RATE)
    place(track, np.sin(phase) * np.sin(np.pi*x/12)**2 * 0.009, 26, -0.6)
    write('street', track)


if __name__ == '__main__':
    score()
    street()
