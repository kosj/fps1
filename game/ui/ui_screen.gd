extends RefCounted
## 화면 크기에 따른 배치 기준. 크기는 모두 캔버스 단위(UI 배율을 나눈 크기)다.
## 데스크톱 1280x720, 가로 휴대폰은 약 1040x480(iPhone SE 854x480), 세로 휴대폰 520x1125,
## UI 크기를 끝까지 키우면 640x360까지 작아진다. 모든 화면은 이 범위에서 넘치지 않아야 한다
## (tests/ui/ui_check.tscn이 확인한다).

const Settings := preload("res://game/core/settings.gd")
const SHORT_HEIGHT := 600.0
const NARROW_WIDTH := 940.0
## 손가락으로 누르는 것의 가장 작은 변(캔버스 단위). 휴대폰(390x844, UI 150 %)에서 CSS 44.7 px다.
const MIN_TAP := 55.0

## 시험용: 값이 있으면 기기의 안전 영역 대신 쓴다(왼쪽, 위, 오른쪽, 아래. 화면 크기에 대한 비율).
static var fake_insets := Vector4(-1.0, 0.0, 0.0, 0.0)
static var _insets := Vector4.ZERO
static var _measured_for := Vector2.ZERO


static func view(node: Node) -> Vector2:
	return node.get_viewport().get_visible_rect().size


## 높이가 낮은 화면(가로 휴대폰, UI를 키운 화면). 글자와 간격을 줄인다.
static func is_short(size: Vector2) -> bool:
	return size.y < SHORT_HEIGHT


## 폭이 좁은 화면(세로 휴대폰, 태블릿, UI를 키운 화면). 나란히 놓던 것을 위아래로 쌓는다.
static func is_narrow(size: Vector2) -> bool:
	return size.x < NARROW_WIDTH


## 배치가 달라지는 경계만 담은 값. 창 크기가 바뀌어도 이 값이 같으면 화면을 다시 만들지 않는다.
static func shape(size: Vector2) -> Vector3i:
	return Vector3i(int(is_short(size)), int(is_narrow(size)), int(size.x < size.y))


## 손가락으로 누르는 기기인지에 따른 줄 높이(캔버스 단위).
static func row_height() -> float:
	return 58.0 if Settings.touch_enabled() else 40.0


## 줄 안에 놓는 단추의 높이. 터치에서도 MIN_TAP보다 작아지지 않는다.
static func cell_height() -> float:
	return MIN_TAP if Settings.touch_enabled() else 34.0


## 노치와 둥근 모서리를 피하는 안쪽 여백(왼쪽, 위, 오른쪽, 아래. 캔버스 단위).
static func insets(node: Node) -> Vector4:
	var size := view(node)
	var part := fake_insets
	if part.x < 0.0:
		var window := Vector2(node.get_tree().root.size)
		if _measured_for != window:
			_measured_for = window
			_insets = _measure(window)
		part = _insets
	return Vector4(part.x * size.x, part.y * size.y, part.z * size.x, part.w * size.y)


## 기기가 알려 주는 안전 영역을 화면 크기에 대한 비율로. 웹에서는 페이지(tools/web/shell.html)가
## CSS의 safe-area-inset을 읽어 준다.
static func _measure(window: Vector2) -> Vector4:
	if OS.has_feature("web"):
		var told := str(JavaScriptBridge.eval("window.fps1Safe ? window.fps1Safe() : ''", true))
		var parts := told.split_floats(",")
		if parts.size() == 4:
			return Vector4(parts[0], parts[1], parts[2], parts[3])
		return Vector4.ZERO
	if not OS.has_feature("mobile") or window.x <= 0.0 or window.y <= 0.0:
		return Vector4.ZERO
	var safe := Rect2(DisplayServer.get_display_safe_area())
	return Vector4(safe.position.x / window.x, safe.position.y / window.y,
		maxf(window.x - safe.end.x, 0.0) / window.x, maxf(window.y - safe.end.y, 0.0) / window.y)


## 단추 높이: 손가락으로 누르는 기기에서는 적어도 MIN_TAP(CSS 44 px)이 되게 키운다.
static func tap(height: float) -> float:
	return maxf(height, MIN_TAP) if Settings.touch_enabled() else height
