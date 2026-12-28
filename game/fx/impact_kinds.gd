extends RefCounted
## 맞은 표면에 따른 탄착의 모양: 표면 종류(game/world/surfaces.gd의 KINDS)를 몇 갈래로 묶고, 갈래마다
## 탄흔 그림, 먼지 색과 양, 불꽃과 파편의 수를 정한다. 순수 계산이라 단위 테스트한다(tests/test_look.gd).

const FxHub := preload("res://game/fx/fx_hub.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
## 갈래마다: 적은 종류의 앞머리. 어느 것도 아니면 콘크리트다.
const FAMILIES := {
	"metal": [
		"container", "barrels", "shed", "deck", "machine", "tank", "rack", "warehouse", "rail",
		"roof",
	],
	"wood": ["crate", "planks"],
	"snow": ["snow", "roof_snow"],
	"dirt": ["ground"],
	"brick": ["brick", "plaster"],
	"glass": ["shed_glass"],
}
## 갈래마다: hole [칸, 가짓수], size 탄흔 지름(m), dust 먼지 [개수, 크기, 진하기], sparks 불꽃 수,
## chunks [개수, 칸, 크기], tone 표면 색에 곱하는 밝기(먼지와 부스러기는 겉보다 밝다).
const LOOKS := {
	"concrete": {"hole": [FxHub.HOLE_CONCRETE, 2], "size": 0.17, "dust": [4, 0.34, 0.75],
		"sparks": 2, "chunks": [4, FxHub.CHUNK, 0.035], "tone": 1.25},
	"metal": {"hole": [FxHub.HOLE_METAL, 2], "size": 0.10, "dust": [1, 0.2, 0.4],
		"sparks": 9, "chunks": [0, FxHub.CHUNK, 0.02], "tone": 1.3},
	"wood": {"hole": [FxHub.HOLE_WOOD, 2], "size": 0.15, "dust": [2, 0.26, 0.55],
		"sparks": 0, "chunks": [6, FxHub.SPLINTER, 0.10], "tone": 1.35},
	"snow": {"hole": [FxHub.HOLE_SOFT, 1], "size": 0.2, "dust": [6, 0.4, 0.95],
		"sparks": 0, "chunks": [3, FxHub.SPRAY, 0.16], "tone": 1.5},
	"dirt": {"hole": [FxHub.HOLE_SOFT, 1], "size": 0.2, "dust": [6, 0.42, 0.9],
		"sparks": 0, "chunks": [5, FxHub.CHUNK, 0.035], "tone": 1.05},
	"brick": {"hole": [FxHub.HOLE_BRICK, 1], "size": 0.2, "dust": [6, 0.4, 0.85],
		"sparks": 1, "chunks": [6, FxHub.CHUNK, 0.045], "tone": 1.2},
	"glass": {"hole": [FxHub.HOLE_CONCRETE, 2], "size": 0.16, "dust": [1, 0.2, 0.4],
		"sparks": 3, "chunks": [8, FxHub.CHUNK, 0.03], "tone": 2.5},
}
## 상자 면 위의 점도 안으로 치는 여유(m).
const SLACK := 0.03


## 표면 종류가 속하는 갈래. 긴 앞머리가 이긴다("shed"보다 "shed_glass", "roof"보다 "roof_snow").
static func family(kind: String) -> String:
	var found := "concrete"
	var longest := 0
	for name: String in FAMILIES:
		for start: String in FAMILIES[name]:
			if kind.begins_with(start) and start.length() > longest:
				found = name
				longest = start.length()
	return found


## 배치 상자([중심, 크기, 종류], ...) 가운데 이 점이 닿은 것의 종류. 여럿이면 뒤에 놓인 것, 없으면 빈 문자열.
static func kind_at(boxes: Array, point: Vector3) -> String:
	var found := ""
	for box: Array in boxes:
		var offset := (point - (box[0] as Vector3)).abs()
		var half := (box[1] as Vector3) * 0.5
		if offset.x <= half.x + SLACK and offset.y <= half.y + SLACK and offset.z <= half.z + SLACK:
			found = box[2]
	return found


## 먼지와 탄흔 둘레의 색: 표면의 색조를 갈래의 밝기만큼 밝힌 것.
static func dust_color(kind: String) -> Color:
	var spec: Dictionary = Surfaces.KINDS.get(kind, {})
	var tint: Color = spec.get("tint", Color(0.6, 0.6, 0.6))
	var tone := float(LOOKS[family(kind)]["tone"])
	return Color(
		minf(tint.r * tone, 0.95), minf(tint.g * tone, 0.95), minf(tint.b * tone, 0.95)
	)
