"""효과 그림의 원본이 되는 유체 장면들: 수류탄, 흙기둥, 연기 덩이, 탄착의 먼지, 총구의 실연기, 총구 화염.

python fx_sims.py <결과 폴더> <장면 이름>...      (numpy, scipy, numba. 격자는 fx_solver.py)

장면마다 <이름>/<번호>.npz에 그림으로 쓸 순간의 연기(smoke), 열(heat), 속도(u, v, w)를 적는다. 그다음은
fx_light.py가 여섯 방향의 빛과 불빛으로 그리고(견줄 때는 fx_render.py가 OpenVDB로 바꿔 Cycles로 그린다),
make_fx_sheets.py가 한 장으로 묶는다.
장면을 고칠 때는 뒤에 --look을 붙이면 바로 볼 수 있는 간단한 그림(<이름>.png)도 만든다.
"""
import os
import sys
import time

import numpy as np
from numba import njit, prange
from scipy.ndimage import gaussian_filter

import fx_solver
from fx_solver import Box, noise


def frame_time(index, count, life, bend=1.7):
    """index번째 장면의 시각(초). 처음에 촘촘하다. 셰이더(volume.gdshaderinc)의 PACE와 같은 굽은 정도다."""
    return life * (index / (count - 1)) ** bend


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(folder, index, box):
    u, v, w = box.velocity()
    half = [f[::2, ::2, ::2].astype(np.float16) for f in (u, v, w)]
    np.savez(os.path.join(folder, "%03d.npz" % index), smoke=gaussian_filter(box.fields["smoke"], 0.8).astype(np.float16),
             heat=box.fields["heat"].astype(np.float16), u=half[0], v=half[1], w=half[2],
             dx=box.dx, time=box.time)


def blob(place, center, radius, soft=0.35):
    d = np.sqrt(sum((p - c) ** 2 for p, c in zip(place, center))) / radius
    return smooth(1.0 + soft, 1.0 - soft, d)


def directions(count, rng, lowest):
    """위쪽 반구에 고르게 흩은 방향."""
    found, near = [], 0.86
    while len(found) < count:
        way = rng.normal(size=3)
        way /= np.linalg.norm(way)
        if way[2] > lowest:
            if all(np.dot(way, other) < near for other in found):
                found.append(way)
            else:
                near = min(near + 0.0005, 1.0)  # 자리가 모자라면 조금씩 붙여 놓는다
    return found


def run(box, folder, times, dt_of, act, look=None):
    """times의 순간마다 저장하며 푼다. act(box, dt)가 한 걸음의 힘과 태우기를 맡는다."""
    os.makedirs(folder, exist_ok=True)
    began = time.time()
    for index, when in enumerate(times):
        while box.time < when - 1e-5:
            dt = min(dt_of(box.time), when - box.time)
            act(box, dt)
        save(folder, index, box)
        if look is not None:
            look.append(picture(box))
        print("%s %02d t=%.3f (%.0f s) fast=%.1f" % (
            os.path.basename(folder), index, box.time, time.time() - began, float(np.abs(box.w).max())), flush=True)


def stir(box, mask, seed, amount, slope=1.2):
    """mask가 있는 곳의 기체를 잔 소용돌이로 흔든다. 속도(m/s)로 amount만큼."""
    box.push(*[noise(box.cells, slope, seed + k, 5.0) * mask * amount for k in range(3)])


