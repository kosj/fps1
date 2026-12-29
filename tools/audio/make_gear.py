#!/usr/bin/env python3
"""총을 다루는 소리를 만든다: 탄창, 노리쇠, 덮개, 탄띠, 산탄, 무기 꺼내기, 조준, 빈 총, 남은 탄 신호, 다침, 수류탄 튐, 탄피.

  python3 tools/audio/make_gear.py <라이브러리>/"Master Tracks" <VARCO 원본 폴더> game/audio/sfx [이름...]

거의 모두 진짜 총을 녹음한 CC0 자료(make_shots.py와 같은 라이브러리)의 조각이다. 이름이 @로 시작하면 VARCO가
만든 원본(tools/audio/SOURCES.md), #이면 game/audio/sfx에 이미 있는 파일이다.

가까이서 녹음한 쇳소리는 500 Hz 아래가 거의 없어 가볍게 들린다. body가 그 소리를 느리게 돌려 150~400 Hz의
무게를 채운다. hit는 파일 안에서 가장 중요한 순간(탄창이 걸리는 딸깍)의 자리다. 재장전 동작의 같은 순간에
맞춰 틀려고 sound_table.gd의 RELOADS가 같은 값을 갖고 있고, check_levels.py가 실제 파일에서 다시 잰다.
필요한 것: numpy, scipy, soundfile, ffmpeg.
"""
import sys
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).parent))
from make_shots import recording, voice  # noqa: E402
from make_world import RATE, band, db, fades, fit, read, save, source  # noqa: E402

