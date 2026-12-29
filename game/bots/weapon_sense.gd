extends RefCounted
## 무기를 어떻게 다룰지. 무기 번호가 아니라 능력치(game/weapons/weapon_data.gd)만 보고 정하므로
## 새 총을 넣어도 봇이 알아서 맞는 거리와 방법으로 쓴다.
## - 알맞은 거리(near ~ far): 피해가 줄기 시작하는 거리에서 구한다. 멀면 다가가고 가까우면 물러난다.
## - 배율(zoom): 조준경으로 크게 보는 총은 겨눠졌을 때만 쏜다.
## - 손떨림(hold): 지정사수 소총의 배율은 떨림을 조금 줄여 준다. 저격총은 크게 보이는 만큼 숨에도 흔들려
##   더 떨린다. 산탄총은 이어 쏘지 않고 한 발씩 노리므로 덜 흔들린다.
## - 다루는 법(style): 칼, 산탄, 조준경 한 발, 점사(반자동), 연사, 지원 화기.

enum Style { BLADE, SCATTER, SCOPE, TAP, SPRAY, SUPPORT }

## 이보다 좁은 정조준 시야각(도)이나 긴 발사 간격(초)이면 한 발씩 겨눠 쏘는 저격총으로 본다.
const SCOPE_FOV := 35.0
const SCOPE_INTERVAL := 0.7
## 탄창이 이만큼이면 지원 화기(기관총)로 본다.
const SUPPORT_MAGAZINE := 60
const BODY_HALF := 0.3
## 산탄총은 몸의 한가운데(반폭 m)에 겨눠졌을 때 쏜다. 가장자리에 쏘면 알갱이가 절반은 빗나간다.
const SCATTER_HALF := 0.3
## 알맞은 거리가 이보다 짧은 총은 눈에 띄지 않는 길로 다닌다(m).
const SNEAK_RANGE := 20.0
## 이 시야각(도)의 정조준을 배율 1로 친다. 한 발씩 쏘는 총만 배율을 따진다.
const PLAIN_FOV := 60.0
## 배율이 손떨림을 줄여 주는 몫(1이면 배율 그대로). 크게 볼수록 표적을 다시 찾기 어려운 만큼 덜어 낸다.
const ZOOM_HELP := 0.3
const SCATTER_HOLD := 0.4
const SCOPE_HOLD := 1.3
## 사람이 반자동 총의 방아쇠를 당기는 가장 빠른 간격(초).
const CLICK_TIME := 0.15

static var _cache := {}

var style := Style.SPRAY
## 알맞은 거리(m)와, 이보다 멀면 쏠 가치가 없는 거리.
var near := 5.0
var far := 25.0
var reach := 70.0
## 산탄총: 이 거리까지 다가가서 쏜다. 다른 총은 0(쓰지 않는다).
var swap := 0.0
## 산탄총: 이 거리까지는 뛰어서 다가간다. 한 발로 쓰러뜨릴 만큼 가깝다.
var pounce := 0.0
## 산탄총: 이 거리 안의 적에게는 곧장 달려든다. 더 멀면 돌아가거나 숨고, 그럴 수 없으면 권총이 낫다.
var charge := 0.0
## 이 거리(m)까지는 조준하지 않고 쏘아도 몸에 맞는다.
var hip := 4.0
## 정조준한 화면의 시야가 맨눈의 몇 배인지(1이면 맨눈, 저격총은 0.4쯤).
var zoom := 1.0
## 정조준한 동안(산탄총은 언제나) 조준 오차에 곱하는 값(1이면 맨눈과 같다).
var hold := 1.0
## 방아쇠 간격(초).
var interval := 0.1
## 한 발의 위로 튀는 반동(도). 끊어 쏘는 길이를 정한다.
var climb := 0.5


static func of(data: Resource) -> RefCounted:
	var key := data.get_instance_id()
	if not _cache.has(key):
		var made: RefCounted = new()
		made.call("_read", data)
		_cache[key] = made
	return _cache[key]


