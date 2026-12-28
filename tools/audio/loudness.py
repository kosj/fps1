#!/usr/bin/env python3
"""효과음·음악의 음량을 잰다(ffmpeg ebur128): 통합 LUFS, 최대 순간 LUFS, 트루 피크(dBTP), 길이.

  python3 tools/audio/loudness.py game/audio [> 표.md]

짧은 소리는 통합 LUFS가 나오지 않으므로(-70) 최대 순간(400 ms) 값으로 비교한다.
"""
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


def measure(path):
    # 0.4초보다 짧은 소리도 재도록 뒤에 무음을 붙인다.
    run = subprocess.run(
        ["ffmpeg", "-nostats", "-hide_banner", "-i", str(path), "-af",
         "apad=pad_dur=0.5,ebur128=peak=true:framelog=verbose", "-f", "null", "-"],
        capture_output=True, text=True, env={"PATH": "/usr/local/bin:/usr/bin:/bin"})
    text = run.stderr
    length = re.search(r"Duration: (\d+):(\d+):([\d.]+)", text)
    seconds = int(length[1]) * 3600 + int(length[2]) * 60 + float(length[3]) if length else 0
    channels = "stereo" if "stereo" in text else "mono"
    summary = text[text.rfind("Summary:"):]
    integrated = re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", summary)
    peak = re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", summary)
    verbose = subprocess.run(
        ["ffmpeg", "-nostats", "-hide_banner", "-loglevel", "info", "-i", str(path), "-af",
         "apad=pad_dur=0.5,ebur128=framelog=info", "-f", "null", "-"],
        capture_output=True, text=True, env={"PATH": "/usr/local/bin:/usr/bin:/bin"}).stderr
    momentary = [float(x) for x in re.findall(r"M:\s*(-?[\d.]+) S:", verbose)]
    return (path, seconds, channels, integrated[1] if integrated else "?",
            "%.1f" % max(momentary) if momentary else "?", peak[1] if peak else "?")


def main():
    files = sorted(Path(sys.argv[1]).rglob("*.ogg"))
    print("| file | s | ch | integrated LUFS | max momentary LUFS | true peak dBTP |")
    print("|---|---|---|---|---|---|")
    with ThreadPoolExecutor(2) as pool:
        for path, seconds, channels, integrated, momentary, peak in pool.map(measure, files):
            print(f"| {path} | {seconds:.2f} | {channels} | {integrated} | {momentary} | {peak} |")


if __name__ == "__main__":
    main()
