"""유체 장면(fx_sims.py)과 Cycles로 그린 것(fx_render.py)을 게임이 쓰는 그림 몇 장으로 묶는다.

python make_fx_sheets.py flash <장면 폴더> game/fx/fx_flash.png      총구 화염 여섯 가지(열만, 128픽셀 칸 8x6)
python make_fx_sheets.py volume <그린 폴더> game/fx      연기(fx_smoke.png), 폭발(fx_blast.png), 흐름(fx_flow.png)

처음부터 다시 만드는 순서(SIM, RENDER는 임시 폴더. 4코어에서 약 20분):
  python fx_sims.py SIM flash_{rifle,smg,pistol,shotgun,sniper,quiet}_{1,2} --cells=88
  python fx_sims.py SIM blast --cells=136; python fx_sims.py SIM puff --cells=96; python fx_sims.py SIM dust --cells=80
  python fx_sims.py SIM wisp --cells=72;   python fx_sims.py SIM column --cells=88
  python fx_light.py SIM/blast  RENDER/blast    --size=192 --from=3.9  --to=7.6  --glow=2.2
  python fx_light.py SIM/column RENDER/column   --size=256 --from=3.2  --to=10.5 --thick=4
  python fx_light.py SIM/puff   RENDER/puff     --size=192 --from=1.35 --to=2.6  --thick=3.6 --middle=1.32
  python fx_light.py SIM/dust   RENDER/dust     --size=192 --from=0.50 --to=0.92 --thick=13
  python fx_light.py SIM/dust   RENDER/dust_top --size=192 --from=0.52 --to=0.92 --thick=13 --view=top
  python fx_light.py SIM/wisp   RENDER/wisp     --size=192 --from=0.15 --to=0.36 --thick=34

연기와 폭발의 채널: R, B 빛을 받는 쪽(오른쪽과 위에서 비췄을 때와 반대쪽의 차이), G 밝기, A 가리는 정도.
폭발의 G는 0.4 위가 밝기, 아래가 열이다(0이 가장 뜨겁다). 셰이더는 game/fx/shaders/volume.gdshaderinc.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, zoom

KINDS = ["rifle", "smg", "pistol", "shotgun", "sniper", "quiet"]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def fit(image, size):
    out = zoom(image, size / image.shape[0], order=1 if size < image.shape[0] else 3)
    return np.clip(out, 0, None)


def frame(size):
    """칸 가장자리로 갈수록 0: 이웃 칸이 번져 들어오지 않는다."""
    axis = np.abs((np.arange(size) + 0.5) / size * 2 - 1)
    edge = np.maximum(axis[:, None], axis[None, :])
    return smooth(0.98, 0.86, edge)


# 풀이 상자에서 오려 쓰는 폭의 비율과, 옆 그림에서 총구의 자리.
VIEW, MUZZLE = 0.70, 0.16


def flash_views(path, kind, moment, cell):
    """[앞에서 본 불빛, 옆에서 본 불빛](0~1). 가스는 퍼지며 식으므로 구멍에서 먼 불은 갈래마다 다른 길이에서 꺼진다."""
    from fx_sims import FLASHES
    from fx_solver import noise
    data = np.load(path)
    heat = np.clip(np.asarray(data["heat"], np.float32), 0, 1.6)
    n, dx = heat.shape[0], float(data["dx"])
    axis = (np.arange(n) + 0.5) * dx
    x, y, z = np.meshgrid(axis - n * dx / 2, axis - n * dx / 2, axis - n * dx * 0.26, indexing="ij")
    far = np.sqrt(x * x + y * y + z * z) / FLASHES[kind][2]
    ragged = 1 + 0.24 * noise(heat.shape, 1.6, 77 + moment, 3.0) + 0.05 * noise(heat.shape, 1.0, 78, 8.0)
    left = smooth(1.0, 0.18, far * np.clip(ragged, 0.4, 2)) if moment == 0 else smooth(1.15, 0.45, far * np.clip(ragged, 0.4, 2))
    glow = (heat * left) ** 1.5 * (1.0 if moment == 0 else 0.9)
    seen = []
    for part, view in enumerate((glow.sum(2).T[::-1], glow.sum(1)[::-1])):
        # 얇은 자락도 보이되 속만 하얗게: 두께를 로그처럼 누른다.
        value = 1 - np.exp(-(gaussian_filter(view, 0.55) * 90.0 * dx) ** 0.9)
        # 총구 둘레만 오려 쓴다. 옆 그림은 총구가 왼쪽 MUZZLE 자리에 온다(muzzle_flash.gd의 MUZZLE).
        wide = n * VIEW
        first = n / 2 - wide / 2 if part == 0 else n * 0.26 - wide * MUZZLE
        pick = first + (np.arange(cell * 2) + 0.5) / (cell * 2) * wide - 0.5
        rows_ = n / 2 - wide / 2 + (np.arange(cell * 2) + 0.5) / (cell * 2) * wide - 0.5
        value = map_coordinates(value, np.meshgrid(rows_, pick, indexing="ij"), order=3, mode="constant")
        seen.append(np.clip(value, 0, 1))
    return seen


def flash(source, target, cell=128):
    sheet = np.zeros((cell * len(KINDS), cell * 8), np.float32)
    for row, kind in enumerate(KINDS):
        for take in (1, 2):
            for moment in (0, 1):
                path = os.path.join(source, "flash_%s_%d" % (kind, take), "%03d.npz" % moment)
                for part, seen in enumerate(flash_views(path, kind, moment, cell)):
                    column = (take - 1) * 4 + moment * 2 + part
                    sheet[row * cell:(row + 1) * cell, column * cell:(column + 1) * cell] = fit(seen, cell) * frame(cell)
    Image.fromarray((np.clip(sheet, 0, 1) * 255).round().astype(np.uint8), "L").save(target, optimize=True)


# 그림 한 장에 놓는 차례: [그린 폴더, 첫 칸, 장면 수].
SMOKE = [("puff", 0, 16), ("dust", 16, 16), ("dust_top", 32, 16), ("wisp", 48, 16)]
BLAST = [("blast", 0, 32), ("column", 32, 16)]
HEAT_TO, FLOW_REACH = 0.40, 0.25


# 풀이 상자의 천장(m). 연기가 여기까지 오르면 칼로 자른 듯 보이므로 그 아래에서 옅어지게 한다.
ROOF = {"blast": 6.4, "column": 12.4}


def lit_frame(data, cell, hot, roof=0.0):
    """여섯 방향에서 비춘 그림을 네 채널로."""
    alpha = np.clip(np.nan_to_num(data["alpha"]), 0, 1)
    lights = np.clip(np.nan_to_num(data["lights"]), 0, 8)
    soft = lights.shape[1] / 256
    # 적은 표본으로 그린 알갱이를 지운다. 가림은 매끈하므로 거의 그대로 둔다.
    lights = np.stack([gaussian_filter(one, 1.5 * soft) for one in lights])
    cover = gaussian_filter(alpha, 1.5 * soft) + 1e-3
    right, left, top, bottom, front, back = lights / cover
    mean = (right + left + top + bottom + front + back) / 6
    across = (right - left) / (right + left + 0.04)
    upward = (top - bottom) / (top + bottom + 0.04)
    alpha = fit(gaussian_filter(alpha, 0.5 * soft), cell) * frame(cell)
    if roof > 0.0:
        # 바닥에 닿는 자리도 풀어 둔다. 거기는 땅의 먼지가 덮는다.
        alpha *= smooth(0.055, 0.13, 1 - (np.arange(cell) + 0.5) / cell)[:, None]
        height = (1 - (np.arange(cell) + 0.5) / cell - 0.06) * float(data["wide"])
        alpha *= smooth(roof, roof * 0.74, height)[:, None]
    out = [fit(across + 1, cell) - 1, fit(mean, cell), fit(upward + 1, cell) - 1]
    seen = smooth(0.0, 0.06, alpha)
    r, b = 0.5 + 0.5 * np.clip(out[0] * 1.15, -1, 1) * seen, 0.5 + 0.5 * np.clip(out[2] * 1.15, -1, 1) * seen
    g = np.clip(out[1] / BRIGHT, 0, 1)
    if hot:
        fire = fit(gaussian_filter(np.clip(np.nan_to_num(data["fire"]), 0, 50), 0.4 * soft), cell) * frame(cell)
        # 불덩이의 골은 둘레의 불에 싸여 더 뜨겁고, 튀어나온 마루는 그을음이 먼저 앉는다. 앞에서 비춘 빛의 결로 안다.
        lumps = gaussian_filter(front, 0.8 * soft)
        crest = fit(lumps / (gaussian_filter(lumps, 9 * soft) + 0.02), cell)
        fine = fit(lumps / (gaussian_filter(lumps, 3 * soft) + 0.02), cell)
        rows = (1 - (np.arange(cell) + 0.5) / cell - 0.06)[:, None]
        across_ = ((np.arange(cell) + 0.5) / cell - 0.5)[None, :]
        core = np.exp(-(across_ ** 2 + (rows - 0.14) ** 2) / 0.035)
        fire = fire * np.clip(1 + 1.9 * (1 - crest) + 1.4 * (1 - fine), 0.35, 2.4) * (0.7 + 0.9 * core)
        heat = 1 - np.exp(-(fire * hot) ** 0.80)
        heat = np.clip((heat - 0.07) / 0.90, 0, 1)
        # 연기에서 불로 넘어가는 자리는 어두운 그을음을 지난다: 불의 가장자리에 흰 테가 생기지 않는다.
        lit = smooth(0.0, 0.14, heat)
        g = HEAT_TO + (1 - HEAT_TO) * g * (1 - lit) - HEAT_TO * heat
        alpha = np.maximum(alpha, smooth(0.05, 0.45, heat))
    return np.stack([r, g, b, alpha], axis=-1)


# 여섯 방향의 평균이 이만큼이면 G가 가득 찬다.
BRIGHT = 0.82
# 폭발의 불빛에 곱하는 노출.
HOT = 1.7


def volume(source, target):
    flow_sheet = np.full((14 * 32, 8 * 32, 3), 0.5, np.float32)
    for name, parts, rows, cell, shift in (("smoke", SMOKE, 8, 128, 0), ("blast", BLAST, 6, 192, 8)):
        sheet = np.zeros((rows * cell, 8 * cell, 4), np.float32)
        sheet[..., [0, 2]] = 0.5
        for folder, first, count in parts:
            if not os.path.isdir(os.path.join(source, folder)):
                print("no", folder)
                continue
            files = [np.load(os.path.join(source, folder, "%03d.npz" % k)) for k in range(count)]
            for k, data in enumerate(files):
                y, x = divmod(first + k, 8)
                hot = HOT if folder == "blast" else 0.0
                sheet[y * cell:(y + 1) * cell, x * cell:(x + 1) * cell] = lit_frame(data, cell, hot, ROOF.get(folder, 0.0))
                if k + 1 == count:
                    continue
                after = files[k + 1]
                w0, w1, dt = float(data["wide"]), float(after["wide"]), float(after["time"] - data["time"])
                speed = 0.5 * (data["flow"] * w0 + after["flow"] * w1)
                axis = (np.arange(64) + 0.5) / 64 - 0.5
                spot = np.stack(np.meshgrid(axis, -axis))
                # 바닥에 선 그림은 바닥을 붙들고 커진다.
                base = -0.44 if folder in ("blast", "column", "dust", "wisp") else 0.0
                spot[1] -= base
                move = speed * dt / w1 + spot * (w0 / w1 - 1)
                move = np.stack([gaussian_filter(m, 1.5)[::2, ::2] for m in move]) * frame(32)
                y += shift
                part = flow_sheet[y * 32:(y + 1) * 32, x * 32:(x + 1) * 32]
                part[..., 0] = 0.5 + 0.5 * np.clip(move[0] / FLOW_REACH, -1, 1)
                part[..., 1] = 0.5 - 0.5 * np.clip(move[1] / FLOW_REACH, -1, 1)
        # 가림을 32단으로 나눠 넣는다: 눈에 띄지 않고 파일이 작다.
        sheet[..., 3] = np.round(sheet[..., 3] * 32) / 32
        image = (np.clip(sheet, 0, 1) * 255).round().astype(np.uint8)
        Image.fromarray(image, "RGBA").save(os.path.join(target, "fx_%s.png" % name), optimize=True)
    Image.fromarray((flow_sheet * 255).round().astype(np.uint8), "RGB").save(
        os.path.join(target, "fx_flow.png"), optimize=True)


if __name__ == "__main__":
    {"flash": flash, "volume": volume}[sys.argv[1]](*sys.argv[2:])
