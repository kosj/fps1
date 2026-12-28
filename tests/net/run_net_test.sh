#!/usr/bin/env bash
# 네트워크 통합 테스트: 서버 1개와 봇 클라이언트 2개를 실제 프로세스로 띄운다.
# 양방향 50ms 지연을 넣고 다음을 확인한다.
#   - 두 클라이언트가 접속하고 스냅샷을 받는다
#   - 좌우로 움직이는 봇의 예측 보정 횟수가 적다(예측과 서버 결과가 일치)
#   - 사격 봇이 움직이는 상대를 맞힌다(지연 보상이 동작)
#   - 버전이 다르면 돌려보내고, 입력을 두 배로 보내도 두 배로 움직이지 못한다(door)
#   - 서버의 맵과 로드아웃을 따라간다(map)
#   - 커스텀 게임 규칙이 클라이언트까지 전해진다(custom)
#   - 규칙을 제안하고 둘 다 준비를 누르면 다음 한 판만 그 규칙으로 한다(vote)
# 사용법: tests/net/run_net_test.sh [lagcomp|nolagcomp|prediction|door|custom|map|vote]
set -u
GODOT="${GODOT:-godot}"
VARIANT="${1:-lagcomp}"
PORT="${PORT:-7788}"
MAP="res://maps/test_flat/test_flat.tscn"
OUT="build/net-test-$VARIANT"
mkdir -p "$OUT"

SERVER_FLAGS="--server --no-countdown --port=$PORT --map=$MAP --exit-after=24 --expect-players=2"
SHOOTER_FLAGS="--expect-hit-ratio=0.7"
# 맞아 쓰러진 쪽은 서버가 보낸 사망 정보로 데스캠을 켜야 한다(죽인 사람을 비춘다).
STRAFER_FLAGS="--expect-death-cams=1"
if [ "$VARIANT" = "nolagcomp" ]; then
  # 지연 보상을 끄면 같은 조건에서 거의 맞지 않아야 한다. 테스트가 실제로 지연 보상을 검증하는지 확인한다.
  SERVER_FLAGS="$SERVER_FLAGS --no-lagcomp"
  SHOOTER_FLAGS="--max-hit-ratio=0.3"
  STRAFER_FLAGS=""
fi

# 서버 하나와 클라이언트 하나를 돌리는 검사. report <이름...>은 통계와 오류를 찍고 STATUS를 정한다.
STATUS=0
report() {
  for name in "$@"; do
    echo "----- $name ($VARIANT)"
    grep -E "NETSTATS|NETTEST|ERROR|error|joined|connected|turned away" "$OUT/$name.log" || true
    if grep -q "SCRIPT ERROR" "$OUT/$name.log"; then
      grep -A4 "SCRIPT ERROR" "$OUT/$name.log" | head -40
      STATUS=1
    fi
  done
}

if [ "$VARIANT" = "door" ]; then
  # 문지기: 예전 버전은 이유를 듣고 돌아가고, 입력을 두 배로 보내는 사람은 넘친 입력이 버려진다.
  timeout 120 "$GODOT" --headless -- --server --no-countdown --port=$PORT --map=$MAP --exit-after=16 \
    --expect-players=1 --expect-rejected=100 > "$OUT/server.log" 2>&1 &
  SERVER_PID=$!
  sleep 3
  timeout 60 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --map=$MAP --bot=runner --protocol=1 \
    --exit-after=8 --expect-refused=out_of_date > "$OUT/old.log" 2>&1 &
  OLD_PID=$!
  timeout 60 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --map=$MAP --bot=runner --speedhack \
    --exit-after=10 > "$OUT/cheat.log" 2>&1 &
  CHEAT_PID=$!
  wait $OLD_PID || STATUS=1
  wait $CHEAT_PID || STATUS=1
  wait $SERVER_PID || STATUS=1
  report server old cheat
  exit $STATUS
fi

if [ "$VARIANT" = "custom" ]; then
  # 커스텀 규칙(한 발 규칙의 개인전, 봇 3명)이 서버에서 클라이언트로 전해지고 오류 없이 돈다.
  timeout 120 "$GODOT" --headless -- --server --port=$PORT --map=depot --bots=3 \
    --rules="${RULES:-A4B1C8F6J3R5T5U2W0X0Y03}" --exit-after=20 --expect-players=4 > "$OUT/server.log" 2>&1 &
  SERVER_PID=$!
  sleep 4
  timeout 60 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --bot=shooter --exit-after=12 \
    > "$OUT/client.log" 2>&1 &
  CLIENT_PID=$!
  wait $CLIENT_PID || STATUS=1
  wait $SERVER_PID || STATUS=1
  report server client
  exit $STATUS
