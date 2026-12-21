"""Synthesize every sound effect into assets/sfx/*.wav (all original, no samples).
usage: python tools/make_sounds.py"""
import wave
from pathlib import Path
import numpy as np

SR = 32000
OUT = Path(__file__).resolve().parent.parent / "assets" / "sfx"
rng = np.random.default_rng(7)


def t(sec):
    """Time axis for a sound of this many seconds."""
    return np.arange(int(SR * sec)) / SR


def noise(sec):
    """White noise."""
    return rng.uniform(-1, 1, int(SR * sec))


def band(x, low, high):
    """Keep only low..high Hz, with soft edges."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / (1 + (low / np.maximum(f, 1)) ** 6) / (1 + (f / high) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def env(n, attack, decay):
    """Quick rise then exponential fall, in seconds."""
    x = np.arange(n) / SR
    return np.minimum(1, x / max(attack, 1e-4)) * np.exp(-np.maximum(0, x - attack) / decay)


def sweep(freqs, sec):
    """Phase of a tone gliding through these pitches."""
    x = t(sec)
    f = np.interp(x, np.linspace(0, sec, len(freqs)), freqs)
    return 2 * np.pi * np.cumsum(f) / SR


def saw(phase):
    """Buzzy wave, for voices and rude noises."""
    return 2 * ((phase / (2 * np.pi)) % 1) - 1


def resonate(x, formants):
    """Shape a buzz with vocal-tract style peaks: [(Hz, width, gain)]."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = sum(g / (1 + ((f - c) / w) ** 2) for c, w, g in formants)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


VOWELS = {
    "a": [(730, 90, 1), (1090, 110, .6), (2440, 160, .25)], "o": [(480, 80, 1), (850, 90, .5), (2400, 160, .1)],
    "u": [(320, 60, 1), (800, 90, .35), (2200, 150, .08)], "e": [(530, 80, 1), (1840, 120, .5), (2480, 160, .3)],
    "i": [(290, 60, 1), (2250, 130, .5), (3000, 180, .3)],
}


def voice(parts, breath=0.04):
    """Goblin voice: parts = [(vowel, seconds, [pitches])]."""
    out = []
    for vowel, sec, pitches in parts:
        x = t(sec)
        ph = sweep(pitches, sec) + 0.25 * np.sin(2 * np.pi * 6 * x)
        s = resonate(saw(ph) + noise(sec) * breath, VOWELS[vowel])
        edge = np.minimum(1, np.minimum(x / .02, (sec - x) / .05))
        out.append(s / (np.abs(s).max() + 1e-9) * edge)
    return np.concatenate(out)


def mix(*parts):
    """Add sounds of different lengths: (sound, start seconds, gain)."""
    n = max(len(s) + int(at * SR) for s, at, _ in parts)
    out = np.zeros(n)
    for s, at, g in parts:
        i = int(at * SR)
        out[i:i + len(s)] += s * g
    return out


def save(name, x, peak=0.85):
    """Normalize, fade the tail and write a mono 16-bit wav."""
    x = x - np.mean(x)
    x = x / (np.abs(x).max() + 1e-9) * peak
    tail = min(len(x), int(SR * 0.01))
    x[-tail:] *= np.linspace(1, 0, tail)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def thud(freq, sec, decay):
    """Low body of a footstep."""
    return np.sin(sweep([freq * 1.6, freq, freq * .8], sec)) * env(int(SR * sec), .002, decay)


def squeak(a, b, sec):
    """Rubbery shoe squeak."""
    x = t(sec)
    ph = sweep([a, b, a * 1.1], sec) + 1.2 * np.sin(2 * np.pi * 70 * x)
    return (np.sin(ph) + .4 * np.sin(2 * ph)) * np.sin(np.pi * x / sec) ** .6


def rude(sec, pitches, flutter, wet=0.15):
    """A fart: flapping buzz with wandering pitch."""
    x = t(sec)
    wob = np.interp(x, np.linspace(0, sec, 9), rng.uniform(.85, 1.15, 9))
    ph = 2 * np.pi * np.cumsum(np.interp(x, np.linspace(0, sec, len(pitches)), pitches) * wob) / SR
    flap = np.maximum(0, np.sin(ph)) ** 3
    s = flap * (1 + wet * noise(sec) * 3) * (1 + .5 * np.sin(2 * np.pi * flutter * x))
    s = resonate(s, [(260, 120, 1), (620, 200, .7), (1300, 400, .3)])
    return s * np.minimum(1, np.minimum(x / .01, (sec - x) / .06))


