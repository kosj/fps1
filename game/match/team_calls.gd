extends RefCounted
## 팀에 보내는 신호의 뜻과 규칙. 글자를 치는 채팅은 없다: 표시 하나(핑)와 정해진 말 네 가지뿐이라 욕을 할 수도,
## 이름이나 주소를 물을 수도 없다. 노드와 무관한 순수 계산이다(주고받는 일은 net/team_radio.gd).
## - 핑은 보는 곳에 따라 뜻이 달라진다: 보이는 적이면 ENEMY, 거점이나 폭탄이면 ATTACK/DEFEND, 군번줄이면 TAG,
##   그 밖의 땅이면 GO HERE. 쓰러져 있으면 나를 쓰러뜨린 적이 서 있던 자리다.
## - 뜻은 서버가 정한다. 보낸 쪽은 "핑을 눌렀다"고만 말하므로, 벽 너머의 적을 찾아 달라고 할 수 없다.
## - 잇달아 보내면 듣지 않고, 그래도 계속하면 한동안 막는다(Throttle).

enum Kind { ENEMY, GO, ATTACK, DEFEND, TAG, FOLLOW, BACKUP, HOLD, NICE, COMING, HUSH }

const MatchRules := preload("res://game/match/match_rules.gd")
const Participant := preload("res://game/net/participant.gd")
## 보내는 쪽이 고르는 번호: 0은 핑, 1부터는 정해진 말.
const PING := 0
const PHRASES := [Kind.FOLLOW, Kind.BACKUP, Kind.HOLD, Kind.NICE]
## 뜻 -> [글자, 아이콘(ui_style.gd), 표시가 남는 시간(초, 0이면 표시 없이 말만)].
const LOOKS := {
	Kind.ENEMY: ["ENEMY HERE", "crosshairs", 5.0],
	Kind.GO: ["GO HERE", "arrow-down", 7.0],
	Kind.ATTACK: ["ATTACK", "burst", 7.0],
	Kind.DEFEND: ["DEFEND", "shield-halved", 7.0],
	Kind.TAG: ["GET THE TAG", "tags", 6.0],
	Kind.FOLLOW: ["FOLLOW ME", "person-running", 6.0],
	Kind.BACKUP: ["NEED BACKUP", "bullhorn", 6.0],
	Kind.HOLD: ["HOLD HERE", "flag", 6.0],
	Kind.NICE: ["NICE ONE", "star", 0.0],
	Kind.COMING: ["ON MY WAY", "check", 0.0],
	Kind.HUSH: ["TOO MANY CALLS, WAIT A MOMENT", "clock", 0.0],
}
## 적을 겨눴다고 보는 폭: 몸 가운데에서 이만큼(m), 멀어도 이 각도(라디안)만큼은 봐준다.
const BODY := 1.3
const LEAST_ANGLE := 0.045
const CHEST := 1.1
## 거점 표시(objective_markers.gd)는 땅에서 이만큼 위에 떠 있다. 땅과 표시 어느 쪽을 봐도 그 거점이다.
const MARK_LIFT := 3.0
const GOAL_ANGLE := 0.075
const GOAL_BODY := 1.6
const TAG_BODY := 1.0
const GOAL_RADIUS := 4.5
const FAR := 90.0


## 누른 것(PING이나 PHRASES의 차례)이 있는 번호인지.
static func is_known(what: int) -> bool:
	return what >= PING and what <= PHRASES.size()


static func text(kind: int) -> String:
	return LOOKS[kind][0] if LOOKS.has(kind) else ""


## 이 방식에서 팀 신호를 쓸 수 있는지. 개인전과 건 게임에는 우리 편이 없다.
static func allowed(rules: MatchRules) -> bool:
	return rules != null and not rules.is_solo()


## 보는 방향에 있는 것 가운데 가장 가운데에 가까운 것의 번호. 없으면 -1. points의 각 항목은 [자리, 폭(m)].
static func aimed_at(eye: Vector3, way: Vector3, points: Array, least: float) -> int:
	var best := -1
	var best_off := INF
	for index in points.size():
		var to: Vector3 = (points[index][0] as Vector3) - eye
		var distance := to.length()
		if distance < 0.1 or distance > FAR:
			continue
		var off := way.angle_to(to)
		if off <= maxf(atan(float(points[index][1]) / distance), least) and off < best_off:
			best = index
			best_off = off
	return best


