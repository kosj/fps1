extends RefCounted
## 소리 표: 어떤 일에 어떤 파일을 얼마나 크게 낼지. 값만 둔다(트는 일은 world_sound.gd,
## player_audio.gd, remote_audio.gd, ui_sound.gd). tools/audio/check_levels.py가 이 파일을 읽어 음량을 잰다.
##
## 크기는 듣는 자리에서 잰 값으로 맞췄다(K 가중, 400 ms 가운데 가장 큰 값, tools/audio/capture.gd):
##   아나운서 -17(싸움이 크면 -15), 폭발은 8 m -18, 40 m -27, 60 m -31, 내 돌격소총 연사 -21(한 발 -29),
##   킬 -23, 맞힘 -25, 10 m의 적 연사 -28(한 발 -35), 60 m의 한 발 -48, 발소리는 5 m -35, 15 m -48,
##   적의 핀·던지기·넘기는 5 m -35~-37, 맞은 사람의 신음은 5 m -33, 15 m -47, 우리 편의 말은 8 m -34,
##   소음기를 단 내 총은 한 발 -30~-36, 배경음 -45~-49. 총 셋과 폭발 둘이 겹친 싸움은 -15이고 봉우리는
##   -3 dBFS 언저리다. 작은 스피커 모드(mixer.gd)에서는 10 m의 발소리가 -35, 내 연사가 -21이다.
## 모든 값은 tools/audio/check_levels.py의 HEARD에 있고, 1~2 dB만 벗어나도 검사가 실패한다.
## 여러 소리가 겹쳐도 넘치지 않게 파일의 봉우리는 -1 dBTP 아래다.

const SFX := "res://game/audio/sfx/"
## 사람의 목소리(soldier_voice.gd). 음성과 함께 늦게 받는다. 파일은 <목소리>_<말>_<번호>.ogg이고, LINES는 말마다의
## 변형 수다.
const PEOPLE := "res://game/audio/voice/people/"
const VOICES := ["a", "b", "c"]
const LINES := {"hurt": 3, "death": 3, "reload": 2, "grenade": 1, "down": 2}

## 총마다: near(가까운 소리의 변형 수), back(등 뒤에서 나는 변형 수), far(먼 소리), tail(바깥에서 쏜 뒤의
## 울림), room(지붕 아래의 울림), own(내 총의 dB), db(다른 사람 총의 dB), far_db, tail_db,
## room_db(총소리에 견준 울림의 dB). 연발총의 tail은 연사가 끝난 뒤, 나머지는 쏠 때마다 난다(player_audio.gd).
## 어느 총이든 멀수록 작아져야 거리를 귀로 안다. 바꾸면 tools/audio/check_levels.py로 확인한다.
const SHOTS := {
	"rifle": {"near": 4, "back": 2, "far": "far_rifle", "tail": "tail_auto", "room": "room_rifle",
		"own": -8.6, "db": -13.4, "far_db": -22.2, "tail_db": -20.0, "room_db": 2.0},
	"smg": {"near": 4, "back": 2, "far": "far_smg", "tail": "tail_smg", "room": "room_light",
		"own": -8.9, "db": -13.2, "far_db": -21.7, "tail_db": -22.0, "room_db": 3.0},
	"lmg": {"near": 4, "back": 2, "far": "far_lmg", "tail": "tail_heavy", "room": "room_heavy",
		"own": -6.5, "db": -11.5, "far_db": -21.2, "tail_db": -20.0, "room_db": -5.0},
	"dmr": {"near": 3, "back": 2, "far": "far_dmr", "tail": "tail_dmr", "room": "room_rifle",
		"own": -5.0, "db": -11.4, "far_db": -20.0, "tail_db": -15.0, "room_db": 0.0},
	"pistol": {"near": 3, "back": 2, "far": "far_pistol", "tail": "tail_pistol", "room": "room_light",
		"own": -5.0, "db": -11.0, "far_db": -20.2, "tail_db": -14.0, "room_db": 2.0},
	"revolver": {"near": 3, "back": 2, "far": "far_revolver", "tail": "tail_pistol",
		"room": "room_light", "own": -5.0, "db": -11.0, "far_db": -18.7, "tail_db": -12.0,
		"room_db": 1.0},
	"shotgun": {"near": 3, "back": 2, "far": "far_shotgun", "tail": "tail_shotgun",
		"room": "room_heavy", "own": -4.0, "db": -11.0, "far_db": -20.2, "tail_db": -16.0,
		"room_db": -0.5},
	"sniper": {"near": 3, "back": 2, "far": "far_sniper", "tail": "tail_sniper", "room": "room_heavy",
		"own": -4.5, "db": -11.0, "far_db": -19.2, "tail_db": -12.0, "room_db": -3.0},
	"quiet_light": {"near": 3, "back": 0, "far": "", "tail": "tail_smg", "room": "room_light",
		"own": -13.0, "db": -4.0, "tail_db": -33.0, "room_db": -2.0},
	"quiet_rifle": {"near": 3, "back": 0, "far": "", "tail": "tail_auto", "room": "room_rifle",
		"own": -13.0, "db": -4.0, "tail_db": -31.0, "room_db": -3.0},
	"quiet_heavy": {"near": 3, "back": 0, "far": "", "tail": "tail_dmr", "room": "room_heavy",
		"own": -13.0, "db": -4.0, "tail_db": -29.0, "room_db": -6.0},
}
## 소음기를 단 총: GEAR의 열쇠 → [SHOTS의 묶음, 내 총에 더할 dB, 다른 사람 총에 더할 dB, 높낮이]. 같은 묶음을 쓰는
## 총도 큰 총일수록 크고 낮다. 적에게 들리는 거리(QUIET_RANGE)는 모두 같다.
const QUIET := {
	"smg": ["quiet_light", -1.0, -0.5, 1.0], "pistol": ["quiet_light", 0.0, 0.0, 0.92],
	"revolver": ["quiet_light", 1.0, 0.5, 0.86], "rifle": ["quiet_rifle", 0.0, 0.0, 1.0],
	"lmg": ["quiet_rifle", 2.0, 1.0, 0.9], "dmr": ["quiet_heavy", 3.0, 1.0, 1.06],
	"shotgun": ["quiet_heavy", 4.5, 1.5, 0.95], "sniper": ["quiet_heavy", 6.0, 2.0, 0.84],
}
## 먼 소리 묶음의 변형 수.
const FAR := {"far_rifle": 3, "far_smg": 2, "far_lmg": 3, "far_dmr": 3, "far_sniper": 3,
	"far_shotgun": 2, "far_pistol": 2, "far_revolver": 2}
