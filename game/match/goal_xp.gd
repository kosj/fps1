extends RefCounted
## 킬 말고 그 방식의 목표로 얻는 경험치: 섬멸전과 폭탄전의 라운드, 건 게임의 단계, 생존의 물결, 감염에서 버틴 시간.
## 거점, 군번줄, 하드포인트는 점수판의 기록으로 따로 센다(xp_tracker.gd).
## 앞뒤 상태(Roster.extra_status)를 견주어 새로 이룬 것만 돌려주므로 서버가 따로 보낼 것이 없다.

const WAVE := 150
const ROUND := 150
const TIER := 25
## 감염자가 되지 않고 버틴 시간: HELD_SECONDS초마다(점수판의 1초 4점과 같다).
const HELD := 40
const HELD_SECONDS := 10


## before에서 now로 오며 이룬 것: [[경험치, 이유], ...]. team은 내 팀. 처음 받은 상태(before가 빈
## 사전)는 기준으로만 삼는다. 마지막 라운드와 물결은 판이 끝난 상태에 함께 실려 온다.
static func earned(before: Dictionary, now: Dictionary, team: int) -> Array:
	var found: Array = []
	if before.has("round") and now.has("round"):
		var done := bool(now["round"][3]) and not bool(before["round"][3])
		if done and int(now["round"][2]) == team:
			found.append([ROUND, "ROUND WON"])
	if before.has("tier") and now.has("tier"):
		for step in maxi(int(now["tier"]) - int(before["tier"]), 0):
			found.append([TIER, "NEXT TIER"])
	return found


## 버틴 시간(초)이 before에서 now가 되며 새로 채운 토막의 수.
static func held_steps(before: int, now: int) -> int:
	return maxi(floori(now / float(HELD_SECONDS)) - floori(before / float(HELD_SECONDS)), 0)
