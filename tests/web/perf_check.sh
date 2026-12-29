#!/usr/bin/env bash
# 웹 빌드의 성능을 브라우저에서 잰다. 봇 경기를 바로 열고 PERF 줄(game/core/perf_log.gd)을 모아 한도와 견준다.
#
#   [CHROME=/경로/chrome] [SLOWDOWN=4] [BOTS=9] [COUNT=14] tests/web/perf_check.sh [사이트 폴더=build/site] [맵=depot]
#
# GPU가 없는 기계(CI)에서는 그림을 CPU로 그리므로 fps와 ms는 그때그때 다르고 뜻이 없다. 그래서 기계가 달라도
# 비슷한 것만 한도로 삼는다:
# - units: 60Hz 한 틱(규칙, 봇, 판정)의 가운데 값이, 같은 페이지에서 0.5초마다 잰 고정된 일의 몇 배인지. 둘 다 같은
#   브라우저의 같은 스레드에서 도니 러너가 느리거나 바쁘면 함께 느려진다. 다른 일로 꽉 찬 컴퓨터(코어 넷에
#   부하 28~36)에서 맵 다섯을 잰 값이 3.8~4.6이라 한도를 그 두 배로 두었다: 틱이 두 배로 무거워지면 잡는다.
# - draws, tris, video: 그리는 양은 기계의 빠르기보다 경기가 얼마나 나아갔는지를 따른다(시체, 탄흔, 킬 로그).
#   맵 다섯에서 잰 가장 큰 값이 263번(Refinery), 244k, 117 MB다. 무엇이 늘었는지는 PERF 줄의 3d와 canvas가
#   알려 준다.
# 실제 기기에서는 주소에 ?perf=1을 붙여 같은 줄을 읽는다. SLOWDOWN은 그만큼 느린 휴대폰 흉내다.
set -euo pipefail
cd "$(dirname "$0")/../.."
site=${1:-build/site}
map=${2:-depot}
port=${PORT:-8126}
# 늦춘 페이지는 멈칫거림이 고정된 일과 틱에 고르게 들어가지 않아 units가 크게 흔들린다(같은 Depot이 줄마다 3~24,
# 가운데 7.5). 그때는 크게 무너진 것만 잡고, 한 틱이 몇 ms인지 기록으로 본다.
MAX_UNITS=${MAX_UNITS:-$([ "${SLOWDOWN:-1}" = 1 ] && echo 9 || echo 20)}
MAX_DRAWS=${MAX_DRAWS:-320}
MAX_KTRIS=${MAX_KTRIS:-260}
MAX_VIDEO=${MAX_VIDEO:-160}
mkdir -p build/live
python3 tests/web/pages_server.py "$site" "$port" > build/live/perf_requests.log 2>&1 &
server=$!
trap 'kill $server' EXIT
sleep 1
name="perf_$map$([ "${SLOWDOWN:-1}" = 1 ] || echo "_x$SLOWDOWN")"
log="build/live/$name.log"
# 작은 화면(422x195): 칠하는 일을 줄여 틱이 제때 돌게 한다. 그리는 물건의 수는 화면 크기와 상관없다.
CPU="${SLOWDOWN:-1}" SIZE=422x195 UNTIL="PERF;${COUNT:-14}" MENU_WAIT="${WAIT:-240000}" timeout "${LIMIT:-330}" node tests/web/phone_check.mjs \
  "http://127.0.0.1:$port/fps1/?map=$map&bots=${BOTS:-9}&perf=1" "build/live/$name" mobile > "$log"
# 바로 시작하는 주소가 맵 파일을 받고 나서 시작하는지도 여기서 본다.
if grep -E "EXCEPTION|SCRIPT ERROR|asset pack .* is missing|error: " "$log"; then
  echo "PERF CHECK FAILED: errors in the browser log" >&2
  exit 1
fi
grep "^PERF" "$log" || { echo "PERF CHECK FAILED: no PERF line" >&2; exit 1; }
# 앞의 줄에는 맵을 짓는 시간과, 봇이 아직 생각하지 않는 카운트다운이 섞여 있어 뒤의 절반만 본다.
python3 - "$log" "$map x${SLOWDOWN:-1}" "$MAX_UNITS" "$MAX_DRAWS" "$MAX_KTRIS" "$MAX_VIDEO" \
  "${COUNT:-14}" <<'PY'
import re, statistics, sys
lines = [line for line in open(sys.argv[1], encoding="utf-8") if line.startswith("PERF")]
lines = lines[:int(sys.argv.pop())]
lines = lines[len(lines) // 2:]
limits = [float(value) for value in sys.argv[3:]]
names = [r"([\d.]+) units", r"draws (\d+)", r"tris (\d+)k", r"video (\d+) MB"]
if len(lines) < 3:
    sys.exit("PERF CHECK FAILED: only %d PERF lines of play" % len(lines))
seen = [[float(re.search(name, line).group(1)) for line in lines] for name in names]
seen = [statistics.median(seen[0])] + [max(values) for values in seen[1:]]
tick = statistics.median(float(re.search(r"tick ([\d.]+) ms", line).group(1)) for line in lines)
parts = [max(int(re.search(name + r" (\d+)", line).group(1)) for line in lines) for name in ["3d", "canvas"]]
print("%s: tick %.1f units (%.1f ms here), at most %d draws (3d %d, canvas %d), %dk tris, %d MB video (limits %s)" % (
    sys.argv[2], seen[0], tick, seen[1], *parts, seen[2], seen[3], " ".join(sys.argv[3:])))
over = [what for what, value, limit in zip(["tick", "draws", "tris", "video"], seen, limits) if value > limit]
if over:
    sys.exit("PERF CHECK FAILED: over budget: " + ", ".join(over))
PY