## 총소리의 거리: unit(이 거리에서 db 그대로), max(이보다 멀면 안 들림), cap(가까워도 이보다 크지
## 않음), ease(거리가 두 배가 될 때 되돌려 주는 dB. 멀리서도 방향을 잡을 수 있게 덜 줄인다).
const SHOT_RANGE := {"unit": 14.0, "max": 120.0, "cap": -6.0, "ease": 3.0, "bus": "Weapons"}
const FAR_RANGE := {"unit": 40.0, "max": 240.0, "cap": -14.0, "ease": 2.0, "bus": "Weapons"}
const QUIET_RANGE := {"unit": 4.0, "max": 32.0, "cap": -5.0, "bus": "Weapons"}
## 이 거리(m) 사이에서 가까운 소리가 먼 소리로 서서히 바뀐다.
const CROSSFADE := Vector2(18.0, 38.0)
## 폭발도 그렇다. 벽이 가리면 그만큼(m) 더 멀리서 난 것처럼 무뎌진다. 웹에는 벽 뒤의 소리를 깎는 필터가 없어서
## 거의 먼 소리만 쓴다.
const BLAST_CROSSFADE := Vector2(25.0, 55.0)
const BLAST_WALL := 30.0
const BLAST_WALL_WEB := 46.0
## 변형이 둘 이상인 울림(tail, room)의 변형 수. 적지 않은 것은 하나다.
const ECHOES := {"tail_dmr": 2, "tail_pistol": 2, "tail_shotgun": 2, "tail_sniper": 2}
## 우리 편의 총소리는 적의 것보다 작다.
const ALLY_SHOT_DB := -4.0

