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
from make_world import RATE, loudness, read, weigh  # noqa: E402

ROOT = Path(__file__).resolve().parents[2] / "game" / "audio"
PEAK_LIMIT = -1.0
# 파일 이름의 앞머리 → (가장 작은, 가장 큰 음량, 가장 늦은 시작 ms). 먼저 맞는 줄을 쓴다.
# 말은 센 음절이 뒤에 오기도 하므로(Revenge, Defend) 가장 큰 소리가 아니라 말이 들리기 시작하는 때를 잰다.
FILES = [
    ("voice/people/", -20.5, -18.5, 130), ("voice/", -18.0, -16.0, 130), ("sfx/shot_quiet", -25.0, -22.5, 4), ("sfx/shot_", -23.5, -18.0, 4),
    ("sfx/back_shot_", -25.0, -19.5, 4), ("sfx/back_step", -25.5, -22.5, 15),
    ("sfx/far_explosion", -19.0, -17.0, 5), ("sfx/far_", -21.0, -16.5, 20), ("sfx/tail_", -16.0, -12.0, 40), ("sfx/room_", -24.0, -16.5, 20),
    ("sfx/rl_", -27.0, -18.5, 260), ("sfx/pouch", -30.0, -28.0, 200), ("sfx/grip", -30.0, -28.0, 60),
    ("sfx/casing_soft", -31.0, -29.0, 15), ("sfx/casing_", -27.0, -25.0, 15), ("sfx/aim_", -32.0, -29.0, 80), ("sfx/equip", -27.0, -22.5, 260),
    ("sfx/step_dull", -29.5, -27.5, 30), ("sfx/step_", -25.0, -22.0, 15),
    ("sfx/impact_", -21.5, -18.0, 15), ("sfx/near_miss", -20.0, -18.0, 80),
    ("sfx/fall_", -20.0, -18.0, 30), ("sfx/amb_", -21.5, -18.5, 9999),
    ("sfx/ambience_", -20.5, -15.0, 9999), ("sfx/explosion", -19.0, -17.0, 5),
    ("sfx/flashbang", -23.0, -20.0, 5), ("sfx/jet_flyby", -17.0, -15.0, 9999),
    ("sfx/level_up", -20.0, -18.0, 400), ("sfx/slide", -21.0, -19.0, 9999),
    ("sfx/vault", -22.0, -20.0, 200), ("sfx/ui_", -31.0, -21.0, 15), ("music/", -17.0, -10.5, 9999), ("sfx/", -26.5, -16.0, 110),
]
# 이음매가 들리면 안 되는 반복음.
LOOPS = ["sfx/ambience_harbor", "sfx/ambience_refinery", "sfx/ambience_wind", "sfx/ambience_yard",
         "sfx/ambience_desert", "sfx/amb_pump", "music/tension", "music/menu_loop", "sfx/smoke_hiss", "sfx/defuse_loop"]
