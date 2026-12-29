extends RefCounted
## 봇이 드는 총을 나눠 준다. 판마다 섞기 때문에 같은 이름의 봇이 늘 같은 총을 들지 않는다.
## - 주무기 여섯을 섞은 주머니에서 차례로 꺼내고, 다 꺼내야 다시 섞는다. 주머니는 판이 바뀌어도 이어지므로
##   3 대 3이면 두 판, 6 대 6이면 한 판 안에 여섯이 모두 나온다.
## - 두 팀의 같은 차례 봇은 같은 총을 받는다. 어느 팀도 총 때문에 유리하지 않다.
## - 넓은 맵에서는 붙어야 이기는 총(산탄총)을 주머니에 한 번 걸러 넣는다.
## - 부착물과 장비, 킬스트릭은 저마다 아무렇게나 고른다(서로 다른 연막탄과 폭격을 만나게 된다).
## - 저마다 두 벌을 받는다. 킬 없이 DRY_LIVES번 쓰러지면 다시 나올 때 다른 한 벌로 바꾼다(사람도 그렇게 한다).
##   저격총과 산탄총은 맞는 거리가 좁아, 자리가 안 맞으면 한 번 만에 바꾼다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Authority := preload("res://game/net/authority.gd")
const FieldKit := preload("res://game/match/field_kit.gd")
const WeaponSense := preload("res://game/bots/weapon_sense.gd")
const Participant := preload("res://game/net/participant.gd")
const DRY_LIVES := 2
## 무기를 스스로 고르는 방식(다른 방식은 규칙이 무기를 정한다).
const FREE_MODES := ["tdm", "dom", "kc", "hp", "ffa", "elim", "bomb"]

var _rng := RandomNumberGenerator.new()
var _bag: Array = []
## 지금까지 채운 주머니의 수.
var _bags := 0


## p_seed가 비어 있으면 켤 때마다 다르다(--seed로 같은 경기를 되풀이할 수 있다).
func _init(p_seed := "") -> void:
	if p_seed.is_empty():
		_rng.randomize()
	else:
		_rng.seed = hash(p_seed)


## 봇마다 두 벌을 나눠 준다. fresh면 모두 새로(새 판), 아니면 아직 못 받은 봇만(판 중간에 들어온 봇).
## wide는 넓은 맵인지.
func deal(peers: Dictionary[int, Participant], rules, wide: bool, fresh: bool) -> void:
	var rows := _rows(peers, rules.is_solo(), fresh)
	var taken: Array = []
	for row: Array in rows:
		var gun := _draw(taken, wide)
		taken.append(gun)
		for id: int in row:
			var entry: Participant = peers[id]
			entry.kit = [_dress(gun), _dress(_second(gun, wide))]
			_count_from(entry)
			Authority.choose_primary(entry, entry.kit[0], rules)


## 다시 나오기 직전에 부른다. 지금 총으로 킬 없이 거듭 쓰러졌으면 다른 한 벌로 바꾼다.
func reconsider(entry: Participant, rules) -> void:
	if entry.kit.is_empty() or not rules.mode in FREE_MODES:
		return
	if entry.kills != entry.kit_kills:
		_count_from(entry)
	elif entry.deaths - entry.kit_deaths >= _patience(entry.kit[0]):
		entry.kit.reverse()
		_count_from(entry)
		Authority.choose_primary(entry, entry.kit[0], rules)


## 같은 총을 받을 봇끼리 묶은 줄들. 두 팀이면 같은 차례끼리, 개인전이면 한 명씩.
static func _rows(peers: Dictionary[int, Participant], solo: bool, fresh: bool) -> Array:
	var teams := {}
	for id: int in peers:
		if peers[id].bot == null or not fresh and not peers[id].kit.is_empty():
			continue
		var side := 0 if solo else peers[id].team
		if not teams.has(side):
			teams[side] = []
		teams[side].append(id)
	var rows: Array = []
	for side: int in teams:
		for index in (teams[side] as Array).size():
			if solo or index >= rows.size():
				rows.append([])
			rows[index].append(teams[side][index])
	return rows


## 주머니에서 하나. 이번 판에 이미 나온 총은 되도록 나중에 나오게 한다.
func _draw(taken: Array, wide: bool) -> int:
	if _bag.is_empty():
		_bags += 1
		var guns: Array = Armory.PRIMARIES.filter(func(id: int) -> bool:
			return not wide or _bags % 2 == 1 or not _wants_close(id))
		for index in range(guns.size() - 1, 0, -1):
			var other := _rng.randi_range(0, index)
			var held: int = guns[index]
			guns[index] = guns[other]
			guns[other] = held
		_bag = guns.filter(func(id: int) -> bool: return taken.has(id))
		_bag.append_array(guns.filter(func(id: int) -> bool: return not taken.has(id)))
	return _bag.pop_back()


## 두 번째 벌: 첫 총과 다른 거리에 맞는 총. 넓은 맵이면 산탄총은 뺀다.
func _second(first: int, wide: bool) -> int:
	var choices: Array = Armory.PRIMARIES.filter(func(id: int) -> bool:
		return id != first and not (wide and _wants_close(id)))
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _dress(id: int) -> int:
	return Attachments.pack(id, _rng.randi_range(0, Attachments.BUILD_COUNT - 1),
		_rng.randi_range(0, FieldKit.COUNT - 1))


static func _count_from(entry: Participant) -> void:
	entry.kit_kills = entry.kills
	entry.kit_deaths = entry.deaths


## 이 총으로 킬 없이 몇 번 쓰러지면 바꿀지.
static func _patience(code: int) -> int:
	var sense := WeaponSense.of(Armory.WEAPONS[Attachments.primary_of(code)])
	return 1 if sense.wants_close() or sense.style == WeaponSense.Style.SCOPE else DRY_LIVES


static func _wants_close(id: int) -> bool:
	return WeaponSense.of(Armory.WEAPONS[id]).wants_close()
