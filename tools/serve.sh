#!/bin/sh
# 서버를 띄우고 돌본다(Dockerfile). 호스팅은 새 버전을 올릴 때 옛 서버에 SIGTERM을 보내는데, 엔진은 그 신호에
# 아무 말 없이 죽는다. 그래서 여기서 대신 받아 파일을 하나 만들고, 서버는 그것을 보고(--stop-file) 접속한
# 사람들에게 곧 돌아온다고 알린 뒤 스스로 끝난다. 알림을 받은 쪽은 새 서버가 뜰 때까지 기다렸다가 다시 붙는다.
#
#   PORT=7777 BOTS=5 GAME_MODE=rotate MAX_PEOPLE=6 ROOM= tools/serve.sh [그 밖의 서버 인자...]
set -u
GODOT="${GODOT:-godot}"
STOP="$(mktemp -u "${TMPDIR:-/tmp}/fps1-stop.XXXXXX")"
"$GODOT" --headless --path "$(dirname "$0")/.." -- --server --port="${PORT:-7777}" \
  --bots="${BOTS:-5}" --mode="${GAME_MODE:-rotate}" --max-people="${MAX_PEOPLE:-12}" ${ROOM:+--room} \
  --stop-file="$STOP" "$@" &
SERVER=$!
trap 'touch "$STOP"' TERM INT
# 신호를 받으면 wait가 먼저 돌아오므로, 서버가 정말 끝날 때까지 다시 기다린다.
CODE=0
while kill -0 "$SERVER" 2>/dev/null; do
  wait "$SERVER"
  CODE=$?
done
rm -f "$STOP"
exit "$CODE"
