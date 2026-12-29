"""make_sky.py가 만든 하늘 사진을 게임의 톤 커브에 맞춰 다시 매긴다: maps/sky/<맵>_sky.jpg.

사진은 이미 톤매핑을 마친 것인데 게임이 ACES로 한 번 더 누르므로 구름이 뿌옇게 뜬다. 여기서 맵의 노출과 커브를 거꾸로
풀어 두면 화면에 사진 그대로의 대비가 나온다. 아울러
- 지평선의 띠(반사로 채운 아래쪽)를 옆으로 펴서 세로 줄무늬를 없애고 안개 색으로 녹인다.
- 해가 원반으로 찍힌 사진은 해를 지우고 둥글게 번지는 흰 해를 새로 그린다(refinery).
- 구름이 없는 안개 하늘에는 다른 하늘의 구름 결을 옅게 얹는다(outpost).

    python grade_sky.py <원본 폴더> maps/sky      numpy, opencv. 원본은 make_sky.py의 결과(git 기록 b4df311의 maps/sky)
"""

import sys

import cv2
import numpy as np

# exposure는 맵의 tonemap_exposure, haze는 fog_light_color, gain은 사진의 밝기, contrast는 대비.
SKIES = {
    "depot": {"exposure": 1.1, "haze": (0.72, 0.76, 0.82), "gain": 0.97, "contrast": 1.05},
    "compound": {"exposure": 1.15, "haze": (0.84, 0.79, 0.72), "gain": 0.95, "contrast": 1.12},
    "outpost": {"exposure": 1.0, "haze": (0.70, 0.73, 0.78), "gain": 1.03, "contrast": 0.96,
        "clouds": ("harbor", 0.55)},
    "harbor": {"exposure": 1.35, "haze": (0.62, 0.66, 0.70), "gain": 0.95, "contrast": 1.14},
    "refinery": {"exposure": 1.05, "haze": (0.82, 0.76, 0.67), "gain": 0.96, "contrast": 1.10,
        "sun": (0.5999, 0.4868, 0.4450)},
}
WHITE = 6.0


def curve(x):
    """고도의 ACES(회색)."""
    def fit(v):
        v = v * 1.8
        return (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081)
    return fit(x) / fit(np.float64(WHITE))


def untoned(light, exposure):
    """화면에 light(선형)로 보이려면 장면에 있어야 할 빛."""
    steps = np.linspace(0, 1, 4096) ** 2 * WHITE
    return np.interp(light, curve(steps), steps) / exposure


def linear(v):
    return np.where(v < 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def encoded(v):
    v = np.clip(v, 0, 1)
    return np.where(v < 0.0031308, v * 12.92, 1.055 * v ** (1 / 2.4) - 0.055)


def load(folder, name):
    return cv2.imread("%s/%s_sky.jpg" % (folder, name))[..., ::-1].astype(np.float64) / 255


def draw_sun(sky, at):
    """찍힌 해를 둘레의 하늘로 메우고, 가운데가 희고 넓게 번지는 해를 그린다. at은 (u, 찍힌 v, 새로 놓을 v)."""
    tall, wide = sky.shape[:2]
    y, x = np.mgrid[0:tall, 0:wide]
    around = lambda v: np.hypot(((x / wide - at[0] + 0.5) % 1 - 0.5) * 360, (y / tall - v) * 180)
    old = around(at[1])
    hole = (old < 1.6).astype(np.uint8)
    byte = (sky[..., ::-1] * 255).astype(np.uint8)
    sky = cv2.inpaint(byte, hole, 9, cv2.INPAINT_TELEA)[..., ::-1] / 255.0
    away = around(at[2])
    glow = 0.30 * np.exp(-(away / 9.0) ** 1.2) + 0.35 * np.exp(-(away / 2.6) ** 1.5) + 1.2 * (away < 0.62)
    glow = cv2.GaussianBlur(glow, (0, 0), 1.1)[..., None]
    return 1 - (1 - sky) * (1 - np.clip(glow * np.array([1.0, 0.97, 0.90]), 0, 1))


def main():
    source, target = sys.argv[1:3]
    for name, spec in SKIES.items():
        sky = load(source, name)
        tall, wide = sky.shape[:2]
        if "clouds" in spec:
            other, share = spec["clouds"]
            grey = load(source, other).mean(-1)
            fine = grey / cv2.GaussianBlur(grey, (0, 0), 90) - 1
            v = np.arange(tall)[:, None] / tall
            keep = np.clip((0.5 - v) / 0.06, 0, 1) * share
            sky = np.clip(sky * (1 + (fine * keep)[..., None]), 0, 1)
        if "sun" in spec:
            sky = draw_sun(sky, spec["sun"])
        # 지평선의 띠: 옆으로 넓게 펴고 안개 색으로 녹인다.
        flat = cv2.GaussianBlur(np.concatenate([sky, sky, sky], 1), (0, 0), 60, sigmaY=2)[:, wide: 2 * wide]
        v = np.arange(tall) / tall
        melt = np.clip((v - 0.42) / 0.07, 0, 1)[:, None, None] ** 1.5
        haze = np.array(spec["haze"])
        sky = sky * (1 - melt) + (flat * 0.45 + haze * 0.55) * melt
        fade = np.clip((v - 0.485) / 0.02, 0, 1)[:, None, None] * np.clip((0.60 - v) / 0.06, 0, 1)[:, None, None]
        sky = sky * (1 - fade) + haze * fade
        light = linear(np.clip(sky, 0, 1)) * spec["gain"]
        pivot = 0.36
        light = pivot * (np.maximum(light, 1e-5) / pivot) ** spec["contrast"]
        back = untoned(light, spec["exposure"])
        out = (encoded(back) * 255 + 0.5).astype(np.uint8)
        path = "%s/%s_sky.jpg" % (target, name)
        cv2.imwrite(path, out[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 90])
        # 맵의 fog_light_color에 적을 값: 땅의 안개가 하늘과 먼 경치의 안개와 같은 색으로 보인다.
        print(name, "fog", encoded(untoned(linear(haze), spec["exposure"])).round(3))
        print(name, "mean", back[: tall // 2].mean((0, 1)).round(3), "was", linear(load(source, name))[: tall // 2].mean((0, 1)).round(3))


if __name__ == "__main__":
    main()
