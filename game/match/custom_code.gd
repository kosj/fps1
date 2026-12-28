extends RefCounted
## 커스텀 규칙의 공유 코드. 기본값과 다른 규칙만 "글자 + 번호" 두 자로 이어 붙이고 끝에 검산 글자
## 하나를 단다. 예) 하드코어는 E5F5H1I3L0M0Z1 + 검산. 규칙 글자는 CustomRules.FIELDS의 둘째 칸,
## 번호는 36진수(0~9, A~Z)다. 화면의 코드 칸, 주소창의 ?custom=, 서버의 --rules=가 함께 쓰고,
## 서버는 맵 이름 뒤에 붙여(map_with_rules) 접속한 사람에게 알린다. 커스텀 게임이 아닌데 기본값과 다른
## 규칙(playlist.gd의 건 게임)은 다른 표시(PLAIN_MARK)를 붙여, 받는 쪽도 보통 판으로 안다.

const CustomRules := preload("res://game/match/custom_rules.gd")
const DIGITS := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const MAP_MARK := "#"
const PLAIN_MARK := "~"


static func encode(rules: CustomRules) -> String:
	var body := ""
	for item: Array in CustomRules.FIELDS:
		if not rules.is_default(item[0]):
			body += str(item[1]) + DIGITS[rules.index_of(item[0])]
	return body + _checksum(body)


## 코드를 규칙으로 바꾼다. 잘못된 코드면 null. 공백, 줄표, 소문자는 받아 준다.
static func decode(code: String) -> CustomRules:
	var clean := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if clean.length() % 2 != 1 or clean.length() > CustomRules.FIELDS.size() * 2 + 1:
		return null
	var body := clean.left(clean.length() - 1)
	if clean.right(1) != _checksum(body):
		return null
	var rules := CustomRules.new()
	for at in range(0, body.length(), 2):
		var item := _field_for(body[at])
		var index := DIGITS.find(body[at + 1])
		if item.is_empty() or index < 0 or index >= (item[4] as Array).size():
			return null
		rules.set_index(item[0], index)
	rules.custom = true
	return rules


## 접속한 사람에게 보낼 맵 이름. 기본 규칙이 아니면 뒤에 코드를 붙인다(예: depot#E5F6...).
static func map_with_rules(map_name: String, rules: CustomRules) -> String:
	if rules.custom:
		return map_name + MAP_MARK + encode(rules)
	var code := encode(rules)
	return map_name if code.length() <= 1 else map_name + PLAIN_MARK + code


## 받은 맵 이름을 [맵 이름, 규칙]으로 나눈다. 코드가 없거나 잘못됐으면 기본 규칙.
static func split_map(text: String) -> Array:
	var mark := MAP_MARK if text.contains(MAP_MARK) else PLAIN_MARK
	var parts := text.split(mark, true, 1)
	var rules: CustomRules = decode(parts[1]) if parts.size() > 1 else null
	if rules != null:
		rules.custom = mark == MAP_MARK
	return [parts[0], rules if rules != null else CustomRules.new()]


static func _field_for(letter: String) -> Array:
	for item: Array in CustomRules.FIELDS:
		if item[1] == letter:
			return item
	return []


static func _checksum(body: String) -> String:
	var sum := 0
	for at in body.length():
		sum += (DIGITS.find(body[at]) + 1) * (at * 7 + 3)
	return DIGITS[sum % DIGITS.length()]
