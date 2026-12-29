"""연기와 불의 작은 3차원 유체 풀이(효과 그림의 원본). fx_sims.py가 장면마다 불러 쓴다. numpy, scipy, numba.

블렌더의 Mantaflow는 파이썬 모듈로 깔면 돌지 않아서('LevelsetGrid' object has no attribute 'setConst')
직접 푼다. 방식은 영화 효과에서 쓰는 것과 같다:
- 어긋난 격자(MAC), MacCormack 이류(잘게 말린 무늬가 뭉개지지 않는다)
- 부력, 소용돌이 되살리기(vorticity confinement), 타는 동안의 팽창(발산), 식기, 옅어지기
- 압력은 사인·코사인 변환으로 한 번에 정확히 푼다. 바닥은 막혀 있고 옆과 위는 열려 있다.
자리는 (x, y, z), z가 위다. 길이는 m, 시간은 초.
"""
import numpy as np
from numba import njit, prange
from scipy.fft import dctn, dstn, idctn, idstn


@njit(inline="always")
def _at(f, x, y, z):
    nx, ny, nz = f.shape
    x = min(max(x, 0.0), nx - 1.001)
    y = min(max(y, 0.0), ny - 1.001)
    z = min(max(z, 0.0), nz - 1.001)
    i, j, k = int(x), int(y), int(z)
    a, b, c = x - i, y - j, z - k
    p = f[i, j, k] * (1 - a) + f[i + 1, j, k] * a
    q = f[i, j + 1, k] * (1 - a) + f[i + 1, j + 1, k] * a
    r = f[i, j, k + 1] * (1 - a) + f[i + 1, j, k + 1] * a
    s = f[i, j + 1, k + 1] * (1 - a) + f[i + 1, j + 1, k + 1] * a
    return (p * (1 - b) + q * b) * (1 - c) + (r * (1 - b) + s * b) * c


@njit(inline="always")
def _speed(u, v, w, x, y, z):
    """격자 칸 단위의 자리(칸 가운데가 0.5)에서의 속도."""
    return (_at(u, x, y - 0.5, z - 0.5), _at(v, x - 0.5, y, z - 0.5), _at(w, x - 0.5, y - 0.5, z))


@njit(parallel=True, fastmath=True)
def _trace(f, ox, oy, oz, u, v, w, h):
    """속도를 거슬러 올라간 자리의 값. h는 (시간 / 칸 크기), o는 값이 놓인 자리의 칸 안 위치."""
    out = np.empty_like(f)
    nx, ny, nz = f.shape
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                x, y, z = i + ox, j + oy, k + oz
                a, b, c = _speed(u, v, w, x, y, z)
                a, b, c = _speed(u, v, w, x - 0.5 * h * a, y - 0.5 * h * b, z - 0.5 * h * c)
                out[i, j, k] = _at(f, x - h * a - ox, y - h * b - oy, z - h * c - oz)
    return out


@njit(parallel=True, fastmath=True)
def _correct(f, once, back, ox, oy, oz, u, v, w, h):
    """MacCormack: 갔다가 돌아온 오차의 절반을 되돌리되, 둘레 값의 범위를 벗어나지 않게 한다."""
    out = np.empty_like(f)
    nx, ny, nz = f.shape
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                x, y, z = i + ox, j + oy, k + oz
                a, b, c = _speed(u, v, w, x, y, z)
                a, b, c = _speed(u, v, w, x - 0.5 * h * a, y - 0.5 * h * b, z - 0.5 * h * c)
                p = min(max(int(x - h * a - ox), 0), nx - 2)
                q = min(max(int(y - h * b - oy), 0), ny - 2)
                r = min(max(int(z - h * c - oz), 0), nz - 2)
                low, high = f[p, q, r], f[p, q, r]
                for di in range(2):
                    for dj in range(2):
                        for dk in range(2):
                            t = f[p + di, q + dj, r + dk]
                            low, high = min(low, t), max(high, t)
                value = once[i, j, k] + 0.5 * (f[i, j, k] - back[i, j, k])
                out[i, j, k] = min(max(value, low), high)
    return out


@njit(parallel=True, fastmath=True)
def _divergence(u, v, w):
    nx, ny, nz = u.shape[0] - 1, u.shape[1], u.shape[2]
    out = np.empty((nx, ny, nz), np.float32)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                out[i, j, k] = (u[i + 1, j, k] - u[i, j, k] + v[i, j + 1, k] - v[i, j, k]
                                + w[i, j, k + 1] - w[i, j, k])
    return out


