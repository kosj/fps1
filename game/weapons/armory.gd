extends RefCounted
## 무기 목록과 로드아웃(주무기 하나 + 보조 무기 하나). 칼은 커스텀 게임(건 게임, 칼만)에서만 든다.
## 무기 번호(id)는 네트워크로 주고받고 설정에 저장하므로 순서를 바꾸지 말고 뒤에만 붙인다.

const Attachments := preload("res://game/weapons/attachments.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const WEAPONS := [
	preload("res://game/weapons/data/rifle_vk7.tres"),
	preload("res://game/weapons/data/smg_kestrel.tres"),
	preload("res://game/weapons/data/shotgun_m90.tres"),
	preload("res://game/weapons/data/sniper_lr12.tres"),
	preload("res://game/weapons/data/pistol_p9.tres"),
	preload("res://game/weapons/data/knife_k7.tres"),
	preload("res://game/weapons/data/dmr_dr8.tres"),
	preload("res://game/weapons/data/lmg_l75.tres"),
	preload("res://game/weapons/data/revolver_rv6.tres"),
]
## 선택 화면의 아이콘(옆모습). tools/asset_pipeline/build_weapons.py --icons로 만든다.
const ICONS := [
	preload("res://game/ui/icons/rifle_vk7.png"),
	preload("res://game/ui/icons/smg_kestrel.png"),
	preload("res://game/ui/icons/shotgun_m90.png"),
	preload("res://game/ui/icons/sniper_lr12.png"),
	preload("res://game/ui/icons/pistol_p9.png"),
	preload("res://game/ui/icons/knife_k7.png"),
	preload("res://game/ui/icons/dmr_dr8.png"),
	preload("res://game/ui/icons/lmg_l75.png"),
	preload("res://game/ui/icons/revolver_rv6.png"),
]
const ROLES := [
	"Assault rifle", "Submachine gun", "Shotgun", "Sniper rifle", "Pistol", "Knife",
	"Marksman rifle", "Light machine gun", "Revolver",
]
## 고를 수 있는 주무기(선택 화면의 차례이기도 하다).
const PRIMARIES := [0, 1, 2, 7, 6, 3]
const SIDEARM := 4
## 고를 수 있는 보조 무기(부착물 표의 SIDEARM 칸과 같은 차례, attachments.gd).
const SIDEARMS := [SIDEARM, 8]
const KNIFE := 5
const DEFAULT_PRIMARY := 0
## 능력치 막대의 최댓값. 피해는 한 발(산탄은 전부 맞혔을 때), 연사는 분당 발수,
## 사거리는 피해가 줄기 시작하는 거리(m), 조작은 정조준에 걸리는 시간(초, 짧을수록 좋다).
const MAX_SHOT_DAMAGE := 100.0
const MAX_RPM := 950.0
const MAX_RANGE := 70.0
const SLOWEST_ADS := 0.55
## 반동 막대가 바닥이 되는 세기(정조준 중 1초에 튀는 도). 손으로 넘기는 총은 한 발의 튐으로 잰다.
const WILDEST_CLIMB := 9.0
const SIDE_WEIGHT := 0.5
## 움직임 막대의 바닥과 끝(_pace).
const SLOWEST_PACE := 0.5
const FASTEST_PACE := 1.0


static func is_primary(id: int) -> bool:
	return PRIMARIES.has(id)


## 잘못된 번호면 기본 주무기로 바꾼다. 네트워크와 설정에서 온 값은 이걸 거쳐 쓴다.
static func valid_primary(id: int) -> int:
	return id if is_primary(id) else DEFAULT_PRIMARY


## 무기 칸 0에 들 수 있는 번호. 커스텀 게임에서는 보조 무기와 칼도 된다(그때는 그것 하나만 든다).
static func valid_main(id: int) -> int:
	return id if id in SIDEARMS or id == KNIFE else valid_primary(id)


## 로드아웃의 무기 데이터: [주무기, 보조 무기]. 무기 칸 0이 주무기, 1이 보조 무기다. 보조 무기나 칼이면 그것뿐.
## build는 주무기의 부착물과 보조 무기(game/weapons/attachments.gd의 빌드 코드).
static func loadout(primary: int, build := 0) -> Array:
	if primary in SIDEARMS or primary == KNIFE:
		return [WEAPONS[primary]]
	return [
		Attachments.apply(WEAPONS[valid_primary(primary)], build), WEAPONS[sidearm_of(build)]]


## 빌드 코드가 고른 보조 무기의 번호.
static func sidearm_of(build: int) -> int:
	return SIDEARMS[int(Attachments.parts(build)[Attachments.SIDEARM_SLOT])]


## 무기 번호. 부착물을 단 사본이면 원래 데이터의 번호.
static func id_of(data: Resource) -> int:
	if data != null and data.get("base") != null:
		data = data.get("base")
	return WEAPONS.find(data)


static func title(id: int) -> String:
	return str(WEAPONS[id].get("display_name"))


## 선택 화면에 보여 줄 능력치(0~1): [피해, 연사, 사거리, 조작, 반동 제어, 움직임]. build는 부착물.
static func stats(id: int, build := 0) -> Array:
	var data: Resource = Attachments.apply(WEAPONS[id], build)
	var shot := float(data.get("damage")) * int(data.get("pellets"))
	var rpm := 60.0 / float(data.get("fire_interval"))
	var reach := float(data.get("falloff_start"))
	var handling := 1.0 - float(data.get("ads_time")) / SLOWEST_ADS
	return [
		clampf(shot / MAX_SHOT_DAMAGE, 0.05, 1.0),
		clampf(rpm / MAX_RPM, 0.05, 1.0),
		clampf(reach / MAX_RANGE, 0.05, 1.0),
		clampf(handling, 0.05, 1.0),
		clampf(1.0 - _climb(data) / WILDEST_CLIMB, 0.05, 1.0),
		clampf((_pace(data) - SLOWEST_PACE) / (FASTEST_PACE - SLOWEST_PACE), 0.05, 1.0),
	]


## 걷는 빠르기와 겨눈 채 걷는 빠르기의 가운데(맨손으로 걷기를 1로).
static func _pace(data: Resource) -> float:
	return float(data.get("move_scale")) * (1.0 + float(data.get("ads_move_scale"))) * 0.5


## 정조준하고 1초 동안 쏘면 튀는 각도(도). 옆으로 튀는 것은 SIDE_WEIGHT만큼 센다. 느린 총은 첫 발의 튐.
static func _climb(data: Resource) -> float:
	var pattern: PackedVector2Array = data.get("recoil_pattern")
	if pattern.is_empty():
		return 0.0
	var shots := clampi(ceili(1.0 / float(data.get("fire_interval"))), 1, 12)
	var sum := 0.0
	for index in shots:
		var kick: Vector2 = WeaponState.kick_at(data, index)
		sum += absf(kick.y) + absf(kick.x) * SIDE_WEIGHT
	return sum * float(data.get("ads_recoil_scale"))
