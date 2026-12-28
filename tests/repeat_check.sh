#!/usr/bin/env bash
# 같은 씨앗(--seed)이면 같은 경기가 되풀이되는지 본다. 되풀이되어야 봇 검사가 우연히 실패하지 않고, 한 번 본
# 버그를 다시 볼 수 있다. 경기를 두 번 돌려 끝난 뒤의 통계(발사, 명중, 킬, 점령 ...)가 글자까지 같아야 하고,
# 다른 씨앗이면 달라야 한다. 다르면 규칙이나 봇이 시각이나 randomize()를 쓴 것이다.
# 사용법: tests/repeat_check.sh [경기 인자...]
set -eu
GODOT="${GODOT:-godot}"

play() {
  local log
  log=$("$GODOT" --headless --fixed-fps 60 -- --spectate --bots=6 --exit-after=40 --seed="$1" "${@:2}" 2>&1)
  echo "$log" >&2
  grep NETSTATS <<< "$log"
}

first=$(play 7 "$@")
second=$(play 7 "$@")
other=$(play 8 "$@")
if [ "$first" != "$second" ]; then
  echo "FAIL: the same seed gave two different matches"
  exit 1
fi
if [ "$first" = "$other" ]; then
  echo "FAIL: another seed gave the same match"
  exit 1
fi
echo "the same seed gave the same match"
