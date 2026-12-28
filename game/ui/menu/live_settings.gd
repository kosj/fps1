extends RefCounted
## 경기 중에 바꾼 설정을 내 플레이어와 화면에 바로 반영한다(일시 정지 화면이 쓴다).
## 키와 조준 방식, 조준선, 색처럼 매번 설정에서 읽는 것은 할 일이 없다.

const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const FovMath := preload("res://game/player/fov_math.gd")


static func apply(node: Node, player, key: String) -> void:
	match key:
		Settings.UI_SCALE:
			Settings.apply_ui_scale(node.get_tree().root)
		Settings.RENDER_SCALE, Settings.LOW_GRAPHICS:
			Settings.apply_render_scale(node.get_viewport())
		"fps_cap", "vsync":
			Options.apply_frame_rate()
	if player == null:
		return
	match key:
		Settings.SENSITIVITY:
			player.sensitivity_scale = Settings.sensitivity()
		Settings.ADS_SENSITIVITY:
			player.ads_sensitivity = Settings.ads_sensitivity()
		Settings.FOV:
			player.hip_fov = FovMath.vertical_from_horizontal(Settings.fov())
		Settings.SHOW_FPS:
			player.hud.show_fps = Settings.show_fps()
		Settings.TOUCH_MODE:
			var on := Settings.touch_enabled()
			player.set_touch(on)
			if on:
				player.set_paused(true)