## 총마다 손으로 다루는 소리: equip(꺼내 들 때)과 재장전 동작의 순간들(reload_cues.gd).
## 순간은 [파일, 파일 안에서 그 순간이 오는 때(초)]. 그만큼 먼저 틀어야 손이 닿을 때 소리가 난다.
## 뒤의 값은 tools/audio/make_gear.py의 hit와 같다.
const GEAR := {
	"rifle": {"equip": "equip", "out": ["rl_rifle_out", 0.0], "in": ["rl_rifle_in", 0.235],
		"rack": ["rl_rifle_rack", 0.0], "slam": ["rl_rifle_slam", 0.02]},
	"smg": {"equip": "equip_light", "out": ["rl_smg_out", 0.0], "in": ["rl_smg_in", 0.115],
		"rack": ["rl_smg_rack", 0.0], "slam": ["rl_smg_slam", 0.04]},
	"dmr": {"equip": "equip", "out": ["rl_dmr_out", 0.0], "in": ["rl_dmr_in", 0.18],
		"rack": ["rl_dmr_rack", 0.0], "slam": ["rl_dmr_slam", 0.02]},
	"pistol": {"equip": "equip_light", "out": ["rl_pistol_out", 0.0], "in": ["rl_pistol_in", 0.03],
		"slam": ["rl_pistol_slam", 0.02]},
	"revolver": {"equip": "equip_light", "open": ["revolver_open", 0.04],
		"in": ["revolver_load", 0.09], "close": ["revolver_close", 0.04]},
	"sniper": {"equip": "equip_heavy", "open": ["rl_sniper_open", 0.21],
		"out": ["rl_sniper_out", 0.0], "in": ["rl_sniper_in", 0.13], "close": ["rl_sniper_close", 0.0]},
	"lmg": {"equip": "equip_heavy", "open": ["rl_lmg_open", 0.02], "out": ["rl_lmg_out", 0.0],
		"in": ["rl_lmg_in", 0.035], "belt": ["rl_lmg_belt", 0.0], "close": ["rl_lmg_close", 0.02],
		"rack": ["rl_lmg_rack", 0.0], "slam": ["rl_lmg_slam", 0.0]},
	"shotgun": {"equip": "equip_heavy", "pump": ["pump", 0.0]},
	"knife": {"equip": "equip_knife"},
}
## 어느 총이나 같은 순간: 조끼에서 새 탄창을 꺼내는 소리, 손이 덮개로 돌아가는 소리, 산탄 한 발.
const HANDS := {"pouch": ["pouch", 0.0, 2], "grip": ["grip", 0.0, 1], "shell": ["shell_in", 0.0, 3]}
## 내 총이 뱉은 탄피가 떨어지는 소리: 바닥의 종류 → [파일, 변형 수]. 때와 높낮이는 casings.gd가 정한다.
const CASINGS := {
	"hard": ["casing_hard", 3], "wood": ["casing_wood", 2], "soft": ["casing_soft", 2]}

