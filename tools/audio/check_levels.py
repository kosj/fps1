#!/usr/bin/env python3
"""소리의 크기를 검사한다. 하나라도 범위를 벗어나면 1로 끝난다.

  python3 tools/audio/check_levels.py                       파일 검사(game/audio)
  python3 tools/audio/check_levels.py --captures <폴더>     게임이 낸 소리 검사(capture.gd로 녹음)
  python3 tools/audio/check_levels.py --table               파일마다 잰 값을 표로 출력

파일: 트루 피크, 음량(K 가중 400 ms 최대, LUFS), 소리가 솟는 데 걸리는 시간, 반복음의 이음매,
연발총의 박자(발과 발 사이가 얼마나 비는지), 총소리가 멀수록 작아지는지를 본다. 녹음: 듣는 자리의 음량과 봉우리를 상황마다 정한
범위와 비교한다. 필요한 것: numpy, scipy, soundfile.
"""
import re
import sys
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).parent))
from make_world import RATE, loudness, read  # noqa: E402

ROOT = Path(__file__).resolve().parents[2] / "game" / "audio"
PEAK_LIMIT = -1.0
# 파일 이름의 앞머리 → (가장 작은, 가장 큰 음량, 가장 늦은 시작 ms). 먼저 맞는 줄을 쓴다.
FILES = [
    ("voice/", -18.0, -16.0, 200), ("sfx/shot_quiet", -25.0, -22.5, 4), ("sfx/shot_", -23.5, -18.0, 4),
    ("sfx/back_shot_", -25.0, -19.5, 4), ("sfx/back_step", -25.5, -23.5, 15),
    ("sfx/far_", -21.0, -16.5, 20), ("sfx/tail_", -16.0, -12.0, 40), ("sfx/room_", -24.0, -16.5, 20),
    ("sfx/rl_", -27.0, -18.5, 260), ("sfx/pouch", -30.0, -28.0, 200), ("sfx/grip", -30.0, -28.0, 60),
    ("sfx/aim_", -32.0, -29.0, 60), ("sfx/equip", -27.0, -22.5, 260),
    ("sfx/step_dull", -30.0, -28.0, 30), ("sfx/step_", -25.0, -23.0, 15),
    ("sfx/impact_", -21.5, -18.0, 15), ("sfx/near_miss", -20.0, -18.0, 80),
    ("sfx/fall_", -20.0, -18.0, 30), ("sfx/amb_", -21.5, -18.5, 9999),
    ("sfx/ambience_", -20.5, -15.0, 9999), ("sfx/explosion", -19.0, -17.0, 5),
    ("sfx/flashbang", -23.0, -20.0, 5), ("sfx/jet_flyby", -17.0, -15.0, 9999),
    ("sfx/level_up", -20.0, -18.0, 400), ("sfx/slide", -21.0, -19.0, 9999),
    ("sfx/vault", -22.0, -20.0, 200), ("sfx/ui_", -31.0, -21.0, 15), ("music/", -17.0, -10.5, 9999), ("sfx/", -26.5, -16.0, 110),
]
# 이음매가 들리면 안 되는 반복음.
LOOPS = ["sfx/ambience_harbor", "sfx/ambience_refinery", "sfx/ambience_wind", "sfx/ambience_yard",
         "sfx/ambience_desert", "sfx/amb_pump", "music/tension", "music/menu_loop"]
