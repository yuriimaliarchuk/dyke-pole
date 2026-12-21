"""Генерує музику й звуки для «Дикого Поля» синтезом, без сторонніх семплів.

Інструменти: щипкова струна (алгоритм Карплуса — Стронга, звучить як бандура чи кобза),
бурдон (низький тягучий звук, як у ліри), бубон (шум + низький тон), проста реверберація.
Лад — дорійський з підвищеним IV ступенем (D E F G# A B C), характерний для дум.

Запуск: python3 tools/gen_audio.py  → assets/audio/*.ogg
"""
import os
import subprocess
import numpy as np
from scipy.signal import lfilter, fftconvolve, butter

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(7)

SCALE = [0, 2, 3, 6, 7, 9, 10]   # D-дорійський з підвищеною IV
BASE = 62                        # D4


def deg_midi(d, base=BASE):
    o, i = divmod(d, 7)
    return base + 12 * o + SCALE[i]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


# ---------------- Інструменти ----------------

def pluck(freq, dur, bright=0.55, decay=0.996, amp=1.0):
    """Карплус — Стронг через lfilter: y[n] = x[n] + d*((1-c)*y[n-N] + c*y[n-N-1]).
    Затримка N + c дорівнює періоду ноти, тож струна настроєна точно.
    bright керує тембром удару: темніший шум — м'якший, «дерев'яніший» звук."""
    n = int(SR * dur)
    period = SR / freq
    N = max(2, int(period))
    c = min(0.95, max(0.05, period - N))
    burst = rng.uniform(-1, 1, N)
    k = max(1, int(round((1.0 - bright) * 6)))
    for _ in range(k):
        burst = lfilter([0.5, 0.5], [1], burst)
    burst -= burst.mean()
    x = np.zeros(n)
    x[:N] = burst
    a = np.zeros(N + 2)
    a[0] = 1.0
    a[N] = -decay * (1 - c)
    a[N + 1] = -decay * c
    y = lfilter([1.0], a, x)
    env = np.ones(n)
    rel = int(0.03 * SR)
    env[-rel:] = np.linspace(1, 0, rel)
    y *= env
    return amp * y / (np.max(np.abs(y)) + 1e-9)


def drone(freq, dur, amp=1.0):
    """Тягучий бурдон: кілька гармонік з повільним тремоло, як у ліри."""
    t = np.arange(int(SR * dur)) / SR
    y = np.zeros_like(t)
    for k, w in [(1, 1.0), (2, 0.5), (3, 0.3), (4, 0.15), (5, 0.08)]:
        y += w * np.sin(2 * np.pi * freq * k * t + rng.uniform(0, 6))
    y *= 0.85 + 0.15 * np.sin(2 * np.pi * 0.23 * t)
    att = int(0.8 * SR)
    y[:att] *= np.linspace(0, 1, att)
    y[-att:] *= np.linspace(1, 0, att)
    return amp * y / np.max(np.abs(y))


def frame_drum(amp=1.0, low=70.0, dur=0.6):
    t = np.arange(int(SR * dur)) / SR
    f = low * (1 + 0.6 * np.exp(-t * 30))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7)
    noise = rng.uniform(-1, 1, len(t)) * np.exp(-t * 45)
    bb, ab = butter(2, 2500 / (SR / 2))
    noise = lfilter(bb, ab, noise)
    y = body + 0.35 * noise
    return amp * y / np.max(np.abs(y))


def knock(amp=1.0, f=180.0):
    t = np.arange(int(SR * 0.18)) / SR
    y = np.sin(2 * np.pi * f * t) * np.exp(-t * 40) + 0.6 * rng.uniform(-1, 1, len(t)) * np.exp(-t * 90)
    bb, ab = butter(2, [120 / (SR / 2), 1800 / (SR / 2)], btype="band")
    y = lfilter(bb, ab, y)
    return amp * y / np.max(np.abs(y))


