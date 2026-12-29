extends RefCounted
## 커스텀 게임의 RANDOM 단추: 방식과 맵을 고르고 재미있는 변화 두세 가지를 섞는다.
## 아무 규칙이나 뽑으면 놀 수 없는 판(칼만 드는데 헤드샷만 인정 등)이 되므로, 서로 어울리는 묶음에서 고른다.

const CustomRules := preload("res://game/match/custom_rules.gd")
const MODES := ["tdm", "tdm", "dom", "kc", "hp", "ffa", "ffa", "gun", "surv", "elim", "inf",
	"bomb"]
## 하나만 뽑는 변화 묶음. 각 항목은 규칙 이름 -> 값.
const TWISTS := [
	# 무기
	[{}, {"weapons": "shotgun", "speed": 1.25}, {"weapons": "sniper", "damage": 100.0},
		{"weapons": "pistol", "damage": 1.5}, {"weapons": "knife", "speed": 1.25, "streaks": false},
		{"weapons": "random"}, {"weapons": "smg"}, {"ammo": "bottomless", "recoil": 0.5}],
	# 몸
	[{}, {"speed": 1.5}, {"gravity": 0.4}, {"gravity": 0.65, "speed": 1.25}, {"health": 200},
		{"health": 50, "regen": "fast"}, {"heal": 1000, "regen": "off"}],
	# 장비와 흐름
	[{}, {"frags": 99}, {"flashes": 4, "frags": 0}, {"respawn": 0.5}, {"lives": 5}, {"recoil": 0.0}],
]


## rng로 놀 수 있는 규칙 하나를 만든다. 기본 규칙과 적어도 두 가지는 다르다.
static func roll(rng: RandomNumberGenerator) -> CustomRules:
	var made := CustomRules.new()
	while true:
		made = _attempt(rng)
		if made.changes().size() >= 2:
			break
	return made


static func _attempt(rng: RandomNumberGenerator) -> CustomRules:
	var made := CustomRules.new()
	made.custom = true
	var mode: String = MODES[rng.randi() % MODES.size()]
	made.set_value("mode", mode)
	made.set_index("map", rng.randi() % (CustomRules.field("map")[4] as Array).size())
	for group: Array in TWISTS:
		var twist: Dictionary = group[rng.randi() % group.size()]
		for key: String in twist:
			made.set_value(key, twist[key])
	match mode:
		"ffa", "gun":
			made.set_value("enemies", 5 + rng.randi() % 4)
		"surv":
			made.set_value("allies", 1 + rng.randi() % 3)
			made.set_value("enemies", 8)
			# 목숨이 끝없으면 생존은 끝나지 않는다.
			made.set_value("lives", 3)
			made.set_value("time", 1200)
		"inf":
			made.set_value("enemies", 9 + rng.randi() % 3)
			made.set_value("time", 180)
		_:
			var side := 3 + rng.randi() % 3
			made.set_value("allies", side - 1)
			made.set_value("enemies", side)
	return made
