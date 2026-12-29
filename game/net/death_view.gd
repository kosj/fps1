extends RefCounted
## 죽어 있는 동안의 화면(game/net/match_view.gd가 매 틱 부른다).
## - 죽으면 데스캠(game/player/death_cam.gd)이 나를 쓰러뜨린 사람을 비춘다.
## - 다시 나올 수 없으면(목숨을 다 썼거나 섬멸전의 라운드에서 쓰러졌으면) WATCH_AFTER초 뒤부터 살아 있는
##   우리 편을 따라가며 본다(spectate_cam.gd). 발사와 정조준 단추, 터치의 화살표로 사람을 넘긴다.
## - 모두가 적인 방식에는 우리 편이 없으므로 남은 사람 누구나 본다. 이 판에서는 더 할 일이 없는 사람이다.

const DeathCam := preload("res://game/player/death_cam.gd")
const SpectateCam := preload("res://game/player/spectate_cam.gd")
const SpectateBar := preload("res://game/ui/hud/spectate_bar.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const WATCH_AFTER := 3.0
## 라운드 도중에 들어와 비출 사람이 없을 때 기다리는 시간과, 보던 사람이 쓰러진 뒤 넘어가기까지(초).
const WATCH_SOON := 0.5
const LINGER := 1.5

## 데스캠을 켠 횟수(자동 검사 보고).
var death_cams := 0
## 지금 보고 있는 사람. 0이면 관전하지 않는다.
var watched := 0

var _death_cam: DeathCam
var _spectate_cam: SpectateCam
var _bar: SpectateBar
## 그동안 쉬는 플레이어 카메라.
var _player_camera: Camera3D
var _dead_for := 0.0
var _lost_for := 0.0


## 볼 수 있는 사람: 살아 있는 우리 편. solo면 살아 있는 모두.
## others는 클라이언트면 원격 아바타(id -> RemoteAvatar), 아니면 참가자 목록(id -> 항목).
static func watchable(local, others: Dictionary, avatars: bool, team: int, solo: bool) -> Array:
	var found: Array = []
	for id: int in others:
		var body = others[id] if avatars else others[id]["player"]
		var side := int(body.get_meta("team", -1)) if avatars else int(others[id]["team"])
		if body != local and bool(body.get("alive")) and (solo or side == team):
			found.append(id)
	return found


## view는 MatchView, info는 내가 죽은 사정(Authority.death_info), over는 판이 끝났는지.
func follow(view, local, others: Dictionary, avatars: bool, info: Array, over: bool) -> void:
	if local.alive or over:
		_leave(local)
		return
	_dead_for += 1.0 / Engine.physics_ticks_per_second
	if _is_out(view) and _dead_for >= (WATCH_AFTER if _death_cam != null else WATCH_SOON):
		_watch(view, local, others, avatars)
	if watched == 0 and _death_cam == null:
		_show_killer(view, local, others, avatars, info)


## 지금 보고 있는 사람의 몸. 미니맵이 그 자리를 비춘다. 관전하지 않으면 null.
func watched_body(others: Dictionary, avatars: bool) -> Node3D:
	if watched == 0 or not others.has(watched):
		return null
	return others[watched] if avatars else others[watched]["player"]


static func _is_out(view) -> bool:
	return int(view.extra.get("lives", -1)) == 0


func _watch(view, local, others: Dictionary, avatars: bool) -> void:
	var ids := watchable(local, others, avatars, view.own_team, view.is_solo())
	var step := _step(local)
	var next := watched
	if watched == 0:
		next = _nearest(local, ids, others, avatars)
	elif not ids.has(watched):
		# 보던 사람이 쓰러지면 잠깐 머물다 넘어간다.
		_lost_for += 1.0 / Engine.physics_ticks_per_second
		if _lost_for >= LINGER or step != 0:
			next = SpectateCam.next_id(ids, watched, 1)
	elif step != 0:
		next = SpectateCam.next_id(ids, watched, step)
	if next == 0:
		return
	if next != watched:
		_lost_for = 0.0
		watched = next
		_look_at(local, _body(others[next], avatars))
	if _bar != null:
		_bar.show_watched("ELIMINATED" if view.extra.has("round") else "OUT OF LIVES",
			view.name_of(watched, -1), UiStyle.NEUTRAL if view.is_solo() else UiStyle.ally(),
			ids.size() > 1, local.touch != null)


## 사람을 넘기라는 입력: 1은 다음, -1은 앞.
func _step(local) -> int:
	if local.touch != null:
		return _bar.take_step() if _bar != null else 0
	return int(Input.is_action_just_pressed("fire")) - int(Input.is_action_just_pressed("aim"))


static func _nearest(local, ids: Array, others: Dictionary, avatars: bool) -> int:
	var best := 0
	var best_gap := INF
	for id: int in ids:
		var body = others[id] if avatars else others[id]["player"]
		var gap: float = body.global_position.distance_to(local.global_position)
		if gap < best_gap:
			best = id
			best_gap = gap
	return best


## 화면에 그려지는 몸: 원격 아바타거나, 혼자 하는 경기면 봇의 아바타.
static func _body(other, avatars: bool) -> Node3D:
	if avatars:
		return other
	return other["avatar"] if other["avatar"] != null else other["player"]


func _look_at(local, body: Node3D) -> void:
	_remember_eye(local)
	if _spectate_cam == null:
		_spectate_cam = SpectateCam.new()
		local.get_parent().add_child(_spectate_cam)
		_spectate_cam.make_current()
		if _death_cam != null:
			_death_cam.queue_free()
			_death_cam = null
		if local.hud != null:
			_bar = SpectateBar.new()
			local.hud.add_child(_bar)
			# 점수판과 결과 화면이 덮도록 맨 아래에 둔다.
			local.hud.move_child(_bar, 0)
			local.hud.set_rule("watching", true)
	_spectate_cam.watch(body)


## 죽인 사람이 보이면 데스캠을 켠다. 자폭이나 사정을 모르면(옛 서버) 켜지 않는다.
func _show_killer(view, local, others: Dictionary, avatars: bool, info: Array) -> void:
	var killer_id := int(info[0]) if info.size() > 6 else -1
	if killer_id < 0 or not others.has(killer_id):
		return
	var eye: Camera3D = local.get_viewport().get_camera_3d()
	if eye == null:
		return
	_remember_eye(local)
	_death_cam = DeathCam.new()
	_death_cam.others = others
	death_cams += 1
	local.get_parent().add_child(_death_cam)
	var killer: Node3D = others[killer_id] if avatars else others[killer_id]["player"]
	_death_cam.start(eye.global_transform, local.global_position, eye.fov, killer,
		view.name_of(killer_id, -1), view.hud_color(int(info[6])))
	_death_cam.make_current()


func _remember_eye(local) -> void:
	if _player_camera == null:
		_player_camera = local.get_viewport().get_camera_3d()


## 살아나거나 판이 끝나면 플레이어 카메라로 돌아간다.
func _leave(local) -> void:
	_dead_for = 0.0
	_lost_for = 0.0
	if _player_camera == null:
		return
	if is_instance_valid(_player_camera):
		_player_camera.make_current()
	_player_camera = null
	watched = 0
	for node: Node in [_death_cam, _spectate_cam, _bar]:
		if node != null:
			node.queue_free()
	if _bar != null and local.hud != null:
		local.hud.set_rule("watching", false)
	_death_cam = null
	_spectate_cam = null
	_bar = null