def coin(amp=1.0):
    t = np.arange(int(SR * 0.5)) / SR
    y = np.zeros_like(t)
    for f, w in [(2637, 1.0), (3729, 0.6), (5274, 0.4), (6640, 0.25)]:
        y += w * np.sin(2 * np.pi * f * t) * np.exp(-t * (9 + f / 900))
    y[: int(0.003 * SR)] *= np.linspace(0, 1, int(0.003 * SR))
    return amp * y / np.max(np.abs(y))


def reverb(x, wet=0.25, length=1.8):
    n = int(SR * length)
    t = np.arange(n) / SR
    ir = rng.normal(0, 1, n) * np.exp(-t * 3.2)
    bb, ab = butter(1, 3500 / (SR / 2))
    ir = lfilter(bb, ab, ir)
    ir /= np.sqrt(np.sum(ir ** 2))
    w = fftconvolve(x, ir)[: len(x)]
    return (1 - wet) * x + wet * w


def mix_in(buf, sig, at):
    i = int(at * SR)
    if i >= len(buf):
        return
    end = min(len(buf), i + len(sig))
    buf[i:end] += sig[: end - i]


def save(name, y, peak=0.85):
    y = y / (np.max(np.abs(y)) + 1e-9) * peak
    os.makedirs(OUT, exist_ok=True)
    wav = os.path.join(OUT, name + ".wav")
    pcm = (np.clip(y, -1, 1) * 32767).astype(np.int16)
    import wave
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    ogg = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
    os.remove(wav)
    print(name, "%.1f с" % (len(y) / SR))


# ---------------- Музика ----------------

CHORDS = {   # MIDI-ноти акорду (у басовому регістрі)
    "Dm": [50, 57, 62, 65],
    "C": [48, 55, 60, 64],
    "E": [52, 56, 59, 64],
    "Am": [45, 52, 57, 60],
}


