#!/usr/bin/env bash
# 웹 빌드가 브라우저에서 실제로 내는 소리를 녹음한다. 게임 대신 녹음 장면(capture_web.tscn)을 첫 화면으로 한
# 사본을 임시 폴더에 만들어 내보내고, 크롬으로 열어 스피커로 나가는 소리를 받는다.
#
#   GODOT=godot tools/audio/web_capture.sh <저장할 폴더> [묶음,묶음...]
#   python3 tools/audio/check_levels.py --captures <저장할 폴더>
#
# WORK=<폴더>를 주면 내보낸 사본을 거기 남기고, 다음에 같은 폴더를 주면 내보내지 않고 다시 쓴다.
# 먼저 godot --headless --import가 되어 있어야 한다. 필요한 것: 웹 내보내기 템플릿, node 22, google-chrome(CHROME).
set -euo pipefail
cd "$(dirname "$0")/../.."
out=$(mkdir -p "$1" && cd "$1" && pwd)
parts=${2:-}
godot=${GODOT:-godot}
port=${PORT:-8747}
work=${WORK:-$(mktemp -d)}
server=""
trap '[ -z "$server" ] || kill "$server"; [ -n "${WORK:-}" ] || rm -rf "$work"' EXIT

if [ ! -s "$work/build/web/index.pck" ]; then
  mkdir -p "$work"
  tar -c --exclude=./build --exclude=./.git --exclude=./docs . | tar -x -C "$work"
  sed -i 's#run/main_scene=.*#run/main_scene="res://tools/audio/capture_web.tscn"#' "$work/project.godot"
  # 배포용 첫 화면(shell.html)과 나눠 받는 에셋 팩은 쓰지 않고 에셋을 모두 본 팩에 담는다(그래서 팩이 없다는
  # 오류가 두 줄 나온다).
  sed -i 's#^html/custom_html_shell=.*#html/custom_html_shell=""#' "$work/export_presets.cfg"
  sed -i 's#^exclude_filter=.*#exclude_filter="tests/*, maps/textures/*, maps/sky/*"#' "$work/export_presets.cfg"
  mkdir -p "$work/build/web"
  touch "$work/build/.gdignore"
  "$godot" --headless --path "$work" --export-release "Web" "$work/build/web/index.html"
  test -s "$work/build/web/index.pck"
fi
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$work/build/web" >/dev/null 2>&1 &
server=$!
sleep 1
node tools/audio/web_capture.mjs "http://127.0.0.1:$port/index.html?parts=$parts" "$out" "${CDP:-9747}"
