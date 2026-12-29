#!/usr/bin/env python3
"""싸우는 사람들의 목소리를 만든다: 세 사람(a, b, c)의 신음과 비명, 우리 편이 외치는 짧은 말.

  python3 tools/audio/make_people.py <CC0 폴더> <VARCO 원본 폴더> game/audio/voice/people [이름의 앞부분...]
  python3 tools/audio/make_people.py --table game/audio/voice/people        만든 파일을 재기만 한다

신음과 비명은 진짜 사람을 녹음한 CC0 자료다(만들어 낸 소리는 사람 같지 않았다). 외치는 말은 VARCO Sound의 음성
합성(emotion angry)이고, 자를 자리는 원본에서 잰 초다. 원본과 만든 사람은 tools/audio/SOURCES.md에 있다.
세 사람이 다른 사람으로 들리게 녹음마다 speed로 조금 빠르거나 느리게 돌린다: 목의 길이(포먼트)와 높이가 함께 바뀐다.
만든 뒤에는 사람 목소리의 범위인지 재어 적는다: 기본 주파수(성인 남자가 말할 때 85~250 Hz, 지르면 600 Hz까지),
포먼트 셋, 소리가 난 비율, 길이. 범위를 벗어나면 1로 끝난다.
필요한 것: numpy, scipy, soundfile, praat-parselmouth, ffmpeg.
"""
import sys
from pathlib import Path

import numpy as np
import parselmouth
from scipy import signal

sys.path.insert(0, str(Path(__file__).parent))
from make_shots import bell  # noqa: E402
from make_world import RATE, band, fades, fit, read, save  # noqa: E402

YELL = "male-gruntyelling-sounds__"
HURT = "man-hurt-sounds__ManHurt.ogg"
PAIN = "grunts-male-death-and-pain__death_pain_grunts.wav"
# 이름 → [원본, 시작 초, 끝 초, speed]. a는 가볍고 높은 목소리, b는 굵은 목소리, c는 거칠고 낮은 목소리.
CRIES = {
    "a_hurt_1": [YELL + "1yell1.wav", 0.32, 0.64, 1.06], "a_hurt_2": [YELL + "3yell3.wav", 0.26, 0.57, 1.06],
    "a_hurt_3": [YELL + "1yell6.wav", 0.49, 0.90, 1.06],
    "a_death_1": [YELL + "3yell5.wav", 0.55, 1.24, 1.06], "a_death_2": [YELL + "3yell11.wav", 0.48, 1.40, 1.06],
    "a_death_3": [YELL + "1yell3.wav", 0.76, 1.44, 1.06],
    "b_hurt_1": [YELL + "yell12.wav", 0.23, 0.70, 0.92], "b_hurt_2": [YELL + "yell7.wav", 0.19, 0.64, 0.92],
    "b_hurt_3": [YELL + "yell3.wav", 0.44, 0.92, 0.92],
    "b_death_1": [YELL + "yell4.wav", 0.48, 1.50, 0.92], "b_death_2": [YELL + "yell5.wav", 0.45, 1.60, 0.92],
    "b_death_3": [YELL + "yell1.wav", 1.48, 2.62, 0.92],
    "c_hurt_1": [HURT, 0.98, 1.40, 1.0], "c_hurt_2": [HURT, 2.17, 2.66, 1.0], "c_hurt_3": [HURT, 3.59, 3.98, 1.0],
    "c_death_1": [HURT, 4.98, 6.25, 1.0], "c_death_2": [PAIN, 27.59, 28.46, 0.88],
    "c_death_3": [PAIN, 17.45, 18.50, 0.88],
}
# 외치는 말. 줄의 모양은 같고 원본은 이름의 앞부분, 끝에 대사가 붙는다.
CALLS = {
    "a_reload_1": ["Ryan_Reloading", 0.21, 0.93, 1.03, "Reloading!"],
    "a_reload_2": ["Ryan_Reloading", 1.01, 2.31, 1.03, "Cover me, reloading!"],
    "a_grenade_1": ["Ryan_Reloading", 2.68, 3.33, 1.03, "Grenade out!"],
    "a_down_1": ["Ryan_Reloading", 4.79, 5.46, 1.03, "Enemy down!"],
    "a_down_2": ["Ryan_Reloading", 5.92, 6.36, 1.03, "Got him!"],
    "b_reload_1": ["Max_Reloading", 0.17, 1.04, 0.95, "Reloading!"],
    "b_reload_2": ["Max_Reloading", 1.07, 2.19, 0.95, "Cover me, reloading!"],
    "b_grenade_1": ["Max_Reloading", 3.74, 4.50, 0.95, "Grenade out!"],
    "b_down_1": ["Max_Reloading", 6.53, 7.19, 0.95, "Enemy down!"],
    "b_down_2": ["Max_Reloading", 7.23, 7.68, 0.95, "Got him!"],
    "c_reload_1": ["Jack_Reloading", 0.26, 0.86, 0.97, "Reloading!"],
    "c_reload_2": ["Jack_Reloading", 0.87, 1.87, 0.97, "Cover me, reloading!"],
    "c_grenade_1": ["Jack_Reloading", 2.49, 3.12, 0.97, "Grenade out!"],
    "c_down_1": ["Jack_Reloading", 4.88, 5.53, 0.97, "Enemy down!"],
    "c_down_2": ["Jack_Reloading", 6.14, 6.58, 0.97, "Got him!"],
}
# 가장 큰 400 ms의 음량(LUFS). 짧은 신음이 비명만큼 크면 놀라므로 조금 작다.
LEVELS = {"hurt": -20.0, "death": -19.0, "call": -19.5}
# 2~6 kHz가 전체보다 이만큼(dB) 작은 데까지 올린다. 여기가 있어야 싸움 속에서도 사람의 목소리로 들린다. 더 큰 것은 둔다.
BRIGHT = -11.0
MOST_LIFT = 9.0
OUT_RATE = 24000
QUALITY = 0
# 사람 목소리의 범위. 신음과 비명은 [가장 작은, 가장 큰 Hz], 말은 말할 때와 외칠 때의 높이.
CRY_HZ = (75, 620)
CALL_HZ = (85, 400)
FORMANTS = ((250, 1250), (800, 2300), (1800, 3300))
LONGEST = {"hurt": 0.65, "death": 1.5, "call": 1.6}


