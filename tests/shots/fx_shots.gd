extends "res://tests/shots/fight_shots.gd"
## 효과가 가장 볼만한 순간의 캡처: 수류탄과 공습 폭탄이 터진 뒤 여러 때, 섬광탄, 총구 화염(허리·조준),
## 표면마다의 탄흔, 거점 고리(비었을 때, 점령 중, 우리 것). 정지 그림 한 장으로는 놓치는 것을 본다.
##
##   xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tests/shots/fx_shots.tscn -- --out=/tmp/fx
##   ... -- --gear --out=/tmp/fx                    고르는 장비와 저격 조준경의 반짝임만: 연막(밖, 가장자리,
##                                                 속, 걷힐 때), 겨누는 저격수, 숨 막대가 보이는 조준경,
##                                                 붙은 점착 폭탄
##   ... -- --map=refinery --zones --out=/tmp/fx     그 맵의 점령전 거점들에 놓인 고리만
##   ... -- --sequence --out=/tmp/fx                 효과마다 이어지는 장면(1/60초 간격). 파일 이름은
##                                                   <효과>_<터지고 나서 몇 번째 화면>이다
##   ... -- --sequence=grenade,hip_rifle --out=...    그 효과만. 이름은 _sequences에 있다

const Effects := preload("res://game/fx/effects.gd")
const AirstrikeFx := preload("res://game/fx/airstrike_fx.gd")
const JetMesh := preload("res://game/fx/jet_mesh.gd")
const ImpactKinds := preload("res://game/fx/impact_kinds.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const ZoneMarker := preload("res://game/match/zone_marker.gd")
## 터지고 나서 찍는 때(틱).
const BLAST_AT := [2, 5, 11, 24, 50, 100]
const FLASH_AT := [3, 8, 24]
## LR-12의 무기 번호(game/weapons/armory.gd의 WEAPONS).
const SNIPER := 3
const KINDS := ["wall", "container", "crate", "ground", "brick", "snow", "shed_glass"]

var _zone: Node3D
var _camera: Camera3D
var _target := Vector3.ZERO


func _make_plan() -> Array:
	var plan := [[5, _start], [40, _begin], [60, _place.bind(0, 0, 9.0)], [70, _clear]]
	var at := 100
	if OS.get_cmdline_user_args().has("--zones"):
		for index in 3:
			plan.append([at, _look_at_zone.bind(index)])
			plan.append([at + 30, "zone_%s" % "abc"[index]])
			at += 40
		plan.append([at, _quit])
		return plan
	if OS.get_cmdline_user_args().has("--gear"):
		return plan + _gear_plan(at)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sequence"):
			return plan + _sequence_plan(at, arg.trim_prefix("--sequence").trim_prefix("="))
	for name: String in ["grenade", "bomb"]:
		plan.append([at, _blast.bind(name)])
		for after: int in BLAST_AT:
			plan.append([at + after, "%s_%03d" % [name, after]])
		at += 300
	plan.append([at, _flashbang])
	for after: int in FLASH_AT:
		plan.append([at + after, "flashbang" if after == FLASH_AT[0] else "flashbang_%03d" % after])
	at += 200
	for step: Array in [["hip", 0], ["ads", 0], ["shotgun", 2], ["sniper", SNIPER]]:
		plan.append([at, _arm.bind(step[1], step[0] != "hip")])
		plan.append([at + 50, _press.bind("fire")])
		plan.append([at + 51, "muzzle_%s" % step[0]])
		plan.append([at + 54, _release.bind("fire")])
		plan.append([at + 56, _release.bind("aim")])
		at += 90
	plan.append([at, _marks])
	plan.append([at + 40, "marks"])
	at += 60
	for step: Array in [["neutral", -1, 0.0], ["taking", 0, 0.4], ["ours", 0, 1.0], ["enemy", 1, 0.0]]:
		plan.append([at, _show_zone.bind(step[1], step[2])])
		plan.append([at + 12, "zone_%s" % step[0]])
		at += 20
	plan.append([at + 20, _quit])
	return plan


## 이어지는 장면들: 이름 -> [준비, 준비가 끝나기까지(틱), 터뜨리기, 찍는 때(틱), 치우기]. 처음에는 한 화면도 거르지
## 않고, 느려지면 드문드문 찍는다.
func _sequences() -> Dictionary:
	var shot := _ticks([[0, 9, 1]])
	var spray := _ticks([[0, 8, 1], [8, 40, 4], [40, 110, 6]])
	var hit := _ticks([[0, 10, 1], [10, 30, 2], [30, 80, 6]])
	var boom := _ticks([[0, 16, 1], [16, 40, 3], [40, 100, 10], [100, 241, 20]])
	var fire := _press.bind("fire")
	var stop := func() -> void:
		_release("fire")
		_release("aim")
	var list := {}
	for gun: Array in [
		["rifle", 0], ["smg", 1], ["shotgun", 2], ["sniper", SNIPER], ["lmg", 7], ["pistol", 4],
	]:
		list["hip_" + str(gun[0])] = [_arm.bind(gun[1], false), 60, fire, shot, stop]
		list["aimed_" + str(gun[0])] = [_arm.bind(gun[1], true), 70, fire, shot, stop]
	list["burst"] = [_arm.bind(0, false), 60, _burst, spray, stop]
	for index in KINDS.size():
		var kind: String = KINDS[index]
		list["hit_" + kind] = [_look_along_wall, 20, _hit_wall.bind(kind), hit, _own_eyes]
	list["hit_ahead"] = [_face_sunny_wall, 20, _hit_wall.bind("wall"), hit, _own_eyes]
	list["tracer"] = [_look_across.bind(9.0), 20, _pass_by, _ticks([[0, 14, 1]]), _own_eyes]
	list["grenade"] = [_look_across.bind(10.0), 20, _blast_there.bind(false), boom, _own_eyes]
	list["bomb"] = [_look_across.bind(24.0), 20, _blast_there.bind(true), boom, _own_eyes]
	list["jet"] = [_look_at_jet, 4, _ticks_only, _ticks([[0, 1, 1]]), _own_eyes]
	list["flash"] = [_look_across.bind(8.0), 20, _flash_there, boom, _own_eyes]
	list["smoke"] = [_look_across.bind(12.0), 20, _smoke_there,
		_ticks([[0, 60, 6], [60, 640, 40]]), _own_eyes]
	return list


func _sequence_plan(at: int, wanted: String) -> Array:
	var plan := []
	var list := _sequences()
	for name: String in list:
		if wanted != "" and not name in wanted.split(","):
			continue
		var step: Array = list[name]
		plan.append([at, step[0]])
		at += int(step[1])
		plan.append([at, step[2]])
		for tick: int in step[3]:
			plan.append([at + tick, "%s_%03d" % [name, tick]])
		at += int((step[3] as Array).back()) + 2
		plan.append([at, step[4]])
		at += 90
	plan.append([at + 5, _quit])
	return plan


## [처음, 끝(빼고), 간격]들을 틱의 목록으로 편다.
func _ticks(parts: Array) -> Array:
	var out := []
	for part: Array in parts:
		out.append_array(range(part[0], part[1], part[2]))
	return out


## 30틱 동안 당기고 놓는다.
func _burst() -> void:
	_press("fire")
	get_tree().create_timer(0.5).timeout.connect(_release.bind("fire"))


## 볕 드는 벽을 비스듬히 본다: 먼지가 표면에서 솟는 옆모습이 보인다. 총과 화면 표시는 없다.
func _look_along_wall() -> void:
	_face_sunny_wall()
	var out := _player.global_basis.z
	var spot: Vector3 = _player.call("eye_position") - out * 1.45
	_watch(spot + out * 0.75 + _player.global_basis.x * 1.15 + Vector3.UP * 0.15, spot + out * 0.12)


func _hit_wall(kind: String) -> void:
	var out := _player.global_basis.z
	Effects.impact(_player, (_player.call("eye_position") as Vector3) - out * 1.45, out, kind)


## 가장 넓게 트인 쪽의 away(m) 앞을 본다. 가운데 한 줄만 재면 건물 모서리에 반쯤 가린다.
func _look_across(away: float) -> void:
	_face(true)
	var eye: Vector3 = _player.call("eye_position")
	var best := -1.0
	var turn := 0.0
	for step in 48:
		var yaw := step * TAU / 48.0
		var room := away * 2.0
		for lean: float in [-0.30, -0.15, 0.0, 0.15, 0.30]:
			var way := (-_player.global_basis.z).rotated(Vector3.UP, yaw + lean)
			var wall: Dictionary = _player.get("weapon").call("world_ray", eye, way, 1)
			if not wall.is_empty():
				room = minf(room, eye.distance_to(wall["position"]))
		if room > best:
			best = room
			turn = yaw
	_player.call("add_view_rotation", turn, 0.0)
	_target = _ahead(minf(away, best - 1.5))
	_watch(eye + Vector3.UP * 0.2, _target + Vector3.UP * minf(away * 0.13, 2.6))


func _blast_there(large: bool) -> void:
	if large:
		Effects.bomb(_player, _target + Vector3.UP * 0.1)
	else:
		Effects.explosion(_player, _target + Vector3.UP * 0.1)


## 공습의 제트기를 가까이서.
func _look_at_jet() -> void:
	var jet := JetMesh.build()
	_game.add_child(jet)
	jet.global_position = _player.global_position + Vector3.UP * 30.0
	_watch(jet.global_position + Vector3(9.0, -7.0, -9.0), jet.global_position)


func _ticks_only() -> void:
	pass


func _flash_there() -> void:
	Effects.flash_burst(_player, _target + Vector3.UP * 0.3)


func _smoke_there() -> void:
	(_game.get("_grenades") as Object).call("add_smoke", _target + Vector3.UP * 0.1)


func _pass_by() -> void:
	var side := _player.global_basis.x
	var middle := _target + Vector3.UP * 1.5
	Effects.tracer(_player, middle - side * 14.0, middle + side * 14.0)


func _watch(from: Vector3, to: Vector3) -> void:
	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 60.0
		_game.add_child(_camera)
	_camera.look_at_from_position(from, to)
	_camera.current = true
	_show_hud(false)


func _own_eyes() -> void:
	if _camera != null:
		_camera.current = false
		_camera.queue_free()
		_camera = null
	_show_hud(true)


func _show_hud(shown: bool) -> void:
	(_player.get("view_model") as Node3D).get_parent().set("visible", shown)
	for layer in _game.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = shown


## 연막은 SmokeField의 시간표(피어나기 0.9초, 9초부터 걷힘)에 맞춰 찍는다.
func _gear_plan(at: int) -> Array:
	return [
		[at, _smoke.bind(11.0)], [at + 20, "smoke_020"], [at + 60, "smoke_060"],
		[at + 300, "smoke_300"], [at + 570, "smoke_570"],
		[at + 640, _smoke.bind(5.2)], [at + 760, "smoke_edge"],
		[at + 1300, _smoke.bind(0.5)], [at + 1420, "smoke_inside"],
		[at + 2000, _aim_at_me], [at + 2050, "glint"],
		[at + 2060, _arm.bind(3, true)], [at + 2130, "scope"], [at + 2134, _release.bind("aim")],
		[at + 2150, _stick], [at + 2162, "sticky"], [at + 2170, _quit],
	]


func _smoke(away: float) -> void:
	(_game.get("_grenades") as Object).call("add_smoke", _ahead(away) + Vector3.UP * 0.1)


## 앞의 벽에 붙은 점착 폭탄(1.5 m 앞).
func _stick() -> void:
	_face_sunny_wall()
	var eye: Vector3 = _player.call("eye_position")
	(_game.get("_grenades") as Object).callv(
		"throw", [1, eye - _player.global_basis.z * 0.4, -_player.global_basis.z, "sticky", 0.0, 0])


## 20 m 앞에서 저격총으로 나를 겨누는 적(진짜 봇은 _clear가 치워 두므로 모습만 세운다).
func _aim_at_me() -> void:
	_face(true)
	_turn_to_open(21.0)
	var foe := RemoteAvatar.new()
	_game.add_child(foe)
	foe.set_weapon(3)
	foe.global_position = _ahead(20.0)
	foe.rotation.y = _player.rotation.y + PI
	foe.aiming = true


## away(m)만큼 앞이 트인 쪽으로 돌아선다. 맵의 상자가 옮겨져도 앞의 적이 벽 뒤에 서지 않게 한다.
func _turn_to_open(away: float) -> void:
	var eye: Vector3 = _player.call("eye_position")
	var space := _player.get_world_3d().direct_space_state
	for turn in 36:
		var way := (-_player.global_basis.z).rotated(Vector3.UP, turn * TAU / 36.0)
		var query := PhysicsRayQueryParameters3D.create(eye, eye + way * away, 1)
		if space.intersect_ray(query).is_empty():
			_player.call("add_view_rotation", turn * TAU / 36.0, 0.0)
			return


func _clear() -> void:
	_spots.clear()
	for id: int in (_game.call("peers") as Dictionary):
		if id >= FIRST_BOT:
			(_game.call("peers")[id].player as Node3D).global_position = Vector3(0.0, -40.0, 0.0)


func _hold_everyone() -> void:
	super()
	if _player != null and _tick > 70:
		_clear()


func _ahead(away: float) -> Vector3:
	return _player.global_position - _player.global_basis.z * away


func _blast(name: String) -> void:
	if name == "grenade":
		Effects.explosion(_player, _ahead(9.0) + Vector3.UP * 0.1)
	else:
		Effects.bomb(_player, _ahead(16.0) + Vector3.UP * 0.1)


func _flashbang() -> void:
	Effects.flash_burst(_player, _ahead(7.0) + Vector3.UP * 0.3)


func _arm(weapon: int, aimed: bool) -> void:
	_player.call("set_primary", weapon)
	if aimed:
		_press("aim")


## 벽을 보고 서서 표면마다의 탄흔을 두 줄로 박는다(벽은 콘크리트지만 색은 저마다의 것).
func _marks() -> void:
	_face_sunny_wall()
	var side := _player.global_basis.x
	var out := _player.global_basis.z
	var middle: Vector3 = _player.call("eye_position") - out * 1.45
	for index in KINDS.size():
		for row in 2:
			Effects.impact(_player, middle + side * (index - 3) * 0.24
				+ Vector3.UP * (0.32 - row * 0.3), out, KINDS[index])


## 해가 드는 가까운 벽을 1.5 m 앞에서 마주 본다(그늘에서는 탄흔의 밝기를 가늠할 수 없다).
func _face_sunny_wall() -> void:
	var sun := get_tree().root.find_children("*", "DirectionalLight3D", true, false)[0] as Node3D
	var to_sun := sun.global_basis.z
	var weapon: Node = _player.get("weapon")
	var eye: Vector3 = _player.call("eye_position")
	for step in 72:
		var toward := Vector3.FORWARD.rotated(Vector3.UP, TAU * step / 72.0)
		var wall: Dictionary = weapon.call("world_ray", eye, toward, 1)
		if wall.is_empty() or (wall["normal"] as Vector3).dot(to_sun) < 0.25:
			continue
		var out: Vector3 = wall["normal"]
		var at: Vector3 = wall["position"] + out * 0.1
		if not (weapon.call("world_ray", at, to_sun, 1) as Dictionary).is_empty():
			continue
		_player.global_position = Vector3(at.x, _player.global_position.y, at.z) + out * 1.35
		_player.rotation.y = atan2(out.x, out.z)
		return
	_face_wall()
	_player.global_position += _player.global_basis.z * 0.9


## 맵의 거점 하나를 9 m 밖, 6 m 위에서 내려다본다. 고리가 그 자리의 바닥(턱, 수로)을 따라가는지 본다.
func _look_at_zone(index: int) -> void:
	if _zone != null:
		_zone.queue_free()
	var spot: Array = (_game.get("_map") as Node).call("capture_zones")[index]
	_zone = ZoneMarker.new()
	_zone.position = spot[1]
	_game.add_child(_zone)
	_zone.call("set_state", (_game.get("_view") as Object).call("relative_color", 0) as Color, 0.6)
	var camera := Camera3D.new()
	_game.add_child(camera)
	camera.look_at_from_position(spot[1] + Vector3(6.0, 6.0, 6.5), spot[1])
	camera.current = true


func _show_zone(team: int, progress: float) -> void:
	if _zone == null:
		_face(true)
		_zone = ZoneMarker.new()
		_game.add_child(_zone)
		_zone.global_position = _ahead(5.0)
	var view: Object = _game.get("_view")
	var color := Color(0.85, 0.87, 0.9) if team < 0 else (view.call("relative_color", team) as Color)
	_zone.call("set_state", color, progress)
