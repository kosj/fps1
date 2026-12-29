extends RefCounted
## 사용자 설정 저장소. 감도 같은 값을 user://settings.cfg에 보관한다(웹에서는 브라우저 저장소).

const FovMath := preload("res://game/player/fov_math.gd")

const PATH := "user://settings.cfg"
const SENSITIVITY := "input/sensitivity_scale"
const BOT_COUNT := "match/bots"
const SERVER_ADDRESS := "match/server_address"
const GAME_MODE := "match/mode"
const MAP := "match/map"
## 고른 주무기 번호(game/weapons/armory.gd).
const PRIMARY := "loadout/primary"
## 시작 화면 음악과 판 결과 음악(아나운서 목소리는 늘 나온다).
const MUSIC := "audio/music"
const DIFFICULTY := "match/difficulty"
const LOW_GRAPHICS := "video/low"
## 터치 조작: "auto"(기기를 보고 판단), "on", "off".
const TOUCH_MODE := "input/touch"
const UI_SCALE := "ui/scale"
const MIN_UI_SCALE := 0.8
const MAX_UI_SCALE := 2.0
## 휴대폰은 화면이 작아 같은 배율로는 글자가 작게 보이므로 기본값을 키운다.
const BASE_SIZE := Vector2(1280.0, 720.0)
const PORTRAIT_WIDTH := 720.0
const MOBILE_UI_SCALE := 1.5
## UI 크기를 키워도 화면이 이보다 좁아지지는 않는다(모든 화면이 이 크기까지는 넘치지 않는다).
const MIN_CANVAS := Vector2(640.0, 360.0)
const MIN_CANVAS_PORTRAIT := 480.0
const MIN_SENSITIVITY := 0.2
const MAX_SENSITIVITY := 4.0
## 정조준 중 시선 감도 배율(Call of Duty Mobile의 ADS 감도처럼 맨눈 감도와 따로).
const ADS_SENSITIVITY := "input/ads_sensitivity"
const MIN_ADS_SENSITIVITY := 0.5
const MAX_ADS_SENSITIVITY := 2.0
## 터치 버튼 불투명도.
const TOUCH_OPACITY := "input/touch_opacity"
const MIN_TOUCH_OPACITY := 0.3
## 시야각: 16:9 화면의 가로 각도(도). 기본값은 원래 카메라(세로 80도)와 같은 약 112도(112.3).
const FOV := "video/fov"
const MIN_FOV := 60.0
const MAX_FOV := 120.0
const CAMERA_FOV := 80.0
## 3D 해상도 배율(UI는 늘 원래 해상도). 저사양 그래픽이면 기본 75 %.
const RENDER_SCALE := "video/render_scale"
const MIN_RENDER_SCALE := 0.5
const LOW_RENDER_SCALE := 0.75
## 저사양에서 멀어진 모델을 단순한 것으로 바꾸는 기준: 모양이 화면에서 이만큼(픽셀) 어긋나도 될 때. 보통은 1.
const LOW_LOD_PIXELS := 2.0
## 화면 왼쪽 위의 FPS 표시.
const SHOW_FPS := "video/show_fps"

## 설정 화면이 바꾸는 값 가운데 여기 있는 것(options.gd의 목록과 음량은 따로). 모두 되돌리기가 쓴다.
const TUNED := [
	SENSITIVITY, ADS_SENSITIVITY, TOUCH_OPACITY, FOV, LOW_GRAPHICS, RENDER_SCALE, UI_SCALE,
	SHOW_FPS, TOUCH_MODE,
]

## 값을 쓰거나 지울 때마다 오르는 번호. 매 프레임 그리는 화면이 다시 읽을 때를 안다.
static var revision := 0
## 저장하는 파일. 화면을 띄워 보는 검사는 내 설정을 건드리지 않게 다른 파일로 바꾼다(tests/ui).
static var path := PATH:
	set(value):
		path = value
		_config = null
		revision += 1
static var _mobile := -1
## 읽은 파일을 기억해 둔다(화면을 그리는 동안에도 값을 묻기 때문이다). 쓸 때는 다시 읽고 고쳐,
## 다른 창(브라우저 탭)이 그사이 저장한 값을 지우지 않는다.
static var _config: ConfigFile


## key는 "섹션/이름" 형식.
static func read(key: String, fallback: Variant) -> Variant:
	var parts := key.split("/")
	if not _file().has_section_key(parts[0], parts[1]):
		return fallback
	return _file().get_value(parts[0], parts[1])


static func write(key: String, value: Variant) -> void:
	_config = null
	var parts := key.split("/")
	_file().set_value(parts[0], parts[1], value)
	_file().save(path)
	revision += 1


## 저장된 값을 지운다(없으면 아무것도 하지 않는다).
static func forget(key: String) -> void:
	_config = null
	var parts := key.split("/")
	if _file().has_section_key(parts[0], parts[1]):
		_file().erase_section_key(parts[0], parts[1])
		_file().save(path)
		revision += 1


static func _file() -> ConfigFile:
	if _config == null:
		_config = ConfigFile.new()
		_config.load(path)
	return _config


