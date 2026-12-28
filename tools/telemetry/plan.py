#!/usr/bin/env python3
"""맵 평면도를 그린다. 입력은 map_check의 --dump JSON, 출력은 PNG.

  python3 tools/telemetry/plan.py <출력.png> <dump.json> [--nav]

색: 낮은 엄폐물(회색), 높은 벽(밝은 회색), 높은 바닥(파랑, 진할수록 높다), 구덩이(짙은 남색), 계단(주황, 화살표가 오르막),
스폰(점, 흰 테두리는 앞쪽 무리), 거점 A·B·C(원), 하드포인트 차례(숫자). --nav를 주면 봇 이동 그래프도 그린다.
"""
import json
import math
import sys

from PIL import Image, ImageDraw, ImageFont

SCALE = 14
MARGIN = 3
BACK = (22, 25, 30)
FLOOR = (47, 52, 60)
LOW = (118, 122, 128)
TALL = (206, 210, 216)
PIT = (24, 40, 58)
RAMP = (222, 140, 48)
SOUTH, NORTH = (245, 170, 50), (70, 190, 175)


def corners(cx, cz, sx, sz, yaw=0.0):
    """비스듬히 놓인 상자(maps/turned.gd, 시계 반대 방향 도)의 위에서 본 네 꼭짓점."""
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return [(cx + x * sx / 2 * c + z * sz / 2 * s, cz - x * sx / 2 * s + z * sz / 2 * c)
            for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]


