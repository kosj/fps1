extends RefCounted
## 재장전과 노리쇠 동작의 순서(순수 계산, 노드 없음). 시각을 주면 총과 부품과 두 손이 어디쯤인지 채운다.
## gun_parts.gd와 gun_pose.gd가 이 값을 실제 위치로 바꾼다(1인칭 총의 자세는 reload_poses.gd). 총마다 방식이
## 다르다(weapon_data.gd의 reload_style). 마지막 탄을 쏘면 노리쇠가 뒤로 걸리는 총은 빈 채로 시작하면 걸려 있다.
## - mag: 탄창을 빼 화면 밖으로 내리고 새 탄창을 끼운다. 비었으면 장전 손잡이를 당겼다 놓는다.
## - slap: 같지만, 비었으면 왼손이 멈치를 쳐서 걸린 노리쇠를 놓는다.
## - pistol: 빈 탄창이 떨어지고 새 탄창을 올려 끼운다. 비었으면 뒤로 걸린 슬라이드가 앞으로 간다.
## - bolt: 노리쇠를 열고 탄창을 갈고 닫는다(오른손).
## - revolver: 실린더를 젖혀 탄피 여섯 개를 빼고, 장전기로 여섯 발을 한꺼번에 넣고 닫는다(cylinder_rig.gd).
## - belt: 덮개를 열고 탄통을 갈고 탄띠를 얹고 덮개를 닫는다.
## - shells: 한 발씩 관형 탄창에 밀어 넣는다(sample_shells).

const MotionCurve := preload("res://game/weapons/motion_curve.gd")

## 시각은 "탄이 남은 재장전"의 길이를 1로 본 값이다. 탄창이 비었으면 RACK에서 길이가 늘어난 만큼
## 멈춰 서서 노리쇠를 당기고, 그 뒤는 같은 길이로 돌아온다.
## seated는 새 탄창이 다 꽂힌(경기관총은 탄띠를 얹고 덮개를 닫은) 시각이고, 이때 탄이 찬다(weapon_state.gd).
## 표의 각 줄은 [시각, 값, 시각, 값, ...]이고 사이는 부드럽게 잇는다(motion_curve.gd).
const TRACKS := {
	"mag": {
		"rack": 0.74, "seated": 0.66,
		"gun": [0.0, 0.0, 0.14, 1.0, 0.76, 1.0, 1.0, 0.0],
		"hand": [0.03, 0.0, 0.15, 1.0, 0.71, 1.0, 0.92, 0.0],
		"drop": [0.2, 0.0, 0.34, 1.0, 0.42, 1.0, 0.6, 0.06, 0.66, 0.0],
		"bump": [0.62, 0.0, 0.66, 1.0, 0.76, 0.0],
	},
	"slap": {
		"rack": 0.74, "seated": 0.66,
		"gun": [0.0, 0.0, 0.14, 1.0, 0.76, 1.0, 1.0, 0.0],
		"hand": [0.03, 0.0, 0.15, 1.0, 0.71, 1.0, 0.92, 0.0],
		"drop": [0.2, 0.0, 0.34, 1.0, 0.42, 1.0, 0.6, 0.06, 0.66, 0.0],
		"bump": [0.62, 0.0, 0.66, 1.0, 0.76, 0.0],
	},
	"pistol": {
		"rack": 0.78, "seated": 0.68,
		"gun": [0.0, 0.0, 0.14, 1.0, 0.78, 1.0, 1.0, 0.0],
		"hand": [0.0, 0.0, 0.2, 1.0, 0.72, 1.0, 0.94, 0.0],
		"drop": [0.1, 0.0, 0.28, 1.0, 0.4, 1.0, 0.62, 0.08, 0.68, 0.0],
		"bump": [0.62, 0.0, 0.68, 1.0, 0.8, 0.0],
	},
	"revolver": {
		"rack": 1.0, "seated": 0.6,
		"gun": [0.0, 0.0, 0.11, 1.0, 0.84, 1.0, 1.0, 0.0],
		"hand": [0.02, 0.0, 0.13, 1.0, 0.82, 1.0, 0.98, 0.0],
		"cover": [0.07, 0.0, 0.16, 1.0, 0.86, 1.0, 0.95, 0.0],
		"eject": [0.18, 0.0, 0.34, 1.0],
		"drop": [0.26, 0.0, 0.38, 1.0, 0.42, 1.0, 0.55, 0.08, 0.6, 0.0],
		"release": [0.64, 0.0, 0.84, 1.0],
		"bump": [0.55, 0.0, 0.6, 0.7, 0.68, 0.0, 0.92, 0.0, 0.95, 1.0, 1.0, 0.0],
	},
	"bolt": {
		"rack": 0.76, "seated": 0.66,
		"gun": [0.0, 0.0, 0.14, 1.0, 0.8, 1.0, 1.0, 0.0],
		"hand": [0.04, 0.0, 0.2, 1.0, 0.7, 1.0, 0.94, 0.0],
		"drop": [0.24, 0.0, 0.36, 1.0, 0.44, 1.0, 0.6, 0.06, 0.66, 0.0],
		"bump": [0.6, 0.0, 0.66, 1.0, 0.76, 0.0],
	},
	"belt": {
		"rack": 0.88, "seated": 0.8,
		"gun": [0.0, 0.0, 0.1, 1.0, 0.88, 1.0, 1.0, 0.0],
		"hand": [0.2, 0.0, 0.27, 1.0, 0.58, 1.0, 0.68, 0.0],
		"lid": [0.02, 0.0, 0.1, 1.0, 0.19, 1.0, 0.27, 0.0, 0.6, 0.0, 0.68, 1.0, 0.86, 1.0, 0.98, 0.0],
		"cover": [0.1, 0.0, 0.19, 1.0, 0.74, 1.0, 0.8, 0.0],
		"drop": [0.29, 0.0, 0.39, 1.0, 0.45, 1.0, 0.56, 0.05, 0.6, 0.0],
		"bump": [0.79, 0.0, 0.81, 1.0, 0.88, 0.0],
	},
}
## 이보다 많이 내려간 탄창은 화면 밖이다. 이때 빈 탄창과 새 탄창이 바뀐다.
const OFF_SCREEN := 0.97
## 쏜 뒤 손으로 넘기는 동작이 걸리는 시간(초): 펌프, 노리쇠.
const PUMP_TIME := 0.3
const BOLT_TIME := 0.5

