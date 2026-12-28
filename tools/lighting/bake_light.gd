extends Node3D
## 맵의 간접광을 굽는다: 경기장을 0.5 m 칸으로 나누고, 칸마다 광선을 사방으로 쏘아
## R 하늘이 보이는 정도, G 아래(바닥)에서 튀는 햇빛, B 옆과 위에서 튀는 햇빛, A 가까운 구석인 정도를 잰다.
## 결과는 maps/<맵>/<맵>_light.png. game/world/world_light.gd가 3D 텍스처로 읽는다.
## 구조물 배치나 해의 방향을 바꾸면 다시 구워야 한다(낡은 것은 쓰이지 않고, 맵이 조금 밋밋해진다.
## tests/smoke/map_check.gd가 낡은 것을 잡는다).
##
## 실행(맵마다 1~3분, 화면 필요 없음):
##   godot --headless res://tools/lighting/bake_light.tscn -- --map=depot
## 그다음 godot --headless --import. 처음 굽는 맵이면 .import 파일을 depot_light.png.import처럼
## compress/mode=0, mipmaps/generate=false, process/fix_alpha_border=false로 고치고 한 번 더 가져온다.

const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const RAYS := 96
const REACH := 60.0
## 구석으로 치는 거리(m).
const NEAR := 1.1
## 튀는 햇빛의 평균 반사율은 셰이더의 bounce_light에서 곱한다. 여기서는 빛을 받는 몫만 잰다.
const GAIN := 1.6

var _map: Node3D
var _space: PhysicsDirectSpaceState3D
var _ray := PhysicsRayQueryParameters3D.new()
var _point := PhysicsPointQueryParameters3D.new()
var _directions := PackedVector3Array()
var _sun_back := Vector3.UP
var _cells := Vector3i.ZERO
var _origin := Vector3.ZERO
var _values := PackedFloat32Array()
var _valid := PackedByteArray()
var _layer := 0
var _tick := 0


func _ready() -> void:
	var path := Catalog.path(str(LaunchArgs.parse().get("map", "depot")))
	_map = (load(path) as PackedScene).instantiate() as Node3D
	add_child(_map)
	for index in RAYS:
		# 피보나치 구: 방향이 고르게 퍼진다.
		var y := 1.0 - 2.0 * (index + 0.5) / RAYS
		var turn := index * PI * (3.0 - sqrt(5.0))
		var ring := sqrt(1.0 - y * y)
		_directions.append(Vector3(cos(turn) * ring, y, sin(turn) * ring))


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _tick < 4:
		return
	if _layer == 0:
		_start()
	_bake_layer(_layer)
	_layer += 1
	if _layer == _cells.y:
		_save()
		get_tree().quit()


func _start() -> void:
	var size: Vector2 = _map.get("arena_size")
	_space = get_world_3d().direct_space_state
	_sun_back = (_map.get_node("Sun") as Node3D).global_basis.z.normalized()
	_cells = WorldLight.volume_cells(size)
	_origin = WorldLight.volume_origin(size, WorldLight.lowest_floor(_map))
	_values.resize(_cells.x * _cells.y * _cells.z * 4)
	_valid.resize(_cells.x * _cells.y * _cells.z)
	_ray.collision_mask = 1
	_point.collision_mask = 1
	print("bake %s: %s cells" % [_map.scene_file_path, _cells])


func _bake_layer(layer: int) -> void:
	for z in _cells.z:
		for x in _cells.x:
			var at := _origin + Vector3(x + 0.5, layer + 0.5, z + 0.5) * WorldLight.VOXEL
			_point.position = at
			if not _space.intersect_point(_point, 1).is_empty():
				continue
			var cell := (layer * _cells.z + z) * _cells.x + x
			_valid[cell] = 1
			var measured := _measure(at)
			for channel in 4:
				_values[cell * 4 + channel] = measured[channel]


