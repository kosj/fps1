extends RefCounted
## 맵 표면 재질 모음. 상자 크기와 상관없이 무늬 크기가 일정하도록 월드 좌표로 입힌다
## (game/world/shaders/surface.gdshaderinc: 얼룩, 닳은 모서리, 빗물 자국, 구운 간접광, 해 그림자).
## 텍스처는 maps/textures의 Poly Haven CC0 세트(색, 노멀, AO/러프니스/메탈릭)와 직접 만든 것을 쓴다.
##
## 색 원칙: 맵은 차분하게(채도를 누른다), 화면에서 가장 선명한 것은 병사의 팀 색이다. 팀 색(파랑, 빨강)과
## 겹치는 컨테이너와 벽돌은 청록 회색과 갈색 쪽으로 비켜 둔다.

const Settings := preload("res://game/core/settings.gd")
const TEXTURE_DIR := "res://maps/textures/"
const SHADER_DIR := "res://game/world/shaders/"
const GRUNGE := TEXTURE_DIR + "grunge.jpg"
## 종류마다: map 텍스처 접두어(없으면 칠한 재질), color_map 색만 다른 접두어, tile 1m당 반복 수, tint 색조,
## 그리고 셰이더 값(mute, grime, grime_amount, wear, wear_amount, wetness, bump, gloss,
## roughness, metallic). ground가 있으면 바닥 셰이더를 쓴다. bevel은 상자 모서리를 깎는 폭(m).
const KINDS := {
	"floor": {"map": "asphalt_02", "tile": 0.25, "tint": Color(0.62, 0.62, 0.64), "ground": true,
		"mute": 0.4, "grime": Color(0.24, 0.22, 0.2), "grime_amount": 0.55, "wetness": 0.05},
	# 조립식 콘크리트 판(실제 2.1m 크기의 사진이라 1m당 0.476번 반복).
	"wall": {"map": "concrete_slab_wall_02", "tile": 0.476, "tint": Color(0.7, 0.69, 0.68),
		"mute": 0.4, "grime": Color(0.2, 0.18, 0.16), "grime_amount": 0.75, "bevel": 0.03,
		"wear": Color(0.68, 0.66, 0.63), "wear_amount": 0.55,
		"ragged": 0.05, "chips": 0.8},
	"container": {"map": "container_paint", "tile": 0.4,
		"tint": Color(0.33, 0.42, 0.36), "grime": Color(0.3, 0.17, 0.1), "grime_amount": 0.6,
		"wear": Color(0.4, 0.24, 0.15), "wear_amount": 0.8, "gloss": 0.9},
	# 궤짝의 모습은 모델이 맡는다(game/world/crates.gd). 여기의 색은 탄흔과 먼지가 쓴다.
	"crate": {"tint": Color(0.42, 0.34, 0.26), "roughness": 0.85, "metallic": 0.0,
		"grime": Color(0.16, 0.12, 0.09), "grime_amount": 0.7, "bevel": 0.012,
		"wear": Color(0.62, 0.52, 0.4), "wear_amount": 0.5, "grainy": 0.3},
	"container_blue": {"map": "container_paint", "tile": 0.4,
		"tint": Color(0.29, 0.38, 0.45), "grime": Color(0.3, 0.17, 0.1), "grime_amount": 0.6,
		"wear": Color(0.4, 0.24, 0.15), "wear_amount": 0.8, "gloss": 0.9},
	"container_rust": {"map": "container_paint", "tile": 0.4,
		"tint": Color(0.47, 0.35, 0.28), "grime": Color(0.26, 0.17, 0.11), "grime_amount": 0.7,
		"wear": Color(0.35, 0.21, 0.13), "wear_amount": 0.8, "gloss": 0.9},
	"container_sand": {"map": "container_paint", "tile": 0.4,
		"tint": Color(0.55, 0.49, 0.38), "grime": Color(0.3, 0.17, 0.1), "grime_amount": 0.6,
		"wear": Color(0.4, 0.24, 0.15), "wear_amount": 0.8, "gloss": 0.9},
	"container_white": {"map": "container_paint", "tile": 0.4,
		"tint": Color(0.58, 0.59, 0.58), "grime": Color(0.32, 0.2, 0.12), "grime_amount": 0.7,
		"wear": Color(0.4, 0.24, 0.15), "wear_amount": 0.8, "gloss": 0.9},
	"barrier": {"map": "concrete_slab_wall_02", "tile": 0.7, "tint": Color(0.52, 0.52, 0.51),
		"mute": 0.5, "grime": Color(0.17, 0.15, 0.13), "grime_amount": 0.7},
	"barrels": {"tint": Color(0.3, 0.37, 0.4), "roughness": 0.5, "metallic": 0.2,
		"grime": Color(0.28, 0.15, 0.09), "grime_amount": 0.8},
	"warehouse": {"map": "corrugated_iron_02", "bevel": 0.0,
		"tile": 0.18, "tint": Color(0.6, 0.62, 0.64),
		"mute": 0.4, "grime": Color(0.3, 0.2, 0.14), "grime_amount": 0.7},
	# Compound 맵
	"ground": {"map": "dry_ground_01", "tile": 0.22, "tint": Color(0.74, 0.69, 0.62), "ground": true,
		"mute": 0.45, "grime": Color(0.42, 0.34, 0.26), "grime_amount": 0.7},
	"plaster": {"map": "yellow_plaster", "tile": 0.35, "tint": Color(0.7, 0.66, 0.6), "mute": 0.5,
		"grime": Color(0.3, 0.22, 0.16), "grime_amount": 0.75, "bevel": 0.02,
		"wear": Color(0.5, 0.42, 0.36), "wear_amount": 0.7, "bare": 0.115,
		"ragged": 0.055, "chips": 0.9},
	# 같은 회벽을 다른 색으로 칠한 것(maps/compound/decor_compound.gd의 PAINTS와 방 안의 덧칠)
	"plaster_lime": {"map": "yellow_plaster", "tile": 0.35, "tint": Color(1.12, 1.08, 1.0),
		"mute": 0.8, "grime": Color(0.36, 0.28, 0.2), "grime_amount": 0.7, "bevel": 0.02,
		"wear": Color(0.5, 0.42, 0.36), "wear_amount": 0.6, "bare": 0.085,
		"ragged": 0.05, "chips": 0.9},
	"plaster_ochre": {"map": "yellow_plaster", "tile": 0.35, "tint": Color(0.98, 0.78, 0.58),
		"mute": 0.35, "grime": Color(0.3, 0.2, 0.13), "grime_amount": 0.7, "bevel": 0.02,
		"wear": Color(0.5, 0.42, 0.36), "wear_amount": 0.7, "bare": 0.095,
		"ragged": 0.05, "chips": 0.9},
	"plaster_teal": {"map": "yellow_plaster", "tile": 0.35, "tint": Color(0.52, 0.72, 0.70),
		"mute": 0.95, "grime": Color(0.28, 0.24, 0.18), "grime_amount": 0.6, "bare": 0.07},
	# 방바닥에 깐 벽돌
	"paving": {"map": "red_brick_03", "tile": 0.62, "tint": Color(0.86, 0.80, 0.70), "mute": 0.55,
		"grime": Color(0.34, 0.27, 0.19), "grime_amount": 0.85},
	"plaster_far": {"map": "yellow_plaster", "bevel": 0.0, "tile": 0.2, "tint": Color(0.62, 0.57, 0.5),
		"mute": 0.5, "grime": Color(0.3, 0.22, 0.16), "grime_amount": 0.7},
	"brick": {"map": "red_brick_03", "tile": 0.62, "tint": Color(0.92, 0.82, 0.68), "mute": 0.6,
		"grime": Color(0.24, 0.18, 0.14), "grime_amount": 0.8, "bevel": 0.015,
		"wear": Color(0.5, 0.42, 0.36), "wear_amount": 0.4,
		"ragged": 0.06, "chips": 0.8},
	"roof": {"map": "corrugated_iron_02", "tile": 0.3, "tint": Color(0.42, 0.38, 0.35),
		"mute": 0.4, "grime": Color(0.26, 0.15, 0.09), "grime_amount": 0.8, "grainy": 0.2},
	# 지붕 위에서 본 골판: 볕에 바래고 골마다 모래가 앉고 못 자리에서 녹이 흘렀다.
	"roof_sheet": {"map": "corrugated_iron_02", "tile": 0.3, "tint": Color(0.86, 0.78, 0.70),
		"mute": 0.25, "grime": Color(0.33, 0.20, 0.13), "grime_amount": 0.75, "grainy": 0.3},
	# Outpost 맵
	"snow": {"map": "snow_02", "tile": 0.35, "tint": Color(1.0, 1.02, 1.05), "ground": true,
		"grime": Color(0.5, 0.51, 0.54), "grime_amount": 0.3, "bump": 0.8, "snowy": 1.0},
	"stone": {"map": "castle_wall_slates", "tile": 0.4, "tint": Color(0.6, 0.61, 0.63),
		"mute": 0.5, "grime": Color(0.17, 0.17, 0.17), "grime_amount": 0.7, "bevel": 0.03,
		"wear": Color(0.6, 0.6, 0.6), "wear_amount": 0.25,
		"ragged": 0.075, "chips": 1.0},
	# 깎지 않은 바위. 전용 모양은 maps/outpost/outpost_rocks.gd가 만든다.
	"rock": {"map": "rock_face", "tile": 0.24, "tint": Color(1.02, 1.04, 1.10),
		"mute": 0.35, "grime": Color(0.17, 0.17, 0.17), "grime_amount": 0.6, "bevel": 0.12,
		"wear": Color(0.62, 0.62, 0.62), "wear_amount": 0.2},
	"planks": {"map": "dark_planks", "tile": 0.5, "tint": Color(0.86, 0.8, 0.74), "mute": 0.3,
		"grime": Color(0.11, 0.09, 0.08), "grime_amount": 0.6, "bevel": 0.015,
		"wear": Color(0.44, 0.38, 0.32), "wear_amount": 0.5},
	# 방의 마룻바닥: 벽과 같은 널이지만 밟혀서 밝고 바랬다.
	"plank_floor": {"map": "dark_planks", "tile": 0.62, "tint": Color(1.12, 1.0, 0.86), "mute": 0.45,
		"grime": Color(0.16, 0.13, 0.11), "grime_amount": 0.75, "wear": Color(0.5, 0.43, 0.35),
		"wear_amount": 0.3},
	"planks_far": {"map": "dark_planks", "bevel": 0.0,
		"tile": 0.3, "tint": Color(0.68, 0.64, 0.6), "mute": 0.4,
		"grime": Color(0.11, 0.09, 0.08), "grime_amount": 0.5},
	"roof_snow": {"map": "snow_02", "tile": 0.5, "tint": Color(0.96, 0.98, 1.02),
		"grime": Color(0.56, 0.58, 0.61), "grime_amount": 0.25, "bevel": 0.03, "snowy": 1.0},
	# 붉은 적이 벽에 묻히지 않도록 골판 벽은 청회색이다(원본 텍스처는 붉은 벽이다).
	"shed": {"map": "box_profile_metal_sheet", "color_map": "corrugated_iron_02", "tile": 0.5,
		"tint": Color(0.82, 0.96, 1.0), "mute": 0.3, "grime": Color(0.27, 0.18, 0.12),
		"grime_amount": 0.6, "bevel": 0.012, "wear": Color(0.4, 0.3, 0.23), "wear_amount": 0.6},
	# Depot의 방 안(maps/depot/depot_rooms.gd): 창고 벽의 두 색 칠, 사무실의 칠, 콘크리트 바닥
	"shed_pale": {"map": "box_profile_metal_sheet", "color_map": "corrugated_iron_02",
		"tile": 0.5, "tint": Color(1.28, 1.34, 1.30), "mute": 0.75, "grime": Color(0.3, 0.2, 0.13),
		"grime_amount": 0.45},
	"shed_dado": {"map": "box_profile_metal_sheet", "color_map": "corrugated_iron_02",
		"tile": 0.5, "tint": Color(0.66, 0.92, 1.02), "mute": 0.8,
		"grime": Color(0.24, 0.17, 0.12), "grime_amount": 0.6},
	"office_pale": {"map": "concrete_slab_wall_02", "tile": 0.476,
		"tint": Color(1.12, 1.10, 1.02), "mute": 0.7, "grime": Color(0.3, 0.25, 0.2),
		"grime_amount": 0.6},
	"office_dado": {"map": "concrete_slab_wall_02", "tile": 0.476,
		"tint": Color(0.60, 0.78, 0.72), "mute": 0.9, "grime": Color(0.2, 0.18, 0.15),
		"grime_amount": 0.6},
	"slab_floor": {"map": "concrete_slab_wall_02", "tile": 0.22, "tint": Color(0.54, 0.54, 0.53),
		"mute": 0.6, "grime": Color(0.17, 0.16, 0.15), "grime_amount": 0.7, "bump": 0.5},
	# Harbor 맵(새 텍스처 없이 기존 것을 다른 색으로)
	"dock": {"map": "asphalt_02", "tile": 0.25, "tint": Color(0.56, 0.58, 0.61), "ground": true,
		"mute": 0.4, "grime": Color(0.19, 0.18, 0.17), "grime_amount": 0.55, "wetness": 0.16},
	"quay_wall": {"map": "concrete_slab_wall_02", "tile": 0.476, "tint": Color(0.6, 0.62, 0.64),
		"mute": 0.5, "grime": Color(0.16, 0.16, 0.15), "grime_amount": 0.8, "bevel": 0.03,
		"wear": Color(0.6, 0.6, 0.59), "wear_amount": 0.5,
		"ragged": 0.05, "chips": 0.8},
	"shed_wall": {"map": "container_paint", "tile": 0.3,
		"tint": Color(0.52, 0.57, 0.58), "grime": Color(0.3, 0.18, 0.11), "grime_amount": 0.7,
		"bevel": 0.012, "wear": Color(0.36, 0.24, 0.17), "wear_amount": 0.7},
	"shed_roof": {"map": "container_paint", "tile": 0.3,
		"tint": Color(0.42, 0.45, 0.47), "grime": Color(0.3, 0.18, 0.11), "grime_amount": 0.6},
	# 부두에 댄 카페리: 짙은 남색 선체, 흰 선교, 붉은 녹막이 칠의 갑판과 바닥
	"hull": {"tint": Color(0.15, 0.20, 0.27), "roughness": 0.6, "metallic": 0.0,
		"grime": Color(0.34, 0.20, 0.13), "grime_amount": 0.55, "bevel": 0.02},
	"ship_white": {"tint": Color(0.60, 0.61, 0.60), "roughness": 0.55, "metallic": 0.0,
		"grime": Color(0.40, 0.27, 0.18), "grime_amount": 0.5, "bevel": 0.02},
	"ship_deck": {"map": "box_profile_metal_sheet", "color_map": "asphalt_02", "tile": 0.35,
		"tint": Color(0.78, 0.51, 0.43), "mute": 0.8, "grime": Color(0.17, 0.13, 0.11),
		"grime_amount": 0.75, "bump": 0.4, "wear": Color(0.5, 0.42, 0.36), "wear_amount": 0.5},
	# Refinery 맵: 콘크리트 바닥과 벽, 흰 칠 저장 탱크, 바랜 노란 칠 철골, 청회색 펌프 기계
	"plant_ground": {"map": "concrete_floor", "tile": 0.167, "tint": Color(0.62, 0.6, 0.57),
		"ground": true, "grime": Color(0.22, 0.2, 0.17), "grime_amount": 0.6, "wetness": 0.04,
		"shuffle": 0.0},
	# 경기장 밖의 마른 땅: 항구의 dock과 달리 웅덩이가 없다(멀리서 흰 점으로 반짝인다).
	"plant_yard": {"map": "asphalt_02", "tile": 0.25, "tint": Color(0.64, 0.62, 0.58),
		"ground": true, "grime": Color(0.3, 0.27, 0.22), "grime_amount": 0.6},
	"plant_wall": {"map": "concrete_slab_wall_02", "tile": 0.476, "tint": Color(0.6, 0.6, 0.6),
		"mute": 0.5, "grime": Color(0.2, 0.17, 0.14), "grime_amount": 0.8, "bevel": 0.03,
		"wear": Color(0.62, 0.6, 0.57), "wear_amount": 0.5,
		"ragged": 0.055, "chips": 0.85},
	"plant_slab": {"map": "concrete_floor", "tile": 0.25, "tint": Color(0.6, 0.59, 0.57),
		"grime": Color(0.2, 0.17, 0.14), "grime_amount": 0.8, "bevel": 0.04,
		"wear": Color(0.62, 0.6, 0.57), "wear_amount": 0.6,
		"ragged": 0.05, "chips": 0.85},
	"tank": {"tint": Color(0.56, 0.56, 0.54), "roughness": 0.55, "metallic": 0.0,
		"grime": Color(0.40, 0.31, 0.23), "grime_amount": 0.42},
	"rack_steel": {"tint": Color(0.62, 0.50, 0.23), "roughness": 0.6, "metallic": 0.0,
		"grime": Color(0.36, 0.25, 0.14), "grime_amount": 0.38},
	"deck": {"map": "box_profile_metal_sheet", "color_map": "corrugated_iron_02", "tile": 0.8,
		"tint": Color(0.80, 0.86, 0.9), "mute": 0.3, "grime": Color(0.26, 0.18, 0.12),
		"grime_amount": 0.7, "bevel": 0.012,
		"wear": Color(0.6, 0.58, 0.54), "wear_amount": 0.6},
	"shed_glass": {"tint": Color(0.10, 0.14, 0.17), "roughness": 0.18, "metallic": 0.0,
		"grime": Color(0.3, 0.29, 0.26), "grime_amount": 0.4},
	"machine": {"tint": Color(0.27, 0.32, 0.34), "roughness": 0.55, "metallic": 0.0,
		"grime": Color(0.24, 0.16, 0.11), "grime_amount": 0.5,
		"bevel": 0.015, "wear": Color(0.42, 0.36, 0.3), "wear_amount": 0.7},
}
## 재질 슬롯 frame(컨테이너 기둥, 드럼통 테)은 몸통 색을 이만큼 어둡게 한 것이다.
const FRAME_SHADE := 0.72
const SHADER_VALUES := [
	"mute", "grime", "grime_amount", "wear", "wear_amount", "wetness", "bump", "gloss",
	"roughness", "metallic", "shuffle", "snowy", "grainy", "chips",
]
## 깨진 모서리의 띠(tools/asset_pipeline/make_edge_trim.py).
const EDGE_TRIM := TEXTURE_DIR + "edge_trim.png"
## 맵마다 쌓이는 먼지: [색, 바닥에서의 세기, 그 밖의 표면에서의 세기]. 눈 덮인 맵에서는 눈이다.
const WEATHER := {
	"yard": [Color(0.36, 0.35, 0.33), 0.34, 0.34],
	"desert": [Color(0.57, 0.49, 0.39), 0.75, 0.7],
	"snow": [Color(0.86, 0.89, 0.93), 0.0, 0.8],
	"coast": [Color(0.31, 0.31, 0.31), 0.28, 0.28],
	"plant": [Color(0.50, 0.45, 0.38), 0.42, 0.42],
}
## 직접 만든 칠한 골판(tools/asset_pipeline/make_container.py). 얼룩은 옅고, orm의 파랑이 녹슨 자리다.
const PAINTED_STEEL := "container_paint"
const STEEL_BLOTCH := 0.45
const STEEL_GRAIN := 0.35
## 회벽이 떨어져 나간 자리(bare)에 보이는 벽돌.
const UNDER_PLASTER := "red_brick_03"
## 색 텍스처마다의 평균 색(tests/test_look.gd가 그림과 견준다). tint는 여기에 곱하는 값이라, 눈에 보이는
## 벽의 색은 둘을 곱해야 나온다. 탄흔과 먼지의 색이 이것을 쓴다.
const MEANS := {
	"asphalt_02": Color(0.36, 0.36, 0.34),
	"castle_wall_slates": Color(0.56, 0.51, 0.42),
	"concrete_floor": Color(0.60, 0.58, 0.55),
	"concrete_slab_wall_02": Color(0.49, 0.47, 0.44),
	"container_paint": Color(0.71, 0.71, 0.71),
	"corrugated_iron_02": Color(0.35, 0.35, 0.32),
	"dark_planks": Color(0.40, 0.39, 0.35),
	"dry_ground_01": Color(0.52, 0.48, 0.42),
	"red_brick_03": Color(0.43, 0.34, 0.31),
	"rock_face": Color(0.35, 0.35, 0.32),
	"snow_02": Color(0.65, 0.65, 0.66),
	"yellow_plaster": Color(0.55, 0.47, 0.30),
}
const PROP_DIR := "res://maps/props/"
const DEFAULT_BEVEL := 0.02

