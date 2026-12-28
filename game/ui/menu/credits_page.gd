extends VBoxContainer
## 설정의 CREDITS 탭: 게임에 들어 있는 다른 사람의 저작물과 만든 도구. 내용은 CREDITS.md와 같게 유지한다.
## Font Awesome 아이콘은 CC BY 4.0이라 플레이어가 볼 수 있는 곳에 만든 이와 라이선스를 적어야 한다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const Wordmark := preload("res://game/ui/wordmark.gd")
## [쓰인 곳, 만든 이와 이름, 라이선스와 주소]
const LINES := [
	["Icons", "Font Awesome Free by Fonticons, Inc.",
		"CC BY 4.0 (creativecommons.org/licenses/by/4.0). Reduced to the icons used here. "
		+ "fontawesome.com"],
	["Map materials and skies", "Poly Haven", "CC0 1.0. polyhaven.com"],
	["Gunshot and explosion recordings", "Free Firearms SFX Library by Ben Jaszczak", "CC0 1.0"],
	["Announcer, music and other sounds", "Made with VARCO Sound and ElevenLabs",
		"sound.varco.ai, elevenlabs.io"],
	["Soldier model and animations", "Made with VARCO 3D", "3d.varco.ai"],
	["Typefaces", "Roboto Condensed and Anton", "SIL Open Font License 1.1. Google Fonts"],
	["Engine", "Godot Engine 4.7 by Juan Linietsky, Ariel Manzur and contributors",
		"MIT license. godotengine.org/license"],
]


func _init() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	for line: Array in LINES:
		var entry := UiStyle.column(1)
		entry.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(entry)
		entry.add_child(UiStyle.caption(line[0], UiStyle.ACCENT, UiStyle.SIZE_XS))
		entry.add_child(_wrapped(line[1], UiStyle.SIZE_M, Color.WHITE))
		entry.add_child(_wrapped(line[2], UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	add_child(_wrapped("%s is an independent game and is not affiliated with any other game or its "
		% Wordmark.game_title() + "publisher.", UiStyle.SIZE_XS, UiStyle.TEXT_DIM))


static func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var label := UiStyle.label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label
