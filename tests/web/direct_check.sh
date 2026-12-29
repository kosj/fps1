#!/usr/bin/env bash
# 초대 링크처럼 서버 주소가 적힌 주소로 바로 들어온다. 메뉴에서 맵을 고른 적이 없어 병사와 총 꾸러미도 아직 없는
# 상태라, 그것을 기다리지 않고 몸을 만들면 게임이 멈춘다. 이 컴퓨터에 서버를 하나 띄우고 휴대폰 크기의 브라우저로 붙는다.
#
#   [GODOT=godot] [CHROME=/경로/chrome] tests/web/direct_check.sh [사이트 폴더=build/site] [결과 폴더=build/direct]
set -euo pipefail
cd "$(dirname "$0")/../.."
site=$(realpath "${1:-build/site}")
out=${2:-build/direct}
port=${PORT:-8135}
game_port=${GAME_PORT:-7835}
godot=${GODOT:-godot}
mkdir -p "$out"
out=$(realpath "$out")
python3 tests/web/pages_server.py "$site" "$port" > "$out/requests.log" 2>&1 &
pages=$!
"$godot" --headless -- --server --port="$game_port" --map=harbor --bots=2 --exit-after=400 > "$out/server.log" 2>&1 &
server=$!
trap 'kill $pages $server 2> /dev/null || true' EXIT
for try in $(seq 60); do
  grep -q "listening\|server on\|mode: " "$out/server.log" && break
  sleep 0.5
done
MENU_WAIT="${MENU_WAIT:-45000}" DEBUG_PORT="${DEBUG_PORT:-9343}" GESTURES="shot,joined" timeout 200 \
  node tests/web/phone_check.mjs "http://127.0.0.1:$port/fps1/?connect=ws://127.0.0.1:$game_port" \
  "$out/phone" mobile | tee "$out/browser.log"
if grep -E "EXCEPTION|SCRIPT ERROR|error: |asset pack .* is missing" "$out/browser.log"; then
  echo "DIRECT JOIN FAILED: errors in the browser log"; exit 1
fi
grep -q "log: connected as peer" "$out/browser.log" || { echo "DIRECT JOIN FAILED: not connected"; exit 1; }
grep -q "log: map: harbor" "$out/browser.log" || { echo "DIRECT JOIN FAILED: no map"; exit 1; }
echo "direct join check passed"
