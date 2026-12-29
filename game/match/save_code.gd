extends RefCounted
## 성장 기록을 글자 한 줄로 옮긴다(CAREER의 BACKUP). 기록은 기기에만 있어서 브라우저의 데이터를 지우면
## 사라지므로, 이 코드를 적어 두거나 다른 기기에 붙여 넣는다. 경험치, 전적, 도전 과제, 이름, 고른 것(칭호,
## 명함, 장식, 위장, 부착물, 주무기)이 들어 있고, 소리나 조작 같은 설정은 넣지 않는다.
## 모양: "IY1-" + 검산 여덟 자 + "-" + 내용(사전을 바이트로 바꿔 압축한 base64, 주소에 쓸 수 있는 글자).
## 검산은 잘못 옮겨 적은 것을 알아채려는 것이지 속임수를 막지는 못한다(서버도 레벨을 검사하지 않는다).
## 남이 준 코드일 수도 있으므로 아는 이름과 맞는 꼴의 값만 받아들인다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const Career := preload("res://game/match/career.gd")
const Charm := preload("res://game/weapons/charm.gd")
const Names := preload("res://game/core/names.gd")
const Progression := preload("res://game/core/progression.gd")
const Settings := preload("res://game/core/settings.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const MARK := "IY1-"
const CHECK_SIZE := 8
## 이보다 긴 코드와, 풀었을 때 이보다 큰 내용은 읽지 않는다.
const MAX_LENGTH := 12000
const MAX_BYTES := 65536
const MAX_ENTRIES := 200
const MAX_NUMBER := 1000000000


## 지금 저장된 기록의 코드.
static func make() -> String:
	Career.saved()
	var data := {}
	for key: String in _keys():
		var value: Variant = Settings.read(key, null)
		if value != null:
			data[key] = value
	return encode(data)


static func encode(data: Dictionary) -> String:
	var packed := var_to_bytes(data).compress(FileAccess.COMPRESSION_GZIP)
	var body := Marshalls.raw_to_base64(packed).replace("+", "-").replace("/", "_").replace("=", "")
	return MARK + _check(body) + "-" + body


## 코드를 {설정 이름: 값}으로. 잘못된 코드면 빈 사전. 줄바꿈과 공백은 받아 준다.
static func decode(text: String) -> Dictionary:
	if text.length() > MAX_LENGTH:
		return {}
	var code := text.replace(" ", "").replace("\n", "").replace("\r", "").replace("\t", "")
	var body := code.substr(MARK.length() + CHECK_SIZE + 1)
	if not code.begins_with(MARK) or body.is_empty() \
			or code.substr(MARK.length(), CHECK_SIZE + 1) != _check(body) + "-":
		return {}
	var plain := body.replace("-", "+").replace("_", "/")
	var packed := Marshalls.base64_to_raw(plain + "=".repeat(posmod(-plain.length(), 4)))
	var bytes := packed.decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_GZIP)
	if bytes.size() < 4:
		return {}
	var data: Variant = bytes_to_var(bytes)
	return _clean(data) if data is Dictionary else {}


## 코드에 든 것을 한 줄로: "Level 32, 1204 kills, 85 matches".
static func describe(data: Dictionary) -> String:
	var totals: Dictionary = data.get(Career.KEY, {}).get("totals", {})
	return "Level %d, %d kills, %d matches" % [
		Progression.level_for(int(data.get(Progression.XP_KEY, 0))), int(totals.get("kills", 0)),
		int(totals.get("matches", 0))]


## 이 기기의 기록을 코드의 것으로 바꾼다. 코드에 없는 것은 처음 값으로 돌아간다.
static func restore(data: Dictionary) -> void:
	for key: String in _keys():
		if data.has(key):
			Settings.write(key, data[key])
		else:
			Settings.forget(key)
	Career.forget_saved()


## 코드에 들어가는 설정의 이름들.
static func _keys() -> Array:
	var keys := [Progression.XP_KEY, Career.KEY, CallingCard.TITLE_KEY, CallingCard.CARD_KEY,
		Charm.KEY, Names.KEY, Settings.PRIMARY]
	for weapon: int in Armory.PRIMARIES:
		keys.append(Attachments.SETTING % weapon)
	for weapon: int in Armory.PRIMARIES + Armory.SIDEARMS:
		keys.append(WeaponMastery.CAMO_KEY % weapon)
	return keys


static func _check(body: String) -> String:
	return ("ironyard" + body).sha256_text().left(CHECK_SIZE)


## 아는 이름과 맞는 꼴의 값만 남긴다.
static func _clean(data: Dictionary) -> Dictionary:
	var kept := {}
	for key: String in _keys():
		var value: Variant = data.get(key)
		if key == Career.KEY:
			if value is Dictionary:
				kept[key] = _clean_career(value)
		elif value is int:
			kept[key] = clampi(value, 0, MAX_NUMBER)
		elif value is String:
			kept[key] = Names.sanitize(value) if key == Names.KEY else (value as String).left(32)
	return kept if kept.has(Progression.XP_KEY) or kept.has(Career.KEY) else {}


static func _clean_career(data: Dictionary) -> Dictionary:
	var challenges: Dictionary = {}
	var given: Variant = data.get("challenges")
	if given is Dictionary:
		for key: String in ["day", "week"]:
			if given.get(key) is int:
				challenges[key] = given[key]
		for key: String in ["daily", "weekly"]:
			challenges[key] = _counts(given.get(key))
	return {
		"totals": _counts(data.get("totals")), "best": _counts(data.get("best")),
		"modes": _lists(data.get("modes"), TYPE_STRING, 2),
		"weapons": _lists(data.get("weapons"), TYPE_INT, 4), "challenges": challenges,
	}


## 이름 -> 0 이상의 수.
static func _counts(given: Variant) -> Dictionary:
	var kept := {}
	if given is Dictionary and (given as Dictionary).size() <= MAX_ENTRIES:
		for key: Variant in given:
			if key is String and given[key] is int:
				kept[(key as String).left(32)] = clampi(given[key], 0, MAX_NUMBER)
	return kept


## 이름(종류가 key_type) -> 0 이상의 수 size개.
static func _lists(given: Variant, key_type: int, size: int) -> Dictionary:
	var kept := {}
	if not given is Dictionary or (given as Dictionary).size() > MAX_ENTRIES:
		return kept
	for key: Variant in given:
		var row: Variant = given[key]
		if typeof(key) != key_type or not row is Array or (row as Array).size() != size:
			continue
		if (row as Array).all(func(value: Variant) -> bool: return value is int):
			kept[key] = (row as Array).map(
				func(value: int) -> int: return clampi(value, 0, MAX_NUMBER))
	return kept