def blast(folder, look, count=32, life=2.8, seed=5, cells=160, wide=6.4):
    """수류탄: 여러 갈래로 터진 불덩이가 식으며 검은 연기가 되어 말려 오른다."""
    rng = np.random.default_rng(seed)
    box = Box((cells, cells, cells), wide / cells)
    place = box.places()
    f = box.fields
    rough = noise(box.cells, 1.7, seed)
    fine = noise(box.cells, 1.0, seed + 1, 4.0)
    start = 0.45
    core = blob(place, (0, 0, start), 0.34, 0.3) * np.clip(1 + 0.5 * rough + 0.3 * fine, 0.1, 2)
    f["heat"][:] = core * 1.3
    f["fuel"][:] = core
    f["smoke"][:] = core * 0.5
    fx, fy, fz = [np.zeros(box.cells, np.float32) for _ in range(3)]
    # 갈래: 크기와 빠르기가 다른 덩이들이 튀어 나가며 뒤에 불과 연기를 끈다.
    for way in directions(17, rng, 0.0):
        fast = rng.uniform(16.0, 52.0) * (0.7 + 0.5 * way[2])
        part = blob(place, np.array([0, 0, start]) + way * 0.40, rng.uniform(0.10, 0.18))
        f["heat"][:] = np.maximum(f["heat"], part * 1.25)
        f["fuel"][:] = np.maximum(f["fuel"], part)
        f["smoke"][:] = np.maximum(f["smoke"], part * 0.9)
        for push, along in zip((fx, fy, fz), way):
            push += part * along * fast
    box.push(fx, fy, fz)
    spread = np.clip(1 + 0.75 * rough + 0.55 * fine, 0, 3)
    stirred = [0.0, 0.012, 0.03, 0.06, 0.10]

    def act(b, dt):
        t = b.time
        if stirred and t >= stirred[0]:
            stir(b, np.clip(f["fuel"] + f["heat"], 0, 1), int(1000 * stirred.pop(0)) + 50, 3.2)
        burn = np.minimum(f["fuel"], dt * 6.0 * (0.4 + f["heat"]))
        f["fuel"] -= burn
        f["heat"] += burn * 0.9
        f["smoke"] += burn * 2.4
        swell = 62.0 * np.exp(-(t / 0.05) ** 2) * np.clip(f["fuel"] + 0.6 * f["heat"], 0, 1.2) * spread
        b.step(dt, rise=14.0 * smooth(0.02, 0.2, t) + 1.0, curl=8.0 if t < 1.2 else 5.0,
               swell=swell if t < 0.14 else None, drag=2.2 * np.exp(-t / 0.35) + 0.25)
        heat = f["heat"]
        # 뜨거울수록 빨리 식는다(빛으로 잃는 열). 얇은 곳은 둘레 공기와 섞여 더 빨리 식는다.
        thin = 1.0 + 2.0 * np.exp(-f["smoke"] * 2.0)
        f["heat"] = np.maximum(heat - dt * thin * (1.15 * heat + 1.6 * heat ** 3), 0)
        f["smoke"] *= np.exp(-dt * (0.12 + 0.55 * smooth(0.5, 2.6, t)))

    run(box, folder, [frame_time(k, count, life) for k in range(count)],
        lambda t: 0.004 if t < 0.05 else 0.007 if t < 0.16 else 0.012 if t < 0.5 else 0.022, act, look)


