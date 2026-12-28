#!/usr/bin/env bash
# 방금 만든 웹 빌드를 배포 전에 휴대폰 크기의 브라우저에서 연다. GitHub Pages처럼 하위 경로(/fps1/)에 놓고 본다.
#   1. 메뉴에서 맵을 골라 경기를 시작한다. 그 맵의 팩을 받아 경기 화면이 뜨고, 브라우저와 게임에 오류가 없다.
#   2. 메뉴가 떠 있는 사이에 새 빌드를 배포해도(바뀐 맵 팩까지) 열려 있던 탭이 맵과 총을 마저 받는다.
#   3. 주소창에 빌드 이름이 없다(초대 링크는 주소창의 주소로 만든다).
#   4. 새로 고치면 새 빌드가 열리고, 없어진 옛 빌드의 링크도 뒤의 ?map=...을 지킨 채 새 빌드로 간다.
# 배포를 여러 번 겹친 뒤의 파일들은 tests/web/test_stage_site.py가 따로 본다.
#
#   [CHROME=/경로/chrome] tests/web/check_build.sh [사이트 폴더=build/site] [결과 폴더=build/live]
set -euo pipefail
cd "$(dirname "$0")/../.."
site=$(realpath "${1:-build/site}")
out=${2:-build/live}
port=${PORT:-8125}
base="http://127.0.0.1:$port/fps1/"
mkdir -p "$out"
out=$(realpath "$out")
fail() { echo "WEB CHECK FAILED: $1"; exit 1; }

# 다음 배포: 맵과 총 팩의 내용이 모두 바뀐 빌드를 지금 사이트 위에 얹는다.
rm -rf "$out/packs" "$out/next"
cp -r build/packs "$out/packs"
python3 - "$out/packs" <<'PY'
import json, sys
from pathlib import Path
folder = Path(sys.argv[1])
listed = json.loads((folder / "packs.json").read_text())
for name, pack in listed["packs"].items():
    if name not in ["heavy", "light"]:
        pack["hash"] = pack["hash"][::-1]
(folder / "packs.json").write_text(json.dumps(listed))
PY
python3 tools/web/stage_site.py --export build/web --packs "$out/packs" --version nextbuild \
  --out "$out/next" --reuse "$site" > /dev/null
rm -rf "$out/packs"

ln -sfn "$site" "$out/live"
: > "$out/requests.log"
# >>: 배포한 때를 적는 줄(BEFORE_TAPS)과 서버가 같은 파일에 이어 쓴다.
python3 tests/web/pages_server.py "$out/live" "$port" >> "$out/requests.log" 2>&1 &
server=$!
trap 'kill $server; rm -rf "$out/next" "$out/live"' EXIT
sleep 1
# 844x390 화면의 PLAY: 세 번째 맵(Outpost)을 고르고 START MATCH.
MENU_WAIT="${MENU_WAIT:-15000}" TAPS="422,272,1500;700,352,25000" GESTURES="shot,match" \
  BEFORE_TAPS="ln -sfn '$out/next' '$out/live'; echo 'NEW DEPLOY' >> '$out/requests.log'" \
  THEN="reload;${base}v/0ld0ld0/index.html?map=depot&bots=1" \
  timeout 400 node tests/web/phone_check.mjs "$base" "$out/phone" mobile | tee "$out/browser.log"
grep -q "log: map: outpost" "$out/browser.log" || fail "the match did not start"
grep -q "log: mode: tdm" "$out/browser.log" || fail "the map pack did not arrive"
if grep -E "EXCEPTION|SCRIPT ERROR|asset pack .* is missing|error: |Failed loading resource|warning: pack" \
    "$out/browser.log"; then
  fail "errors in the browser log"
fi
grep -q "^URL $base\$" "$out/browser.log" || fail "the address bar does not show the site root"
grep -q "^URL after reload: $base started" "$out/browser.log" || fail "reloading did not work"
grep -q "^URL after .*0ld0ld0.*: $base?map=depot&bots=1 started" "$out/browser.log" \
  || fail "a link to an old build did not lead to the new one"
[ "$(sed '/^NEW DEPLOY/,$!d' "$out/requests.log" | grep -c 'assets/.*\.pck 200')" -ge 3 ] \
  || fail "the open page did not fetch its packs after the deploy"
grep -q "v/nextbuild/index.pck 200" "$out/requests.log" || fail "reloading did not open the new build"
if grep " 404" "$out/requests.log" | grep -v "0ld0ld0\|favicon"; then fail "missing files"; fi
echo "web build check passed"
