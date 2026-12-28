#!/usr/bin/env python3
"""소리의 크기를 검사한다. 하나라도 범위를 벗어나면 1로 끝난다.

  python3 tools/audio/check_levels.py                       파일 검사(game/audio)
  python3 tools/audio/check_levels.py --captures <폴더>     게임이 낸 소리 검사(capture.gd로 녹음)
  python3 tools/audio/check_levels.py --table               파일마다 잰 값을 표로 출력

파일: 트루 피크, 음량(K 가중 400 ms 최대, LUFS), 소리가 솟는 데 걸리는 시간, 반복음의 이음매,
연발총의 박자(발과 발 사이가 얼마나 비는지), 총소리가 멀수록 작아지는지, 손 소리의 중요한 순간이 표에 적힌
자리에 있는지를 본다. 녹음: 듣는 자리의 음량과 봉우리를 상황마다 정한 범위와 비교하고, 재장전 소리가 손과 맞는지,
총끼리·앞뒤·안팎이 구별되는지, 휴대폰 스피커에서 무엇을 잃는지, 아나운서가 싸움보다 얼마나 큰지, 자리가 모자랄 때
폭발이 끝까지 들리는지를 본다. 필요한 것: numpy, scipy, soundfile.
"""
import json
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
    ("sfx/aim_", -32.0, -29.0, 80), ("sfx/equip", -27.0, -22.5, 260),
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


# 재장전 소리와 손의 어긋남(ms), 총과 총, 앞과 뒤, 실내와 실외가 적어도 이만큼(dB) 달라야 구별된다.
RELOAD_LATE = 50
GUNS = ("rifle", "smg", "lmg", "dmr", "pistol", "shotgun", "sniper")
GUNS_APART = 3.5
SIDES_APART = 3.0
ROOMS_APART = 3.0
# 휴대폰 스피커(300 Hz 아래가 없다)에서 잃어도 되는 크기(dB)와, 아나운서가 싸움보다 커야 하는 크기.
PHONE = {"explosion_8": 3.5, "airstrike_20": 4.0, "impact_dirt_3": 4.5, "player_heart": 7.0,
         "own_shotgun": 4.0, "own_auto_lmg": 3.5}
VOICE_LEAD = 6.0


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
    problems += check_gear()
    print("shots of others at %s m" % ", ".join(map(str, STEPS)))
    for gun, curve in shot_curves().items():
        print("%-8s %s LUFS" % (gun, " ".join("%6.1f" % level for level in curve)))
        for index in range(1, len(curve)):
            if curve[index] > curve[index - 1] - STEP_DOWN:
                problems.append("%s: at %d m not clearly quieter than at %d m" % (
                    gun, STEPS[index], STEPS[index - 1]))
    return problems