fi

if [ "$VARIANT" = "vote" ]; then
  # 돌아가며 하는 서버: 첫 판(tdm)에 한 사람이 개인전 규칙을 제안하고 둘 다 준비를 누른다(9번).
  # 둘째 판은 개인전, 그다음은 다시 돌아가는 목록의 셋째 방식(kc)이어야 한다.
  timeout 200 "$GODOT" --headless -- --server --no-countdown --port=$PORT --map=depot --mode=rotate \
    --bots=3 --match-seconds=50 --exit-after=126 --expect-matches=2 > "$OUT/server.log" 2>&1 &
  SERVER_PID=$!
  sleep 3
  for name in first second; do
    [ "$name" = first ] && OFFER="--propose=${RULES:-A4C4F6Y}" || OFFER=""
    timeout 200 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --bot=runner --vote=9 $OFFER \
      --exit-after=116 > "$OUT/$name.log" 2>&1 &
    PIDS="${PIDS:-} $!"
  done
  for pid in $PIDS $SERVER_PID; do wait "$pid" || STATUS=1; done
  report server first second
  grep -q "proposed rules: accepted" "$OUT/server.log" || { echo "no proposal"; STATUS=1; }
  for name in first second; do
    modes=$(grep -o "^mode: .*" "$OUT/$name.log" | cut -c7- | tr '\n' ' ')
    echo "$name played: $modes"
    [ "$modes" = "tdm ffa kc " ] || STATUS=1
  done
  exit $STATUS
fi

if [ "$VARIANT" = "map" ]; then
  # 서버가 다른 맵을 돌리면 클라이언트가 따라 바꾸고, 고른 로드아웃(저격총)을 서버가 받아 준다.
  # 부착물: 레드 닷 + 소음기 + 확장 탄창(빌드 13)을 보내면, 저격총은 붙박이 조준경이라 서버가
  # 레드 닷을 빼고(빌드 12) 돌려준다.
  timeout 120 "$GODOT" --headless -- --server --port=$PORT --map=compound --bots=3 \
    --exit-after=22 > "$OUT/server.log" 2>&1 &
  SERVER_PID=$!
  sleep 4
  timeout 60 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --bot=shooter --primary=3 \
    --expect-primary=3 --build=13 --expect-build=12 --exit-after=12 > "$OUT/client.log" 2>&1 &
  CLIENT_PID=$!
  wait $CLIENT_PID || STATUS=1
  wait $SERVER_PID || STATUS=1
  grep -q "map: compound" "$OUT/client.log" || STATUS=1
  report server client
  exit $STATUS
fi

if [ "$VARIANT" = "prediction" ]; then
  # 달리기, 슬라이딩, 점프, 앉기를 섞은 이동을 80ms 지연에서 예측한다.
  # 정상은 접속 직후의 위치 맞춤 1회뿐이다. CI 러너가 잠깐 멈추면 입력이 늦게 도착해 1~2회 더 생기므로 4회까지 허용한다.
  timeout 120 "$GODOT" --headless -- --server --no-countdown --port=$PORT --map=$MAP --exit-after=18 --expect-players=1 \
    > "$OUT/server.log" 2>&1 &
  SERVER_PID=$!
  sleep 3
  timeout 120 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --map=$MAP --bot=runner \
    --net-delay-ms=80 --exit-after=13 --max-corrections=4 > "$OUT/runner.log" 2>&1 &
  RUNNER_PID=$!
  wait $RUNNER_PID || STATUS=1
  wait $SERVER_PID || STATUS=1
  report server runner
  exit $STATUS
fi

timeout 120 "$GODOT" --headless -- $SERVER_FLAGS > "$OUT/server.log" 2>&1 &
SERVER_PID=$!
sleep 3
timeout 120 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --map=$MAP --bot=strafer \
  --net-delay-ms=50 --exit-after=19 --max-corrections=40 $STRAFER_FLAGS > "$OUT/strafer.log" 2>&1 &
STRAFER_PID=$!
sleep 1
timeout 120 "$GODOT" --headless -- --connect=127.0.0.1:$PORT --map=$MAP --bot=shooter \
  --net-delay-ms=50 --exit-after=17 --expect-remote-moving $SHOOTER_FLAGS > "$OUT/shooter.log" 2>&1 &
SHOOTER_PID=$!

wait $STRAFER_PID || STATUS=1
wait $SHOOTER_PID || STATUS=1
wait $SERVER_PID || STATUS=1
report server strafer shooter
exit $STATUS