def font(size):
    for name in ("DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default(size)


class Plan:
    def __init__(self, data):
        self.data = data
        self.w, self.h = data["arena"]
        # 짝은 180도 돌린 것이거나 z = 0 선에 비춘 것이다.
        self.across = 1 if data.get("reflect") else -1
        size = (int((self.w + MARGIN * 2) * SCALE), int((self.h + MARGIN * 2) * SCALE) + 40)
        self.image = Image.new("RGB", size, BACK)
        self.draw = ImageDraw.Draw(self.image, "RGBA")

    def px(self, x, z):
        return ((x + self.w / 2 + MARGIN) * SCALE, (z + self.h / 2 + MARGIN) * SCALE)

    def rect(self, box, fill, outline=None):
        cx, _, cz, sx, _, sz = box[:6]
        spots = [self.px(*at) for at in corners(cx, cz, sx, sz, box[7] if len(box) > 7 else 0)]
        self.draw.polygon(spots, fill=fill, outline=outline)

    def text(self, x, z, text, size=14, fill=(255, 255, 255)):
        self.draw.text(self.px(x, z), text, font=font(size), fill=fill, anchor="mm")

    def boxes(self):
        solid = [b for b in self.data["boxes"] if b[6] != "ramp"]
        for box in solid:
            if box[1] + box[4] / 2 < 0:
                self.rect(box, PIT, (12, 18, 26))
        ground = [b for b in solid if b[1] - b[4] / 2 < 1.0 and b[1] + b[4] / 2 >= 0]
        for box in sorted(ground, key=lambda b: b[1] + b[4] / 2):
            top = box[1] + box[4] / 2
            wide = min(box[3], box[5]) > 5.5 and top < 3.6
            color = (70, 110, 160) if wide else (LOW if top < 1.7 else TALL)
            self.rect(box, color, (30, 32, 36))
        for box in solid:
            bottom = box[1] - box[4] / 2
            if 1.0 <= bottom < 3.6 and box[4] <= 0.6:
                self.rect(box, (70, 130, 200, 110), (120, 180, 240, 200))
            elif 2.0 <= bottom < 4.4 and box[4] <= 1.3 and min(box[3], box[5]) < 3.2:
                self.rect(box, (150, 200, 250, 120))

    def ramps(self):
        for low, high, width, *_ in self.data["half_ramps"]:
            for sign in (1, -1):
                turn = 1 if sign > 0 else self.across
                a, b = (low[0] * turn, low[2] * sign), (high[0] * turn, high[2] * sign)
                along_x = abs(a[0] - b[0]) > abs(a[1] - b[1])
                half = width / 2
                corners = [(a[0], a[1] - half), (b[0], b[1] + half)] if along_x else [
                    (a[0] - half, a[1]), (b[0] + half, b[1])]
                xs, zs = sorted(c[0] for c in corners), sorted(c[1] for c in corners)
                self.draw.rectangle([*self.px(xs[0], zs[0]), *self.px(xs[1], zs[1])],
                                    fill=(*RAMP, 210), outline=(80, 45, 10))
                pa, pb = self.px(*a), self.px(*b)
                self.draw.line([pa, pb], fill=(40, 20, 0), width=3)
                self.draw.ellipse([pb[0] - 5, pb[1] - 5, pb[0] + 5, pb[1] + 5], fill=(40, 20, 0))

    def nav(self):
        points = self.data["points"]
        for a, b in self.data["edges"]:
            color = (255, 230, 90, 120) if max(points[a][1], points[b][1]) > 1.0 else (90, 230, 140, 90)
            self.draw.line([self.px(points[a][0], points[a][2]),
                            self.px(points[b][0], points[b][2])], fill=color, width=2)
        for a, b in self.data["drops"]:
            self.draw.line([self.px(points[a][0], points[a][2]),
                            self.px(points[b][0], points[b][2])], fill=(255, 80, 200, 220), width=3)
        for index, point in enumerate(points):
            x, y = self.px(point[0], point[2])
            self.draw.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(90, 230, 140))
            if "--ids" in sys.argv and index < len(points) / 2 + 3:
                self.draw.text((x + 3, y - 12), str(index), font=font(11), fill=(255, 255, 255))

    def marks(self):
        for name, at in self.data["zones"]:
            x, y = self.px(at[0], at[2])
            r = 4 * SCALE
            self.draw.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 40),
                              outline=(255, 255, 255, 230), width=3)
            self.draw.text((x, y), name, font=font(34), fill=(255, 255, 255), anchor="mm")
        zones = [tuple(z[1]) for z in self.data["zones"]]
        for name, at in self.data["hills"]:
            x, y = self.px(at[0], at[2])
            shift = 30 if tuple(at) in zones else 0
            self.draw.ellipse([x - 12 + shift, y - 12 - shift, x + 12 + shift, y + 12 - shift],
                              fill=(170, 90, 210))
            self.draw.text((x + shift, y - shift), name, font=font(15), fill=(255, 255, 255),
                           anchor="mm")
        for at, _yaw, *front in self.data["half_spawns"]:
            for sign, color in ((1, SOUTH), (-1, NORTH)):
                x, y = self.px(at[0] * (1 if sign > 0 else self.across), at[2] * sign)
                self.draw.ellipse([x - 5, y - 5, x + 5, y + 5], fill=color,
                                  outline=(255, 255, 255) if front else None)
        for south, north, at, _size in self.data["half_areas"]:
            self.text(at[0], at[2], south, 12, (*SOUTH, 230))
            self.text(at[0] * self.across, -at[2], north, 12, (*NORTH, 230))

    def save(self, path):
        x, y = MARGIN * SCALE, self.image.height - 30
        title = f"{self.data['map'].upper()}  {self.w:.0f} x {self.h:.0f} m"
        self.draw.text((x, y), title, font=font(18), fill=(255, 255, 255))
        bar = self.px(self.w / 2 - 10, 0)[0]
        self.draw.line([bar, y + 14, bar + 10 * SCALE, y + 14], fill=(255, 255, 255), width=3)
        self.draw.text((bar + 5 * SCALE, y + 2), "10 m", font=font(12), fill=(255, 255, 255),
                       anchor="mm")
        self.image.save(path)


def main():
    with open(sys.argv[2], encoding="utf-8") as handle:
        plan = Plan(json.load(handle))
    plan.boxes()
    plan.ramps()
    if "--nav" in sys.argv or "--ids" in sys.argv:
        plan.nav()
    plan.marks()
    plan.save(sys.argv[1])


if __name__ == "__main__":
    main()
