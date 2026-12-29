extends RefCounted
## Outpost의 바위와 눈. 부피로 조각해 줄인 모델(tools/asset_pipeline/make_ridge.py가 배치 표의 충돌 상자에서
## 깎는다)의 남쪽 절반을 두 번 놓는다. 보이기만 하고 충돌은 상자와 비탈 그대로다.
## 바위의 상자나 비탈, 돌담을 고치면 모델도 다시 깎아야 한다(tests/test_look.gd가 어긋난 것을 잡는다).

const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const MODEL := "res://maps/outpost/outpost_ridge.glb"
## 모델 속 메시의 이름과 재질 종류.
const PARTS := {"Rock": "rock", "Snow": "roof_snow"}


## places는 남쪽 절반을 놓을 자리들(maps/arena_base.gd의 twin_places).
static func build(parent: Node3D, places: Array) -> void:
	var model := (Surfaces.use(MODEL) as PackedScene).instantiate()
	for part: String in PARTS:
		var shape := (model.find_child(part) as MeshInstance3D).mesh
		for place: Transform3D in places:
			var instance := MeshInstance3D.new()
			instance.name = "Ridge" + part
			instance.mesh = shape
			instance.transform = place
			instance.material_override = Surfaces.carved(PARTS[part])
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(instance)
			WorldLight.cast_static(instance)
	model.free()
