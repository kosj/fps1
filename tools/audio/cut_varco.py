"""VARCO Sound 생성물에서 쓸 소리만 잘라 게임용 OGG로 만든다.

VARCO는 한 파일에 같은 소리를 여러 번(테이크 여러 개) 담아 주는 일이 많아서, 쓸 구간을 골라
잘라 쓴다. 구간마다 소리가 시작하는 곳을 찾아 앞을 다듬고, 끝은 잦아드는 곳에서 짧게 줄인다.
여러 구간을 이어 하나의 소리(예: 탄창 빼기 + 장전)를 만들 수도 있다.

    python3 tools/audio/cut_varco.py <원본 폴더> <출력 폴더> [이름 ...]

MANIFEST: 이름 → (구간 목록, 옵션). 구간은 (파일, 시작 초, 끝 초, 붙일 시각 초).
옵션: peak(dB, 기본 -3), fade(끝 페이드 ms, 기본 30), hp(고역 통과 Hz), lp(저역 통과 Hz),
loop(True면 자르지 않고 그대로 반복용으로 저장).
"""
import os
import subprocess
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

RATE = 44100

MANIFEST = {
    # 무기
    "suppressed": ([("gunshot_muffle_5.wav", 0.05, 0.45, 0.0)], {"fade": 60}),
    "mag_out": ([("mag_release_2.wav", 0.04, 0.26, 0.0)], {"peak": -4}),
    "mag_in": ([("rifle_reload_2.wav", 2.33, 2.75, 0.0),
                ("rifle_reload_3.wav", 4.55, 4.9, 0.3)], {"peak": -3}),
    "pistol_in": ([("mag_insert_3.wav", 2.72, 2.95, 0.0),
                   ("mag_insert_4.wav", 2.85, 3.1, 0.22)], {"peak": -4}),
    "shell_in": ([("shotgun_load_3.wav", 0.2, 0.42, 0.0)], {"peak": -4}),
    "pump": ([("shotgun_rack_2.wav", 0.04, 0.6, 0.0)], {"peak": -3, "fade": 80}),
    "bolt": ([("sniper_bolt_2.wav", 0.05, 0.55, 0.0),
              ("sniper_bolt_2.wav", 1.42, 1.85, 0.42)], {"peak": -3}),
    "equip": ([("rifle_draw_4.wav", 0.08, 0.5, 0.0)], {"peak": -6}),
    # 맞힘·킬 피드백
    "hitmarker": ([("hitmarker_tick_3.wav", 0.04, 0.22, 0.0)], {"peak": -3, "fade": 40, "hp": 900}),
    "headshot": ([("helmet_bullet_5.wav", 0.0, 0.35, 0.0)], {"peak": -3, "fade": 80}),
    "kill": ([("kill_confirm_2.wav", 0.1, 0.85, 0.0)], {"peak": -3, "fade": 120, "hp": 60}),
    "hurt": ([("bullet_impact_1.wav", 0.02, 0.35, 0.0)], {"peak": -3, "fade": 60}),
    # 탄착(콘크리트) 세 가지
    "impact_1": ([("bullet_impact_3.wav", 0.05, 0.6, 0.0)], {"peak": -3, "fade": 120}),
    "impact_2": ([("bullet_impact_1 (1).wav", 0.04, 0.55, 0.0)], {"peak": -3, "fade": 120}),
    "impact_3": ([("bullet_impact_1 (1).wav", 1.03, 1.6, 0.0)], {"peak": -3, "fade": 120}),
    # 움직임
    "land": ([("soldier_jump_1.wav", 0.0, 0.42, 0.0)], {"peak": -3, "fade": 80}),
    "slide": ([("soldier_slide_3.wav", 0.3, 1.5, 0.0)], {"peak": -4, "fade": 250}),
    "vault": ([("soldier_vault_3.wav", 0.12, 0.62, 0.0),
               ("soldier_vault_3.wav", 1.05, 1.25, 0.36)], {"peak": -4}),
    # 수류탄·근접
    "pin": ([("grenade_pull_1.wav", 1.22, 1.45, 0.0)], {"peak": -4}),
    "throw": ([("cloth_whoosh_3.wav", 0.02, 0.3, 0.0)], {"peak": -4, "fade": 60}),
    "bounce": ([("grenade_bounce_2.wav", 0.05, 0.24, 0.0)], {"peak": -3}),
    "flashbang": ([("flashbang_bang_1.wav", 0.02, 1.6, 0.0)], {"peak": -1, "fade": 400}),
    # 킬스트릭·메달·메뉴
    "streak_ready": ([("radio_alert_2.wav", 0.07, 0.5, 0.0)], {"peak": -4, "fade": 60}),
    "uav": ([("sonar_ping_3.wav", 0.02, 2.0, 0.0)], {"peak": -4, "fade": 600}),
    "jam": ([("radio_jam_2.wav", 0.02, 1.0, 0.0)], {"peak": -6, "fade": 150}),
    "alarm": ([("klaxon_alarm_1.wav", 0.0, 0.38, 0.0),
               ("klaxon_alarm_1.wav", 2.74, 3.12, 0.5)], {"peak": -4, "fade": 120}),
    "tag": ([("tag_clink_1.wav", 0.0, 0.25, 0.0),
             ("tag_clink_4.wav", 4.12, 4.42, 0.12)], {"peak": -4, "fade": 80}),
    "jet_flyby": ([("jet_flyby_3.wav", 0.9, 5.6, 0.0)], {"peak": -2, "fade": 800}),
    "medal": ([("medal_chime_4.wav", 0.1, 0.9, 0.0)], {"peak": -4, "fade": 200}),
    "level_up": ([("level_up_3.wav", 0.2, 4.3, 0.0)], {"peak": -3, "fade": 700}),
    "ui_click": ([("button_click_4.wav", 0.02, 0.14, 0.0)], {"peak": -4, "fade": 20}),
    "shot_distant": ([("distant_gunshot_4.wav", 0.04, 1.3, 0.0)], {"peak": -3, "fade": 300}),
    # 맵 배경음: VARCO 반복(looping) 결과를 자르지 않고 그대로 반복용으로 쓴다.
    "ambience_refinery": ([("refinery_ambience_2_loop_1.wav", 0.0, 0.0, 0.0)], {"loop": True}),
    "ambience_harbor": ([("harbor_ambience_3_loop_1.wav", 0.0, 0.0, 0.0)], {"loop": True}),
    "ambience_yard": ([("depot_ambience_2_loop_1.wav", 0.0, 0.0, 0.0)], {"loop": True}),
}
# 발소리: 한 파일에 든 여러 걸음을 하나씩 잘라 변형으로 쓴다(자동으로 찾는다).
STEP_SOURCES = ["boot_step_2.wav", "boot_step_1.wav"]
STEP_COUNT = 6