@njit(parallel=True, fastmath=True)
def _curl_push(u, v, w, strength, dx):
    """소용돌이를 되살리는 힘(칸 가운데의 값)."""
    nx, ny, nz = u.shape[0] - 1, u.shape[1], u.shape[2]
    cx, cy, cz = np.zeros((nx, ny, nz), np.float32), np.zeros((nx, ny, nz), np.float32), np.zeros((nx, ny, nz), np.float32)
    size = np.zeros((nx, ny, nz), np.float32)
    for i in prange(1, nx - 1):
        for j in range(1, ny - 1):
            for k in range(1, nz - 1):
                wy = (w[i, j + 1, k] + w[i, j + 1, k + 1] - w[i, j - 1, k] - w[i, j - 1, k + 1]) * 0.25
                vz = (v[i, j, k + 1] + v[i, j + 1, k + 1] - v[i, j, k - 1] - v[i, j + 1, k - 1]) * 0.25
                uz = (u[i, j, k + 1] + u[i + 1, j, k + 1] - u[i, j, k - 1] - u[i + 1, j, k - 1]) * 0.25
                wx = (w[i + 1, j, k] + w[i + 1, j, k + 1] - w[i - 1, j, k] - w[i - 1, j, k + 1]) * 0.25
                vx = (v[i + 1, j, k] + v[i + 1, j + 1, k] - v[i - 1, j, k] - v[i - 1, j + 1, k]) * 0.25
                uy = (u[i, j + 1, k] + u[i + 1, j + 1, k] - u[i, j - 1, k] - u[i + 1, j - 1, k]) * 0.25
                a, b, c = (wy - vz) / dx, (uz - wx) / dx, (vx - uy) / dx
                cx[i, j, k], cy[i, j, k], cz[i, j, k] = a, b, c
                size[i, j, k] = np.sqrt(a * a + b * b + c * c)
    fx, fy, fz = np.zeros_like(cx), np.zeros_like(cx), np.zeros_like(cx)
    for i in prange(2, nx - 2):
        for j in range(2, ny - 2):
            for k in range(2, nz - 2):
                a = (size[i + 1, j, k] - size[i - 1, j, k]) * 0.5
                b = (size[i, j + 1, k] - size[i, j - 1, k]) * 0.5
                c = (size[i, j, k + 1] - size[i, j, k - 1]) * 0.5
                n = np.sqrt(a * a + b * b + c * c) + 1e-5
                a, b, c = a / n, b / n, c / n
                p, q, r = cx[i, j, k], cy[i, j, k], cz[i, j, k]
                s = strength * dx
                fx[i, j, k] = s * (b * r - c * q)
                fy[i, j, k] = s * (c * p - a * r)
                fz[i, j, k] = s * (a * q - b * p)
    return fx, fy, fz


def noise(shape, slope, seed, coarsest=1.5):
    """부드럽게 이어지는 3차원 잡음. 평균 0, 표준편차 1."""
    local = np.random.default_rng(seed)
    axes = [np.fft.fftfreq(shape[0]) * shape[0], np.fft.fftfreq(shape[1]) * shape[1],
            np.fft.rfftfreq(shape[2]) * shape[2]]
    far = np.sqrt(axes[0][:, None, None] ** 2 + axes[1][None, :, None] ** 2 + axes[2][None, None, :] ** 2)
    size = np.where(far >= coarsest, 1.0 / np.maximum(far, 1.0) ** slope, 0.0)
    field = np.fft.irfftn(size * np.exp(2j * np.pi * local.random(size.shape)), s=shape, axes=(0, 1, 2))
    return ((field - field.mean()) / field.std()).astype(np.float32)


