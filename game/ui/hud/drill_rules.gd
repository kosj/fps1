extends RefCounted
## 사격장에서 조작을 하나씩 익히는 단계의 순수 규칙: 무엇을 했으면 끝난 것인지와, 장치마다 보일 말.
## 그리는 것은 drill_card.gd, 플레이어가 한 일을 세는 것은 game/match/range_course.gd다.
## 순서대로 권하지만 먼저 해 버린 것도 그때 바로 표시한다.

const Settings := preload("res://game/core/settings.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const Options := preload("res://game/core/options.gd")
## 한 번 다 했으면 다음부터는 단계를 보이지 않고 경기 시작 단추만 둔다.
const DONE := "hud/drill_done"
const STEPS := ["move", "look", "aim", "fire", "reload", "slide", "throw"]
const TITLES := {
	"move": "MOVE", "look": "LOOK", "aim": "AIM", "fire": "SHOOT", "reload": "RELOAD",
	"slide": "CROUCH", "throw": "THROW",
}
## 걸은 거리(m)와 시선을 돌린 각도(라디안)가 이만큼이면 했다고 본다.
const WALK := 4.0
const TURN := 1.2
## 이 단계를 했으면 경기에서 다시 알려 주지 않아도 되는 팁(hint_rules.gd).
const COVERS := {"move": "move", "fire": "shoot", "reload": "reload", "slide": "slide",
	"throw": "grenade"}
## 단계 -> [키보드에서 그릴 동작들, 키보드 문구, 패드 문구, 터치 문구]. 동작이 아닌 것은 LITERAL에 있다.
const LINES := {
	"move": [["move_forward", "move_left", "move_back", "move_right"],
		"Walk around. Hold %s to sprint.", "Walk around. Click the stick to sprint.",
		"Drag the left side of the screen to walk."],
	"look": [["mouse"], "Move the mouse to look around.", "Push the stick to look around.",
		"Drag the right side of the screen to look around."],
	"aim": [["aim"], "Aim down the sights.", "Aim down the sights.",
		"%s AIM to look down the sights."],
	"fire": [["fire"], "Shoot one of the targets.", "Shoot one of the targets.",
		"Point at a target and hold FIRE."],
	"reload": [["reload"], "Reload before the magazine is empty.",
		"Reload before the magazine is empty.", "Tap RELOAD before the magazine is empty."],
	"slide": [["crouch"], "Crouch. Sprint first to slide.", "Crouch. Sprint first to slide.",
		"%s CROUCH. Sprint first to slide."],
	"throw": [["grenade"], "Hold to cook a frag, let go to throw it.",
		"Hold to cook a frag, let go to throw it.",
		"Hold FRAG, drag to aim it, let go to throw."],
}
const LITERAL := {"mouse": ["MOUSE", "RS"], "move": ["", "LS"]}


## 이 단계를 했는지. seen은 range_course.gd가 센 것: walked(m), turned(라디안), 나머지는 단계 이름 -> 참.
static func is_done(step: String, seen: Dictionary) -> bool:
	match step:
		"move":
			return float(seen.get("walked", 0.0)) >= WALK
		"look":
			return float(seen.get("turned", 0.0)) >= TURN
	return bool(seen.get(step, false))


## 지금 권할 단계: 아직 하지 않은 것 가운데 첫째. 다 했으면 빈 글자.
static func current(seen: Dictionary) -> String:
	for step: String in STEPS:
		if not is_done(step, seen):
			return step
	return ""


static func count_done(seen: Dictionary) -> int:
	var count := 0
	for step: String in STEPS:
		if is_done(step, seen):
			count += 1
	return count


## 보일 글: [키 이름 목록, 문구]. device는 "keys", "pad", "touch".
static func text(step: String, device: String) -> Array:
	var line: Array = LINES[step]
	if device == "touch":
		return [[], _touch_text(step, line[3])]
	var pad := device == "pad"
	var kind := KeyBindings.PAD if pad else KeyBindings.KEYBOARD
	if pad and step == "move":
		return [[LITERAL["move"][1]], line[2]]
	var keys: Array = []
	for action: String in line[0]:
		keys.append(LITERAL[action][1 if pad else 0] if LITERAL.has(action)
			else KeyBindings.label(action, kind))
	var said: String = line[2 if pad else 1]
	return [keys, said % KeyBindings.label("sprint", kind) if said.contains("%s") else said]


## 정조준과 앉기 단추는 설정에 따라 누르거나(Tap) 누르고 있는다(Hold).
static func _touch_text(step: String, line: String) -> String:
	if not line.contains("%s"):
		return line
	var option := "touch_aim" if step == "aim" else "touch_crouch"
	return line % ("Hold" if str(Options.value(option)) == "hold" else "Tap")


static func was_finished() -> bool:
	return bool(Settings.read(DONE, false))


static func finish() -> void:
	Settings.write(DONE, true)


static func forget() -> void:
	Settings.forget(DONE)
