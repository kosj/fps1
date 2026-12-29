#!/usr/bin/env python3
"""봇 경기 텔레메트리(tests/telemetry)의 JSON을 읽어 히트맵 PNG와 표를 만든다.

  python3 tools/telemetry/report.py <출력 폴더> <telemetry.json> [...] [--plans=<폴더>]

맵마다 heat_<맵>.png(왼쪽: 다닌 자리, 오른쪽: 쓰러진 자리와 쏜 자리)와 report.md를 쓴다.
같은 맵의 파일이 여러 개면 합친다. --plans에 map_check의 --dump로 만든 <맵>.json들이 있으면
이름 붙은 구역마다의 시간과 킬, 높은 바닥과 30 m 밖 킬의 비율도 적는다.
"""
import json
import statistics as st
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from plan import corners

# game/weapons/armory.gd의 번호 순서.
WEAPONS = ["VK-7", "Kestrel-9", "M90", "LR-12", "P-9", "K7 Knife", "DR-8", "L75", "RV-6"]
SCALE = 7  # 픽셀/m


def layout(arena, boxes):
    w, h = int((arena[0] + 4) * SCALE), int((arena[1] + 4) * SCALE)
    image = Image.new("RGB", (w, h), (24, 27, 32))
    draw = ImageDraw.Draw(image)
    for cx, cy, cz, sx, sy, sz, *turn in boxes:
        if cy - sy / 2 > 1.5:
            continue
        shade = 70 + int(min(cy + sy / 2, 4) * 22)
        spots = [to_px(arena, *at) for at in corners(cx, cz, sx, sz, *turn)]
        draw.polygon(spots, fill=(shade, shade, shade + 6))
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


def area_name(plan, x, y, z):
    """그 자리의 구역 이름(maps/arena_base.gd의 callout_at). 짝끼리는 한 이름으로 묶는다."""
    def inside(center, size):
        return all(abs(a - c) <= s / 2 for a, c, s in zip((x, y, z), center, size))
    for name, center, size in plan["center_areas"]:
        if inside(center, size):
            return name
    for south, north, center, size in plan["half_areas"]:
        cx, cy, cz = center
        twin = [cx if plan.get("reflect") else -cx, cy, -cz]
        if inside(center, size) or inside(twin, size):
            return "%s / %s" % (south, north)
    return "-"


def area_table(name, plan, runs):
    """구역마다 머문 시간의 몫, 거기서 잡은 수, 거기서 쓰러진 수."""
    time, killed, died = Counter(), Counter(), Counter()
    kills = [k for r in runs for k in r["kills"] if k["cause"] == "gun"]
    total = 0
    for r in runs:
        for sample in r["samples"]:
            time[area_name(plan, sample[1], sample[3], sample[2])] += 1
            total += 1
    for k in kills:
        killed[area_name(plan, k["from"][0], k["from_height"], k["from"][1])] += 1
        died[area_name(plan, k["at"][0], k["height"], k["at"][1])] += 1
    lines = ["", "### %s" % name, "", "| area | time | kills | deaths |", "|---|---|---|---|"]
    for key, count in time.most_common():
        lines.append("| %s | %.1f%% | %d | %d |" % (
            key, 100 * count / max(total, 1), killed[key], died[key]))
    return lines


def height_row(name, runs):
    """높은 바닥(2 m 위)에서 보낸 시간, 거기서 잡은 수와 쓰러진 수, 30 m 밖에서 잡은 몫."""
    kills = [k for r in runs for k in r["kills"] if k["cause"] == "gun"]
    heights = [s[3] for r in runs for s in r["samples"]]
    up = sum(k["from_height"] > 2 for k in kills)
    down = sum(k["height"] > 2 for k in kills)
    far = sum(k["distance"] >= 30 for k in kills)
    return "| %s | %.0f%% | %d | %d | %.2f | %.0f%% |" % (
        name, 100 * sum(h > 2 for h in heights) / max(len(heights), 1), up, down,
        up / max(down, 1), 100 * far / max(len(kills), 1))


def lethal_table(runs):
    """다치게 하는 폭발마다 터진 횟수, 맞힌 적, 쓰러뜨린 적(session_combat.gd의 lethals)."""
    total = defaultdict(lambda: [0, 0, 0])
    for run in runs:
        for kind, row in run["stats"].get("lethals", {}).items():
            total[kind] = [a + int(b) for a, b in zip(total[kind], row)]
    if not total:
        return []
    lines = ["", "| blast | went off | enemies hit | killed | kills per blast | share of all kills |",
             "|---|---|---|---|---|---|"]
    everyone = max(sum(len(run["kills"]) for run in runs), 1)
    for kind, (blasts, hits, kills) in sorted(total.items()):
        lines.append("| %s | %d | %d | %d | %.2f | %.1f%% |" % (
            kind, blasts, hits, kills, kills / max(blasts, 1), 100 * kills / everyone))
    return lines


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    plans = [Path(a.split("=", 1)[1]) for a in sys.argv[2:] if a.startswith("--plans=")]
    maps = defaultdict(list)
    for path in [a for a in sys.argv[2:] if not a.startswith("--")]:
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
    lines += lethal_table([run for runs in maps.values() for run in runs])
    lines += ["", "| map | time above 2 m | kills from there | deaths there | K/D | kills at 30 m+ |",
              "|---|---|---|---|---|---|"]
    lines += [height_row(name, runs) for name, runs in sorted(maps.items())]
    for folder in plans:
        for name, runs in sorted(maps.items()):
            if (folder / f"{name}.json").exists():
                lines += area_table(name, json.loads((folder / f"{name}.json").read_text()), runs)
    (out / "report.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