# 연발총 → 발사 간격(초). 겹쳐 틀었을 때 발마다 이만큼(dB)은 꺼졌다 살아나야 또렷하다.
AUTOMATIC = {"shot_rifle": 0.085, "shot_smg": 0.065, "shot_lmg": 0.100}
PULSE_DEPTH = 10.0
# 녹음 이름 → 듣는 자리에서의 (가장 작은, 가장 큰 음량 LUFS). 봉우리는 모두 PEAK_LIMIT 아래.
# 게임 세계의 소리는 Field 버스의 여유분(-3 dB)을 지난 뒤의 값이다.
HEARD = {
    "own_rifle": (-29, -24), "own_auto_rifle": (-23, -19), "own_auto_smg": (-23, -19),
    "own_auto_lmg": (-23, -18), "own_dmr": (-27, -21), "own_pistol": (-30, -24),
    "own_shotgun": (-26, -20), "own_sniper": (-24, -18), "own_quiet": (-39, -33),
    "enemy_auto_rifle_10": (-32, -26), "enemy_rifle_5": (-37, -29), "enemy_rifle_10": (-39, -31),
    "enemy_rifle_20": (-43, -34), "enemy_rifle_39": (-45, -36), "enemy_rifle_41": (-45, -36),
    "enemy_rifle_60": (-48, -39), "enemy_quiet_10": (-49, -39),
    "step_5": (-39, -32), "step_10": (-45, -38), "step_15": (-52, -43), "step_ally_5": (-47, -39),
    "own_step": (-49, -41), "impact_concrete_3": (-33, -26), "impact_metal_3": (-33, -26),
    "impact_shotgun_3": (-32, -24), "explosion_8": (-26, -18), "flashbang_8": (-30, -21),
    "near_miss_1": (-34, -26), "enemy_reload_4": (-43, -33), "enemy_death_5": (-35, -27),
    "player_hit": (-29, -22), "player_headshot": (-29, -21), "player_kill": (-28, -20),
    "player_hurt": (-27, -20), "ui_click": (-35, -28), "voice_uav_enemy": (-24, -18),
    "voice_ten_seconds": (-24, -18), "medal": (-32, -24), "level_up": (-26, -18),
    "music_victory": (-24, -15), "ambience_harbor": (-52, -41), "ambience_refinery": (-52, -43),
    "ambience_wind": (-52, -42), "ambience_yard": (-52, -43), "ambience_desert": (-52, -41),
    **{"fight_%d" % turn: (-18, -8) for turn in range(1, 7)},
    # 마지막 둘은 아나운서가 말하는 동안이다. 그동안 게임 소리를 5 dB 낮춘다(announcer.gd의 DUCK_DB).
    "fight_7": (-23, -8), "fight_8": (-23, -8),
}
# 총소리가 이 거리(m)를 지날 때마다 적어도 이만큼(dB)은 작아져야 한다.
STEPS = (5, 10, 14, 18, 24, 30, 38, 50, 60, 90)
STEP_DOWN = 0.4
# 거리를 귀로 알 수 있으려면 이 차례로 작아져야 한다.
ORDER = [["enemy_rifle_%d" % away for away in (5, 10, 20, 30, 41, 60, 90)],
         ["own_auto_rifle", "enemy_auto_rifle_10"],
         ["step_5", "step_10", "step_15"], ["enemy_quiet_5", "enemy_quiet_10", "enemy_quiet_20"],
         ["step_5", "step_walk_5"], ["step_5", "step_ally_5"]]


def decibels(value):
    return 20 * np.log10(np.maximum(value, 1e-9))


def true_peak(x):
    return float(decibels(np.abs(signal.resample_poly(x, 4, 1, axis=0)).max()))


