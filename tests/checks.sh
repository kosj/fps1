#!/usr/bin/env bash
# 자동 검사 모음. CI와 내 컴퓨터에서 같은 명령으로 돌린다. 서로 관계없는 검사는 동시에 돌린다.
#
#   GODOT=godot JOBS=4 tests/checks.sh [묶음...]     묶음: unit maps play ui bots net soak (없으면 soak 빼고 전부)
#   ONLY=dom tests/checks.sh bots                    이름에 dom이 들어간 검사만
#
# 통과 조건: 종료 코드 0, 그리고 기록에 SCRIPT ERROR가 없을 것. 기록은 build/checks/<이름>.log.
# net은 실제 시간으로 도는 접속 시험이라 다른 검사와 겹치지 않게 마지막에 둘씩 돌린다. soak(열두 명이 2분)은
# 프로세스 열셋이 함께 돌아 코어 넷이 필요하므로 따로 부른다.
set -u
cd "$(dirname "$0")/.."
export GODOT="${GODOT:-godot}"
JOBS="${JOBS:-$(nproc)}"
GROUPS_WANTED="${*:-unit maps play ui bots net}"
LOGS=build/checks
mkdir -p "$LOGS"
sim="$GODOT --headless --fixed-fps 60"

# 이름|제한 시간(초)|명령
list() {
  case "$1" in
    unit)
      echo "unit|300|$GODOT --headless --script res://tests/run_tests.gd" ;;
    maps)
      for map in depot compound outpost harbor refinery; do
        echo "map-$map|300|$sim res://tests/smoke/map_check.tscn -- --map=$map"
      done ;;
    play)
      echo "smoke|300|$sim res://tests/smoke/smoke.tscn"
      echo "combat|300|$sim res://tests/smoke/combat_smoke.tscn"
      echo "range|300|$sim res://tests/smoke/range_smoke.tscn"
      echo "watch|300|$sim res://tests/smoke/watch_smoke.tscn"
      echo "menu|300|$sim res://tests/smoke/menu_smoke.tscn"
      echo "custom-menu|300|$sim res://tests/smoke/custom_smoke.tscn" ;;
    ui)
      # 모든 화면을 창 크기와 UI 크기마다 띄워 잘린 글자와 겹친 단추를 찾는다.
      echo "ui-desktop|900|$sim res://tests/ui/ui_check.tscn -- --kind=desktop"
      echo "ui-phone|900|$sim res://tests/ui/ui_check.tscn -- --kind=phone" ;;
    bots)
      # 씨앗을 정해 두어 같은 코드면 늘 같은 경기다. 실패하면 같은 명령으로 그대로 다시 볼 수 있다.
      local bots="$sim -- --spectate --bots=6 --seed=1"
      echo "repeat-tdm|300|tests/repeat_check.sh"
      echo "repeat-hp-harbor|300|tests/repeat_check.sh --mode=hp --map=harbor"
      echo "bots-tdm|300|$bots --exit-after=60 --expect-kills=3 --expect-grenades=1"
      # 점령전은 맵마다: 봇이 문과 좁은 길로 드나들며 거점을 점령해야 한다.
      echo "bots-dom-depot|300|$bots --mode=dom --exit-after=180 --expect-zone-captures=2 --expect-streaks=1"
      for map in compound outpost harbor refinery; do
        echo "bots-dom-$map|300|$bots --mode=dom --map=$map --exit-after=60 --expect-kills=3 --expect-zone-captures=2"
      done
      # 60초에는 줍는 수가 두셋을 오가 여덟 번에 한 번쯤 모자랐다. 두 배로 돌리고 기준은 그대로 둔다.
      echo "bots-kc|300|$bots --mode=kc --exit-after=120 --expect-kills=3 --expect-tags=3"
      echo "bots-hp|300|$bots --mode=hp --exit-after=90 --expect-kills=3 --expect-hill-time=8"
      # 폭탄전: 봇이 자리로 모여 폭탄을 놓고, 막는 쪽이 해체하러 온다. 라운드 셋이 지나는 시간이다.
      echo "bots-bomb|600|$bots --mode=bomb --map=compound --exit-after=240 --expect-kills=8 --expect-plants=1"
      # 모두가 적인 방식(커스텀 게임이 아니라 PLAY와 공개 서버의 규칙으로).
      echo "bots-ffa|300|$bots --mode=ffa --exit-after=90 --expect-kills=8"
      echo "bots-gun|300|$bots --mode=gun --exit-after=90 --expect-kills=8"
      # 봇이 한 틱에 하는 일의 수(광선, 길찾기, 판단)가 정한 만큼을 넘지 않는지. 휴대폰을 위한 것이다.
      echo "bots-cost|300|$sim res://tests/telemetry/tick_cost.tscn -- --spectate --bots=11 --mode=hp --map=harbor --no-countdown --time=40 --seed=1 --check"
      # 서버의 한 틱에 드는 CPU: 자리가 찬 판과, 한 사람이 봇 다섯과 하는 판. 고정된 일의 몇 배인지로 견주므로
      # 러너의 빠르기와 상관없다. 한도는 한가할 때와 부하 30일 때 잰 값(5.3~7.1, 2.5~3.5) 가운데 큰 값의 1.5배쯤이다.
      local cost="$sim res://tests/telemetry/server_cost.tscn -- --server --map=depot --mode=dom --seed=1 --no-countdown --time=30"
      echo "server-cost-full|300|$cost --port=7831 --people=12 --bots=5 --max-units=10.5"
      echo "server-cost-one|300|$cost --port=7832 --people=1 --bots=5 --max-units=5.5"
      # 서버가 벽 뒤의 적을 가리는지, 나타날 적을 늦지 않게 보내는지(game/net/sight.gd). 40초짜리 판은 가리는 비율이
      # 22~41 %로 흔들려 2분을 잰다: 다섯 맵의 여섯 판에서 21~30 %를 가리고 3~6 %가 늦었으며(왕복 200ms), 가장 가까운 것이 7 m.
      echo "sight|400|$sim res://tests/telemetry/sight_check.tscn -- --spectate --bots=12 --map=harbor --mode=tdm --seed=1 --no-countdown --time=120 --min-hidden=18 --max-late=9 --late-beyond=5"
      # 공개 서버의 경기 목록: 판마다 맵과 방식이 바뀐다. 둘로 나눠 동시에 돌리고, 합쳐서 다섯 맵을 지난다.
      local rotate="$bots --mode=rotate --match-seconds=50 --exit-after=240 --expect-matches=3"
      echo "bots-rotate-a|600|$rotate --map=depot --expect-zone-captures=1 --expect-tags=1"
      echo "bots-rotate-b|600|$rotate --map=harbor --expect-zone-captures=1 --expect-tags=1"
      # 커스텀 게임: 메뉴의 프리셋과 같은 공유 코드(game/match/custom_presets.gd).
      echo "custom-ffa|300|$bots --rules=A4C4F6Y --exit-after=90 --expect-kills=8"
      echo "custom-gun-game|300|$bots --rules=A5B1F6I1W0X0Y0O --exit-after=90 --expect-kills=8"
      # 이 둘은 판이 끝나기까지 본다: 남은 봇끼리 마주 보고만 있으면 킬은 충분해도 판이 끝나지 않는다.
      echo "custom-survival|600|$bots --rules=A6B2D5F7J4L4M3N113G --exit-after=600 --expect-kills=8 --expect-matches=1"
      # 생존의 마지막 세 물결(중화기, 양쪽 공격, 저거넛 둘): 봇 셋이 쉬움에 목숨 열로 여덟째부터 끝까지 싸운다.
      echo "custom-survival-late|600|$sim res://tests/telemetry/bot_lab.tscn -- --spectate --bots=10 --rules=A6B2D5F7G0J5L4M3N113J --seed=1 --time=600 --one-match --wave=8 --expect-wave=10"
      echo "custom-one-in-the-chamber|600|$bots --rules=A4B1C8F6J6R5T5U2W0X0Y0L --exit-after=480 --expect-matches=1"
      echo "custom-knife|300|$bots --rules=A4B1C7F8I1O2T6W0Y0O --exit-after=120 --expect-kills=3"
      # 라운드의 규칙: 한 라운드 60초, 폭탄 30초, 라운드마다 공수 교대, 먼저 3라운드.
      echo "custom-rounds|400|$bots --rules=A9CG617180S --exit-after=420 --expect-matches=1"
      echo "custom-hardcore|300|$bots --rules=E5F5I3L0M0H1Z1P --exit-after=60 --expect-kills=5" ;;
    net)
      local port=7790
      for variant in lagcomp nolagcomp prediction rough rejoin reconnect restart door status wake calls custom map gear vote room; do
        port=$((port + 1))
        echo "net-$variant|240|env PORT=$port tests/net/run_net_test.sh $variant"
      done ;;
    soak)
      echo "net-soak|400|env PORT=7820 tests/net/run_net_test.sh soak" ;;
    *) echo "unknown group: $1" >&2; exit 2 ;;
  esac
}