## 이 팀이 노리거나 지킬 자리들: [[자리, 뜻, 글자], ...].
static func goals(rules: MatchRules, team: int) -> Array:
	var found: Array = []
	if rules.domination != null:
		for index in rules.domination.centers.size():
			var ours := int(rules.domination.owners[index]) == team
			found.append([rules.domination.centers[index],
				Kind.DEFEND if ours else Kind.ATTACK, str(rules.domination.names[index])])
	if rules.hardpoint != null and rules.hardpoint.active >= 0:
		var hill := rules.hardpoint
		found.append([hill.centers[hill.active],
			Kind.DEFEND if hill.holder == team else Kind.ATTACK, ""])
	if rules.bomb != null:
		var attacks := team == rules.bomb.attackers
		if rules.bomb.planted != rules.bomb.NOWHERE:
			found.append([rules.bomb.bomb_at, Kind.DEFEND if attacks else Kind.ATTACK,
				str(rules.bomb.sites[rules.bomb.planted][0])])
		else:
			for site: Array in rules.bomb.sites:
				found.append([site[1], Kind.ATTACK if attacks else Kind.DEFEND, str(site[0])])
	return found


## 눈에서 way를 볼 때 겨누고 있는 거점이나 군번줄: [자리, 뜻, 글자]. 없으면 빈 목록.
static func goal_in_view(rules: MatchRules, team: int, eye: Vector3, way: Vector3) -> Array:
	var found := goals(rules, team)
	var points: Array = []
	for goal: Array in found:
		points.append([goal[0] + Vector3.UP * MARK_LIFT, GOAL_BODY])
		points.append([goal[0] + Vector3.UP * 0.5, GOAL_BODY])
	var index := aimed_at(eye, way, points, GOAL_ANGLE)
	if index >= 0:
		return found[index / 2]
	if rules.tags == null:
		return []
	var tags: Array = rules.tags.tags
	index = aimed_at(eye, way, tags.map(func(tag: Array) -> Array:
		return [(tag[1] as Vector3) + Vector3.UP * 0.6, TAG_BODY]), LEAST_ANGLE)
	return [tags[index][1], Kind.TAG, ""] if index >= 0 else []


## 땅의 이 자리가 거점 안이면 그 거점, 아니면 GO HERE.
static func meaning_of(rules: MatchRules, team: int, at: Vector3) -> Array:
	for goal: Array in goals(rules, team):
		var center: Vector3 = goal[0]
		if Vector2(at.x - center.x, at.z - center.z).length() <= GOAL_RADIUS \
				and absf(at.y - center.y) < MARK_LIFT:
			return goal
	return [at, Kind.GO, ""]


## 겨누고 있는 보이는 적의 번호. 없으면 0. sees는 두 점 사이가 트였는지(벽, 연기) 보는 함수로, 겨눈 쪽에 있는
## 적에게만 묻는다.
static func enemy_in_view(
	peers: Dictionary[int, Participant], team: int, eye: Vector3, way: Vector3, sees: Callable
) -> int:
	var ids: Array = []
	var points: Array = []
	for id: int in peers:
		if peers[id].team != team and peers[id].player.alive:
			ids.append(id)
			points.append([peers[id].player.global_position + Vector3.UP * CHEST, BODY])
	while not ids.is_empty():
		var index := aimed_at(eye, way, points, LEAST_ANGLE)
		if index < 0:
			return 0
		var chest: Vector3 = points[index][0]
		if sees.call(eye, chest) or sees.call(eye, chest + Vector3.UP * 0.5):
			return ids[index]
		ids.remove_at(index)
		points.remove_at(index)
	return 0


## 한 사람이 보낼 수 있는 양. 셋까지는 잇달아, 그 뒤로는 EVERY초에 하나. 막힌 뒤에도 계속 누르면(STUBBORN번)
## QUIET초 동안 아무것도 듣지 않는다.
class Throttle:
	enum Said { YES, NO, HUSHED }

	const BURST := 3.0
	const EVERY := 2.0
	const STUBBORN := 6
	const QUIET := 20.0

	var _left := BURST
	var _at := 0.0
	var _refused := 0
	var _quiet_until := 0.0

	## 지금 하나 보내도 되는지. 막 입을 막았으면 HUSHED(한 번만), 그 밖에 듣지 않으면 NO.
	func ask(now: float) -> Said:
		_left = minf(_left + maxf(now - _at, 0.0) / EVERY, BURST)
		_at = now
		if now < _quiet_until:
			return Said.NO
		if _left >= 1.0:
			_left -= 1.0
			_refused = maxi(_refused - 1, 0)
			return Said.YES
		_refused += 1
		if _refused < STUBBORN:
			return Said.NO
		_refused = 0
		_quiet_until = now + QUIET
		return Said.HUSHED
