extends RefCounted
## 메달의 소리: 연달아 잡을수록 높아지는 종소리와 아나운서의 한마디. 메달의 이름은 game/match/medals.gd의
## 것이다. 화면(game/ui/xp_feed.gd)은 play()만 부른다.

const Mixer := preload("res://game/audio/mixer.gd")
## 아나운서에게 넘기는 일의 앞머리. 음성 파일 이름이기도 하다(medal_double_kill.ogg).
const LINE := "medal_"
## 메달마다 종소리를 올리는 반음의 수. 적지 않은 메달은 그대로다.
const STEPS := {
	"TRIPLE KILL": 2, "FURY KILL": 4, "FRENZY KILL": 6, "SUPER KILL": 8,
	"BLOODTHIRSTY": 2, "MERCILESS": 4, "RUTHLESS": 6, "RELENTLESS": 8, "BRUTAL": 10,
}
## 말로도 알리는 메달, 흔한 것부터. 한꺼번에 여럿을 받으면 뒤의 것을 말한다. 나머지는 종소리만 난다.
const SPOKEN := [
	"REVENGE", "DOUBLE KILL", "FIRST BLOOD", "KINGSLAYER", "BLOODTHIRSTY", "TRIPLE KILL", "FURY KILL",
	"MERCILESS", "FRENZY KILL", "RUTHLESS", "SUPER KILL", "RELENTLESS", "BRUTAL",
]


static func play(chime: AudioStreamPlayer, medal: String) -> void:
	chime.pitch_scale = pitch(medal)
	if Mixer.play(chime) and medal in SPOKEN:
		chime.get_tree().call_group(&"announcer", &"announce", line(medal))


static func pitch(medal: String) -> float:
	return pow(2.0, float(STEPS.get(medal, 0)) / 12.0)


static func line(medal: String) -> String:
	return LINE + medal.to_lower().replace(" ", "_")


## 아나운서의 일 둘 가운데 더 드문 메달인지. 메달이 아니면 -1이다.
static func rarity(event: String) -> int:
	return SPOKEN.find(event.trim_prefix(LINE).to_upper().replace("_", " "))
