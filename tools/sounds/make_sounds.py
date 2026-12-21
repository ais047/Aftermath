"""Builds the game's sound effects in code (no recordings), like the models:
noise, tones and envelopes, filtered and mixed. Writes 16-bit mono WAVs to
assets/sounds/. Run from the repo root with a Python that has numpy and scipy:

    python tools/sounds/make_sounds.py

Every sound is named after what makes it; some have variants (name_0, name_1, ...)
that Sfx picks between at random. Each gun has its own sound, and a suppressed one
(name_sup_0, ...). Same seeds every time.
"""
import os
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'sounds')


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(rng, seconds):
    return rng.uniform(-1.0, 1.0, int(seconds * RATE))


def filt(x, kind, freq, order=2):
    """Butterworth filter: 'low', 'high' or 'band' (freq a pair)."""
    sos = butter(order, freq, btype=kind, fs=RATE, output='sos')
    return sosfilt(sos, x)


def decay(seconds, time_constant, attack=0.0005):
    x = t(seconds)
    env = np.exp(-x / time_constant)
    if attack > 0:
        env *= np.clip(x / attack, 0.0, 1.0)
    return env


def pad(x, seconds):
    n = int(seconds * RATE)
    return np.pad(x, (0, max(0, n - len(x))))[:max(n, len(x))]


def mix(*parts):
    n = max(len(p) for p in parts)
    return sum(np.pad(p, (0, n - len(p))) for p in parts)


def at(x, seconds, total):
    """x placed `seconds` into a silence `total` long."""
    out = np.zeros(int(total * RATE))
    start = int(seconds * RATE)
    end = min(len(out), start + len(x))
    out[start:end] += x[:end - start]
    return out


def room(x, rng, length=0.35, amount=0.25, tone=2500):
    """A small room's reflections: decaying filtered noise convolved in."""
    tail = filt(noise(rng, length), 'low', tone) * decay(length, length / 5, 0)
    tail[0] = 0
    wet = fftconvolve(x, tail) * amount / max(1e-9, np.abs(tail).sum() ** 0.5)
    return mix(x, wet)


def save(name, x, peak=0.9):
    x = np.asarray(x, dtype=np.float64)
    # Fade the very end so nothing clicks.
    fade = min(len(x), int(0.01 * RATE))
    x[-fade:] *= np.linspace(1, 0, fade)
    x = x / max(1e-9, np.abs(x).max()) * peak
    data = (x * 32767).astype('<i2')
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def gunshot(rng, crack, body, body_tone, thump_hz, thump_len, tail, length):
    """crack: the supersonic snap; body: the blast; thump: the low punch."""
    snap = filt(noise(rng, 0.02), 'high', 2500) * decay(0.02, 0.0025) * crack
    blast = filt(noise(rng, length), 'low', body_tone, 1) * decay(length, body, 0.0003)
    x = t(thump_len)
    thump = np.sin(2 * np.pi * thump_hz * x * (1 - 0.3 * x / thump_len)) * decay(thump_len, thump_len / 4, 0.001) * 0.8
    shot = mix(snap, blast, thump)
    return room(pad(shot, length), rng, tail, 0.5)


def ring(hz, seconds, time_constant, amount):
    """A bit of metal ringing: the gun's own parts."""
    x = t(seconds)
    return np.sin(2 * np.pi * hz * x) * decay(seconds, time_constant) * amount


def click(rng, seconds_in, total, tone=(1500, 7000), amount=0.3, length=0.012):
    """A mechanical click (slide, bolt, pump) this far in."""
    return at(filt(noise(rng, length), 'band', tone) * decay(length, length / 5), seconds_in, total) * amount


