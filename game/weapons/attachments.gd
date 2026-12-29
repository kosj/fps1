extends RefCounted
## 총기 부착물(Call of Duty 건스미스를 줄인 것). 주무기마다 부착물 네 칸과 함께 들 보조 무기를 고른다.
## - 조준경: 가늠자(기본) / 레드 닷 / 홀로그래픽. 조준점이 깔끔하고 살짝 더 당겨 보이지만
##   정조준이 조금 느려진다. 저격총은 붙박이 조준경이라 고를 수 없다.
## - 총구: 없음 / 소음기(쏴도 적 미니맵에 안 뜨고 소리가 작다. 사거리가 줄고 정조준이 느려진다) /
##   보정기(위로 튀는 반동이 준다. 좌우로는 조금 더 튀고, 앞이 무거워 겨눈 채 걷기가 느려진다).
## - 탄창: 기본 / 확장(탄이 1/3 많다. 재장전과 정조준이 느려진다).
## - 개머리판: 기본 / 무거운 것(반동과 저격총의 흔들림이 준다. 달리다 쏘기와 겨눈 채 걷기가 느려진다) /
##   가벼운 것(달리다 바로 쏘고 겨눈 채 빨리 걷는다. 반동이 세지고 지향 사격이 퍼진다).
## - 보조 무기: P-9(빠르게 꺼내는 권총) / RV-6(두 발에 쓰러뜨리지만 느리게 꺼내는 리볼버). 무기의 능력치는
##   바꾸지 않는다. 같은 코드에 실어 저장, 잠금, 전송을 부착물과 똑같이 한다.
## 정조준이 늦어지는 양은 총의 정조준 시간에 대한 비율이라, 무거운 총일수록 크게 늦어진다. 다 달면 거의
## 절반이 더 걸리므로 다 다는 것이 늘 좋지는 않다(건스미스의 주고받기).
##
## 다섯 칸은 정수 하나(빌드 코드: 조준경 + 총구 × 3 + 탄창 × 9 + 보조 무기 × 18 + 개머리판 × 36, 0~107)로
## 주고받고, 네트워크에서는 주무기 번호와 장비·킬스트릭의 선택(game/match/field_kit.gd)까지 합친 로드아웃
## 코드(주무기 + 빌드 × 16 + 장비 × 1728)를 쓴다. 새 칸은 늘 윗자리에 더하므로 예전에 저장한 빌드와 코드는
## 그대로 읽힌다. 빌드와 장비가 0이면 로드아웃 코드가 주무기 번호와 같다.
## 능력치는 서버와 클라이언트가 같은 함수(apply)로 바꾸므로 서버가 판정을 정한다.

