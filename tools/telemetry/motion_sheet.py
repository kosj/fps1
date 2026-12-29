#!/usr/bin/env python3
"""움직임 증거를 볼 수 있게 만든다: tests/shots/motion_shots.tscn이 남긴 프레임과 CSV를 읽어
이름표가 붙은 연속 사진, 영상(ffmpeg), 반동 그래프, 숫자 요약을 만든다. Pillow만 있으면 된다.

  motion_sheet.py all    <결과 폴더> [--before=<옛 결과 폴더>]     폴더마다 셋을 모두 만들어 <결과 폴더>/_made에 둔다
  motion_sheet.py sheet  <동작 폴더> <out.png> [--cols=8] [--width=300] [--step=1] [--from=0] [--to=N]
                                                [--crop=x0,y0,x1,y1 (0~1)]
  motion_sheet.py video  <동작 폴더> <out.mp4> [--slow=5]          제 빠르기로 한 번, 느리게 한 번
  motion_sheet.py curves <out.png> <동작 폴더>... [--before=<옛 결과 폴더>]
  motion_sheet.py stats  <동작 폴더>...
"""
import csv
import glob
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

FPS = 60.0
INK, FAINT, GRID, PAPER = (32, 34, 38), (150, 154, 160), (226, 228, 231), (252, 252, 251)
BLUE, ORANGE, GREEN, OLD = (36, 100, 190), (206, 96, 28), (24, 134, 92), (178, 182, 188)
# 그래프 한 줄의 칸: 제목, 단위, [(열, 이름, 색)], 가장 좁은 세로 폭(작은 떨림이 커 보이지 않게).
PANELS = [
    ("Gun travel", "mm", [("gun_z_mm", "back", BLUE), ("gun_y_mm", "up", ORANGE)], 10.0),
    ("Gun rotation", "deg", [("gun_pitch_deg", "muzzle up", BLUE), ("gun_yaw_deg", "yaw", ORANGE),
                             ("gun_roll_deg", "roll", GREEN)], 1.0),
    ("Sight off the shot line", "deg", [("sight_y_deg", "up", BLUE), ("sight_x_deg", "side", ORANGE)], 0.4),
    ("Bolt / slide / pump", "mm", [("action_mm", "back", BLUE)], 10.0),
]


