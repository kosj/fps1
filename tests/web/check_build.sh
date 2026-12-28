#!/usr/bin/env bash
# 방금 만든 웹 빌드를 배포 전에 휴대폰 크기의 브라우저에서 연다: 메뉴에서 맵을 골라 경기를 시작하고,
# 그 맵의 팩을 받아 경기 화면이 떴는지, 브라우저와 게임에 오류가 없었는지 본다.
#
#   [CHROME=/경로/chrome] tests/web/check_build.sh [사이트 폴더=build/site] [결과 폴더=build/live]
set -euo pipefail
cd "$(dirname "$0")/../.."
site=${1:-build/site}
out=${2:-build/live}
port=${PORT:-8125}
mkdir -p "$out"
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$site" > "$out/requests.log" 2>&1 &
server=$!
trap 'kill $server' EXIT
sleep 1
# 844x390 화면의 PLAY: 세 번째 맵(Outpost)을 고르고 START MATCH.
MENU_WAIT="${MENU_WAIT:-15000}" TAPS="510,215,1500;510,340,25000" GESTURES="shot,match" \
  timeout 240 node tests/web/phone_check.mjs "http://127.0.0.1:$port/" "$out/phone" mobile | tee "$out/browser.log"
fail() { echo "WEB CHECK FAILED: $1"; exit 1; }
grep -q "log: map: outpost" "$out/browser.log" || fail "the match did not start"
grep -q "log: mode: tdm" "$out/browser.log" || fail "the map pack did not arrive"
if grep -E "EXCEPTION|SCRIPT ERROR|asset pack .* is missing|error: |Failed loading resource" "$out/browser.log"; then
  fail "errors in the browser log"
fi
[ "$(grep -c 'assets/.*\.pck.* 200 ' "$out/requests.log")" -ge 3 ] || fail "map packs were not requested"
echo "web build check passed"
