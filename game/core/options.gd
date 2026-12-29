extends RefCounted
## 조작, 터치, 화면 표시, 접근성 설정의 목록. 설정마다 저장 이름, 기본값, 고를 수 있는 값을 한곳에 두고
## 설정 화면(game/ui/menu/settings_section.gd)과 게임이 같은 목록을 읽는다.
## 오래된 설정(감도, 시야각, UI 크기 등)은 game/core/settings.gd에 있다.

const Settings := preload("res://game/core/settings.gd")

## 이름 -> [저장 키, 기본값, 고를 수 있는 값]. 값 칸은 목록(하나를 고른다)이나 Vector3(최소, 최대, 간격).
const ALL := {
	## 정조준, 앉기, 달리기를 누르는 동안(hold) / 누를 때마다(toggle). auto는 앞으로 갈 때 늘 달린다.
	"aim": ["input/aim_mode", "hold", ["hold", "toggle"]],
	"crouch": ["input/crouch_mode", "hold", ["hold", "toggle"]],
	"sprint": ["input/sprint_mode", "hold", ["hold", "toggle", "auto"]],
	"invert_y": ["input/invert_y", false, [false, true]],
	## 조준경을 보는 총(LR-12)에서 정조준 감도에 더 곱하는 배율.
	"scope_speed": ["input/scope_sensitivity", 1.0, Vector3(0.3, 2.0, 0.05)],
	"pad_speed": ["pad/speed", 1.0, Vector3(0.3, 2.5, 0.05)],
	"pad_deadzone": ["pad/deadzone", 0.12, Vector3(0.04, 0.4, 0.01)],
	"pad_assist": ["pad/aim_assist", true, [false, true]],
	"vibration": ["input/vibration", true, [false, true]],
	"touch_aim": ["touch/aim_mode", "toggle", ["toggle", "hold"]],
	## 앉기 단추: 누를 때마다 앉고 일어선다(toggle) / 누르는 동안만(hold).
	"touch_crouch": ["touch/crouch_mode", "toggle", ["toggle", "hold"]],
	## 조준선이 보이는 적의 몸 위에 있으면 알아서 쏜다.
	"touch_autofire": ["touch/auto_fire", false, [false, true]],
	## 조준 보조의 세기(aim_assist.gd)와 보기 감도. 감도는 따로 정하기 전에는 마우스 감도를 따른다(FOLLOWS).
	"touch_assist": ["touch/aim_assist", "normal", ["off", "low", "normal"]],
	"touch_speed": ["touch/look_speed", 1.0, Vector3(0.2, 4.0, 0.05)],
	"touch_left": ["touch/left_handed", false, [false, true]],
	"touch_size": ["touch/button_size", 1.0, Vector3(0.8, 1.3, 0.05)],
	"crosshair_shape": ["crosshair/shape", "cross", ["cross", "tee", "circle", "dot"]],
	"crosshair_size": ["crosshair/size", 1.0, Vector3(0.5, 2.0, 0.1)],
	"crosshair_width": ["crosshair/width", 2.0, Vector3(1.0, 4.0, 0.5)],
	"crosshair_color": ["crosshair/color", "white",
		["white", "green", "cyan", "yellow", "magenta", "orange"]],
	"crosshair_dot": ["crosshair/dot", true, [false, true]],
	"damage_numbers": ["hud/damage_numbers", false, [false, true]],
	"palette": ["access/palette", "standard", ["standard", "blue_orange", "blue_yellow"]],
	"calm_flashes": ["access/reduce_flashes", false, [false, true]],
	"camera_shake": ["video/camera_shake", true, [false, true]],
	## 기기가 벅차면 3D 해상도를 저절로 낮춘다(game/core/frame_governor.gd).
	"adaptive": ["video/adaptive", true, [false, true]],
	## 1초에 그리는 가장 많은 장면 수(0이면 끝이 없다)와 화면 주사율에 맞추기.
	"fps_cap": ["video/fps_cap", 0, [0, 30, 60, 120]],
	"vsync": ["video/vsync", true, [false, true]],
	"hints": ["hud/hints", true, [false, true]],
	## 휴대폰 브라우저에서 경기를 시작할 때 전체 화면으로 바꾸고 가로로 고정한다.
	"auto_full": ["video/auto_full", true, [false, true]],
}

## 저장한 적이 없으면 다른 설정의 저장 키를 따르는 것.
const FOLLOWS := {"touch_speed": Settings.SENSITIVITY}


## 지금 값. 저장된 값이 목록에 없거나 범위를 벗어나면 고쳐서 돌려준다.
static func value(option: String) -> Variant:
	var row: Array = ALL[option]
	var start: Variant = row[1]
	if FOLLOWS.has(option):
		start = Settings.read(FOLLOWS[option], start)
	return clean(option, Settings.read(row[0], start))


static func on(option: String) -> bool:
	return bool(value(option))


static func store(option: String, wanted: Variant) -> void:
	Settings.write(ALL[option][0], clean(option, wanted))


## 허용된 값으로 고친다.
static func clean(option: String, wanted: Variant) -> Variant:
	var row: Array = ALL[option]
	if row[2] is Vector3:
		var limits: Vector3 = row[2]
		if not (wanted is float or wanted is int) or not is_finite(float(wanted)):
			return row[1]
		return clampf(float(wanted), limits.x, limits.y)
	for choice: Variant in row[2]:
		if typeof(choice) == typeof(wanted) and choice == wanted:
			return choice
	return row[1]


## 모두 처음 값으로 되돌린다(names가 비어 있으면 전부).
static func reset(names: Array = []) -> void:
	for option: String in ALL:
		if names.is_empty() or names.has(option):
			Settings.forget(ALL[option][0])


## 프레임 상한과 수직 동기화를 엔진에 옮긴다. 브라우저의 수직 동기화는 브라우저가 정한다.
static func apply_frame_rate() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = int(value("fps_cap"))
	if not OS.has_feature("web"):
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if on("vsync") else DisplayServer.VSYNC_DISABLED)


## 카메라 흔들림 배율(0이면 흔들지 않는다).
static func shake_scale() -> float:
	return 1.0 if on("camera_shake") else 0.0


## 섬광탄이 화면을 덮는 색. 번쩍임 줄이기를 켜면 흰색 대신 어두운 회색이다(못 보는 시간은 같다).
static func flash_color() -> Color:
	return Color(0.2, 0.21, 0.23) if on("calm_flashes") else Color(1.0, 1.0, 0.97)