# 로그의 오류 줄. 끌 때의 정리 메시지와, 끊긴 접속에 보내려다 난 것은 뺀다.
errors() {
  grep -E "SCRIPT ERROR|^ERROR:" "$1" | grep -vE " at exit|ready_state != STATE_OPEN"
}
export -f errors

one() {
  local name limit command log start
  IFS='|' read -r name limit command <<< "$1"
  log="$LOGS/$name.log"
  start=$SECONDS
  echo "$name" >> "$RAN"
  # 저장된 설정(user://)이 검사끼리, 그리고 내가 하던 게임과 섞이지 않게 저마다 빈 폴더를 쓴다.
  local home
  home=$(mktemp -d)
  XDG_DATA_HOME="$home" timeout "$limit" $command > "$log" 2>&1
  local status=$?
  rm -rf "$home"
  if [ $status -eq 0 ] && ! errors "$log" | grep -q .; then
    echo "ok    $name ($((SECONDS - start))s)"
    return 0
  fi
  echo "FAIL  $name (exit $status, $((SECONDS - start))s) — $log"
  grep -E "SCRIPT ERROR|^FAIL|NETTEST FAIL|NETTEST .* failed|MAPCHECK.*FAIL" -A2 "$log" | head -25 | sed 's/^/      /'
  errors "$log" | sort | uniq -c | head -10 | sed 's/^/      /'
  echo "$name" >> "$FAILED"
}
export -f one
export LOGS
FAILED=$(mktemp)
RAN=$(mktemp)
export FAILED RAN

run() {
  grep -E "${ONLY:-.}" | tr '\n' '\0' | xargs -0 -r -P "$1" -I{} bash -c 'one "$1"' _ {}
}

for group in $GROUPS_WANTED; do
  [ "$group" = net ] || [ "$group" = soak ] || list "$group"
done | run "$JOBS"
case " $GROUPS_WANTED " in *" net "*) list net | run 2 ;; esac
case " $GROUPS_WANTED " in *" soak "*) list soak | run 1 ;; esac
if [ -s "$FAILED" ]; then echo "failed: $(tr '\n' ' ' < "$FAILED")"; exit 1; fi
# ONLY를 잘못 적어 하나도 돌지 않은 것을 통과로 알지 않게 한다.
if [ ! -s "$RAN" ]; then echo "no check matches ONLY=${ONLY:-}"; exit 1; fi
echo "all checks passed"