## 지금 짓는 맵의 먼지(WEATHER의 열쇠). 맵의 _ready가 맨 먼저 정한다.
static var weather := "yard"
static var _cache := {}
## 지금까지 읽은 텍스처와 모델 파일(맵이 쓰는 파일 목록, game/world/map_files.gd).
static var _used := {}


## 종류에 맞는 재질. 같은 종류면 하나를 함께 쓴다.
static func material(kind: String) -> ShaderMaterial:
	return _made(kind, "")


## 합친 상자(game/world/map_look.gd)의 재질: 모서리가 닳고 윗변에서 빗물이 흐른다.
static func boxes(kind: String) -> ShaderMaterial:
	return _made(kind, "boxes")


## 그 종류의 변형: "boxes" 합친 상자, "panel" 컨테이너 모델의 몸통, "frame" 테두리, "coat" 덧칠한 면,
## "" 나머지.
static func look(kind: String, variant: String) -> ShaderMaterial:
	return _made(kind, variant)


## 깎은 모델(바위, 눈)의 재질. 정점 색에 구운 값이 있어 다른 메시와 합치지 않는다.
static func carved(kind: String) -> ShaderMaterial:
	var made := _made(kind, "carved")
	made.remove_meta("kind")
	return made


## 컨테이너 기둥처럼 몸통보다 어두운 테두리.
static func frame(kind: String) -> ShaderMaterial:
	return _made(kind, "frame")


