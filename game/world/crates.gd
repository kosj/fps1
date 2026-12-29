extends RefCounted
## 맵의 배치 표에 있는 상자 가운데 전용 모델이 있는 것(궤짝, 드럼통, 방호벽, 컨테이너)의 겉모습을 고른다.
## 충돌은 배치 표의 상자 그대로이고, 모델은 그 상자를 꽉 채운다(tools/asset_pipeline/build_props.py, build_yard.py).
## 같은 종류도 모습이 둘 이상이다. 놓인 자리로 고르되 가까운 이웃과는 다른 것을 쓰므로, 나란히 되풀이되지 않고
## 모든 화면에서 같다. 그리는 일은 prop_field.gd가 한다.

const Surfaces := preload("res://game/world/surfaces.gd")
const Kits := preload("res://game/world/prop_kits.gd")
const Field := preload("res://game/world/prop_field.gd")
const Turned := preload("res://maps/turned.gd")
## 종류마다 모델이 있는 크기(긴 쪽이 x)와 모습의 수.
const SIZES := {
	"crate": [Vector3(2, 1.2, 2), Vector3(3, 1.2, 1.2), Vector3(3, 1.2, 1.5)],
	"barrels": [Vector3(1.4, 1, 1.4)],
	"barrier": [Vector3(3, 1, 0.6)],
	"container": [
		Vector3(4, 2.5, 1), Vector3(4, 2.5, 2), Vector3(3, 2.5, 2), Vector3(3, 2.5, 1.5),
		Vector3(6.1, 2.6, 2.45), Vector3(12.2, 2.6, 2.45),
	],
}
const STYLES := {"crate": 3, "barrels": 3, "barrier": 3}
## 네모난 궤짝 자리에는 방수포를 씌운 짐(모습 d, e)도 섞는다.
const SQUARE_CRATES := 5
## 이보다 가까운(m) 같은 종류의 이웃과는 다른 모습을 쓴다.
const APART := 9.0
## 컨테이너의 틀은 몸통과 같은 칠이지만 그림의 밝기가 달라 이만큼 낮춘다.
const FRAME_SHADE := 0.78


## 이 상자에 맞는 모델이 있으면 빈 자리표를, 없으면 null을 준다(arena_base.gd가 상자를 그릴지 정한다).
static func prop(kind: String, size: Vector3, _center: Vector3) -> Node3D:
	return Node3D.new() if has(kind, size) else null


## container_blue 같은 색 변형은 container 모델을 같이 쓴다.
static func has(kind: String, size: Vector3) -> bool:
	var family := kind.get_slice("_", 0)
	if not SIZES.has(family) or kind.ends_with("_unseen"):
		return false
	var long := _long(size)
	return SIZES[family].any(func(one: Vector3) -> bool: return one.is_equal_approx(long))


static func _long(size: Vector3) -> Vector3:
	return size if size.x >= size.z else Vector3(size.z, size.y, size.x)


## 맵의 상자들에 모델을 입힌다. hidden은 맵의 꾸밈이 겉모습을 따로 짓는 상자를 가려내는 함수다.
static func dress(map: Node3D, hidden: Callable) -> void:
	var boxes: Variant = map.get("layout_boxes")
	if not boxes is Array:
		return
	var field := Field.of(map)
	for item: Array in choose(boxes, hidden):
		field.call("add", item[0], item[1], item[2])


## 상자마다 [모델 이름, 자리, 칠 색]. 컨테이너는 몸통과 틀 둘이다.
static func choose(boxes: Array, hidden := Callable()) -> Array:
	var chosen: Array = []
	var placed: Array = []
	for box: Array in boxes:
		var kind := str(box[2])
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		if not has(kind, size) or (hidden.is_valid() and hidden.call(kind, center)):
			continue
		var family := kind.get_slice("_", 0)
		var mark := Surfaces.mark_at(center)
		var turn := deg_to_rad(Turned.yaw_of(box))
		if size.x < size.z:
			turn -= PI * 0.5
		var long := _long(size)
		var name := "%s_%d_%d_%d" % [
			family, roundi(long.x * 100.0), roundi(long.y * 100.0), roundi(long.z * 100.0)
		]
		var at := center - Vector3.UP * size.y * 0.5
		if family == "container":
			# 문은 늘 +x나 +z 끝에 온다(container_marks.gd도 그렇게 찍는다).
			var place := Transform3D(Basis(Vector3.UP, turn), at)
			var paint: Color = Surfaces.KINDS[kind]["tint"]
			var frame := Color(paint.r * FRAME_SHADE, paint.g * FRAME_SHADE, paint.b * FRAME_SHADE)
			chosen.append(["skin/" + name.replace("container", "body"), place, paint])
			chosen.append(["cover/" + name, place, frame])
			continue
		var square := is_equal_approx(size.x, size.z)
		var count: int = SQUARE_CRATES if family == "crate" and square else int(STYLES[family])
		var style := _style([family, center], int(mark * 541.0) % count, count, placed)
		placed.append([family, center, style])
		# 네모난 것은 네 방향, 긴 것은 두 방향으로 돌려 놓는다.
		turn += (PI * 0.5 if square else PI) * float(int(mark * 97.0) % 4)
		var tint := Color.WHITE.darkened(0.16 * fposmod(mark * 31.0, 1.0))
		var place := Transform3D(Basis(Vector3.UP, turn), at)
		var kit := "yard/" if family == "barrier" or style > 2 else "cover/"
		chosen.append([kit + name + "_" + "abcde"[style], place, tint])
	return chosen


## 가까운 이웃이 쓰지 않은 모습 가운데 first부터 세어 첫째. what은 [종류, 자리].
static func _style(what: Array, first: int, count: int, placed: Array) -> int:
	for step in count:
		var one := (first + step) % count
		var taken := placed.any(func(other: Array) -> bool:
			return (other[0] == what[0] and other[2] == one
				and (what[1] as Vector3).distance_to(other[1]) < APART))
		if not taken:
			return one
	return first


## 이 상자들이 쓰는 꾸러미(맵 팩의 파일 목록).
static func kits_of(boxes: Array) -> Array:
	var kits: Array = []
	for item: Array in choose(boxes):
		var kit := Kits.kit_of(item[0])
		if not kit in kits:
			kits.append(kit)
	return kits