def load(path):
    sr, x = wavfile.read(path)
    if x.dtype.kind == "i":
        x = x / float(np.iinfo(x.dtype).max)
    x = x.astype(np.float64)
    if x.ndim > 1:
        x = x.mean(axis=1)
    if sr != RATE:
        n = int(round(len(x) * RATE / sr))
        x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)
    return x


def envelope(x, ms=5):
    n = max(1, int(RATE * ms / 1000))
    return np.sqrt(np.convolve(x * x, np.ones(n) / n, "same"))


def tighten(seg):
    """소리가 시작하기 직전부터, 잦아드는 곳(-45 dB)까지만 남긴다."""
    env = envelope(seg)
    peak = env.max() + 1e-12
    on = np.nonzero(env > peak * 0.03)[0]
    start = max(0, on[0] - int(RATE * 0.004))
    tail = np.nonzero(env > peak * 0.0056)[0]
    end = min(len(seg), tail[-1] + int(RATE * 0.01))
    return seg[start:end]


def render(parts, opts, src):
    if opts.get("loop"):
        # 반복용: 앞뒤를 자르거나 페이드하지 않는다(VARCO looping이 이음매를 맞춰 준다). 다만
        # 끝 50 ms에 처음 50 ms를 겹쳐 이음매에서 파형이 끊기지 않게 하고, 피크만 맞춘다.
        x = load(os.path.join(src, parts[0][0]))
        n = int(RATE * 0.05)
        out = x[n:].copy()
        ramp = np.linspace(0.0, np.pi / 2, n)
        out[-n:] = x[-n:] * np.cos(ramp) + x[:n] * np.sin(ramp)
        return out * 10 ** (opts.get("peak", -3) / 20) / (np.abs(out).max() + 1e-12)
    pieces = []
    for name, a, b, at in parts:
        x = load(os.path.join(src, name))
        pieces.append((tighten(x[int(a * RATE):int(b * RATE)]), at))
    length = max(int(at * RATE) + len(p) for p, at in pieces)
    out = np.zeros(length)
    for p, at in pieces:
        i = int(at * RATE)
        out[i:i + len(p)] += p
    return finish(out, opts)


def finish(out, opts):
    if opts.get("hp"):
        out = sosfilt(butter(2, opts["hp"], "highpass", fs=RATE, output="sos"), out)
    if opts.get("lp"):
        out = sosfilt(butter(2, opts["lp"], "lowpass", fs=RATE, output="sos"), out)
    fade_in = int(RATE * 0.002)
    out[:fade_in] *= np.linspace(0, 1, fade_in)
    fade = min(len(out), int(RATE * opts.get("fade", 30) / 1000))
    out[-fade:] *= np.linspace(1, 0, fade) ** 2
    out *= 10 ** (opts.get("peak", -3) / 20) / (np.abs(out).max() + 1e-12)
    return out


def steps(src):
    """발소리 파일에서 걸음을 찾아 힘이 큰 것(150 ms 에너지)부터 STEP_COUNT개.
    한 걸음에서 시작점이 두 번 잡히지 않게 0.25초 안의 시작점은 하나로 본다."""
    found = []
    for name in STEP_SOURCES:
        x = load(os.path.join(src, name))
        env = envelope(x, 10)
        loud = env > env.max() * 0.12
        last = -RATE
        for e in np.flatnonzero(np.diff(loud.astype(int)) == 1):
            if e - last < RATE * 0.25:
                continue
            last = e
            seg = tighten(x[max(0, e - int(RATE * 0.03)):e + int(RATE * 0.3)])
            energy = np.sqrt((seg[:int(RATE * 0.15)] ** 2).mean())
            found.append((energy, seg))
    found.sort(key=lambda f: -f[0])
    return [finish(seg[:int(RATE * 0.28)], {"peak": -3, "fade": 60})
            for _, seg in found[:STEP_COUNT]]


def save(samples, path):
    tmp = path + ".wav"
    wavfile.write(tmp, RATE, (np.clip(samples, -1, 1) * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp, "-c:a", "libvorbis",
                    "-q:a", "5", path], check=True)
    os.remove(tmp)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    only = set(sys.argv[3:])
    os.makedirs(dst, exist_ok=True)
    for name, (parts, opts) in MANIFEST.items():
        if not only or name in only:
            out = render(parts, opts, src)
            save(out, os.path.join(dst, name + ".ogg"))
            print(f"{name}: {len(out) / RATE:.2f}s")
    if not only or "step" in only:
        for i, seg in enumerate(steps(src)):
            save(seg, os.path.join(dst, f"step_{i + 1}.ogg"))
            print(f"step_{i + 1}: {len(seg) / RATE:.2f}s")


if __name__ == "__main__":
    main()