def column(folder, look, count=16, life=3.4, seed=9, cells=128):
    """공습 폭탄: 흙이 여러 줄기로 솟았다가 무너지며 퍼진다. 그림의 밝기만 쓰고 색은 그 땅의 것을 입힌다."""
    rng = np.random.default_rng(seed)
    box = Box((cells, cells, cells * 5 // 4), 10.0 / cells)
    place = box.places()
    f = box.fields
    rough = noise(box.cells, 1.5, seed)
    fine = noise(box.cells, 0.9, seed + 1, 4.0)
    base = blob(place, (0, 0, 0.2), 1.1, 0.4) * np.clip(1 + 0.5 * rough + 0.4 * fine, 0.1, 3)
    f["smoke"][:] = base * 1.6
    fx, fy, fz = [np.zeros(box.cells, np.float32) for _ in range(3)]
    for index, way in enumerate(directions(12, rng, 0.35)):
        fast = rng.uniform(22.0, 58.0) * way[2] ** 1.5
        part = blob(place, np.array([0, 0, 0.35]) + way * rng.uniform(0.3, 0.9), rng.uniform(0.25, 0.5))
        f["smoke"][:] = np.maximum(f["smoke"], part * 2.2)
        for push, along in zip((fx, fy, fz), way):
            push += part * along * fast
    box.push(fx, fy, fz)
    box.push(place[0] * base * 7.0, place[1] * base * 7.0, base * 14.0)
    stir(box, np.clip(f["smoke"], 0, 1), seed + 60, 3.0)

    def act(b, dt):
        t = b.time
        swell = 26.0 * np.exp(-(t / 0.09) ** 2) * np.clip(f["smoke"], 0, 1) * np.clip(1 + 0.8 * rough, 0, 3)
        # 처음에는 가볍게 치솟고, 힘이 빠지면 무거운 흙이 내려앉는다.
        b.step(dt, weight=0.9 * smooth(0.25, 1.0, t), curl=7.0, swell=swell if t < 0.25 else None,
               drag=1.6 * np.exp(-t / 0.5) + 0.35)
        f["smoke"] *= np.exp(-dt * (0.10 + 0.45 * smooth(0.6, 3.0, t)))

    run(box, folder, [frame_time(k, count, life) for k in range(count)],
        lambda t: 0.006 if t < 0.15 else 0.012 if t < 0.6 else 0.03, act, look)


def puff(folder, look, count=16, life=2.4, seed=21, cells=128):
    """연기 한 덩이: 촘촘하게 태어나 뭉게뭉게 부풀고, 구멍이 나며 풀어진다."""
    box = Box((cells, cells, cells), 2.8 / cells)
    place = box.places()
    f = box.fields
    rough = noise(box.cells, 1.6, seed)
    fine = noise(box.cells, 1.0, seed + 1, 4.0)
    ball = blob(place, (0, 0, 1.32), 0.46, 0.45)
    f["smoke"][:] = smooth(0.25, 1.1, ball * (1 + 0.75 * rough + 0.35 * fine)) * 1.5
    stir(box, ball, seed + 7, 1.3, 2.1)

    def act(b, dt):
        t = b.time
        if t < 0.9:
            stir(b, np.clip(f["smoke"], 0, 1) * dt * 5.0, seed + int(t * 200), 1.0, 2.1)
        swell = 2.6 * np.exp(-(t / 0.5) ** 2) * np.clip(f["smoke"], 0, 1) * np.clip(1 + 1.3 * rough, 0, 4)
        b.step(dt, rise=0.0, weight=-0.10, curl=3.5, swell=swell if t < 1.0 else None, drag=0.5)
        f["smoke"] *= np.exp(-dt * (0.15 + 0.7 * smooth(0.6, 2.4, t)))
        # 옅은 자리부터 사라져 구멍이 난다.
        f["smoke"] = np.maximum(f["smoke"] - dt * 0.10 * smooth(0.4, 1.5, t), 0)

    run(box, folder, [frame_time(k, count, life, 1.0) for k in range(count)], lambda t: 0.02, act, look)


def dust(folder, look, count=16, life=1.1, seed=31, cells=112):
    """탄착의 먼지: 맞은 자리에서 가루가 원뿔로 터져 나와 곧 힘을 잃고 말리며 퍼진다. 옆(표면에서 나오는 쪽이 위)과
    위에서 그린다."""
    rng = np.random.default_rng(seed)
    box = Box((cells, cells, cells), 0.90 / cells)
    place = box.places()
    f = box.fields
    rough = noise(box.cells, 1.4, seed)
    fine = noise(box.cells, 0.8, seed + 1, 4.0)
    core = blob(place, (0, 0, 0.02), 0.055, 0.4) * np.clip(1 + 0.6 * rough + 0.6 * fine, 0.05, 3)
    f["smoke"][:] = core * 2.4
    fx, fy, fz = [np.zeros(box.cells, np.float32) for _ in range(3)]
    for way in directions(16, rng, 0.25):
        fast = rng.uniform(6.0, 30.0) * way[2] ** 1.3
        part = blob(place, way * rng.uniform(0.05, 0.085), rng.uniform(0.012, 0.026), 0.6)
        f["smoke"][:] = np.maximum(f["smoke"], part * rng.uniform(0.8, 2.2))
        for push, along in zip((fx, fy, fz), way):
            push += part * along * fast
    fz += core * 5.0
    box.push(fx, fy, fz)
    spread = np.clip(1 + 0.9 * rough + 0.7 * fine, 0, 4)
    stirred = [0.0, 0.004, 0.010, 0.02, 0.04, 0.08]

    def act(b, dt):
        t = b.time
        if stirred and t >= stirred[0]:
            stir(b, np.clip(f["smoke"], 0, 1), int(5000 * stirred.pop(0)) + 90, 1.5, 1.0)
        swell = 190.0 * np.exp(-(t / 0.016) ** 2) * np.clip(f["smoke"], 0, 1.2) * spread
        b.step(dt, weight=0.10 * smooth(0.2, 0.8, t), curl=7.0, swell=swell if t < 0.05 else None,
               drag=5.0 * np.exp(-t / 0.12) + 0.9)
        f["smoke"] *= np.exp(-dt * (0.4 + 2.0 * smooth(0.2, 1.1, t)))

    run(box, folder, [frame_time(k, count, life) for k in range(count)],
        lambda t: 0.0012 if t < 0.02 else 0.0025 if t < 0.08 else 0.006 if t < 0.3 else 0.014, act, look)


def wisp(folder, look, count=16, life=1.7, seed=41, cells=96):
    """쏘고 난 총구의 실연기: 가늘게 오르다가 흐트러진다."""
    box = Box((cells, cells, cells * 3 // 2), 0.36 / cells)
    place = box.places()
    f = box.fields
    spot = blob(place, (0, 0, 0.05), 0.013, 0.6)
    sway = [noise(box.cells, 2.4, seed + k, 1.0) for k in range(2)]

    def act(b, dt):
        t = b.time
        still = smooth(0.75, 0.45, t)
        turn = 0.012 * np.sin(t * 9.0) + 0.008 * np.sin(t * 21.0 + 1.0)
        source = blob(place, (turn, 0.008 * np.cos(t * 13.0), 0.045), 0.012, 0.6)
        f["smoke"] = np.maximum(f["smoke"], source * 1.0 * still)
        f["heat"] = np.maximum(f["heat"], source * still)
        b.push(sway[0] * dt * 0.10, sway[1] * dt * 0.10, np.zeros_like(spot))
        b.step(dt, rise=2.4, curl=1.6, drag=0.4)
        f["heat"] *= np.exp(-dt * 1.6)
        f["smoke"] *= np.exp(-dt * (0.25 + 1.6 * smooth(0.6, 1.7, t)))

    run(box, folder, [frame_time(k + 1, count + 1, life, 1.0) for k in range(count)], lambda t: 0.010, act, look)


# 총구 화염의 갈래: [앞(0)에서 벌어진 각도, 도는 각도, 빠르기, 굵기(m)]. 총구에서 앞이 z다.
def _rifle(rng):
    turn = rng.uniform(0, 72)
    return [(0, 0, 26, 0.010)] + [
        (rng.uniform(58, 74), turn + k * 72 + rng.uniform(-13, 13), rng.uniform(34, 74), rng.uniform(0.009, 0.012))
        for k in range(5)]


def _smg(rng):
    turn = rng.uniform(0, 120)
    return [(0, 0, 26, 0.010)] + [
        (rng.uniform(48, 70), turn + k * 120 + rng.uniform(-18, 18), rng.uniform(30, 58), 0.010) for k in range(3)]


def _pistol(rng):
    return [(rng.uniform(0, 9), rng.uniform(0, 360), 34, 0.012)] + [
        (rng.uniform(35, 75), k * 90 + rng.uniform(-35, 35), rng.uniform(14, 48), 0.009) for k in range(4)]


def _shotgun(rng):
    return [(rng.uniform(0, 8), rng.uniform(0, 360), 58, 0.018)] + [
        (rng.uniform(22, 52), k * 51 + rng.uniform(-20, 20), rng.uniform(36, 76), 0.014) for k in range(7)]


def _sniper(rng):
    # 큰 제퇴기: 좌우로 두 쌍씩.
    return [(0, 0, 30, 0.011)] + [
        (angle + rng.uniform(-5, 5), side + rng.uniform(-9, 9), rng.uniform(62, 84) * weight, 0.012)
        for side in (0, 180) for angle, weight in ((64, 0.85), (92, 1.0))]


def _quiet(rng):
    return [(rng.uniform(0, 12), rng.uniform(0, 360), 20, 0.009)] + [
        (rng.uniform(30, 70), rng.uniform(0, 360), rng.uniform(8, 18), 0.007) for _ in range(3)]


# 종류마다 [갈래, 뿜는 시간(초), 불길이 보이는 길이(m)].
FLASHES = {"rifle": (_rifle, 0.0085, 0.150), "smg": (_smg, 0.0080, 0.125), "pistol": (_pistol, 0.0080, 0.115),
           "shotgun": (_shotgun, 0.0085, 0.215), "sniper": (_sniper, 0.0090, 0.205), "quiet": (_quiet, 0.0060, 0.050)}


def flash(folder, look, kind, seed, cells=104, wide=0.54):
    """총구 화염 하나를 두 순간(막 터진 때, 흩어지는 때)으로. 불빛만 쓰므로 Cycles를 거치지 않고 옆과 앞에서 더해 그린다.
    가스는 나오자마자 식으므로 불길은 구멍에서 가장 밝고 끝으로 갈수록 가늘게 찢어진다."""
    jets_of, push_time, _reach = FLASHES[kind]
    rng = np.random.default_rng(seed)
    box = Box((cells, cells, cells), wide / cells)
    place = box.places()
    f = box.fields
    muzzle = np.array([0, 0, wide * 0.26])
    rough = [noise(box.cells, 1.1, seed + k, 4.0) for k in range(4)]
    jets = []
    for lean, turn, fast, thick in jets_of(rng):
        a, b = np.radians(lean), np.radians(turn)
        way = np.array([np.sin(a) * np.cos(b), np.sin(a) * np.sin(b), np.cos(a)])
        jets.append((way, fast * 2.1, blob(place, muzzle + way * (0.006 + thick), thick, 0.5),
                     rng.uniform(0.0, 0.25) * push_time))

    def act(b, dt):
        t = b.time
        # 폭압은 고르지 않다: 순간마다 다른 잡음으로 세기와 방향이 흔들린다.
        shake = rough[int(t * 1300) % 4]
        twist = rough[int(t * 900 + 1) % 4]
        for way, fast, part, stop in jets:
            if t >= push_time - stop:
                continue
            f["heat"] = np.maximum(f["heat"], part * np.clip(1.5 + 0.35 * shake, 0.6, 2.2))
            f["fuel"] = np.maximum(f["fuel"], part)
            for name, along in zip("uvw", way):
                cut = tuple(slice(None, -1) if name == n else slice(None) for n in "uvw")
                here = getattr(b, name)[cut]
                here += part * (along * fast * (1 + 0.30 * shake) + 0.20 * fast * twist - here) * 0.8
        f["fuel"] *= np.exp(-dt * 260.0)
        swell = 900.0 * np.clip(f["fuel"] * f["heat"], 0, 1) * np.clip(1 + 1.2 * shake, 0, 4)
        b.step(dt, curl=60.0, swell=swell, drag=30.0)
        f["heat"] = np.maximum(f["heat"] * np.exp(-dt * 190.0) - dt * 26.0, 0)

    run(box, folder, [push_time, push_time + 0.0028], lambda t: 0.0004, act, look)


@njit(parallel=True, fastmath=True)
def _march(smoke, heat, thick):
    """-y 쪽에서 본 간단한 그림(R 빛 받은 연기, G 불빛, B 가림)과 위에서 드는 빛의 그늘."""
    nx, ny, nz = smoke.shape
    out = np.zeros((nx, nz, 3), np.float32)
    shade = np.empty_like(smoke)
    for i in prange(nx):
        for j in range(ny):
            through = 0.0
            for k in range(nz - 1, -1, -1):
                through += smoke[i, j, k] * thick
                shade[i, j, k] = 0.65 * np.exp(-through) + 0.35 * np.exp(-through * 0.22)
    for i in prange(nx):
        for k in range(nz):
            left, lit, fire = 1.0, 0.0, 0.0
            for j in range(ny):
                part = 1.0 - np.exp(-smoke[i, j, k] * thick)
                lit += left * part * (0.15 + 0.85 * shade[i, j, k])
                hot = max(heat[i, j, k] - 0.12, 0.0)
                fire += left * hot * hot * 0.55
                left *= 1.0 - part
            out[i, k] = lit, fire, 1.0 - left
    return out


def picture(box, thick=None):
    thick = THICK.get(LOOKING, 9.0) * box.dx if thick is None else thick
    seen = _march(box.fields["smoke"], box.fields["heat"], thick)
    fire = np.clip(seen[..., 1:2], 0, 4)
    color = np.array([1.0, 0.36, 0.08]) * np.minimum(fire, 1) + np.array([0.3, 0.6, 0.4]) * np.clip(fire - 1, 0, 1)
    back = np.array([0.55, 0.62, 0.7]) * (1 - seen[..., 2:3])
    out = np.clip(back + seen[..., :1] * np.array([0.62, 0.58, 0.54]) + color, 0, 1)
    return (out.transpose(1, 0, 2)[::-1] * 255).astype(np.uint8)


# 간단한 그림의 짙은 정도(fx_light.py의 --thick과 맞춘다). 크기가 작은 장면일수록 진하다.
THICK = {"dust": 38.0, "wisp": 90.0, "puff": 9.0, "column": 4.0}
LOOKING = ""
SCENES = {"blast": blast, "column": column, "puff": puff, "dust": dust, "wisp": wisp}
for kind_name in FLASHES:
    for take in (1, 2):
        SCENES["flash_%s_%d" % (kind_name, take)] = (
            lambda folder, look, kind=kind_name, seed=take, **more: flash(folder, look, kind, seed * 17, **more))

if __name__ == "__main__":
    names = [name for name in sys.argv[2:] if not name.startswith("--")]
    for name in names:
        LOOKING = name
        shots = [] if "--look" in sys.argv else None
        extra = {k: int(v) for k, v in (a[2:].split("=") for a in sys.argv if a.startswith("--") and "=" in a)}
        SCENES[name](os.path.join(sys.argv[1], name), shots, **extra)
        if shots:
            from PIL import Image
            wide = 8
            rows = [np.hstack(shots[k:k + wide] + [np.zeros_like(shots[0])] * (wide - len(shots[k:k + wide])))
                    for k in range(0, len(shots), wide)]
            Image.fromarray(np.vstack(rows)).save(os.path.join(sys.argv[1], name + ".png"))