# 이름 → layers: [원본, 시작 초, 길이 초, 놓을 자리 초, 크기 dB, 빠르기(없으면 1)], hit(초), body(dB), level(LUFS).
GEAR = {
    # 돌격소총: AR-15의 진짜 탄창과 장전 손잡이, 노리쇠 멈치.
    "rl_rifle_out": {"layers": [["D_5", 1.335, 0.10, 0.0, 0], ["D_5", 1.56, 0.13, 0.12, -5]],
                     "hit": 0.0, "body": -7, "level": -24},
    "rl_rifle_in": {"layers": [["D_4", 0.94, 0.08, 0.0, -9], ["D_4", 1.255, 0.14, 0.16, 0]],
                    "hit": 0.235, "body": -5, "level": -22},
    "rl_rifle_rack": {"layers": [["D_6", 0.515, 0.20, 0.0, 0]], "hit": 0.0, "body": -8, "level": -23},
    "rl_rifle_slam": {"layers": [["D_13", 0.355, 0.12, 0.0, 0], ["D_10", 0.345, 0.05, 0.0, -9]],
                      "hit": 0.02, "body": -5, "level": -21},
    # 기관단총: 작고 가벼운 탄창(칼 구스타프, PPSh)과 짧은 노리쇠(루거 10/22). 조금 빠르게 돌려 더 작게 들린다.
    "rl_smg_out": {"layers": [["P_7", 0.145, 0.06, 0.0, 0, 1.12], ["P_7", 0.545, 0.07, 0.09, -5, 1.12]],
                   "hit": 0.0, "body": -10, "level": -25},
    "rl_smg_in": {"layers": [["G_8", 0.375, 0.04, 0.0, -9, 1.1], ["G_8", 0.515, 0.09, 0.11, 0, 1.1]],
                  "hit": 0.115, "body": -7, "level": -23},
    "rl_smg_rack": {"layers": [["Q_6", 0.715, 0.10, 0.0, 0, 1.08]], "hit": 0.0, "body": -10, "level": -24},
    "rl_smg_slam": {"layers": [["Q_9", 0.835, 0.08, 0.0, 0, 1.05]], "hit": 0.04, "body": -8, "level": -22},
    # 지정사수 소총: 긴 쇠 탄창(AK, 모스버그)과 무거운 노리쇠(SKS).
    "rl_dmr_out": {"layers": [["C_11", 0.295, 0.06, 0.0, 0, 0.94], ["C_11", 0.45, 0.10, 0.13, -4, 0.94]],
                   "hit": 0.0, "body": -6, "level": -24},
    "rl_dmr_in": {"layers": [["N_10", 2.765, 0.06, 0.0, -9], ["N_10", 0.845, 0.12, 0.15, 0, 0.95]],
                  "hit": 0.18, "body": -4, "level": -22},
    "rl_dmr_rack": {"layers": [["U_3", 0.505, 0.15, 0.0, 0]], "hit": 0.0, "body": -7, "level": -23},
    "rl_dmr_slam": {"layers": [["U_4", 1.735, 0.11, 0.0, 0]], "hit": 0.02, "body": -5, "level": -21},
    # 권총: 월터 PPQ.
    "rl_pistol_out": {"layers": [["X_5", 1.355, 0.09, 0.0, 0]], "hit": 0.0, "body": -10, "level": -26},
    "rl_pistol_in": {"layers": [["X_4", 0.885, 0.13, 0.0, 0]], "hit": 0.03, "body": -7, "level": -23},
    "rl_pistol_slam": {"layers": [["X_17", 1.145, 0.10, 0.0, 0]], "hit": 0.02, "body": -6, "level": -22},
    # 저격총: 티카 T3. 노리쇠를 들어 뒤로 빼고(open), 밀어 넣고 내린다(close).
    "rl_sniper_open": {"layers": [["W_16", 0.365, 0.10, 0.0, -2], ["W_16", 0.625, 0.14, 0.14, 0]],
                       "hit": 0.21, "body": -6, "level": -22},
    "rl_sniper_out": {"layers": [["W_5", 1.075, 0.07, 0.0, 0], ["W_3", 1.10, 0.13, 0.08, -8]],
                      "hit": 0.0, "body": -7, "level": -25},
    "rl_sniper_in": {"layers": [["W_4", 1.005, 0.05, 0.0, -7], ["W_4", 1.215, 0.10, 0.13, 0]],
                     "hit": 0.13, "body": -4, "level": -23},
    "rl_sniper_close": {"layers": [["W_16", 0.875, 0.16, 0.0, 0], ["W_16", 1.165, 0.09, 0.19, -2]],
                        "hit": 0.0, "body": -5, "level": -21},
    # 경기관총: 덮개, 탄통, 탄띠, 덮개를 내리치는 소리, 장전 손잡이. 작은 총의 소리를 느리게 돌려 키웠다.
    "rl_lmg_open": {"layers": [["M_8", 0.775, 0.08, 0.0, 0, 0.8], ["E_1", 0.49, 0.26, 0.05, -5, 0.85]],
                    "hit": 0.02, "body": -5, "level": -23},
    "rl_lmg_out": {"layers": [["N_11", 0.395, 0.21, 0.0, 0, 0.8]], "hit": 0.0, "body": -4, "level": -24},
    "rl_lmg_in": {"layers": [["N_10", 0.845, 0.13, 0.0, 0, 0.72], ["C_15", 3.055, 0.06, 0.03, -7, 0.8]],
                  "hit": 0.035, "body": -2, "level": -21},
    "rl_lmg_belt": {"layers": [["@belt_rattle_5", 0.22, 0.42, 0.0, 0, 0.9]], "hit": 0.0, "body": -12,
                    "level": -26, "low": 8000},
    "rl_lmg_close": {"layers": [["M_9", 0.945, 0.12, 0.0, 0, 0.75], ["D_18", 0.485, 0.05, 0.0, -4, 0.8],
                                ["E_2", 0.695, 0.06, 0.004, -5, 0.8]],
                     "hit": 0.02, "body": 0, "level": -19},
    "rl_lmg_rack": {"layers": [["C_12", 0.205, 0.18, 0.0, 0, 0.85]], "hit": 0.0, "body": -5, "level": -23},
    "rl_lmg_slam": {"layers": [["C_13", 0.155, 0.10, 0.0, 0, 0.85]], "hit": 0.0, "body": -2, "level": -20},
    # 산탄총: 베넬리 노바의 관형 탄창에 한 발씩, 그리고 펌프. 펌프는 reload_track.gd의 PUMP_TIME에 맞는다.
    "shell_in_1": {"layers": [["O_3", 1.545, 0.34, 0.0, 0]], "hit": 0.0, "body": -5, "level": -23},
    "shell_in_2": {"layers": [["O_3", 6.905, 0.10, 0.0, 0], ["O_3", 7.285, 0.11, 0.14, -2]], "hit": 0.0,
                   "body": -5, "level": -23},
    "shell_in_3": {"layers": [["O_3", 11.775, 0.05, 0.0, 0], ["O_3", 12.075, 0.14, 0.12, -3]], "hit": 0.0,
                   "body": -5, "level": -23},
    "pump": {"layers": [["O_6", 1.025, 0.20, 0.0, 0], ["O_6", 1.285, 0.16, 0.17, 0]], "hit": 0.0, "body": -4,
             "level": -21},
    "bolt": {"layers": [["W_16", 0.365, 0.09, 0.02, -3], ["W_16", 0.625, 0.11, 0.13, 0],
                        ["W_16", 0.875, 0.15, 0.27, 0], ["W_16", 1.165, 0.09, 0.42, -3]], "hit": 0.0,
             "body": -5, "level": -21},
    # 손과 조끼: 새 탄창을 꺼내는 천 소리, 손이 덮개로 돌아가는 소리.
    "pouch_1": {"layers": [["@vest_pull_4", 0.11, 0.24, 0.0, 0]], "hit": 0.0, "body": -20, "level": -29},
    "pouch_2": {"layers": [["@vest_pull_3", 0.08, 0.22, 0.0, 0]], "hit": 0.0, "body": -20, "level": -29},
    "grip": {"layers": [["O_7", 0.175, 0.10, 0.0, 0, 0.9]], "hit": 0.0, "body": -5, "level": -29},
    # 무기를 꺼내 드는 소리. 소총은 equip.ogg를 그대로 쓴다.
    "equip_light": {"layers": [["@vest_pull_3", 0.09, 0.15, 0.0, -3], ["G_1", 0.815, 0.05, 0.14, 0, 1.15],
                               ["X_18", 0.575, 0.04, 0.22, -8]], "hit": 0.14, "body": -9, "level": -26},
    "equip_heavy": {"layers": [["@vest_pull_4", 0.12, 0.26, 0.0, -4], ["G_0", 0.475, 0.08, 0.17, 0, 0.7],
                               ["C_15", 0.515, 0.08, 0.31, -4, 0.75]], "hit": 0.17, "body": -2, "level": -23},
    "equip_knife": {"layers": [["@knife_draw_3", 0.10, 0.24, 0.0, 0]], "hit": 0.0, "body": -20, "level": -26,
                    "low": 11000},
    # 정조준할 때 어깨에 붙이는 작은 소리와 내리는 소리.
    "aim_in": {"layers": [["@vest_pull_5", 0.03, 0.10, 0.0, 0], ["O_7", 0.175, 0.07, 0.04, -7]], "hit": 0.0,
               "body": -14, "level": -30},
    "aim_out": {"layers": [["@vest_pull_5", 0.94, 0.12, 0.0, 0]], "hit": 0.0, "body": -14, "level": -31},
    # 빈 총의 방아쇠: AR-15의 공이치기.
    "dry": {"layers": [["D_16", 0.365, 0.05, 0.0, 0], ["C_7", 0.335, 0.05, 0.002, -8, 0.8]], "hit": 0.0,
            "body": -7, "level": -26},
    # 탄창에 몇 발 안 남았을 때 총소리에 겹치는 쇳소리. 총소리가 약한 높은 대역에만 있다.
    "low_ammo": {"layers": [["C_7", 0.335, 0.05, 0.0, 0, 1.25], ["X_15", 0.675, 0.04, 0.0, -4]], "hit": 0.0,
                 "body": -60, "level": -23, "high": 2200},
    # 수류탄이 튀는 소리의 다른 두 가지: 더 낮게 구르는 것, 가볍게 두 번 튀는 것.
    "bounce_2": {"layers": [["#bounce_1", 0.0, 0.18, 0.0, 0, 0.86], ["#bounce_1", 0.0, 0.10, 0.10, -11, 0.95]],
                 "hit": 0.0, "body": -8, "level": -23},
    # 미끄러지는 소리의 다른 하나: 조금 느리게 돌리고 옷이 쓸리는 소리를 얹은 것.
    "slide_2": {"layers": [["#slide_1", 0.0, 0.62, 0.0, 0, 0.9], ["@vest_pull_2", 0.68, 0.3, 0.05, -8]],
                "hit": 0.0, "body": -20, "level": -20},
    "bounce_3": {"layers": [["#bounce_1", 0.0, 0.12, 0.0, 0, 1.12], ["#bounce_1", 0.02, 0.10, 0.065, -7, 1.2]],
                 "hit": 0.0, "body": -14, "level": -23},
    # 내 총이 뱉은 탄피가 떨어지는 소리(casings.gd): 콘크리트와 쇠, 나무, 흙과 눈. 원본의 쇳소리가 10 kHz 위라 조금
    # 느리게 돌려 소총 탄피의 크기로 낮췄다. 흙에서는 한 번만 툭 하고 만다. 아주 작게 나므로 quality(기본 3)를 낮췄다.
    "casing_hard_1": {"layers": [["@casing_hard_2", 3.111, 0.56, 0.0, 0, 0.70]], "hit": 0.0, "body": -20, "level": -26,
                      "quality": 0},
    "casing_hard_2": {"layers": [["@casing_hard_3", 0.058, 0.62, 0.0, 0, 0.76]], "hit": 0.0, "body": -20, "level": -26,
                      "quality": 0},
    "casing_hard_3": {"layers": [["@casing_hard_3", 7.401, 0.50, 0.0, 0, 0.70]], "hit": 0.0, "body": -20, "level": -26,
                      "quality": 0},
    "casing_wood_1": {"layers": [["@casing_hard_2", 0.055, 0.40, 0.0, 0, 0.78]], "hit": 0.0, "body": -8, "level": -26,
                      "quality": 0},
    "casing_wood_2": {"layers": [["@casing_hard_5", 0.055, 0.32, 0.0, 0, 0.78]], "hit": 0.0, "body": -8, "level": -26,
                      "quality": 0},
    "casing_soft_1": {"layers": [["@casing_soft_4", 3.183, 0.13, 0.0, 0, 0.72]], "hit": 0.0, "body": -4, "level": -30,
                      "low": 6500, "quality": 0},
    "casing_soft_2": {"layers": [["@casing_soft_1", 3.341, 0.12, 0.0, 0, 0.72]], "hit": 0.0, "body": -4, "level": -30,
                      "low": 6500, "quality": 0},
}
# 다친 소리의 다른 두 가지: 흙에 박히는 소리와 장비 소리를 hurt.ogg의 대역에 맞춘 것. [원본, 시작 초]
HURTS = {"hurt_2": [["@dirt_thud_5", 1.76], ["@gear_fall_5", 1.74]],
         "hurt_3": [["@dirt_thud_4", 2.10], ["@gear_fall_3", 0.22]]}
