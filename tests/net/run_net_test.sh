#!/usr/bin/env bash
# 네트워크 통합 테스트: 서버와 봇 클라이언트를 실제 프로세스로 띄워 실제 시간으로 겨루게 한다.
# 사용법: tests/net/run_net_test.sh [검사 이름]    (PORT로 포트를, SECONDS_LONG으로 soak의 길이를 바꾼다)
#   lagcomp     50ms 지연에서 두 사람이 겨룬다: 예측 보정이 적고, 움직이는 상대를 맞히고, 데스캠이 켜진다
#   nolagcomp   같은 판에서 지연 보상을 끄면 거의 맞지 않는다(위의 검사가 지연 보상을 실제로 보는지)
#   prediction  달리기, 슬라이딩, 점프, 앉기를 섞은 이동을 80ms 지연에서 예측한다
#   rough       지연이 들쭉날쭉하고(지터) 가끔 0.4초씩 막히는 회선에서도 맞히고, 몸이 크게 튀지 않는다
#   rejoin      접속한 사람이 갑자기 꺼지고 다시 들어온다. 서버는 자리를 비우고, 새 사람은 바로 싸운다
#   door        버전이 다르면 이유를 듣고 돌아가고, 시계를 빨리 돌리는 사람은 넘친 입력이 버려지다 쫓겨난다
#   custom      커스텀 게임 규칙이 클라이언트까지 전해진다
#   map         서버의 맵과, 서버가 받아 준 로드아웃을 따라간다
#   gear        고른 장비(점착 폭탄, 연막탄)를 서버가 던지고, 연기는 늦게 들어온 사람에게도 보인다
#   vote        규칙을 제안하고 둘 다 준비를 누르면 다음 한 판만 그 규칙으로 한다
#   room        친구끼리 쓰는 방: 먼저 온 사람의 규칙은 투표 없이 바로 새 판이 되고, 다른 사람의 것은 버린다
#   soak        열두 명이 나쁜 회선으로 2분을 겨룬다: 보정, 낡은 화면, 서버의 틱 시간에 한도가 있다
set -u
GODOT="${GODOT:-godot}"
VARIANT="${1:-lagcomp}"
PORT="${PORT:-7788}"
MAP="res://maps/test_flat/test_flat.tscn"
OUT="build/net-test-$VARIANT"
rm -rf "$OUT"
mkdir -p "$OUT"
STATUS=0
WAITING=()
NAMES=()
# 도중에 멈춰도 띄운 프로세스를 남기지 않는다.
trap '[ ${#WAITING[@]} -eq 0 ] || kill "${WAITING[@]}" 2>/dev/null || true' EXIT
trap 'exit 130' INT TERM

# 프로세스 하나를 뒤에서 돌린다: launch <이름> <인자...>. 기록은 $OUT/<이름>.log.
launch() {
  local name="$1"
  shift
  nice -n "${YIELD:-0}" timeout "${LIMIT:-120}" "$GODOT" --headless -- "$@" > "$OUT/$name.log" 2>&1 &
  WAITING+=($!)
  NAMES+=("$name")
}
server() { launch server --server --port="$PORT" "$@"; sleep "${WARM:-3}"; }
client() { launch "$1" --connect="127.0.0.1:$PORT" "${@:2}"; }

problem() { STATUS=1; echo "FAIL: $1"; }
# 모두 끝난 뒤 기록에서 더 볼 것(검사마다 바꾼다). 기록은 프로세스가 끝나야 다 쓰인다.
verify() { :; }

# 모두 끝나기를 기다려 통계와 오류를 찍는다. 하나라도 실패했거나 스크립트 오류가 있으면 실패.
finish() {
  local index
  for index in "${!WAITING[@]}"; do
    wait "${WAITING[$index]}" || problem "${NAMES[$index]} did not finish well"
  done
  for name in "${NAMES[@]}"; do
    echo "----- $name ($VARIANT)"
    grep -E "NETSTATS|NETTEST|ERROR|error|joined|connected|turned away|LOAD" "$OUT/$name.log" \
      | grep -v "ready_state != STATE_OPEN" || true
    if grep -q "SCRIPT ERROR" "$OUT/$name.log"; then
      grep -A4 "SCRIPT ERROR" "$OUT/$name.log" | head -40
      STATUS=1
    fi
  done
  verify
  exit $STATUS
}

FLAT="--no-countdown --map=$MAP"
case "$VARIANT" in
lagcomp | nolagcomp)
  if [ "$VARIANT" = lagcomp ]; then
    server $FLAT --exit-after=28 --expect-players=2
    # 맞아 쓰러진 쪽은 서버가 보낸 사망 정보로 데스캠을 켜야 한다(죽인 사람을 비춘다).
    client strafer --map=$MAP --bot=strafer --net-delay-ms=50 --exit-after=23 --max-corrections=40 \
      --expect-death-cams=1
    sleep 1
    client shooter --map=$MAP --bot=shooter --net-delay-ms=50 --exit-after=21 --expect-remote-moving \
      --expect-hit-ratio=0.7
  else
    server $FLAT --exit-after=28 --expect-players=2 --no-lagcomp
    client strafer --map=$MAP --bot=strafer --net-delay-ms=50 --exit-after=23 --max-corrections=40
    sleep 1
    client shooter --map=$MAP --bot=shooter --net-delay-ms=50 --exit-after=21 --expect-remote-moving \
      --max-hit-ratio=0.3
  fi
  finish ;;