const Settings := preload("res://game/core/settings.gd")
const FieldKit := preload("res://game/match/field_kit.gd")
const OPTICS := ["IRON SIGHTS", "RED DOT", "HOLOGRAPHIC"]
const MUZZLES := ["NONE", "SUPPRESSOR", "COMPENSATOR"]
const MAGAZINES := ["STANDARD", "EXTENDED"]
const SIDEARMS := ["P-9", "RV-6"]
const STOCKS := ["FIXED STOCK", "HEAVY STOCK", "LIGHT STOCK"]
## 카드에 붙일 짧은 이름(기본값은 안 쓴다).
const SHORT := {
	"RED DOT": "RED DOT", "HOLOGRAPHIC": "HOLO", "SUPPRESSOR": "SUPPRESSOR",
	"COMPENSATOR": "COMP", "EXTENDED": "EXT. MAG",
	"FIXED STOCK": "FIXED", "HEAVY STOCK": "HEAVY", "LIGHT STOCK": "LIGHT",
}
## 건스미스 화면의 설명(좋은 점 · 나쁜 점).
const NOTES := {
	"IRON SIGHTS": "Clear view, fastest aim",
	"RED DOT": "Clean dot, slight zoom  ·  slower aim",
	"HOLOGRAPHIC": "Ring reticle, more zoom  ·  slower aim",
	"NONE": "Loud, shows you on the enemy minimap",
	"SUPPRESSOR": "Off the enemy minimap, quiet  ·  a quarter less range, slower aim",
	"COMPENSATOR": "A third less climb  ·  a little more side kick, slower aimed steps",
	"STANDARD": "Fast reload",
	"EXTENDED": "A third more ammo  ·  slower reload and aim",
	"P-9": "12 rounds, the fastest swap",
	"RV-6": "Two hits up close  ·  six rounds, slower swap, hard kick",
	"FIXED STOCK": "Nothing gained, nothing lost",
	"HEAVY STOCK": "Steadier: a fifth less kick  ·  slow to fire after a sprint, slower aimed steps",
	"LIGHT STOCK": "Fires soon after a sprint, quick aimed steps  ·  more kick, wider hip fire",
}
const SLOT_NAMES := ["OPTIC", "MUZZLE", "MAGAZINE", "SIDEARM", "STOCK"]
const SLOT_COUNTS := [3, 3, 2, 2, 3]
const SIDEARM_SLOT := 3
const STOCK_SLOT := 4
## 남에게도 보이는 부착물(조준경, 총구, 탄창)만의 빌드 코드 수, 보조 무기까지 더한 수, 개머리판까지 다 더한 수.
const PARTS_COUNT := 18
const STOCK_SPAN := 36
const BUILD_COUNT := 108
## 로드아웃 코드에서 주무기 번호가 차지하는 자리(16 = 4비트).
const PRIMARY_SPAN := 16
## 장비의 선택(field_kit.gd)이 시작하는 자리와, 로드아웃 코드의 수.
const KIT_SPAN := PRIMARY_SPAN * BUILD_COUNT
const CODE_COUNT := KIT_SPAN * FieldKit.COUNT

const NO_OPTIC := 0
const RED_DOT := 1
const HOLO := 2
const SUPPRESSOR := 1
const COMPENSATOR := 2
const HEAVY_STOCK := 1
const LIGHT_STOCK := 2

## 조준경: 정조준 시간을 이 비율만큼 늘리고, 정조준 시야각에 곱한다.
const OPTIC_ADS_COST := [0.0, 0.16, 0.22]
const OPTIC_ZOOM := [1.0, 0.95, 0.9]
## 소음기: 피해가 줄기 시작하는 거리와 최소 피해 거리에 곱한다.
const SUPPRESSOR_RANGE := 0.75
const MUZZLE_ADS_COST := [0.0, 0.18, 0.04]
## 보정기: 반동 패턴의 좌우와 상승에 곱하고, 정조준한 채 걷는 속도에 곱한다.
const COMPENSATOR_RECOIL := Vector2(1.15, 0.65)
const COMPENSATOR_ADS_MOVE := 0.88
## 확장 탄창: 탄 수 × 4/3(반올림), 재장전 시간에 곱하고, 정조준 시간을 이 비율만큼 늘린다.
const EXTENDED_RATIO := 4.0 / 3.0
const EXTENDED_RELOAD := 1.15
const EXTENDED_ADS_COST := 0.12
## 개머리판(기본, 무거운 것, 가벼운 것): 반동 패턴, 달리다 쏠 수 있을 때까지의 시간, 겨눈 채 걷는 속도,
## 지향 사격의 퍼짐, 겨눈 채 흔들리는 정도(저격총)에 곱한다.
const STOCK_RECOIL := [1.0, 0.8, 1.15]
const STOCK_SPRINT := [1.0, 1.35, 0.6]
const STOCK_ADS_MOVE := [1.0, 0.88, 1.15]
const STOCK_HIP := [1.0, 1.0, 1.25]
const STOCK_PELLETS := [1.0, 1.0, 1.12]
const STOCK_SWAY := [1.0, 0.6, 1.4]
## 고른 부착물을 저장하는 설정 이름(주무기마다). game/core/settings.gd와 같은 "섹션/이름" 형식.
const SETTING := "loadout/build_%d"

## 무기 번호와 빌드 코드로 만든 사본. 리스폰마다 새로 만들지 않는다.
static var _cache := {}


