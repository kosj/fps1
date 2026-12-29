"""소품 시트(색, 노멀·거칠기·금속)를 그리는 스크립트들이 함께 쓰는 도구: 잡음, 높이에서 노멀과 가림, 칠의 층.

칠한 쇠는 층으로 쌓는다: 맨 쇠 -> 녹 -> 밑칠(프라이머) -> 겉칠 -> 먼지와 때. 벗겨진 자리는 까닭이 있어야 하므로
높이에서 뽑은 모서리(볼록한 곳)와 긁힌 선을 따라간다. (numpy, scipy)
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, maximum_filter


## 알파의 바닥값. prop.gdshaderinc의 LEAST와 같다.
LEAST = 0.1


def spectral(rng, shape, slope, low=1.0, high=1e9, stretch=(1.0, 1.0)):
    """가로세로로 이어지는 잡음(평균 0, 편차 1). low와 high는 세로 길이를 기준으로 한 주기의 수."""
    h, w = shape
    fy = np.fft.fftfreq(h)[:, None] * h * stretch[1]
    fx = np.fft.rfftfreq(w)[None, :] * h * stretch[0]
    f = np.hypot(fx, fy)
    gain = np.where((f >= low) & (f <= high), 1.0 / np.maximum(f, 1e-6) ** slope, 0.0)
    field = np.fft.irfft2(gain * np.exp(2j * np.pi * rng.random(gain.shape)), s=(h, w))
    return field / (field.std() + 1e-9)


def even(field):
    """분포를 0~1로 고르게 편다: 문턱값이 곧 덮이는 넓이가 된다."""
    return (field.argsort(axis=None).argsort().reshape(field.shape) + 0.5) / field.size


def step(low, high, x):
    t = np.clip((x - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def blur(field, radius, wrap="nearest"):
    return gaussian_filter(field, radius, mode=wrap)


def mix(a, b, t):
    """색 a(높이, 폭, 3)에 색 b(그림이나 한 색)를 t만큼 섞는다."""
    t = t[..., None] if np.ndim(t) == 2 else t
    return a + (np.asarray(b) - a) * t


def normals(height, texel, wrap="nearest", strength=1.0):
    """높이(m)와 한 점의 크기(m)에서 OpenGL 노멀의 x, y(0~1)."""
    pad = "wrap" if wrap == "wrap" else "edge"
    big = np.pad(height, 1, mode=pad)
    dx = (big[1:-1, 2:] - big[1:-1, :-2]) / (2 * texel) * strength
    dy = (big[2:, 1:-1] - big[:-2, 1:-1]) / (2 * texel) * strength
    size = np.sqrt(dx * dx + dy * dy + 1.0)
    return np.stack([-dx / size, dy / size], -1) * 0.5 + 0.5


def bulge(height, radius, wrap="nearest"):
    """둘레보다 솟은 정도(m). 모서리는 양수, 홈은 음수다."""
    return height - blur(height, radius, wrap)


def occlusion(height, texel, wrap="nearest", reach=(2, 5, 12), depth=1.0):
    """여러 크기로 본 움푹한 정도에서 가림(1 트임, 0 막힘)."""
    out = np.ones_like(height)
    for radius in reach:
        dip = np.clip(-bulge(height, radius, wrap) / (radius * texel), 0, None)
        out *= 1.0 / (1.0 + dip * 2.2 * depth)
    return out


def strokes(rng, shape, count, length, lean=0.1, angle=0.0, width=1.0, fade=True):
    """긁힌 자국: 조금씩 휘는 선들. 세기 0~1."""
    h, w = shape
    field = np.zeros(shape)
    for _ in range(count):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        turn = angle + rng.normal(0, lean)
        bend = rng.normal(0, 0.004)
        steps = int(rng.uniform(0.25, 1.0) * length)
        force = rng.uniform(0.4, 1.0)
        for index in range(steps):
            x += np.cos(turn)
            y += np.sin(turn)
            turn += bend
            share = np.sin(np.pi * index / max(steps, 1)) if fade else 1.0
            col, row = int(x) % w, int(y)
            if 0 <= row < h:
                field[row, col] = max(field[row, col], force * share)
    return field if width <= 1.0 else np.clip(blur(field, width * 0.5) * width * 1.8, 0, 1)


def drips(rng, shape, count, length, wide=2.0, starts=None):
    """위에서 아래로 흘러내린 자국. starts는 시작할 만한 자리의 무게(없으면 고르게)."""
    h, w = shape
    field = np.zeros(shape)
    if starts is not None:
        flat = np.clip(starts, 0, None).ravel()
        picks = rng.choice(flat.size, size=count, p=flat / flat.sum())
        spots = np.stack([picks % w, picks // w], -1)
    else:
        spots = np.stack([rng.integers(0, w, count), rng.integers(0, h, count)], -1)
    for x, y in spots:
        long = int(length * rng.uniform(0.25, 1.0))
        broad = wide * rng.uniform(0.5, 1.3)
        drift = np.cumsum(rng.normal(0, 0.06, long))
        for index in range(long):
            row = y + index
            if row >= h:
                break
            share = 1.0 - index / long
            half = broad * (0.35 + 0.65 * share)
            for off in range(-int(half) - 1, int(half) + 2):
                force = np.clip(1.0 - abs(off) / (half + 0.5), 0, 1) * share ** 0.7
                col = int(x + drift[index] + off) % w
                field[row, col] = max(field[row, col], force)
    return field


class Coat:
    """칠한 쇠 한 조각. 높이(m)를 받아 벗겨진 자리를 정하고, 색·거칠기·금속·칠 가면을 만든다."""

    PRIMER = np.array([0.36, 0.27, 0.23])
    STEEL = np.array([0.50, 0.50, 0.50])
    RUST_DARK = np.array([0.225, 0.145, 0.105])
    RUST_PALE = np.array([0.435, 0.280, 0.180])

    def __init__(self, rng, height, texel, wear=0.5, rust=0.5, wrap="nearest", edge=3.0, scratches=60, spots=1.0):
        shape = height.shape
        self.shape, self.texel, self.wrap, self.height = shape, texel, wrap, height.copy()
        # 얼룩의 크기는 그림의 높이가 아니라 실제 크기(m)를 따른다: 좁은 띠에서도 조각이 같은 크기다.
        tall = shape[0] * texel / 0.88
        big = even(spectral(rng, shape, 1.9, 1.5 * tall, 24 * tall))
        mid = even(spectral(rng, shape, 1.3, 6 * tall, 90 * tall))
        fine = even(spectral(rng, shape, 0.7, 30 * tall, 400 * tall))
        # 벗겨진 조각은 둘레가 톱니 같은 덩어리다. 점 하나하나로 흩어지면 먼지나 노이즈로 읽힌다.
        ragged = even(blur(spectral(rng, shape, 1.0, 10 * tall, 120 * tall), 0.9, wrap))
        out = bulge(height, edge, wrap)
        ridge = np.clip(out / (texel * 0.45), 0, 1)
        scrape = strokes(rng, shape, scratches, 0.5 / texel, 0.35)
        near = np.clip(blur(scrape, 4, wrap) * 6, 0, 1)
        field = 0.52 * mid + 0.20 * ragged + 0.28 * big
        lost = ridge * (0.16 + 0.40 * wear) + near * 0.10 + (field - 0.5) * 1.05 + 0.10 * wear * spots
        self.bare = step(0.43, 0.46, lost) * step(0.02, 0.2, wear)
        self.primer = np.clip(step(0.385, 0.405, lost) * step(0.02, 0.2, wear), 0, 1)
        fine_scrape = np.clip(scrape * 1.4 - 0.5, 0, 1) * (0.25 + 0.5 * wear)
        self.bare = np.maximum(self.bare, fine_scrape)
        self.primer = np.maximum(self.primer, self.bare)
        ooze = np.clip(blur(self.bare, 3.0, wrap) * 1.6, 0, 1)
        self.rusted = np.clip(self.bare * step(1.05 - rust, 1.25 - rust, mid * 0.6 + big * 0.5), 0, 1)
        self.stain = np.clip((ooze - self.bare) * step(0.25, 0.8, mid) * rust * 1.5, 0, 1)
        tone = 0.90 + 0.12 * (big - 0.5) + 0.05 * (mid - 0.5)
        color = np.ones(shape + (3,)) * tone[..., None]
        color *= (1.0 + 0.07 * np.clip(out / texel, -1, 1))[..., None]
        color = mix(color, self.PRIMER * (0.9 + 0.2 * fine[..., None]), self.primer)
        metal = self.STEEL * (0.80 + 0.35 * fine[..., None])
        color = mix(color, metal, self.bare)
        rust_color = mix(np.ones(shape + (3,)) * self.RUST_DARK, self.RUST_PALE, step(0.3, 0.9, fine * 0.6 + mid * 0.4))
        color = mix(color, rust_color, np.maximum(self.rusted, 0))
        color = mix(color, self.RUST_PALE * 0.9, self.stain * 0.55)
        self.color = color
        # 칠 가면: 1이면 게임이 칠 색을 곱하고, 0이면(녹, 쇠, 딱지) 제 색 그대로다.
        self.tint = np.clip(1.0 - np.maximum(self.primer, self.stain * 0.5), 0, 1)
        self.metal = np.clip(self.bare - self.rusted, 0, 1)
        self.rough = 0.47 + 0.10 * (big - 0.5) + 0.12 * (mid - 0.5)
        self.rough = self.rough + (0.70 - self.rough) * self.primer
        self.rough = self.rough + (0.36 + 0.2 * fine - self.rough) * self.metal
        self.rough = self.rough + (0.90 - self.rough) * np.maximum(self.rusted, self.stain * 0.6)
        self.height -= self.primer * 0.00012 + self.bare * 0.00010
        self.height += self.rusted * fine * 0.0004
        self.fields = (big, mid, fine)

    def cover(self, color, mask, rough=None, tinted=0.0, metal=0.0):
        """딱지, 기름, 먼지처럼 위에 덮이는 것."""
        self.color = mix(self.color, color, mask)
        self.tint += (tinted - self.tint) * mask
        self.metal += (metal - self.metal) * mask
        if rough is not None:
            self.rough += (rough - self.rough) * mask

    def shade(self, amount):
        self.color *= amount[..., None]


class Sheet:
    """조각들을 한 장에 모은다: <이름>_diff.png(색, 칠 가면)와 <이름>_nrm.png(노멀 x·y, 거칠기, 금속)."""

    def __init__(self, size, rng):
        self.size, self.rng = size, rng
        self.color = np.zeros((size, size, 3)) + 0.4
        self.tint = np.zeros((size, size))
        self.normal = np.zeros((size, size, 2)) + 0.5
        self.rough = np.zeros((size, size)) + 0.8
        self.metal = np.zeros((size, size))

    def put(self, box, color, tint, normal, rough, metal):
        x, y, w, h = box
        spot = np.s_[y:y + h, x:x + w]
        self.color[spot] = np.clip(color, 0, 1)
        self.tint[spot] = np.clip(tint, 0, 1)
        self.normal[spot] = normal
        self.rough[spot] = np.clip(rough, 0.04, 1)
        self.metal[spot] = np.clip(metal, 0, 1)

    def coat(self, box, coat, strength=1.0, crease=1.0):
        shade = occlusion(coat.height, coat.texel, coat.wrap, depth=crease)
        self.put(box, coat.color * (0.35 + 0.65 * shade)[..., None], coat.tint,
                 normals(coat.height, coat.texel, coat.wrap, strength), coat.rough, coat.metal)

    def save(self, prefix):
        # 알파는 손실 없이 압축되어 비싸고, 0이면 그 자리의 색이 버려진다: 몇 단계로 줄이고 바닥을 둔다.
        def write(name, parts, levels):
            data = np.concatenate([p if p.ndim == 3 else p[..., None] for p in parts], -1)
            alpha = np.round(np.clip(data[..., 3], 0, 1) * levels) / levels
            data[..., 3] = LEAST + (1.0 - LEAST) * alpha
            Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(
                f"{prefix}_{name}.png", optimize=True)
        # 칠이 끝나는 금에서 칠 가면을 한 점 넓힌다. 그러지 않으면 벗겨진 자리마다 흰 테가 둘린다(칠은 흰색에 곱해진다).
        write("diff", [self.color, maximum_filter(self.tint, 3)], 5)
        write("nrm", [self.normal, self.rough, self.metal], 3)


def photo(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float64) / 255.0


def grey(image):
    return image @ np.array([0.3, 0.55, 0.15])


def resize(field, w, h):
    """부드럽게 줄이거나 늘린다(그림 한 장이나 값 한 겹)."""
    if field.ndim == 3:
        return np.stack([resize(field[..., c], w, h) for c in range(field.shape[2])], -1)
    image = Image.fromarray(field.astype(np.float32), "F")
    return np.asarray(image.resize((w, h), Image.LANCZOS)).astype(np.float64)


def warp(field, dx, dy, wrap="grid-wrap"):
    h, w = field.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    return map_coordinates(field, [yy + dy, xx + dx], order=1, mode=wrap)
