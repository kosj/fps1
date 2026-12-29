extends RefCounted
## 커스텀 규칙의 무기 제한. 고른 로드아웃을 이번 목숨에 실제로 들 로드아웃 코드로 바꾼다.
## 권총만 쓰는 규칙에서는 로드아웃에서 고른 보조 무기(P-9이나 RV-6)를 든다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const GunGame := preload("res://game/match/gun_game.gd")
const Participant := preload("res://game/net/participant.gd")
const KINDS := {
	"rifle": 0, "smg": 1, "shotgun": 2, "sniper": 3, "pistol": 4, "knife": 5, "dmr": 6, "lmg": 7,
}


## entry는 참가자 기록(건 게임의 단계를 읽는다), wanted는 고른 로드아웃 코드.
## 같은 종류를 골라 두었으면 부착물까지 그대로 쓰고, 아니면 부착물 없는 정해진 무기를 준다.
static func code_for(rules, entry: Participant, wanted: int) -> int:
	if rules.mode == "gun":
		return GunGame.code(entry.tier)
	var pool := str(rules.custom.value("weapons"))
	if pool == "random":
		return Attachments.pack(Armory.PRIMARIES.pick_random(), randi() % Attachments.BUILD_COUNT)
	if not KINDS.has(pool):
		return wanted
	if pool == "pistol":
		return Armory.sidearm_of(Attachments.build_of(wanted))
	var id := int(KINDS[pool])
	return wanted if Attachments.primary_of(wanted) == id else id
