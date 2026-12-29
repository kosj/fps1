extends RefCounted
## 공개 서버에서 사람이 규칙 코드를 제안하는 일. 받아들여지면 다음 한 판만 그 규칙으로 하고, 그다음은
## 원래의 돌아가는 목록으로 되돌아간다. 모르는 사람끼리 쓰는 기능이라 쓰는 쪽을 믿지 않는다.
## - 코드는 서버가 읽어 본다. 너무 길거나 틀렸으면 버린다. 글은 싣지 못한다(코드는 값의 번호뿐이다).
## - 남을 괴롭히거나 서버를 무겁게 하는 값은 낮춘다(LIMITS): 아군 사격, 끝없는 수류탄, 긴 판.
##   봇은 코드가 적은 수가 아니라 서버가 평소에 두는 수만큼만 나온다.
## - 생존만은 시간을 깎지 않고 넉넉히 준다(SURVIVAL_TIME): 물결 열 개에 8~10분이 걸리고 막는 사람이 많으면 더 길다.
## - 한 번에 하나만 받는다. 제안한 사람이 나가면 사라진다.
## - 들어오자마자는 못 한다(SETTLE). 한 번 제안한 사람은 REST판을 쉬고, 누가 냈든 GAP초에 하나만
##   받는다. 그래야 한 사람이 자리를 차지하거나, 나갔다 들어오며 도배하지 못한다.
## - 제안으로 하는 판에는 새 제안을 받지 않는다: 별난 판이 이어지지 않는다.
## 친구끼리 쓰는 방(--room)에서는 주인이 표도 기다림도 없이 정한다(decree). 서버를 지키는 LIMITS만 남는다.

const CustomCode := preload("res://game/match/custom_code.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const Participant := preload("res://game/net/participant.gd")
## 코드의 가장 긴 길이(글자). 이보다 길면 읽어 보지도 않는다.
const MAX_CODE := 96
const SETTLE := 30.0
const REST := 3
const GAP := 60.0
## 공개 서버에서 허락하는 가장 큰 값.
const LIMITS := {"time": 600, "frags": 4, "flashes": 2}
const FORBIDDEN := {"friendly": false}
## 생존의 시간(초). 끝은 물결과 목숨이 정하고, 시계는 아무도 끝내지 못하는 판을 끊을 뿐이다.
const SURVIVAL_TIME := 1200
## 생존은 막을 적이 있어야 한다. 사람이 많아 봇이 모두 비켜 준 서버에서도 이만큼은 나온다.
const FEWEST_ENEMIES := 4

const BAD_CODE := "That is not a valid rules code"
const TAKEN := "Another proposal is waiting for votes"
const TOO_NEW := "Play for half a minute before you propose"
const TOO_SOON := "Someone proposed a moment ago. Try again in a minute"
const RESTING := "You proposed a moment ago. Let someone else go first"
const NOT_NOW := "This match is already a proposed one"

## 받아 둔 규칙. 없으면 null.
var rules: CustomRules
## 제안한 사람.
var by := 0
var code := ""
var _last := -GAP


## 제안을 받는다. 받아들였으면 빈 글자, 아니면 보낸 사람에게 보여 줄 이유.
## entry는 보낸 사람의 기록(joined는 들어온 시각, proposed는 마지막으로 제안한 판), now는 서버의
## 시각(초), match_number는 몇 번째 판인지, special은 지금이 제안으로 하는 판인지.
func submit(
	entry: Participant, id: int, text: String, now: float, match_number: int, special := false
) -> String:
	var refusals := [
		[rules != null, TAKEN],
		[special, NOT_NOW],
		[now - entry.joined < SETTLE, TOO_NEW],
		[match_number - entry.proposed < REST, RESTING],
		[now - _last < GAP, TOO_SOON],
	]
	for refusal: Array in refusals:
		if refusal[0]:
			return refusal[1]
	var read: CustomRules = CustomCode.decode(text) if text.length() <= MAX_CODE else null
	if read == null:
		return BAD_CODE
	entry.proposed = match_number
	_last = now
	rules = tamed(read)
	code = CustomCode.encode(rules)
	by = id
	return ""


## 방의 주인이 규칙을 정한다. 받아들였으면 빈 글자, 아니면 이유.
func decree(id: int, text: String) -> String:
	var read: CustomRules = CustomCode.decode(text) if text.length() <= MAX_CODE else null
	if read == null:
		return BAD_CODE
	rules = tamed(read, true)
	code = CustomCode.encode(rules)
	by = id
	return ""


func clear() -> void:
	rules = null
	code = ""
	by = 0


## 제안한 사람이 나갔으면 제안도 거둔다.
func leave(id: int) -> void:
	if rules != null and by == id:
		clear()


## 공개 서버에서 써도 되게 낮춘 규칙. 서로 아는 사이인 방(room)에서는 아군 사격도 된다.
static func tamed(wanted: CustomRules, room := false) -> CustomRules:
	var made: CustomRules = wanted.copy()
	made.custom = true
	for key: String in ({} if room else FORBIDDEN):
		made.set_value(key, FORBIDDEN[key])
	for key: String in LIMITS:
		if float(made.value(key)) > float(LIMITS[key]):
			made.set_value(key, LIMITS[key])
	if str(made.value("mode")) == "surv":
		# 지키는 쪽은 사람이다. 봇은 모두 적이 된다.
		made.set_value("allies", 0)
		made.set_value("time", SURVIVAL_TIME)
	return made


## 이 규칙으로 하는 판에 둘 봇 수. usual은 서버가 평소에 두는 수.
static func bots_for(custom: CustomRules, usual: int) -> int:
	return maxi(usual, FEWEST_ENEMIES) if str(custom.value("mode")) == "surv" else usual
