#!/usr/bin/env python3
"""총소리와 음성이 아닌 소리를 만든다: 발소리, 탄착, 스치는 총알, 쓰러짐, 배경음, 결과 음악, 신호음.

  python3 tools/audio/make_world.py <VARCO 원본 폴더> game/audio [이름...]
  python3 tools/audio/make_world.py --level game/audio     (이미 있는 파일의 크기만 표에 맞춘다)

원본은 VARCO Sound가 만들어 준 파일이다. 이름은 <이름>_<번호>__<파일 ID 앞 8자리>.wav이고, 온전한 ID는
tools/audio/SOURCES.md에 있다. 필요한 것: numpy, scipy, soundfile, ffmpeg.

모든 파일은 K 가중 400 ms 최대 음량을 LEVELS와 각 표의 값에 맞추고, 봉우리는 -1.8 dBTP 아래로 누른다.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile
from scipy import ndimage, signal
from scipy.fft import next_fast_len

RATE = 48000
CEILING = -1.8

# 이름 → (원본, 시작 초, 길이 초, 목표 음량, 옵션). 옵션: low/high(저역/고역 통과 Hz), pitch(재생 빠르기),
# fade(끝 페이드 초), lead(시작 앞에 남길 초), snap(맨 앞에 붙이는 초음속 파열음의 크기),
# lift(400~2500 Hz를 키울 dB), tone(45 Hz부터 한 옥타브씩의 크기. make_shots.py의 voice와 같다),
# heel(뒤꿈치 뒤에 오는 발끝 소리를 줄일 dB. 발이 닿는 순간이 가장 커야 걸음과 맞는다).
CUTS = {}
# 발소리의 음색. 한 표면의 걸음은 모두 같은 바닥으로, 다른 표면과는 다르게 들려야 한다(check_levels.py가 잰다).
# 콘크리트는 단단한 뒤꿈치와 모래 섞인 딱딱함, 흙은 고르게 바스락거림, 눈은 눌리며 뽀드득거리는 1~3 kHz.
CONCRETE = [-20, -8, -4, -6, -12, -11, -12, -18]
DIRT = [-17, -8, -6, -10, -10, -9, -10, -12]
SNOW = [-24, -14, -11, -9, -6, -5, -9, -17]
WOOD = [-16, -9, -5, -4, -8, -16, -26, -38]


def _cuts(name, rows, seconds, level, **options):
    for index, (source, at) in enumerate(rows):
        CUTS["%s_%d" % (name, index + 1)] = (source, at, seconds, level, options)


_cuts("step", [("concrete_steps_4", t) for t in (0.07, 0.68, 1.18, 1.82, 4.67, 7.95)], 0.28, -22.4,
      tone=CONCRETE, heel=12)
_cuts("step_metal", [("steel_steps_2", t) for t in (0.05, 0.94, 1.74, 3.96, 5.92)], 0.32, -24)
_cuts("step_dirt", [("boot_steps_1", 1.94), ("boot_steps_1", 4.05), ("boot_steps_1", 5.84),
                    ("boot_steps_1", 7.71), ("boot_steps_3", 2.08)], 0.30, -24, high=90, tone=DIRT)
_cuts("step_snow", [("snow_steps_1", t) for t in (3.62, 4.31, 5.95, 7.20, 8.16)], 0.36, -24, high=90, tone=SNOW)
_cuts("step_wood", [("boot_thud_4", t) for t in (0.76, 1.65, 3.02, 3.44, 3.90)], 0.28, -24, tone=WOOD)
_cuts("impact_metal", [("metal_ping_1", 0.0), ("metal_ping_3", 0.03), ("metal_ping_4", 0.04)],
      0.55, -19, high=120)
_cuts("impact_dirt", [("dirt_thud_5", 0.06), ("dirt_thud_5", 1.76), ("dirt_thud_5", 3.48)],
      0.45, -19, high=70, lift=5)
_cuts("impact_snow", [("dirt_thud_4", 0.08), ("dirt_thud_4", 2.10), ("dirt_thud_4", 3.67)],
      0.42, -20, high=90, low=5200, lift=4)
_cuts("impact_wood", [("wood_bullet_4", 0.07), ("wood_bullet_4", 4.10), ("wood_bullet_4", 7.82)],
      0.45, -19, high=80)
_cuts("near_miss", [("bullet_whizz_2", 0.62), ("bullet_whizz_3", 0.36), ("bullet_whizz_4", 0.32),
                    ("bullet_whizz_5", 0.57)], 0.32, -19, high=500, fade=0.2, snap=0.9)
_cuts("fall", [("gear_fall_3", 0.22), ("gear_fall_5", 1.74), ("gear_fall_2", 4.20)],
      0.85, -19, high=50, fade=0.3)
_cuts("amb_gull", [("seagull_calls_1", 2.60), ("seagull_calls_3", 4.60), ("seagull_calls_4", 3.70)],
      2.4, -20, high=500, fade=0.8, lead=0.05)
_cuts("amb_creak", [("steel_creak_1", 1.75), ("steel_creak_2", 3.60)], 3.2, -20, fade=1.2, lead=0.2)
_cuts("amb_steam", [("steam_hiss_1", 0.04), ("steam_hiss_4", 0.03)], 2.4, -20, fade=1.2, lead=0.03,
      low=9000)
_cuts("amb_cable", [("cable_tap_2", 0.55), ("cable_tap_4", 4.10)], 2.4, -20, fade=0.6)
_cuts("amb_crow", [("crow_caw_2", 1.76), ("crow_caw_4", 0.99)], 2.6, -20, high=300, fade=0.6)
CUTS["death"] = ("gear_fall_3", 0.22, 0.95, -18, {"low": 1100, "pitch": 0.8, "fade": 0.4})
# 남이 총에 맞는 소리(짧고 무딘 '퍽'). 내가 맞는 소리와 다르고, 맞힘을 알리는 신호음을 가리지 않게 낮다.
_cuts("flesh", [("dirt_thud_5", 0.06), ("dirt_thud_5", 1.76), ("dirt_thud_5", 3.48)],
      0.16, -22, high=110, low=2600, fade=0.12, pitch=1.25)
# 연막탄이 터지는 순간. 뒤의 연기는 smoke_hiss(LOOPS)가 이어 낸다.
CUTS["smoke_pop"] = ("smoke_grenade_2", 0.0, 0.9, -20.5, {"high": 60, "fade": 0.6, "low": 7000})
CUTS["wave_horn"] = ("war_horn_4", 0.10, 3.2, -17, {"high": 60, "fade": 1.4, "lead": 0.05})

# 배경음: 여러 원본을 겹쳐 이은 스테레오 반복음. 왼쪽과 오른쪽은 다른 차례로 이어 넓게 들린다.
BED_SECONDS = 32
BED_LEVEL = -20
BEDS = {
    "ambience_harbor": ["harbor_ambience_1", "harbor_ambience_3", "harbor_ambience_2",
                        "harbor_ambience_5", "harbor_ambience_4"],
    "ambience_refinery": ["refinery_ambience_1", "refinery_ambience_3", "refinery_ambience_5",
                          "refinery_ambience_2", "refinery_ambience_4"],
    "ambience_wind": ["mountain_wind_2", "mountain_wind_1", "mountain_wind_3", "mountain_wind_5",
                      "mountain_wind_4", "mountain_wind_1"],
    "ambience_yard": ["container_yard_2", "container_yard_4", "container_yard_3",
                      "container_yard_5", "container_yard_4"],
    "ambience_desert": ["desert_ambience_5", "desert_ambience_4", "desert_ambience_1",
                        "desert_ambience_3", "desert_ambience_5"],
}
# 계속 도는 소리: (원본, 길이 초, 목표 음량, 원본에서 쓰지 않을 앞뒤 초, 저역/고역 통과 Hz).
LOOPS = {"amb_pump": ("pump_hum_4", 4.8, -20, 0.0, 45, 0),
         "smoke_hiss": ("steam_hiss_4", 3.2, -21, 0.25, 260, 5200)}
# 음악: (원본, 시작 초, 길이 초, 목표 음량, 끝 페이드 초).
MUSIC = {
    "victory": ("Triumph_in_ten_seconds_2", 173.64, 6.4, -15, 1.6),
    "defeat": ("Fallen_honor_1", 0.60, 6.2, -16, 1.6),
    # 라운드 결과와 무승부: 이긴 음악의 마지막 화음(라장조), 진 음악의 첫 화음(라단조), 화음 없는 북소리.
    "round_won": ("Triumph_in_ten_seconds_2", 177.93, 2.2, -16, 1.0, 3),
    "round_lost": ("Fallen_honor_2", 1.16, 1.7, -16, 0.8, 9),
    "draw": ("Final_conflict_pulse_2", 0.19, 1.6, -16, 0.4, 14),
}
# 반복 음악: (원본, [악절의 시작 초], 악절의 길이 초, 목표 음량). 마지막 1분에는 음악이 점점 차올라야 하므로,
# 원본에서 여덟째 마디마다 숨을 고르는 자리를 빼고 일곱 마디(2초씩)짜리 악절 둘을 이어 28초를 돈다. 어느 2초도
# 가운데보다 3 dB 넘게 작지 않다(check_levels.py가 잰다).
PHRASES = {"tension": ("Final_conflict_pulse_2", [48.205, 80.205], 14.0, -16)}
PHRASE_FADE = 0.06
# 이미 있던 파일의 목표 음량. 장전 소리끼리, 발소리끼리 크기가 들쭉날쭉하지 않게 한다.
LEVELS = {
    "hitmarker": -20, "headshot": -19, "kill": -18, "hurt": -19, "bolt": -21, "pump": -21,
    "mag_in": -23, "mag_out": -24, "pistol_in": -24, "equip": -25, "pin": -25,
    "dry": -26, "bounce_1": -23, "land": -22, "slide_1": -20, "vault": -21, "throw": -21,
    "medal": -20, "level_up": -19, "streak_ready": -19, "uav": -19, "jam": -19, "alarm": -18, "tag": -21,
    "ui_click": -27, "jet_flyby": -16, "impact_1": -19, "impact_2": -19, "impact_3": -19,
    "far_rifle_1": -17.5, "far_rifle_2": -17.5, "far_rifle_3": -17.5, "far_smg_1": -19,
    "far_smg_2": -19, "far_lmg_1": -17, "far_lmg_2": -17, "far_lmg_3": -17,
    "far_dmr_1": -18.5, "far_dmr_2": -18.5, "far_dmr_3": -18.5,
    "far_sniper_1": -17, "far_sniper_2": -17, "far_sniper_3": -17,
    "far_shotgun_1": -17.5, "far_shotgun_2": -17.5, "far_pistol_1": -20, "far_pistol_2": -20,
    "explosion_1": -18, "explosion_2": -18, "explosion_3": -18,
}
# 이미 있던 파일에서 쓸 구간: (시작 초, 길이 초, 끝 페이드 초).
SHORTEN = {"level_up": (0.30, 1.9, 0.8), "impact_1": (0.028, 0.48, 0.15)}


def db(value):
    return 10 ** (value / 20)


def read(path):
    x, rate = soundfile.read(path, always_2d=True, dtype="float64")
    return x if rate == RATE else signal.resample_poly(x, RATE // 100, rate // 100, axis=0)


def source(folder, name, stereo=False):
    path = next(iter(sorted(folder.glob(name + "__*"))))
    x = read(path)
    return x if stereo else x.mean(axis=1)


def weigh(x):
    """BS.1770의 K 가중(귀가 느끼는 크기에 맞춘 필터)."""
    n = next_fast_len(len(x) + RATE // 2)
    z = np.exp(-2j * np.pi * np.fft.rfftfreq(n))
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z ** 2) / (
        1 - 1.69065929318241 * z + 0.73248077421585 * z ** 2)
    cut = (1 - 2 * z + z ** 2) / (1 - 1.99004745483398 * z + 0.99007225036621 * z ** 2)
    shape = (-1,) + (1,) * (x.ndim - 1)
    y = np.fft.irfft(np.fft.rfft(x, n, axis=0) * (shelf * cut).reshape(shape), n, axis=0)
    return y[:len(x) + RATE // 2]


def loudness(x, ms=400, middle=False):
    """400 ms 창의 가장 큰(middle이면 가운데) 음량, LUFS."""
    y = weigh(x) ** 2
    y = y.sum(axis=1) if y.ndim > 1 else y
    width = RATE * ms // 1000
    total = np.cumsum(np.concatenate([np.zeros(width), y, np.zeros(width)]))
    power = (total[width:] - total[:-width]) / width
    power = np.median(power[width:len(x)]) if middle else power.max()
    return -0.691 + 10 * np.log10(power + 1e-12)


def limit(x, ceiling=CEILING):
    """봉우리만 누른다. 1.5 ms 앞을 보고 부드럽게 줄인다."""
    level = np.abs(signal.resample_poly(x, 4, 1, axis=0))
    level = level.max(axis=1) if level.ndim > 1 else level
    level = level[:len(level) // 4 * 4].reshape(-1, 4).max(axis=1)
    gain = np.minimum(1, db(ceiling) / np.maximum(level, 1e-9))
    width = int(0.0015 * RATE)
    gain = ndimage.minimum_filter1d(gain, 2 * width + 1)
    gain = ndimage.uniform_filter1d(gain, width)
    gain = np.pad(gain, (0, max(0, len(x) - len(gain))), "edge")[:len(x)]
    return x * (gain if x.ndim == 1 else gain[:, None])


def fit(x, target, middle=False):
    for _ in range(4):
        x = limit(x * db(target - loudness(x, middle=middle)))
    return x


def band(x, low=0, high=0, order=2):
    for freq, kind in ((low, "highpass"), (high, "lowpass")):
        if freq:
            x = signal.sosfilt(signal.butter(order, freq, kind, fs=RATE, output="sos"), x, axis=0)
    return x


def fades(x, begin, end):
    x = x.copy()
    a, b = max(1, int(begin * RATE)), max(1, int(end * RATE))
    ramp = (lambda v: v[:, None]) if x.ndim > 1 else (lambda v: v)
    x[:a] *= ramp(np.sin(np.linspace(0, np.pi / 2, a)) ** 2)
    x[-b:] *= ramp(np.cos(np.linspace(0, np.pi / 2, b)) ** 2)
    return x


def save(x, path, quality=3, rate=44100):
    y = signal.resample_poly(x, rate // 100, RATE // 100, axis=0)
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f64le", "-ar", str(rate),
         "-ac", str(1 if y.ndim == 1 else y.shape[1]), "-i", "-", "-map_metadata", "-1",
         "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis",
         "-q:a", str(quality), str(path)], input=y.tobytes(), check=True)


def cut(folder, row):
    name, at, seconds, level, options = row
    x = source(folder, name)
    lead = options.get("lead", 0.004)
    begin = max(0, int((at - lead) * RATE))
    if "lead" not in options:
        # 적힌 자리 근처에서 소리가 실제로 솟는 곳을 찾아 앞의 빈틈을 없앤다.
        part = np.abs(x[begin:begin + int(0.09 * RATE)])
        begin += max(0, int(np.argmax(part > 0.2 * part.max())) - int(0.001 * RATE))
    x = x[begin:begin + int(seconds * RATE)]
    if "pitch" in options:
        x = signal.resample(x, int(len(x) / options["pitch"]))
    x = band(x, options.get("high", 40), options.get("low", 0))
    if "lift" in options:
        # 저음이 안 나는 작은 스피커에서도 들리게 400~2500 Hz를 키운다.
        x = x + (db(options["lift"]) - 1) * band(x, 400, 2500, 1)
    if "tone" in options:
        from make_shots import voice
        x = voice(x, options["tone"])
    if "heel" in options:
        late = np.clip((np.arange(len(x)) / RATE - 0.040) / 0.015, 0, 1)
        x = x * db(-options["heel"] * late)
    x = x / np.abs(x).max()
    if "snap" in options:
        x = np.concatenate([np.zeros(int(0.002 * RATE)), x])
        count = int(0.0012 * RATE)
        x[:count] += options["snap"] * np.linspace(1, -1, count)
    return fit(fades(x, 0.0005, options.get("fade", seconds * 0.35)), level)


def even(x, amount=0.6):
    """느리게 오르내리는 크기를 줄인다. 배경음이 갑자기 커지거나 끊기지 않게."""
    level = np.sqrt(ndimage.uniform_filter1d(x * x, int(0.8 * RATE)) + 1e-12)
    level = np.maximum(level / np.median(level), 0.05)
    return x * level ** -amount


def chain(takes, seconds, overlap=2.5):
    """원본들을 겹쳐 이어 끝과 처음이 만나는 반복음으로 만든다."""
    count, over = int(seconds * RATE), int(overlap * RATE)
    ring, at, index = np.zeros(count), 0, 0
    while at < count:
        x = takes[index % len(takes)]
        ends = at + len(x) - over
        if count - ends < 2 * over:
            x = x[:count - at + over] if at + len(x) >= count + over else x
        x = fades(x, overlap, overlap)
        spots = (at + np.arange(len(x))) % count
        np.add.at(ring, spots, x)
        at += len(x) - over
        index += 1
    return ring


def bed(folder, names):
    takes = []
    for name in names:
        x = band(even(source(folder, name)[int(0.4 * RATE):-int(0.4 * RATE)]), 45)
        takes.append(x * db(-20 - loudness(x, middle=True)))
    sides = [chain(takes[k:] + takes[:k], BED_SECONDS) for k in (0, 2)]
    middle = 0.5 * (sides[0] + sides[1])
    x = np.stack([middle + 0.8 * (side - middle) for side in sides], axis=1)
    return fit(smooth_seam(x), BED_LEVEL, middle=True)


def loop(folder, row):
    name, seconds, level, skip, low, high = row
    x = source(folder, name)
    x = band(x[int(skip * RATE):len(x) - int(skip * RATE)], low, high)
    if skip:
        # 뒤로 갈수록 작아지는 소리는 편 다음에 쓴다.
        x = even(x[:int(np.flatnonzero(np.abs(x) > 0.2 * np.abs(x).max())[-1])], 1.0)
    return fit(smooth_seam(chain([x], seconds, 1.0)), level)


def phrases(folder, row):
    """악절들을 마디의 첫 박 바로 앞에서 같은 세기로 겹쳐 잇는다. 마지막 악절은 첫 악절로 이어진다."""
    name, starts, seconds, level = row
    x, over, long = source(folder, name, True), int(PHRASE_FADE * RATE), int(seconds * RATE)
    ring = np.zeros((long * len(starts), x.shape[1]))
    for index, start in enumerate(starts):
        begin = int(start * RATE) - over
        part = x[begin:begin + over + long].copy()
        ramp = np.linspace(0, np.pi / 2, over)[:, None]
        part[:over] *= np.sin(ramp)
        part[-over:] *= np.cos(ramp)
        ring[(index * long - over + np.arange(len(part))) % len(ring)] += part
    return fit(ring, level)


def music(folder, row):
    name, at, seconds, level, fade = row[:5]
    x = source(folder, name, True)
    x = x[int(at * RATE):int((at + seconds) * RATE)]
    if len(row) > 5:
        # 작은 스피커에서도 들리게 300 Hz 위를 키운다.
        x = x + (db(row[5]) - 1) * band(x, 300, 0, 1)
    return fit(fades(x, 0.004, fade) if fade else fades(x, 0.002, 0.002), level)


def tone(seconds, notes, decay, bite=0.0):
    """notes: (Hz, 크기). 짧은 신호음. bite는 앞머리의 딸깍."""
    t = np.arange(int(seconds * RATE)) / RATE
    x = sum(size * np.sin(2 * np.pi * freq * t) for freq, size in notes) * np.exp(-t / decay)
    click = band(np.random.default_rng(3).normal(size=len(t)), 2500, 9000) * np.exp(-t / 0.0015)
    return fades(x * np.minimum(1, t / 0.001) + bite * click, 0.0003, seconds * 0.4)


def heart():
    """심장 한 번: 쿵, 쿵. 휴대폰 스피커는 300 Hz 아래를 거의 못 내므로, 같은 박자의 '툭' 소리를 300~700 Hz에
    겹친다. 이어폰에서는 저음이 앞서고, 휴대폰에서는 이 소리만으로도 박자가 들린다."""
    x = np.zeros(int(0.42 * RATE))
    for at, size, pitch in ((0.0, 1.0, 72), (0.17, 0.7, 92)):
        t = np.arange(int(0.2 * RATE)) / RATE
        beat = np.sin(2 * np.pi * (pitch * t + 26 * 0.02 * (1 - np.exp(-t / 0.02))))
        beat = np.tanh(9 * beat * np.exp(-t / 0.045)) * np.minimum(1, t / 0.004)
        knock = np.sin(2 * np.pi * (4.9 * pitch * t + 3.0 * (1 - np.exp(-t / 0.012))))
        knock += 0.6 * np.sin(2 * np.pi * 6.7 * pitch * t)
        knock *= np.exp(-t / 0.028) * np.minimum(1, t / 0.003)
        x[int(at * RATE):int(at * RATE) + len(beat)] += size * (band(beat, 50, 900) + 1.5 * knock)
    return fades(band(x, 50, 1400), 0.002, 0.08)


def smooth_seam(x):
    """반복음을 돌려, 이웃한 표본이 가장 비슷하고 소리가 조용한 자리에서 끝과 처음이 만나게 한다."""
    m = x.mean(axis=1) if x.ndim > 1 else x
    step = np.abs(m - np.roll(m, 1)) + np.abs(np.roll(m, -1) - np.roll(m, 2)) * 0.5
    slow = np.sqrt(ndimage.uniform_filter1d(m * m, RATE // 50, mode="wrap"))
    return np.roll(x, -int(np.argmin(step + 0.02 * slow)), axis=0)


def ratchet():
    """해체하는 손: 공구가 한 번에 두 번씩 딸깍이고, 장치가 낮게 웅웅거린다. 1.2초를 돈다."""
    count = int(1.2 * RATE)
    t = np.arange(count) / RATE
    x = 0.10 * (np.sin(2 * np.pi * 120 * t) + 0.6 * np.sin(2 * np.pi * 360 * t))
    noise = band(np.random.default_rng(8).normal(size=count), 1400, 7000)
    for index, at in enumerate((0.05, 0.17, 0.45, 0.57, 0.85, 0.97)):
        late = t - at
        size = 1.0 if index % 2 == 0 else 0.6
        x += size * noise * np.where(late >= 0, np.exp(-np.maximum(late, 0) / 0.006), 0)
        x += size * np.where(late >= 0, np.sin(2 * np.pi * 640 * late) * np.exp(-np.maximum(late, 0) / 0.02), 0)
    return x


SYNTH = {
    # 폭탄: 설치할 때 누르는 단추, 시한 장치의 신호음(작은 스피커에서도 들리게 1~3 kHz), 해체하는 손.
    "plant_beep": (lambda: tone(0.10, [(1480, 1), (2960, 0.25)], 0.045, 0.3), -23),
    "bomb_beep": (lambda: tone(0.16, [(1047, 1), (2093, 0.6), (3140, 0.35)], 0.075, 0.2), -20),
    "defuse_loop": (ratchet, -23),
    # 붙는 폭약이 벽이나 몸에 달라붙는 소리.
    "sticky": (lambda: tone(0.20, [(210, 1), (420, 0.7), (1150, 0.3)], 0.030, 1.0), -21),
    "count_tick": (lambda: tone(0.14, [(880, 1), (1760, 0.35)], 0.030, 0.5), -21),
    "count_go": (lambda: tone(0.50, [(1320, 1), (1980, 0.5), (2640, 0.25)], 0.130, 0.6), -18),
    "heart": (heart, -20),
    "ui_hover": (lambda: tone(0.045, [(1900, 0.7)], 0.008, 0.6), -30),
    "ui_back": (lambda: tone(0.11, [(620, 1), (930, 0.4)], 0.022, 0.6), -26),
    "ui_denied": (lambda: tone(0.20, [(196, 1), (392, 0.5), (588, 0.4), (784, 0.2)], 0.055, 0.2), -22),
}


def relevel(folder):
    """표에서 0.5 dB 넘게 벗어난 파일만 다시 쓴다. 몇 번을 돌려도 결과가 같다."""
    for name, target in LEVELS.items():
        path = folder / "sfx" / (name + ".ogg")
        x = read(path).mean(axis=1)
        shorten = name in SHORTEN and len(x) > (SHORTEN[name][1] + 0.02) * RATE
        if shorten:
            begin, seconds, fade = SHORTEN[name]
            x = fades(x[int(begin * RATE):int((begin + seconds) * RATE)], 0.001, fade)
        have = loudness(x)
        peak = 20 * np.log10(np.abs(signal.resample_poly(x, 4, 1)).max())
        if shorten or abs(have - target) > 0.5 or peak > -1.0:
            save(fit(x, target), path)
            print("%-14s %.1f -> %.1f LUFS" % (name, have, target))


def main():
    if sys.argv[1] == "--level":
        relevel(Path(sys.argv[2]))
        return
    folder, target, only = Path(sys.argv[1]), Path(sys.argv[2]), set(sys.argv[3:])
    wanted = lambda name: not only or name in only or name.rsplit("_", 1)[0] in only
    for name, row in CUTS.items():
        if wanted(name):
            ambient = name.startswith("amb_")
            save(cut(folder, row), target / "sfx" / (name + ".ogg"), 2 if ambient else 3,
                 32000 if ambient else 44100)
    for index in range(4):
        if wanted("step_dull"):
            # 벽 뒤의 발소리: 웹에는 거리에 따른 저역 통과가 없어서 무딘 파일을 따로 둔다.
            x = read(target / "sfx" / ("step_%d.ogg" % (index + 1))).mean(axis=1)
            save(fit(band(x, 60, 520), -28.2), target / "sfx" / ("step_dull_%d.ogg" % (index + 1)), 2)
    for name, names in BEDS.items():
        if wanted(name):
            save(bed(folder, names), target / "sfx" / (name + ".ogg"), 0, 32000)
    for name, row in LOOPS.items():
        if wanted(name):
            save(loop(folder, row), target / "sfx" / (name + ".ogg"), 1, 32000)
    for name, row in MUSIC.items():
        if wanted(name):
            save(music(folder, row), target / "music" / (name + ".ogg"), 2, 44100)
    for name, row in PHRASES.items():
        if wanted(name):
            save(phrases(folder, row), target / "music" / (name + ".ogg"), 2, 44100)
    for name, (make, level) in SYNTH.items():
        if wanted(name):
            save(fit(make(), level), target / "sfx" / (name + ".ogg"), 3)


if __name__ == "__main__":
    main()
