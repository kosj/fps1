"""소매 주름의 높이(m)를 만든다. build_arms.py가 큰 굴곡은 메시에, 나머지는 노멀 맵에 쓴다(numpy, scipy).

배열의 가로가 팔의 길이(왼쪽이 손목), 세로가 둘레(위아래가 이어진다). 값은 매끈한 관에서 나온 높이다.

천은 눌리면 마름모꼴로 접힌다: 팔을 반쯤 도는 활 모양 주름이 한 줄에 셋씩, 줄마다 어긋나게 선다. 손목과
팔꿈치에 많이 모이고 그 사이는 느슨하다. 주름마다 한쪽은 완만하고 한쪽은 가파르다.
"""
import numpy as np
from scipy import ndimage

LONG, ROUND = 1024, 512
## 팔의 길이와 둘레(m).
LENGTH, GIRTH = 0.558, 0.286


def soft_max(a, b, width):
    share = np.clip(0.5 + 0.5 * (a - b) / width, 0.0, 1.0)
    return b + (a - b) * share + width * share * (1.0 - share)


def noise(cells, seed, octaves=3):
    """둘레로 이어지는 부드러운 잡음(-1~1). cells는 [길이, 둘레]의 칸 수."""
    random = np.random.default_rng(seed)
    total, weight = np.zeros((ROUND, LONG)), 0.0
    for octave in range(octaves):
        wide, high = cells[0] * 2 ** octave, cells[1] * 2 ** octave
        coarse = random.random((high, wide + 3))
        ys = np.arange(ROUND) / ROUND * high
        xs = 1.0 + np.arange(LONG) / LONG * wide
        total += ndimage.map_coordinates(coarse, np.meshgrid(ys, xs, indexing="ij"), order=3,
                                         mode="grid-wrap") * 0.5 ** octave
        weight += 0.5 ** octave
    return total / weight * 2.0 - 1.0


def ridge(across, sharp):
    """주름의 단면: 꼭대기가 둥글고, 앞쪽(손목)이 가파르고 뒤쪽이 완만하다. across는 폭으로 나눈 거리."""
    side = np.where(across < 0.0, across * sharp, across)
    return np.exp(-np.abs(side) ** 1.7)


def folds():
    rng = np.random.default_rng(11)
    y = (np.arange(LONG) + 0.5) / LONG * LENGTH
    around = (np.arange(ROUND) + 0.5) / ROUND * GIRTH
    along, wide = np.meshgrid(y, around)
    # 자리를 흔들어 주름이 자로 그은 듯하지 않게 한다.
    along = along + 0.0055 * noise((7, 3), 5) + 0.0016 * noise((26, 12), 6)
    height = np.full(along.shape, -0.0012)
    place, row = 0.012, 0
    while place < LENGTH + 0.03:
        # 손목 바로 뒤와 팔꿈치(약 0.27 m)에서 촘촘하고 높다.
        bunch = max(np.exp(-(place / 0.055) ** 2), 0.85 * np.exp(-((place - 0.27) / 0.07) ** 2))
        gap = 0.034 - 0.013 * bunch
        count = 3
        for fold in range(count):
            center = (fold + 0.5 * (row % 2) + rng.uniform(-0.17, 0.17)) / count * GIRTH
            at = place + rng.uniform(-0.2, 0.2) * gap
            reach = GIRTH / count * rng.uniform(0.62, 0.98)
            tall = (0.0030 + 0.0026 * bunch) * rng.uniform(0.65, 1.15)
            thick = (0.0085 + 0.0030 * (1.0 - bunch)) * rng.uniform(0.8, 1.2)
            tilt = rng.uniform(0.08, 0.34) * (1.0 if (row + fold) % 2 else -1.0)
            bow = rng.uniform(-3.2, 3.2)
            side = (wide - center + GIRTH / 2) % GIRTH - GIRTH / 2
            line = along - at - tilt * side - bow * side * side
            fade = np.clip(1.0 - (np.abs(side) / reach) ** 2.2, 0.0, 1.0)
            bump = tall * fade * ridge(line / (thick * (0.55 + 0.45 * fade)), rng.uniform(1.3, 2.1))
            height = soft_max(height, bump - 0.0012, 0.0010)
        place += gap
        row += 1
    # 주름 사이를 비스듬히 잇는 잔주름과 천의 울퉁불퉁함.
    fine = 1.0 - np.abs(noise((22, 7), 31, 2)) * 2.4
    height = height + 0.0007 * np.clip(fine, 0.0, 1.0) ** 2 * (0.6 + 0.4 * noise((5, 3), 8))
    height = height + 0.0011 * noise((6, 3), 41, 2)
    # 소매 끝단에 물려 들어가는 곳은 납작하다.
    hold = np.clip((np.arange(LONG) + 0.5) / LONG * LENGTH / 0.010, 0.0, 1.0)
    return 1.25 * ndimage.gaussian_filter(height, 1.2, mode=("wrap", "nearest")) * hold
