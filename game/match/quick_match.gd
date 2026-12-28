extends RefCounted
## PLAY 판에서 고른 것(방식, 맵, 봇 수, 난이도)을 경기 시작 요청으로 바꾼다. 사격장의 START MATCH도 같은 것을 쓴다.
## 기본 방식은 그대로 시작하고, 규칙이 따로 필요한 방식(EXTRA)은 커스텀 게임의 미리 만든 규칙에 고른 맵과
## 난이도, 봇 수를 얹어 시작한다. 봇 수는 어느 방식이든 나를 뺀 전체다.

const Settings := preload("res://game/core/settings.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const Playlist := preload("res://game/match/playlist.gd")
const EXTRA := ["surv", "inf", "elim"]
const DEFAULT_BOTS := 9
const DEFAULT_BOTS_MOBILE := 5
const MOST_ALLIES := 5


## 마지막으로 PLAY 판에서 고른 것. 고른 적이 없으면 처음 값.
static func saved() -> Dictionary:
	var fallback := DEFAULT_BOTS_MOBILE if Settings.is_mobile() else DEFAULT_BOTS
	return {
		"mode": str(Settings.read(Settings.GAME_MODE, "tdm")),
		"map": str(Settings.read(Settings.MAP, "depot")),
		"bots": int(Settings.read(Settings.BOT_COUNT, fallback)),
		"difficulty": Settings.difficulty(),
	}


static func remember(picked: Dictionary) -> void:
	Settings.write(Settings.BOT_COUNT, picked["bots"])
	Settings.write(Settings.GAME_MODE, picked["mode"])
	Settings.write(Settings.DIFFICULTY, picked["difficulty"])
	Settings.write(Settings.MAP, picked["map"])


## 세션이 받는 [종류, 내용]: 기본 방식은 ["bots", 고른 것], EXTRA는 ["custom", {"rules": 규칙}].
static func request(picked: Dictionary) -> Array:
	if not picked["mode"] in EXTRA:
		return ["bots", picked]
	return ["custom", {"rules": rules_for(picked)}]


## 봇을 나눈 [우리 편 봇, 적]. 개인전과 감염은 모두 적이고, 생존은 넷에 하나꼴로 우리 편이다.
static func teams(mode: String, bots: int) -> Array:
	if mode in Playlist.SOLO or mode == "inf":
		return [0, bots]
	var allies := ceili((bots + 1) / 2.0) - 1
	if mode == "surv":
		allies = mini(roundi(bots * 0.25), MOST_ALLIES)
	return [allies, bots - allies]


## 규칙이 따로 필요한 방식의 규칙.
static func rules_for(picked: Dictionary) -> CustomRules:
	var base := {"mode": picked["mode"]}
	for preset: Array in CustomPresets.PRESETS:
		if preset[3]["mode"] == picked["mode"]:
			base = preset[3]
	var split := teams(picked["mode"], picked["bots"])
	var made := CustomPresets.build(base)
	made.set_value("map", picked["map"])
	made.set_value("difficulty", picked["difficulty"])
	made.set_value("allies", mini(split[0], MOST_ALLIES))
	made.set_value("enemies", split[1])
	return made