## 자리에서 정한 0~1 값: 같은 종류라도 하나하나 색과 무늬가 조금 다르다. 모든 화면에서 같다.
static func mark_at(origin: Vector3) -> float:
	return fposmod(sin(origin.dot(Vector3(12.99, 78.23, 37.72))) * 43758.5453, 1.0)


## 그 표면이 고른 빛 아래에서 눈에 보이는 평균 색.
static func average(kind: String) -> Color:
	var spec: Dictionary = KINDS.get(kind, {})
	var tint := (spec.get("tint", Color(0.6, 0.6, 0.6)) as Color).srgb_to_linear()
	if not spec.has("map"):
		return tint.linear_to_srgb()
	var base := (MEANS[spec.get("color_map", spec["map"])] as Color).srgb_to_linear()
	var grey := base.r * 0.3 + base.g * 0.55 + base.b * 0.15
	base = base.lerp(Color(grey, grey, grey), float(spec.get("mute", 0.0)))
	return (base * tint).linear_to_srgb()


static func bevel(kind: String) -> float:
	return float(KINDS[kind].get("bevel", DEFAULT_BEVEL))


## 모서리에서 이가 빠지는 깊이(m). 0이면 고르게 깎기만 한다. 낮은 그래픽 설정에서는 깨지 않는다.
static func ragged(kind: String) -> float:
	return 0.0 if Settings.low_graphics() else float(KINDS[kind].get("ragged", 0.0))


