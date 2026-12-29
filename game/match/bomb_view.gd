extends RefCounted
## 폭탄전 화면 표시(game/net/match_view.gd가 쓴다). Roster.extra_status의 "bomb"(BombRules.status_for)과
## "round"를 받아
## - 바닥 표시와 미니맵: 두 자리 A와 B. 폭탄이 놓이면 그 자리만 남기고, 폭탄(bomb_prop.gd)을 세운다.
## - 점수 막대 아래 칸(hud.hill): 이번 라운드에 할 일과 라운드 시간, 놓인 뒤에는 터질 때까지의 시간
## - 화면 가운데 아래의 안내(bomb_prompt.gd): 누를 단추와 놓거나 해체한 정도
## - 알림과 아나운서: 라운드마다 공격인지 수비인지, 놓임, 해체, 터짐

const BombProp := preload("res://game/match/bomb_prop.gd")
const BombPrompt := preload("res://game/ui/hud/bomb_prompt.gd")
const BombRules := preload("res://game/match/bomb_rules.gd")
const HillView := preload("res://game/match/hill_view.gd")
const ZoneMarker := preload("res://game/match/zone_marker.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
## 내가 놓는 동안 이만큼(0~1) 될 때마다 단추 소리가 난다.
const PLANT_STEP := 0.1
const NOWHERE := BombRules.NOWHERE
## 라운드가 끝난 까닭의 말: [이긴 팀이 볼 것, 진 팀이 볼 것]. 까닭과 이긴 쪽에 따라 고른다.
const ENDINGS := {
	BombRules.EXPLODED: ["TARGET DESTROYED", "THE BOMB WENT OFF"],
	BombRules.DEFUSED: ["BOMB DEFUSED", "THEY DEFUSED THE BOMB"],
	BombRules.WIPED: ["ENEMY TEAM ELIMINATED", "YOUR TEAM WAS ELIMINATED"],
	BombRules.TIMED_OUT: ["TIME RAN OUT  ·  SITES HELD", "TIME RAN OUT  ·  NO BOMB PLANTED"],
}

var active := false
var _markers: Array = []
## 바닥 표시를 만들 때의 공격팀(자리가 라운드마다 바뀐다).
var _marked_for := -1
var _prop: BombProp
var _prompt: BombPrompt
var _last: Array = []
var _last_round: Array = []


## view는 MatchView(팀 색, 아나운서). extra에 "bomb"이 없으면 폭탄전이 아니다.
func show(view, parent: Node, hud, map: Node, extra: Dictionary) -> void:
	if not extra.has("bomb") or map == null:
		if active:
			_leave(hud)
		return
	active = true
	var data: Array = extra["bomb"]
	var round_now: Array = extra["round"]
	var sites := BombRules.sites_for(map, int(data[0]))
	var planted := int(data[1])
	_mark(view, parent, sites, data)
	_place_bomb(parent, data, round_now)
	if hud != null:
		_show_hud(view, hud, map, sites, data, round_now)
		_show_prompt(view, hud, sites, data, extra)
	if not _last.is_empty():
		_announce(view, hud, data, round_now)
	elif planted == NOWHERE:
		_brief(view, hud, int(data[0]) == view.own_team, false, int(round_now[0]))
	_last = data.duplicate()
	_last_round = round_now.duplicate()


## 맵이 바뀌면 바닥 표시와 폭탄을 지운다(다음 상태에서 새 맵 것으로 다시 만든다).
func clear_markers() -> void:
	for marker: Node in _markers:
		marker.queue_free()
	_markers.clear()
	_marked_for = -1
	_drop_bomb()


## 이번 라운드에 할 일의 짧은 말(점수 막대 아래 칸).
static func duty(attacking: bool, planted: int, letter: String) -> String:
	if planted != NOWHERE:
		return "GUARD THE BOMB AT %s" % letter if attacking else "DEFUSE THE BOMB AT %s" % letter
	return "ATTACK A OR B" if attacking else "DEFEND A AND B"


func _leave(hud) -> void:
	active = false
	_last = []
	_last_round = []
	clear_markers()
	if _prompt != null:
		_prompt.queue_free()
		_prompt = null
	if hud != null:
		_name_button(hud.get_parent(), "")
		hud.hill.visible = false
		hud.minimap.set_zones([])


func _mark(view, parent: Node, sites: Array, data: Array) -> void:
	if parent == null:
		return
	if _marked_for != int(data[0]):
		clear_markers()
		_marked_for = int(data[0])
		for site: Array in sites:
			var marker := ZoneMarker.new()
			marker.position = site[1]
			parent.add_child(marker)
			_markers.append(marker)
	var planted := int(data[1])
	for index in _markers.size():
		_markers[index].visible = planted in [NOWHERE, index]
		_markers[index].set_state(UiStyle.ACCENT if planted == NOWHERE \
			else view.relative_color(int(data[0])), 0.0 if planted == NOWHERE else 1.0)


## 놓인 폭탄. 라운드가 끝나면(터지거나 해체되면) 치운다.
func _place_bomb(parent: Node, data: Array, round_now: Array) -> void:
	var live := int(data[1]) != NOWHERE and not bool(round_now[3])
	if live and _prop == null and parent != null:
		_prop = BombProp.new()
		_prop.position = data[2]
		parent.add_child(_prop)
	elif not live and _prop != null:
		if str(data[5]) == BombRules.EXPLODED:
			_prop.explode()
			_prop = null
		_drop_bomb()
	if _prop != null:
		_prop.left = float(round_now[1])
		_prop.set_worked_on(int(data[4]) > 0)


func _drop_bomb() -> void:
	if _prop != null:
		_prop.queue_free()
		_prop = null


func _show_hud(view, hud, map: Node, sites: Array, data: Array, round_now: Array) -> void:
	var planted := int(data[1])
	var attacking: bool = int(data[0]) == view.own_team
	var live := planted != NOWHERE and not bool(round_now[3])
	var letter := str(sites[planted][0]) if planted != NOWHERE else "A B"
	var color: Color = view.hud_color(int(data[0])) if live else UiStyle.NEUTRAL
	var span := float(view.custom.value("fuse" if live else "round_time"))
	hud.hill.visible = true
	hud.hill.set_state(letter, duty(attacking, planted, letter), Color(color, 0.75), live,
		int(round_now[1]), float(round_now[1]) / span, "",
		HillView.place_name(map, sites[planted]) if planted != NOWHERE else "")
	var spots: Array = []
	for index in sites.size():
		if planted in [NOWHERE, index]:
			spots.append([sites[index][0], sites[index][1],
				color if live else UiStyle.ACCENT, live])
	hud.minimap.set_zones(spots)


## 내가 자리에 서 있으면 누를 단추를, 누르고 있으면 끝난 정도를 보인다.
func _show_prompt(view, hud, sites: Array, data: Array, extra: Dictionary) -> void:
	var player = hud.get_parent()
	if _prompt == null:
		_prompt = BombPrompt.new()
		hud.add_child(_prompt)
		# 점수판과 결과 화면이 덮도록 맨 아래에 둔다.
		hud.move_child(_prompt, 0)
	var planted := int(data[1])
	var attacking: bool = int(data[0]) == view.own_team
	var busy: bool = bool(extra["round"][3]) or extra.has("start") or extra.has("next")
	var able := false
	if player is Node3D and bool(player.get("alive")) and not busy:
		var at: Vector3 = player.global_position
		able = attacking and planted == NOWHERE and BombRules.inside(sites, at) != NOWHERE \
			or not attacking and planted != NOWHERE and at.distance_to(data[2]) <= BombRules.REACH
	_prompt.show_job(attacking, able, int(data[4]), float(data[3]))
	_name_button(player, _prompt.job)
	if int(data[4]) == 1 and planted == NOWHERE and player is Node3D \
			and (_last.is_empty() or _plant_steps(data) > _plant_steps(_last)):
		WorldSound.at(player, "plant_beep", (player as Node3D).global_position + Vector3.UP * 0.6)


## 터치 화면의 재장전 단추를 그 일의 단추로 바꾼다.
static func _name_button(player, job: String) -> void:
	if player is Node3D and player.get("touch") != null:
		player.touch.job = job


static func _plant_steps(data: Array) -> int:
	return floori(float(data[3]) / PLANT_STEP + 0.01)


## 지난 상태와 비교해 바뀐 것을 알린다.
func _announce(view, hud, data: Array, round_now: Array) -> void:
	var attacking: bool = int(data[0]) == view.own_team
	var planted := int(data[1])
	if int(round_now[0]) != int(_last_round[0]):
		_brief(view, hud, attacking, int(data[0]) != int(_last[0]), int(round_now[0]))
	if planted != NOWHERE and int(_last[1]) == NOWHERE:
		# 어느 자리인지는 바로 위의 배지에 있다.
		_notice(hud, "BOMB PLANTED", "alarm")
		if view.announcer != null:
			view.announcer.announce("bomb_planted")
	if planted != NOWHERE and int(round_now[1]) <= 10 and int(_last_round[1]) > 10 \
			and not bool(round_now[3]) and view.announcer != null:
		view.announcer.announce("ten_seconds")
	if bool(round_now[3]) and not bool(_last_round[3]) and ENDINGS.has(data[5]):
		var won: bool = int(round_now[2]) == view.own_team
		_notice(hud, ENDINGS[data[5]][0 if won else 1], "ready" if won else "jam")
		if str(data[5]) == BombRules.DEFUSED and view.announcer != null:
			view.announcer.announce("bomb_defused")


func _brief(view, hud, attacking: bool, swapped: bool, number: int) -> void:
	var job := "ATTACK  ·  PLANT THE BOMB AT A OR B" if attacking \
		else "DEFEND  ·  KEEP THEM OFF A AND B"
	_notice(hud, ("SIDES SWAPPED  ·  %s" if swapped else "ROUND %d  ·  %s" % [number, "%s"]) % job,
		"uav")
	if view.announcer != null:
		view.announcer.announce("attack" if attacking else "defend")


static func _notice(hud, text: String, cue: String) -> void:
	if hud == null:
		return
	hud.show_notice(text)
	if hud.streaks != null:
		hud.streaks.cue(cue)