static func build_code(optic: int, muzzle: int, magazine: int, sidearm := 0, stock := 0) -> int:
	return (
		clampi(optic, 0, SLOT_COUNTS[0] - 1)
		+ clampi(muzzle, 0, SLOT_COUNTS[1] - 1) * 3
		+ clampi(magazine, 0, SLOT_COUNTS[2] - 1) * 9
		+ clampi(sidearm, 0, SLOT_COUNTS[3] - 1) * PARTS_COUNT
		+ clampi(stock, 0, SLOT_COUNTS[4] - 1) * STOCK_SPAN
	)


## parts가 돌려주는 목록으로 만든 빌드 코드.
static func code_of(chosen: Array) -> int:
	return build_code(chosen[0], chosen[1], chosen[2], chosen[3], chosen[4])


## 빌드 코드 → [조준경, 총구, 탄창, 보조 무기, 개머리판]. 범위 밖이면 기본(모두 0).
static func parts(build: int) -> Array:
	if build < 0 or build >= BUILD_COUNT:
		build = 0
	return [
		build % 3, build / 3 % 3, build / 9 % 2, build / PARTS_COUNT % 2, build / STOCK_SPAN]


## 한 칸만 바꾼 빌드 코드.
static func with_part(build: int, slot: int, choice: int) -> int:
	var chosen := parts(build)
	chosen[slot] = choice
	return code_of(chosen)


static func pack(primary: int, build: int, kit := 0) -> int:
	if build < 0 or build >= BUILD_COUNT:
		build = 0
	return primary + build * PRIMARY_SPAN + FieldKit.valid(kit) * KIT_SPAN


## 로드아웃 코드의 주무기 번호. 범위 밖 코드는 -1(받는 쪽이 기본 주무기로 바꾼다).
static func primary_of(code: int) -> int:
	return code % PRIMARY_SPAN if code >= 0 and code < CODE_COUNT else -1


static func build_of(code: int) -> int:
	return code / PRIMARY_SPAN % BUILD_COUNT if code >= 0 and code < CODE_COUNT else 0


## 로드아웃 코드에 실린 장비와 킬스트릭의 선택(game/match/field_kit.gd).
static func kit_of(code: int) -> int:
	return code / KIT_SPAN if code >= 0 and code < CODE_COUNT else 0


## 총과 부착물은 그대로 두고 장비의 선택만 바꾼 로드아웃 코드.
static func with_kit(code: int, kit: int) -> int:
	return code % KIT_SPAN + FieldKit.valid(kit) * KIT_SPAN if code >= 0 else code


## 이 무기에 고를 수 있는 선택지 수. 권총과 칼은 부착물이 없다. 붙박이 조준경(정조준하면 모델을 숨기는 총)은 조준경이 없다.
static func choices(data: Resource, slot: int) -> int:
	if not bool(data.get("takes_attachments")):
		return 1
	if slot == 0 and bool(data.get("hide_when_aimed")):
		return 1
	return SLOT_COUNTS[slot]


## 고를 수 없는 부착물은 기본으로 되돌린 빌드 코드.
static func allowed(data: Resource, build: int) -> int:
	var chosen := parts(build)
	for slot in chosen.size():
		if int(chosen[slot]) >= choices(data, slot):
			chosen[slot] = 0
	return code_of(chosen)