# 차오르기만 해야 하는 반복 음악: 어느 2초도 가운데 값보다 이만큼(dB) 넘게 작지 않다.
STEADY = ["music/tension"]
SAG = 3.0
# 연발총 → 발사 간격(초). 겹쳐 틀었을 때 발마다 이만큼(dB)은 꺼졌다 살아나야 또렷하다.
AUTOMATIC = {"shot_rifle": 0.085, "shot_smg": 0.065, "shot_lmg": 0.100}
PULSE_DEPTH = 10.0
# 녹음 이름 → 듣는 자리에서의 음량(LUFS). 봉우리는 모두 PEAK_LIMIT 아래. 데스크톱에서 네 번 녹음한 값의 가운데다
# (말소리, 발소리, 산탄총과 맨 뒤의 두 묶음은 한 번).
# 게임 세계의 소리는 Field 버스의 여유분(-3 dB)을 지난 뒤의 값이다. 일부러 바꿨으면 여기도 바꾼다.
HEARD = {
    # 내 총
    "indoor_dmr": -23.4, "indoor_lmg": -25.0, "indoor_pistol": -24.9, "indoor_rifle": -27.5,
    "indoor_shotgun": -21.1, "indoor_smg": -28.1, "indoor_sniper": -21.4, "outdoor_dmr": -23.5,
    "outdoor_lmg": -25.9, "outdoor_pistol": -25.3, "outdoor_rifle": -28.1, "outdoor_shotgun": -23.2,
    "outdoor_smg": -29.6, "outdoor_sniper": -21.1, "own_auto_lmg": -20.0, "own_auto_rifle": -21.1,
    "own_auto_smg": -21.1, "own_dmr": -25.2, "own_last_rounds": -24.8, "own_lmg": -26.8, "own_pistol": -26.0,
    "own_revolver": -25.2, "enemy_revolver_10": -34.2, "enemy_revolver_60": -47.3,
    "reload_revolver_empty": -34.8, "reload_revolver_partial": -34.7,
    "own_quiet_dmr": -32.8, "own_quiet_lmg": -33.5, "own_quiet_rifle": -35.5, "own_quiet_shotgun": -31.6,
    "own_quiet_smg": -36.2, "own_quiet_sniper": -29.6, "own_rifle": -28.9, "own_shotgun": -23.8, "own_smg": -29.9, "own_sniper": -21.2,
    # 남의 총
    "ally_rifle_10": -39.3, "dmr_back_10": -36.7, "dmr_front_10": -32.9, "enemy_auto_rifle_10": -27.9,
    "enemy_dmr_10": -34.0, "enemy_dmr_60": -46.8, "enemy_lmg_10": -33.9, "enemy_lmg_60": -46.2,
    "enemy_pistol_10": -35.5, "enemy_pistol_60": -48.8, "enemy_quiet_rifle_10": -43.5,
    "enemy_quiet_rifle_20": -54.7, "enemy_quiet_rifle_5": -35.4, "enemy_quiet_smg_10": -44.1,
    "enemy_quiet_sniper_10": -40.1, "enemy_rifle_10": -35.4, "enemy_rifle_20": -40.4, "enemy_rifle_30": -42.3,
    "enemy_rifle_39": -44.1, "enemy_rifle_41": -44.6, "enemy_rifle_5": -30.9, "enemy_rifle_60": -47.8,
    "enemy_rifle_90": -51.7, "enemy_rifle_corner_10": -38.5, "enemy_rifle_right_10": -36.0,
    "enemy_rifle_wall_10": -42.5, "enemy_shotgun_10": -33.6, "enemy_shotgun_60": -46.2, "enemy_smg_10": -36.6,
    "enemy_smg_60": -49.0, "enemy_sniper_10": -31.6, "enemy_sniper_60": -44.3, "rifle_back_10": -39.0,
    "rifle_front_10": -35.1, "rifle_roofed_10": -34.2, "smg_back_10": -40.3, "smg_front_10": -36.2,
    # 몸과 손
    "enemy_death_5": -30.6, "enemy_land_5": -34.1, "enemy_reload_dmr_4": -35.8, "enemy_reload_lmg_4": -34.3,
    "enemy_reload_pistol_4": -37.1, "enemy_reload_rifle_4": -35.8, "enemy_reload_shotgun_4": -35.1,
    "enemy_reload_smg_4": -37.3, "enemy_reload_sniper_4": -36.9, "enemy_slide_5": -32.4,
    "enemy_swing_3": -33.6, "equip_dmr": -36.3, "equip_knife": -37.4, "equip_lmg": -34.2,
    "equip_pistol": -37.5, "equip_rifle": -36.2, "equip_shotgun": -34.1, "equip_smg": -37.4,
    "equip_sniper": -34.2, "own_step": -41.4, "own_casing_hard": -40.9, "own_casing_soft": -45.2, "own_casing_wood": -41.3, "reload_dmr_empty": -30.6, "reload_dmr_partial": -33.2,
    "reload_lmg_empty": -29.4, "reload_lmg_partial": -30.2, "reload_pistol_empty": -31.6,
    "reload_pistol_partial": -34.5, "reload_rifle_empty": -30.2, "reload_rifle_partial": -33.2,
    "reload_shotgun_empty": -29.1, "reload_shotgun_partial": -29.5, "reload_smg_empty": -30.4,
    "reload_smg_partial": -34.1, "reload_sniper_empty": -32.2, "reload_sniper_partial": -34.3,
    "step_10": -41.6, "step_15": -47.5, "step_5": -34.8, "step_ally_5": -41.5, "step_back_5": -37.2,
    "step_front_5": -34.1, "step_walk_5": -41.4, "step_wall_10": -47.0,
    # 사람의 목소리
    "call_down_8": -33.8, "call_grenade_8": -34.0, "call_reload_25": -54.6, "call_reload_8": -33.9,
    "cry_death_15": -46.3, "cry_death_5": -32.3, "cry_hurt_15": -47.3, "cry_hurt_5": -33.3, "own_cry_hurt_0": -37.7,
    # 맵
    "airstrike_20": -23.6, "bounce_5": -35.9, "crowd_20": -17.2, "crowd_32": -15.7, "crowd_blast": -18.6,
    "explosion_8": -18.2, "explosion_roofed_8": -16.9, "flashbang_8": -26.0, "impact_10": -39.1,
    "impact_concrete_3": -31.2, "impact_dirt_3": -32.4, "impact_metal_3": -31.8, "impact_shotgun_3": -28.3,
    "impact_snow_3": -34.2, "impact_wood_3": -32.7, "near_miss_1": -29.5,
    # 화면과 음성
    "level_up": -22.1, "medal": -28.1, "music_round_draw": -15.9, "music_round_lost": -16.5,
    "music_round_won": -16.4, "music_victory": -16.8, "player_aim_in": -40.1, "player_death": -22.1,
    "player_dry": -35.3, "player_headshot": -24.2, "player_heart": -30.0, "player_hit": -25.3,
    "player_hurt": -23.2, "player_kill": -22.8, "player_land": -33.2, "player_low_ammo": -34.9,
    "ui_back": -31.9, "ui_click": -32.4, "ui_denied": -31.1, "ui_hover": -40.3, "under_voice_1": -22.4,
    "under_voice_2": -22.1, "voice_airstrike_enemy": -17.2, "voice_grenade": -17.2,
    "voice_ten_seconds": -17.1, "voice_uav_enemy": -17.1, "voice_zone_all": -17.1,
    # 적이 하는 일, 먼 폭발, 폭탄과 연막탄
    "enemy_cycle_shotgun_5": -36.3, "enemy_cycle_sniper_5": -36.1, "enemy_equip_pistol_5": -40.9,
    "enemy_equip_rifle_5": -39.7, "enemy_flesh_5": -36.3, "enemy_flesh_12": -47.6, "enemy_jump_5": -41.1,
    "enemy_jump_12": -54.0, "enemy_pin_5": -36.5, "enemy_pin_12": -48.6, "enemy_throw_5": -36.6,
    "enemy_throw_12": -49.6, "enemy_vault_5": -34.8, "enemy_vault_12": -46.4, "explosion_40": -26.7,
    "explosion_60": -31.0, "explosion_wall_12": -25.6, "smoke_pop_10": -32.3, "plant_beep_5": -34.3,
    "bomb_beep_10": -28.8, "sticky_5": -31.5,
    # 싸움과 아나운서, 작은 스피커 모드
    "medal_super": -29.7, "over_voice_1": -15.4, "over_own": -18.8, "under_own": -24.1,
    "small_step_10": -34.9, "small_own_auto_rifle": -21.1, "small_explosion_8": -19.2, "small_heart": -23.0,
    "small_fight_1": -15.1, "small_fight_2": -15.2,
    # 시작 화면의 음악
    "menu_music": -21.0,
    # 배경음
    "ambience_desert": -47.8, "ambience_harbor": -45.3, "ambience_refinery": -48.8, "ambience_wind": -47.5,
    "ambience_yard": -45.7,
    # 싸움
    "fight_1": -15.2, "fight_2": -15.0, "fight_3": -15.2, "fight_4": -15.2, "fight_5": -15.2,
    "fight_6": -15.2, "fight_7": -13.8, "fight_8": -13.8,
}
# 녹음 전체의 평균 음량(BS.1770, LUFS)의 (가장 작은, 가장 큰) 값. 순간의 크기가 아니라 계속 듣는 크기다.
# 작은 스피커 모드의 싸움은 휴대 기기에 권하는 -18(소니 ASWG-R001), 시작 화면의 음악은 경기와 이어지는 -23.
WHOLE = {"fight_": (-19.0, -17.0), "small_fight_": (-19.0, -16.8), "menu_music": (-24.5, -21.5)}
# HEARD에서 벗어나도 되는 크기(dB). 되풀이해 녹음하면 1 dB 안에서 같다. 한 발만 쏘는 총소리는 변형과 세기를
# 흔들어서, 싸움은 겹치는 때가 달라서 조금 더 흔들린다. 브라우저는 넘침을 누르는 압축기를 지나고, 바쁜 기계에서는
# 연사의 박자가 밀린다.
DRIFT = 1.0
DRIFT_SHOT = 1.8
DRIFT_WEB = 1.5
SHAKY = ("own_", "small_", "indoor_", "outdoor_", "enemy_", "ally_", "rifle_", "smg_", "dmr_", "fight_", "crowd_", "under_",
         "impact_shotgun", "reload_pistol", "reload_revolver", "reload_shotgun")
