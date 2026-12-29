"""총의 텍스처를 칠한다(gunkit.texture가 부른다). 구운 지도(자리, 법선, 재질 번호, 모서리, 가림, 노멀)를 받아
색, ORM(가림·거칠기·쇠), 노멀 그림을 돌려준다. 블렌더 없이 numpy만 쓰므로 몇 초면 다시 칠한다.

서브스턴스 페인터의 스마트 마스크처럼, 지도에서 까닭이 있는 가리개를 만들어 층을 차례로 얹는다(paint).
1. 재질(LOOK): 양극산화 알루미늄, 인산염 피막을 입힌 쇠, 질화 총열, 유리섬유 폴리머, 고무, 기름 먹인 호두나무.
   부품마다 톤과 거칠기가 조금씩 다르다. 총마다 다른 색은 Gun.looks에 적는다.
2. 찍은 모양(gun_stamps): 나사, 핀, 이음선, 파낸 자리, 미끄럼 홈.
3. 닳음: 튀어나온 모서리에서, 손·멜빵·노리쇠가 스치는 자리(zones의 rub)일수록 넓게 맨쇠가 드러난다.
4. 그을음과 열: 총구·배출구·가스 구멍 둘레가 검고(soot), 총구 쪽 총열에 담금질 색이 돈다(heat).
5. 틈의 기름때, 위를 보는 면과 구석의 먼지, 거칠기에만 보이는 손자국과 긁힌 자국.
6. 각인: gunkit의 label()이 붙인 얇은 판에 글자를 찍는다. 판의 UV는 크게 잡아 작은 글자도 읽힌다.
스스로 보이는 조준점(mark, fiber)은 거칠기 0으로 적어 두면 셰이더(gun.gdshaderinc)가 그늘에서도 보이게 그린다.
그래서 다른 재질의 거칠기는 ROUGH_FLOOR보다 낮지 않다.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

import gun_stamps

FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/ui/fonts")
ROUGH_FLOOR = 0.2
## 부품마다 다른 톤의 폭(밝기에 곱한다)과 거칠기의 폭.
PART_TONE, PART_MATTE = 0.22, 0.07
## 재질: 색(선형), 금속, 거칠기, 드러난 속의 색, 닳는 정도, 닳은 거칠기.
LOOK = {
    # 하드 아노다이징 7075: 짙은 먹색, 거의 비추지 않는 무광.
    "metal": ((0.088, 0.087, 0.088), 0.78, 0.46, (0.50, 0.50, 0.515), 0.90, 0.30),
    # 흑착색한 작은 부품(핀, 레버, 노리쇠).
    "steel": ((0.165, 0.163, 0.160), 0.95, 0.35, (0.56, 0.55, 0.54), 0.80, 0.23),
    # 인산염 피막(파커라이징): 푸르스름한 회색, 까슬까슬하다.
    "park": ((0.118, 0.121, 0.114), 0.62, 0.58, (0.47, 0.465, 0.455), 0.90, 0.32),
    # 질화 총열: 검고 매끈하다.
    "barrel": ((0.074, 0.073, 0.075), 0.90, 0.30, (0.46, 0.46, 0.47), 0.45, 0.25),
    # 청색 산화(블루잉): 산탄총과 리볼버의 깊은 검푸른 쇠.
    "blued": ((0.086, 0.088, 0.096), 0.88, 0.28, (0.52, 0.51, 0.50), 0.85, 0.22),
    # 다른 색으로 입힌 알루미늄(세라코트). 총마다 looks가 색을 바꾼다.
    "frame": ((0.150, 0.137, 0.118), 0.30, 0.55, (0.40, 0.395, 0.39), 0.80, 0.34),
    "polymer": ((0.030, 0.030, 0.031), 0.0, 0.62, (0.070, 0.070, 0.072), 0.60, 0.40),
    "rubber": ((0.014, 0.014, 0.0145), 0.0, 0.88, (0.035, 0.035, 0.035), 0.4, 0.70),
    "olive": ((0.078, 0.086, 0.046), 0.0, 0.66, (0.165, 0.165, 0.115), 0.75, 0.46),
    "tan": ((0.245, 0.180, 0.108), 0.0, 0.66, (0.40, 0.33, 0.235), 0.75, 0.46),
    "glass": ((0.010, 0.022, 0.034), 0.0, 0.21, (0.02, 0.05, 0.08), 0.0, 0.21),
    "brass": ((0.60, 0.40, 0.155), 1.0, 0.33, (0.78, 0.60, 0.30), 0.5, 0.22),
    "copper": ((0.52, 0.245, 0.135), 1.0, 0.36, (0.70, 0.42, 0.28), 0.4, 0.26),
    "grip": ((0.019, 0.0195, 0.0205), 0.0, 0.74, (0.060, 0.060, 0.061), 0.55, 0.46),
    "knurl": ((0.105, 0.106, 0.110), 0.95, 0.42, (0.58, 0.58, 0.57), 0.9, 0.25),
    "shell": ((0.120, 0.0115, 0.0098), 0.0, 0.36, (0.40, 0.12, 0.10), 0.5, 0.34),
    "can": ((0.040, 0.041, 0.044), 0.25, 0.70, (0.36, 0.36, 0.365), 0.8, 0.40),
    "optic": ((0.038, 0.039, 0.042), 0.55, 0.54, (0.42, 0.42, 0.43), 0.6, 0.33),
    "wood": ((0.085, 0.037, 0.017), 0.0, 0.36, (0.19, 0.100, 0.050), 0.5, 0.42),
    "mark": ((0.92, 0.92, 0.86), 0.0, 0.0, (0.9, 0.9, 0.85), 0.0, 0.0),
    "fiber": ((0.10, 0.90, 0.16), 0.0, 0.0, (0.1, 0.9, 0.16), 0.0, 0.0),
    # 가늠쇠의 붉은 섬유.
    "ember": ((0.92, 0.13, 0.05), 0.0, 0.0, (0.9, 0.1, 0.05), 0.0, 0.0),
}
NAMES = list(LOOK)
GLOWING = ("mark", "fiber", "ember")
SMOOTH = (*GLOWING, "glass")
## 각인의 색: 레이저로 태운 옅은 회색, 흰 글자, 안전(흰)·발사(빨강) 표시.
INK = {"etch": ((0.33, 0.33, 0.325), 0.62), "white": ((0.62, 0.62, 0.59), 0.86),
       "red": ((0.52, 0.035, 0.022), 0.9), "dark": ((0.010, 0.010, 0.010), 0.75)}
## 플라스틱 재질(가운데 접합선이 있고, 닳아도 쇠가 나오지 않는다)과 오돌토돌한 겉.
MOULDED = ("polymer", "olive", "tan", "grip", "rubber")
SKINNED = ("polymer", "olive", "tan")
DUST = np.array([0.215, 0.180, 0.135], np.float32)
GRIME = np.array([0.012, 0.0105, 0.009], np.float32)
SOOT = np.array([0.013, 0.012, 0.0115], np.float32)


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


def falloff(zones, kind, place, base=0.0):
    """그 종류의 자리(zones)가 화소마다 미치는 정도. at은 가운데(None인 축은 재지 않는다), r은 닿는 거리(m)."""
    total = np.full(len(place), base, np.float32)
    for zone in zones:
        if zone["kind"] != kind:
            continue
        away = np.zeros(len(place), np.float32)
        for axis, middle in enumerate(zone["at"]):
            if middle is not None:
                away += (place[:, axis] - middle) ** 2
        near = np.clip(1.0 - np.sqrt(away) / zone["r"], 0.0, 1.0)
        near = near * near * (3.0 - 2.0 * near) * zone.get("k", 1.0)
        total = np.maximum(total, near)
    return total


def paint(maps, spec, size):
    """maps: place, tag(R 재질, G 톤, B 각인), facing, edge, shade, normal은 (H, W, 4), texels는 (H, W). 위가 0행.
    spec은 gunkit.Gun이 모은 것: labels(각인), stamps(찍을 모양), zones(닳음·그을음 자리), looks(총마다 다른 색)."""
    labels, zones = spec["labels"], spec["zones"]
    inside = maps["place"][:, :, 3] > 0.5
    place = maps["place"][inside][:, :3]
    facing = maps["facing"][inside][:, :3]
    tag = maps["tag"][inside]
    kind = np.rint(tag[:, 0] * 64.0).astype(int)
    tone = tag[:, 1]
    number = np.rint(tag[:, 2] * 64.0).astype(int)
    edge = _calm(maps["edge"][:, :, 0], inside, 0.7)[inside]
    shade = _calm(maps["shade"][:, :, 0], inside, 1.6)[inside]
    texels = maps["texels"][inside]
    # 각인 판과 스스로 보이는 점에는 아무것도 찍지 않는다.
    sheet = gun_stamps.apply(spec["stamps"], place, np.where((number > 0)[:, None], 0.0, facing), NAMES)
    kind = np.where(sheet.kind >= 0, sheet.kind, kind)

    count = len(place)
    color, inner = np.empty((count, 3), np.float32), np.empty((count, 3), np.float32)
    metal, rough = np.empty(count, np.float32), np.empty(count, np.float32)
    amount, slick = np.empty(count, np.float32), np.empty(count, np.float32)
    looks = {name: {**dict(zip(("color", "metal", "rough", "inner", "wears", "slick"), look)),
                    **spec["looks"].get(name, {})} for name, look in LOOK.items()}
    for index, name in enumerate(NAMES):
        mine = kind == index
        if mine.any():
            look = looks[name]
            color[mine], metal[mine], rough[mine] = look["color"], look["metal"], look["rough"]
            inner[mine], amount[mine], slick[mine] = look["inner"], look["wears"], look["slick"]
    plain = np.isin(kind, [NAMES.index(name) for name in SMOOTH])
    moulded = np.isin(kind, [NAMES.index(name) for name in MOULDED])
    wooden = kind == NAMES.index("wood")
    coated = ~(plain | moulded | wooden)
    open_air = ramp(0.36, 0.62, shade)

    # 큰, 중간, 잔 무늬. 같은 무늬를 여러 층이 다른 문턱으로 쓴다.
    large, middle = fbm(place, 13.0, 3, 3) - 0.5, fbm(place, 47.0, 41, 3) - 0.5
    small = fbm(place, 210.0, 31, 3) - 0.5
    color *= (1.0 + PART_TONE * (tone - 0.5) * ~plain)[:, None]
    rough += PART_MATTE * ((tone * 7.31) % 1.0 - 0.5) * 2.0 * ~plain
    color *= (1.0 + (0.22 * large + 0.12 * middle) * ~plain)[:, None]
    # 피막의 색은 자리마다 조금 따뜻하고 조금 차다.
    drift = np.clip(large * 0.16, -0.05, 0.05) * coated
    color *= np.stack([1.0 + drift, np.ones(count), 1.0 - drift], axis=1)
    if wooden.any():
        color[wooden], rough[wooden], pores = _wood(place[wooden], spec.get("grain", {}))
    # 손이 닿아 기름이 배고 매끈해진 얼룩. 색은 그대로고 거칠기만 다르다.
    smudge = ramp(0.02, 0.20, middle + 0.5 * large)
    rough += (-0.10 * smudge + 0.10 * large + 0.06 * small) * ~plain

    # 닳음: 튀어나온 모서리에서 시작하고, 스치는 자리일수록 넓다.
    rub = falloff(zones, "rub", place, 0.22) * ~plain
    ridge = edge * ramp(0.42, 0.66, shade)
    hold = np.where(moulded, 0.90, 0.80) - 0.44 * rub
    worn = ramp(0.0, 0.13, ridge * (0.66 + 1.1 * middle) + small * 0.62 - hold + 0.10)
    # 많이 스치는 자리는 넓은 면도 잔 점으로 벗겨지고 문질러져 매끈해진다(큰 얼룩으로 벗겨지지는 않는다).
    fleck = fbm(place, 820.0, 61, 2) - 0.5
    polish = ramp(0.45, 1.0, rub) * open_air
    worn = np.maximum(worn, ramp(0.0, 0.10, fleck + 0.30 * small + 0.42 * (rub - 1.0) - 0.15) * 0.50 * coated)
    rough -= 0.13 * polish * coated
    worn = np.maximum(worn, 0.8 * ramp(0.28, 0.90, sheet.bare + 0.42 * small + 0.3 * rub) * (sheet.bare > 0.02))
    # 긁힌 자국: 비스듬한 가는 선. 대개 거칠기에만 보이고, 스치는 자리에서는 속이 드러난다.
    lines = np.abs(fbm(place @ _tilt(), 46.0, 53, 1) - 0.5)
    other = np.abs(fbm(place @ _tilt(-0.9, 0.8), 58.0, 57, 1) - 0.5)
    mark = np.maximum(ramp(0.0065, 0.0, lines) * ramp(0.02, 0.12, middle),
                      ramp(0.005, 0.0, other) * ramp(0.05, 0.14, large))
    rough -= 0.13 * mark * ~plain
    worn = np.maximum(worn, mark * ramp(0.30, 0.8, rub) * 0.7 * coated)
    worn *= amount
    # 벗겨지기 전의 모서리: 피막이 얇아져 조금 밝고 매끈하다.
    thin = np.clip(ridge * (0.55 + 0.7 * rub) + 0.35 * np.maximum(rub - 0.5, 0.0) * open_air, 0.0, 1.0) * ~plain
    color += (inner - color) * (np.where(coated, 0.17, 0.30) * thin)[:, None]
    rough -= 0.10 * thin
    color += (inner - color) * worn[:, None]
    metal = np.where(coated, metal + (1.0 - metal) * worn, metal)
    rough += (slick - rough) * worn

    # 총구 쪽 총열의 담금질 색: 볏짚색에서 자주색, 푸른색으로.
    heat = falloff(zones, "heat", place) * coated * (0.75 + 0.8 * middle)
    if heat.max() > 0.0:
        stops = np.array([[0.105, 0.074, 0.040], [0.085, 0.048, 0.062], [0.040, 0.052, 0.088]])
        at = np.clip(heat * 2.0, 0.0, 2.0)
        low = np.minimum(at.astype(int), 1)
        tint = stops[low] + (stops[low + 1] - stops[low]) * (at - low)[:, None]
        color += (tint - color) * (0.62 * ramp(0.05, 0.5, heat))[:, None]

    # 틈의 기름때: 어둡고, 쇠에서는 조금 번들거린다.
    crevice = np.maximum(ramp(0.60, 0.16, shade), sheet.dirt) * ~plain
    oily = np.clip(crevice * (0.80 + 0.8 * middle), 0.0, 1.0)
    color += (GRIME - color) * (0.72 * oily)[:, None]
    rough += (np.where(coated, 0.50, 0.80) - rough) * 0.6 * oily
    # 그을음: 총구, 배출구, 가스 구멍.
    soot = np.clip(falloff(zones, "soot", place) * (0.72 + 1.1 * middle + 0.5 * small), 0.0, 0.92) * ~plain
    color += (SOOT - color) * soot[:, None]
    rough += (0.86 - rough) * soot
    metal *= 1.0 - 0.75 * soot
    # 먼지: 위를 보는 면에 얇게, 닦이지 않는 구석과 홈에 짙게. 손이 닿는 자리에는 없다.
    upward = ramp(0.25, 0.95, facing[:, 2])
    corner = ramp(0.86, 0.50, shade) * ramp(0.10, 0.34, shade)
    dust = (0.10 * upward + 0.26 * corner + 0.16 * sheet.dirt) * ramp(-0.22, 0.25, large + 0.7 * middle + 0.3 * small)
    dust = np.clip(dust * (1.0 - 0.85 * ramp(0.25, 0.7, rub)) * (1.0 - soot), 0.0, 0.5) * ~plain
    dust *= spec["looks"].get("dust", 1.0)
    color += (DUST - color) * dust[:, None]
    rough += (0.86 - rough) * np.minimum(dust * 1.6, 1.0)
    metal *= 1.0 - np.minimum(dust * 1.4, 0.8)
    color *= (0.62 + 0.38 * ramp(0.0, 0.7, shade))[:, None] ** (~plain)[:, None]

    ink = stamp(labels, number, place) if labels else np.zeros(count, np.float32)
    if labels:
        inks = np.zeros((count, 3), np.float32)
        strength = np.zeros(count, np.float32)
        for index, label in enumerate(labels, 1):
            mine = number == index
            inks[mine], strength[mine] = INK[label["ink"]]
        # 각인은 조금 지워졌다: 모서리부터, 얼룩으로.
        ink = ink * strength * np.clip(1.0 - 1.5 * np.maximum(small + 0.4 * middle - 0.10, 0.0) * 4.0, 0.25, 1.0)
        color += (inks - color) * ink[:, None]
        rough += (0.62 - rough) * ink
        metal *= 1.0 - 0.8 * ink
    rough = np.where(plain, rough, np.clip(rough, ROUGH_FLOOR, 1.0))

    # 노멀: 둥글린 모서리(구운 것)에 재질의 결, 찍은 모양, 각인의 골, 벗겨진 피막의 두께를 더한다.
    grid = np.zeros(inside.shape, np.float32)
    height = _relief(place, facing, kind) + sheet.height - 0.00006 * ink - 0.000035 * worn * coated
    if wooden.any():
        height[wooden] -= 0.00007 * pores
    seam = np.exp(-(place[:, 0] / 0.00028) ** 2) * moulded * (np.abs(facing[:, 0]) < 0.3)
    height += 0.00007 * seam
    grid[inside] = height
    scale = np.zeros(inside.shape, np.float32)
    scale[inside] = texels
    across, down = slope(grid, inside, scale)
    normal = maps["normal"][:, :, :3] * 2.0 - 1.0
    # 다른 부품 속에 묻힌 면은 구운 노멀이 뒤집혀 있다. 평평하게 둔다.
    normal[normal[:, :, 2] < 0.15] = (0.0, 0.0, 1.0)
    normal[:, :, 0] += np.clip(across, -0.8, 0.8)
    normal[:, :, 1] += np.clip(down, -0.8, 0.8)
    normal /= np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-6)

    hollow = 1.0 - 0.45 * sheet.dirt
    orm = np.stack([(0.10 + 0.90 * np.clip(shade * 1.12, 0.0, 1.0)) * hollow, rough, metal], axis=1)
    return {
        "albedo": finish(np.clip(color, 0.0, 1.0), inside, size, gamma=True),
        "orm": finish(orm, inside, size),
        "normal": finish((normal * 0.5 + 0.5)[inside], inside, size, normal=True),
    }


def _wood(place, grain):
    """기름 먹인 호두나무: 총열 방향으로 켠 판의 [색, 거칠기, 물관]. 나이테는 비스듬히 누운 나무 줄기 둘레의
    원이라, 판을 둥글게 깎은 자리에서 물결무늬(결)가 저절로 나온다. grain의 axis는 줄기의 자리(x, z)와 기울기."""
    x0, z0, lean = grain.get("axis", (0.055, -0.21, 0.10))
    run, x, z = place[:, 1], place[:, 0], place[:, 2]
    if grain.get("upright"):
        # 권총 손잡이: 결이 손잡이를 따라 선다.
        run, z = place[:, 2], -place[:, 1]
    slow = np.stack([x, run * 0.30, z], axis=1)
    sway = 0.012 * (fbm(slow, 12.0, 81, 2) - 0.5) + 0.0022 * (fbm(slow, 60.0, 83, 2) - 0.5)
    away = np.hypot(x - x0 + 0.004 * np.sin(run * 14.0), z - z0 + lean * run) + sway
    ring = away / grain.get("ring", 0.0034)
    phase = ring % 1.0
    # 봄에 자란 데는 밝고, 늦가을에 자란 데는 좁고 짙다.
    late = ramp(0.45, 0.93, phase) * ramp(1.0, 0.95, phase)
    wide = fbm(place, 17.0, 87, 2)
    fibre = fbm(np.stack([x, run * 0.045, z], axis=1), 850.0, 89, 2) - 0.5
    pores = ramp(0.61, 0.72, fbm(np.stack([x, run * 0.060, z], axis=1), 960.0, 91, 2)) * (0.45 + 0.55 * (1.0 - late))
    light, dark = np.array([0.118, 0.054, 0.0245]), np.array([0.034, 0.0145, 0.0072])
    share = np.clip(0.30 + 0.60 * late + 0.55 * (wide - 0.5) + 0.30 * fibre, 0.0, 1.0)
    color = light + (dark - light) * share[:, None]
    # 이따금 검은 줄무늬(호두나무의 심재).
    streak = ramp(0.58, 0.74, fbm(np.stack([ring * 0.16, run * 0.5, ring * 0.0], axis=1), 1.0, 93, 2))
    color *= (1.0 - 0.40 * streak)[:, None]
    color *= (1.0 - 0.50 * pores)[:, None]
    rough = 0.37 + 0.18 * pores + 0.12 * (wide - 0.5)
    return color.astype(np.float32), rough.astype(np.float32), pores.astype(np.float32)


def _tilt(a=0.55, b=0.35):
    """긁힌 선이 총을 비스듬히 지나가게 기운 좌표."""
    turn = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    lean = np.array([[np.cos(b), -np.sin(b), 0], [np.sin(b), np.cos(b), 0], [0, 0, 1]])
    return (turn @ lean) * np.array([1.0, 0.16, 1.0])


def _flat(place, facing):
    """면이 보는 쪽의 두 축으로 편 좌표(m)."""
    way = np.abs(facing)
    side = (way[:, 0] >= way[:, 1]) & (way[:, 0] >= way[:, 2])
    top = ~side & (way[:, 2] > way[:, 1])
    return np.where(side[:, None], place[:, [1, 2]], np.where(top[:, None], place[:, [1, 0]], place[:, [0, 2]]))


def _stipple(at, pitch, seed):
    """흩뿌린 둥근 돌기(0~1): 칸마다 하나씩, 자리와 크기가 조금씩 다르다."""
    grid = at / pitch
    cell = np.floor(grid).astype(np.int64)
    best = np.zeros(len(at), np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            mine = cell + [dx, dy]
            key = (mine[:, 0] * 73856093 ^ mine[:, 1] * 19349663 ^ seed * 83492791) & 0x7FFFFFFF
            key = (key ^ (key >> 13)) * 1274126177 & 0x7FFFFFFF
            a, b, c = (key & 1023) / 1023.0, (key >> 10 & 1023) / 1023.0, (key >> 20 & 1023) / 1023.0
            away = np.hypot(grid[:, 0] - mine[:, 0] - 0.18 - 0.64 * a, grid[:, 1] - mine[:, 1] - 0.18 - 0.64 * b)
            best = np.maximum(best, np.clip(1.0 - away / (0.42 + 0.20 * c), 0.0, 1.0) * (0.7 + 0.3 * c))
    return best ** 0.7


def _relief(place, facing, kind):
    """재질의 결(m). 한 화소가 0.4 mm쯤이라 그보다 잔 결은 셰이더의 알갱이가 맡는다."""
    height = np.zeros(len(place), np.float32)

    def of(*names):
        return np.isin(kind, [NAMES.index(name) for name in names])

    grip = of("grip")
    if grip.any():
        # 손잡이의 점각: 달군 인두로 찍은 돌기.
        height[grip] = 0.00026 * _stipple(_flat(place[grip], facing[grip]), 0.00165, 5)
    knurl = of("knurl")
    if knurl.any():
        at = place[knurl] * 2.0 * np.pi / 0.0021
        a = np.abs(np.sin(at[:, 1] + at[:, 2] + at[:, 0]))
        b = np.abs(np.sin(at[:, 1] - at[:, 2] - at[:, 0]))
        height[knurl] = 0.00024 * np.minimum(a, b)
    skin = of(*SKINNED)
    if skin.any():
        height[skin] = 0.000055 * fbm(place[skin], 620.0, 77, 2)
    blasted = of("park", "can")
    if blasted.any():
        height[blasted] = 0.000040 * fbm(place[blasted], 700.0, 79, 2)
    rubber = of("rubber")
    if rubber.any():
        height[rubber] = 0.00010 * _stipple(_flat(place[rubber], facing[rubber]), 0.0013, 9)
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
