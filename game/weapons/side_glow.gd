extends MeshInstance3D
## 정조준하고 쏠 때 총구 양옆으로 번지는 납작한 빛. 정조준의 화염은 조준선을 가리지 않게 작아서 총에 묻히므로,
## 쐈다는 것을 이 빛이 보인다. 위쪽 끝이 늘 조준선 아래에 머문다(shape). 재질은 총구 화염의 것을 같이 쓴다.

## 화염 그림의 부드러운 빛 칸(game/fx/fx_hub.gd의 GLOW)과 한 줄의 칸 수.
const CELL := 31
const COLUMNS := 8
## 조준선 아래로 비워 두는 높이(m).
const CLEAR := 0.014
## 절반 너비(m): 소리 큰 총과 소음기.
const WIDE := 0.22
const QUIET := 0.45
## 번쩍임 줄이기를 켰을 때의 크기.
const CALM := 0.55
## 이보다(m) 납작하면 그리지 않는다.
const THIN := 0.008


func _init(material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := Vector2(CELL % COLUMNS, CELL / COLUMNS)
	for corner: Vector2 in [
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
	]:
		tool.set_uv((from + corner * 0.96 + Vector2.ONE * 0.02) / COLUMNS)
		tool.add_vertex(Vector3(corner.x * 2.0 - 1.0, 1.0 - corner.y * 2.0, 0.0))
	mesh = tool.commit()
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## 빛의 모양: [총구 기준 가운데의 높이, 절반 너비, 절반 높이](m). gap은 총구에서 조준선까지의 높이, aimed는 정조준한
## 정도(0~1), size는 크기 배율. 지향 사격에서는 큰 화염이 보이므로 그리지 않는다(너비 0).
static func shape(gap: float, aimed: float, size: float) -> Vector3:
	var top := gap - CLEAR
	var tall := minf(top, 0.075) * size
	if tall < THIN or aimed < 0.5:
		return Vector3.ZERO
	return Vector3(minf(top - tall, 0.0), WIDE * size * aimed, tall)


## 쏘았다. at은 총구 위치.
func flash(at: Vector3, gap: float, aimed: float, size: float) -> void:
	var form := shape(gap, aimed, size)
	visible = form.y > 0.0
	position = at + Vector3.UP * form.x
	if visible:
		scale = Vector3(form.y, form.z, 1.0)
