extends RefCounted
## 서버가 "지금 무엇을 하고 있는지": 사람과 봇의 수, 방식, 맵, 남은 시간. 서버가 만들고(build), 묻는 쪽이 읽어
## (read) 글로 바꾼다. 순수 계산이다(tests/test_status_desk.gd).
## 답은 아무 서버에서나 올 수 있으므로 모르는 맵과 방식은 버리고 수는 자른다.

const Catalog := preload("res://maps/catalog.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const ServerDoor := preload("res://game/net/server_door.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const Participant := preload("res://game/net/participant.gd")
const MOST := 32
const LONGEST := 5999


## 서버의 답. left는 판이 끝나기까지 남은 시간(초).
static func build(
	peers: Dictionary[int, Participant], seats: int, mode: String, map_name: String, left: float,
	marks: Dictionary
) -> Dictionary:
	var people := 0
	for id: int in peers:
		if peers[id].kind == "peer":
			people += 1
	return {
		"version": Protocol.VERSION, "people": people, "seats": seats,
		"bots": peers.size() - people, "mode": mode, "map": map_name,
		"left": int(ceilf(maxf(left, 0.0))), "over": bool(marks.get("over", false)),
		"custom": bool(marks.get("custom", false)), "room": bool(marks.get("room", false)),
	}


## 받은 답을 믿을 수 있는 꼴로. 읽을 수 없으면 빈 것(옛 서버와 같게 다룬다).
static func read(answer: Dictionary) -> Dictionary:
	var mode := str(answer.get("mode", ""))
	var map_name := str(answer.get("map", ""))
	if not ModeLine.TITLES.has(mode) or not map_name in Catalog.names():
		return {}
	var facts := {"mode": mode, "map": map_name}
	for key: String in ["version", "people", "seats", "bots", "left"]:
		var value: Variant = answer.get(key)
		if not (value is int or value is float):
			return {}
		facts[key] = clampi(int(value), 0, LONGEST if key == "left" else MOST)
	for key: String in ["over", "custom", "room"]:
		facts[key] = answer.get(key) is bool and answer[key]
	return facts


## 들어갈 수 없는 까닭. 들어갈 수 있으면 빈 글자.
static func refusal(facts: Dictionary) -> String:
	if facts.is_empty():
		return ""
	if int(facts["version"]) > Protocol.VERSION:
		return "The game was updated. Reload this page to play online."
	if int(facts["version"]) < Protocol.VERSION:
		return "The server is still being updated. Try again in a few minutes."
	if int(facts["people"]) >= int(facts["seats"]):
		return "The server is full right now. Try again in a few minutes."
	return ""


## "3 people and 4 bots". 봇은 사람이 들어오면 자리를 비켜 준다.
static func crowd(facts: Dictionary) -> String:
	var people := int(facts["people"])
	var bots := int(facts["bots"])
	var words := "1 person" if people == 1 else "%d people" % people
	if bots == 0:
		return words
	var others := "1 bot" if bots == 1 else "%d bots" % bots
	return others if people == 0 else "%s and %s" % [words, others]


static func place(facts: Dictionary) -> String:
	return Catalog.titles()[Catalog.names().find(str(facts["map"]))]


## 남은 시간. age는 답을 받은 뒤 지난 시간(초). 사람이 없으면 서버는 경기를 멈춰 두므로 줄지 않는다.
static func clock(facts: Dictionary, age := 0.0) -> String:
	if bool(facts["over"]):
		return "next match soon"
	var left := maxi(int(facts["left"]) - (int(age) if int(facts["people"]) > 0 else 0), 0)
	return "%d:%02d left" % [left / 60, left % 60]


## 한 줄로: "3 people and 4 bots, Domination on Harbor, 48 ms".
static func line(facts: Dictionary, ping: int) -> String:
	var parts: Array = [crowd(facts),
		"%s on %s" % [ModeLine.title(str(facts["mode"])).capitalize(), place(facts)]]
	if ping >= 0:
		parts.append("%d ms" % ping)
	return ", ".join(PackedStringArray(parts))