def render_track(melody, chords, bpm, bars_per_chord=1, swing=0.0, drums=True, arp="eighth", tail=3.0):
    """melody: список (ступінь або None, тривалість у восьмих). Довжина такту — 8 восьмих."""
    e = 60.0 / bpm / 2           # тривалість восьмої
    total_e = sum(d for _, d in melody)
    length = total_e * e
    buf = np.zeros(int((length + tail) * SR))
    # мелодія
    pos = 0
    for d, dur in melody:
        if d is not None:
            at = pos * e + rng.uniform(0, 0.012)
            f = hz(deg_midi(d))
            mix_in(buf, pluck(f, dur * e + 1.2, bright=0.7, decay=0.997, amp=0.55), at)
            # подвійна струна, як у бандури: та сама нота октавою вище тихіше
            mix_in(buf, pluck(f * 2, dur * e + 0.8, bright=0.5, decay=0.995, amp=0.12), at + 0.004)
        pos += dur
    # акомпанемент
    bars = int(total_e // 8)
    for b in range(bars):
        ch = CHORDS[chords[b % len(chords)]]
        t0 = b * 8 * e
        mix_in(buf, pluck(hz(ch[0] - 12), 8 * e + 1.5, bright=0.35, decay=0.998, amp=0.45), t0)
        if arp == "eighth":
            pattern = [1, 2, 3, 2, 1, 2, 3, 2]
            for i, k in enumerate(pattern):
                if i == 0:
                    continue
                sw = swing * e if i % 2 == 1 else 0.0
                mix_in(buf, pluck(hz(ch[k]), 1.2, bright=0.4, decay=0.994, amp=0.16), t0 + i * e + sw)
        else:
            for i, k in enumerate([1, 2, 3, 2]):
                mix_in(buf, pluck(hz(ch[k]), 2.0, bright=0.35, decay=0.996, amp=0.17), t0 + (i * 2 + 1) * e if i else t0 + e)
        mix_in(buf, pluck(hz(ch[0]), 4 * e + 1.0, bright=0.3, decay=0.997, amp=0.25), t0 + 4 * e)
        if drums:
            mix_in(buf, frame_drum(0.30), t0)
            mix_in(buf, frame_drum(0.14, low=95), t0 + 3 * e)
            mix_in(buf, frame_drum(0.20), t0 + 4 * e)
            mix_in(buf, frame_drum(0.10, low=110), t0 + 6 * e)
    # бурдон D + A на весь трек
    dr = drone(hz(38), length + tail, 0.10) + drone(hz(45), length + tail, 0.06)
    buf[: len(dr)] += dr[: len(buf)]
    buf = reverb(buf, wet=0.28)
    # безшовний цикл: хвіст накладаємо на початок
    n = int(length * SR)
    out = buf[:n].copy()
    t = buf[n:]
    out[: len(t)] += t
    return out


def track_khutir():
    A = [(4, 2), (3, 1), (4, 1), (5, 2), (4, 2),
         (7, 3), (6, 1), (5, 2), (4, 2),
         (5, 1), (4, 1), (3, 2), (2, 1), (3, 1), (4, 2),
         (3, 2), (2, 1), (1, 1), (0, 4),
         (0, 1), (1, 1), (2, 2), (3, 2), (4, 2),
         (5, 2), (4, 1), (5, 1), (7, 4),
         (8, 2), (7, 1), (6, 1), (5, 2), (4, 2),
         (3, 1), (2, 1), (1, 2), (0, 4)]
    B = [(7, 2), (9, 2), (8, 2), (7, 2),
         (6, 1), (7, 1), (8, 2), (7, 4),
         (5, 2), (6, 1), (5, 1), (4, 2), (3, 2),
         (4, 4), (3, 2), (4, 2),
         (2, 2), (3, 1), (4, 1), (5, 2), (4, 2),
         (3, 1), (2, 1), (3, 2), (4, 4),
         (3, 2), (2, 2), (1, 2), (2, 2),
         (0, 6), (None, 2)]
    chords = ["Dm", "C", "E", "Dm", "Dm", "C", "Am", "Dm",
              "Dm", "C", "Am", "E", "Dm", "E", "Am", "Dm"]
    mel = A + B + A + B
    return render_track(mel, chords, bpm=96, swing=0.12)


def track_duma():
    M = [(7, 4), (6, 2), (5, 2),
         (4, 6), (3, 2),
         (4, 2), (5, 2), (3, 2), (2, 2),
         (1, 4), (0, 4),
         (0, 2), (2, 2), (3, 2), (4, 2),
         (5, 4), (4, 2), (3, 2),
         (4, 3), (3, 1), (2, 2), (1, 2),
         (0, 8),
         (4, 2), (7, 2), (6, 2), (5, 2),
         (4, 4), (3, 4),
         (2, 2), (3, 2), (1, 2), (2, 2),
         (0, 6), (None, 2)]
    chords = ["Dm", "Dm", "E", "Dm", "Dm", "Am", "E", "Dm", "Dm", "Am", "E", "Dm"]
    return render_track(M + M, chords, bpm=66, drums=False, arp="quarter")


# ---------------- Звуки ----------------

def sfx_all():
    def seq(parts, length):
        b = np.zeros(int(SR * length))
        for sig, at in parts:
            mix_in(b, sig, at)
        return b

    save("click", knock(0.6, f=420)[: int(0.06 * SR)], peak=0.35)
    save("collect", reverb(seq([(pluck(hz(deg_midi(7)), 0.7, 0.8, amp=0.8), 0.0),
                                 (pluck(hz(deg_midi(9)), 0.7, 0.8, amp=0.7), 0.07),
                                 (pluck(hz(deg_midi(11)), 0.9, 0.8, amp=0.8), 0.14)], 1.0), 0.2), peak=0.6)
    save("coin", seq([(coin(0.9), 0.0), (coin(0.6), 0.09)], 0.7), peak=0.5)
    save("build", seq([(knock(1.0), 0.0), (knock(0.8, 160), 0.22), (knock(1.0, 190), 0.44)], 0.7), peak=0.7)
    save("built", reverb(seq([(pluck(hz(deg_midi(n)), 1.4, 0.75, amp=0.8), i * 0.11)
                               for i, n in enumerate([0, 4, 7, 9, 11])] + [(frame_drum(0.6), 0.0)], 1.8), 0.25), peak=0.7)
    save("event", reverb(seq([(frame_drum(1.0, low=55, dur=1.2), 0.0),
                               (drone(hz(38), 2.2, 0.5), 0.0), (drone(hz(44), 2.2, 0.3), 0.3)], 2.6), 0.35), peak=0.7)
    save("wedding", reverb(seq([(pluck(hz(deg_midi(n)), 0.8, 0.8, amp=0.7), i * 0.085)
                                 for i, n in enumerate([4, 5, 7, 8, 9, 8, 7, 9, 11])] +
                                [(frame_drum(0.5, low=90), i * 0.34) for i in range(3)] +
                                [(coin(0.25), 0.7)], 1.9), 0.2), peak=0.7)
    save("sad", reverb(seq([(pluck(hz(deg_midi(n, 50)), 2.0, 0.4, decay=0.998, amp=0.8), i * 0.45)
                             for i, n in enumerate([4, 3, 2, 0])], 3.2), 0.4), peak=0.6)


def battle_sfx():
    rng = np.random.default_rng(3)

    def noise_burst(dur, decay, lp=0.0, amp=1.0):
        n = int(SR * dur)
        x = rng.standard_normal(n)
        if lp > 0:
            for i in range(1, n):
                x[i] = x[i - 1] * lp + x[i] * (1 - lp)
        t = np.arange(n) / SR
        return x * np.exp(-t * decay) * amp

    # постріл: тріск + глухий бух + луна степом
    shot = noise_burst(0.9, 9.0, 0.0, 0.7)
    shot[: int(SR * 0.5)] += noise_burst(0.5, 14.0, 0.92, 2.2)
    shot += np.concatenate([frame_drum(0.6, low=48, dur=0.6), np.zeros(int(SR * 0.3))])[: len(shot)]
    save("shot", reverb(shot, 0.35, 1.4), peak=0.55)
    # брязкіт шабель: короткі металеві дзвони
    n = int(SR * 0.5)
    t = np.arange(n) / SR
    clang = np.zeros(n)
    for f, a in [(2150, 1.0), (3320, 0.6), (4790, 0.4), (1270, 0.5)]:
        clang += np.sin(2 * np.pi * f * t) * np.exp(-t * 12) * a
    clang[: int(SR * 0.02)] += rng.standard_normal(int(SR * 0.02)) * 0.8
    save("clash", reverb(clang, 0.2, 0.8), peak=0.4)
    # бойовий барабан перед боєм
    def seq(parts, length):
        b = np.zeros(int(SR * length))
        for sig, at in parts:
            mix_in(b, sig, at)
        return b
    # гармата: потужний бух, тріск і довга луна
    boom = noise_burst(1.6, 4.5, 0.97, 3.0)
    boom[: int(SR * 0.8)] += frame_drum(1.0, low=34, dur=0.8)[: int(SR * 0.8)] * 1.5
    boom[: int(SR * 0.25)] += noise_burst(0.25, 18.0, 0.0, 0.8)
    save("cannon", reverb(boom, 0.5, 2.2), peak=0.8)
    save("battle", reverb(seq([(frame_drum(1.0, low=52, dur=0.7), i * 0.32) for i in range(6)] +
                               [(frame_drum(1.0, low=45, dur=1.2), 2.0), (drone(hz(40), 2.4, 0.4), 0.6)], 3.4), 0.3), peak=0.75)


if __name__ == "__main__":
    save("music_khutir", track_khutir(), peak=0.8)
    save("music_duma", track_duma(), peak=0.8)
    sfx_all()
    battle_sfx()
