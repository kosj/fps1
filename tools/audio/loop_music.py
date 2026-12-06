"""VARCO 음악(약 3분)에서 메뉴 반복 음악을 만든다.

같은 분위기가 이어지는 구간 [start, end)를 골라, 끝 다음 몇 초를 처음에 겹쳐(크로스페이드)
반복할 때 이음매가 들리지 않게 한다. start와 end는 구간 앞뒤 4초의 스펙트럼이 가장 닮은 곳을
찾아 정했다(README 참고).

    python3 tools/audio/loop_music.py <원본.mp3> <출력.ogg> <start 초> <end 초>
"""
import subprocess
import sys
import tempfile

import numpy as np
from scipy.io import wavfile

RATE = 44100
CROSSFADE = 1.5


def main():
    src, dst, start, end = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
    with tempfile.TemporaryDirectory() as tmp:
        raw = tmp + "/raw.wav"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", src, "-ac", "2", "-ar",
                        str(RATE), raw], check=True)
        _, x = wavfile.read(raw)
        x = x.astype(np.float64) / 32768.0
        a, b, fade = int(start * RATE), int(end * RATE), int(CROSSFADE * RATE)
        loop = x[a:b].copy()
        tail = x[b:b + fade]
        # 같은 세기로 이어지게 하는 크로스페이드(sin/cos).
        ramp = np.linspace(0.0, np.pi / 2, fade)[:, None]
        loop[:fade] = loop[:fade] * np.sin(ramp) + tail * np.cos(ramp)
        loop *= 10 ** (-1.5 / 20) / np.abs(loop).max()
        wavfile.write(tmp + "/loop.wav", RATE, (loop * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp + "/loop.wav", "-c:a",
                        "libvorbis", "-q:a", "3", dst], check=True)
    print(f"{dst}: {len(loop) / RATE:.1f}s")


if __name__ == "__main__":
    main()