def onset(x):
    """처음부터 가장 큰 5 ms의 절반(-6 dB)에 이르기까지의 시간(ms)."""
    m = x.mean(axis=1) if x.ndim > 1 else x
    step = RATE // 1000
    level = np.sqrt((m[:len(m) // step * step].reshape(-1, step) ** 2).mean(axis=1))
    level = np.convolve(level, np.ones(5) / 5, "same")
    return int(np.argmax(level > 0.5 * level.max()))


def pulse_depth(shots, gap):
    """겹쳐 쏠 때 10 ms 음량의 봉우리와 골의 차이(dB, 가운데 값)."""
    width = int(gap * RATE)
    total = np.zeros(width * 16 + max(map(len, shots)))
    for index in range(16):
        shot = shots[index % len(shots)]
        total[index * width:index * width + len(shot)] += shot
    step = RATE // 100
    level = decibels(np.sqrt((total[:len(total) // step * step].reshape(-1, step) ** 2).mean(axis=1)))
    per = gap * 100
    spans = [level[int(i * per):int((i + 1) * per)] for i in range(4, 14)]
    return float(np.median([span.max() - span.min() for span in spans]))


def seam(x):
    """반복음의 끝과 처음 사이가 튀는 정도: 이음매의 표본 차이를 평소 차이의 최댓값과 견준다."""
    m = x.mean(axis=1) if x.ndim > 1 else x
    usual = np.percentile(np.abs(np.diff(m)), 99.9)
    return float(abs(m[0] - m[-1]) / usual)


def check_files(table):
    problems = []
    for path in sorted(ROOT.rglob("*.ogg")):
        name = path.relative_to(ROOT).as_posix()[:-4]
        x = read(path)
        level, peak, start = loudness(x), true_peak(x), onset(x)
        low, high, late = next(row[1:] for row in FILES if name.startswith(row[0]))
        if table:
            print("%-32s %6.2f s %d ch %6.1f LUFS %6.1f dBTP %4d ms %7d B" % (
                name, len(x) / RATE, x.shape[1], level, peak, start, path.stat().st_size))
        if not low <= level <= high:
            problems.append("%s: %.1f LUFS, wanted %.1f to %.1f" % (name, level, low, high))
        if peak > PEAK_LIMIT:
            problems.append("%s: peak %.1f dBTP, limit %.1f" % (name, peak, PEAK_LIMIT))
        if start > late:
            problems.append("%s: starts after %d ms, limit %d" % (name, start, late))
        if name in LOOPS and seam(x) > 1.5:
            problems.append("%s: the loop seam jumps %.1f times the usual step" % (name, seam(x)))
    for gun, gap in AUTOMATIC.items():
        shots = [read(p).mean(axis=1) for p in sorted((ROOT / "sfx").glob(gun + "*.ogg"))]
        depth = pulse_depth(shots, gap)
        print("%s: %d variants, pulse depth %.1f dB" % (gun, len(shots), depth))
        if depth < PULSE_DEPTH:
            problems.append("%s: pulse depth %.1f dB, wanted %.1f" % (gun, depth, PULSE_DEPTH))
    print("shots of others at %s m" % ", ".join(map(str, STEPS)))
    for gun, curve in shot_curves().items():
        print("%-8s %s LUFS" % (gun, " ".join("%6.1f" % level for level in curve)))
        for index in range(1, len(curve)):
            if curve[index] > curve[index - 1] - STEP_DOWN:
                problems.append("%s: at %d m not clearly quieter than at %d m" % (
                    gun, STEPS[index], STEPS[index - 1]))
    return problems


def shot_curves():
    """sound_table.gd의 값으로 셈한, 다른 사람의 총소리가 거리마다 들리는 크기(LUFS)."""
    table = (ROOT / "sound_table.gd").read_text()

    def number(name, text):
        return float(re.search(r'"%s": (-?[\d.]+)' % name, text)[1])

    def shape(name):
        text = re.search(r"const %s := \{(.*?)\}" % name, table)[1]
        return {key: number(key, text) for key in ("unit", "cap", "ease")}

    def files(name):
        paths = [p for p in (ROOT / "sfx").glob(name + "*.ogg") if re.fullmatch(name + r"(_\d)?", p.stem)]
        return float(np.mean([loudness(read(p)) for p in paths]))

    def gain(db, form, away):
        ease = form["ease"] * max(np.log2(away / form["unit"]), 0.0)
        return min(db + 20 * np.log10(form["unit"] / away), form["cap"]) + ease

    near_shape, far_shape = shape("SHOT_RANGE"), shape("FAR_RANGE")
    fade = [float(v) for v in re.search(r"CROSSFADE := Vector2\(([\d.]+), ([\d.]+)\)", table).groups()]
    curves = {}
    for gun, text in re.findall(r'^\t"(\w+)": (\{"near".*?\})', table, re.S | re.M):
        far = re.search(r'"far": "(\w*)"', text)[1]
        if not far:
            continue
        near_file, far_file = files("shot_" + gun), files(far)
        curves[gun] = []
        for away in STEPS:
            mix = min(max((away - fade[0]) / (fade[1] - fade[0]), 0.0), 1.0) * np.pi / 2
            near = near_file + gain(number("db", text), near_shape, away)
            distant = far_file + gain(number("far_db", text), far_shape, away)
            power = 10 ** (near / 10) * np.cos(mix) ** 2 + 10 ** (distant / 10) * np.sin(mix) ** 2
            curves[gun].append(float(10 * np.log10(power)))
    return curves


def heard(path):
    x = np.fromfile(path, dtype="<f4").reshape(-1, 2).astype(np.float64)
    return signal.resample_poly(x, 160, 147, axis=0)


def check_captures(folder):
    problems, levels = [], {}
    for path in sorted(folder.glob("*.f32")):
        x = heard(path)
        if len(x) == 0:
            problems.append("%s: nothing was captured" % path.stem)
            continue
        levels[path.stem] = level = loudness(x)
        peak = float(decibels(np.abs(x).max()))
        sides = decibels(np.sqrt((x ** 2).mean(axis=0)))
        low, high = HEARD.get(path.stem, (-90, 0))
        mark = "" if low <= level <= high and peak <= PEAK_LIMIT else "  <--"
        print("%-24s %6.1f LUFS  peak %6.1f dBFS  R-L %5.1f dB%s" % (
            path.stem, level, peak, sides[1] - sides[0], mark))
        if not low <= level <= high:
            problems.append("%s: %.1f LUFS, wanted %d to %d" % (path.stem, level, low, high))
        if peak > PEAK_LIMIT:
            problems.append("%s: peak %.1f dBFS" % (path.stem, peak))
    problems += ["%s was not captured" % name for name in HEARD if name not in levels]
    for row in ORDER:
        row = [name for name in row if name in levels]
        for near, far in zip(row, row[1:]):
            if levels[far] >= levels[near]:
                problems.append("%s is not quieter than %s" % (far, near))
    return problems


def main():
    if "--captures" in sys.argv:
        problems = check_captures(Path(sys.argv[sys.argv.index("--captures") + 1]))
    else:
        problems = check_files("--table" in sys.argv)
    for line in problems:
        print("FAIL " + line)
    print("%d problems" % len(problems))
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