def pistol(rng, quiet):
    """Cluck 19: a flat, snappy pop and the slide slamming back; suppressed, a
    hollow cough with the slide louder than the shot."""
    if quiet:
        cough = filt(noise(rng, 0.25), 'low', 900, 2) * decay(0.25, 0.018, 0.001)
        shot = mix(cough, click(rng, 0.004, 0.25, amount=0.55, length=0.01), click(rng, 0.045, 0.25, (900, 5000), 0.6, 0.02))
        return room(shot, rng, 0.15, 0.25)
    shot = mix(gunshot(rng, 0.7, 0.028, 3400, 145, 0.07, 0.3, 0.45), click(rng, 0.035, 0.45, amount=0.25),
               ring(2400, 0.45, 0.012, 0.08))
    return shot


def smg(rng, quiet):
    """Stubby 9 mm: thinner and quicker, the bolt chattering; suppressed, a soft
    thup and the bolt doing most of the talking."""
    if quiet:
        thup = filt(noise(rng, 0.2), 'band', (180, 1200)) * decay(0.2, 0.014, 0.001)
        shot = mix(thup, click(rng, 0.006, 0.2, (2000, 8000), 0.7, 0.008), click(rng, 0.028, 0.2, (1200, 6000), 0.5, 0.01),
                   ring(3100, 0.2, 0.01, 0.12))
        return room(shot, rng, 0.12, 0.2)
    shot = mix(gunshot(rng, 0.5, 0.02, 3800, 170, 0.05, 0.22, 0.32), click(rng, 0.018, 0.32, (2500, 9000), 0.3, 0.008),
               ring(3100, 0.32, 0.008, 0.1))
    return shot


def carbine(rng, quiet):
    """The carbine: a hard supersonic crack, a ringing receiver and a long room tail;
    suppressed, the crack of the round is still there, the blast isn't."""
    if quiet:
        crack = filt(noise(rng, 0.02), 'high', 3500) * decay(0.02, 0.002) * 0.7
        body = filt(noise(rng, 0.3), 'low', 1400) * decay(0.3, 0.02, 0.001) * 0.6
        shot = mix(crack, body, click(rng, 0.03, 0.3, (1000, 5000), 0.35, 0.015), ring(1150, 0.3, 0.03, 0.08))
        return room(shot, rng, 0.25, 0.3)
    shot = gunshot(rng, 1.4, 0.034, 4400, 92, 0.1, 0.45, 0.6)
    return mix(shot, ring(1150, 0.6, 0.05, 0.1), ring(2900, 0.6, 0.02, 0.05))


def shotgun(rng, quiet):
    """The pump: a deep, wide boom that fills the room, then the pump racked; even
    suppressed it's a big muffled thump."""
    if quiet:
        boom = filt(noise(rng, 0.6), 'low', 700, 2) * decay(0.6, 0.06, 0.001)
        thump = np.sin(2 * np.pi * 60 * t(0.3)) * decay(0.3, 0.06) * 0.8
        shot = mix(boom, thump, click(rng, 0.38, 0.75, (500, 3000), 0.35, 0.05), click(rng, 0.5, 0.75, (700, 4000), 0.35, 0.04))
        return room(shot, rng, 0.35, 0.35)
    shot = gunshot(rng, 0.6, 0.085, 2000, 58, 0.2, 0.6, 0.95)
    rack = mix(click(rng, 0.55, 0.95, (500, 3000), 0.2, 0.05), click(rng, 0.68, 0.95, (700, 4000), 0.22, 0.04))
    return mix(shot, rack)


GUNS = dict(pistol=pistol, smg=smg, carbine=carbine, shotgun=shotgun)