func is_melee() -> bool:
	return style == Style.BLADE


## 한 발씩 방아쇠를 놓아야 하는 총인지.
func is_semi() -> bool:
	return style in [Style.SCATTER, Style.SCOPE, Style.TAP]


## 멀리서 자리를 지키는 것이 유리한 총인지.
func holds_angles() -> bool:
	return style in [Style.SCOPE, Style.SUPPORT]


## 붙어야 이기는 무기인지.
func wants_close() -> bool:
	return style in [Style.BLADE, Style.SCATTER]


## 멀리서 보이지 않는 길로 다녀야 하는 총인지: 산탄총과 기관단총처럼 짧은 거리에서 이기는 것.
func sneaks() -> bool:
	return style != Style.BLADE and far < SNEAK_RANGE


## 이 거리에서 한 번에 이어 쏠 발수. 반동이 몸을 벗어날 만큼 쌓이기 전에 끊는다.
func burst_rounds(distance: float) -> int:
	if distance <= near + (far - near) * 0.25:
		return 40
	var body := rad_to_deg(atan(0.9 / maxf(distance, 1.0)))
	# 쏘는 동안에는 반동이 돌아오지 않으므로(game/weapons/recoil.gd), 눌러 잡고도 몇 발이면 몸을 벗어난다.
	var rounds := (2.0 + 3.0 * body / maxf(climb, 0.15)) * clampf(far / distance, 0.4, 1.0)
	if style == Style.SUPPORT:
		rounds *= 1.8
	return clampi(roundi(rounds), 3, 30)


func _read(data: Resource) -> void:
	var start := float(data.get("falloff_start"))
	var end := float(data.get("falloff_end"))
	style = _style_of(data)
	interval = float(data.get("fire_interval"))
	near = maxf(start * 0.3, 2.0)
	far = lerpf(start, end, 0.3)
	reach = maxf(end * 1.15, far)
	if is_semi():
		interval = maxf(interval, CLICK_TIME)
	if style in [Style.SCOPE, Style.TAP]:
		zoom = clampf(float(data.get("ads_fov")) / PLAIN_FOV, 0.35, 1.0)
	if style == Style.TAP:
		hold = lerpf(1.0, zoom, ZOOM_HELP)
	elif style == Style.SCOPE:
		hold = SCOPE_HOLD
	match style:
		Style.BLADE:
			near = 0.0
			far = 1.9
			reach = 2.2
		Style.SCATTER:
			near = 0.0
			far = lerpf(start, end, 0.25)
			reach = lerpf(start, end, 0.75)
			swap = lerpf(start, end, 0.12)
			pounce = start * 0.9
			charge = swap * 1.4
			hold = SCATTER_HOLD
	# 세 발째의 퍼짐으로 잰다: 그보다 먼 적은 겨누고 쏘는 편이 빠르다.
	var spread := float(data.get("hip_spread_deg")) + float(data.get("hip_bloom_deg")) * 2.0
	hip = clampf(BODY_HALF * 1.5 / tan(deg_to_rad(maxf(spread, 0.3))), 2.0, 14.0)
	if style == Style.SCOPE:
		hip = 3.0
	elif style == Style.SCATTER:
		hip = 4.0
	var pattern: PackedVector2Array = data.get("recoil_pattern")
	climb = pattern[0].y * float(data.get("ads_recoil_scale")) if not pattern.is_empty() else 0.0


static func _style_of(data: Resource) -> Style:
	if bool(data.get("blade")):
		return Style.BLADE
	if int(data.get("pellets")) > 1:
		return Style.SCATTER
	if bool(data.get("automatic")):
		return Style.SUPPORT if int(data.get("magazine_size")) >= SUPPORT_MAGAZINE else Style.SPRAY
	var slow := float(data.get("fire_interval")) >= SCOPE_INTERVAL
	return Style.SCOPE if slow or float(data.get("ads_fov")) <= SCOPE_FOV else Style.TAP