## 자리가 모자랄 때 남길 차례(voice_pool.gd). 큰 것이 이긴다.
const RANK_BLAST := 5
const RANK_BODY := 4
const RANK_SHOT := 3
const RANK_ALLY := 2
const RANK_FAR := 1
const RANK_SMALL := 0
## 맵에서 나는 소리: file과 count(뒤에 _1.._n이 붙는 변형 수, 1이면 그대로), db, unit, max, cap,
## wobble(높낮이 흔들림), pitch, bus, rank(적지 않으면 RANK_BODY: 적의 몸에서 나는 소리), far(먼 소리의 [이름, 변형 수]).
## file이 빈 줄은 소리를 부르는 쪽이 고른다(총마다 다르다).
const WORLD := {
	"explosion": {"file": "explosion", "count": 3, "db": 4.0, "unit": 20.0, "max": 160.0,
		"cap": 4.0, "wobble": 0.04, "bus": "Blast", "rank": RANK_BLAST, "far": ["far_explosion", 2]},
	"flashbang": {"file": "flashbang", "count": 1, "db": 1.0, "unit": 18.0, "max": 130.0,
		"cap": 1.0, "wobble": 0.03, "bus": "Blast", "rank": RANK_BLAST},
	"airstrike": {"file": "explosion", "count": 3, "db": -1.0, "unit": 28.0, "max": 200.0,
		"cap": -1.0, "wobble": 0.08, "pitch": 0.86, "bus": "Blast", "rank": RANK_BLAST,
		"far": ["far_explosion", 2]},
	"bounce": {"file": "bounce", "count": 3, "db": -8.0, "unit": 5.0, "max": 40.0, "cap": -6.0,
		"wobble": 0.08},
	"near_miss": {"file": "near_miss", "count": 4, "db": -7.0, "unit": 4.0, "max": 40.0,
		"cap": -7.0, "wobble": 0.05, "rank": RANK_BLAST},
	"reload": {"file": "", "count": 0, "db": -9.0, "unit": 4.0, "max": 24.0, "cap": -8.0,
		"wobble": 0.03},
	"death": {"file": "fall", "count": 3, "db": -7.0, "unit": 5.0, "max": 35.0, "cap": -7.0,
		"wobble": 0.05},
	"swing": {"file": "throw", "count": 1, "db": -8.0, "unit": 4.0, "max": 20.0, "cap": -8.0,
		"wobble": 0.08},
	"slide": {"file": "slide", "count": 2, "db": -7.0, "unit": 5.0, "max": 30.0, "cap": -7.0,
		"wobble": 0.05},
	"land": {"file": "land", "count": 1, "db": -7.0, "unit": 5.0, "max": 30.0, "cap": -7.0,
		"wobble": 0.06},
	# 적이 무엇을 하려는지 알려 주는 작은 소리들. 모퉁이 하나 너머(15 m쯤)까지만 들린다.
	"pin": {"file": "pin", "count": 1, "db": -4.0, "unit": 4.0, "max": 22.0, "cap": -4.0,
		"wobble": 0.03},
	"throw": {"file": "throw", "count": 1, "db": -8.0, "unit": 4.0, "max": 20.0, "cap": -8.0,
		"wobble": 0.05},
	"vault": {"file": "vault", "count": 1, "db": -7.0, "unit": 4.0, "max": 24.0, "cap": -7.0,
		"wobble": 0.05},
	"jump": {"file": "vault", "count": 1, "db": -12.0, "unit": 4.0, "max": 20.0, "cap": -12.0,
		"wobble": 0.05, "pitch": 1.3},
	"equip": {"file": "", "count": 0, "db": -7.0, "unit": 4.0, "max": 20.0, "cap": -7.0,
		"wobble": 0.04, "rank": RANK_SMALL},
	"cycle": {"file": "", "count": 0, "db": -8.0, "unit": 4.0, "max": 24.0, "cap": -8.0,
		"wobble": 0.03},
	"flesh": {"file": "flesh", "count": 3, "db": -9.0, "unit": 5.0, "max": 25.0, "cap": -9.0,
		"wobble": 0.08, "rank": RANK_SMALL},
	# 사람의 목소리: 맞은 사람과 나의 신음과 비명, 우리 편이 외치는 말. 파일은 LINES에 있다.
	"cry": {"file": "", "count": 0, "db": -9.0, "unit": 5.0, "max": 30.0, "cap": -9.0,
		"wobble": 0.02, "rank": RANK_SHOT},
	"own_cry": {"file": "", "count": 0, "db": -15.0, "unit": 5.0, "max": 30.0, "cap": -15.0,
		"wobble": 0.02, "rank": RANK_SHOT},
	"call": {"file": "", "count": 0, "db": -8.0, "unit": 7.0, "max": 32.0, "cap": -9.0,
		"wobble": 0.01, "rank": RANK_ALLY},
	# 내 발치의 탄피. 내 총의 소리라 작은 스피커 모드에서도 발소리처럼 커지지 않는다.
	"casing": {"file": "", "count": 0, "db": -12.0, "unit": 2.0, "max": 12.0, "cap": -10.0,
		"wobble": 0.05, "bus": "Own", "rank": RANK_SMALL},
	# 연막탄, 폭탄 설치와 해체, 붙는 폭약.
	"smoke_pop": {"file": "smoke_pop", "count": 1, "db": -4.0, "unit": 8.0, "max": 60.0,
		"cap": -4.0, "wobble": 0.04, "rank": RANK_BLAST},
	"plant_beep": {"file": "plant_beep", "count": 1, "db": -6.0, "unit": 5.0, "max": 30.0,
		"cap": -6.0, "wobble": 0.0},
	"bomb_beep": {"file": "bomb_beep", "count": 1, "db": -4.0, "unit": 10.0, "max": 70.0,
		"cap": -4.0, "wobble": 0.0, "rank": RANK_BLAST},
	"sticky": {"file": "sticky", "count": 1, "db": -5.0, "unit": 5.0, "max": 30.0, "cap": -5.0,
		"wobble": 0.04},
}
## 한자리에서 계속 나는 소리: LoopPlayer.setup(WorldSound.stream(SFX + 이름 + ".ogg"), &"World", 0.05, 이 줄)로
## 만들어 place()로 놓고 start(db)로 튼다.
const LOOPS := {
	"smoke_hiss": {"db": -9.0, "unit": 6.0, "max": 40.0, "cap": -9.0, "panning": 1.5},
	"defuse_loop": {"db": -7.0, "unit": 5.0, "max": 30.0, "cap": -7.0, "panning": 1.5},
}
## 지붕 아래에서 터진 폭발에 얹는 울림: [파일, 폭발에 견준 dB, 높낮이].
const BLAST_ROOM := ["room_heavy", -12.0, 0.78]
## 발소리와 탄착음의 거리.
const STEP_RANGE := {"unit": 6.0, "max": 30.0, "cap": -9.0}
const IMPACT_RANGE := {"unit": 6.0, "max": 60.0, "cap": -9.0, "bus": "Weapons"}
const STEP_DB := -10.0
const IMPACT_DB := -11.0
## 표면마다 [파일 이름, 변형 수]. dull은 벽 뒤에서 들리는 무딘 발소리.
const STEPS := {"concrete": ["step", 6], "metal": ["step_metal", 5], "dirt": ["step_dirt", 5],
	"snow": ["step_snow", 5], "wood": ["step_wood", 5], "dull": ["step_dull", 4]}
