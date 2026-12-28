extends RefCounted
## 한 틱의 플레이어 입력. 클라이언트가 만들어 서버로 보내고, 양쪽이 같은 입력으로 시뮬레이션한다.

const JUMP := 1
const SPRINT := 2
const CROUCH := 4
const FIRE := 8
const AIM := 16
const RELOAD := 32
const GRENADE := 64
const MELEE := 128
## 전술 장비(섬광탄).
const TACTICAL := 256
## 킬스트릭 1, 2, 3번 사용(UAV, 카운터 UAV, 정밀 공습).
const STREAK_1 := 512
const STREAK_2 := 1024
const STREAK_3 := 2048
## 킬스트릭 버튼 비트를 칸의 차례로.
const STREAKS := [STREAK_1, STREAK_2, STREAK_3]
## 결과 화면에서 다음 판을 바로 시작하자는 뜻(온라인).
const READY := 4096
const ALL_BUTTONS := 8191
const PITCH_LIMIT := 1.55
## 무기 칸: 0 주무기, 1 권총.
const MAX_WEAPON_SLOT := 1

var seq := 0
## x: 좌우, y: 전후(전진이 -1).
var move := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0
var buttons := 0
## 이 입력을 만들 때 클라이언트가 다른 플레이어를 그리던 서버 틱. 지연 보상에 쓴다.
var view_tick := 0.0
## 들고 있으려는 무기 슬롯(0부터).
var weapon := 0
## 이 입력을 만들 때까지 받은 가장 새 스냅샷의 틱. 서버가 왕복 지연을 재는 데 쓴다.
var seen := 0


func has(flag: int) -> bool:
	return (buttons & flag) != 0


func to_array() -> Array:
	return [seq, move, yaw, pitch, buttons, view_tick, weapon, seen]


## 네트워크로 받은 배열을 검증해 입력으로 바꾼다. 형식이 틀리면 null.
## 클라이언트는 신뢰할 수 없으므로 범위를 벗어난 값은 잘라 낸다.
static func from_array(data: Array) -> RefCounted:
	if not _well_formed(data):
		return null
	var raw_move: Vector2 = data[1]
	var cmd = new()
	cmd.seq = data[0]
	cmd.move = raw_move.limit_length(1.0)
	cmd.yaw = wrapf(float(data[2]), -PI, PI)
	cmd.pitch = clampf(float(data[3]), -PITCH_LIMIT, PITCH_LIMIT)
	cmd.buttons = int(data[4]) & ALL_BUTTONS
	cmd.view_tick = float(data[5])
	cmd.weapon = clampi(int(data[6]), 0, MAX_WEAPON_SLOT)
	cmd.seen = data[7]
	return cmd


## 칸 수, 칸마다의 형식, 무한대나 NaN이 없는지.
static func _well_formed(data: Array) -> bool:
	if data.size() != 8 or typeof(data[1]) != TYPE_VECTOR2:
		return false
	for index: int in [0, 4, 6, 7]:
		if typeof(data[index]) != TYPE_INT:
			return false
	for index: int in [2, 3, 5]:
		if not typeof(data[index]) in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(data[index])):
			return false
	return (data[1] as Vector2).is_finite()
