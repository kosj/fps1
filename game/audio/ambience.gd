extends Node
## 맵의 배경음. 온 맵에 깔리는 바탕 소리 하나와, 자리에서 나는 소리(갈매기, 삐걱이는 컨테이너,
## 증기, 펌프) 몇 개로 이루어진다. 자리의 소리는 방향이 들려서 맵 어디에 있는지 알게 해 준다.
##
## 자리는 좌표로 적지 않는다. 맵이 기록한 상자(layout_boxes)에서 재질로 찾으므로 맵의 모양을
## 바꿔도 그대로 맞는다. 맵에 하나뿐인 것은 가장 큰 상자, "sky"는 경기장 밖 하늘이다.

const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const SurfaceSound := preload("res://game/audio/surface_sound.gd")
const SFX := "res://game/audio/sfx/"
## 바탕 소리의 크기(dB). 파일이 -20 LUFS이므로 듣는 자리에서 -46 LUFS가 된다. 발소리가 묻히지 않는다.
const BED_DB := -26.0
const RANGES := {
	"near": {"unit": 5.0, "max": 45.0, "cap": -14.0, "bus": "Ambience"},
	"far": {"unit": 18.0, "max": 150.0, "cap": -14.0, "bus": "Ambience"},
}
## 맵 → 자리의 소리. sound(파일), count(변형 수), at(찾을 재질의 앞머리 또는 "sky"),
## every(다음까지 쉬는 시간의 범위, 초. 없으면 계속 돈다), db, range.
const SPOTS := {
	"harbor": [
		{"sound": "amb_gull", "count": 3, "at": "sky", "every": [7, 18], "db": -14.0, "range": "far"},
		{"sound": "amb_creak", "count": 2, "at": "container", "every": [14, 30], "db": -13.0},
		{"sound": "amb_cable", "count": 2, "at": "shed", "every": [10, 24], "db": -15.0},
	],
	"refinery": [
		{"sound": "amb_pump", "count": 1, "at": "machine", "db": -17.0},
		{"sound": "amb_steam", "count": 2, "at": "tank", "every": [6, 16], "db": -14.0},
		{"sound": "amb_creak", "count": 2, "at": "rack", "every": [16, 34], "db": -14.0},
	],
	"depot": [
		{"sound": "amb_creak", "count": 2, "at": "container", "every": [12, 28], "db": -13.0},
		{"sound": "amb_cable", "count": 2, "at": "warehouse", "every": [12, 26], "db": -15.0},
		{"sound": "amb_crow", "count": 2, "at": "sky", "every": [18, 40], "db": -15.0, "range": "far"},
	],
	"compound": [
		{"sound": "amb_crow", "count": 2, "at": "sky", "every": [12, 30], "db": -14.0, "range": "far"},
		{"sound": "amb_creak", "count": 2, "at": "container", "every": [16, 34], "db": -14.0},
		{"sound": "amb_cable", "count": 2, "at": "roof", "every": [14, 30], "db": -15.0},
	],
	"outpost": [
		{"sound": "amb_cable", "count": 2, "at": "shed", "every": [6, 16], "db": -13.0},
		{"sound": "amb_creak", "count": 2, "at": "container", "every": [12, 26], "db": -13.0},
		{"sound": "amb_pump", "count": 1, "at": "barrels", "db": -20.0},
	],
}

var _bed: AudioStream
## [표의 줄, 자리, 다음까지 남은 시간].
var _spots: Array = []
var _hum: AudioStreamPlayer3D


## 맵에 배경음을 붙인다. bed는 맵이 정한 바탕 소리 파일이다.
static func start(map: Node, bed: AudioStream) -> void:
	if not Mixer.audible():
		return
	var ambience: Node = new()
	ambience.name = "Ambience"
	ambience.set("_bed", bed)
	map.add_child(ambience)


func _ready() -> void:
	var loop := LoopPlayer.new()
	add_child(loop)
	loop.setup(_bed, &"Ambience")
	loop.start(BED_DB, 1.5)
	# 맵이 상자를 모두 놓은 다음에 자리를 찾는다.
	_place.call_deferred()
	WorldSound.warm(get_tree())


func _process(delta: float) -> void:
	for spot: Array in _spots:
		var row: Dictionary = spot[0]
		if not row.has("every"):
			_keep_humming(row, spot[1])
			continue
		spot[2] -= delta
		if spot[2] > 0.0:
			continue
		spot[2] = randf_range(row["every"][0], row["every"][1])
		var index := WorldSound.next_variant(row["sound"], row["count"])
		var stream := WorldSound.stream("%s%s_%d.ogg" % [SFX, row["sound"], index + 1])
		WorldSound.play(self, stream, spot[1] + _wander(row), _range(row), row["db"],
			WorldSound.wobble(0.06), false)


func _place() -> void:
	var map := get_parent()
	for row: Dictionary in SPOTS.get(SurfaceSound.map_name(map), []):
		var point := find_spot(map.get("layout_boxes"), str(row["at"]))
		var wait: Array = row.get("every", [0, 0])
		_spots.append([row, point, randf_range(1.0, float(wait[1]))])


## at으로 시작하는 재질의 상자 가운데 가장 큰 것의 자리. "sky"면 경기장 위 바깥쪽,
## 그런 상자가 없어도 거기다.
static func find_spot(boxes: Variant, at: String) -> Vector3:
	var best := Vector3(38.0, 14.0, -30.0)
	if at == "sky" or not boxes is Array:
		return best
	var biggest := 0.0
	for box: Array in boxes:
		var size: Vector3 = box[1]
		if str(box[2]).begins_with(at) and size.x * size.y * size.z > biggest:
			biggest = size.x * size.y * size.z
			best = box[0] + Vector3.UP * size.y * 0.5
	return best


## 하늘의 소리(새)는 날 때마다 다른 쪽에서 난다.
func _wander(row: Dictionary) -> Vector3:
	if str(row["at"]) != "sky":
		return Vector3.ZERO
	return Vector3(randf_range(-76.0, 0.0), randf_range(-3.0, 6.0), randf_range(0.0, 60.0))


static func _range(row: Dictionary) -> Dictionary:
	return RANGES[row.get("range", "near")]


## 계속 도는 소리는 플레이어 하나로 이어 튼다.
func _keep_humming(row: Dictionary, point: Vector3) -> void:
	if _hum == null:
		var shape := _range(row)
		var loop := WorldSound.stream(SFX + str(row["sound"]) + ".ogg").duplicate() as AudioStream
		loop.set("loop", true)
		_hum = AudioStreamPlayer3D.new()
		_hum.stream = loop
		_hum.unit_size = shape["unit"]
		_hum.max_distance = shape["max"]
		_hum.max_db = shape["cap"]
		_hum.volume_db = row["db"]
		_hum.panning_strength = WorldSound.PANNING
		_hum.bus = &"Ambience"
		add_child(_hum)
		_hum.global_position = point
	if not _hum.playing:
		Mixer.play(_hum)