def font(size):
    for name in ("DejaVuSans.ttf", "LiberationSans-Regular.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default(size)


def rows_of(folder):
    with open(os.path.join(folder, "motion.csv")) as file:
        return [{k: float(v) if v else None for k, v in row.items()} for row in csv.DictReader(file)]


def frames_of(folder):
    return sorted(glob.glob(os.path.join(folder, "f_*.jpg")) + glob.glob(os.path.join(folder, "f_*.png")))


def options(args):
    plain = [a for a in args if not a.startswith("--")]
    named = dict(a[2:].split("=", 1) for a in args if a.startswith("--") and "=" in a)
    return plain, named


def first_shot(rows):
    return next((i for i, r in enumerate(rows) if r["shot"]), 0)


def sheet(folder, out, named):
    rows, files = rows_of(folder), frames_of(folder)
    cols, width, step = int(named.get("cols", 8)), int(named.get("width", 300)), int(named.get("step", 1))
    start, end = int(named.get("from", 0)), int(named.get("to", 10 ** 6))
    crop = [float(v) for v in named["crop"].split(",")] if "crop" in named else None
    zero = first_shot(rows)
    cells = []
    for path in files:
        index = int(os.path.basename(path)[2:5])
        if index < start or index > end or (index - start) % step:
            continue
        image = Image.open(path).convert("RGB")
        if crop:
            image = image.crop([int(v * (image.width if i % 2 == 0 else image.height)) for i, v in enumerate(crop)])
        image = image.resize((width, image.height * width // image.width), Image.LANCZOS)
        row = rows[index] if index < len(rows) else None
        draw = ImageDraw.Draw(image)
        label = "%d  %+d ms" % (index, round((index - zero) / FPS * 1000))
        if row and row["shot"]:
            label += "  SHOT"
        draw.rectangle([0, 0, draw.textlength(label, font(12)) + 8, 17], fill=(0, 0, 0))
        draw.text((4, 2), label, fill=(255, 214, 90), font=font(12))
        cells.append(image)
    if not cells:
        return
    height, title = max(c.height for c in cells), 26
    lines = -(-len(cells) // cols)
    made = Image.new("RGB", (cols * (width + 2), title + lines * (height + 2)), (18, 18, 20))
    ImageDraw.Draw(made).text((8, 5), os.path.basename(folder.rstrip("/")), fill=(240, 240, 240), font=font(14))
    for k, cell in enumerate(cells):
        made.paste(cell, ((k % cols) * (width + 2), title + (k // cols) * (height + 2)))
    made.save(out)


def video(folder, out, named):
    files = frames_of(folder)
    if not files:
        return
    pattern = os.path.join(folder, "f_%03d" + os.path.splitext(files[0])[1])
    slow = int(named.get("slow", 5))
    graph = "[0:v]scale=trunc(iw/2)*2:trunc(ih/2)*2,split[a][b];[b]setpts=%d*PTS[c];[a][c]concat=n=2" % slow
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "60", "-i", pattern,
                    "-filter_complex", graph + ",format=yuv420p", "-r", "60", "-crf", "20", out], check=True)


def nice(span):
    for step in (0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50, 100, 200):
        if span / step <= 5:
            return step
    return 500


def panel(draw, box, spec, rows, old):
    x0, y0, x1, y1 = box
    title, unit, lines, least = spec
    values = [r[c] for c, _, _ in lines for r in rows + (old or []) if r[c] is not None]
    low, high = min(values + [0.0]), max(values + [0.0])
    if high - low < least:
        high = low + least
    pad = (high - low) * 0.1
    low, high = low - pad, high + pad
    count = max(len(rows), 2)
    px = lambda i: x0 + (x1 - x0) * i / (count - 1)
    py = lambda v: y1 - (y1 - y0) * (v - low) / (high - low)
    step = nice(high - low)
    tick = int(low / step) - 1
    while tick * step <= high:
        if tick * step >= low:
            y = py(tick * step)
            draw.line([x0, y, x1, y], fill=FAINT if tick == 0 else GRID)
            draw.text((x0 - 6, y), "%g" % round(tick * step, 3), fill=FAINT, font=font(11), anchor="rm")
        tick += 1
    for i, row in enumerate(rows):
        if row["shot"]:
            draw.line([px(i), y0, px(i), y1], fill=(236, 208, 160))
    for i in range(0, count, 15 * max(1, -(-count // 105))):
        draw.text((px(i), y1 + 4), "%d ms" % round(i / FPS * 1000), fill=FAINT, font=font(11), anchor="ma")
    for column, _, _ in lines if old else []:
        points = [(px(i), py(r[column])) for i, r in enumerate(old[:count])]
        draw.line(points, fill=OLD, width=2)
    draw.text((x0, y0 - 20), "%s (%s)" % (title, unit), fill=INK, font=font(13))
    left = x1
    for column, name, color in reversed(lines):
        draw.line([(px(i), py(r[column])) for i, r in enumerate(rows)], fill=color, width=2)
        left -= draw.textlength(name, font(12)) + 8
        draw.text((left, y0 - 19), name, fill=color, font=font(12))
        left -= 6


def curves(out, folders, named):
    wide, tall, left, top = 330, 190, 190, 34
    made = Image.new("RGB", (left + len(PANELS) * (wide + 60), top + len(folders) * (tall + 64) + 10), PAPER)
    draw = ImageDraw.Draw(made)
    if "before" in named:
        draw.text((left, 6), "grey: before    vertical lines: shots", fill=FAINT, font=font(12))
    for line, folder in enumerate(folders):
        rows = rows_of(folder)
        name = os.path.basename(folder.rstrip("/"))
        old_folder = os.path.join(named.get("before", "-"), name)
        old = rows_of(old_folder) if os.path.exists(os.path.join(old_folder, "motion.csv")) else None
        y = top + line * (tall + 64) + 26
        draw.text((10, y), name, fill=INK, font=font(14))
        for k, text in enumerate(summary(rows)):
            draw.text((10, y + 24 + k * 16), text, fill=FAINT, font=font(11))
        for k, spec in enumerate(PANELS):
            x = left + 36 + k * (wide + 60)
            panel(draw, (x, y, x + wide, y + tall), spec, rows, old)
    made.save(out)


def summary(rows):
    """첫 발의 정점까지 걸린 시간, 가장 큰 밀림과 들림, 되튐, 다음 발의 순간에 조준선이 어긋난 각도."""
    shots = [i for i, r in enumerate(rows) if r["shot"]]
    if not shots:
        return ["no shot"]
    first = shots[0]
    until = shots[1] if len(shots) > 1 else min(first + 30, len(rows))
    back = [r["gun_z_mm"] for r in rows]
    peak = max(range(first, until), key=lambda i: back[i])
    text = ["peak %.1f mm at %d ms" % (max(back), round((peak - first) / FPS * 1000)),
            "muzzle %.2f deg up" % max(r["gun_pitch_deg"] for r in rows),
            "swings back %.1f mm" % min(back[shots[-1]:])]
    rest = [i for i in range(shots[-1], len(rows))
            if abs(back[i] - back[-1]) > max(back) * 0.08
            or abs(rows[i]["gun_pitch_deg"]) > max(0.3, 0.06 * max(r["gun_pitch_deg"] for r in rows))]
    text.append("rests after %d ms" % round((rest[-1] - shots[-1] + 1 if rest else 0) / FPS * 1000))
    off = [(rows[i]["sight_x_deg"] ** 2 + rows[i]["sight_y_deg"] ** 2) ** 0.5 for i in range(len(rows))]
    if off[0] < 0.5:
        text.append("sight jumps %.2f deg" % max(off))
        # 그 발을 쏘게 한 화면, 곧 바로 앞 프레임의 조준선이다.
        text.append("sight before next shot %.3f deg" % max(off[max(i - 1, 0)] for i in shots))
    return text


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    verb, (plain, named) = sys.argv[1], options(sys.argv[2:])
    if verb == "sheet":
        sheet(plain[0], plain[1], named)
    elif verb == "video":
        video(plain[0], plain[1], named)
    elif verb == "curves":
        curves(plain[0], plain[1:], named)
    elif verb == "stats":
        for folder in plain:
            print("%-22s %s" % (os.path.basename(folder.rstrip("/")), " | ".join(summary(rows_of(folder)))))
    elif verb == "all":
        made = os.path.join(plain[0], "_made")
        os.makedirs(made, exist_ok=True)
        folders = sorted(os.path.dirname(f) for f in glob.glob(os.path.join(plain[0], "*", "motion.csv")))
        for folder in folders:
            name = os.path.join(made, os.path.basename(folder))
            sheet(folder, name + ".png", {"cols": "8", "step": "2", **named})
            video(folder, name + ".mp4", named)
        for kind in sorted({os.path.basename(f).split("_", 1)[1] for f in folders}):
            if kind.startswith(("shot", "burst")):
                curves(os.path.join(made, "curves_%s.png" % kind),
                       [f for f in folders if f.endswith("_" + kind)], named)
    else:
        sys.exit(__doc__)


main()
