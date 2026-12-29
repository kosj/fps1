extends RefCounted
## 설정 화면의 탭마다 어떤 설정이 있는지와, 탭 하나 또는 전부를 처음 값으로 되돌리기.
## 이름은 options.gd의 이름이거나 저장 키다. "touch_layout"은 옮긴 단추 자리, "keys"는 키 배치다.
## 이름표, 로드아웃, 전적은 어느 탭에도 없어 되돌리지 않는다.

const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const TABS := {
	"controls": [Settings.SENSITIVITY, Settings.ADS_SENSITIVITY, "scope_speed", "invert_y", "aim",
		"crouch", "sprint", "pad_speed", "pad_deadzone", "pad_assist", "vibration"],
	"keys": ["keys"],
	"touch": [Settings.TOUCH_MODE, "touch_speed", "touch_assist", "touch_aim", "touch_crouch",
		"touch_autofire", "touch_left", "touch_size", Settings.TOUCH_OPACITY, "vibration",
		"touch_layout"],
	"video": [Settings.FOV, Settings.LOW_GRAPHICS, Settings.RENDER_SCALE, "adaptive",
		Settings.UI_SCALE, "auto_full", "fps_cap", "vsync", Settings.SHOW_FPS],
	"audio": ["audio/master", "audio/effects", "audio/voice", "audio/music", Mixer.SMALL_KEY],
	"hud": ["crosshair_shape", "crosshair_color", "crosshair_size", "crosshair_width",
		"crosshair_dot", "damage_numbers", "palette", "calm_flashes", "camera_shake", "hints"],
}


## 이 탭의 설정 이름들. 빈 글자면 전부.
static func names_in(tab: String) -> Array:
	if not tab.is_empty():
		return TABS[tab]
	var all: Array = []
	for key: String in TABS:
		all.append_array(TABS[key])
	return all


## 처음 값으로 되돌리고, 화면과 플레이어에 알려야 할 이름들을 돌려준다. 터치 조작은 켜짐이 실제로
## 달라졌을 때만 알린다(알리면 경기 중의 조작이 바뀐다).
static func reset(tab := "") -> Array:
	var touch := Settings.touch_enabled()
	var names := names_in(tab)
	for key: String in names:
		match key:
			"touch_layout":
				TouchLayout.reset()
			"keys":
				KeyBindings.reset()
			_:
				Settings.forget(Options.ALL[key][0] if Options.ALL.has(key) else key)
	if tab.is_empty() or tab == "audio":
		Mixer.apply()
	return names.filter(func(key: String) -> bool:
		return key != Settings.TOUCH_MODE or Settings.touch_enabled() != touch)
