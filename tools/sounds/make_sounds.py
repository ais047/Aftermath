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


def ring(hz, seconds, time_constant, amount):
    """A bit of metal ringing: the gun's own parts."""
    x = t(seconds)
    return np.sin(2 * np.pi * hz * x) * decay(seconds, time_constant) * amount


def click(rng, seconds_in, total, tone=(1500, 7000), amount=0.3, length=0.012):
    """A mechanical click (slide, bolt, pump) this far in."""
    return at(filt(noise(rng, length), 'band', tone) * decay(length, length / 5), seconds_in, total) * amount


# Low punch (Hz), blast decay (s), crack brightness (Hz), action timing (s).
GUNS = {
    'pistol': (118, 0.041, 6200, 0.047),
    'smg': (136, 0.029, 5100, 0.033),
    'carbine': (91, 0.057, 8800, 0.061),
    'shotgun': (72, 0.096, 4100, 0.42),
}


def burst(rng, seconds, band, falloff, attack=0.0003):
    """Match the energy of narrow bass bands to the wider noise layers."""
    samples = filt(noise(rng, seconds), 'band', band)
    return samples / np.std(samples) * decay(seconds, falloff, attack)


def gunshot(rng, gun, quiet):
    bass, body, top, cycle = GUNS[gun]
    bass *= rng.uniform(0.95, 1.05)
    body *= rng.uniform(0.91, 1.09)
    if quiet:
        body *= 0.62
    length = 0.24 + body * 8
    # A brief pressure wave, then irregular low-mid energy that carries
    # the impact on small speakers without a sustained bass note.
    x = t(length)
    phase = 2 * np.pi * bass * (x + 0.007 * (1 - np.exp(-x / 0.006)))
    punch = np.sin(phase) * decay(length, body * 0.48)
    weight = burst(rng, length, (bass * 0.68, bass * 2.7), body, 0.002)
    bark = burst(rng, length, (240, 850 if quiet else 2050), body * 0.62)
    crack = burst(rng, length, (1500, top), 0.004 if quiet else 0.009)
    if quiet:
        # Short gas release and the sound of the action cycling.
        vent = burst(rng, length, (500, 1550), 0.019, 0.004)
        muzzle = punch + 0.46 * weight + 0.35 * bark + 0.29 * vent
        muzzle += crack * (0.48 if gun == 'carbine' else 0.18)
    else:
        muzzle = punch + 0.64 * weight + 0.72 * bark + 0.86 * crack
    muzzle = np.tanh(muzzle * 1.35)

    # Staggered returns build a single broad bang. Godot adds the room.
    reflected = filt(muzzle, 'band', (90, 1950 if quiet else 3400))
    returns = np.zeros_like(muzzle)
    for delay, level in [(0.011, 0.48), (0.028, 0.35), (0.064, 0.24), (0.114, 0.13)]:
        returns += at(reflected, delay * rng.uniform(0.86, 1.14), length) * level
    tail = burst(rng, length, (90, 1250), body * 1.9, 0.036)
    blast = muzzle + (returns + 0.24 * tail) * (0.25 if quiet else 1.0)

    # The slide or bolt hits its stop, then seats. A pump has a longer scrape.
    metal = burst(rng, 0.075, (1700, 7800), 0.005)
    clack = burst(rng, 0.09, (420, 2100), 0.009)
    action = at(metal, 0.006, length) + at(clack, cycle, length)
    action += at(metal * 0.65, cycle + 0.005, length)
    if gun == 'shotgun':
        action += at(burst(rng, 0.14, (600, 4500), 0.048, 0.02), cycle, length)
        action += at(clack, cycle + 0.145, length)
    shot = blast + action * (0.49 if quiet else 0.20)
    return filt(np.tanh(shot * 1.35), 'high', 38)


def build_guns():
    for gun in GUNS:
        for take in range(3):
            for quiet in (False, True):
                name = f"{gun}{'_sup' if quiet else ''}_{take}"
                rng = np.random.default_rng(list(name.encode()))
                save(name, gunshot(rng, gun, quiet), 0.78 if quiet else 0.94)


def door_slam(rng):
    """The swinging door hits its stop, then the hardware rattles."""
    hit = filt(noise(rng, 0.28), 'low', 620) * decay(0.28, 0.041)
    latch = ring(1670, 0.13, 0.02, 0.065)
    return mix(hit, ring(109, 0.28, 0.052, 0.24),
               at(latch, 0.012, 0.28), at(latch * 0.45, 0.049, 0.28))


def build():
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(7)
    gear_rng = np.random.default_rng(31)
    build_guns()
    # Preserve the existing non-weapon takes after splitting off the gun RNG.
    rng.bit_generator.advance(856368)
    # Training: a paint marker's pop.
    for v in range(2):
        pop = filt(noise(rng, 0.06), 'band', (900, 3500)) * decay(0.06, 0.008)
        marker_click = filt(noise(rng, 0.005), 'high', 4000) * 0.5
        save(f'paint_{v}', mix(pop, marker_click), 0.6)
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
    debris += at(door_slam(gear_rng), 0.24, 1.8)
    save('breach', room(mix(boom, sub, debris), rng, 0.9, 0.6, 2000))
    # Door kicked: a thud and splintering wood.
    for v in range(2):
        thud = np.sin(2 * np.pi * rng.uniform(70, 90) * t(0.25)) * decay(0.25, 0.05)
        hit = filt(noise(rng, 0.25), 'low', 1200) * decay(0.25, 0.04)
        crack = np.zeros(int(0.5 * RATE))
        for k in range(6):
            crack += at(filt(noise(rng, 0.04), 'band', (800, 4000)) * decay(0.04, 0.01) * rng.uniform(0.2, 0.5), rng.uniform(0.0, 0.15), 0.5)
        crack += at(door_slam(gear_rng), gear_rng.uniform(0.18, 0.22), 0.5)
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
        cloth = filt(noise(gear_rng, 0.24), 'band', (650, 3600)) * decay(0.24, 0.06, 0.04)
        buckle = click(gear_rng, 0.105, 0.24, amount=0.07)
        save(f'step_{v}', mix(heel, toe, cloth * 0.13, buckle), 0.48)
    # Reloads: the magazine out, and in.
    out = mix(filt(noise(rng, 0.03), 'band', (1500, 6000)) * decay(0.03, 0.004),
              at(filt(noise(rng, 0.06), 'band', (400, 2000)) * decay(0.06, 0.01) * 0.6, 0.05, 0.15))
    save('mag_out', mix(out, at(ring(820, 0.15, 0.026, 0.1), 0.052, 0.22)), 0.55)
    seat = mix(filt(noise(rng, 0.05), 'band', (600, 4000)) * decay(0.05, 0.006),
               at(filt(noise(rng, 0.03), 'high', 3000) * decay(0.03, 0.003) * 0.8, 0.1, 0.2))
    save('mag_in', mix(seat, at(ring(320, 0.16, 0.024, 0.25), 0.094, 0.26)), 0.62)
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
    static = filt(noise(gear_rng, 0.32), 'band', (400, 3200)) * decay(0.32, 0.095)
    save('radio', mix(tone, squelch, static * 0.23, click(gear_rng, 0, 0.1)), 0.4)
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
