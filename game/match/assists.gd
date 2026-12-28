extends RefCounted
## 도움(assist): 다른 사람이 마무리한 적을 앞서 다치게 했으면 받는다. 준 피해가 클수록 많이 받는다.
## 맞은 사람의 기록(entry["harm"])에 쏜 사람마다 [피해 합, 마지막으로 맞힌 시각(초)]을 적어 두고, 쓰러진
## 순간에 나눈다(settle). 오래전(WINDOW)에 맞힌 것은 잊고, 다시 태어나면 지운다.
## 판정 권한이 있는 쪽에서만 돌고, 노드와 무관해 단위 테스트한다.

const WINDOW := 12.0
## 이보다 적게(최대 체력에 대한 몫) 다치게 한 것은 도움이 아니다(스친 파편).
const LEAST_SHARE := 0.12
const LEAST_XP := 25
const MOST_XP := 75


## 피해를 적는다. lost는 실제로 깎인 체력.
static func note(victim: Dictionary, shooter_id: int, lost: float, now: float) -> void:
	var harm: Dictionary = victim.get_or_add("harm", {})
	var row: Array = harm.get(shooter_id, [0.0, now])
	if now - float(row[1]) > WINDOW:
		row[0] = 0.0
	row[0] = float(row[0]) + lost
	row[1] = now
	harm[shooter_id] = row


static func forget(victim: Dictionary) -> void:
	if victim.has("harm"):
		(victim["harm"] as Dictionary).clear()


## 쓰러진 순간: 마무리한 사람(killer_id)과 같은 편을 뺀 사람들에게 도움을 준다. health는 그 사람의 최대 체력.
static func settle(
	peers: Dictionary, killer_id: int, victim: Dictionary, health: float, now: float
) -> void:
	var harm: Dictionary = victim.get("harm", {})
	for id: int in harm:
		var share := float(harm[id][0]) / maxf(health, 1.0)
		if id == killer_id or not peers.has(id) or share < LEAST_SHARE \
				or now - float(harm[id][1]) > WINDOW or peers[id]["team"] == victim["team"]:
			continue
		peers[id]["assists"] = int(peers[id].get("assists", 0)) + 1
		peers[id]["assist_xp"] = int(peers[id].get("assist_xp", 0)) + xp_for(share)
	forget(victim)


## 준 피해의 몫(0~1)에 따른 경험치(5 단위).
static func xp_for(share: float) -> int:
	return clampi(roundi(lerpf(LEAST_XP, MOST_XP, share) / 5.0) * 5, LEAST_XP, MOST_XP)