def build():
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(7)
    for v in range(3):
        for gun in GUNS:
            save(f'{gun}_{v}', GUNS[gun](rng, False))
            save(f'{gun}_sup_{v}', GUNS[gun](rng, True), 0.55)
    # Training: a paint marker's pop.
    for v in range(2):
        pop = filt(noise(rng, 0.06), 'band', (900, 3500)) * decay(0.06, 0.008)
        click = filt(noise(rng, 0.005), 'high', 4000) * 0.5
        save(f'paint_{v}', mix(pop, click), 0.6)
    # Flashbang: a huge flat bang, then the room ringing with it.
    bang = filt(noise(rng, 1.6), 'low', 5000, 1) * decay(1.6, 0.12, 0.0002)
    low = np.sin(2 * np.pi * 45 * t(0.5)) * decay(0.5, 0.12) * 0.9
    save('flashbang', room(mix(bang, low), rng, 0.8, 0.8, 3000))
    # Breaching charge: a deep boom and bits of door coming down.
    boom = filt(noise(rng, 1.8), 'low', 900, 2) * decay(1.8, 0.25, 0.001) * 1.5
    sub = np.sin(2 * np.pi * 38 * t(0.8)) * decay(0.8, 0.2) * 1.2
    debris = np.zeros(int(1.8 * RATE))
    for k in range(26):
        bit = filt(noise(rng, 0.03), 'band', (1500, 6000)) * decay(0.03, 0.006) * rng.uniform(0.05, 0.25)
        debris += at(bit, rng.uniform(0.15, 1.4), 1.8)
    save('breach', room(mix(boom, sub, debris), rng, 0.9, 0.6, 2000))
    # Door kicked: a thud and splintering wood.
    for v in range(2):
        thud = np.sin(2 * np.pi * rng.uniform(70, 90) * t(0.25)) * decay(0.25, 0.05)
        hit = filt(noise(rng, 0.25), 'low', 1200) * decay(0.25, 0.04)
        crack = np.zeros(int(0.5 * RATE))
        for k in range(6):
            crack += at(filt(noise(rng, 0.04), 'band', (800, 4000)) * decay(0.04, 0.01) * rng.uniform(0.2, 0.5), rng.uniform(0.0, 0.15), 0.5)
        save(f'kick_{v}', room(mix(thud, hit, crack), rng, 0.4, 0.4))
    # Door opened by the handle: the latch, then a short creak.
    latch = filt(noise(rng, 0.03), 'band', (1500, 5000)) * decay(0.03, 0.004)
    x = t(0.7)
    freq = 380 + 160 * np.sin(2 * np.pi * 1.3 * x) + 30 * filt(noise(rng, 0.7), 'low', 20)
    phase = np.cumsum(2 * np.pi * freq / RATE)
    creak = filt(np.sign(np.sin(phase)) * (0.5 + 0.5 * np.abs(filt(noise(rng, 0.7), 'low', 30)) * 4), 'band', (300, 2500))
    creak *= np.sin(np.pi * x / 0.7) ** 2 * 0.25
    save('door_open', mix(latch, at(creak, 0.08, 0.8)), 0.5)
    # A lock being picked: little metal ticks.
    for v in range(3):
        ticks = np.zeros(int(0.6 * RATE))
        for k in range(rng.integers(2, 5)):
            tick = filt(noise(rng, 0.008), 'high', 5000) * decay(0.008, 0.0012)
            ticks += at(tick * rng.uniform(0.4, 1.0), rng.uniform(0.0, 0.5), 0.6)
        save(f'pick_{v}', ticks, 0.35)
    # The lock gives.
    save('unlock', mix(filt(noise(rng, 0.05), 'band', (1200, 5000)) * decay(0.05, 0.008),
                       at(filt(noise(rng, 0.04), 'band', (700, 3000)) * decay(0.04, 0.008) * 0.7, 0.09, 0.2)), 0.5)
    # Haligan: steel grinding into the frame, then it pops.
    x = t(1.1)
    grind = filt(noise(rng, 1.1), 'band', (300, 1800)) * (0.3 + 0.7 * np.abs(np.sin(2 * np.pi * 2.2 * x))) * 0.35
    groan = np.sin(2 * np.pi * (140 + 40 * x) * x) * 0.2 * np.sin(np.pi * x / 1.1)
    pop = at(filt(noise(rng, 0.2), 'low', 2500) * decay(0.2, 0.03), 0.95, 1.3)
    save('pry', room(mix(grind, groan, pop), rng, 0.3, 0.3), 0.7)
    # Footsteps: soft heel and toe.
    for v in range(4):
        heel = filt(noise(rng, 0.08), 'low', rng.uniform(500, 900)) * decay(0.08, 0.012)
        toe = at(filt(noise(rng, 0.05), 'band', (300, 2500)) * decay(0.05, 0.008) * 0.4, 0.045, 0.14)
        save(f'step_{v}', mix(heel, toe), 0.4)
    # Reloads: the magazine out, and in.
    out = mix(filt(noise(rng, 0.03), 'band', (1500, 6000)) * decay(0.03, 0.004),
              at(filt(noise(rng, 0.06), 'band', (400, 2000)) * decay(0.06, 0.01) * 0.6, 0.05, 0.15))
    save('mag_out', out, 0.45)
    seat = mix(filt(noise(rng, 0.05), 'band', (600, 4000)) * decay(0.05, 0.006),
               at(filt(noise(rng, 0.03), 'high', 3000) * decay(0.03, 0.003) * 0.8, 0.1, 0.2))
    save('mag_in', seat, 0.5)
    # Rounds landing: in a body, and in a wall.
    for v in range(3):
        thud = filt(noise(rng, 0.12), 'low', 600) * decay(0.12, 0.02) + np.sin(2 * np.pi * 110 * t(0.12)) * decay(0.12, 0.025) * 0.6
        save(f'hit_body_{v}', thud, 0.55)
        chip = mix(filt(noise(rng, 0.1), 'band', (1500, 7000)) * decay(0.1, 0.012), filt(noise(rng, 0.25), 'band', (2000, 8000)) * decay(0.25, 0.06) * 0.15)
        save(f'hit_wall_{v}', chip, 0.45)
    # Someone hitting the floor.
    fall = mix(filt(noise(rng, 0.4), 'low', 400) * decay(0.4, 0.06),
               np.sin(2 * np.pi * 60 * t(0.3)) * decay(0.3, 0.06) * 0.8,
               at(filt(noise(rng, 0.1), 'band', (500, 3000)) * decay(0.1, 0.02) * 0.3, 0.12, 0.4))
    save('body_fall', fall, 0.6)
    # Cuffs ratcheting on.
    clicks = np.zeros(int(0.5 * RATE))
    for k in range(7):
        clicks += at(filt(noise(rng, 0.01), 'band', (2500, 8000)) * decay(0.01, 0.0015), 0.05 + k * 0.045, 0.5)
    save('cuffs', clicks, 0.4)
    # Radio: the key-up squelch and a breath of static.
    squelch = filt(noise(rng, 0.12), 'band', (1200, 4000)) * decay(0.12, 0.04, 0.002)
    tone = np.sin(2 * np.pi * 1800 * t(0.03)) * decay(0.03, 0.01) * 0.5
    save('radio', mix(tone, squelch), 0.35)
    # A scuffle: cloth, a grunt of effort.
    for v in range(2):
        x = t(0.5)
        rustle = filt(noise(rng, 0.5), 'band', (400, 3000)) * np.abs(np.sin(2 * np.pi * rng.uniform(5, 8) * x)) * 0.5
        f0 = rng.uniform(110, 150)
        grunt = filt(np.sign(np.sin(2 * np.pi * f0 * x * (1 - 0.15 * x))), 'band', (200, 1200)) * decay(0.5, 0.1, 0.02) * 0.4
        save(f'scuffle_{v}', mix(rustle, grunt), 0.5)
    # Menu click.
    save('ui_click', np.sin(2 * np.pi * 1400 * t(0.04)) * decay(0.04, 0.008), 0.25)
    save('ui_back', np.sin(2 * np.pi * 900 * t(0.05)) * decay(0.05, 0.01), 0.25)


if __name__ == '__main__':
    build()
    print('sounds in', os.path.abspath(OUT))