## 지금 때(탄이 남은 재장전의 길이가 1)와, 멈춰 서서 노리쇠를 다루는 동작의 진행(0~1, 하지 않으면 -1).
var now := 0.0
var racking := -1.0
## 총을 재장전 자세로 든 정도(0~1)와 탄창이 꽂히거나 덮개가 닫힐 때의 울림(0~1).
var gun := 0.0
var bump := 0.0
## 탄창이 빠진 정도(0 꽂힘, 1 화면 밖)와 보이는지.
var drop := 0.0
var mag_shown := true
## 왼손이 탄창, 덮개(경기관총), 장전 손잡이로 옮겨 간 정도(0~1).
var hand := 0.0
var lid := 0.0
var hand_action := 0.0
## 오른손이 노리쇠로 옮겨 간 정도(볼트액션, 경기관총).
var hand_bolt := 0.0
## 노리쇠(슬라이드, 펌프)가 뒤로 밀린 정도, 노리쇠와 따로 노는 장전 손잡이가 당겨진 정도, 덮개가 열린 정도.
var pull := 0.0
var handle := 0.0
## 볼트액션의 노리쇠 손잡이를 들어 올린 정도(0~1): 들어야 뒤로 빠지고, 밀어 넣은 뒤 눕힌다.
var lift := 0.0
var cover := 0.0
## 리볼버: 빈 탄피가 빠져 떨어진 정도, 새 탄을 문 장전기가 보이는지(0 또는 1), 놓은 장전기가 떨어진 정도.
var eject := 0.0
var loader := 0.0
var release := 0.0
## 산탄 한 발을 든 왼손: 0 주머니(화면 아래), 1 장전구 앞. push는 밀어 넣는 정도.
var feed := 0.0
var push := 0.0
var shell_shown := false


