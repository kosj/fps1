extends Node
## 판을 나눠 맡은 스크립트들(session_combat.gd, match_flow.gd, net_server.gd, net_client.gd)이 아는 세션. 부를 수
## 있는 것의 이름과 형식만 있고, 하는 일은 모두 이것을 잇는 game_session.gd에 있다. 저 스크립트들이
## game_session.gd를 바로 읽으면 서로 물린다. 단위 테스트의 가짜 세션도 이것을 잇는다.

enum Mode { RANGE, LOCAL_MATCH, SERVER, CLIENT }

const BotDirector := preload("res://game/bots/bot_director.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Participant := preload("res://game/net/participant.gd")
## 봇의 번호는 여기서부터. 접속한 사람의 번호는 훨씬 크다.
const BOT_ID := 1000

var mode := Mode.LOCAL_MATCH
## 자동 테스트와 기록에 쓰는 수(session_report.gd).
var stats := {
	"connected": false,
	"connects": 0,
	"grenades": 0,
	"blast_hits": 0,
	## 다치게 하는 폭발마다 [터진 횟수, 맞힌 적의 수, 쓰러뜨린 적의 수](공습은 폭탄마다 한 번).
	"lethals": {},
	"flashed": 0,
	"smokes": 0,
	"melee_hits": 0,
	"score_rows": 0,
	"snapshots": 0,
	"ticks": 0,
	"stale_ticks": 0,
	"corrections": 0,
	"max_error": 0.0,
	"shots": 0,
	"hits": 0,
	"kills": 0,
	"remote_travel": 0.0,
	"peak_players": 0,
	"server_shots": 0,
	"server_hits": 0,
	"rejected_inputs": 0,
	"total_kills": 0,
	"matches_finished": 0,
	"zone_captures": 0,
	"tags_confirmed": 0,
	"hill_time": 0,
	"plants": 0,
	"defuses": 0,
	"calls": 0,
}
## 서버가 벅차서 줄인 봇의 수(net_server.gd).
var fewer_bots := 0


# ------------------------------------------------ 참가자


func peers() -> Dictionary[int, Participant]:
	return {}


## 이 화면의 사람(game/player/player.gd). 서버와 관전에서는 null.
func local_player():
	return null


func add_participant(_id: int, _kind: String) -> Participant:
	return null


func remove_participant(_id: int) -> bool:
	return false


func place(_entry: Participant, _id: int) -> void:
	pass


func status_of(_entry: Participant) -> Array:
	return []


# ------------------------------------------------ 판


func rules() -> MatchRules:
	return null


func streaks() -> Killstreaks:
	return null


func director() -> BotDirector:
	return null


func map_name() -> String:
	return ""


func is_loading() -> bool:
	return false


func tick_number() -> int:
	return 0


func next_cmd(_delta: float) -> InputCmd:
	return null


# ------------------------------------------------ 알리기


func send_to(_id: int, _method: StringName, _arguments: Array) -> void:
	pass


func tell_all(_method: StringName, _arguments: Array) -> void:
	pass


func announce_kill(_kill: Array) -> void:
	pass
