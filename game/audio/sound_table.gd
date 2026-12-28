extends RefCounted
## 소리 표: 어떤 일에 어떤 파일을 얼마나 크게 낼지. 값만 둔다(트는 일은 world_sound.gd,
## player_audio.gd, ui_sound.gd). tools/audio/check_levels.py가 이 파일을 읽어 음량을 잰다.
##
## 크기는 듣는 자리에서의 목표로 정했다(K 가중, 400 ms 가운데 가장 큰 값):
##   내 연사 -18, 10 m의 적 총소리 -27, 40 m -35, 5 m의 적 발소리 -33, 배경음 -46 LUFS.
## 여러 소리가 겹쳐도 넘치지 않게 파일의 봉우리는 -1.5 dBTP 아래다.

const SFX := "res://game/audio/sfx/"

## 총마다: near(가까운 소리의 변형 수), far(먼 소리), tail(연사가 끝난 뒤의 울림),
## own(내 총의 dB), db(다른 사람 총의 dB), far_db, tail_db.
## 어느 총이든 멀수록 작아져야 거리를 귀로 안다. 바꾸면 tools/audio/check_levels.py로 확인한다.
const SHOTS := {
	"rifle": {"near": 4, "far": "far_rifle", "tail": "tail_auto",
		"own": -8.6, "db": -13.4, "far_db": -22.2, "tail_db": -17.0},
	"smg": {"near": 4, "far": "far_smg", "tail": "tail_smg",
		"own": -8.9, "db": -13.2, "far_db": -21.7, "tail_db": -19.0},
	"lmg": {"near": 4, "far": "far_rifle", "tail": "tail_heavy",
		"own": -6.5, "db": -11.5, "far_db": -21.2, "tail_db": -17.0},
	"dmr": {"near": 3, "far": "far_heavy", "tail": "", "own": -5.0, "db": -12.0, "far_db": -21.2},
	"pistol": {"near": 3, "far": "far_pistol", "tail": "", "own": -5.0, "db": -12.0, "far_db": -20.2},
	"revolver": {"near": 3, "far": "far_pistol", "tail": "", "own": -5.0, "db": -12.0,
		"far_db": -18.7},
	"shotgun": {"near": 3, "far": "far_shotgun", "tail": "", "own": -4.0, "db": -11.0,
		"far_db": -20.2},
	"sniper": {"near": 3, "far": "far_heavy", "tail": "", "own": -4.5, "db": -11.0, "far_db": -19.2},
	"quiet": {"near": 3, "far": "", "tail": "", "own": -13.0, "db": -4.0},
}
## 먼 소리 묶음의 변형 수.
const FAR := {"far_rifle": 3, "far_smg": 2, "far_heavy": 3, "far_shotgun": 2, "far_pistol": 2}
## 총소리의 거리: unit(이 거리에서 db 그대로), max(이보다 멀면 안 들림), cap(가까워도 이보다 크지
## 않음), ease(거리가 두 배가 될 때 되돌려 주는 dB. 멀리서도 방향을 잡을 수 있게 덜 줄인다).
const SHOT_RANGE := {"unit": 14.0, "max": 120.0, "cap": -6.0, "ease": 3.0, "bus": "Weapons"}
const FAR_RANGE := {"unit": 40.0, "max": 240.0, "cap": -14.0, "ease": 2.0, "bus": "Weapons"}
const QUIET_RANGE := {"unit": 4.0, "max": 32.0, "cap": -5.0, "bus": "Weapons"}
## 이 거리(m) 사이에서 가까운 소리가 먼 소리로 서서히 바뀐다.
const CROSSFADE := Vector2(18.0, 38.0)

