"""콘크리트 방호벽의 고해상도 조각(약 100만 삼각형)을 만든다. build_yard.py가 이것을 게임 모델에 굽는다.

거리장(SDF)으로 깎는다: 방호벽 단면을 돌출하고, 모서리를 갉아 내고, 귀퉁이를 떼어 내고, 바닥의 지게차 홈과 끝의 연결 홈을
파고, 거푸집 이음과 기포 자국을 새긴 뒤 마칭 큐브로 면을 뽑는다. (numpy, scipy, scikit-image)

좌표: x 길이(3 m), y 두께(0.6 m), z 높이(1 m), 바닥 가운데가 원점.
"""
import numpy as np
from scipy.ndimage import gaussian_filter, zoom
from skimage.measure import marching_cubes

LONG, DEEP, HIGH = 3.0, 0.6, 1.0
## 단면(가운데에서 바깥으로 잰 두께, 높이). 게임 모델(build_yard.py)과 같은 점들이다.
PROFILE = [(0.300, 0.0), (0.300, 0.085), (0.272, 0.105), (0.150, 0.330), (0.118, 0.420), (0.092, 0.985), (0.078, 1.0)]
## 바닥의 지게차 홈: 가운데 x, 반 폭, 높이. 끝의 연결 홈: 반 폭, 깊이.
SLOTS, SLOT_HALF, SLOT_HIGH = (-0.72, 0.72), 0.19, 0.085
KEY_HALF, KEY_DEEP = 0.036, 0.045


def half_width(z):
    zs = [p[1] for p in PROFILE]
    return np.interp(z, zs, [p[0] for p in PROFILE])


def field_noise(rng, shape, low, high, slope):
    """크기에 상관없이 고른 3차원 잡음: 거친 격자를 늘려 더한다."""
    out = np.zeros(shape, np.float32)
    f, weight = low, 1.0
    while f <= high:
        coarse = [max(int(np.ceil(s * f)), 2) for s in (LONG, DEEP, HIGH)]
        grid = rng.normal(0, 1, coarse).astype(np.float32)
        out += weight * zoom(grid, [n / c for n, c in zip(shape, coarse)], order=1)[:shape[0], :shape[1], :shape[2]]
        weight *= slope
        f *= 2.1
    return out / out.std()


def sculpt(seed, step=0.0055):
    rng = np.random.default_rng(seed)
    pad = 3
    nx, ny, nz = [int(round(s / step)) + pad * 2 for s in (LONG, DEEP, HIGH)]
    x = (np.arange(nx) - (nx - 1) / 2) * step
    y = (np.arange(ny) - (ny - 1) / 2) * step
    z = (np.arange(nz) - pad) * step
    X, Y, Z = np.meshgrid(x.astype(np.float32), y.astype(np.float32), z.astype(np.float32), indexing="ij")
    side = half_width(np.clip(Z, 0, HIGH)).astype(np.float32) - np.abs(Y)   # 안쪽이 양수
    ends = LONG / 2 - np.abs(X)
    top = HIGH - Z
    # 세 거리 가운데 가장 작은 것이 겉까지의 거리다. 두 겉이 만나는 곳(모서리)에서 둘째로 작은 것도 0에 가깝다.
    stack = np.sort(np.stack([side * 0.94, ends, top]), axis=0)
    inside, second = stack[0], stack[1]
    big = field_noise(rng, X.shape, 2.0, 9.0, 0.6)
    mid = field_noise(rng, X.shape, 14.0, 60.0, 0.62)
    # 갉힌 모서리: 모서리에 가까울수록 잡음이 깊이 파고든다.
    corner = np.exp(-second / 0.022) * np.exp(-inside / 0.04)
    chew = np.clip(big * 0.55 + mid * 0.45 - 0.35, 0, None)
    inside = inside - corner * (0.004 + 0.024 * chew)
    # 부딪혀 떨어진 덩어리들
    # 떨어져 나간 덩어리. 그림 한 장을 앞뒤에 돌려 쓰므로 모두 앞쪽(-y)에만 있고 얕다.
    hits = [(-1.44, -0.115, 0.99, 0.090), (rng.uniform(0.2, 1.0), -0.11, HIGH, rng.uniform(0.055, 0.075)),
            (rng.uniform(-0.9, 0.0), -0.115, HIGH, 0.045), (rng.uniform(-0.4, 0.4), -0.30, 0.10, rng.uniform(0.05, 0.075)),
            (1.46, -0.29, 0.07, 0.085), (-1.47, -0.28, 0.10, 0.06)]
    broken = np.zeros_like(inside)
    for hx, hy, hz, radius in hits:
        away = np.sqrt((X - hx) ** 2 + (Y - hy) ** 2 * 1.4 + (Z - hz) ** 2 * 1.2)
        bite = (away - radius) + (big * 0.016 + mid * 0.007)
        broken = np.maximum(broken, np.clip(1 - np.abs(bite) / 0.02, 0, 1))
        inside = np.minimum(inside, bite)
    # 지게차 홈과 연결 홈
    for sx in SLOTS:
        slot = np.maximum(np.abs(X - sx) - SLOT_HALF, Z - SLOT_HIGH)
        inside = np.minimum(inside, slot + mid * 0.0015)
    key = np.maximum(np.maximum(np.abs(Y) - KEY_HALF, (LONG / 2 - KEY_DEEP) - np.abs(X)), 0.12 - Z)
    inside = np.minimum(inside, key + mid * 0.001)
    inside = np.minimum(inside, Z + 0.0)
    # 겉의 결: 거푸집 널의 얕은 턱, 물결, 골재가 드러난 거친 살
    form = 0.0016 * (np.abs((Z * 1000 + 14 * big) % 330 - 165) < 4)
    inside = inside - form - 0.0013 * big - 0.0009 * mid
    mesh = marching_cubes(gaussian_filter(inside, 0.6), 0.0, spacing=(step,) * 3, gradient_direction="ascent")
    verts = mesh[0] + np.array([x[0], y[0], z[0]])
    # 떨어져 나간 살의 몫을 정점마다 적어 두면 굽고 나서 골재의 색을 입힐 수 있다.
    at = np.clip(((verts - np.array([x[0], y[0], z[0]])) / step).round().astype(int), 0, np.array(X.shape) - 1)
    fresh = broken[at[:, 0], at[:, 1], at[:, 2]]
    return verts, mesh[1], fresh


if __name__ == "__main__":
    v, f, b = sculpt(3)
    print(v.shape, f.shape, v.min(0), v.max(0), b.mean())
