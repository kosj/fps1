#!/usr/bin/env python3
"""무기 데이터(game/weapons/data/*.tres)로 거리별 처치 시간(ms, 체력 100)을 표로 만든다.

  python3 tools/telemetry/ttk.py [체력]

첫 표는 모두 맞혔을 때의 이론값이다(첫 발은 0 ms). 칸은 "팔다리까지 섞인 몸통 / 가슴 / 머리"이고
괄호 안은 발수다. 둘째 표는 사람이 쏠 때를 흉내 낸 값이다: 정조준에 걸리는 시간에, 조준이 조금씩
어긋나고, 좁은 조준경에서는 적을 다시 찾고, 반동을 4분의 3만 눌러 잡는다고 보고 여러 번 쏴 본 처치 시간의 평균이다.
셋째 표는 같은 사람이 서서 지향 사격만 할 때다(둘째 표보다 빠른 거리까지가 지향 사격의 자리다). 줄마다 가장 빠른
총에 *를 붙인다. 총마다 이기는 거리가 있어야 고를 까닭이 있다.
"""
import math
import random
import re
import sys
from math import ceil
from pathlib import Path

DEFAULTS = {
    "damage": 28.0, "min_damage": 18.0, "headshot_multiplier": 1.5, "chest_multiplier": 1.0,
    "falloff_start": 25.0, "falloff_end": 60.0, "fire_interval": 0.085, "pellets": 1,
    "magazine_size": 30, "reload_time": 1.9, "empty_reload_scale": 1.2, "shell_time": 0.0,
    "ads_time": 0.2, "ads_fov": 55.0, "sprint_out": 0.2, "ads_spread_deg": 0.15,
    "recoil_recovery": 10.0, "pellet_spread_deg": 0.0, "ads_pellet_spread_deg": 0.0, "ads_recoil_scale": 0.5,
    "recoil_loop": 1, "hip_spread_deg": 2.2, "hip_bloom_deg": 0.0, "hip_recoil_scale": 1.0, "recoil_reset_time": 0.35,
    "sway_deg": 0.0,
}
DISTANCES = [5, 10, 20, 30, 45, 60]
## 사람의 조준 오차(도, 시야각 55도일 때의 표준 편차). 배율이 높으면 그만큼 준다.
AIM_ERROR = 0.42
## 배율을 높여도 줄지 않는 손떨림의 몫.
STEADY = 0.25
## 좁은 조준경을 든 뒤 그 안에서 적을 다시 찾는 데 드는 시간(초). 시야각이 55도보다 좁은 몫만큼 든다.
FIND = 0.2
## 눌러 잡지 못하고 남는 반동의 몫.
RECOIL_LEFT = 0.25
## 지향 사격에서 화면의 시야각(도)과, 퍼짐이 쌓이는 발수(game/weapons/weapon_state.gd).
HIP_FOV, BLOOM_SHOTS = 75.0, 6
## 저격총의 흔들림에서 조준 오차로 남는 몫(먼 적은 숨을 참고 쏜다).
SWAY_LEFT = 0.25
## 쏘기를 멈추고 이만큼(초) 지나야 조준점이 돌아온다(game/weapons/recoil.gd의 HOLD_TIME).
RECOIL_HOLD = 0.12
TRIALS = 1500
## 몸(hit_math.gd와 같은 크기): 몸통과 머리의 반지름은 옆에서 본 폭의 절반이다. 몸통 위 끝, 가슴 아래 끝.
BODY_HALF, BODY_TOP, CHEST_BOTTOM, HEAD_HALF = 0.3, 1.52, 1.1, 0.14
AIM_HEIGHT = 1.3


def read(path):
    data = dict(DEFAULTS)
    text = path.read_text()
    for key, value in re.findall(r"^(\w+) = ([-\d.]+)$", text, re.M):
        if key in data:
            data[key] = float(value)
    pattern = re.search(r"recoil_pattern = PackedVector2Array\(([^)]*)\)", text)
    values = [float(v) for v in pattern.group(1).split(",")] if pattern else [0.0, 0.0]
    data["pattern"] = list(zip(values[::2], values[1::2]))
    data["blade"] = "blade = true" in text
    return data


def damage(w, distance, zone):
    span = max(w["falloff_end"] - w["falloff_start"], 0.001)
    fall = min(max((distance - w["falloff_start"]) / span, 0), 1)
    amount = w["damage"] + (w["min_damage"] - w["damage"]) * fall
    if zone == "head":
        return amount * w["headshot_multiplier"]
    return amount * (w["chest_multiplier"] if zone == "chest" else 1.0)


def shots(w, distance, zone, health):
    return ceil(health / (damage(w, distance, zone) * w["pellets"]) - 1e-9)


def reload_text(w):
    if w["shell_time"] > 0:
        return "%.2f per shell" % w["shell_time"]
    return "%.1f / %.1f" % (w["reload_time"], w["reload_time"] * w["empty_reload_scale"])