## elapsed초 지난 재장전. full은 탄이 남았을 때의 길이, total은 이번 재장전의 길이(초).
func sample(style: String, elapsed: float, full: float, total: float, empty: bool) -> void:
	clear()
	var track: Dictionary = TRACKS.get(style, TRACKS["mag"])
	full = maxf(full, 0.01)
	var rack := float(track["rack"])
	var extra := maxf(total / full - 1.0, 0.0)
	now = elapsed / full
	if now > rack and extra > 0.0:
		racking = clampf((now - rack) / extra, 0.0, 1.0)
		now = maxf(rack, now - extra)
	gun = MotionCurve.number(track["gun"], now)
	bump = MotionCurve.number(track["bump"], now) if racking < 0.0 or racking >= 1.0 else 0.0
	hand = MotionCurve.number(track["hand"], now)
	drop = MotionCurve.number(track["drop"], now)
	mag_shown = drop < OFF_SCREEN
	if track.has("cover"):
		cover = MotionCurve.number(track["cover"], now)
	if track.has("lid"):
		lid = MotionCurve.number(track["lid"], now)
	if track.has("eject"):
		_reload_cylinder(track)
	if empty:
		_rack(style)


## 리볼버의 탄: 빈 탄피가 떨어지고 나면(1) 손이 화면 밖에서 장전기를 물고 돌아온다.
func _reload_cylinder(track: Dictionary) -> void:
	eject = MotionCurve.number(track["eject"], now)
	loader = float(eject >= 1.0)
	release = MotionCurve.number(track["release"], now)
	mag_shown = eject < 1.0 or drop < OFF_SCREEN and now > 0.4
	if loader > 0.0:
		eject = 0.0


## 한 발씩 넣는 총. lead는 첫 발을 넣기 전과 마지막 발 뒤의 시간, step은 한 발의 시간(초).
## empty면 다 넣은 뒤 펌프를 당겨 첫 발을 약실로 올린다.
func sample_shells(
	elapsed: float, total: float, lead: float, step: float, empty := false
) -> void:
	clear()
	lead = maxf(lead, 0.01)
	gun = smoothstep(0.0, lead, elapsed) * (1.0 - smoothstep(total - lead, total, elapsed))
	hand = gun
	var feeding := elapsed - lead
	if elapsed > total - lead and empty:
		var last := (elapsed - total + lead) / lead
		hand = 1.0 - smoothstep(0.0, 0.3, last)
		pull = smoothstep(0.32, 0.56, last) * (1.0 - smoothstep(0.62, 0.86, last))
		bump = pull * 0.7
	if feeding < 0.0 or elapsed > total - lead:
		return
	# 탄은 step이 끝나는 순간 들어간다(weapon_state.gd). 그때 손이 끝까지 밀어 넣은 자리에 있다.
	var at := fmod(feeding, step) / step
	feed = smoothstep(0.12, 0.6, at) if at >= 0.12 else 1.0 - at / 0.12
	push = smoothstep(0.68, 0.98, at)
	shell_shown = at > 0.12
	bump = smoothstep(0.8, 1.0, at) if at > 0.12 else 1.0 - at / 0.12


## 쏜 뒤 손으로 넘기는 동작. elapsed는 쏜 뒤 CYCLE_DELAY가 지난 때부터(초).
func sample_cycle(elapsed: float, bolt: bool) -> void:
	var at := elapsed / (BOLT_TIME if bolt else PUMP_TIME)
	if at < 0.0 or at >= 1.0:
		return
	if bolt:
		hand_bolt = smoothstep(0.0, 0.2, at) * (1.0 - smoothstep(0.8, 1.0, at))
		lift = smoothstep(0.16, 0.28, at) * (1.0 - smoothstep(0.7, 0.8, at))
		pull = smoothstep(0.27, 0.45, at) * (1.0 - smoothstep(0.52, 0.72, at))
	else:
		pull = smoothstep(0.0, 0.36, at) * (1.0 - smoothstep(0.48, 0.86, at))
	bump = maxf(bump, pull * 0.6)


## 손으로 넘기기 시작한 뒤 노리쇠(펌프)가 다 열리는 때(초). 탄피가 이때 나온다.
static func open_after(bolt: bool) -> float:
	return BOLT_TIME * 0.42 if bolt else PUMP_TIME * 0.3


