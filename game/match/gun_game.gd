extends RefCounted
## 건 게임(Call of Duty: Black Ops의 도박 경기에서 시작한 방식). 모두가 적이다.
## - 같은 무기로 시작해 킬을 낼 때마다 다음 무기로 바뀐다. 마지막 칼로 킬을 내면 이긴다.
## - 근접 공격이나 칼에 죽으면 한 단계 내려간다(원작의 굴욕 규칙).
## - 팀 점수는 그 사람의 단계다(혼자가 한 팀).
## 판정 권한이 있는 쪽에서만 돌고, 무기는 로드아웃 코드로 스냅샷에 실려 클라이언트에 간다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Participant := preload("res://game/net/participant.gd")
## 단계마다의 무기: [무기 번호, 조준경, 총구, 탄창]. 가벼운 총에서 시작해 무기 종류가 번갈아 바뀌고 칼로 끝난다.
## 주무기 여섯이 부착물을 바꿔 가며 세 번쯤 나온다. 그래서 같은 총도 앞 단계와 다르게 다룬다.
const LADDER := [
	[4, 0, 0, 0], [1, 0, 0, 0], [2, 0, 0, 0], [0, 0, 0, 0], [7, 0, 0, 0], [6, 0, 0, 0],
	[1, 1, 1, 0], [0, 1, 0, 0], [2, 0, 2, 1], [3, 0, 0, 0], [7, 1, 2, 0], [6, 1, 0, 0],
	[1, 0, 2, 1], [0, 2, 1, 0], [8, 0, 0, 0], [7, 2, 0, 0], [3, 0, 1, 0], [6, 2, 1, 0],
	[5, 0, 0, 0],
]


static func size() -> int:
	return LADDER.size()


## 단계의 로드아웃 코드. 끝을 넘으면 마지막 무기.
static func code(tier: int) -> int:
	var step: Array = LADDER[clampi(tier, 0, LADDER.size() - 1)]
	return Attachments.pack(step[0], Attachments.build_code(step[1], step[2], step[3]))


static func title(tier: int) -> String:
	return Armory.title(LADDER[clampi(tier, 0, LADDER.size() - 1)][0])


## 킬 하나를 반영한다: 죽인 사람은 한 단계 오르고, 칼이나 개머리판에 죽은 사람은 내려간다.
## 두 사람의 새 단계를 [죽인 사람, 죽은 사람]으로 돌려준다.
static func on_kill(killer: Participant, victim: Participant, cause: String) -> Array:
	var up := killer.tier + 1
	var down := victim.tier
	if cause == "melee":
		down = maxi(down - 1, 0)
	killer.tier = up
	victim.tier = down
	return [up, down]