class Box:
    """유체가 든 상자. cells는 칸 수(x, y, z), dx는 한 칸(m)."""

    def __init__(self, cells, dx):
        nx, ny, nz = cells
        self.cells, self.dx, self.time = cells, dx, 0.0
        self.u = np.zeros((nx + 1, ny, nz), np.float32)
        self.v = np.zeros((nx, ny + 1, nz), np.float32)
        self.w = np.zeros((nx, ny, nz + 1), np.float32)
        self.fields = {name: np.zeros(cells, np.float32) for name in ("smoke", "heat", "fuel")}
        kx = 2 - 2 * np.cos(np.pi * np.arange(1, nx + 1) / nx)
        ky = 2 - 2 * np.cos(np.pi * np.arange(1, ny + 1) / ny)
        kz = 2 - 2 * np.cos(np.pi * (np.arange(nz) + 0.5) / nz)
        self._stiff = (kx[:, None, None] + ky[None, :, None] + kz[None, None, :]).astype(np.float32)

    def places(self):
        """칸 가운데의 자리(m). x와 y는 가운데가 0, z는 바닥이 0."""
        nx, ny, nz = self.cells
        axis = [((np.arange(n) + 0.5) * self.dx).astype(np.float32) for n in self.cells]
        return np.meshgrid(axis[0] - nx * self.dx / 2, axis[1] - ny * self.dx / 2, axis[2], indexing="ij")

    def push(self, fx, fy, fz):
        """칸 가운데의 속도 변화를 면으로 나눠 더한다."""
        self.u[1:-1] += 0.5 * (fx[1:] + fx[:-1])
        self.v[:, 1:-1] += 0.5 * (fy[:, 1:] + fy[:, :-1])
        self.w[:, :, 1:-1] += 0.5 * (fz[:, :, 1:] + fz[:, :, :-1])

    def velocity(self):
        return (0.5 * (self.u[1:] + self.u[:-1]), 0.5 * (self.v[:, 1:] + self.v[:, :-1]),
                0.5 * (self.w[:, :, 1:] + self.w[:, :, :-1]))

    def project(self, swell=None):
        """발산을 없앤다. swell(1/초)이 있으면 그만큼 부풀게 둔다."""
        self.w[:, :, 0] = 0.0
        push = -_divergence(self.u, self.v, self.w)
        if swell is not None:
            push += swell * self.dx
        push = dstn(push, type=2, axes=(0, 1), workers=2)
        push = dctn(push, type=4, axes=(2,), workers=2)
        push /= self._stiff
        p = idctn(push, type=4, axes=(2,), workers=2)
        p = idstn(p, type=2, axes=(0, 1), workers=2).astype(np.float32)
        self.u[1:-1] -= p[1:] - p[:-1]
        self.v[:, 1:-1] -= p[:, 1:] - p[:, :-1]
        self.w[:, :, 1:-1] -= p[:, :, 1:] - p[:, :, :-1]
        # 옆과 위의 바깥 압력은 0이다(반 칸 밖).
        self.u[0] -= 2 * p[0]
        self.u[-1] += 2 * p[-1]
        self.v[:, 0] -= 2 * p[:, 0]
        self.v[:, -1] += 2 * p[:, -1]
        self.w[:, :, -1] += 2 * p[:, :, -1]

    def advect(self, dt):
        h = dt / self.dx
        u, v, w = self.u, self.v, self.w

        def move(f, ox, oy, oz):
            once = _trace(f, ox, oy, oz, u, v, w, h)
            back = _trace(once, ox, oy, oz, u, v, w, -h)
            return _correct(f, once, back, ox, oy, oz, u, v, w, h)

        for name, field in self.fields.items():
            if field.any():
                self.fields[name] = move(field, 0.5, 0.5, 0.5)
        self.u, self.v, self.w = move(u, 0.0, 0.5, 0.5), move(v, 0.5, 0.0, 0.5), move(w, 0.5, 0.5, 0.0)

    def step(self, dt, rise=0.0, weight=0.0, curl=0.0, swell=None, drag=0.0):
        """한 걸음. rise 열의 부력, weight 연기의 무게(m/s² 를 값 1마다), curl 소용돌이, drag 속도가 주는 비율(1/초)."""
        f = self.fields
        lift = rise * f["heat"] - weight * f["smoke"]
        self.w[:, :, 1:-1] += dt * 0.5 * (lift[:, :, 1:] + lift[:, :, :-1])
        if curl > 0.0:
            fx, fy, fz = _curl_push(self.u, self.v, self.w, curl, self.dx)
            self.push(fx * dt, fy * dt, fz * dt)
        if drag > 0.0:
            keep = np.exp(-drag * dt)
            self.u *= keep
            self.v *= keep
            self.w *= keep
        self.project(swell)
        self.advect(dt)
        self.time += dt
