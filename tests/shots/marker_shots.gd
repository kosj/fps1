extends "res://tests/shots/fight_shots.gd"
## 맞혔다는 신호와 쏠 때의 화면을 견주는 캡처: 약하게·세게 맞힌 표시, 헤드샷, 방탄복, 막힘, 킬, 피해 숫자,
## 그리고 총마다 정조준하고 쏜 바로 다음 화면(총구 옆의 빛, 기울기와 시야)과 그 직전 화면.
##
##   xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tests/shots/marker_shots.tscn -- --out=/tmp/marker

const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
## [이름, 헤드샷, 킬, 준 피해, 방탄복]
const MARKS := [
	["light", false, false, 17.0, false], ["usual", false, false, 28.0, false],
	["heavy", false, false, 85.0, false], ["head", true, false, 46.0, false],
	["armor", false, false, 28.0, true], ["armor_head", true, false, 46.0, true],
	["blocked", false, false, 0.0, false], ["kill", true, true, 40.0, false],
]
## [이름, 무기 번호]
const GUNS := [["vk7", 0], ["shotgun", 2], ["dmr", 6]]


func _ready() -> void:
	Settings.path = "user://marker_shots.cfg"
	super()


func _make_plan() -> Array:
	var plan := [[5, _start], [40, _begin], [60, _place.bind(0, 0, 9.0)]]
	var at := 100
	for mark: Array in MARKS:
		plan.append([at, _mark.bind(mark)])
		plan.append([at + 2, "mark_%s" % mark[0]])
		at += 60
	plan.append([at, Options.store.bind("damage_numbers", true)])
	for shot in 3:
		plan.append([at + 6 * shot, _mark.bind(MARKS[1])])
	plan.append([at + 14, "numbers"])
	plan.append([at + 15, Options.store.bind("damage_numbers", false)])
	at += 80
	for gun: Array in GUNS:
		plan.append([at, _place.bind(0, gun[1], 14.0)])
		plan.append([at + 1, _press.bind("aim")])
		plan.append([at + 50, "%s_before" % gun[0]])
		plan.append([at + 53, _press.bind("fire")])
		plan.append([at + 54, "%s_shot" % gun[0]])
		plan.append([at + 55, _release.bind("fire")])
		plan.append([at + 58, "%s_after" % gun[0]])
		plan.append([at + 60, _release.bind("aim")])
		at += 100
	plan.append([at, _quit])
	return plan


## 표시를 이어 찍는 동안에도 봇에게 쓰러지지 않게 늘 보호해 둔다.
func _hold_everyone() -> void:
	super()
	if _player == null:
		return
	var peers: Dictionary[int, Participant] = _game.call("peers")
	for id: int in peers:
		if peers[id].player == _player:
			peers[id].protected = 1.0


func _mark(mark: Array) -> void:
	_player.call("show_hit", mark[1], mark[2], mark[3], mark[4])
