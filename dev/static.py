"""A radio between two stations: noise and crackles made of numbers, 24 seconds that join end to beginning.
python3 dev/static.py <out.ogg>. The one in defilade_radio/sounds was made with it and chosen by listening, so don't make it anew. Needs numpy and ffmpeg."""
import subprocess, sys
import numpy as np

RATE = 44100
SECONDS = 24
N = RATE * SECONDS
dice = np.random.default_rng(521)
hz = np.fft.rfftfreq(N, 1 / RATE)


def band(low, high, tilt):
    """Noise from `low` to `high` Hz that gets softer by `tilt` dB an octave above 1,000. Made as a circle, so it has no beginning."""
    wave = np.fft.rfft(dice.standard_normal(N))
    wave *= 1 / np.sqrt(1 + (low / np.maximum(hz, 1)) ** 6) / np.sqrt(1 + (hz / high) ** 8)
    wave *= 10 ** (-tilt * np.log2(np.maximum(hz, 1000) / 1000) / 20)
    out = np.fft.irfft(wave, N)
    return out / out.std()


def slow(fastest):
    """Wanders between about -1 and 1, at most `fastest` times a second."""
    wave = np.zeros(len(hz), complex)
    some = (hz > 0) & (hz <= fastest)
    wave[some] = dice.standard_normal(some.sum()) + 1j * dice.standard_normal(some.sum())
    out = np.fft.irfft(wave, N)
    return out / np.abs(out).max()


# Two noises, a dark and a bright one, that take turns slowly, as if the air changed.
mix = 0.5 + 0.35 * slow(0.4)
sound = band(260, 2600, 3) * np.sqrt(1 - mix) + band(700, 5200, 4) * np.sqrt(mix)
sound *= 10 ** (2.0 * slow(1.5) / 20)

# Crackles: far lightning, mostly small, now and then a little group.
hits = np.zeros(N)
at = 0.0
while at < SECONDS:
    at += dice.exponential(0.28)
    for _ in range(1 if dice.random() < 0.75 else dice.integers(3, 8)):
        here = int((at + dice.exponential(0.02)) * RATE) % N
        hits[here] += dice.choice([-1, 1]) * min(dice.lognormal(0.0, 0.6), 3.0)
long = np.exp(-np.arange(N) / RATE / 0.0016) * dice.standard_normal(N)
long = np.fft.rfft(long) / np.sqrt(1 + (300 / np.maximum(hz, 1)) ** 4) / np.sqrt(1 + (hz / 4500) ** 6)
crackle = np.fft.irfft(np.fft.rfft(hits) * long, N)
sound += crackle / np.abs(crackle).max() * 5.5

sound = np.tanh(sound / sound.std() / 5) * 5         # nothing jumps out
sound *= 10 ** (-24 / 20) / np.sqrt((sound ** 2).mean())
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-map_metadata", "-1",
                "-c:a", "libvorbis", "-q:a", "4", sys.argv[1]], input=sound.astype(np.float32).tobytes(), check=True)