# 한 표면의 발소리는 모두 같은 바닥에서 나야 한다: 저희끼리의 차이(mel마다, 시간마다의 dB)가 다른 어느 표면과의
# 차이보다 작고, 세기를 정하는 대역의 크기가 저희 가운데 값에서 이만큼(dB)을 넘지 않는다.
SURFACES = ("step", "step_metal", "step_dirt", "step_snow", "step_wood")
STEP_BAND = 6.0
# 총소리가 이 거리(m)를 지날 때마다 적어도 이만큼(dB)은 작아져야 한다.
STEPS = (5, 10, 14, 18, 24, 30, 38, 50, 60, 90)
STEP_DOWN = 0.4
# 거리를 귀로 알 수 있으려면 이 차례로 작아져야 한다.
ORDER = [["enemy_rifle_%d" % away for away in (5, 10, 20, 30, 41, 60, 90)],
         ["own_auto_rifle", "enemy_auto_rifle_10"],
         ["step_5", "step_10", "step_15"], ["enemy_quiet_rifle_5", "enemy_quiet_rifle_10", "enemy_quiet_rifle_20"],
         ["own_rifle", "own_quiet_rifle"], ["own_sniper", "own_quiet_sniper"], ["own_smg", "own_quiet_smg"],
         ["step_5", "step_walk_5"], ["step_5", "step_ally_5"], ["step_10", "step_wall_10"],
         ["enemy_rifle_10", "enemy_rifle_corner_10", "enemy_rifle_wall_10"], ["enemy_rifle_10", "ally_rifle_10"],
         ["explosion_8", "airstrike_20"], ["explosion_8", "explosion_40", "explosion_60"],
         ["explosion_8", "explosion_wall_12"], ["small_step_10", "step_10"], ["own_auto_rifle", "small_own_auto_rifle"]]
