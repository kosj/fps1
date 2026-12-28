#!/usr/bin/env python3
"""봇 경기 텔레메트리(tests/telemetry)의 JSON을 읽어 히트맵 PNG와 표를 만든다.

  python3 tools/telemetry/report.py <출력 폴더> <telemetry.json> [...]

맵마다 heat_<맵>.png(왼쪽: 다닌 자리, 오른쪽: 쓰러진 자리와 쏜 자리)와 report.md를 쓴다.
같은 맵의 파일이 여러 개면 합친다.
"""
import json
import statistics as st
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

# game/weapons/armory.gd의 번호 순서.
WEAPONS = ["VK-7", "Kestrel-9", "M90", "LR-12", "P-9", "K7 Knife", "DR-8", "L75", "RV-6"]
SCALE = 7  # 픽셀/m


def layout(arena, boxes):
    w, h = int((arena[0] + 4) * SCALE), int((arena[1] + 4) * SCALE)
    image = Image.new("RGB", (w, h), (24, 27, 32))
    draw = ImageDraw.Draw(image)
    for cx, cy, cz, sx, sy, sz in boxes:
        if cy - sy / 2 > 1.5:
            continue
        shade = 70 + int(min(cy + sy / 2, 4) * 22)
        x, y = to_px(arena, cx - sx / 2, cz - sz / 2)
        x2, y2 = to_px(arena, cx + sx / 2, cz + sz / 2)
        draw.rectangle([x, y, x2, y2], fill=(shade, shade, shade + 6))
    return image


def to_px(arena, x, z):
    return ((x + arena[0] / 2 + 2) * SCALE, (z + arena[1] / 2 + 2) * SCALE)


def blur(data, sigma):
    """가우시안 흐림(가로, 세로를 차례로)."""
    radius = int(sigma * 3)
    kernel = np.exp(-0.5 * (np.arange(-radius, radius + 1) / sigma) ** 2)
    kernel /= kernel.sum()
    for axis in (0, 1):
        data = np.apply_along_axis(lambda row: np.convolve(row, kernel, mode="same"), axis, data)
    return data


def heat(base, arena, points, color, sigma=1.1):
    data = np.zeros((base.size[1], base.size[0]), dtype=np.float32)
    for x, z in points:
        px, py = to_px(arena, x, z)
        if 0 <= int(py) < data.shape[0] and 0 <= int(px) < data.shape[1]:
            data[int(py), int(px)] += 1.0
    peak = 1.0
    data = blur(data, sigma * SCALE)
    if data.max() > 0:
        peak = np.percentile(data[data > data.max() * 0.02], 97)
    alpha = np.clip(data / max(peak, 1e-6), 0, 1)[..., None] ** 0.7 * 0.85
    out = np.asarray(base, dtype=np.float32) * (1 - alpha) + np.array(color) * alpha
    return Image.fromarray(out.astype(np.uint8))


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    maps = defaultdict(list)
    for path in sys.argv[2:]:
        run = json.loads(Path(path).read_text())
        maps[run["map"]].append(run)
    lines = ["# Bot match telemetry", "",
             "| map | min | kills/min | median TTK s | median life s | died <4 s after spawn |"
             " median distance m | p90 m | headshot | used floor |",
             "|---|---|---|---|---|---|---|---|---|---|"]
    weapon_rows = Counter()
    weapon_distance = defaultdict(list)
    # 주무기로 고른 총마다의 킬과 데스(권총·수류탄 킬도 그 사람의 주무기에 센다).
    carried_kills, carried_deaths = Counter(), Counter()
    for name, runs in sorted(maps.items()):
        arena, boxes = runs[0]["arena"], runs[0]["boxes"]
        if any(r["arena"] != arena for r in runs):
            sys.exit("%s: the runs have different arenas, one of them crossed into another map" % name)
        kills = [k for r in runs for k in r["kills"]]
        samples = [(s[1], s[2]) for r in runs for s in r["samples"]]
        minutes = sum(r["seconds"] for r in runs) / 60
        guns = [k for k in kills if k["cause"] == "gun"]
        cells = Counter((int(x // 3), int(z // 3)) for x, z in samples)
        floor = arena[0] * arena[1] / 9
        used = sum(1 for c in cells.values() if c >= 3) / floor
        for k in kills:
            key = WEAPONS[k["weapon"]] if k["cause"] == "gun" else k["cause"]
            weapon_rows[key] += 1
            weapon_distance[key].append(k["distance"])
            if k.get("killer") != k.get("victim") and "killer_primary" in k:
                carried_kills[WEAPONS[k["killer_primary"]]] += 1
                carried_deaths[WEAPONS[k["victim_primary"]]] += 1
        dist = sorted(k["distance"] for k in guns) or [0]
        lines.append("| %s | %.0f | %.1f | %.2f | %.1f | %.0f%% | %d | %d | %.0f%% | %.0f%% |" % (
            name, minutes, len(kills) / minutes, st.median([k["ttk"] for k in guns] or [0]),
            st.median([k["life"] for k in kills] or [0]),
            100 * sum(k["life"] < 4 for k in kills) / max(len(kills), 1),
            st.median(dist), dist[int(len(dist) * 0.9)],
            100 * sum(k["headshot"] for k in guns) / max(len(guns), 1), 100 * used))
        base = layout(arena, boxes)
        left = heat(base, arena, samples, (80, 200, 255), 0.8)
        right = heat(base, arena, [k["at"] for k in kills], (255, 70, 50))
        draw = ImageDraw.Draw(right)
        for k in guns:
            x, y = to_px(arena, *k["from"])
            draw.ellipse([x - 2, y - 2, x + 2, y + 2], fill=(255, 220, 90))
        sheet = Image.new("RGB", (left.width * 2 + 10, left.height), (0, 0, 0))
        sheet.paste(left, (0, 0))
        sheet.paste(right, (left.width + 10, 0))
        sheet.save(out / f"heat_{name}.png")
    lines += ["", "| weapon | kills | share | median distance m |", "|---|---|---|---|"]
    total = max(sum(weapon_rows.values()), 1)
    for key, count in weapon_rows.most_common():
        lines.append("| %s | %d | %.0f%% | %d |" % (
            key, count, 100 * count / total, st.median(weapon_distance[key])))
    if carried_kills:
        lines += ["", "| carried primary | kills | share | deaths | K/D |", "|---|---|---|---|---|"]
        total = sum(carried_kills.values())
        for key, count in carried_kills.most_common():
            deaths = carried_deaths[key]
            lines.append("| %s | %d | %.0f%% | %d | %.2f |" % (
                key, count, 100 * count / total, deaths, count / max(deaths, 1)))
    (out / "report.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