prediction)
  # 정상은 접속 직후의 위치 맞춤 1회뿐이다. CI 러너가 잠깐 멈추면 입력이 늦게 도착해 1~2회 더 생기므로
  # 4회까지 허용한다.
  server $FLAT --exit-after=18 --expect-players=1
  client runner --map=$MAP --bot=runner --net-delay-ms=80 --exit-after=13 --max-corrections=4
  finish ;;

rough)
  # 막힌 동안 서버가 몸을 대신 움직이므로(peer_link.gd) 풀릴 때마다 조금씩 맞춘다. 횟수는 늘어도 저마다 작아야
  # 하고(--max-error), 막힌 동안이 아니면 화면이 낡지 않아야 한다.
  server $FLAT --exit-after=30 --expect-players=2 --max-rejected=0
  LINE="--net-delay-ms=30 --net-jitter-ms=50 --net-stall-ms=400"
  client strafer --map=$MAP --bot=strafer $LINE --exit-after=25 --max-stale=20 --max-corrections=60
  sleep 1
  client shooter --map=$MAP --bot=shooter $LINE --exit-after=23 --max-stale=20 \
    --expect-remote-moving --expect-hit-ratio=0.5
  finish ;;

rejoin)
  server $FLAT --exit-after=36 --expect-players=2
  client strafer --map=$MAP --bot=strafer --net-delay-ms=50 --exit-after=31
  # 두 번째 사람은 들어와서 뛰다가 인사도 없이 죽는다(그래서 finish로 기다리지 않는다).
  "$GODOT" --headless -- --connect="127.0.0.1:$PORT" --map=$MAP --bot=thrower --net-delay-ms=50 \
    --exit-after=5 --crash > "$OUT/dropped.log" 2>&1
  client back --map=$MAP --bot=shooter --net-delay-ms=50 --exit-after=16 --expect-remote-moving \
    --expect-hits=3
  # 순서대로 둘이 들어오고, 하나가 나가고, 다시 하나가 들어와야 한다.
  verify() {
    local order
    order=$(grep -oE "joined|left" "$OUT/server.log" | head -4 | tr '\n' ' ')
    [ "$order" = "joined joined left joined " ] || problem "the server saw: $order"
  }
  finish ;;

door)
  # 두 배 빠르기로 2초를 앞서면 쫓아낸다. 그때까지 넘친 입력(2초면 100개 남짓)은 버려진다.
  server $FLAT --exit-after=16 --expect-players=1 --expect-rejected=50
  client old --map=$MAP --bot=runner --protocol=1 --exit-after=8 --expect-refused=out_of_date
  client cheat --map=$MAP --bot=runner --speedhack --exit-after=10 --expect-refused=too_fast
  finish ;;

custom)
  # 한 발 규칙의 개인전, 봇 3명.
  WARM=4 server --map=depot --bots=3 --rules="${RULES:-A4B1C8F6J3R5T5U2W0X0Y03}" --exit-after=20 \
    --expect-players=4
  client client --bot=shooter --exit-after=12
  finish ;;

vote)
  # 돌아가며 하는 서버: 첫 판(tdm)에 한 사람이 개인전 규칙을 제안하고 둘 다 준비를 누른다(9번).
  # 둘째 판은 개인전, 그다음은 다시 돌아가는 목록의 셋째 방식(kc)이어야 한다.
  LIMIT=200
  server --no-countdown --no-overtime --map=depot --mode=rotate --bots=3 --match-seconds=50 --exit-after=145 \
    --expect-matches=2
  client first --bot=runner --vote=9 --propose="${RULES:-A4C4F6Y}" --exit-after=134
  client second --bot=runner --vote=9 --exit-after=134
  verify() {
    local modes name
    grep -q "proposed rules: accepted" "$OUT/server.log" || problem "no proposal"
    for name in first second; do
      modes=$(grep -o "^mode: .*" "$OUT/$name.log" | cut -c7- | tr '\n' ' ')
      echo "$name played: $modes"
      [ "$modes" = "tdm ffa kc " ] || problem "$name should play tdm, ffa, kc"
    done
  }
  finish ;;