func clear() -> void:
	racking = -1.0
	gun = 0.0
	bump = 0.0
	drop = 0.0
	mag_shown = true
	hand = 0.0
	lid = 0.0
	hand_action = 0.0
	hand_bolt = 0.0
	pull = 0.0
	handle = 0.0
	lift = 0.0
	cover = 0.0
	eject = 0.0
	loader = 0.0
	release = 0.0
	feed = 0.0
	push = 0.0
	shell_shown = false


## 빈 총의 노리쇠. racking은 멈춰 서서 당기는 동작의 진행(-1은 아직).
func _rack(style: String) -> void:
	match style:
		"revolver":
			# 당길 노리쇠가 없다. 다 쏘아도 똑같이 넣는다.
			return
		"belt":
			# 경기관총은 장전 손잡이가 오른쪽이라 오른손이 당긴다.
			hand_bolt = smoothstep(0.0, 0.3, racking) * (1.0 - smoothstep(0.8, 1.0, racking))
			pull = smoothstep(0.32, 0.56, racking) * (1.0 - smoothstep(0.64, 0.7, racking))
		"pistol":
			# 마지막 탄에서 뒤로 걸린 슬라이드를 멈치로 놓는다.
			pull = 1.0 if racking < 0.0 else 1.0 - smoothstep(0.48, 0.56, racking)
		"bolt":
			hand_bolt = MotionCurve.number([0.0, 0.0, 0.08, 1.0, 0.18, 1.0, 0.26, 0.0], now)
			lift = smoothstep(0.05, 0.09, now)
			pull = smoothstep(0.08, 0.16, now)
			if racking >= 0.0:
				hand_bolt = smoothstep(0.0, 0.3, racking) * (1.0 - smoothstep(0.8, 1.0, racking))
				pull = 1.0 - smoothstep(0.35, 0.62, racking)
				lift = 1.0 - smoothstep(0.62, 0.74, racking)
		"slap":
			# 왼손바닥이 리시버 왼쪽의 멈치를 친다. 걸려 있던 노리쇠가 스프링에 밀려 닫힌다.
			pull = 1.0 if racking < 0.0 else 1.0 - smoothstep(0.49, 0.57, racking)
			_reach_action(style)
		_:
			# 걸려 있던 노리쇠를 손잡이를 당겼다 놓아 닫는다.
			pull = 1.0 if racking < 0.0 else 1.0 - smoothstep(0.66, 0.73, racking)
			handle = smoothstep(0.36, 0.58, racking) * (1.0 - smoothstep(0.66, 0.73, racking))
			_reach_action(style)
	if racking > 0.0 and racking < 1.0:
		bump = maxf(bump, smoothstep(0.55, 0.66, racking) * (1.0 - smoothstep(0.66, 0.95, racking)))


## 왼손이 장전 손잡이(멈치)로 갔다가, 놓은 뒤 덮개로 돌아간다.
func _reach_action(style: String) -> void:
	if racking < 0.0:
		return
	hand_action = smoothstep(0.0, 0.34, racking)
	if racking >= 1.0:
		hand_action = 1.0 - smoothstep(0.0, 0.2, now - _rack_time(style))


## 처음 꺼낸 총의 노리쇠를 한 번 당겨 장전을 확인한다. at은 그 동작의 진행(0~1).
func sample_check(style: String, at: float) -> void:
	var back := smoothstep(0.3, 0.46, at) * (1.0 - smoothstep(0.52, 0.58, at))
	var reach := smoothstep(0.04, 0.28, at) * (1.0 - smoothstep(0.62, 0.9, at))
	match style:
		"revolver", "":
			return
		"shells":
			back = smoothstep(0.24, 0.44, at) * (1.0 - smoothstep(0.5, 0.7, at))
		"belt", "bolt":
			hand_bolt = reach
		_:
			hand_action = reach
	pull = maxf(pull, back)
	handle = maxf(handle, back)


## 새 탄창이 꽂히는 시각(탄이 남은 재장전의 길이가 1).
static func seated(style: String) -> float:
	return float(TRACKS.get(style, TRACKS["mag"])["seated"])


static func _rack_time(style: String) -> float:
	return float(TRACKS.get(style, TRACKS["mag"])["rack"])
