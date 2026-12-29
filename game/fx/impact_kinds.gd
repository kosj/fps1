extends RefCounted
## 맞은 표면에 따른 탄착의 모양: 표면 종류(game/world/surfaces.gd의 KINDS)를 몇 갈래로 묶고, 갈래마다
## 탄흔 그림, 먼지 색과 양, 불꽃과 파편의 수를 정한다. 순수 계산이라 단위 테스트한다(tests/test_look.gd).

const FxHub := preload("res://game/fx/fx_hub.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const Turned := preload("res://maps/turned.gd")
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
## 갈래마다: hole 탄흔 칸들, size 탄흔 지름(m), dust 솟는 먼지 [크기(m), 진하기, 수명(초)], haze 뒤에 남는 옅은
## 먼지 [크기, 진하기], sparks 불꽃 수(쇠에서만 튄다), chunks [개수, 칸, 크기], tone 표면 색에 곱하는 밝기(먼지와
## 부스러기는 겉보다 밝다).
const LOOKS := {
	"concrete": {"hole": [32, 33, 4], "size": 0.19, "dust": [0.62, 0.75, 0.62], "haze": [0.50, 0.26],
		"sparks": 0, "chunks": [6, FxHub.CHUNK, 0.030], "tone": 1.6},
	"metal": {"hole": [34, 35, 5], "size": 0.12, "dust": [0.30, 0.30, 0.40], "haze": [0.0, 0.0],
		"sparks": 11, "chunks": [0, FxHub.CHUNK, 0.02], "tone": 1.6},
	"wood": {"hole": [36, 37], "size": 0.17, "dust": [0.44, 0.52, 0.5], "haze": [0.34, 0.16],
		"sparks": 0, "chunks": [8, FxHub.SPLINTER, 0.10], "tone": 1.7},
	"snow": {"hole": [2], "size": 0.22, "dust": [0.78, 0.90, 0.75], "haze": [0.6, 0.30],
		"sparks": 0, "chunks": [6, FxHub.SPRAY, 0.10], "tone": 1.45},
	"dirt": {"hole": [38], "size": 0.22, "dust": [0.86, 0.90, 0.75], "haze": [0.55, 0.30],
		"sparks": 0, "chunks": [8, FxHub.CHUNK, 0.030], "tone": 1.3},
	"brick": {"hole": [39, 3], "size": 0.20, "dust": [0.70, 0.80, 0.66], "haze": [0.55, 0.28],
		"sparks": 0, "chunks": [8, FxHub.CHUNK, 0.038], "tone": 1.6},
	"glass": {"hole": [0, 1], "size": 0.26, "dust": [0.30, 0.36, 0.40], "haze": [0.0, 0.0],
		"sparks": 0, "chunks": [9, FxHub.CHUNK, 0.022], "tone": 2.5},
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
		var gap := Turned.gap(box, point)
		if gap[gap.max_axis_index()] <= SLACK:
			found = box[2]
	return found


## 먼지와 탄흔 둘레의 색: 눈에 보이는 표면의 색을 갈래의 밝기만큼 밝힌 것(깨진 속은 겉보다 밝다).
static func dust_color(kind: String) -> Color:
	var base := Surfaces.average(kind)
	var tone := float(LOOKS[family(kind)]["tone"])
	return Color(
		minf(base.r * tone, 0.95), minf(base.g * tone, 0.95), minf(base.b * tone, 0.95)
	)
