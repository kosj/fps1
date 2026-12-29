extends RefCounted
## UI 디자인 토큰(색, 글꼴, 크기)과 자주 쓰는 부품. 모든 화면이 여기서 값을 가져와 같은 모양을 낸다.
##
## 방향(참고: Call of Duty Mobile/Modern Warfare 계열의 전술 UI):
## - 거의 검은 반투명 판 위에 흰 글씨, 강조는 호박색 하나만 쓴다. 아군 파랑, 적 빨강.
## - 글꼴은 좁은 굵은 고딕(Roboto Condensed), 큰 제목과 숫자는 Anton, 아이콘은 Font Awesome.
## - 선은 1px 흰색 10~20%. 판과 주 버튼은 오른쪽 아래 모서리를 비스듬히 잘라(cut_box) 장비 표찰처럼 보인다.
## - 팀 색은 설정의 색 조합(색각 이상 배려)에 따라 달라지므로 ally(), enemy(), side_color()로 얻는다.

const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const FONT_BODY := preload("res://game/ui/fonts/RobotoCondensed-Medium.ttf")
const FONT_BOLD := preload("res://game/ui/fonts/RobotoCondensed-Bold.ttf")
const FONT_DISPLAY := preload("res://game/ui/fonts/Anton-Regular.ttf")
const FONT_ICONS := preload("res://game/ui/fonts/icons.ttf")

const INK := Color(0.035, 0.04, 0.05)
const PANEL := Color(0.055, 0.065, 0.08, 0.88)
const PANEL_SOFT := Color(0.055, 0.065, 0.08, 0.66)
## 경기 화면 위의 판. 눈밭이나 하늘 위에서도 글자(적 색까지)가 4.5:1을 넘게 읽히는 진하기다.
const HUD_PANEL := Color(0.02, 0.025, 0.03, 0.85)
## 배경 사진 위에 바로 놓는 메뉴 줄의 판. 사진이 아무리 밝아도 흐린 글자가 4.5:1을 넘는다.
const NAV_PLATE := Color(0.035, 0.04, 0.05, 0.88)
const LINE := Color(1.0, 1.0, 1.0, 0.1)
const LINE_STRONG := Color(1.0, 1.0, 1.0, 0.24)
const TEXT := Color(0.93, 0.94, 0.95)
const TEXT_DIM := Color(0.64, 0.68, 0.73)
const TEXT_FAINT := Color(0.56, 0.6, 0.65)
const ACCENT := Color(0.96, 0.71, 0.24)
const ACCENT_DARK := Color(0.1, 0.075, 0.02)
const ALLY := Color(0.3, 0.64, 1.0)
const ENEMY := Color(1.0, 0.36, 0.3)
const NEUTRAL := Color(0.82, 0.84, 0.87)
const GOOD := Color(0.45, 0.86, 0.5)
## 색 조합: [아군, 적, 나, 아군 병사 옷, 적 병사 옷]. 색각 이상 시뮬레이션(Machado 2009)으로 잰 아군과 적의
## 가장 작은 색차(dE76): 파랑·빨강 80, 파랑·주황 102. 파랑·노랑은 밝기도 세 배쯤 달라 색을 전혀 못 봐도 갈린다.
## 빨강이 아닌 조합에서는 호박색이 적과 닮으므로 나를 흰색에 가깝게 쓴다.
const PALETTES := {
	"standard": [ALLY, ENEMY, ACCENT, Color(0.25, 0.45, 0.9), Color(0.85, 0.25, 0.2)],
	"blue_orange": [Color(0.3, 0.66, 1.0), Color(1.0, 0.52, 0.08), Color(1.0, 0.98, 0.72),
		Color(0.2, 0.42, 0.95), Color(0.95, 0.5, 0.05)],
	"blue_yellow": [Color(0.27, 0.56, 1.0), Color(1.0, 0.93, 0.22), Color(1.0, 1.0, 1.0),
		Color(0.1, 0.27, 0.8), Color(0.95, 0.85, 0.1)],
}

## 글자 크기(캔버스 단위. 데스크톱 1280x720, 가로 휴대폰은 약 1040x480, 세로 휴대폰은 520x1125).
## 가장 작은 글자도 세로로 든 휴대폰(390 px 너비, 캔버스의 0.75배)에서 11 CSS px을 넘는다. 이보다 작은 글자는
## 쓰지 않는다(tests/ui/layout_audit.gd가 확인한다).
const SIZE_XS := 15
const SIZE_S := 16
const SIZE_M := 18
const SIZE_L := 22
const SIZE_XL := 30
const SIZE_XXL := 44

