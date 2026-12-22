"""Render speech offline with piper-tts, numpy, scipy and soundfile.
Run from the project root with the path to en_US-libritts_r-medium.onnx
and its adjacent .onnx.json from rhasspy/piper-voices.
"""
import hashlib
import re
import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from piper_tts import PiperVoice, SynthesisConfig
from scipy.signal import butter, resample, sosfilt

OUT = Path('assets/sounds/voice')
CAST = {'PLAYER': 3, 'ADVISOR': 5, 'DISPATCH': 1, 'OFFICER': 6, 'DEPUTY': 7}


def render(voice, speaker, text, pace, limit=None):
    rate = voice.config.sample_rate
    config = SynthesisConfig(speaker_id=speaker, length_scale=pace)
    spoken = text.capitalize() if text.isupper() else text
    spoken = spoken.replace('ETA ', 'E T A ').replace('NIA', 'N I A')
    chunks = []
    for chunk in voice.synthesize(spoken, config):
        chunks.extend([chunk.audio_float_array, np.zeros(int(rate * 0.09))])
    samples = np.concatenate(chunks)
    active = np.flatnonzero(abs(samples) > 0.012)
    samples = samples[max(0, active[0] - 600):active[-1] + 1200]
    if limit and len(samples) > rate * limit:
        samples = resample(samples, int(rate * limit))
    samples = sosfilt(butter(2, 85, 'high', fs=rate, output='sos'), samples)
    samples = np.tanh(samples * 0.17 / np.std(samples)) * 0.89
    samples[:100] *= np.linspace(0, 1, 100)
    samples[-200:] *= np.linspace(1, 0, 200)
    key = hashlib.sha256(text.encode()).hexdigest()[:12]
    sf.write(OUT / f'{speaker}_{key}.ogg', samples, rate, subtype='VORBIS')


def render_hostiles(voice):
    unit = Path('scenes/units/unit.gd').read_text()
    warnings = unit.split('const WARNINGS:', 1)[1].split('= [', 1)[1].split(']', 1)[0]
    wounds = Path('scripts/ai/wounds.gd').read_text()
    cries = wounds.split('const CRIES :=', 1)[1].split('}', 1)[0]
    lines = set(re.findall(r'"([^"]+)"', warnings + cries))
    lines.update(["Flash!", "Check your fire!", "I'm hit! Don't shoot!", "I'm hit! I'm hit!",
                  "Can't breathe!", "Get off me!", "Okay! Okay! I give up!"])
    for action in ('fugitive', 'panic'):
        source = Path(f'scripts/ai/actions/{action}_action.gd').read_text()
        lines.update(re.findall(r'unit.shout\("([^"]+)"', source))
    for speaker in (19, 22, 17):
        for text in sorted(lines):
            render(voice, speaker, text, 0.86)


def build(model):
    OUT.mkdir(exist_ok=True)
    voice = PiperVoice.load(model)
    render_hostiles(voice)
    if "--hostiles-only" in sys.argv:
        return
    story = Path('scripts/story/story_text.gd').read_text()
    for role, text, suffix in re.findall(r'^\s*\[(\w+), "([^"]+)"(.*)', story, re.M):
        if 'PHONE' in suffix or role not in CAST:
            continue
        timing = re.match(r', ([0-9.]+)', suffix)
        limit = float(timing[1]) - 0.04 if timing else None
        render(voice, CAST[role], text, 0.78 if limit else 0.94, limit)
    calls = Path('scripts/ai/callouts.gd').read_text()
    lines = {'Clear!', 'Man down!'}
    for group in re.findall(r'(?:loud|quiet) = \[([^\]]*)\]', calls):
        for text in re.findall(r'"([^"]+)"', group):
            if text.startswith('Contact %s'):
                lines.update(text % side for side in ('front', 'left', 'right', 'behind us'))
            elif '%s' not in text:
                lines.add(text)
    for speaker in (8, 0):
        for text in sorted(lines):
            render(voice, speaker, text, 0.82)


if __name__ == '__main__':
    build(sys.argv[1])
