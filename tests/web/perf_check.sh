#!/usr/bin/env bash
# 웹 빌드의 성능을 휴대폰 흉내(CPU를 SLOWDOWN배 늦춤)로 잰다. 봇 경기를 바로 열고 PERF 줄을 모은다.
# GPU가 없는 기계에서는 그림을 CPU로 그리므로 fps는 뜻이 없고, physics(60Hz 한 틱의 규칙·봇 계산)와
# draws, tris, video(그리는 양)를 본다. 실제 기기에서는 주소에 ?perf=1을 붙여 같은 줄을 읽는다.
#
#   [CHROME=/경로/chrome] [SLOWDOWN=4] tests/web/perf_check.sh [사이트 폴더=build/site] [맵=depot]
set -euo pipefail
cd "$(dirname "$0")/../.."
site=${1:-build/site}
map=${2:-depot}
port=${PORT:-8126}
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$site" > /dev/null 2>&1 &
server=$!
trap 'kill $server' EXIT
sleep 1
mkdir -p build/live
log="build/live/perf_$map.log"
CPU="${SLOWDOWN:-4}" MENU_WAIT="${WAIT:-45000}" timeout 240 node tests/web/phone_check.mjs \
  "http://127.0.0.1:$port/?map=$map&bots=${BOTS:-9}&perf=1" "build/live/perf_$map" mobile > "$log"
# 바로 시작하는 주소가 맵 파일을 받고 나서 시작하는지도 여기서 본다.
if grep -E "EXCEPTION|SCRIPT ERROR|asset pack .* is missing|error: " "$log"; then
  echo "PERF CHECK FAILED: errors in the browser log" >&2
  exit 1
fi
grep "^PERF" "$log" || { echo "PERF CHECK FAILED: no PERF line" >&2; exit 1; }