## Font Awesome 아이콘 이름 -> 코드(tools/ui/make_fonts.py가 남긴 것만 있다).
const ICONS := {
	"location-crosshairs": 0xf601,
	"crosshairs": 0xf05b,
	"angles-up": 0xf102,
	"angles-down": 0xf103,
	"rotate": 0xf2f1,
	"right-left": 0xf362,
	"gun": 0xe19b,
	"bomb": 0xf1e2,
	"bolt": 0xf0e7,
	"hand-fist": 0xf6de,
	"pause": 0xf04c,
	"table-list": 0xf00b,
	"skull": 0xf54c,
	"play": 0xf04b,
	"users": 0xf0c0,
	"bullseye": 0xf140,
	"gear": 0xf013,
	"power-off": 0xf011,
	"lock": 0xf023,
	"check": 0xf00c,
	"chevron-right": 0xf054,
	"chevron-left": 0xf053,
	"user": 0xf007,
	"trophy": 0xf091,
	"medal": 0xf5a2,
	"star": 0xf005,
	"xmark": 0xf00d,
	"volume-high": 0xf028,
	"music": 0xf001,
	"display": 0xe163,
	"mobile-screen": 0xf3cf,
	"flag": 0xf024,
	"wifi": 0xf1eb,
	"clock": 0xf017,
	"map-location-dot": 0xf5a0,
	"person-rifle": 0xe54e,
	"burst": 0xe4dc,
	"heart-pulse": 0xf21e,
	"shield-halved": 0xf3ed,
	"person-running": 0xf70c,
	"eye": 0xf06e,
	"sliders": 0xf1de,
	"keyboard": 0xf11c,
	"circle-info": 0xf05a,
	"arrow-up": 0xf062,
	"arrow-down": 0xf063,
	"right-from-bracket": 0xf2f5,
	"ranking-star": 0xe561,
	"jet-fighter-up": 0xe518,
	"tags": 0xf02c,
	"gamepad": 0xf11b,
	"dice": 0xf522,
	"copy": 0xf0c5,
	"link": 0xf0c1,
	"rotate-left": 0xf2ea,
	"floppy-disk": 0xf0c7,
	"forward": 0xf04e,
	"computer-mouse": 0xf8cc,
	"hand-pointer": 0xf25a,
	"expand": 0xf065,
	"universal-access": 0xf29a,
	"robot": 0xf544,
	"palette": 0xf53f,
	"server": 0xf233,
	"signal": 0xf012,
	"triangle-exclamation": 0xf071,
	"bullhorn": 0xf0a1,
	"heart": 0xf004,
	"fire": 0xf06d,
	"hourglass-half": 0xf252,
	"house": 0xf015,
	"pen": 0xf304,
	"left-right": 0xf337,
	"volume-xmark": 0xf6a9,
	"chart-simple": 0xe473,
	"shuffle": 0xf074,
	"headset": 0xf590,
	"satellite-dish": 0xf7c0,
	"anchor": 0xf13d,
	"compass": 0xf14e,
	"crown": 0xf521,
	"gem": 0xf3a5,
}

static var _palette: Array = []
static var _palette_revision := -1
static var _caps: FontVariation
static var _display: FontVariation


## 아이콘 한 글자.
static func glyph(icon_name: String) -> String:
	return String.chr(int(ICONS.get(icon_name, 0x3f)))


## 대문자 작은 제목용: 굵은 글꼴에 자간을 넓힌다.
static func caps_font() -> FontVariation:
	if _caps == null:
		_caps = FontVariation.new()
		_caps.base_font = FONT_BOLD
		_caps.spacing_glyph = 1
	return _caps


## Anton에 자간을 조금 준 큰 제목 글꼴.
static func display_font() -> FontVariation:
	if _display == null:
		_display = FontVariation.new()
		_display.base_font = FONT_DISPLAY
		_display.spacing_glyph = 1
	return _display


static func label(
	text: String, size := SIZE_M, color := TEXT, font: Font = null
) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	if font != null:
		node.add_theme_font_override("font", font)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## 작은 대문자 머리말(예: CALLSIGN, GAME MODE).
static func caption(text: String, color := TEXT_DIM, size := SIZE_XS) -> Label:
	return label(text.to_upper(), size, color, caps_font())


static func icon(icon_name: String, size := SIZE_L, color := TEXT) -> Label:
	var node := label(glyph(icon_name), size, color, FONT_ICONS)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return node


## 판 모양. radius는 모서리, border는 테두리 두께(0이면 없음).
static func box(
	color: Color, border_color := Color(0, 0, 0, 0), border := 0, radius := 2
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border_color
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = radius > 0
	return style


## 오른쪽 아래 모서리를 비스듬히 자른 판(both면 왼쪽 위도). 주 버튼, 큰 판, HUD 판이 쓴다.
static func cut_box(
	color: Color, cut := 10, border_color := Color(0, 0, 0, 0), border := 0, both := false
) -> StyleBoxFlat:
	var style := box(color, border_color, border, 0)
	style.corner_detail = 1
	style.corner_radius_bottom_right = cut
	if both:
		style.corner_radius_top_left = cut
	style.anti_aliasing = true
	return style


## 왼쪽에 굵은 색 띠가 있는 판(선택된 항목, 팀 표시).
static func stripe_box(color: Color, stripe: Color, width := 4) -> StyleBoxFlat:
	var style := box(color)
	style.border_color = stripe
	style.border_width_left = width
	return style


static func margins(style: StyleBox, horizontal: float, vertical: float) -> StyleBox:
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style


## 판(PanelContainer)을 만든다.
static func panel(style: StyleBox) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", style)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func row(separation := 8) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func column(separation := 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func spacer(width := 0.0, height := 0.0, expand := false) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(width, height)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


## 아군/적/중립 색(설정의 색 조합). relative: 1 아군, -1 적, 0 중립.
static func side_color(relative: int) -> Color:
	if relative == 0:
		return NEUTRAL
	return _colors()[0 if relative > 0 else 1]


static func ally() -> Color:
	return side_color(1)


static func enemy() -> Color:
	return side_color(-1)


## 지도와 목록에서 나를 가리키는 색.
static func own() -> Color:
	return _colors()[2]


## 병사 옷에 입히는 팀 색(3D 장면용. HUD 색보다 어둡다).
static func cloth(relative: int) -> Color:
	return Color(0.75, 0.75, 0.75) if relative == 0 else _colors()[3 if relative > 0 else 4]


static func _colors() -> Array:
	if _palette_revision != Settings.revision:
		_palette_revision = Settings.revision
		_palette = PALETTES[str(Options.value("palette"))]
	return _palette


## 런타임에 SVG 문자열로 작은 텍스처를 만든다(스위치, 슬라이더 손잡이 같은 테마 아이콘).
static func svg_texture(svg: String, scale := 1.0) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string(svg, scale)
	return ImageTexture.create_from_image(image)