ORDER += [["cry_hurt_5", "cry_hurt_15"], ["cry_death_5", "cry_death_15"], ["call_reload_8", "call_reload_25"],
          ["enemy_rifle_5", "cry_death_5"], ["player_hurt", "own_cry_hurt_0"], ["voice_grenade", "call_reload_8"]]
ORDER += [["enemy_%s_%d" % (key, away) for away in (5, 12)] for key in ("pin", "throw", "vault", "jump", "flesh")]


# 재장전 소리와 손의 어긋남(ms), 총과 총, 앞과 뒤, 실내와 실외가 적어도 이만큼(dB) 달라야 구별된다.
RELOAD_LATE = 50
SMOOTH_FRAME = 40
GUNS = ("rifle", "smg", "lmg", "dmr", "pistol", "revolver", "shotgun", "sniper")
GUNS_APART = 3.5
FAR_APART = 2.2
QUIET_APART = 4.5
SIDES_APART = 3.0
ROOMS_APART = 3.0
# 산탄총은 쏜 뒤 0.2초부터 펌프 소리가 울림을 덮어 울림의 크기로는 가를 수 없다. 대신 음색이 이만큼 달라야 한다
# (울림을 키우기 전에는 0.7, 지금은 1.1~1.2. 크기도 안이 2 dB 크다).
ROOM_TONE = 1.0
# 휴대폰 스피커(300 Hz 아래가 없다)에서 잃어도 되는 크기(dB)와, 아나운서가 싸움보다 커야 하는 크기.
PHONE = {"explosion_8": 3.5, "airstrike_20": 4.0, "impact_dirt_3": 5.0, "player_heart": 7.0,
         "own_shotgun": 4.0, "own_auto_lmg": 3.5}