## 상자로 그려 서로 맞붙는 구조물(벽, 바닥판)인지. 모델로 보이는 것과 숨긴 충돌은 아니다.
static func is_masonry(kind: String) -> bool:
	return KINDS.has(kind) and KINDS[kind].has("bevel") and kind not in ["crate", "machine", "rock"]


static func is_ground(kind: String) -> bool:
	return bool(KINDS[kind].get("ground", false))


## 정점 색으로 칠해 합친 메시(harbor_dressing.merged)의 재질. far면 경기장 밖 배경이다.
static func painted(roughness: float, metallic: float, far := false) -> ShaderMaterial:
	var key := "painted/%.2f/%.2f/%s" % [roughness, metallic, far]
	key += _quality()
	if not _cache.has(key):
		var made := _shader("painted_far" if far else "painted")
		made.set_shader_parameter("roughness", roughness)
		made.set_shader_parameter("metallic", metallic)
		_cache[key] = made
	return _cache[key]


## 바람에 움직이는 장식(breeze.gd)의 재질: painted와 같은 칠에 정점의 움직임을 더했다.
static func swaying() -> ShaderMaterial:
	var key := "swaying" + _quality()
	if not _cache.has(key):
		_cache[key] = _shader("sway")
		_cache[key].set_shader_parameter("roughness", 0.85)
	return _cache[key]