room)
  # 첫 판(tdm)은 주인이 개인전 규칙을 고른 순간에 끝나고, 그 뒤로는 개인전만 이어진다. 나중에 온 사람도
  # 규칙(건 게임)을 내지만 받아 주지 않는다. 판이 3분이라 끊지 않으면 둘째 판이 오지 않는다. 주인은 끝까지 남는다:
  # 나가면 다음 사람이 주인이 되어 그 규칙을 받아 준다.
  LIMIT=240
  server --room --no-countdown --no-overtime --map=depot --mode=rotate --bots=3 --match-seconds=180 \
    --exit-after=125 --expect-matches=1
  client first --bot=runner --propose="${RULES:-A4C4F6Y}" --exit-after=115
  # 먼저 들어온 사람이 주인이다. 함께 띄우면 느린 컴퓨터에서 둘째가 먼저 닿기도 한다.
  for _ in $(seq 100); do grep -q " joined " "$OUT/server.log" && break; sleep 0.2; done
  client second --bot=runner --propose="${OTHER:-A5B1F6I1W0X0Y0O}" --exit-after=66
  verify() {
    local modes name
    grep -q "proposed rules: Only the host" "$OUT/server.log" || problem "a guest set the rules"
    for name in first second; do
      modes=$(grep -o "^mode: .*" "$OUT/$name.log" | cut -c7- | tr '\n' ' ')
      echo "$name played: $modes"
      # 둘째는 느린 컴퓨터에서 개인전이 시작된 뒤에 들어올 수도 있다.
      [ "$modes" = "tdm ffa " ] || [ "$name $modes" = "second ffa " ] \
        || problem "$name should play tdm, then ffa"
    done
  }
  finish ;;

map)
  # 서버가 다른 맵을 돌리면 클라이언트가 따라 바꾸고, 고른 로드아웃(저격총)을 서버가 받아 준다.
  # 부착물: 레드 닷 + 소음기 + 확장 탄창(빌드 13)을 보내면, 저격총은 붙박이 조준경이라 서버가
  # 레드 닷을 빼고(빌드 12) 돌려준다.
  WARM=4 server --map=compound --bots=3 --exit-after=22
  client client --bot=shooter --primary=3 --expect-primary=3 --build=13 --expect-build=12 --exit-after=12
  verify() { grep -q "map: compound" "$OUT/client.log" || problem "the client did not follow the map"; }
  finish ;;

gear)
  # 장비 코드 3은 점착 폭탄과 연막탄이다. 연막탄은 한 번뿐이고 연기는 10초 남으므로, 8초 뒤에 들어온 사람은
  # 들어오자마자 이미 핀 연기를 받아야 한다.
  server $FLAT --exit-after=26 --expect-players=2 --expect-grenades=2
  client thrower --map=$MAP --bot=thrower --kit=3 --net-delay-ms=50 --exit-after=21 --expect-smokes=1
  sleep 8
  client late --map=$MAP --bot=runner --net-delay-ms=50 --exit-after=10 --expect-smokes=1
  finish ;;

soak)
  # 자리가 찬 판(12명). 회선은 저마다 다르고(지연 20~75ms, 지터 25ms), 넷에 하나는 가끔 막힌다. 한도는
  # 넉넉히 잡은 것이다(혼자 겨루는 rough는 낡은 화면 5 %, 보정 20번). 프로세스가 제 속도로 돌지 못했으면 한도는
  # 보지 않고(session_report.gd의 fair) 접속, 킬, 버려진 입력, 스크립트 오류만 본다.
  LONG="${SECONDS_LONG:-120}"
  LIMIT=$((LONG * 2 + 60))
  export LIMIT
  WARM=5 server --map=depot --mode=dom --bots=5 --no-countdown --exit-after=$((LONG + 20)) \
    --expect-players=12 --expect-kills=3 --max-late=10 --max-tick-ms="${MAX_TICK_MS:-8}"
  # 실제로는 저마다 다른 기계에 있을 열두 명이 서버의 CPU를 빼앗지 않게 양보시킨다.
  YIELD=10
  KINDS=(shooter runner strafer thrower)
  for index in $(seq 0 11); do
    stall=0
    [ $((index % 4)) = 3 ] && stall=300
    client "p$index" --bot="${KINDS[$((index % 4))]}" --name="Soak$index" --exit-after="$LONG" \
      --net-delay-ms=$((20 + index * 5)) --net-jitter-ms=25 --net-stall-ms=$stall --net-stall-every=8
    sleep 0.3
  done
  # 서버가 제 속도로 돌지 못했으면 클라이언트의 보정과 낡은 화면도 그 탓이라 보지 않는다.
  verify() {
    local starved="this machine ran" log corrections stale ticks
    if grep -q "$starved" "$OUT/server.log"; then echo "the server was starved: lines not judged"; return; fi
    for log in "$OUT"/p*.log; do
      if grep -q "$starved" "$log"; then continue; fi
      corrections=$(grep -o '"corrections":[0-9]*' "$log" | cut -d: -f2)
      stale=$(grep -o '"stale_ticks":[0-9]*' "$log" | cut -d: -f2)
      ticks=$(grep -o '"ticks":[0-9]*' "$log" | cut -d: -f2)
      [ "$corrections" -le $((LONG * 2)) ] || problem "$log: $corrections corrections"
      [ $((stale * 100)) -le $((ticks * 15)) ] || problem "$log: stale $stale of $ticks ticks"
    done
  }
  finish ;;

*) echo "unknown test: $VARIANT" >&2; exit 2 ;;
esac
