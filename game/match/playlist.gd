extends RefCounted
## 커스텀 게임이 아닌 판의 규칙. 방식은 MODES에서 돌아가고, 규칙은 거의 모두 기본값이다.
## - 다른 것은 셋(TWEAKS). 건 게임은 무기가 킬마다 바뀌므로 킬스트릭과 수류탄을 빼고 빨리 되살아난다.
##   폭탄전은 라운드가 끝을 정하므로 시계를 넉넉히 둔다(일곱 라운드가 다 가도 끊기지 않게).
##   킬 컨펌드는 서로 군번줄을 막으면 점수가 거의 오르지 않으므로 시계가 5분에 끊는다.
## - 여기서 만든 규칙은 custom이 꺼져 있다. 경험치를 깎지 않고, 봇이 사람 수에 맞춰 드나든다.
## 다음 판 투표에 올릴 후보도 여기서 고른다.

const CustomRules := preload("res://game/match/custom_rules.gd")
const MODES := ["tdm", "dom", "kc", "hp", "ffa", "gun", "bomb"]
## 모두가 적이라 한 사람이 한 팀인 방식.
const SOLO := ["ffa", "gun"]
const TWEAKS := {
	"gun": {"streaks": false, "frags": 0, "flashes": 0, "respawn": 1.5},
	"bomb": {"time": 900},
	"kc": {"time": 300},
}
## 다음 판 투표의 후보 수.
const CHOICES := 3


static func rules_for(mode: String) -> CustomRules:
	var made := CustomRules.new()
	if mode in SOLO:
		made.set_value("mode", mode)
	var tweaks: Dictionary = TWEAKS.get(mode, {})
	for key: String in tweaks:
		made.set_value(key, tweaks[key])
	return made


## 투표에 올릴 [맵, 방식] CHOICES개. 첫째는 아무도 고르지 않으면 하게 되는 판(first)이고, 나머지는
## 맵과 방식이 서로 다르게, 방금 한 맵(now)은 되도록 빼고 고른다. modes가 하나면 맵만 다르다.
static func choices(
	first: Array, now: Array, maps: Array, modes: Array, rng: RandomNumberGenerator
) -> Array:
	var made: Array = [first]
	var other_maps := _others(maps, first[0], now[0], rng)
	var other_modes := _others(modes, first[1], now[1], rng)
	for index in mini(CHOICES - 1, other_maps.size()):
		var mode: String = first[1] if other_modes.is_empty() \
			else other_modes[index % other_modes.size()]
		made.append([other_maps[index], mode])
	return made


## all에서 taken을 빼고 섞는다. 방금 한 것(last)은 맨 뒤에 둔다.
static func _others(
	all: Array, taken: String, last: String, rng: RandomNumberGenerator
) -> Array:
	var left := all.filter(func(name: String) -> bool: return name != taken and name != last)
	for index in range(left.size() - 1, 0, -1):
		var swap := rng.randi_range(0, index)
		var held: Variant = left[index]
		left[index] = left[swap]
		left[swap] = held
	if last != taken and all.has(last):
		left.append(last)
	return left
