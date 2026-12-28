extends RefCounted
## 장비와 킬스트릭의 선택(로드아웃의 EQUIPMENT 화면). 총과 따로, 모든 총에 함께 쓴다.
## - 살상: 세열 수류탄(손에서 신관을 태우고, 튕겨 모서리를 넘긴다) / 점착 폭탄(벽과 사람에 붙는다. 태울 수
##   없고 폭발이 좁다)
## - 전술: 섬광탄(보고 있던 적의 눈이 먼다) / 연막탄(9초 동안 아무도, 봇도 그 너머를 보지 못한다)
## - 킬스트릭: 다섯 가지 가운데 셋. 필요한 킬 수가 모두 달라 싼 것부터 늘어선다(killstreaks.gd).
##
## 고른 것은 정수 하나(살상 + 전술 × 2 + 킬스트릭 묶음 × 4, 0~39)이고, 로드아웃 코드의 가장 윗자리에
## 실려(attachments.gd의 pack) 총과 함께 저장, 전송, 확인된다. 0은 예전부터 쓰던 구성이라, 이 자리가 없던
## 로드아웃 코드도 그대로 읽힌다. 범위를 벗어난 수는 0으로 본다: 무엇을 드는지는 서버가 정한다.

const Killstreaks := preload("res://game/match/killstreaks.gd")
const Settings := preload("res://game/core/settings.gd")
const LETHALS := ["frag", "sticky"]
const TACTICALS := ["flash", "smoke"]
## 고를 수 있는 킬스트릭 묶음(Killstreaks.KINDS의 번호 셋). 저장되므로 차례를 바꾸지 않는다. 첫째가 기본이다.
const STREAK_SETS := [
	[0, 1, 2], [0, 1, 3], [0, 1, 4], [0, 2, 3], [0, 2, 4],
	[0, 3, 4], [1, 2, 3], [1, 2, 4], [1, 3, 4], [2, 3, 4],
]
const PICKS := 3
const COUNT := 40
const SETTING := "loadout/kit"
## 화면 이름과 장단점.
const TITLES := {
	"frag": "FRAG GRENADE", "sticky": "STICKY BOMB",
	"flash": "FLASHBANG", "smoke": "SMOKE GRENADE",
}
const NOTES := {
	"frag": "Hold to cook, bounce it round corners  ·  wide blast",
	"sticky": "Clings to walls and people, two seconds  ·  smaller blast, no cooking",
	"flash": "Blinds enemies who look at it",
	"smoke": "Nine seconds of cover nobody sees through  ·  hides them too",
}


static func pack(lethal: int, tactical: int, streak_set: int) -> int:
	return (
		clampi(lethal, 0, LETHALS.size() - 1)
		+ clampi(tactical, 0, TACTICALS.size() - 1) * 2
		+ clampi(streak_set, 0, STREAK_SETS.size() - 1) * 4
	)


static func valid(kit: int) -> int:
	return kit if kit >= 0 and kit < COUNT else 0


static func lethal_of(kit: int) -> String:
	return LETHALS[valid(kit) % 2]


static func tactical_of(kit: int) -> String:
	return TACTICALS[valid(kit) / 2 % 2]


## 고른 킬스트릭 셋(이름). 싼 것부터라 칸 1, 2, 3의 차례와 같다.
static func streaks_of(kit: int) -> Array:
	var chosen: Array = []
	for index: int in STREAK_SETS[valid(kit) / 4]:
		chosen.append(Killstreaks.KINDS[index])
	chosen.sort_custom(func(a: String, b: String) -> bool:
		return Killstreaks.COST[a] < Killstreaks.COST[b])
	return chosen


## 킬스트릭 셋(이름)으로 만든 묶음 번호. 그런 묶음이 없으면 -1.
static func set_of(kinds: Array) -> int:
	var wanted := kinds.map(func(kind: String) -> int: return Killstreaks.KINDS.find(kind))
	wanted.sort()
	return STREAK_SETS.find(wanted)


## 살상(0)이나 전술(1) 칸의 선택을 바꾼 것.
static func with_item(kit: int, slot: int, choice: int) -> int:
	kit = valid(kit)
	if slot == 0:
		return pack(choice, kit / 2 % 2, kit / 4)
	return pack(kit % 2, choice, kit / 4)


## 킬스트릭 하나를 더 고른다. 셋이 차 있으므로 slot번째 것(0~2)과 바꾼다. 이미 고른 것이면 그대로.
static func with_streak(kit: int, slot: int, kind: String) -> int:
	var chosen := streaks_of(kit)
	if chosen.has(kind) or not Killstreaks.KINDS.has(kind):
		return valid(kit)
	chosen[clampi(slot, 0, PICKS - 1)] = kind
	return pack(valid(kit) % 2, valid(kit) / 2 % 2, set_of(chosen))


static func saved() -> int:
	return valid(int(Settings.read(SETTING, 0)))


static func save(kit: int) -> void:
	Settings.write(SETTING, valid(kit))
