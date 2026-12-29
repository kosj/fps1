"""fx_sims.py가 푼 유체를 여섯 방향의 빛과 불빛으로 그린다. fx_render.py(Cycles)와 같은 결과 형식이다.

python fx_light.py <장면 폴더> <결과 폴더> [--from= --to= --thick= --glow= --view=side|top --size= --middle=]

정사영에서 축을 따라 드는 빛은 줄마다 쌓기 한 번으로 정확히 구해지므로, 추적하지 않고 바로 셈한다. 연기 속에서
여러 번 흩어지는 빛은 두께를 줄인 층을 겹쳐 흉내 낸다(Wrenninge의 방법). Cycles는 한 장면에 40초쯤 걸려
(112장이면 한 시간 반) 한 장면만 그려 견주었다: 방향 사이의 밝기 비는 비슷하고, 전체 밝기는 여기가 더 밝다
(셰이더의 노출로 맞춘다). --check=<Cycles 결과 폴더>를 주면 그 차이를 적는다.
"""
import os
import sys

import numpy as np
from numba import njit, prange
from scipy.ndimage import gaussian_filter, map_coordinates

GROUND = 0.06


def option(name, usual):
    for text in sys.argv:
        if text.startswith("--%s=" % name):
            return type(usual)(text.split("=")[1])
    return usual


@njit(parallel=True, fastmath=True)
def _through(thick):
    """두 번째 축의 앞(0쪽)에서 드는 빛이 칸마다 얼마나 남는지. 여러 번 흩어진 몫을 층으로 더한다."""
    nx, ny, nz = thick.shape
    out = np.empty_like(thick)
    for i in prange(nx):
        for k in range(nz):
            depth = 0.0
            for j in range(ny):
                here = thick[i, j, k]
                d = depth + 0.5 * here
                out[i, j, k] = 0.46 * np.exp(-d) + 0.30 * np.exp(-0.32 * d) + 0.16 * np.exp(-0.10 * d) \
                    + 0.05 * np.exp(-0.03 * d)
                depth += here
    return out


def along(thick, axis, back):
    """axis 쪽에서 드는 빛. back이면 끝에서 앞으로."""
    turned = np.moveaxis(thick, axis, 1)
    if back:
        turned = turned[:, ::-1]
    lit = _through(np.ascontiguousarray(turned))
    if back:
        lit = lit[:, ::-1]
    return np.moveaxis(lit, 1, axis)


@njit(parallel=True, fastmath=True)
def _look(thick, lights, glow):
    """-y 쪽에서 본 그림: 빛 여섯, 불빛, 가림."""
    nx, ny, nz = thick.shape
    count = lights.shape[0]
    out = np.zeros((count + 2, nx, nz), np.float32)
    for i in prange(nx):
        for k in range(nz):
            left = 1.0
            for j in range(ny):
                here = thick[i, j, k]
                out[count, i, k] += left * glow[i, j, k]
                if here > 1e-5:
                    part = left * (1.0 - np.exp(-here))
                    for n in range(count):
                        out[n, i, k] += part * lights[n, i, j, k]
                    left -= part
            out[count + 1, i, k] = 1.0 - left
    return out


def main():
    source, target = [a for a in sys.argv[1:] if not a.startswith("--")][:2]
    top, size = option("view", "side") == "top", option("size", 256)
    first, last = option("from", 2.0), option("to", 5.4)
    density, bright, middle = option("thick", 9.0), option("glow", 1.0), option("middle", -1.0)
    os.makedirs(target, exist_ok=True)
    names = sorted(n for n in os.listdir(source) if n.endswith(".npz"))
    for index, name in enumerate(names):
        data = np.load(os.path.join(source, name))
        dx = float(data["dx"])
        smoke, heat = (np.asarray(data[k], np.float32) for k in ("smoke", "heat"))
        speed = [np.asarray(data[k], np.float32) for k in "uvw"]
        if top:
            # 위에서 내려다본다: z축을 눈에서 멀어지는 축으로 돌린다(가로 x, 위 y).
            smoke, heat = (np.moveaxis(f[:, :, ::-1], 2, 1) for f in (smoke, heat))
            u, v, w = (np.moveaxis(f[:, :, ::-1], 2, 1) for f in speed)
            speed = [u, -w, v]
        thick = np.ascontiguousarray(smoke * density * dx)
        # 빛: 오른쪽, 왼쪽, 위, 아래, 앞(눈 쪽), 뒤.
        lights = np.stack([along(thick, 0, True), along(thick, 0, False), along(thick, 2, True),
                           along(thick, 2, False), along(thick, 1, False), along(thick, 1, True)])
        # 불빛: 흑체처럼 열에 가파르게. 연기에 가까운 불은 둘레의 연기도 물들인다.
        shine = np.clip(heat - 0.10, 0, 1.6) ** 2.2 * bright * dx
        if shine.any():
            shine = shine + gaussian_filter(shine, 3.0 / 128 * thick.shape[0]) * np.clip(thick * 4, 0, 1) * 0.5
        seen = _look(thick, np.ascontiguousarray(lights * 0.80), np.ascontiguousarray(shine))
        phase = index / max(len(names) - 1, 1)
        wide = first + (last - first) * (1 - (1 - phase) ** 2)
        nx, _ny, nz = smoke.shape
        axis = (np.arange(size) + 0.5) / size - 0.5
        height = nz * dx / 2 if top else middle if middle >= 0 else wide * (0.5 - GROUND)
        across, up = axis * wide / dx + nx / 2 - 0.5, (-axis * wide + height) / dx - 0.5
        spots = np.stack(np.meshgrid(across, up))
        shown = np.stack([map_coordinates(one, spots, order=1, cval=0.0) for one in seen])
        # 앞쪽 연기의 무게로 평균 낸 속도(화면 폭에 대한 비율, 1초에).
        left = np.exp(-(np.cumsum(thick, 1) - thick))
        weight = (left * (1 - np.exp(-thick)))[::2, ::2, ::2]
        total = weight.sum(1) + 1e-4
        small = np.stack(np.meshgrid(across[::size // 64], up[::size // 64])) / 2
        flow = np.stack([map_coordinates((weight * f).sum(1) / total, small, order=1, mode="nearest") for f in (speed[0], speed[2])])
        np.savez(os.path.join(target, "%03d.npz" % index), lights=shown[:6], fire=shown[6], alpha=shown[7],
                 flow=(flow / wide).astype(np.float32), wide=wide, time=float(data["time"]))
        print("lit", index, "wide %.2f alpha %.2f fire %.2f" % (wide, shown[7].max(), shown[6].max()), flush=True)
        check = option("check", "")
        if check and os.path.exists(os.path.join(check, "%03d.npz" % index)):
            other = np.load(os.path.join(check, "%03d.npz" % index))
            solid = other["alpha"] > 0.8
            print("  Cycles", [round(float(l[solid].mean()), 3) for l in other["lights"]], round(float(other["fire"].max()), 2))
            step = size // other["alpha"].shape[0]
            mine = shown[:, ::step, ::step] if step > 1 else shown
            print("  here  ", [round(float(l[solid].mean()), 3) for l in mine[:6]], round(float(mine[6].max()), 2))


if __name__ == "__main__":
    main()