HURT_LEVEL = -19


def raw(folders, name):
    library, made, target = folders
    if name[0] == "@":
        return source(made, name[1:])
    if name[0] == "#":
        return read(target / (name[1:] + ".ogg")).mean(axis=1)
    return recording(library, name)[:, 0]


def piece(folders, spec):
    name, at, seconds = spec[:3]
    x = raw(folders, name)
    x = x[int(at * RATE):int((at + seconds) * RATE)]
    return fades(x / np.abs(x).max(), 0.0015, seconds * 0.35)


def weight(x):
    """소리를 0.42배로 느리게 돌린 것의 150~400 Hz. 부딪히는 순간에 맞춰 짧게 울린다."""
    slow = signal.resample(x, int(len(x) / 0.42))
    slow = band(slow, 130, 420, 3) * np.exp(-np.arange(len(slow)) / RATE / 0.045)
    return slow / (np.abs(slow).max() + 1e-9)


def gear(folders, row):
    parts, end = [], 0
    for spec in row["layers"]:
        x = piece(folders, spec)
        if len(spec) > 5:
            x = signal.resample(x, int(len(x) / spec[5]))
        at = int(spec[3] * RATE)
        for y, size in ((x, spec[4]), (weight(x), spec[4] + row["body"])):
            parts.append((at, y * db(size)))
            end = max(end, at + min(len(y), len(x) + int(0.06 * RATE)))
    out = np.zeros(end)
    for at, y in parts:
        y = y[:end - at]
        out[at:at + len(y)] += y
    out = band(out, row.get("high", 90), row.get("low", 0))
    return fit(fades(out, 0.0008, 0.04), row["level"])


def hurt(folders, rows):
    model = raw(folders, "#hurt")
    power = np.abs(np.fft.rfft(model)) ** 2
    axis = np.fft.rfftfreq(len(model), 1 / RATE)
    tone = [10 * np.log10(power[(axis >= 45 * 2 ** k) & (axis < 90 * 2 ** k)].sum() / power.sum() + 1e-6)
            for k in range(8)]
    x = sum(piece(folders, [name, at, 0.17]) * size for (name, at), size in zip(rows, (1.0, 0.5)))
    return fit(fades(voice(x, tone), 0.0008, 0.06), HURT_LEVEL)


def main():
    folders = [Path(p) for p in sys.argv[1:4]]
    only = set(sys.argv[4:])
    for name, row in GEAR.items():
        if not only or name in only:
            save(gear(folders, row), folders[2] / (name + ".ogg"), row.get("quality", 3))
    for name, rows in HURTS.items():
        if not only or name in only:
            save(hurt(folders, rows), folders[2] / (name + ".ogg"))


if __name__ == "__main__":
    main()
