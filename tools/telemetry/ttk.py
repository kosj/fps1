#!/usr/bin/env python3
"""무기 데이터(game/weapons/data/*.tres)로 거리별 이론 TTK(ms, 체력 100, 전부 명중)를 표로 만든다.

  python3 tools/telemetry/ttk.py [체력]
"""
import re
import sys
from math import ceil
from pathlib import Path

DEFAULTS = {
    "damage": 28.0, "min_damage": 18.0, "headshot_multiplier": 1.5, "falloff_start": 25.0,
    "falloff_end": 60.0, "fire_interval": 0.085, "pellets": 1, "magazine_size": 30,
    "reload_time": 1.9, "ads_time": 0.2,
}
DISTANCES = [5, 10, 20, 30, 45, 60]


def read(path):
    data = dict(DEFAULTS)
    for key, value in re.findall(r"^(\w+) = ([-\d.]+)$", path.read_text(), re.M):
        if key in data:
            data[key] = float(value)
    return data


def main():
    health = float(sys.argv[1]) if len(sys.argv) > 1 else 100.0
    root = Path(__file__).resolve().parents[2] / "game/weapons/data"
    print("| weapon | rpm | mag | reload s | ads ms | " + " | ".join(
        f"{d} m" for d in DISTANCES) + " | headshots only 10 m |")
    print("|---" * (len(DISTANCES) + 6) + "|")
    for path in sorted(root.glob("*.tres")):
        w = read(path)

        def shots(distance, head=1.0):
            span = max(w["falloff_end"] - w["falloff_start"], 0.001)
            fall = min(max((distance - w["falloff_start"]) / span, 0), 1)
            per = (w["damage"] + (w["min_damage"] - w["damage"]) * fall) * w["pellets"] * head
            return ceil(health / per - 1e-9)

        cells = ["%d ms (%d)" % ((shots(d) - 1) * w["fire_interval"] * 1000, shots(d))
                 for d in DISTANCES]
        head = shots(10, w["headshot_multiplier"])
        print("| %s | %d | %d | %.1f | %d | %s | %d ms (%d) |" % (
            path.stem, 60 / w["fire_interval"], w["magazine_size"], w["reload_time"],
            w["ads_time"] * 1000, " | ".join(cells), (head - 1) * w["fire_interval"] * 1000, head))


if __name__ == "__main__":
    main()
