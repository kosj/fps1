extends RefCounted
## 처음 하는 사람에게 보일 한 줄 안내를 언제 무엇을 보일지 정한다(그리는 것은 tip_card.gd).
## 안내는 필요한 순간에 하나씩, 한 번만 나온다. 안내한 동작을 하거나 시간이 지나면 본 것으로 저장한다.
## 설정의 HUD 탭에서 끄거나 처음부터 다시 볼 수 있다.

const Settings := preload("res://game/core/settings.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const SEEN := "hud/hints_seen"
## 안내 순서(앞의 것이 먼저): 이름, 보이는 시간(초).
const ORDER := [
	["move", 12.0], ["shoot", 12.0], ["reload", 8.0], ["streak", 9.0], ["objective", 9.0],
	["slide", 8.0], ["grenade", 8.0], ["scores", 7.0], ["ping", 8.0],
]
## 경기 방식별 목표.
const OBJECTIVES := {
	"tdm": "Kill enemies. The first team to reach the limit wins.",
	"dom": "Stand inside A, B or C to capture it. Held zones earn points.",
	"kc": "Pick up the dog tags enemies drop. Only tags score.",
	"hp": "Stand in the marked zone to score. It moves on a timer.",
	"ffa": "Everyone is an enemy. The first to reach the limit wins.",
	"gun": "Every kill gives you the next gun. Finish the list to win.",
	"surv": "Hold out together. Each wave is bigger than the last.",
	"inf": "Stay alive until time runs out. Everyone caught joins the infected.",
	"elim": "One life per round. The last team standing wins the round.",
	"bomb": "One life per round. Attackers plant at A or B. Defenders stop them.",
}
## 장치마다 다른 문구: [키보드·마우스와 패드에서 쓸 동작 이름들, 문구, 터치 문구].
const LINES := {
	"move": [["move_forward", "move_left", "move_back", "move_right"],
		"Move. Hold %s to sprint.",
		"Drag the left side to move. Push all the way up to sprint."],
	"shoot": [["aim", "fire"], "Aim, then fire.",
		"Drag the right side to look. AIM, then hold FIRE."],
	"reload": [["reload"], "Reload before the magazine runs dry.",
		"RELOAD before the magazine runs dry."],
	"slide": [["crouch"], "Press while sprinting to slide.", "Tap CROUCH while sprinting."],
	"grenade": [["grenade", "tactical"], "Throw a frag or a flashbang.",
		"FRAG kills around corners. FLASH blinds."],
	"scores": [["scoreboard", "pause"], "Hold for scores. Pause to change your loadout.",
		"Hold the list button for scores. Pause to change your loadout."],
	"ping": [["ping"], "Mark what you look at for your team. Hold for quick phrases.",
		"PING marks what you look at. Hold it for quick phrases."],
}


## 지금 보일 안내의 이름. 없으면 빈 글자.
## state: moved(m), fired, ammo(0~1), reloading, streak(준비된 칸 번호, 없으면 -1), seconds(살아 있던 시간),
## sprinting(초), kills, deaths, dead, team(팀 신호를 쓸 수 있는지).
static func pick(state: Dictionary, seen: Dictionary) -> String:
	for row: Array in ORDER:
		var hint: String = row[0]
		if not seen.has(hint) and is_needed(hint, state):
			return hint
	return ""


## 그 안내가 지금 도움이 되는 순간인지.
static func is_needed(hint: String, state: Dictionary) -> bool:
	if bool(state.get("dead", false)):
		return hint == "scores"
	var seconds := float(state.get("seconds", 0.0))
	var needed := false
	match hint:
		"move":
			needed = float(state.get("moved", 0.0)) < 4.0
		"shoot":
			needed = not bool(state.get("fired", false)) and seconds > 2.0
		"reload":
			needed = float(state.get("ammo", 1.0)) <= 0.34 and not bool(state.get("reloading", false))
		"streak":
			needed = int(state.get("streak", -1)) >= 0
		"objective":
			needed = seconds > 8.0
		"slide":
			needed = float(state.get("sprinting", 0.0)) > 3.0
		"grenade":
			needed = int(state.get("kills", 0)) > 0 and int(state.get("frags", 0)) > 0
		"scores":
			needed = int(state.get("deaths", 0)) > 0
		"ping":
			needed = bool(state.get("team", false)) and seconds > 20.0
	return needed


## 안내한 동작을 했거나 더 볼 필요가 없어졌는지. shown은 보인 시간(초).
static func is_done(hint: String, state: Dictionary, shown: float) -> bool:
	for row: Array in ORDER:
		if row[0] == hint and shown >= float(row[1]):
			return true
	# 너무 빨리 사라지면 읽지 못하므로 조금은 남긴다.
	if shown < 1.6:
		return false
	match hint:
		"objective":
			return bool(state.get("dead", false))
		"slide":
			return bool(state.get("sliding", false))
		"grenade":
			return int(state.get("frags", 0)) == 0
	return not is_needed(hint, state)


## 보일 글: [키 이름 목록, 문구]. device는 "keys", "pad", "touch".
static func text(hint: String, device: String, mode := "tdm", streak := 0) -> Array:
	if hint == "objective":
		return [[], str(OBJECTIVES.get(mode, OBJECTIVES["tdm"]))]
	var touch := device == "touch"
	var kind := KeyBindings.PAD if device == "pad" else KeyBindings.KEYBOARD
	if hint == "streak":
		var action := "streak_%d" % (streak + 1)
		if touch:
			return [[], "Killstreak ready. Tap the glowing tile at the top."]
		return [[KeyBindings.label(action, kind)], "Killstreak ready. Press to use it."]
	var line: Array = LINES[hint]
	if touch:
		return [[], line[2]]
	if device == "pad" and hint == "move":
		return [["LS", KeyBindings.label("sprint", kind)], "Move. Click the stick to sprint."]
	var said: String = line[1]
	if hint == "move":
		said = said % KeyBindings.label("sprint", kind)
	var keys: Array = []
	for action: String in line[0]:
		keys.append(KeyBindings.label(action, kind))
	return [keys, said]


static func seen() -> Dictionary:
	var saved: Variant = Settings.read(SEEN, {})
	return (saved as Dictionary).duplicate() if saved is Dictionary else {}


static func remember(hint: String) -> void:
	var known := seen()
	known[hint] = true
	Settings.write(SEEN, known)


static func forget_all() -> void:
	Settings.forget(SEEN)


## 안내를 덜 봤으면 처음 하는 사람으로 본다(터치 버튼 이름표를 붙인다). 사격장에서 조작을 익히면
## 조작 안내는 본 것이 되므로, 경기에서만 나오는 목표 안내까지 봤는지도 확인한다.
static func is_new_player() -> bool:
	var known := seen()
	return known.size() < 4 or not known.has("objective")