# 폭발은 멀거나 벽에 가리면 가까운 것과 이만큼(dB) 다르게 들려야 한다.
BLASTS_APART = 4.0
# 작은 스피커 모드가 내 연사와 10 m의 발소리 사이를 좁혀야 하는 크기(dB).
SMALL_GAIN = 5.0
# 말소리(300~4000 Hz)가 그때 나고 있는 것보다 이 사이(dB)만큼 커야 한다: 작으면 안 들리고, 크면 게임을 덮는다.
VOICE_LEAD = (4.5, 9.0)
# 말하는 동안 내 총의 버스가 줄어야 하는 크기(dB): 혼자 쏠 때와 큰 싸움에서(game/audio/din.gd의 BURST_DUCK, MOST).
DUCKED = {"duck_own": (2.0, 4.0), "duck_fight": (8.5, 11.0)}
# 큰 싸움에서 목소리가 커져야 하는 크기(dB): din.gd의 FIGHT_DB와 CALM_DB의 차이.
RAISED = (1.3, 2.7)


def decibels(value):
    return 20 * np.log10(np.maximum(value, 1e-9))


def whole(x):
    """BS.1770의 평균 음량(LUFS): 아주 조용한 곳과, 평균보다 10 dB 넘게 작은 곳은 빼고 잰다."""
    power = (weigh(x)[:len(x)] ** 2).sum(axis=1)
    total = np.cumsum(np.concatenate([[0.0], power]))
    width, step = RATE * 2 // 5, RATE // 10
    blocks = (total[width::step] - total[:-width:step]) / width
    blocks = blocks[blocks > 10 ** (-69.309 / 10)]
    if len(blocks) == 0:
        return -99.0
    blocks = blocks[blocks > blocks.mean() / 10]
    return float(-0.691 + 10 * np.log10(blocks.mean()))


def true_peak(x):
    return float(decibels(np.abs(signal.resample_poly(x, 4, 1, axis=0)).max()))


