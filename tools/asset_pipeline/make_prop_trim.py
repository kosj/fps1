"""소품 꾸러미(maps/props/kit)가 함께 쓰는 띠 텍스처를 코드로 그린다.

python3 tools/asset_pipeline/make_prop_trim.py maps/props/kit   (numpy, scipy, Pillow)

만드는 것(1024x1024): kit_diff.jpg 색, kit_nrm.jpg 노멀 x·y와 거칠기(B).
가로로 이어지는 띠를 위에서부터 쌓았다(STRIPS, 픽셀). 가로 1024픽셀이 2 m다. 소품의 색은 정점 색이 곱하므로
띠는 대부분 밝은 회색이고, 위험 줄무늬와 딱지만 제 색이 있다. build_prop_kit.py가 같은 표를 읽는다.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

N = 1024
STRIPS = {
    "plain": (0, 128), "panel": (128, 256), "ribs": (256, 352), "board": (352, 448), "raw": (448, 512),
    "canvas": (512, 640), "rubber": (640, 704), "stone": (704, 800), "coil": (800, 864),
    "vents": (864, 928), "hazard": (928, 960), "labels": (960, 1024),
}
## 딱지 띠의 칸(가로 128픽셀씩).
LABELS = ["warning", "volt", "up", "number", "flammable", "stripe", "panel", "blank"]
rng = np.random.default_rng(21)


def noise(h, slope, low=1.0, stretch=1.0):
    """0~1로 고르게 퍼진 얼룩(가로세로로 이어진다). stretch가 크면 가로로 길게 늘어진다."""
    fx = np.fft.fftfreq(h)[:, None] * N / 1.0
    fy = np.fft.rfftfreq(N)[None, :] * N * stretch
    f = np.hypot(fx, fy)
    amount = np.where(f >= low, 1.0 / np.maximum(f, 1.0) ** slope, 0.0)
    field = np.fft.irfft2(amount * np.exp(2j * np.pi * rng.random(amount.shape)), s=(h, N))
    return field.argsort(axis=None).argsort().reshape(h, N) / field.size


class Strip:
    """띠 하나의 색, 높이, 거칠기. 좌표 x는 가로 픽셀, v는 0(위)~1(아래)."""

    def __init__(self, name):
        self.top, self.bottom = STRIPS[name]
        self.h = self.bottom - self.top
        self.x = np.arange(N)[None, :].repeat(self.h, 0).astype(float)
        self.y = np.arange(self.h)[:, None].repeat(N, 1).astype(float)
        self.v = (self.y + 0.5) / self.h
        self.color = np.ones((self.h, N, 3)) * 0.8
        self.height = np.zeros((self.h, N))
        self.rough = np.ones((self.h, N)) * 0.6

    def shade(self, amount):
        self.color *= amount[..., None]

    def blend(self, color, mask):
        self.color += (np.asarray(color) - self.color) * mask[..., None]


def worn(strip, strength=0.5, bare=(0.62, 0.6, 0.57)):
    """칠이 벗겨진 점과 긁힘, 흘러내린 때."""
    chips = np.clip((noise(strip.h, 1.3, 6) - 0.93) * 18, 0, 1) * strength
    scratch = np.clip((noise(strip.h, 1.1, 8, 0.12) - 0.95) * 24, 0, 1) * strength * 0.7
    strip.shade(0.9 + 0.16 * noise(strip.h, 1.8, 1))
    strip.blend(bare, np.maximum(chips, scratch))
    strip.height -= np.maximum(chips, scratch) * 0.4
    strip.rough += (noise(strip.h, 1.6, 2) - 0.5) * 0.25


def plain():
    s = Strip("plain")
    worn(s, 0.55)
    s.rough -= 0.05
    return s


def panel():
    s = Strip("panel")
    edge = np.minimum(s.v, 1 - s.v) * s.h
    lip = np.clip(1 - np.abs(edge - 7) / 3.0, 0, 1)
    s.height += np.clip((edge - 9) / 3, 0, 1) * -1.6 + np.clip(edge / 3, 0, 1) * 0.5
    s.shade(1 - 0.35 * np.exp(-((edge - 10.5) / 2.2) ** 2))
    seam = np.abs((s.x + 256) % 512 - 256)
    s.height -= np.exp(-(seam / 1.6) ** 2) * 2.0
    s.shade(1 - 0.5 * np.exp(-(seam / 1.8) ** 2))
    for cy in (4.0, s.h - 4.0):
        away = np.hypot((s.x + 32) % 64 - 32, s.y - cy + 0.5)
        s.height += np.clip(1 - away / 2.6, 0, 1) * 2.0
        s.shade(1 - 0.35 * np.exp(-((away - 3.4) / 1.0) ** 2))
    s.color += lip[..., None] * 0.05
    worn(s, 0.5)
    return s


def ribs():
    s = Strip("ribs")
    wave = np.clip(np.sin(s.x / 32 * 2 * np.pi) * 1.8, -1, 1)
    s.height += wave * 2.2
    s.shade(0.86 + 0.14 * wave)
    worn(s, 0.6)
    rust = np.clip((noise(s.h, 1.6, 2) + s.v * 0.25 - 0.95) * 6, 0, 1)
    s.blend((0.42, 0.27, 0.18), rust * 0.6)
    return s


def grain(s, scale=1.0):
    bend = (noise(s.h, 2.2, 1, 0.5) - 0.5) * 3.0
    lines = noise(s.h, 0.9, 4, 0.03)
    rings = 0.5 + 0.5 * np.sin((s.y * 0.35 * scale + bend * 4.0) * 2.0)
    return 0.6 * lines + 0.4 * rings


def board():
    """판자: 결과 옹이는 Poly Haven의 CC0 사진(maps/textures/dark_planks_diff.jpg)에서 가져온다."""
    s = Strip("board")
    planks = np.asarray(Image.open("maps/textures/dark_planks_diff.jpg").convert("RGB")).astype(float) / 255
    piece = planks[176:272]
    light = piece @ np.array([0.3, 0.55, 0.15])
    detail = light / gaussian_filter(light, (40, 70), mode=("nearest", "wrap"))
    s.color[:] = np.array((0.80, 0.72, 0.60)) * (np.clip(detail, 0.35, 1.5) ** 1.3)[..., None]
    s.shade(0.84 + 0.28 * noise(s.h, 1.8, 0.5))
    s.height += np.clip((detail - 1) * 3, -1.2, 1.0) * 0.9
    edge = np.minimum(s.v, 1 - s.v) * s.h
    s.height += np.clip(edge / 4, 0, 1) * 1.6
    s.shade(1 - 0.55 * np.exp(-(edge / 2.4) ** 2))
    for cx in range(24, N, 256):
        for cy in (s.h * 0.3, s.h * 0.7):
            away = np.hypot(s.x - cx, s.y - cy)
            s.shade(1 - 0.45 * np.exp(-(away / 7.0) ** 2))
            s.blend((0.25, 0.23, 0.22), np.clip(3.2 - away, 0, 1))
    s.rough[:] = 0.88
    return s


def raw():
    s = Strip("raw")
    s.color[:] = (0.62, 0.55, 0.47)
    ends = 0.5 + 0.5 * np.sin(np.hypot((s.x % 128) - 40, s.y - 80) * 0.9 + noise(s.h, 2, 2) * 5)
    s.shade(0.6 + 0.3 * ends + 0.2 * noise(s.h, 0.8, 6))
    s.height += ends * 0.6
    s.rough[:] = 0.92
    return s


def canvas():
    s = Strip("canvas")
    folds = noise(s.h, 2.4, 2, 1.6)
    ridge = 1 - np.abs(noise(s.h, 2.2, 3) * 2 - 1)
    weave = 0.5 + 0.25 * np.sin(s.x * np.pi / 2) + 0.25 * np.sin(s.y * np.pi / 2)
    s.height += folds * 9 + ridge ** 6 * 1.2 + weave * 0.35
    s.shade(0.70 + 0.22 * folds + 0.05 * ridge ** 6 + 0.05 * weave)
    hem = np.exp(-((s.y - 6) / 1.2) ** 2) + np.exp(-((s.y - s.h + 7) / 1.2) ** 2)
    s.shade(1 - 0.35 * hem * ((s.x % 8) < 5))
    s.rough[:] = 0.93
    return s


def rubber():
    s = Strip("rubber")
    s.color[:] = 0.62
    mid = np.abs(s.v - 0.5) * 2
    slant = (s.x + np.where(s.v > 0.5, s.y, s.h - s.y) * 0.9) % 32
    block = np.clip(np.minimum(slant, 32 - slant) - 4, 0, 2) / 2 * (np.abs(mid - 0.35) > 0.06)
    s.height += block * 2.4
    s.shade(0.55 + 0.45 * block)
    s.shade(0.9 + 0.2 * noise(s.h, 1.6, 2))
    s.rough[:] = 0.9
    return s


def stone():
    s = Strip("stone")
    pits = np.clip((noise(s.h, 0.9, 14) - 0.93) * 16, 0, 1)
    s.shade(0.82 + 0.24 * noise(s.h, 1.4, 2))
    s.shade(1 - 0.35 * pits)
    s.height += noise(s.h, 1.2, 4) * 1.6 - pits * 1.6
    s.rough[:] = 0.93
    return s


def coil():
    s = Strip("coil")
    wave = np.abs(np.sin((s.y + s.x * 8 / N) / 8 * np.pi))
    s.height += wave * 3.0
    s.shade(0.35 + 0.65 * wave ** 0.6)
    s.shade(0.92 + 0.16 * noise(s.h, 1.2, 4))
    s.rough[:] = 0.7
    return s


def vents():
    s = Strip("vents")
    edge = np.minimum(s.v, 1 - s.v) * s.h
    inside = (edge > 7) & ((s.x + 8) % 128 > 16)
    slat = (s.y % 10) / 10
    s.height += np.where(inside, slat * 2.6 - 1.6, 0)
    s.shade(np.where(inside, 0.22 + 0.78 * np.clip(slat * 1.5 - 0.25, 0, 1), 1.0))
    worn(s, 0.4)
    return s


def hazard():
    s = Strip("hazard")
    turn = ((s.x + s.y) % 32) / 32
    mask = np.clip((np.abs(turn - 0.5) - 0.25) * 32, 0, 1)
    s.color[:] = (0.80, 0.62, 0.16)
    s.blend((0.13, 0.13, 0.13), 1 - mask)
    worn(s, 0.7, (0.5, 0.48, 0.45))
    return s


def labels():
    s = Strip("labels")
    image = Image.new("RGB", (N * 4, s.h * 4), (204, 204, 204))
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype(sys.argv[2], 132) if len(sys.argv) > 2 else ImageFont.load_default(132)
    ink = (34, 34, 36)

    def box(k):
        return k * 512, 0, k * 512 + 511, s.h * 4 - 1

    def text(k, words, size, color, dy=0):
        used = font.font_variant(size=size)
        x0, y0, x1, y1 = box(k)
        draw.text(((x0 + x1) / 2, (y0 + y1) / 2 + dy), words, font=used, fill=color, anchor="mm")

    for k, name in enumerate(LABELS):
        x0, y0, x1, y1 = box(k)
        cx = (x0 + x1) / 2
        if name == "warning":
            draw.rectangle(box(k), fill=(196, 158, 44))
            draw.polygon([(cx, 26), (cx - 116, 226), (cx + 116, 226)], fill=ink)
            draw.polygon([(cx, 66), (cx - 82, 206), (cx + 82, 206)], fill=(196, 158, 44))
            draw.rectangle((cx - 9, 104, cx + 9, 166), fill=ink)
            draw.rectangle((cx - 9, 178, cx + 9, 196), fill=ink)
        elif name == "volt":
            draw.rectangle(box(k), fill=(196, 158, 44))
            draw.polygon([(cx + 30, 20), (cx - 60, 140), (cx - 6, 140), (cx - 30, 236), (cx + 66, 104),
                          (cx + 10, 104)], fill=ink)
        elif name == "up":
            draw.rectangle(box(k), fill=(206, 200, 186))
            for side in (-90, 90):
                draw.polygon([(cx + side, 24), (cx + side - 60, 104), (cx + side + 60, 104)], fill=ink)
                draw.rectangle((cx + side - 20, 104, cx + side + 20, 196), fill=ink)
            draw.rectangle((cx - 160, 212, cx + 160, 230), fill=ink)
        elif name == "number":
            draw.rectangle(box(k), fill=(204, 204, 204))
            text(k, "07", 230, (70, 70, 74))
        elif name == "flammable":
            draw.rectangle(box(k), fill=(204, 204, 204))
            draw.polygon([(cx, 8), (cx + 120, 128), (cx, 248), (cx - 120, 128)], fill=(156, 80, 62))
            draw.polygon([(cx, 50), (cx + 44, 130), (cx + 28, 180), (cx - 28, 180), (cx - 44, 130)],
                         fill=(226, 220, 208))
        elif name == "stripe":
            draw.rectangle(box(k), fill=(214, 214, 210))
            for bar in range(-1, 6):
                draw.polygon([(x0 + bar * 128, 256), (x0 + bar * 128 + 64, 256),
                              (x0 + bar * 128 + 192, 0), (x0 + bar * 128 + 128, 0)], fill=(158, 86, 68))
        elif name == "panel":
            draw.rectangle(box(k), fill=(120, 122, 124))
            for row in range(2):
                for col in range(5):
                    at = (x0 + 56 + col * 84, 44 + row * 96)
                    draw.ellipse((at[0], at[1], at[0] + 52, at[1] + 52), fill=ink)
                    lamp = [(150, 60, 48), (86, 132, 84), (190, 160, 70)][(row + col) % 3]
                    draw.ellipse((at[0] + 9, at[1] + 9, at[0] + 43, at[1] + 43), fill=lamp)
    small = np.asarray(image.resize((N, s.h), Image.LANCZOS)) / 255.0
    s.color[:] = small
    # 가장자리의 닳은 흔적.
    s.shade(0.86 + 0.2 * noise(s.h, 1.5, 2))
    s.blend((0.55, 0.53, 0.5), np.clip((noise(s.h, 1.2, 8) - 0.93) * 18, 0, 1) * 0.6)
    return s


color = np.zeros((N, N, 3))
height = np.zeros((N, N))
rough = np.zeros((N, N))
for name, make in {
    "plain": plain, "panel": panel, "ribs": ribs, "board": board, "raw": raw, "canvas": canvas,
    "rubber": rubber, "stone": stone, "coil": coil, "vents": vents, "hazard": hazard, "labels": labels,
}.items():
    s = make()
    color[s.top:s.bottom], height[s.top:s.bottom], rough[s.top:s.bottom] = s.color, s.height, s.rough
height = gaussian_filter(height, 0.6, mode=("nearest", "wrap"))
slope_x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
slope_y = np.gradient(height, axis=0)
for top, bottom in STRIPS.values():  # 띠 사이의 높이 차이는 기울기가 아니다
    slope_y[top:top + 2] = 0
    slope_y[bottom - 2:bottom] = 0
length = np.sqrt(slope_x ** 2 + slope_y ** 2 + 1)
normal = np.stack([-slope_x / length, slope_y / length], -1) * 0.5 + 0.5
Image.fromarray((np.clip(color, 0, 1) * 255).astype(np.uint8)).save(sys.argv[1] + "_diff.jpg", quality=88)
packed = np.concatenate([normal, np.clip(rough, 0.05, 1)[..., None]], -1)
Image.fromarray((packed * 255).astype(np.uint8)).save(sys.argv[1] + "_nrm.jpg", quality=88, subsampling=0)