## 물결치는 바다. shore는 안벽이 선 x(m).
static func sea(shore: float) -> ShaderMaterial:
	var key := "sea" + _quality()
	if not _cache.has(key):
		_cache[key] = _shader("sea")
		_cache[key].set_shader_parameter("shore", shore)
	return _cache[key]


## 한 가지 색으로 칠한 재질.
static func flat(color: Color, roughness: float, metallic: float) -> ShaderMaterial:
	var key := "flat/%s/%.2f/%.2f" % [color.to_html(), roughness, metallic]
	key += _quality()
	if not _cache.has(key):
		var made := _shader("paint")
		made.set_shader_parameter("tint", color)
		made.set_shader_parameter("roughness", roughness)
		made.set_shader_parameter("metallic", metallic)
		made.set_meta("flat", true)
		_cache[key] = made
	return _cache[key]


## 지금까지 읽은 파일. forget_used 뒤로는 재질도 새로 만들며 다시 모은다.
static func used_files() -> PackedStringArray:
	return PackedStringArray(_used.keys())


static func forget_used() -> void:
	_used.clear()
	_cache.clear()


## 파일을 읽고 이 맵이 쓰는 파일로 적어 둔다.
static func use(path: String) -> Resource:
	_used[path] = true
	return load(path)


## 저사양 설정에 따라 셰이더가 다르므로 재질도 따로 기억한다.
static func _quality() -> String:
	return "/low" if Settings.low_graphics() else ""


