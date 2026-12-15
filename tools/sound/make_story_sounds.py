"""Makes the three sounds of the opening story into assets/sounds/.

- story_rain.wav: a soft rain made here from filtered noise and drops
  (seamless loop, 8 s), played under the funeral and the Shen at the gate.
- spark_chime.wav: a crystal chime made here from a few inharmonic partials,
  when the guide spark comes out.
- lamp_crackle.wav: the lamp catching and crackling once, cut from the CC0
  "Fire crackling" of OpenGameArt (art_bases/sound_candidates/fire/).

Run from the project folder: python3 tools/sound/make_story_sounds.py
"""
import wave
import numpy as np

RATE = 44100
OUT = "assets/sounds/"


def save(name, samples):
    samples = np.clip(samples, -1.0, 1.0)
    data = (samples * 32767).astype("<i2")
    with wave.open(OUT + name, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def lowpass(x, cut):
    a = np.exp(-2.0 * np.pi * cut / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def rain():
    rng = np.random.default_rng(7)
    seconds = 8.0
    n = int(RATE * seconds)
    hiss = lowpass(rng.standard_normal(n), 2500.0)
    hiss -= lowpass(hiss, 250.0)  # no rumble
    hiss /= np.abs(hiss).max()
    hiss *= 0.35
    drops = np.zeros(n)
    for _ in range(int(seconds * 22)):
        at = rng.integers(0, n)
        length = int(RATE * rng.uniform(0.008, 0.025))
        pitch = rng.uniform(1800.0, 4200.0)
        t = np.arange(length) / RATE
        drop = np.sin(2 * np.pi * pitch * t) * np.exp(-t * rng.uniform(150, 300)) * rng.uniform(0.05, 0.18)
        end = min(n, at + length)
        drops[at:end] += drop[: end - at]
    sound = hiss + drops
    # Seamless loop: the end fades into the start.
    blend = int(RATE * 0.5)
    ramp = np.linspace(0.0, 1.0, blend)
    sound[:blend] = sound[:blend] * ramp + sound[-blend:] * (1 - ramp)
    sound = sound[:-blend]
    save("story_rain.wav", sound / np.abs(sound).max() * 0.45)


def chime():
    seconds = 2.2
    t = np.arange(int(RATE * seconds)) / RATE
    base = 1567.98  # G6
    sound = np.zeros_like(t)
    for ratio, level, decay in [(1.0, 1.0, 2.2), (2.76, 0.45, 3.5), (5.40, 0.22, 5.0), (8.93, 0.10, 7.0)]:
        sound += level * np.sin(2 * np.pi * base * ratio * t) * np.exp(-t * decay)
    sound *= np.minimum(1.0, t / 0.004)
    sound *= 1.0 + 0.04 * np.sin(2 * np.pi * 5.0 * t)  # a faint shimmer
    save("spark_chime.wav", sound / np.abs(sound).max() * 0.3)


def crackle():
    with wave.open("art_bases/sound_candidates/fire/oga-fire-crackling/crackle.wav") as w:
        raw = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768.0
    piece = raw[: int(RATE * 1.3)].copy()
    piece = lowpass(lowpass(piece, 5000.0), 5000.0)
    fade_in = int(RATE * 0.01)
    fade_out = int(RATE * 0.5)
    piece[:fade_in] *= np.linspace(0, 1, fade_in)
    piece[-fade_out:] *= np.linspace(1, 0, fade_out)
    save("lamp_crackle.wav", piece / np.abs(piece).max() * 0.35)


rain()
chime()
crackle()
print("ok")
