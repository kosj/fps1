"""총의 텍스처를 칠한다(gunkit.texture가 부른다). 구운 지도(자리, 재질 번호, 모서리, 가림, 노멀)를 받아
색, ORM(가림·거칠기·쇠), 노멀 그림을 돌려준다. 블렌더 없이 numpy만 쓰므로 몇 초면 다시 칠한다.

무엇을 나누어 보이게 하나
- 재질: 알루미늄(metal, 무광 아노다이징), 총열과 작은 부품의 쇠(steel, 매끈하고 짙다), 폴리머(쇠 아님, 오돌토돌).
  밝기와 거칠기가 서로 다르고, 부품마다 톤이 조금씩 다르다(PART_TONE).
- 닳은 자리: 튀어나온 모서리에만, 잡음으로 끊긴 또렷한 조각으로. 넓은 얼룩은 거의 없다(CLOUD).
- 각인: gunkit의 label()이 붙인 얇은 판에 글자를 찍는다. 판의 UV는 크게 잡아 작은 글자도 읽힌다.
- 스스로 보이는 조준점(mark, fiber): 거칠기 0으로 적어 두면 셰이더(gun.gdshaderinc)가 물들이지 않고
  그늘에서도 보이게 그린다. 그래서 다른 재질의 거칠기는 ROUGH_FLOOR보다 낮지 않다.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/ui/fonts")
ROUGH_FLOOR = 0.2
## 넓은 얼룩의 세기(색에 곱하는 폭)와 부품마다 다른 톤의 폭.
CLOUD = 0.05
PART_TONE = 0.26
## 재질: 색(선형), 쇠(0 또는 1에 가깝게: 셰이더가 물들일 색을 고른다), 거칠기, 닳은 색, 닳는 정도, 닳은 거칠기.
LOOK = {
    "metal": ((0.135, 0.139, 0.147), 0.80, 0.50, (0.56, 0.565, 0.58), 0.85, 0.34),
    "steel": ((0.30, 0.31, 0.33), 1.0, 0.33, (0.72, 0.72, 0.74), 0.55, 0.24),
    "barrel": ((0.088, 0.091, 0.098), 1.0, 0.30, (0.50, 0.51, 0.53), 0.60, 0.24),
    "polymer": ((0.066, 0.067, 0.069), 0.0, 0.66, (0.135, 0.135, 0.135), 0.55, 0.48),
    "frame": ((0.205, 0.208, 0.212), 0.0, 0.62, (0.34, 0.34, 0.345), 0.60, 0.46),
    "rubber": ((0.021, 0.021, 0.021), 0.0, 0.92, (0.07, 0.07, 0.07), 0.3, 0.8),
    "olive": ((0.165, 0.198, 0.112), 0.0, 0.70, (0.37, 0.385, 0.30), 0.75, 0.50),
    "tan": ((0.43, 0.345, 0.222), 0.0, 0.70, (0.66, 0.58, 0.45), 0.75, 0.50),
    "glass": ((0.02, 0.05, 0.08), 0.6, 0.22, (0.02, 0.05, 0.08), 0.0, 0.22),
    "brass": ((0.72, 0.52, 0.19), 1.0, 0.30, (0.9, 0.75, 0.4), 0.4, 0.24),
    "copper": ((0.62, 0.30, 0.17), 1.0, 0.35, (0.8, 0.5, 0.35), 0.3, 0.28),
    "grip": ((0.050, 0.051, 0.053), 0.0, 0.78, (0.12, 0.12, 0.12), 0.45, 0.55),
    "knurl": ((0.25, 0.256, 0.27), 1.0, 0.42, (0.75, 0.75, 0.77), 0.7, 0.28),
    "shell": ((0.34, 0.034, 0.030), 0.0, 0.42, (0.5, 0.2, 0.18), 0.4, 0.4),
    "can": ((0.070, 0.072, 0.075), 0.35, 0.74, (0.42, 0.42, 0.43), 0.6, 0.45),
    "optic": ((0.092, 0.096, 0.102), 0.70, 0.52, (0.5, 0.5, 0.52), 0.35, 0.36),
    "wood": ((0.21, 0.088, 0.036), 0.0, 0.40, (0.38, 0.21, 0.10), 0.5, 0.36),
    "mark": ((0.92, 0.92, 0.86), 0.0, 0.0, (0.9, 0.9, 0.85), 0.0, 0.0),
    "fiber": ((0.10, 0.90, 0.16), 0.0, 0.0, (0.1, 0.9, 0.16), 0.0, 0.0),
}
NAMES = list(LOOK)
GLOWING = ("mark", "fiber")
SMOOTH = (*GLOWING, "glass")
## 각인의 색: 레이저로 태운 옅은 회색, 흰 글자, 안전(흰)·발사(빨강) 표시.
INK = {"etch": ((0.62, 0.62, 0.61), 0.62), "white": ((0.80, 0.80, 0.77), 0.85),
       "red": ((0.72, 0.06, 0.04), 0.9), "dark": ((0.012, 0.012, 0.012), 0.75)}


def lattice(points, seed):
    """3D 값 잡음(0~1)."""
    cell = np.floor(points).astype(np.int64)
    t = points - cell
    t = t * t * (3.0 - 2.0 * t)
    out = np.zeros(len(points), np.float32)
    for corner in range(8):
        step = np.array([corner & 1, corner >> 1 & 1, corner >> 2 & 1])
        at = cell + step
        key = (at[:, 0] * 73856093 ^ at[:, 1] * 19349663 ^ at[:, 2] * 83492791 ^ seed * 2654435761)
        key = (key ^ (key >> 13)) * 1274126177 & 0x7FFFFFFF
        key = (key ^ (key >> 16)) & 0xFFFF
        out += (np.prod(np.where(step == 1, t, 1.0 - t), axis=1) * key / 65535.0).astype(np.float32)
    return out


def fbm(points, frequency, seed, octaves=3, gain=0.5):
    total, weight, amount = np.zeros(len(points), np.float32), 0.0, 1.0
    for octave in range(octaves):
        total += amount * lattice(points * frequency * 2.0 ** octave + octave * 7.3, seed + octave)
        weight += amount
        amount *= gain
    return total / weight


def ramp(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def text_mask(label):
    """각인 하나의 그림(0~1). 한 칸은 0.05 mm. "[S]"처럼 대괄호로 시작하는 것은 작은 그림이다."""
    wide, high = (int(round(side / 0.00005)) for side in label["size"])
    picture = Image.new("L", (wide, high))
    draw = ImageDraw.Draw(picture)
    text = label["text"]
    if text == "[bullet]":
        # 탄 한 발: 조정간의 발사 자리 표시.
        draw.rounded_rectangle((wide * 0.04, high * 0.2, wide * 0.62, high * 0.8), high * 0.08, 255)
        draw.pieslice((wide * 0.34, high * 0.2, wide * 0.98, high * 0.8), -90, 90, 255)
    elif text == "[bars]":
        # 바코드.
        rng = np.random.default_rng(len(label["ink"]) + wide)
        at = 0
        while at < wide:
            thick = int(rng.choice([4, 6, 10]))
            draw.rectangle((at, 0, at + thick - 1, high), 255)
            at += thick + int(rng.choice([4, 6, 9]))
    elif text == "[ring]":
        draw.ellipse((4, 4, wide - 5, high - 5), outline=255, width=max(high // 9, 3))
    else:
        rows = text.split("\n")
        face = "Anton-Regular.ttf" if label["bold"] else "RobotoCondensed-Bold.ttf"
        size = int(high / len(rows))
        font = ImageFont.truetype(os.path.join(FONTS, face), size)
        # 줄마다 판의 폭과 높이에 맞춰 줄이거나 늘린다.
        for index, row in enumerate(rows):
            box = font.getbbox(row)
            strip = Image.new("L", (max(box[2] - box[0], 1), max(box[3] - box[1], 1)))
            ImageDraw.Draw(strip).text((-box[0], -box[1]), row, 255, font)
            tall = int(size * 0.80)
            fitted = min(int(strip.width * tall / strip.height), wide)
            strip = strip.resize((max(fitted, 1), max(tall, 1)), Image.LANCZOS)
            picture.paste(strip, (0, int(index * size + size * 0.1)))
    return np.asarray(picture, np.float32) / 255.0


def stamp(labels, tag, place):
    """화소마다 [글자가 덮은 정도, 글자 번호]. tag는 각인 판의 번호(0은 없음)."""
    cover = np.zeros(len(tag), np.float32)
    for number, label in enumerate(labels, 1):
        mine = np.nonzero(tag == number)[0]
        if len(mine) == 0:
            continue
        mask = text_mask(label)
        # 글자의 가로가 +u, 위가 +v.
        offset = place[mine] - np.array(label["corner"], np.float32)
        u = offset @ np.array(label["right"], np.float32) / label["size"][0]
        v = 1.0 - offset @ np.array(label["up"], np.float32) / label["size"][1]
        at = np.stack([v * mask.shape[0] - 0.5, u * mask.shape[1] - 0.5])
        cover[mine] = ndimage.map_coordinates(ndimage.gaussian_filter(mask, 1.6), at, order=1,
                                              mode="constant")
    return cover


def slope(height, inside, texels):
    """화소 높이(m)를 접선 공간의 기울기로. texels는 화소 하나의 크기(m)의 역수. 조각의 가장자리는 0."""
    filled = np.where(inside, height, 0.0)
    solid = ndimage.binary_erosion(inside, iterations=2)
    across = np.where(solid, ndimage.sobel(filled, axis=1) / 8.0, 0.0) * texels
    down = np.where(solid, ndimage.sobel(filled, axis=0) / 8.0, 0.0) * texels
    return -across, down


def paint(maps, labels, size):
    """maps: place, tag(R 재질, G 톤, B 각인), edge, shade, normal은 (H, W, 4), texels는 (H, W). 위가 0행."""
    inside = maps["place"][:, :, 3] > 0.5
    place = maps["place"][inside][:, :3]
    tag = maps["tag"][inside]
    kind = np.rint(tag[:, 0] * 64.0).astype(int)
    tone = tag[:, 1]
    number = np.rint(tag[:, 2] * 64.0).astype(int)
    edge_map = _calm(maps["edge"][:, :, 0], inside, 0.7)
    shade_map = _calm(maps["shade"][:, :, 0], inside, 1.6)
    edge, shade = edge_map[inside], shade_map[inside]
    texels = maps["texels"][inside]

    count = len(place)
    color, wear_color = np.empty((count, 3), np.float32), np.empty((count, 3), np.float32)
    metal, rough = np.empty(count, np.float32), np.empty(count, np.float32)
    amount, worn_rough = np.empty(count, np.float32), np.empty(count, np.float32)
    for index, name in enumerate(NAMES):
        mine = kind == index
        if mine.any():
            base, steel, matte, bright, wears, slick = LOOK[name]
            color[mine], metal[mine], rough[mine] = base, steel, matte
            wear_color[mine], amount[mine], worn_rough[mine] = bright, wears, slick
    is_metal = metal > 0.5
    plain = np.isin(kind, [NAMES.index(name) for name in SMOOTH])

    cloud = fbm(place, 16.0, 3, 3) - 0.5
    fine = fbm(place, 260.0, 17, 2) - 0.5
    color *= (1.0 + PART_TONE * (tone - 0.5) * ~plain)[:, None]
    color *= (1.0 + 2.0 * CLOUD * cloud * ~plain)[:, None]
    # 폴리머에는 잔 점이 비치고, 쇠에는 총열 방향의 아주 옅은 가공 결이 있다.
    grain = fbm(place * np.array([1.0, 0.035, 1.0]), 900.0, 23, 2) - 0.5
    color *= (1.0 + np.where(is_metal, 0.10 * grain, 0.16 * fine) * ~plain)[:, None]
    rough += np.where(is_metal, 0.10 * grain + 0.05 * cloud, 0.07 * fine) * ~plain

    # 닳은 모서리: 튀어나온 곳(가려지지 않은 모서리)만, 잡음이 넘은 자리만 또렷하게.
    open_edge = edge * ramp(0.42, 0.66, shade)
    chips = fbm(place, 210.0, 31, 3)
    patchy = fbm(place, 34.0, 41, 2)
    worn = ramp(0.0, 0.12, open_edge * (0.62 + 1.3 * (patchy - 0.5)) + (chips - 0.5) * 0.60 - 0.60)
    worn *= amount
    # 모서리 전체는 아주 조금만 밝다(빛을 받는 선).
    color *= (1.0 + 0.22 * open_edge * ~plain)[:, None]
    # 긁힌 자국: 쇠의 넓은 면에 드문드문 가는 선.
    lines = np.abs(fbm(place @ _tilt(), 46.0, 53, 1) - 0.5)
    where = fbm(place, 28.0, 59, 2)
    scratch = ramp(0.006, 0.0, lines) * ramp(0.64, 0.72, where) * 0.35 * amount * is_metal
    worn = np.maximum(worn, scratch)
    color += (wear_color - color) * worn[:, None]
    rough += (worn_rough - rough) * worn

    # 틈의 때: 어둡고 거칠다.
    dirt = ramp(0.62, 0.18, shade) * ~plain
    color *= (1.0 - 0.45 * dirt)[:, None]
    color *= (0.55 + 0.45 * ramp(0.0, 0.8, shade))[:, None] ** (~plain)[:, None]
    rough += 0.14 * dirt

    ink = stamp(labels, number, place) if labels else np.zeros(count, np.float32)
    if labels:
        inks = np.zeros((count, 3), np.float32)
        strength = np.zeros(count, np.float32)
        for index, label in enumerate(labels, 1):
            mine = number == index
            inks[mine], strength[mine] = INK[label["ink"]]
        # 각인은 조금 지워졌다.
        ink = ink * strength * (0.82 + 0.36 * np.clip(patchy - 0.3, 0.0, 0.5))
        # 셰이더가 쇠와 플라스틱을 어둡게 누르므로(물들이는 색) 글자는 그만큼 밝게 적는다.
        color += (inks - color) * ink[:, None]
        rough += (0.55 - rough) * ink
    rough = np.where(plain, rough, np.clip(rough, ROUGH_FLOOR, 1.0))

    # 노멀: 둥글린 모서리(구운 것)에 재질의 결과 각인의 골을 더한다.
    grid = np.zeros(inside.shape, np.float32)
    height = _relief(place, kind) - 0.00005 * ink
    grid[inside] = height
    scale = np.zeros(inside.shape, np.float32)
    scale[inside] = texels
    across, down = slope(grid, inside, scale)
    normal = maps["normal"][:, :, :3] * 2.0 - 1.0
    # 다른 부품 속에 묻힌 면은 구운 노멀이 뒤집혀 있다. 평평하게 둔다.
    normal[normal[:, :, 2] < 0.15] = (0.0, 0.0, 1.0)
    normal[:, :, 0] += np.clip(across, -0.7, 0.7)
    normal[:, :, 1] += np.clip(down, -0.7, 0.7)
    normal /= np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-6)

    orm = np.stack([0.15 + 0.85 * np.clip(shade * 1.12, 0.0, 1.0), rough, metal], axis=1)
    return {
        "albedo": finish(np.clip(color, 0.0, 1.0), inside, size, gamma=True),
        "orm": finish(orm, inside, size),
        "normal": finish((normal * 0.5 + 0.5)[inside], inside, size, normal=True),
    }


def _tilt():
    """긁힌 선이 총을 비스듬히 지나가게 기운 좌표."""
    a, b = 0.55, 0.35
    turn = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    lean = np.array([[np.cos(b), -np.sin(b), 0], [np.sin(b), np.cos(b), 0], [0, 0, 1]])
    return (turn @ lean) * np.array([1.0, 0.16, 1.0])


def _relief(place, kind):
    """재질의 결(m). 한 화소가 0.4 mm쯤이라 그보다 잔 결은 셰이더의 알갱이가 맡는다."""
    height = np.zeros(len(place), np.float32)
    grip = kind == NAMES.index("grip")
    if grip.any():
        # 점각: 2 mm 간격으로 어긋난 둥근 돌기.
        at = place[grip] / 0.0019
        row = np.floor(at[:, 2])
        dots = np.stack([(at[:, 1] + 0.5 * (row % 2)) % 1.0 - 0.5, at[:, 2] % 1.0 - 0.5], axis=1)
        height[grip] = 0.00022 * np.clip(1.0 - np.hypot(dots[:, 0], dots[:, 1]) / 0.42, 0.0, 1.0) ** 0.6
    knurl = kind == NAMES.index("knurl")
    if knurl.any():
        at = place[knurl] * 2.0 * np.pi / 0.0021
        a = np.abs(np.sin(at[:, 1] + at[:, 2] + at[:, 0]))
        b = np.abs(np.sin(at[:, 1] - at[:, 2] - at[:, 0]))
        height[knurl] = 0.00022 * np.minimum(a, b)
    wood = kind == NAMES.index("wood")
    if wood.any():
        height[wood] = 0.00012 * fbm(place[wood] * np.array([1.0, 1.0, 0.12]), 700.0, 71, 2)
    skin = np.isin(kind, [NAMES.index(name) for name in ("polymer", "frame", "olive", "tan")])
    if skin.any():
        height[skin] = 0.00005 * fbm(place[skin], 620.0, 77, 2)
    return height


def _calm(values, inside, sigma):
    """구운 표본의 흔들림을 조각 안에서만 고른다."""
    weight = ndimage.gaussian_filter(inside.astype(np.float32), sigma)
    return ndimage.gaussian_filter(np.where(inside, values, 0.0).astype(np.float32), sigma) \
        / np.maximum(weight, 1e-4)


def finish(values, inside, size, gamma=False, normal=False):
    """빈 곳을 가장 가까운 점으로 채우고(밉맵에 테가 생기지 않는다) 줄인다."""
    full = np.zeros((*inside.shape, 3), np.float32)
    full[inside] = values
    nearest = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    full = full[nearest[0], nearest[1]]
    ratio = inside.shape[0] // size
    small = full.reshape(size, ratio, size, ratio, 3).mean(axis=(1, 3))
    if normal:
        way = small * 2.0 - 1.0
        small = way / np.maximum(np.linalg.norm(way, axis=2, keepdims=True), 1e-6) * 0.5 + 0.5
    if gamma:
        small = np.where(small <= 0.0031308, small * 12.92,
                         1.055 * np.maximum(small, 0.0031308) ** (1.0 / 2.4) - 0.055)
    return (np.clip(small, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