def zone_at(x, y):
    if abs(x) <= HEAD_HALF and BODY_TOP < y <= BODY_TOP + HEAD_HALF * 2:
        return "head"
    if abs(x) <= BODY_HALF and 0 <= y <= BODY_TOP:
        return "chest" if y >= CHEST_BOTTOM else "body"
    return ""


def kick_at(w, index):
    """이어 쏜 index번째 발의 반동. 패턴이 끝나면 마지막 recoil_loop발을 되풀이한다(weapon_state.gd)."""
    size, loop = len(w["pattern"]), max(int(w["recoil_loop"]), 1)
    return w["pattern"][index if index < size else size - loop + (index - size) % loop]


def human_time(w, distance, health, rng, hip=False):
    """정조준부터(hip이면 곧바로) 쓰러뜨릴 때까지의 평균 시간(초). 탄창 하나로 못 잡으면 재장전까지 더한다."""
    fov = HIP_FOV if hip else w["ads_fov"]
    error = AIM_ERROR * (STEADY + (1.0 - STEADY) * fov / 55.0)
    if not hip:
        error = math.hypot(error, w["sway_deg"] * SWAY_LEFT)
    cone = w["pellet_spread_deg"] if hip else w["ads_pellet_spread_deg"] or w["pellet_spread_deg"]
    ready = 0.0 if hip else w["ads_time"] + FIND * max(1.0 - w["ads_fov"] / 55.0, 0.0)
    meter = math.radians(1.0) * distance
    # 다음 발까지 돌아오지 못한 반동의 비율. 느리게 쏘는 총은 거의 다 돌아온 뒤에 쏜다.
    settled = math.exp(-w["recoil_recovery"] * max(w["fire_interval"] - RECOIL_HOLD, 0.0))
    kick_share = RECOIL_LEFT * w["hip_recoil_scale" if hip else "ads_recoil_scale"] * settled
    total = 0.0
    for _ in range(TRIALS):
        left = health
        time = ready
        fired = 0
        while left > 0 and time < 12.0:
            kick = kick_at(w, fired)
            loose = error + kick_share * math.hypot(*kick) * (fired > 0)
            aim_x, aim_y = rng.gauss(0, loose), rng.gauss(0, loose)
            spread = w["ads_spread_deg"]
            if hip:
                spread = w["hip_spread_deg"] + w["hip_bloom_deg"] * min(fired, BLOOM_SHOTS)
            for _pellet in range(int(w["pellets"])):
                radius = max(cone, spread) * math.sqrt(rng.random())
                angle = rng.random() * math.tau
                zone = zone_at((aim_x + radius * math.cos(angle)) * meter,
                               AIM_HEIGHT + (aim_y + radius * math.sin(angle)) * meter)
                if zone:
                    left -= damage(w, distance, zone)
            fired += 1
            if left > 0:
                time += w["fire_interval"]
                if fired % int(w["magazine_size"]) == 0:
                    time += w["reload_time"] * w["empty_reload_scale"] + w["shell_time"] * 3
        total += time
    return total / TRIALS


def main():
    health = float(sys.argv[1]) if len(sys.argv) > 1 else 100.0
    root = Path(__file__).resolve().parents[2] / "game/weapons/data"
    guns = {p.stem: read(p) for p in sorted(root.glob("*.tres"))}
    guns = {name: w for name, w in guns.items() if not w["blade"]}
    print("| weapon | rpm | mag | reload s | ads ms | sprint to aimed shot ms | " + " | ".join(
        f"{d} m" for d in DISTANCES) + " |")
    print("|---" * (len(DISTANCES) + 6) + "|")
    for name, w in guns.items():
        cells = []
        for d in DISTANCES:
            counts = [shots(w, d, zone, health) for zone in ("body", "chest", "head")]
            cells.append(" / ".join("%d (%d)" % ((n - 1) * w["fire_interval"] * 1000, n)
                                    for n in counts))
        print("| %s | %d | %d | %s | %d | %d | %s |" % (
            name, 60 / w["fire_interval"], w["magazine_size"], reload_text(w),
            w["ads_time"] * 1000, max(w["ads_time"], w["sprint_out"]) * 1000, " | ".join(cells)))
    print()
    print("| distance | " + " | ".join(guns) + " |")
    print("|---" * (len(guns) + 1) + "|")
    rng = random.Random(7)
    for d in [3, 5, 8, 12, 16, 20, 25, 30, 35, 40, 45, 50, 60, 75]:
        times = {name: human_time(w, d, health, rng) for name, w in guns.items()}
        best = min(times, key=times.get)
        print("| %d m | %s |" % (d, " | ".join(
            "%d%s" % (times[n] * 1000, "*" if n == best else "") for n in guns)))
    print()
    print("| standing, from the hip | " + " | ".join(guns) + " |")
    print("|---" * (len(guns) + 1) + "|")
    for d in [3, 5, 8, 12, 16]:
        times = {name: human_time(w, d, health, rng, True) for name, w in guns.items()}
        best = min(times, key=times.get)
        print("| %d m | %s |" % (d, " | ".join(
            "%d%s" % (times[n] * 1000, "*" if n == best else "") for n in guns)))


if __name__ == "__main__":
    main()