def onset(x, share=0.5):
    """처음부터 가장 큰 5 ms의 share(절반이면 -6 dB)에 이르기까지의 시간(ms)."""
    m = x.mean(axis=1) if x.ndim > 1 else x
    step = RATE // 1000
    level = np.sqrt((m[:len(m) // step * step].reshape(-1, step) ** 2).mean(axis=1))
    level = np.convolve(level, np.ones(5) / 5, "same")
    return int(np.argmax(level > share * level.max()))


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


def sag(x):
    """가장 작은 2초가 가운데 값보다 얼마나 작은지(dB). 반복해서 틀므로 끝과 처음을 이어서 잰다."""
    width = 2 * RATE
    power = (np.concatenate([x, x[:width]]) ** 2).mean(axis=1)
    total = np.cumsum(np.concatenate([[0.0], power]))
    level = 10 * np.log10((total[width::RATE // 4] - total[:-width:RATE // 4]) / width + 1e-12)
    return float(np.median(level) - level.min())


def check_files(table):
    problems = []
    for path in sorted(ROOT.rglob("*.ogg")):
        name = path.relative_to(ROOT).as_posix()[:-4]
        x = read(path)
        level, peak = loudness(x), true_peak(x)
        start = onset(x, 0.04 if name.startswith("voice/") else 0.5)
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
        if name in STEADY and sag(x) > SAG:
            problems.append("%s: sags by %.1f dB" % (name, sag(x)))
        if name in LOOPS and seam(x) > 1.5:
            problems.append("%s: the loop seam jumps %.1f times the usual step" % (name, seam(x)))
    for gun, gap in AUTOMATIC.items():
        shots = [read(p).mean(axis=1) for p in sorted((ROOT / "sfx").glob(gun + "*.ogg"))]
        depth = pulse_depth(shots, gap)
        print("%s: %d variants, pulse depth %.1f dB" % (gun, len(shots), depth))
        if depth < PULSE_DEPTH:
            problems.append("%s: pulse depth %.1f dB, wanted %.1f" % (gun, depth, PULSE_DEPTH))
    problems += check_gear() + check_steps() + check_guns()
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


def picture(x):
    """소리의 시간과 높낮이의 그림(32단계 × 0.24초, 가장 큰 곳에서 50 dB 아래까지). 두 소리를 견주는 데 쓴다."""
    axis, _, parts = signal.stft(x, RATE, nperseg=1024, noverlap=768)
    power = np.abs(parts) ** 2
    edges = np.geomspace(60, 14000, 33)
    rows = np.array([power[(axis >= a) & (axis < max(b, a + 47))].sum(axis=0) for a, b in zip(edges, edges[1:])])
    begin = max(int(rows.sum(axis=0).argmax()) - 2, 0)
    rows = rows[:, begin:begin + 45]
    level = 10 * np.log10(np.pad(rows, ((0, 0), (0, 45 - rows.shape[1]))) + 1e-12)
    return np.maximum(level - level.max(), -50)


def check_steps():
    problems, pictures = [], {}
    apart = lambda one, two: float(np.sqrt(((one - two) ** 2).mean()))
    for name in SURFACES:
        paths = sorted(p for p in (ROOT / "sfx").glob(name + "_?.ogg"))
        sounds = [read(p).mean(axis=1) for p in paths]
        pictures[name] = [picture(x) for x in sounds]
        tones = 10 ** (np.array([octaves(x[:, None])[:16] for x in sounds]) / 10)
        tones = 10 * np.log10(tones[:, ::2] + tones[:, 1::2])
        middle = np.median(tones, axis=0)
        off = np.abs(tones - middle)[:, middle > -18]
        worst = int(off.max(axis=1).argmax())
        print("%-10s the odd one out is %s, %.1f dB in one octave" % (name, paths[worst].stem, off.max()))
        if off.max() > STEP_BAND:
            problems.append("%s: another floor than the rest of %s (%.1f dB)" % (paths[worst].stem, name, off.max()))
    for name, own in pictures.items():
        within = np.mean([apart(a, b) for i, a in enumerate(own) for b in own[i + 1:]])
        others = {key: np.mean([apart(a, b) for a in own for b in rows]) for key, rows in pictures.items() if key != name}
        near = min(others, key=others.get)
        print("%-10s %.1f dB within, %.1f dB to %s" % (name, within, others[near], near))
        if within >= others[near]:
            problems.append("%s: its steps differ more from each other than from %s" % (name, near))
    return problems


def check_guns():
    """내 총끼리 구별되는지: 총마다 첫 0.5초의 모든 변형(총소리와 울림)을 게임의 크기로 섞어 음색을 견준다."""
    table = (ROOT / "sound_table.gd").read_text()
    tones = {}
    for gun in GUNS:
        row = re.search(r'\n\t"%s": \{"near".*?\}' % gun, table, re.S)[0]
        level, below = [float(re.search(r'"%s": (-?[\d.]+)' % key, row)[1]) for key in ("own", "tail_db")]
        tail = re.search(r'"tail": "(\w+)"', row)[1]
        wait = AUTOMATIC.get("shot_" + gun, 0.0) * 1.35
        takes = []
        for shot in sorted((ROOT / "sfx").glob("shot_%s*.ogg" % gun)):
            for echo in sorted((ROOT / "sfx").glob(tail + "*.ogg")):
                take = np.zeros((RATE // 2, 2))
                for path, gain, begin in ((shot, level, 0), (echo, below, int(wait * RATE))):
                    x = read(path)[:len(take) - begin]
                    take[begin:begin + len(x)] += x * 10 ** (gain / 20)
                takes.append(take)
        tones[gun] = np.concatenate(takes)
    apart, one, two = min((unlike(tones[a], tones[b]), a, b)
                          for i, a in enumerate(GUNS) for b in GUNS[i + 1:])
    print("the two most alike guns: %s and %s, %.1f dB apart" % (one, two, apart))
    problems = [] if apart >= GUNS_APART else ["%s and %s sound alike (%.1f dB)" % (one, two, apart)]
    # 멀리서는 far_ 파일만, 소음기를 달면 shot_quiet_ 파일만 들린다. 거기서도 총이 갈려야 한다.
    for start, least in (("far_", FAR_APART), ("shot_quiet_", QUIET_APART)):
        rows = {}
        for path in sorted((ROOT / "sfx").glob(start + "*.ogg")):
            if "explosion" not in path.stem:
                rows.setdefault(re.sub(r"_\d$", "", path.stem), []).append(octaves(read(path)))
        rows = {name: np.mean(made, axis=0) for name, made in rows.items()}
        apart, one, two = min((float(np.sqrt(((rows[a] - rows[b]) ** 2).mean())), a, b)
                              for a in rows for b in rows if a < b)
        print("the two most alike %s* sounds: %s and %s, %.1f dB apart" % (start, one, two, apart))
        if apart < least:
            problems.append("%s and %s sound alike (%.1f dB)" % (one, two, apart))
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


def ring_left(x):
    """가장 큰 순간의 1.0~1.8초 뒤에 남은 울림(dB)."""
    level = envelope(x, 100)
    top = int(np.argmax(level))
    return float(10 * np.log10((10 ** (level[top + 10:top + 18] / 10)).mean()))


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
        # 섞는 간격의 절반까지는 어쩔 수 없이 어긋난다. 바쁜 기계에서 화면이 멈칫한 녹음은 적기만 하고 판정하지
        # 않는다(소리는 프레임 단위로만 틀 수 있다). 60프레임에서 맞는지는 tests/test_reload_sounds.gd가 본다.
        problems += ["%s: the %s sound is %+.0f ms off" % (name, key, off)
                     for key, off in late if frame < SMOOTH_FRAME and abs(off) > RELOAD_LATE + chunk / 2]


def check_contrast(sounds, problems):
    """서로 구별되어야 하는 소리들."""
    # 총끼리의 차이는 파일로 잰다(check_guns). 녹음은 변형 하나만 담겨서 잴 때마다 1 dB 넘게 다르다.
    guns = [name[4:] for name in sounds if name.startswith("own_") and name[4:] in GUNS]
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
            tone = unlike(sounds["indoor_" + gun], sounds["outdoor_" + gun])
            print("%-24s indoors and outdoors %.1f dB apart, first 200 ms %+.1f dB, tone %.1f dB" % (
                gun, apart, (inside - outside)[:7].mean(), tone))
            if apart < ROOMS_APART and (gun != "shotgun" or tone < ROOM_TONE):
                problems.append("%s rings alike indoors and outdoors (%.1f dB)" % (gun, apart))


    for name in ("explosion_60", "explosion_wall_12"):
        if name in sounds and "explosion_8" in sounds:
            apart = unlike(sounds["explosion_8"], sounds[name])
            print("%-24s and explosion_8 %.1f dB apart" % (name, apart))
            if apart < BLASTS_APART:
                problems.append("%s sounds like explosion_8 (%.1f dB)" % (name, apart))


def check_whole(sounds, problems, drift):
    """계속 듣는 크기(WHOLE)."""
    for name, (low, high) in WHOLE.items():
        for key in sorted(sounds):
            if key.startswith(name):
                level = whole(sounds[key])
                print("%-24s %.1f LUFS over the whole recording" % (key, level))
                if not low - drift <= level <= high + drift:
                    problems.append("%s: %.1f LUFS on the whole, wanted %.1f to %.1f" % (key, level, low, high))


def check_small(sounds, problems):
    """작은 스피커·밤 모드(mixer.gd의 SMALL)."""
    steps = ("small_own_auto_rifle", "small_step_10", "own_auto_rifle", "step_10")
    if all(name in sounds for name in steps):
        own, step, usual_own, usual_step = [loudness(sounds[name]) for name in steps]
        gain = (usual_own - usual_step) - (own - step)
        print("small speakers: my own burst is %.1f dB above a step at 10 m, usually %.1f" % (
            own - step, usual_own - usual_step))
        if gain < SMALL_GAIN:
            problems.append("small speakers bring footsteps only %.1f dB closer to my gun" % gain)


def check_mix(sounds, facts, problems, web):
    """휴대폰 스피커, 아나운서, 자리가 모자란 싸움."""
    for name, most in PHONE.items():
        if name in sounds:
            loss = loudness(sounds[name]) - loudness(on_phone(sounds[name]))
            print("%-24s loses %.1f dB on a phone" % (name, loss))
            if loss > most:
                problems.append("%s loses %.1f dB on a phone speaker, at most %.1f" % (name, loss, most))
    for mode in ("", "small_"):
        if mode + "explosion_8" in sounds and mode + "own_auto_rifle" in sounds:
            lead = (loudness(on_phone(sounds[mode + "explosion_8"]))
                    - loudness(on_phone(sounds[mode + "own_auto_rifle"])))
            print("on a phone %sexplosion_8 is %+.1f dB against my own burst" % (mode, lead))
            if lead < 0:
                problems.append("on a phone my own rifle hides %sexplosion_8" % mode)
    for name, (least, most) in DUCKED.items():
        if name + "_before" in sounds and name + "_during" in sounds:
            # 고른 소리라 50 ms마다 잰 크기의 가운데 값이면 된다(녹음이 400 ms보다 짧아도 잴 수 있다).
            drop = float(np.median(envelope(sounds[name + "_before"], 50))
                         - np.median(envelope(sounds[name + "_during"], 50)))
            print("%-24s lowers my gun by %.1f dB" % (name, drop))
            if not least <= drop <= most:
                problems.append("%s lowers my gun by %.1f dB, wanted %.1f to %.1f" % (name, drop, least, most))
    if "duck_own_voice" in sounds and "duck_fight_voice" in sounds:
        rise = loudness(sounds["duck_fight_voice"]) - loudness(sounds["duck_own_voice"])
        print("in a big fight the announcer is %.1f dB louder" % rise)
        if not RAISED[0] <= rise <= RAISED[1]:
            problems.append("the announcer is %.1f dB louder in a fight, wanted %.1f to %.1f" % ((rise,) + RAISED))
    for title, under, over in (("the fight", "under_voice_", "over_voice_1"),
                               ("my own burst", "under_own", "over_own")):
        below = [speech(sounds[name]) for name in sounds if name.startswith(under)]
        if below and over in sounds:
            lead = speech(sounds[over]) - max(below)
            print("the announcer is %.1f dB above %s (300 to 4000 Hz)" % (lead, title))
            # 브라우저에서는 프레임이 밀려 여러 발이 한꺼번에 나거나 비므로 보기만 한다. 거기서는 위의 DUCKED와
            # RAISED가 고른 소리로 같은 것을 확인한다.
            if not web and not VOICE_LEAD[0] <= lead <= VOICE_LEAD[1]:
                problems.append("the announcer is %.1f dB above %s, wanted %.1f to %.1f" % (
                    (lead, title) + VOICE_LEAD))
    for name in ("crowd_32", "crowd_20"):
        if name in facts:
            row = facts[name]
            print("%s: the explosion rang %.2f of %.2f s, stolen by rank %s" % (
                name, row["blast"], row["length"], row["stolen"]))
            if row["blast"] < row["length"] * 0.95:
                problems.append("%s: the explosion was cut after %.2f s" % (name, row["blast"]))
            if name in sounds and "crowd_blast" in sounds:
                # 터진 뒤 1.0~1.8초에 남은 울림이 폭발만 있을 때와 같은지.
                left = [ring_left(sounds[key]) for key in (name, "crowd_blast")]
                print("%s: the ringing after the shots is %+.1f dB against the explosion alone" % (
                    name, left[0] - left[1]))
                if left[0] < left[1] - 4:
                    problems.append("%s: the ringing of the explosion is missing" % name)
            if any(int(rank) >= 4 for rank in row["stolen"]):
                problems.append("%s: footsteps or explosions were cut" % name)


def check_captures(folder):
    problems, levels, sounds = [], {}, {}
    web = (folder / "rate.txt").exists()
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
        drift = (DRIFT_SHOT if path.stem.startswith(SHAKY) else DRIFT) + (DRIFT_WEB if web else 0)
        middle = HEARD.get(path.stem, level)
        low, high = middle - drift, middle + drift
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
    check_whole(sounds, problems, DRIFT_WEB if web else 0.0)
    check_reloads(sounds, facts, problems)
    check_contrast(sounds, problems)
    check_mix(sounds, facts, problems, web)
    check_small(sounds, problems)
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
