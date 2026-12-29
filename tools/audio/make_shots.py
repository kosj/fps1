#!/usr/bin/env python3
"""총소리를 만든다: 진짜 총을 녹음한 CC0 자료를 층으로 쌓아 무기마다 여러 변형을 굽는다.

  python3 tools/audio/make_shots.py <라이브러리>/"Master Tracks" game/audio/sfx [이름...]

원본: Free Firearms SFX Library (Ben Jaszczak, 2014, CC0 1.0),
https://github.com/buddingmonkey/freefirearmssfxlibrary . 필요한 파일 번호는 GUNS에 있다.
필요한 것: numpy, scipy, soundfile, ffmpeg.

층 하나하나의 할 일:
- 첫소리: 가까운 마이크. 시작을 1 ms 안에 맞춘다. 총이 쏘자마자 울리게 한다.
- 몸통: 총 뒤쪽 마이크. 방아쇠를 당긴 사람에게 들리는 두툼한 소리.
- 밀기: 짧게 떨어지는 저음. 작은 스피커에서도 힘이 느껴지게 배음을 남긴다.
- 기계음: 노리쇠와 탄피. 첫소리 뒤에 놓는다.
- 꼬리: 조금 떨어진 마이크. 바깥의 반사음. 연발총은 짧게 두고, 따로 만든 꼬리를 마지막 발 뒤에 낸다.

같은 자료로 울림(tail_: 바깥, room_: 지붕 아래)과 먼 소리(far_), 폭발음을 만들고, 등 뒤에서 나는 소리(back_)는
가까운 총소리와 발소리 파일에서 귓바퀴가 가리는 높은 대역을 덜어 만든다(step 파일이 먼저 있어야 한다).
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile
from scipy import signal

sys.path.insert(0, str(Path(__file__).parent))
import make_world  # noqa: E402
from make_world import fit, loudness, read  # noqa: E402

RATE = 48000
OUT_RATE = 44100
PEAK_DB = -1.8

# near/body/tail/mech는 [파일 번호, 그 파일 안의 몇 번째 발인지] 목록. 변형마다 하나씩 돌아가며 쓴다.
# gains(dB): body, sub, mech, tail. sub는 저음의 (시작, 끝) Hz와 길이(초). 길이는 seconds.
# tone은 45 Hz부터 한 옥타브씩 여덟 대역이 가질 크기(전체에 대한 dB). 무기의 성격을 정한다.
# 다 누른 뒤에 더하는 것(누르기 앞에 넣으면 다른 대역과 함께 뭉개진다. 크기는 봉우리에 견준 dB):
# punch는 가슴을 치는 저음 [시작 Hz, 끝 Hz, 줄어드는 시간 초, 크기], snap은 첫 25 ms의 날카로운 소리
# [낮은 Hz, 높은 Hz, 줄어드는 시간 초, 크기], bells는 대역을 덜거나 더하는 [Hz, dB, 폭]의 목록.
# level이 있으면 변형마다 그 음량(LUFS)으로 맞춘다.
GUNS = {
    "shot_rifle": {
        "near": [["D_31", 0], ["D_31", 2], ["D_32", 1], ["D_31", 4]],
        "body": [["D_27", 0], ["D_27", 1], ["D_29", 0], ["D_27", 2]],
        "tail": [["D_23", 0], ["D_23", 1], ["D_24", 0], ["D_23", 2]],
        "mech": [["D_8", 0], ["D_9", 0], ["D_10", 0], ["D_8", 0]],
        "gains": [-6, -9, -19, -24], "sub": [150, 58, 0.040], "seconds": 0.38,
        "tone": [-14, -9, -8, -8, -7, -7, -9, -13],
        "drive": 4.2, "floor": -18.5, "trim": 4.0},
    "shot_smg": {
        "near": [["P_24", 0], ["P_30", 1], ["P_24", 3], ["P_24", 5]],
        "body": [["G_26", 0], ["G_26", 1], ["G_32", 0], ["G_26", 2]],
        "tail": [["G_14", 0], ["G_14", 1], ["G_13", 0], ["G_14", 0]],
        "mech": [["D_8", 0], ["D_10", 0], ["D_9", 0], ["D_8", 0]],
        "gains": [-9, -15, -17, -26], "sub": [190, 85, 0.024], "seconds": 0.32,
        "tone": [-25, -17, -13, -10, -7, -5, -6, -10],
        "punch": [165, 105, 0.022, -17], "level": -21.6, "drive": 3.2, "floor": -21, "trim": 4.0},
    "shot_lmg": {
        "near": [["C_25", 0], ["C_25", 3], ["C_28", 1], ["C_25", 6]],
        "body": [["C_39", 0], ["C_42", 0], ["C_39", 1], ["C_42", 1]],
        "tail": [["C_24", 0], ["C_23", 0], ["C_24", 1], ["C_23", 1]],
        "mech": [["C_7", 0], ["C_10", 0], ["C_11", 0], ["C_2", 0]],
        "gains": [-4, -5, -17, -16], "sub": [130, 46, 0.055], "seconds": 0.50,
        "tone": [-14, -8, -4, -8, -13, -13, -10, -16],
        "drive": 4.4, "floor": -15},
    "shot_dmr": {
        "near": [["U_12", 0], ["U_14", 1], ["U_12", 3]],
        "body": [["U_13", 0], ["U_15", 0], ["U_13", 2]],
        "tail": [["U_17", 0], ["U_16", 0], ["U_18", 0]],
        "mech": [["U_4", 0], ["U_5", 0], ["U_6", 0]],
        "gains": [-4, -6, -18, -20], "sub": [140, 50, 0.055], "seconds": 0.75,
        "tone": [-19, -14, -12, -7, -3, -7, -13, -19],
        "punch": [150, 90, 0.030, -15.5], "level": -20.4,
        # 종이 상자 같은 700 Hz를 덜고, 돌격소총보다 굵고 어둡게.
        "bells": [[380, 3.0, 0.9], [760, -3.5, 0.9], [6000, -2.5, 0.8]],
        "drive": 4.2, "floor": -15},
    "shot_pistol": {
        "near": [["X_39", 0], ["X_41", 0], ["X_39", 2]],
        "body": [["X_38", 0], ["X_40", 0], ["X_38", 1]],
        "tail": [["X_30", 0], ["X_30", 1], ["X_31", 0]],
        "mech": [["X_9", 0], ["X_11", 0], ["X_15", 0]],
        "gains": [-6, -13, -17, -24], "sub": [170, 80, 0.026], "seconds": 0.55,
        "tone": [-24, -14, -8, -4, -6, -11, -14, -19],
        "punch": [170, 105, 0.026, -17], "bells": [[700, -6.0, 0.9]],
        "snap": [1800, 9000, 0.006, -6], "level": -22.2, "drive": 3.4, "floor": -18},
    "shot_shotgun": {
        "near": [["O_19", 0], ["O_21", 0], ["K_20", 0]],
        "body": [["O_18", 0], ["O_20", 0], ["K_19", 0]],
        "tail": [["O_14", 0], ["O_15", 0], ["O_17", 0]],
        "mech": [["O_18", 0], ["O_18", 0], ["O_18", 0]],
        "gains": [-3, -3, -60, -17], "sub": [120, 42, 0.080], "seconds": 0.95,
        "tone": [-10, -6, -7, -8, -10, -9, -12, -17],
        # 리볼버와 경기관총과 다르게: 가운데를 비우고 배에 울리는 저음과 찢어지는 첫소리만 남긴다.
        "bells": [[200, -4.0, 0.9], [62, 4.0, 0.8], [1100, -5.0, 0.8]],
        "snap": [2000, 10000, 0.014, 0], "level": -20.1, "drive": 5.0, "floor": -13},
    "shot_sniper": {
        "near": [["W_27", 0], ["M_19", 0], ["W_29", 0]],
        "body": [["W_26", 0], ["W_28", 0], ["M_20", 0]],
        "tail": [["W_22", 0], ["W_23", 0], ["W_25", 0]],
        "mech": [["W_26", 0], ["W_26", 0], ["W_26", 0]],
        "gains": [-3, -2, -60, -14], "sub": [120, 38, 0.095], "seconds": 1.35,
        "tone": [-6, -6, -12, -17, -15, -9, -4, -8],
        "drive": 5.0, "floor": -13},
    # 소음기를 단 총 셋: 가스가 새는 첫소리는 진짜 소음기를 단 총(9 mm 월터 PPQ, .300 새비지)의 것이고, 몸통과
    # 노리쇠와 꼬리는 그 총 자신의 녹음이다. 가벼운 것은 짧고 높게 찰칵거리고, 소총은 노리쇠가 또렷하고, 무거운
    # 것은 낮게 퍽 하고 꼬리가 남는다. 총마다의 크기와 높낮이는 sound_table.gd의 QUIET에 있다.
    "shot_quiet_light": {
        "near": [["X_43", 0], ["X_43", 2], ["X_45", 0]],
        "body": [["G_26", 0], ["G_26", 1], ["G_32", 0]],
        "tail": [["G_14", 0], ["G_14", 1], ["G_13", 0]],
        "mech": [["D_8", 0], ["D_10", 0], ["D_9", 0]],
        "gains": [-8, -16, -7, -22], "sub": [210, 110, 0.018], "seconds": 0.24,
        "tone": [-26, -17, -11, -8, -5, -6, -9, -14],
        "level": -23.4, "drive": 2.4, "floor": -20},
    "shot_quiet_rifle": {
        "near": [["T_29", 0], ["T_31", 0], ["T_29", 1]],
        "body": [["D_27", 0], ["D_27", 1], ["D_29", 0]],
        "tail": [["D_23", 0], ["D_23", 1], ["D_24", 0]],
        "mech": [["D_13", 0], ["D_8", 0], ["D_13", 0]],
        "gains": [-7, -10, -9, -20], "sub": [160, 72, 0.028], "seconds": 0.30,
        "tone": [-16, -9, -6, -6, -8, -10, -13, -19],
        "level": -23.6, "drive": 2.6, "floor": -18.5},
    "shot_quiet_heavy": {
        "near": [["T_31", 1], ["U_17", 0], ["U_19", 0]],
        "body": [["U_13", 0], ["U_15", 0], ["W_26", 0]],
        "tail": [["U_17", 0], ["U_19", 0], ["U_17", 0]],
        "mech": [["U_4", 0], ["U_5", 0], ["U_4", 0]],
        "gains": [-3, -5, -17, -14], "sub": [125, 48, 0.050], "seconds": 0.42,
        "tone": [-10, -5, -5, -7, -9, -13, -18, -26],
        "level": -23.8, "drive": 3.0, "floor": -15.5},
}
# 멀리서 들리는 총소리: 높은 소리가 공기에 깎이고, 반사음이 첫소리만큼 크다.
# [원본, 옥타브 대역의 크기(tone과 같다), 울림이 60 dB 줄어드는 시간(초), 길이, 음량(LUFS, 없으면 봉우리에 맞춘다)]
# 지정사수 소총은 180~360 Hz의 둔한 울림이 커서 소총과 기관단총과 갈리고, 리볼버는 가운데가 비고 위아래가 살아
# 있어 권총과 갈린다. 60 m에서는 이 파일만 들리므로 총의 차이가 여기에 있어야 한다.
FAR = {
    "far_rifle": [[["D_25", 0], ["D_26", 0], ["D_25", 1]], [-16, -9, -6, -6, -7, -12, -18, -34], 0.9, 1.15],
    "far_lmg": [[["C_17", 0], ["C_17", 1], ["C_23", 0]], [-11, -6, -4, -7, -11, -15, -21, -36], 1.2, 1.4],
    "far_smg": [[["G_13", 0], ["P_12", 0]], [-22, -14, -8, -6, -6, -10, -16, -32], 0.7, 0.9],
    "far_dmr": [[["U_16", 0], ["U_18", 0], ["U_17", 1]], [-18, -9, -1, -9, -18, -11, -14, -33], 1.2, 1.3, -18.4],
    "far_sniper": [[["W_23", 0], ["M_23", 0], ["W_25", 0]], [-8, -5, -7, -9, -9, -10, -15, -30], 2.0, 2.1],
    "far_shotgun": [[["O_15", 0], ["O_17", 0]], [-9, -6, -5, -7, -11, -16, -24, -38], 1.0, 1.3],
    "far_pistol": [[["X_31", 0], ["X_33", 0]], [-22, -13, -8, -6, -6, -11, -17, -33], 0.6, 0.8],
    "far_revolver": [[["V_21", 0], ["V_23", 0]], [-18, -4, -5, -22, -9, -5, -11, -28], 0.9, 1.0, -19.6],
}
# 내 총의 꼬리(스테레오): 첫소리를 빼고 바깥의 울림만. 연발총은 마지막 발 뒤에, 나머지는 쏘는 순간부터 난다.
# [원본들(변형마다 하나), 대역, 울림(초), 길이]. 한 발씩 쏘는 총은 쏠 때마다 나므로 변형이 둘이다.
TAILS = {
    "tail_auto": [[["D_23", 0]], [-16, -10, -7, -6, -7, -11, -17, -28], 1.1, 1.3],
    "tail_smg": [[["G_14", 0]], [-24, -14, -8, -6, -6, -10, -16, -28], 0.8, 1.0],
    "tail_heavy": [[["C_23", 0]], [-10, -7, -6, -7, -9, -12, -18, -30], 1.4, 1.6],
    "tail_dmr": [[["U_17", 0], ["U_16", 0]], [-16, -11, -8, -6, -6, -9, -15, -27], 1.3, 1.4],
    "tail_pistol": [[["X_30", 0], ["X_31", 0]], [-24, -14, -8, -5, -6, -11, -17, -28], 0.7, 0.9],
    "tail_shotgun": [[["O_14", 0], ["O_15", 0]], [-9, -5, -5, -8, -12, -17, -23, -34], 1.5, 1.6],
    "tail_sniper": [[["W_22", 0], ["W_23", 0]], [-7, -5, -7, -10, -11, -12, -15, -24], 2.2, 2.3],
}
# 지붕 아래의 울림(스테레오): 벽이 가까워 바로 돌아오고, 촘촘하고, 금방 사라진다. [원본, 대역, 울림(초), 길이]
ROOMS = {
    "room_light": [[["G_26", 0]], [-24, -13, -7, -6, -6, -9, -14, -22], 0.42, 0.5],
    "room_rifle": [[["D_27", 0]], [-15, -9, -6, -7, -7, -9, -13, -20], 0.50, 0.6],
    "room_heavy": [[["O_18", 0]], [-10, -6, -5, -8, -9, -12, -16, -24], 0.65, 0.75],
}
# 폭발: 총소리를 느리게 돌려 덩치를 키우고, 깊은 저음과 긴 울림, 떨어지는 파편을 더한다.
# source [파일, 발]의 목록이고 변형마다 하나씩 쓴다. slow(느린 정도), sub(sub와 같다), decay(울림 초),
# debris(파편 크기 dB), crack(터지는 순간의 날카로운 소리 dB), press(봉우리를 누를 양 dB), seconds.
# tone의 가운데(360~2900 Hz)를 살려 둬야 저음이 안 나는 휴대폰 스피커에서도 총소리보다 크게 들린다.
BLASTS = {
    "explosion": {"source": [["O_19", 0], ["K_20", 0], ["W_27", 0]], "slow": 2.6, "sub": [95, 34, 0.26],
                  "decay": 2.0, "debris": -17, "crack": -4, "press": 8, "seconds": 2.4,
                  "tone": [-9, -7, -7, -7, -8, -10, -13, -19], "drive": 6.0},
    "flashbang": {"source": [["U_12", 0]], "slow": 1.25, "sub": [210, 90, 0.05], "decay": 1.3,
                  "debris": -40, "crack": -6, "press": 6, "seconds": 1.5, "tone": [-16, -10, -8, -8, -8, -8, -9, -11],
                  "drive": 6.0},
}
# 먼 폭발: 날카로운 첫소리는 공기가 깎고, 낮은 우르릉거림이 길게 남는다. 값은 BLASTS와 같고 low 위는 덜어 낸다.
FAR_BLASTS = {
    "far_explosion": {"source": [["O_19", 0], ["W_27", 0]], "slow": 2.9, "sub": [70, 30, 0.40], "decay": 3.4,
                      "debris": -70, "crack": -40, "press": 7, "seconds": 3.2, "low": 1500,
                      "tone": [-8, -6, -6, -6, -10, -18, -30, -42], "drive": 5.0, "level": -18.0},
}
# 등 뒤에서 나는 소리: 귓바퀴가 앞에서 온 높은 소리만 모아 주므로 뒤에서 온 것은 무디다(사람은 1 kHz 언저리가
# 도드라지면 뒤, 3~5 kHz가 도드라지면 앞으로 듣는다). 웹에는 소리마다 거는 필터가 없어 파일로 둔다.
# 만들 파일의 앞머리 → 변형 수. 원본은 이미 만든 앞쪽 파일이다.
BACKS = {"shot_rifle": 2, "shot_smg": 2, "shot_lmg": 2, "shot_dmr": 2, "shot_pistol": 2, "shot_revolver": 2,
         "shot_shotgun": 2, "shot_sniper": 2, "step": 3, "step_metal": 3, "step_dirt": 3, "step_snow": 3, "step_wood": 3}
BACK_EQ = [(1000, 2.5, 1.0), (4000, -9.0, 0.7), (8500, -14.0, 0.6)]
BACK_DROP = 1.5
_cache = {}


def db(value):
    return 10 ** (value / 20)


def recording(folder, code):
    if code not in _cache:
        path = next(iter(sorted(folder.glob("*/%s.wav" % code))))
        x, rate = soundfile.read(path, always_2d=True, dtype="float32")
        _cache[code] = signal.resample_poly(x, 1, rate // RATE, axis=0).astype(np.float64)
    return _cache[code]


def shots(x):
    """발사 하나하나가 시작하는 자리. 가장 큰 봉우리의 절반을 넘고 0.12초 넘게 떨어진 것."""
    step = RATE // 500
    m = np.abs(x).max(axis=1)
    level = m[:len(m) // step * step].reshape(-1, step).max(axis=1)
    found, last = [], -999
    for i in np.flatnonzero(level > level.max() * 0.45):
        if i - last > 60:
            begin = max(0, (i - 4) * step)
            found.append(begin + int(np.argmax(m[begin:begin + 6 * step] > 0.12 * level[i])))
        last = i
    return found


def take(folder, spec, seconds, channel=0, lead=0.0004):
    x = recording(folder, spec[0])
    at = shots(x)
    start = max(0, at[spec[1] % len(at)] - int(lead * RATE))
    y = x[start:start + int(seconds * RATE)]
    y = np.pad(y, ((0, int(seconds * RATE) - len(y)), (0, 0)))
    y = y / np.abs(y).max()
    return y if channel is None else y[:, min(channel, y.shape[1] - 1)]


def envelope(x, ms):
    width = max(1, int(RATE * ms / 1000))
    power = np.cumsum(np.concatenate([np.zeros(width), x * x]))
    return np.sqrt((power[width:] - power[:-width])[:len(x)] / width + 1e-14)


def lift(x, amount, floor_db, ms=6.0):
    """작은 소리를 끌어올린다(위로 누르기). 녹음의 잡음 바닥은 올리지 않는다."""
    level = envelope(x, ms)
    level = np.maximum(level / level.max(), db(floor_db))
    return x * level ** (-amount)


def band(x, low, high, order=2):
    if low:
        x = signal.sosfilt(signal.butter(order, low, "highpass", fs=RATE, output="sos"), x)
    if high:
        x = signal.sosfilt(signal.butter(order, high, "lowpass", fs=RATE, output="sos"), x)
    return x


def bell(x, freq, gain, q=0.8):
    a, w = 10 ** (gain / 40), 2 * np.pi * freq / RATE
    alpha = np.sin(w) / (2 * q)
    b = np.array([1 + alpha * a, -2 * np.cos(w), 1 - alpha * a])
    c = np.array([1 + alpha / a, -2 * np.cos(w), 1 - alpha / a])
    return signal.lfilter(b / c[0], c / c[0], x)


def voice(x, tone):
    """옥타브 대역의 크기를 tone에 맞춘다(한 대역에서 위아래 10 dB까지)."""
    freqs = [45 * 2 ** (k + 0.5) for k in range(len(tone))]
    for _ in range(2):
        power = np.abs(np.fft.rfft(x)) ** 2
        axis = np.fft.rfftfreq(len(x), 1 / RATE)
        for freq, want in zip(freqs, tone):
            inside = (axis >= freq / 2 ** 0.5) & (axis < freq * 2 ** 0.5)
            have = 10 * np.log10(power[inside].sum() / power.sum() + 1e-9)
            x = bell(x, freq, float(np.clip((want - have) * 0.7, -10, 10)), 1.1)
    return x


def clip(x, drive):
    """네 배 표본율에서 부드럽게 찌그러뜨린다. 봉우리를 눌러 몸통을 크게 들리게 한다."""
    y = signal.resample_poly(x, 4, 1)
    y = np.tanh(drive * y) / np.tanh(drive)
    return signal.resample_poly(y, 1, 4)[:len(x)]


def press(x, trim):
    """봉우리만 trim dB만큼 부드럽게 누른다. 음량은 그대로인데 여러 총이 겹칠 때 넘치지 않는다."""
    y = signal.resample_poly(x, 4, 1)
    size = np.abs(y)
    top = size.max() * db(-trim)
    knee = 0.6 * top
    over = np.maximum(size - knee, 0)
    y = np.sign(y) * np.where(size > knee, knee + (top - knee) * np.tanh(over / (top - knee)), size)
    return signal.resample_poly(y, 1, 4)[:len(x)]


def sub(spec, count):
    start, end, decay = spec
    t = np.arange(count) / RATE
    phase = 2 * np.pi * (end * t + (start - end) * 0.012 * (1 - np.exp(-t / 0.012)))
    tone = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.15 * np.sin(3 * phase)
    return tone * np.exp(-t / decay) * np.minimum(1, t / 0.0012)


def fades(x, out):
    x = x.copy()
    a, b = int(0.0003 * RATE), int(out * RATE)
    shape = (lambda v: v[:, None]) if x.ndim > 1 else (lambda v: v)
    x[:a] *= shape(np.linspace(0, 1, a))
    x[-b:] *= shape(np.cos(np.linspace(0, np.pi / 2, b)) ** 2)
    return x


def save(x, path, quality):
    y = signal.resample_poly(x, OUT_RATE // 300, RATE // 300, axis=0)
    y = y * db(PEAK_DB) / np.abs(signal.resample_poly(y, 4, 1, axis=0)).max()
    write(y, path, quality)
    # 압축하며 봉우리가 조금 솟는 일이 있다. 한도를 넘으면 그만큼 낮춰 다시 쓴다.
    over = 20 * np.log10(np.abs(signal.resample_poly(read(path), 4, 1, axis=0)).max()) + 1.2
    if over > 0:
        write(y * db(-over), path, quality)


def write(y, path, quality):
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f64le", "-ar", str(OUT_RATE),
         "-ac", str(1 if y.ndim == 1 else y.shape[1]), "-i", "-", "-map_metadata", "-1",
         "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis",
         "-q:a", str(quality), str(path)], input=y.tobytes(), check=True)


def near_shot(folder, gun, index):
    pick = lambda key: gun[key][index % len(gun[key])]
    unit = lambda v: v / (np.abs(v).max() + 1e-9)
    count = int(gun["seconds"] * RATE)
    t = np.arange(count) / RATE
    crack = band(take(folder, pick("near"), gun["seconds"]), 60, None)
    crack *= np.exp(-np.maximum(0, t - 0.004) / 0.030)
    body = band(take(folder, pick("body"), gun["seconds"]), 55, None)
    body = lift(body, 0.42, -44) * np.exp(-t / 0.055)
    tail = band(take(folder, pick("tail"), gun["seconds"]), 90, 6500)
    # 반사음 하나가 두 번째 총성처럼 튀지 않게 고르게 편 뒤 다시 줄어들게 한다.
    tail = lift(tail, 0.9, -50, 12) * np.minimum(1, np.maximum(0, t - 0.02) / 0.05)
    tail = 0.5 * unit(tail) + outdoors(unit(body), max(0.5, gun["seconds"]), index + 1)
    tail *= np.exp(-t / (gun["seconds"] * 0.3))
    mech = band(take(folder, pick("mech"), 0.09, lead=0.002), 1400, 9000)
    late = int((0.030 + 0.004 * (index % 3)) * RATE)
    levels = [db(g) for g in gun["gains"]]
    mix = crack + levels[0] * unit(body) + levels[1] * unit(sub(gun["sub"], count))
    mix += levels[3] * unit(tail)
    mix = clip(unit(voice(mix, gun["tone"])), gun["drive"])
    mix = voice(mix, gun["tone"])
    # 첫 10 ms와 그 뒤 몸통의 차이를 정해진 값으로 맞춘다. 연발이 한 덩어리로 뭉개지지 않게 한다.
    onset = int(np.argmax(np.abs(mix) > 0.1 * np.abs(mix).max()))
    ms = RATE // 1000
    peak = np.abs(mix[onset:onset + 10 * ms]).max()
    rest = np.sqrt((mix[onset + 20 * ms:onset + 80 * ms] ** 2).mean())
    want = peak * db(gun["floor"])
    since = (np.arange(count) - onset) / RATE
    ramp = np.clip((since - 0.006) / 0.014, 0, 1)
    mix *= 1 + ramp * (min(want / rest, 4.0) - 1)
    mix = finish(mix, onset, peak, gun, band(take(folder, pick("near"), 0.06), 60, None))
    # 기계음은 누르기 뒤에 넣어야 총성만큼 커지지 않는다.
    mix[late:late + len(mech)] += peak * levels[2] * unit(mech)
    if "trim" in gun:
        mix = press(mix, gun["trim"])
    return fades(mix, min(0.12, gun["seconds"] * 0.35))


def finish(mix, onset, peak, gun, near):
    """대역을 다듬고, 가슴을 치는 저음(punch)과 첫머리의 날카로운 소리(snap)를 얹는다."""
    for freq, gain, width in gun.get("bells", []):
        mix = bell(mix, freq, gain, width)
    if "punch" in gun:
        *spec, gain = gun["punch"]
        low = sub(spec, len(mix) - onset)
        mix[onset:] += peak * db(gain) * low / np.abs(low).max()
    if "snap" in gun:
        low, high, decay, gain = gun["snap"]
        crack = band(near, low, high, 3)
        crack *= np.exp(-np.arange(len(crack)) / RATE / decay)
        # 진폭이 고른 짧은 터짐이 되게 눌러, 봉우리는 그대로 두고 첫 25 ms를 채운다.
        crack = np.tanh(3.0 * crack / np.abs(crack).max())
        begin = max(0, onset - int(np.argmax(np.abs(crack) > 0.3)))
        mix[begin:begin + len(crack)] += peak * db(gain) * crack[:len(mix) - begin]
    return mix


def outdoors(x, decay, seed, clumps=1.0):
    """바깥의 울림: 건물과 땅에서 돌아온 수많은 반사음. 늦게 올수록 작고 무디다. clumps는 뭉치의 크기."""
    rng = np.random.default_rng(seed)
    count = int(decay * 1.1 * RATE)
    t = np.arange(count) / RATE
    noise = rng.normal(size=count)
    room = np.zeros(count)
    for low, high, speed in [(60, 350, 0.8), (350, 1400, 1.0), (1400, 5000, 1.9)]:
        room += band(noise, low, high) * 10 ** (-3 * speed * t / decay)
    # 큰 벽에서 온 뭉치 몇 개. 넓게 번져 있어 또 한 발로 들리지 않는다.
    swell = np.ones(count)
    for at in rng.uniform(0.05, 0.45, 4):
        swell += clumps * rng.uniform(0.5, 1.2) * np.exp(-((t - at) / 0.035) ** 2)
    room *= swell * np.minimum(1, t / 0.018)
    y = signal.fftconvolve(x, room)[:len(x)]
    return y / (np.abs(y).max() + 1e-9)


def far_shot(folder, spec, tone, decay, seconds):
    x = band(take(folder, spec, seconds), 50, 7000)
    t = np.arange(len(x)) / RATE
    early = lift(x, 0.4, -46) * np.exp(-t / 0.05)
    early /= np.abs(early).max()
    back = outdoors(early, decay, sum(map(ord, spec[0])))
    y = voice(early + 0.24 * back, tone)
    y = clip(y / np.abs(y).max(), 3.0)
    return fades(y, seconds * 0.4)


def tail_only(folder, spec, tone, decay, seconds, index=0):
    x = band(take(folder, spec, seconds), 50, 7000)
    x *= np.exp(-np.arange(len(x)) / RATE / 0.05)
    # 뭉치가 크면 한 발 뒤에 또 한 발이 난 것처럼 들린다.
    sides = [voice(outdoors(x, decay, seed, 0.3), tone) for seed in (11 + 2 * index, 12 + 2 * index)]
    # 두 쪽이 조금만 다르게: 넓지만 가운데가 비지 않는다.
    middle = 0.5 * (sides[0] + sides[1])
    y = np.stack([middle + 0.75 * (side - middle) for side in sides], axis=1)
    return fades(y / np.abs(y).max(), seconds * 0.4)


def room_only(folder, spec, tone, decay, seconds, index=0):
    """방 안의 울림. 가까운 벽 여섯에서 돌아온 첫 반사음과, 그 뒤를 채우는 촘촘한 잔향."""
    x = band(take(folder, spec, seconds), 80, 9000)
    x *= np.exp(-np.arange(len(x)) / RATE / 0.03)
    count = int(seconds * RATE)
    t = np.arange(count) / RATE
    sides = []
    for seed in (31 + 2 * index, 32 + 2 * index):
        rng = np.random.default_rng(seed)
        room = np.zeros(count)
        for low, high, speed in [(80, 500, 0.8), (500, 2500, 1.0), (2500, 8000, 1.6)]:
            room += band(rng.normal(size=count), low, high) * 10 ** (-3 * speed * t / decay)
        room *= np.minimum(1, np.maximum(0, t - 0.012) / 0.025)
        for at in rng.uniform(0.005, 0.034, 6):
            room[int(at * RATE)] += rng.choice([-1, 1]) * rng.uniform(8, 16) * (1 - at * 12)
        sides.append(voice(signal.fftconvolve(x, room)[:count], tone))
    middle = 0.5 * (sides[0] + sides[1])
    y = np.stack([middle + 0.9 * (side - middle) for side in sides], axis=1)
    return fades(y / np.abs(y).max(), seconds * 0.4)


def from_behind(x):
    for freq, gain, width in BACK_EQ:
        x = bell(x, freq, gain, width)
    return x


def debris(count, seed=5):
    """돌과 흙이 떨어지는 소리: 드문드문 이어지는 작고 짧은 부딪힘."""
    rng = np.random.default_rng(seed)
    x = np.zeros(count)
    for at in 0.12 + rng.exponential(0.45, 70):
        start = int(at * RATE)
        length = int(rng.uniform(0.008, 0.03) * RATE)
        if start + length < count:
            grain = rng.normal(size=length) * np.exp(-np.arange(length) / (length * 0.25))
            x[start:start + length] += grain * rng.uniform(0.2, 1.0) ** 2 * np.exp(-at / 0.7)
    x = band(x, 500, 6000)
    return x / np.abs(x).max()


def blast(folder, row, index):
    count = int(row["seconds"] * RATE)
    t = np.arange(count) / RATE
    source = row["source"][index]
    x = take(folder, source, row["seconds"] / row["slow"])
    x = signal.resample(x, count)
    # 느리게 돌리면 무뎌지므로 제 빠르기의 첫소리를 앞에 겹쳐 터지는 순간을 살린다.
    snap = band(take(folder, source, 0.05), 700, None)
    snap *= np.exp(-np.arange(len(snap)) / RATE / 0.006)
    body = lift(x, 0.4, -46) * np.exp(-t / 0.16)
    body = 0.8 * body / np.abs(body).max() + 0.9 * sub(row["sub"], count)
    body[:len(snap)] += 0.9 * snap
    y = body + 0.42 * outdoors(body, row["decay"], 21 + index, 0.5)
    y = voice(y, row["tone"])
    y = clip(y / np.abs(y).max(), row["drive"])
    y = voice(y, row["tone"])
    y /= np.abs(y).max()
    y[:len(snap)] += db(row["crack"]) * snap / np.abs(snap).max()
    y += db(row["debris"]) * debris(count, 5 + index)
    if "low" in row:
        y = band(y, None, row["low"], 3)
    # 첫머리의 봉우리를 눌러 몸통과 울림이 크게 들리게 한다.
    return fades(press(y, row["press"]), row["seconds"] * 0.4)


def near_name(name, index):
    """첫 변형은 번호가 없다. 무기 데이터(.tres)의 shot_sound가 그 파일을 가리킨다."""
    return name + (".ogg" if index == 0 else "_%d.ogg" % (index + 1))


def main():
    folder, target = Path(sys.argv[1]), Path(sys.argv[2])
    only = set(sys.argv[3:])
    target.mkdir(parents=True, exist_ok=True)
    for name, gun in GUNS.items():
        if not only or name in only:
            for index in range(len(gun["near"])):
                shot, path = near_shot(folder, gun, index), target / near_name(name, index)
                if "level" in gun:
                    make_world.save(fit(shot, gun["level"]), path, 4)
                else:
                    save(shot, path, 4)
            _cache.clear()
    for name, row in list(BLASTS.items()) + list(FAR_BLASTS.items()):
        if not only or name in only:
            for index in range(len(row["source"])):
                many = "_%d" % (index + 1) if len(row["source"]) > 1 else ""
                sound, path = blast(folder, row, index), target / (name + many + ".ogg")
                if "level" in row:
                    make_world.save(fit(sound, row["level"]), path, 2)
                else:
                    save(sound, path, 4)
    for name, (specs, tone, decay, seconds, *level) in FAR.items():
        if not only or name in only:
            for index, spec in enumerate(specs):
                sound, path = far_shot(folder, spec, tone, decay, seconds), target / ("%s_%d.ogg" % (name, index + 1))
                if level:
                    make_world.save(fit(sound, level[0]), path, 2)
                else:
                    save(sound, path, 2)
            _cache.clear()
    for rows, make in ((TAILS, tail_only), (ROOMS, room_only)):
        for name, (specs, tone, decay, seconds) in rows.items():
            if not only or name in only:
                for index, spec in enumerate(specs):
                    many = "_%d" % (index + 1) if len(specs) > 1 else ""
                    path = target / (name + many + ".ogg")
                    sound = make(folder, spec, tone, decay, seconds, 4 * index)
                    if index == 0:
                        save(sound, path, 2)
                        level = loudness(read(path))
                    else:
                        make_world.save(fit(sound, level), path, 2)
                _cache.clear()
    for name, count in BACKS.items():
        if not only or "back_" + name in only:
            for index in range(count):
                path = near_name(name, index) if name.startswith("shot") else "%s_%d.ogg" % (name, index + 1)
                front = read(target / path).mean(axis=1)
                # 뒤쪽 파일은 모두 앞쪽보다 같은 만큼만 작다. 나머지 차이는 음색이다.
                rear = fit(from_behind(front), loudness(front) - (BACK_DROP if name.startswith("shot") else 0.5))
                rear = signal.resample_poly(rear, OUT_RATE // 300, RATE // 300)
                write(rear, target / ("back_%s_%d.ogg" % (name, index + 1)), 1)


if __name__ == "__main__":
    main()
