"""맵 화면의 밝기 검사. views.tscn이 찍은 <맵>_<번호>.png와 하늘 자리 그림(_sky.png)을 읽어
하늘을 뺀 화면이 기준 안에 드는지 본다: 가운데 밝기(중앙값) 90~150(실내는 60부터), 하얗게 날아간 점(240 이상) 1 % 이하,
검게 뭉갠 점(8 이하) 4 % 이하. 하나라도 벗어나면 1을 돌려준다.

실행: python3 tests/shots/check_luma.py build/views/*_[0-9].png   (numpy, Pillow)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

MEDIAN = (90, 150)
# 지붕 아래에서 찍은 장. 어두워도 되지만 구석의 적이 보여야 한다.
INSIDE = {"depot_3", "depot_4", "compound_4", "outpost_2", "outpost_4", "harbor_3", "refinery_3"}
INSIDE_MEDIAN = (60, 150)
CLIPPED = 1.0
CRUSHED = 4.0


def measure(path):
    image = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32)
    luma = image @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    mask_path = path.with_name(path.stem + "_sky.png")
    if mask_path.exists():
        mask = Image.open(mask_path).convert("L").resize(luma.shape[::-1], Image.NEAREST)
        land = luma[np.asarray(mask) < 128]
    else:
        land = luma.ravel()
    clipped = float((land >= 240).mean() * 100)
    crushed = float((land <= 8).mean() * 100)
    return float(np.median(land)), clipped, crushed


def main(names):
    failed = 0
    for name in names:
        path = Path(name)
        if path.stem.endswith("_sky"):
            continue
        median, clipped, crushed = measure(path)
        low, high = INSIDE_MEDIAN if path.stem in INSIDE else MEDIAN
        good = low <= median <= high and clipped <= CLIPPED and crushed <= CRUSHED
        failed += not good
        state = "ok  " if good else "FAIL"
        print(f"{state} {path.stem:14} median {median:5.0f}  clipped {clipped:5.2f} %  crushed {crushed:5.2f} %")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
