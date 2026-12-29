extends RefCounted
## 리볼버의 움직이는 부품(1인칭). 쏠 때마다 공이치기가 떨어졌다 젖혀지고 실린더가 한 칸 돈다.
## 재장전하면 실린더가 왼쪽으로 젖혀지고, 탄피 여섯 개가 빠지고, 장전기로 여섯 발을 한꺼번에 넣고 닫는다.
## 순서는 reload_track.gd의 "revolver"가 정한다. 부품과 경첩 자리는 모델(tools/asset_pipeline/guns/revolver.py)이
## 정한다: crane, cylinder, rounds, loader의 원점은 실린더가 젖혀지는 경첩이고 hammer의 원점은 공이치기의 축이다.

const ReloadTrack := preload("res://game/weapons/reload_track.gd")
## 경첩에서 실린더 축까지(총 모델 좌표, 닫힌 자리).
const AXIS := Vector3(0.012, 0.019, 0.0)
## 실린더가 왼쪽으로 젖혀지는 각도와 공이치기가 젖혀지는 각도(라디안).
const SWING := 1.66
const COCK := 0.85
const CHAMBER_TURN := TAU / 6.0
## 한 발 뒤에 실린더가 도는 빠르기와 공이치기가 도로 젖혀지는 빠르기(1/초).
const TURN_SPEED := 13.0
const COCK_SPEED := 6.0
## 탄피가 약실에서 빠지는 거리(뒤로 m)와, 다 빠져 여섯 개가 따로 떨어지기 시작하는 때(track.eject). 그 뒤는
## 탄피 모음(game/fx/casing_pool.gd)이 하나씩 떨어뜨린다.
const EJECT_BACK := 0.05
const EJECT_FREE := 0.35
## 장전기를 놓은 뒤 떨어지는 거리(m).
const LOADER_FALL := 0.4

var _crane: Node3D
var _cylinder: Node3D
var _rounds: Node3D
var _loader: Node3D
var _hammer: Node3D
## 지금 돌아간 칸과 가야 할 칸.
var _turn := 0.0
var _turn_goal := 0.0
var _cocked := 0.0


## 리볼버 모델이면 부품을 엮은 것을, 아니면 null을 돌려준다.
static func of(model: Node3D) -> RefCounted:
	var crane := model.find_child("crane", true, false) as Node3D
	if crane == null:
		return null
	var made: RefCounted = new()
	made._bind(model, crane)
	return made


func _bind(model: Node3D, crane: Node3D) -> void:
	_crane = crane
	_cylinder = model.find_child("cylinder", true, false) as Node3D
	_rounds = model.find_child("rounds", true, false) as Node3D
	_loader = model.find_child("loader", true, false) as Node3D
	_hammer = model.find_child("hammer", true, false) as Node3D
	for part: Node3D in [_cylinder, _rounds, _loader]:
		part.get_parent().remove_child(part)
		part.owner = null
		_crane.add_child(part)
		part.position = Vector3.ZERO


func fire() -> void:
	_turn_goal += 1.0
	_cocked = 1.0


## 재장전에서 왼손이 있을 자리의 기준: 열린 실린더의 뒤(총 모델 좌표).
func hand_hold() -> Vector3:
	return _crane.position + AXIS.rotated(Vector3.BACK, SWING) + Vector3(-0.03, -0.055, 0.075)


## 약실에서 다 빠진 빈 탄피 묶음의 가운데(총 모델 좌표).
func dump_point() -> Vector3:
	return _crane.position + AXIS.rotated(Vector3.BACK, SWING) + Vector3(0.0, 0.0, EJECT_BACK - 0.02)


## weight는 재장전 자세를 따르는 정도, drop은 장전기를 든 손이 내려간 거리(view_model.gd의 MAG_DROP).
func update(track: ReloadTrack, weight: float, drop: Vector3, delta: float) -> void:
	_turn = lerpf(_turn, _turn_goal, 1.0 - exp(-TURN_SPEED * delta))
	_cocked = move_toward(_cocked, 0.0, COCK_SPEED * delta)
	if _hammer != null:
		# 떨어지는 것은 순식간이고, 다음 발을 위해 젖혀졌다가 제자리로 눕는다.
		_hammer.rotation.x = COCK * sin(PI * clampf(1.0 - _cocked, 0.0, 1.0)) * float(_cocked > 0.0)
	var open := track.cover * weight
	_crane.rotation.z = SWING * open
	var spin := Basis(Vector3.BACK, _turn * CHAMBER_TURN)
	_cylinder.transform = Transform3D(spin, AXIS - spin * AXIS)
	# 화면 좌표의 이동(떨어지기, 손을 따라가기)을 젖혀진 실린더 좌표로 바꾼다.
	var level := _crane.basis.inverse()
	var shift := Vector3.ZERO
	if track.eject > 0.0 and track.mag_shown:
		shift = level * Vector3(0.0, 0.0, EJECT_BACK * minf(track.eject / EJECT_FREE, 1.0)) * weight
	elif track.loader > 0.0:
		shift = level * drop
	_rounds.transform = Transform3D(spin, AXIS - spin * AXIS + shift)
	_rounds.visible = track.mag_shown and track.eject < EJECT_FREE or weight < 1.0
	_loader.visible = (
		track.loader > 0.0 and track.mag_shown and track.release < 1.0 and weight >= 1.0)
	_loader.position = shift + level * Vector3(0.0, -LOADER_FALL * track.release ** 2.0,
		0.05 * minf(track.release * 3.0, 1.0))