func _measure(at: Vector3) -> Vector4:
	var sky := 0.0
	var sky_all := 0.0
	var below := 0.0
	var beside := 0.0
	var near := 0.0
	_ray.from = at
	for direction in _directions:
		_ray.to = at + direction * REACH
		var hit := _space.intersect_ray(_ray)
		if direction.y > 0.0:
			var weight := 0.35 + 0.65 * direction.y
			sky_all += weight
			if hit.is_empty():
				sky += weight
		if hit.is_empty():
			continue
		var point: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		var distance := at.distance_to(point)
		if distance < NEAR:
			near += 1.0 - distance / NEAR
		var facing := normal.dot(_sun_back)
		if facing <= 0.0:
			continue
		_ray.from = point + normal * 0.03
		_ray.to = _ray.from + _sun_back * 80.0
		if _space.intersect_ray(_ray).is_empty():
			if direction.y < 0.0:
				below += facing
			else:
				beside += facing
		_ray.from = at
	# 평평한 면에서 0.3 m 떨어진 자리의 near 값(약 0.27 * RAYS)을 넘는 만큼이 구석이다.
	var corner := 1.0 - clampf((near / RAYS - 0.27) / 0.3, 0.0, 1.0)
	return Vector4(sky / sky_all, below * GAIN / RAYS, beside * GAIN * 2.0 / RAYS, corner)


func _save() -> void:
	_spread()
	_smooth()
	var image := Image.create(_cells.x, _cells.y * _cells.z + 1, false, Image.FORMAT_RGBA8)
	for y in _cells.y * _cells.z:
		for x in _cells.x:
			var cell := (y * _cells.x + x) * 4
			image.set_pixel(x, y, Color(
				clampf(_values[cell], 0.0, 1.0), clampf(_values[cell + 1], 0.0, 1.0),
				clampf(_values[cell + 2], 0.0, 1.0), clampf(_values[cell + 3], 0.02, 1.0)
			))
	var key := WorldLight.layout_hash(_map.get("layout_boxes"), _sun_back)
	for x in _cells.x:
		image.set_pixel(x, _cells.y * _cells.z, Color8(key >> 16 & 255, key >> 8 & 255, key & 255))
	var path := WorldLight.volume_path(_map.scene_file_path)
	image.save_png(ProjectSettings.globalize_path(path))
	print("baked %s (layout %06x)" % [path, key])


## 구조물 속의 칸은 이웃한 빈 칸의 값으로 채운다. 벽 바로 앞에서 섞어 읽을 때 검게 번지지 않는다.
func _spread() -> void:
	for step in 2:
		var known := _valid.duplicate()
		for cell in _valid.size():
			if known[cell] == 1:
				continue
			var sum := Vector4.ZERO
			var count := 0
			for near: int in _neighbours(cell, 1):
				if known[near] == 1:
					sum += _read(near)
					count += 1
			if count > 0:
				_valid[cell] = 1
				_write(cell, sum / count)


## 빈 칸끼리만 이웃과 섞어 광선 수가 적어 생긴 얼룩을 편다.
func _smooth() -> void:
	var before := _values.duplicate()
	for cell in _valid.size():
		if _valid[cell] == 0:
			continue
		var sum := _read(cell) * 3.0
		var weight := 3.0
		for near: int in _neighbours(cell, 0):
			if _valid[near] == 1:
				sum += Vector4(
					before[near * 4], before[near * 4 + 1], before[near * 4 + 2], before[near * 4 + 3]
				)
				weight += 1.0
		_write(cell, sum / weight)


## 맞닿은 여섯 칸(corners가 1이면 대각선까지 스물여섯 칸).
func _neighbours(cell: int, corners: int) -> PackedInt32Array:
	var x := cell % _cells.x
	var z := (cell / _cells.x) % _cells.z
	var y := cell / (_cells.x * _cells.z)
	var found := PackedInt32Array()
	for dy in range(-1, 2):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var steps := absi(dx) + absi(dy) + absi(dz)
				if steps == 0 or (corners == 0 and steps > 1):
					continue
				var at := Vector3i(x + dx, y + dy, z + dz)
				if at.x < 0 or at.y < 0 or at.z < 0:
					continue
				if at.x >= _cells.x or at.y >= _cells.y or at.z >= _cells.z:
					continue
				found.append((at.y * _cells.z + at.z) * _cells.x + at.x)
	return found


func _read(cell: int) -> Vector4:
	return Vector4(
		_values[cell * 4], _values[cell * 4 + 1], _values[cell * 4 + 2], _values[cell * 4 + 3]
	)


func _write(cell: int, value: Vector4) -> void:
	for channel in 4:
		_values[cell * 4 + channel] = value[channel]