def check_gear():
    """sound_table.gd의 GEAR에 적힌, 파일 안에서 중요한 순간이 오는 때가 실제 파일과 맞는지."""
    table = (ROOT / "sound_table.gd").read_text()
    problems = []
    for name, at in re.findall(r'\["(rl_\w+)", ([\d.]+)\]', table):
        found = strike(read(ROOT / "sfx" / (name + ".ogg")), float(at), 0.06)[0]
        if abs(found - float(at)) > 0.03:
            problems.append("%s: the hit is at %.3f s, the table says %s" % (name, found, at))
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
    """녹음 하나. 브라우저의 녹음은 표본 빠르기를 rate.txt에 적어 둔다."""
    x = np.fromfile(path, dtype="<f4").reshape(-1, 2).astype(np.float64)
    note = path.with_name("rate.txt")
    rate = int(note.read_text()) if note.exists() else 44100
    return x if rate == RATE else signal.resample_poly(x, RATE // 300, rate // 300, axis=0)


def octaves(x):
    """반 옥타브 대역마다의 크기(전체에 대한 dB). 음색을 견주는 데 쓴다."""
    power = (np.abs(np.fft.rfft(x, axis=0)) ** 2).sum(axis=1)
    axis = np.fft.rfftfreq(len(x), 1 / RATE)
    edges = [40 * 2 ** (k / 2) for k in range(18)]
    level = np.array([power[(axis >= a) & (axis < b)].sum() + 1e-12 for a, b in zip(edges, edges[1:])])
    return np.maximum(10 * np.log10(level / level.sum()), -40)


def unlike(x, y):
    """두 소리의 음색 차이(반 옥타브마다의 차이의 제곱 평균, dB)."""
    return float(np.sqrt(((octaves(x) - octaves(y)) ** 2).mean()))


def envelope(x, ms):
    step = RATE * ms // 1000
    power = (x ** 2).mean(axis=1)
    return 10 * np.log10(power[:len(power) // step * step].reshape(-1, step).mean(axis=1) + 1e-12)


def on_phone(x):
    """휴대폰 스피커로 듣는 소리의 어림: 300 Hz 아래가 없다."""
    return signal.sosfilt(signal.butter(4, 300, "highpass", fs=RATE, output="sos"), x, axis=0)


def speech(x, low=300, high=4000):
    """말소리가 있는 대역의 크기(dB). 조용한 곳(가장 큰 50 ms보다 20 dB 넘게 작은)은 뺀다."""
    band = signal.sosfilt(signal.butter(4, [low, high], "bandpass", fs=RATE, output="sos"), x, axis=0)
    level = envelope(band, 50)
    level = level[level > level.max() - 20]
    return float(10 * np.log10((10 ** (level / 10)).mean()))


def ringing(x):
    """쏜 뒤 60~400 ms의 울림이 첫소리보다 얼마나 큰지(dB, 20 ms마다)."""
    level = envelope(x, 20)
    start = int(np.argmax(level > level.max() - 12))
    level = level[start:start + 20] - level[start:start + 3].max()
    return np.maximum(level[3:], -50)


def strike(x, around, reach=0.13):
    """around(초) 가까이에서 가장 크게 부딪히는 때(초). 봉우리에서 거꾸로 올라오기 시작한 곳."""
    level = envelope(x, 4)
    low, high = max(int((around - reach) * 250), 0), int((around + reach) * 250)
    top = low + int(np.argmax(level[low:high]))
    begin = top
    while begin > low and level[begin - 1] > level[top] - 16:
        begin -= 1
    return begin / 250, float(level[top])


def check_reloads(sounds, facts, problems):
    """재장전 소리가 손이 움직이는 때(facts, 녹음의 시계로 잰 초)와 50 ms 안에서 맞는지."""
    for name in sorted(facts):
        if not name.startswith("reload_") or name not in sounds:
            continue
        times = dict(facts[name])
        frame, chunk = times.pop("frame", 0) * 1000, times.pop("chunk", 0) * 1000
        # 데스크톱의 화면 없는 녹음은 소리를 93 ms씩 섞어서, 소리가 0~93 ms 일찍 시작한다. 그 가운데를 0으로 본다.
        late = [(key, (strike(sounds[name], at)[0] - at) * 1000 + chunk / 2) for key, at in sorted(times.items())]
        print("%-24s %s  (longest frame %.0f ms)" % (
            name, "  ".join("%s %+.0f ms" % row for row in late), frame))
        # 바쁜 기계에서 화면이 멈칫하면 그 프레임의 절반까지는 어쩔 수 없이 어긋난다.
        most = RELOAD_LATE + max(frame - 34, 0) / 2
        problems += ["%s: the %s sound is %+.0f ms off" % (name, key, off)
                     for key, off in late if abs(off) > most]


def check_contrast(sounds, problems):
    """서로 구별되어야 하는 소리들."""
    guns = [name[4:] for name in sounds if name.startswith("own_") and name[4:] in GUNS]
    closest = min(((unlike(sounds["own_" + a][:RATE // 2], sounds["own_" + b][:RATE // 2]), a, b)
                   for i, a in enumerate(guns) for b in guns[i + 1:]), default=None)
    if closest:
        print("the two most alike guns: %s and %s, %.1f dB apart" % (closest[1], closest[2], closest[0]))
        if closest[0] < GUNS_APART:
            problems.append("%s and %s sound alike (%.1f dB)" % (closest[1], closest[2], closest[0]))
    for kind in ("rifle_%s_10", "smg_%s_10", "dmr_%s_10", "step_%s_5"):
        if kind % "front" in sounds and kind % "back" in sounds:
            apart = unlike(sounds[kind % "front"], sounds[kind % "back"])
            print("%-24s front and back %.1f dB apart" % (kind % "*", apart))
            if apart < SIDES_APART:
                problems.append("%s: front and back sound alike (%.1f dB)" % (kind % "*", apart))
    for gun in guns:
        if "indoor_" + gun in sounds and "outdoor_" + gun in sounds:
            inside, outside = ringing(sounds["indoor_" + gun]), ringing(sounds["outdoor_" + gun])
            apart = float(np.sqrt(((inside - outside) ** 2).mean()))
            print("%-24s indoors and outdoors %.1f dB apart, first 200 ms %+.1f dB" % (
                gun, apart, (inside - outside)[:7].mean()))
            if apart < ROOMS_APART:
                problems.append("%s rings alike indoors and outdoors (%.1f dB)" % (gun, apart))


def check_mix(sounds, facts, problems):
    """휴대폰 스피커, 아나운서, 자리가 모자란 싸움."""
    for name, most in PHONE.items():
        if name in sounds:
            loss = loudness(sounds[name]) - loudness(on_phone(sounds[name]))
            print("%-24s loses %.1f dB on a phone" % (name, loss))
            if loss > most:
                problems.append("%s loses %.1f dB on a phone speaker, at most %.1f" % (name, loss, most))
    if "explosion_8" in sounds and "own_auto_rifle" in sounds:
        lead = loudness(on_phone(sounds["explosion_8"])) - loudness(on_phone(sounds["own_auto_rifle"]))
        print("on a phone an explosion at 8 m is %+.1f dB against my own burst" % lead)
        if lead < 0:
            problems.append("on a phone my own rifle hides an explosion at 8 m")
    under = [speech(sounds[name]) for name in sounds if name.startswith("under_voice_")]
    if under and "voice_airstrike_enemy" in sounds:
        lead = speech(sounds["voice_airstrike_enemy"]) - max(under)
        print("the announcer is %.1f dB above the fight (300 to 4000 Hz)" % lead)
        if lead < VOICE_LEAD:
            problems.append("the announcer is only %.1f dB above the fight" % lead)
    for name in ("crowd_32", "crowd_20"):
        if name in facts:
            row = facts[name]
            print("%s: the explosion rang %.2f of %.2f s, stolen by rank %s" % (
                name, row["blast"], row["length"], row["stolen"]))
            if row["blast"] < row["length"] * 0.95:
                problems.append("%s: the explosion was cut after %.2f s" % (name, row["blast"]))
            if any(int(rank) >= 4 for rank in row["stolen"]):
                problems.append("%s: footsteps or explosions were cut" % name)


def check_captures(folder):
    problems, levels, sounds = [], {}, {}
    facts = {path.stem: json.loads(path.read_text()) for path in folder.glob("*.json")}
    for path in sorted(folder.glob("*.f32")):
        x = heard(path)
        if len(x) == 0:
            problems.append("%s: nothing was captured" % path.stem)
            continue
        sounds[path.stem] = x
        levels[path.stem] = level = loudness(x)
        peak = float(decibels(np.abs(x).max()))
        sides = decibels(np.sqrt((x ** 2).mean(axis=0)))
        low, high = HEARD.get(path.stem, (-90, 0))
        mark = "" if low <= level <= high and peak <= PEAK_LIMIT else "  <--"
        print("%-24s %6.1f LUFS  peak %6.1f dBFS  R-L %5.1f dB%s" % (
            path.stem, level, peak, sides[1] - sides[0], mark))
        if not low <= level <= high:
            problems.append("%s: %.1f LUFS, wanted %.1f to %.1f" % (path.stem, level, low, high))
        if peak > PEAK_LIMIT:
            problems.append("%s: peak %.1f dBFS" % (path.stem, peak))
    problems += ["%s was not captured" % name for name in HEARD if name not in levels]
    for row in ORDER:
        row = [name for name in row if name in levels]
        for near, far in zip(row, row[1:]):
            if levels[far] >= levels[near]:
                problems.append("%s is not quieter than %s" % (far, near))
    check_reloads(sounds, facts, problems)
    check_contrast(sounds, problems)
    check_mix(sounds, facts, problems)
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