static func _shader(name: String) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("%s%s%s.gdshader" % [
		SHADER_DIR, name, "_low" if Settings.low_graphics() else ""
	])
	made.set_shader_parameter("grunge", use(GRUNGE))
	return made


static func _made(kind: String, variant: String) -> ShaderMaterial:
	var key := "%s#%s#%s%s" % [kind, variant, weather, _quality()]
	if _cache.has(key):
		return _cache[key]
	var spec: Dictionary = KINDS[kind]
	var tint: Color = spec["tint"]
	if variant == "frame":
		tint = Color(tint.r * FRAME_SHADE, tint.g * FRAME_SHADE, tint.b * FRAME_SHADE)
	var made: ShaderMaterial
	# 드럼통처럼 텍스처가 없는 것은 칠한 재질, 테두리도 물결무늬 없는 칠한 재질이다.
	if not spec.has("map") or variant == "frame":
		made = _shader("paint")
		made.set_shader_parameter("roughness", 0.6)
	else:
		var name := "surface"
		if is_ground(kind):
			name = "ground"
		elif variant in ["boxes", "panel", "coat", "carved"]:
			name = "patched" if variant == "boxes" and spec.has("bare") else variant
		made = _shader(name)
		var prefix: String = TEXTURE_DIR + str(spec["map"])
		made.set_shader_parameter("tile", spec["tile"])
		if spec["map"] == PAINTED_STEEL:
			made.set_shader_parameter("chipped", 1.0)
			made.set_shader_parameter("blotch", STEEL_BLOTCH)
			made.set_shader_parameter("grainy", STEEL_GRAIN)
		if spec.has("bare") and variant in ["boxes", "coat"]:
			made.set_shader_parameter("bare", spec["bare"])
			made.set_shader_parameter("under_map", use(TEXTURE_DIR + UNDER_PLASTER + "_diff.jpg"))
		made.set_shader_parameter(
			"albedo_map", use(TEXTURE_DIR + str(spec.get("color_map", spec["map"])) + "_diff.jpg")
		)
		# 낮은 그래픽 설정에서는 색 텍스처만 쓴다(휴대폰 브라우저의 메모리와 속도).
		if not Settings.low_graphics():
			made.set_shader_parameter("normal_map", use(prefix + "_nor.jpg"))
			made.set_shader_parameter("orm_map", use(prefix + "_arm.jpg"))
			# 벽의 재질마다 싣는다: 내려받을 파일의 목록은 벽을 합치지 않는 화면 없는 실행에서 모은다.
			if spec.has("chips"):
				made.set_shader_parameter("edge_trim", use(EDGE_TRIM))
		var powder: Array = WEATHER[weather]
		made.set_shader_parameter("dust", powder[0])
		made.set_shader_parameter("dusty", powder[1 if is_ground(kind) else 2])
	made.set_shader_parameter("tint", tint)
	for value: String in SHADER_VALUES:
		if spec.has(value):
			made.set_shader_parameter(value, spec[value])
	made.set_meta("kind", kind)
	made.set_meta("variant", variant)
	_cache[key] = made
	return made


static func has_prop(kind: String, size: Vector3) -> bool:
	return ResourceLoader.exists(_prop_path(kind, size))


## container_blue 같은 색 변형은 container 모델을 같이 쓴다.
static func _prop_path(kind: String, size: Vector3) -> String:
	return "%s%s_%d_%d_%d.glb" % [
		PROP_DIR, kind.get_slice("_", 0),
		roundi(size.x * 100.0), roundi(size.y * 100.0), roundi(size.z * 100.0)
	]


## 종류와 크기에 맞는 엄폐물 모델을 돌려준다. 그 크기의 모델이 없으면 null(상자로 대신한다).
## 모델의 재질 슬롯 panel, frame을 이 모음의 재질로 바꿔 끼운다.
static func prop(kind: String, size: Vector3) -> Node3D:
	var path := _prop_path(kind, size)
	if not ResourceLoader.exists(path):
		return null
	var node := (use(path) as PackedScene).instantiate() as Node3D
	var body := "panel" if kind.begins_with("container") else ""
	for found in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := found as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var slot := mesh_instance.mesh.surface_get_material(surface).resource_name
			mesh_instance.set_surface_override_material(
				surface, frame(kind) if slot == "frame" else look(kind, body)
			)
	return node