## 맵에서 나는 소리: files(뒤에 _1.._n이 붙는 변형 수, 1이면 그대로), db, unit, max, cap,
## wobble(높낮이 흔들림), dull(벽 뒤에서 대신 낼 소리), bus.
const WORLD := {
	"explosion": {"file": "explosion", "count": 1, "db": 2.0, "unit": 20.0, "max": 160.0,
		"cap": 1.0, "wobble": 0.06},
	"flashbang": {"file": "flashbang", "count": 1, "db": -1.0, "unit": 18.0, "max": 130.0,
		"cap": -1.0, "wobble": 0.03},
	"airstrike": {"file": "explosion", "count": 1, "db": -1.0, "unit": 28.0, "max": 200.0,
		"cap": -1.0, "wobble": 0.10, "pitch": 0.86},
	"bounce": {"file": "bounce", "count": 1, "db": -8.0, "unit": 5.0, "max": 40.0, "cap": -6.0,
		"wobble": 0.08},
	"near_miss": {"file": "near_miss", "count": 4, "db": -7.0, "unit": 4.0, "max": 40.0,
		"cap": -7.0, "wobble": 0.05},
	"reload": {"file": "", "count": 0, "db": -9.0, "unit": 4.0, "max": 24.0, "cap": -8.0,
		"wobble": 0.03},
	"death": {"file": "fall", "count": 3, "db": -7.0, "unit": 5.0, "max": 35.0, "cap": -7.0,
		"wobble": 0.05},
	"swing": {"file": "throw", "count": 1, "db": -8.0, "unit": 4.0, "max": 20.0, "cap": -8.0,
		"wobble": 0.08},
	"slide": {"file": "slide", "count": 1, "db": -7.0, "unit": 5.0, "max": 30.0, "cap": -7.0,
		"wobble": 0.05},
	"land": {"file": "land", "count": 1, "db": -7.0, "unit": 5.0, "max": 30.0, "cap": -7.0,
		"wobble": 0.06},
}
## 발소리와 탄착음의 거리.
const STEP_RANGE := {"unit": 6.0, "max": 30.0, "cap": -9.0}
const IMPACT_RANGE := {"unit": 6.0, "max": 60.0, "cap": -9.0}
const STEP_DB := -10.0
const IMPACT_DB := -11.0
## 표면마다 [파일 이름, 변형 수]. dull은 벽 뒤에서 들리는 무딘 발소리.
const STEPS := {"concrete": ["step", 6], "metal": ["step_metal", 5], "dirt": ["step_dirt", 5],
	"snow": ["step_snow", 5], "wood": ["step_wood", 5], "dull": ["step_dull", 4]}
const IMPACTS := {"concrete": ["impact", 3], "metal": ["impact_metal", 3],
	"dirt": ["impact_dirt", 3], "snow": ["impact_snow", 3], "wood": ["impact_wood", 3]}
## 아군 발소리는 적보다 작게(적의 발소리를 가리지 않게), 걷는 발소리는 달릴 때보다 작게.
const ALLY_STEP_DB := -7.0
const WALK_STEP_DB := -7.0


## 변형 중 하나의 경로. count가 1이면 번호 없이 쓴다.
static func path(file: String, count: int, index: int) -> String:
	return SFX + (file if count <= 1 else "%s_%d" % [file, index % count + 1]) + ".ogg"


## 총소리의 경로. 첫 변형은 번호가 없다(무기 데이터의 shot_sound가 그 파일을 가리킨다).
static func shot_path(name: String, index: int) -> String:
	return SFX + "shot_" + (name if index == 0 else "%s_%d" % [name, index + 1]) + ".ogg"


## 표에 적힌 파일 모두. 미리 읽기(WorldSound.warm)와 테스트가 쓴다.
static func files() -> Array:
	var found: Array = []
	for name: String in SHOTS:
		for index in int(SHOTS[name]["near"]):
			found.append(shot_path(name, index))
		if not str(SHOTS[name]["tail"]).is_empty():
			found.append(SFX + str(SHOTS[name]["tail"]) + ".ogg")
	var rows: Array = STEPS.values() + IMPACTS.values()
	for name: String in FAR:
		rows.append([name, FAR[name]])
	for row: Dictionary in WORLD.values():
		rows.append([row["file"], row["count"]])
	for row: Array in rows:
		for index in int(row[1]):
			found.append(path(row[0], row[1], index))
	return found


## 무기 데이터가 쓰는 총소리 묶음의 이름(SHOTS의 열쇠).
static func shot_set(data: Resource) -> String:
	if data == null:
		return "rifle"
	if bool(data.get("suppressed")):
		return "quiet"
	var sound := data.get("shot_sound") as AudioStream
	if sound == null:
		return ""
	var found := sound.resource_path.get_file().get_basename().trim_prefix("shot_")
	return found if SHOTS.has(found) else "rifle"