## 부착물을 단 무기 데이터. 빌드 0이면 원래 데이터를 그대로 돌려준다.
## 사본의 base는 원래 데이터(무기 번호를 찾을 때 쓴다).
static func apply(data: Resource, build: int) -> Resource:
	var chosen := parts(allowed(data, build))
	# 보조 무기는 이 무기의 능력치와 상관없다.
	chosen[SIDEARM_SLOT] = 0
	build = code_of(chosen)
	if build == 0:
		return data
	var key := "%s:%d" % [data.resource_path, build]
	if _cache.has(key):
		return _cache[key]
	var made: Resource = data.duplicate()
	var optic := int(chosen[0])
	var muzzle := int(chosen[1])
	var extended := int(chosen[2]) == 1
	made.set("base", data)
	made.set("build", build % PARTS_COUNT)
	made.set("optic", optic)
	made.set("muzzle", muzzle)
	made.set("extended_mag", extended)
	made.set("suppressed", muzzle == SUPPRESSOR)
	var ads_cost: float = 1.0 + OPTIC_ADS_COST[optic] + MUZZLE_ADS_COST[muzzle]
	made.set("ads_fov", float(data.get("ads_fov")) * float(OPTIC_ZOOM[optic]))
	if optic != NO_OPTIC:
		made.set("sight_height", optic_center(data, optic))
		made.set("aim_tilt", 0.0)
	if muzzle == SUPPRESSOR:
		made.set("falloff_start", float(data.get("falloff_start")) * SUPPRESSOR_RANGE)
		made.set("falloff_end", float(data.get("falloff_end")) * SUPPRESSOR_RANGE)
	elif muzzle == COMPENSATOR:
		_scale_recoil(made, COMPENSATOR_RECOIL)
		made.set("ads_move_scale", float(data.get("ads_move_scale")) * COMPENSATOR_ADS_MOVE)
	if extended:
		made.set("magazine_size", extended_size(int(data.get("magazine_size"))))
		made.set("reload_time", float(data.get("reload_time")) * EXTENDED_RELOAD)
		ads_cost += EXTENDED_ADS_COST
	made.set("ads_time", float(data.get("ads_time")) * ads_cost)
	if int(chosen[STOCK_SLOT]) > 0:
		_fit_stock(made, int(chosen[STOCK_SLOT]))
	_cache[key] = made
	return made


static func _fit_stock(made: Resource, stock: int) -> void:
	_scale_recoil(made, Vector2.ONE * float(STOCK_RECOIL[stock]))
	for change: Array in [
		["sprint_out", STOCK_SPRINT], ["ads_move_scale", STOCK_ADS_MOVE],
		["hip_spread_deg", STOCK_HIP],
		["hip_bloom_deg", STOCK_HIP], ["pellet_spread_deg", STOCK_PELLETS], ["sway_deg", STOCK_SWAY],
	]:
		made.set(change[0], float(made.get(change[0])) * float(change[1][stock]))


static func _scale_recoil(made: Resource, by: Vector2) -> void:
	var pattern := PackedVector2Array()
	for kick: Vector2 in made.get("recoil_pattern"):
		pattern.append(kick * by)
	made.set("recoil_pattern", pattern)


static func extended_size(size: int) -> int:
	return roundi(size * EXTENDED_RATIO)


## 조준경 조준점의 높이(총열 축 기준, m). 창 아래 끝이 가늠자 위에 오도록 올려 둔다
## (가늠자가 창을 가리지 않는다. 정조준하면 총이 그만큼 아래로 내려가 앞이 더 잘 보인다).
static func optic_center(data: Resource, optic: int) -> float:
	var raise := 0.02 if optic == RED_DOT else 0.022
	return float(data.get("optic_base")) + raise


## 카드에 보여 줄 짧은 부착물 목록. 아무것도 없으면 빈 문자열.
static func summary(build: int) -> String:
	var chosen := parts(build)
	var names := PackedStringArray()
	for slot in chosen.size():
		if int(chosen[slot]) > 0:
			var full := choice_name(slot, int(chosen[slot]))
			names.append(str(SHORT.get(full, full)))
	return "  ·  ".join(names)


static func choice_name(slot: int, choice: int) -> String:
	return str([OPTICS, MUZZLES, MAGAZINES, SIDEARMS, STOCKS][slot][choice])


static func note(slot: int, choice: int) -> String:
	return str(NOTES.get(choice_name(slot, choice), ""))


static func saved_build(primary: int) -> int:
	return int(Settings.read(SETTING % primary, 0))


static func save_build(primary: int, build: int) -> void:
	Settings.write(SETTING % primary, build)


## 저장된 부착물과 장비를 더한 로드아웃 코드.
static func saved_code(primary: int) -> int:
	return pack(primary, saved_build(primary), FieldKit.saved())