def bell_tone(freq, sec, decay):
    """Struck bell."""
    x = t(sec)
    return sum(a * np.sin(2 * np.pi * freq * r * x) * np.exp(-x / (decay * d))
               for r, a, d in [(1, 1, 1), (2.0, .6, .7), (2.76, .5, .45), (5.4, .35, .2), (8.9, .2, .1)])


def main():
    """Write every sound."""
    OUT.mkdir(parents=True, exist_ok=True)
    for i in range(1, 4):
        v = 1 + (i - 2) * .12
        save(f"step_wood{i}", mix((thud(95 * v, .16, .04), 0, 1), (band(noise(.05), 600, 2500) * env(int(SR * .05), .001, .008), 0, .5)))
        save(f"step_carpet{i}", mix((thud(70 * v, .14, .035), 0, 1), (band(noise(.12), 150, 700) * env(int(SR * .12), .01, .03), 0, .7)), .6)
        save(f"step_tile{i}", mix((thud(140 * v, .1, .02), 0, .7), (band(noise(.06), 1800, 5200) * env(int(SR * .06), .0005, .009), 0, 1)))
        crunch = np.zeros(int(SR * .26))
        for _ in range(26):
            k = int(rng.integers(0, int(SR * .2)))
            g = band(noise(.03), rng.uniform(900, 2500), 6500) * env(int(SR * .03), .0005, .005)
            crunch[k:k + len(g)] += g * rng.uniform(.3, 1)
        save(f"step_gravel{i}", crunch)
        splash = band(noise(.35), 500, 4000) * env(int(SR * .35), .01, .07)
        drops = mix(*[(np.sin(sweep([rng.uniform(500, 900), rng.uniform(1200, 2000)], .05)) * env(int(SR * .05), .004, .015), rng.uniform(.04, .3), .5) for _ in range(5)])
        save(f"step_puddle{i}", mix((splash, 0, 1), (drops, 0, 1)))
        save(f"squeak{i}", squeak(900 * v, 1500 * v, .15 + .03 * i))
        save(f"clown{i}", mix((thud(80 * v, .15, .04), 0, 1), (squeak(380 * v, 620 * v, .16), .02, .8)))
        pluck = np.sin(sweep([520 * [1, 1.26, 1.5][i - 1]] * 2, .22)) * env(int(SR * .22), .002, .05)
        save(f"tiptoe{i}", pluck, .7)
    save("fart1", rude(.75, [95, 120, 80, 60], 9))
    save("fart2", rude(1.15, [140, 90, 150, 70, 45], 13, .3))
    save("fart3", mix((rude(.16, [130, 110], 5), 0, 1), (rude(.16, [140, 115], 5), .24, 1), (rude(.8, [120, 160, 70], 11), .46, 1)))
    for i, (sec, p) in enumerate([(.7, [85, 100, 70]), (.95, [70, 110, 60, 90]), (.5, [110, 90])], 1):
        save(f"raspberry{i}", band(rude(sec, p, 24, .6), 150, 3500))
    x = t(1.5)
    save("growl", resonate(saw(sweep([48, 70, 42, 85, 38, 60, 35], 1.5)) * (1 + .6 * np.sin(2 * np.pi * 11 * x)) + noise(1.5) * .3, [(150, 60, 1), (340, 90, .6)]) * np.sin(np.pi * x / 1.5) ** .5)
    clap = sum(np.pad(band(noise(.12), 700, 3800) * env(int(SR * .12), .0005, .014), (int(d * SR), int((.03 - d) * SR)))[:int(SR * .145)] for d in (0, .009, .017))
    room = band(noise(1.1), 300, 2600) * env(int(SR * 1.1), .02, .22)
    save("clap", mix((clap, 0, 1), (room, .01, .28)), .95)
    save("rub", band(noise(.75), 1200, 4200) * np.abs(np.sin(2 * np.pi * 4 * t(.75))), .6)
    save("bell", mix((bell_tone(880, 2.4, .9), 0, 1), (bell_tone(885, 2.0, .8), .22, .8), (bell_tone(880, 1.8, .7), .44, .7)), .9)
    save("chime", bell_tone(1318, 1.1, .35), .6)
    shards = mix(*[(np.sin(2 * np.pi * rng.uniform(2200, 7500) * t(.25)) * env(int(SR * .25), .0005, .05), rng.uniform(0, .4), rng.uniform(.15, .5)) for _ in range(22)])
    save("smash", mix((band(noise(.5), 1500, 9000) * env(int(SR * .5), .0005, .06), 0, 1), (shards, 0, .9)), .95)
    save("bonk", mix((np.sin(sweep([520, 300, 260], .4)) * env(int(SR * .4), .001, .09), 0, 1), (squeak(700, 1600, .3), .3, .35), (squeak(800, 1800, .3), .65, .3)), .95)
    save("hup", voice([("u", .07, [260, 320]), ("a", .12, [330, 240])], .1), .7)
    save("oof1", voice([("u", .28, [230, 150, 110])], .15))
    save("oof2", voice([("a", .1, [300, 260]), ("o", .25, [240, 130])], .12))
    pant = mix((band(noise(.3), 700, 2600) * np.sin(np.pi * t(.3) / .3), 0, 1), (band(noise(.34), 350, 1400) * np.sin(np.pi * t(.34) / .34), .34, .8))
    save("pant", pant, .7)
    save("huh1", voice([("u", .1, [110, 120]), ("a", .3, [120, 150, 230])], .08))
    save("huh2", voice([("o", .14, [130, 110]), ("o", .34, [110, 130, 210])], .08))
    save("huh3", voice([("e", .42, [105, 125, 190, 240])], .08))
    save("aha1", voice([("a", .12, [180, 200]), ("a", .5, [240, 330, 290])], .05), .95)
    save("aha2", voice([("o", .16, [170, 200]), ("i", .45, [300, 360, 260])], .05), .95)
    save("heh", voice([("e", .12, [150, 130]), ("e", .12, [160, 135]), ("e", .12, [170, 140]), ("a", .35, [190, 150, 110])], .12))
    base = [("i", "e"), ("o", "u"), ("i", "i"), ("u", "o"), ("a", "i")]
    for n in range(1, 6):
        a, b = base[n - 1]
        p = 120 + (5 - n) * 14
        save(f"count{n}", voice([(a, .16, [p, p * 1.1]), (b, .24, [p * 1.1, p * .8])], .06))
    x = t(.32)
    save("duck", resonate(saw(sweep([420, 620, 380], .32)), [(1100, 200, 1), (2300, 300, .6)]) * np.sin(np.pi * x / .32) ** .5)
    save("heart", mix((thud(48, .2, .06), 0, 1), (thud(42, .22, .07), .2, .75)), .9)
    save("ui_move", np.sin(2 * np.pi * 620 * t(.05)) * env(int(SR * .05), .002, .015), .5)
    save("ui_ok", mix((np.sin(2 * np.pi * 620 * t(.07)) * env(int(SR * .07), .002, .025), 0, 1), (np.sin(2 * np.pi * 930 * t(.12)) * env(int(SR * .12), .002, .04), .06, 1)), .5)
    save("win", mix(*[(bell_tone(f, 1.0, .35), i * .13, .8) for i, f in enumerate([523, 659, 784, 1047, 784, 1047])]))
    horn = []
    for i, f in enumerate([233, 220, 208, 196]):
        sec = 1.1 if i == 3 else .34
        x = t(sec)
        ph = sweep([f, f * (.94 if i == 3 else 1)], sec) + (1.4 if i == 3 else .3) * np.sin(2 * np.pi * 5.5 * x)
        wah = resonate(saw(ph), [(500, 200, 1), (1100, 250, .5)]) * np.minimum(1, np.minimum(x / .04, (sec - x) / .08))
        horn.append((wah / np.abs(wah).max(), i * .4, .9))
    save("lose", mix(*horn))
    print(len(list(OUT.glob("*.wav"))), "sounds written to", OUT)


main()
