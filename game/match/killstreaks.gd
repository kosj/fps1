extends RefCounted
## 킬스트릭. Modern Warfare 2(2009)의 기본 구성을 따른다.
## - 죽지 않고 3킬이면 UAV, 4킬이면 카운터 UAV를 얻는다. 죽으면 연속 킬 수만 0이 되고,
##   얻어 둔 킬스트릭은 쓸 때까지 남는다(판이 끝나면 사라진다).
## - UAV: 30초 동안 우리 팀 미니맵에 적 전원이 3초마다 드러난다.
## - 카운터 UAV: 30초 동안 상대 팀 미니맵을 방해해 아무것도 보이지 않게 한다.
## - 봇은 얻자마자 쓴다.
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)에서만 돌고, 클라이언트는 status_for 결과를 받는다.

const KINDS := ["uav", "counter_uav"]
const COST := {"uav": 3, "counter_uav": 4}
const TITLES := {"uav": "UAV", "counter_uav": "COUNTER-UAV"}
const DURATION := 30.0

## 팀별 UAV 남은 시간(초).
var uav_left := [0.0, 0.0]
## 팀별 미니맵 방해 남은 시간(초). 상대가 카운터 UAV를 쓰면 켜진다.
var jam_left := [0.0, 0.0]
## 지금까지 쓴 킬스트릭 수(자동 테스트 통계).
var used := 0


## 킬 하나를 반영한다. 자살이나 사고사면 killer는 빈 사전.
func on_kill(killer: Dictionary, victim: Dictionary) -> void:
	victim["streak"] = 0
	if killer.is_empty():
		return
	var streak := int(killer.get("streak", 0)) + 1
	killer["streak"] = streak
	for kind: String in KINDS:
		if streak != int(COST[kind]):
			continue
		var ready := ready_list(killer)
		if not ready.has(kind):
			ready.append(kind)
		if str(killer.get("kind", "")) == "bot":
			use(killer, kind)


## 한 틱: 효과 시간을 줄이고, 플레이어가 누른 킬스트릭 버튼(player.streak_request)을 처리한다.
func tick(peers: Dictionary, delta: float) -> void:
	for team in 2:
		uav_left[team] = maxf(float(uav_left[team]) - delta, 0.0)
		jam_left[team] = maxf(float(jam_left[team]) - delta, 0.0)
	for id: int in peers:
		var entry: Dictionary = peers[id]
		var player = entry["player"]
		var slot := int(player.get("streak_request"))
		if slot <= 0:
			continue
		player.set("streak_request", 0)
		if slot <= KINDS.size() and player.get("alive"):
			use(entry, KINDS[slot - 1])


## 얻어 둔 킬스트릭을 쓴다. 없으면 false.
func use(entry: Dictionary, kind: String) -> bool:
	var ready := ready_list(entry)
	if not ready.has(kind):
		return false
	ready.erase(kind)
	used += 1
	var team := int(entry["team"])
	match kind:
		"uav":
			uav_left[team] = DURATION
		"counter_uav":
			jam_left[1 - team] = DURATION
	return true


## 한 참가자의 HUD 상태:
## [연속 킬, 준비된 킬스트릭(KINDS 순서 비트), 우리 UAV, 상대 UAV, 우리 미니맵 방해, 상대 미니맵 방해].
## 시간은 남은 초(0.1초 단위).
func status_for(entry: Dictionary) -> Array:
	var team := int(entry["team"])
	var other := 1 - team
	var mask := 0
	var ready := ready_list(entry)
	for index in KINDS.size():
		if ready.has(KINDS[index]):
			mask |= 1 << index
	return [
		int(entry.get("streak", 0)), mask,
		snappedf(uav_left[team], 0.1), snappedf(uav_left[other], 0.1),
		snappedf(jam_left[team], 0.1), snappedf(jam_left[other], 0.1),
	]


## 새 판: 효과와 모두의 연속 킬, 얻어 둔 킬스트릭을 지운다.
func reset(peers: Dictionary) -> void:
	uav_left = [0.0, 0.0]
	jam_left = [0.0, 0.0]
	for id: int in peers:
		var entry: Dictionary = peers[id]
		entry["streak"] = 0
		entry["streaks"] = []


static func ready_list(entry: Dictionary) -> Array:
	if not entry.has("streaks"):
		entry["streaks"] = []
	return entry["streaks"]