## 휴대폰이나 태블릿의 브라우저/앱인지. 한 번 판단한 결과를 기억한다.
static func is_mobile() -> bool:
	if _mobile < 0:
		var mobile := OS.has_feature("mobile")
		mobile = mobile or OS.has_feature("web_android") or OS.has_feature("web_ios")
		if not mobile and OS.has_feature("web"):
			# 엔진이 기기를 구분하지 못하는 브라우저를 위해, 주 입력 장치가 손가락인지 직접 묻는다.
			var coarse := "(navigator.maxTouchPoints > 0 && matchMedia('(pointer: coarse)').matches)"
			var agent := "/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent)"
			mobile = int(JavaScriptBridge.eval("(%s || %s) ? 1 : 0" % [coarse, agent], true)) == 1
		_mobile = 1 if mobile else 0
	return _mobile == 1


## 터치 조작을 켤지. 사용자가 직접 정했으면 그 값을, 아니면 기기 판단을 따른다.
static func touch_enabled() -> bool:
	var choice := str(read(TOUCH_MODE, "auto"))
	if choice == "on":
		return true
	if choice == "off":
		return false
	return is_mobile()


## 빌드 번호. 배포할 때 커밋 번호가 들어가며, 어떤 버전을 보고 있는지 확인하는 데 쓴다.
static func build_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


## 창 크기에 맞는 UI 배율. 세로로 든 휴대폰에서는 엔진이 폭 1280 기준으로 화면을 줄여
## 글자가 읽을 수 없게 작아지므로, 화면 폭이 PORTRAIT_WIDTH만큼의 UI 폭이 되도록 키운다.
## 어느 쪽이든 UI 폭과 높이가 가장 작은 화면(MIN_CANVAS)보다 작아지지 않게 배율을 막는다.
static func scale_for(window: Vector2, base: float) -> float:
	if window.x <= 0.0 or window.y <= 0.0:
		return base
	var engine := minf(window.x / BASE_SIZE.x, window.y / BASE_SIZE.y)
	if window.x >= window.y:
		var room := minf(window.x / MIN_CANVAS.x, window.y / MIN_CANVAS.y)
		return minf(base, room / engine)
	return minf(base * (window.x / PORTRAIT_WIDTH), window.x / MIN_CANVAS_PORTRAIT) / engine


## 창(픽셀)과 UI 크기에서 나오는 캔버스 크기(UI가 쓰는 좌표의 화면 크기).
static func canvas_size(window: Vector2, base: float) -> Vector2:
	var engine := minf(window.x / BASE_SIZE.x, window.y / BASE_SIZE.y)
	return window / (engine * scale_for(window, base))


## 저장된 UI 크기와 지금 창 모양에 맞춰 배율을 적용한다. 창 크기가 바뀔 때마다 부른다.
static func apply_ui_scale(root: Window) -> void:
	var wanted := scale_for(Vector2(root.size), ui_scale())
	if not is_equal_approx(root.content_scale_factor, wanted):
		root.content_scale_factor = wanted


static func ui_scale() -> float:
	var fallback := MOBILE_UI_SCALE if is_mobile() else 1.0
	return clampf(float(read(UI_SCALE, fallback)), MIN_UI_SCALE, MAX_UI_SCALE)


## 봇 난이도. 엄지로 조준하는 휴대폰에서는 쉬움이 기본이다.
static func difficulty() -> String:
	return str(read(DIFFICULTY, "easy" if is_mobile() else "normal"))


## 그림자와 해상도를 낮춘 저사양 그래픽. 휴대폰에서는 기본으로 켠다.
static func low_graphics() -> bool:
	return bool(read(LOW_GRAPHICS, is_mobile()))


## 저사양 설정이면 그림자와 안티에일리어싱을 끈다. 3D 해상도는 render_scale을 따른다.
static func apply_quality(map: Node, viewport: Viewport) -> void:
	var low := low_graphics()
	var sun := map.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	viewport.mesh_lod_threshold = LOW_LOD_PIXELS if low else 1.0
	apply_render_scale(viewport)


## 3D 해상도 배율. 직접 정하지 않았으면 저사양 그래픽일 때 LOW_RENDER_SCALE, 아니면 100 %.
static func render_scale() -> float:
	var fallback := LOW_RENDER_SCALE if low_graphics() else 1.0
	return clampf(float(read(RENDER_SCALE, fallback)), MIN_RENDER_SCALE, 1.0)


## 3D만 낮은 해상도로 그리고 늘린다(호환성 렌더러는 쌍선형만 지원한다). UI는 그대로 선명하다.
static func apply_render_scale(viewport: Viewport) -> void:
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = render_scale()


## 16:9 가로 시야각(도).
static func fov() -> float:
	var fallback := FovMath.horizontal_from_vertical(CAMERA_FOV)
	return clampf(float(read(FOV, fallback)), MIN_FOV, MAX_FOV)


static func ads_sensitivity() -> float:
	return clampf(float(read(ADS_SENSITIVITY, 1.0)), MIN_ADS_SENSITIVITY, MAX_ADS_SENSITIVITY)


static func touch_opacity() -> float:
	return clampf(float(read(TOUCH_OPACITY, 1.0)), MIN_TOUCH_OPACITY, 1.0)


static func show_fps() -> bool:
	return bool(read(SHOW_FPS, false))


static func sensitivity() -> float:
	return clampf(float(read(SENSITIVITY, 1.0)), MIN_SENSITIVITY, MAX_SENSITIVITY)
