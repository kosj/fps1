#!/usr/bin/env python3
"""리볼버(RV-6)의 소리를 만든다: 총소리 셋과 실린더 소리 셋.

  python3 tools/audio/make_revolver.py <라이브러리>/"Master Tracks" game/audio/sfx

원본은 make_shots.py와 같은 Free Firearms SFX Library(Ben Jaszczak, 2014, CC0 1.0)다. 총소리는 make_shots.py의
방법 그대로 .38 리볼버(Smith & Wesson 642)의 첫소리에 .45 권총(1911)의 몸통을 깔아, 권총보다 낮고 굵다.
실린더 소리는 같은 리볼버를 손으로 다루는 녹음에서 자른다.
"""
import sys
from pathlib import Path

import numpy as np

import make_shots
import make_world
from make_shots import RATE, db, near_name, near_shot, recording

SHOT = {
    "near": [["V_27", 0], ["V_25", 0], ["V_27", 1]],
    "body": [["A_35", 0], ["A_36", 0], ["A_35", 1]],
    "tail": [["V_20", 0], ["V_21", 0], ["V_20", 1]],
    "mech": [["V_7", 0], ["V_7", 0], ["V_7", 0]],
    # 노리쇠가 없으니 기계음(셋째)은 들리지 않게 둔다.
    "gains": [-3, -5, -60, -19], "sub": [150, 52, 0.052], "seconds": 0.75,
    "tone": [-12, -7, -7, -7, -8, -9, -10, -14], "drive": 4.4, "floor": -14.5}
# 이름 -> [목표 음량(LUFS), [파일, 시작(초), 길이(초), 놓을 자리(초), 크기(dB)] ...].
# open은 실린더를 젖히고 탄피를 밀어내는 소리, load는 여섯 발을 한꺼번에 넣는 소리, close는 닫는 소리.
HANDLING = {
    "revolver_open": [-24, ["V_9", 1.29, 0.33, 0.0, 0], ["V_3", 1.10, 0.20, 0.33, -3]],
    "revolver_load": [-25, ["V_18", 1.24, 0.32, 0.0, 0]],
    "revolver_close": [-23, ["V_15", 0.86, 0.26, 0.0, 0], ["V_12", 0.86, 0.16, 0.05, -4]],
}


def handling(folder, cuts):
    end = max(row[2] + row[3] for row in cuts)
    mix = np.zeros(int(end * RATE) + 1)
    for code, start, length, at, gain in cuts:
        x = recording(folder, code)[:, 0]
        x = make_shots.band(x[int(start * RATE):int((start + length) * RATE)], 160, 14000)
        x = make_shots.fades(x / np.abs(x).max(), min(0.08, length * 0.3))
        place = int(at * RATE)
        mix[place:place + len(x)] += x * db(gain)
    # 첫 소리 앞의 빈 곳을 잘라 손동작과 맞춘다.
    first = int(np.argmax(np.abs(mix) > 0.06 * np.abs(mix).max()))
    return mix[max(0, first - RATE // 200):]


def main():
    folder, target = Path(sys.argv[1]), Path(sys.argv[2])
    for index in range(len(SHOT["near"])):
        shot = near_shot(folder, SHOT, index)
        make_shots.save(shot, target / near_name("shot_revolver", index), 4)
    for name, (level, *cuts) in HANDLING.items():
        make_world.save(make_world.fit(handling(folder, cuts), level), target / (name + ".ogg"))


if __name__ == "__main__":
    main()