## 등 뒤의 발소리(back_로 시작하는 파일)의 변형 수.
const BACK_STEPS := 3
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


## 사람 목소리의 경로. voice는 VOICES의 차례.
static func person_path(voice: int, line: String, index: int) -> String:
	return "%s%s_%s_%d.ogg" % [PEOPLE, VOICES[voice], line, index + 1]


## 등 뒤에서 나는 총소리의 경로.
static func back_path(name: String, index: int) -> String:
	return "%sback_shot_%s_%d.ogg" % [SFX, name, index + 1]


## 표에 적힌 파일 모두. 미리 읽기(WorldSound.warm)와 테스트가 쓴다.
static func files() -> Array:
	var found: Array = []
	for name: String in SHOTS:
		var row: Dictionary = SHOTS[name]
		for index in int(row["near"]):
			found.append(shot_path(name, index))
		for index in int(row["back"]):
			found.append(back_path(name, index))
		for key: String in ["tail", "room"]:
			for index in (0 if str(row[key]).is_empty() else int(ECHOES.get(row[key], 1))):
				var echo := path(row[key], ECHOES.get(row[key], 1), index)
				if not echo in found:
					found.append(echo)
	var rows: Array = STEPS.values() + IMPACTS.values() + LOOPS.keys().map(
		func(name: String) -> Array: return [name, 1])
	for name: String in FAR:
		rows.append([name, FAR[name]])
	for row: Dictionary in WORLD.values():
		rows.append([row["file"], row["count"]])
		rows.append(row.get("far", ["", 0]))
	for kind: String in STEPS:
		if kind != "dull":
			rows.append(["back_" + str(STEPS[kind][0]), BACK_STEPS])
	rows += CASINGS.values()
	for row: Array in HANDS.values():
		rows.append([row[0], row[2]])
	for gun: Dictionary in GEAR.values():
		for key: String in gun:
			rows.append([gun[key] if key == "equip" else gun[key][0], 1])
	for voice in VOICES.size():
		for line: String in LINES:
			for index in int(LINES[line]):
				found.append(person_path(voice, line, index))
	for row: Array in rows:
		for index in int(row[1]):
			var file := path(row[0], row[1], index)
			if not file in found:
				found.append(file)
	return found


## 무기 데이터가 쓰는 총소리 묶음의 이름(SHOTS의 열쇠). 소음기를 달면 quiet로 시작하는 것, 칼은 빈 글.
static func shot_set(data: Resource) -> String:
	if data == null:
		return "rifle"
	if data.get("shot_sound") == null:
		return ""
	return quiet(data)[0] if bool(data.get("suppressed")) else gun(data)


## 그 총에 소음기를 달았을 때의 QUIET 줄.
static func quiet(data: Resource) -> Array:
	return QUIET.get(gun(data), QUIET["rifle"])


## 손으로 다루는 소리의 이름(GEAR의 열쇠). 소음기와 상관없이 총마다 같다.
static func gun(data: Resource) -> String:
	var sound := data.get("shot_sound") as AudioStream if data != null else null
	if sound == null:
		return "knife" if data != null and bool(data.get("blade")) else "rifle"
	var found := sound.resource_path.get_file().get_basename().trim_prefix("shot_")
	return found if SHOTS.has(found) else "rifle"