def bright(x):
    power = np.abs(np.fft.rfft(x)) ** 2
    axis = np.fft.rfftfreq(len(x), 1 / RATE)
    return float(10 * np.log10(power[(axis > 2000) & (axis < 6000)].sum() / power.sum() + 1e-9))


def cut(folder, row, level, out):
    name, begin, end, speed = row[:4]
    path = next(iter(sorted(folder.glob(name + "*"))))
    x = read(path).mean(axis=1)[int(begin * RATE):int(end * RATE)]
    x = signal.resample(x, int(len(x) / speed))
    x = band(x / np.abs(x).max(), 95, 0)
    x = bell(x, 3000, float(np.clip(BRIGHT - bright(x), 0, MOST_LIFT)), 0.6)
    return fit(fades(x, 0.006, out), level)


def kind(name):
    return name[2:-2] if name[2:-2] in ("hurt", "death") else "call"


def measure(path):
    """[길이, 소리가 난 비율, 기본 주파수의 가운데와 10~90 %, 포먼트 셋]."""
    x = read(path).mean(axis=1)
    sound = parselmouth.Sound(x, RATE)
    pitch = sound.to_pitch_ac(time_step=0.005, pitch_floor=65, pitch_ceiling=700, voicing_threshold=0.35)
    heights = pitch.selected_array["frequency"]
    voiced = heights[heights > 0]
    found = sound.to_formant_burg(time_step=0.01, max_number_of_formants=5, maximum_formant=5000)
    tones = []
    for index in (1, 2, 3):
        row = [found.get_value_at_time(index, at) for at, height in zip(pitch.xs(), heights) if height > 0]
        tones.append(float(np.nanmedian(row)))
    return len(x) / RATE, len(voiced) / max(len(heights), 1), np.percentile(voiced, [50, 10, 90]), tones


def check(folder):
    wrong = 0
    print("| file | s | voiced | F0 Hz (10-90 %) | F1 F2 F3 Hz | B |\n|---|---|---|---|---|---|")
    for path in sorted(folder.glob("*.ogg")):
        seconds, share, height, tones = measure(path)
        low, high = CALL_HZ if kind(path.stem) == "call" else CRY_HZ
        human = low <= height[0] <= high and share > 0.45 and 0.2 < seconds <= LONGEST[kind(path.stem)] and all(
            a <= tone <= b for tone, (a, b) in zip(tones, FORMANTS))
        wrong += not human
        print("| %s | %.2f | %.0f %% | %.0f (%.0f-%.0f) | %.0f %.0f %.0f | %d |%s" % (
            path.stem, seconds, share * 100, *height, *tones, path.stat().st_size, "" if human else " <-- not a voice"))
    return wrong


def main():
    if sys.argv[1] == "--table":
        sys.exit(1 if check(Path(sys.argv[2])) else 0)
    free, made, target = [Path(p) for p in sys.argv[1:4]]
    only = tuple(sys.argv[4:])
    for rows, folder in ((CRIES, free), (CALLS, made)):
        for name, row in rows.items():
            if not only or name.startswith(only):
                out = 0.22 if kind(name) == "death" else 0.07
                save(cut(folder, row, LEVELS[kind(name)], out), target / (name + ".ogg"), QUALITY, OUT_RATE)
    sys.exit(1 if check(target) else 0)


if __name__ == "__main__":
    main()
