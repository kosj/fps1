extends RefCounted
## 참가자 한 명의 기록. 판정 권한이 있는 쪽(서버, 서버 없는 경기)에만 있고, game_session.gd가 번호로 모아 둔다
## (Dictionary[int, Participant]. 접속한 쪽의 다른 사람들은 RemoteAvatar다). 만드는 곳은 Authority.new_entry.
##
## 칸은 모두 여기에 적는다. 전에는 사전이라 쓰는 곳마다 칸을 더했고, 이름을 잘못 적으면 그 줄이 돌 때에야 알았다.
## 이제는 편집기가 칸을 알고, unsafe_property_access 경고를 켜면 스크립트를 읽을 때 걸린다(기본은 꺼져 있고, 이 기록과
## 관계없는 곳에 걸리는 줄이 남아 project.godot에서 켜지 않았다). seats.gd와 match_score.gd는 칸의 이름을 목록으로
## 적어 다루므로, 이름을 바꾸면 거기도 고친다(tests/test_seats.gd가 확인한다).

const CombatBot := preload("res://game/bots/combat_bot.gd")
const PeerLink := preload("res://game/net/peer_link.gd")
## 아직 정하지 않은 로드아웃 코드(wanted)와 속도(base_speed).
const UNSET := -1
## 다음 판 투표를 하지 않았다(next_vote.gd).
const NO_VOTE := -1
## 규칙을 제안한 적이 없다(proposed). 몇 판을 쉬었는지 셀 때 아주 오래전으로 친다.
const NEVER := -1_000_000

# ------------------------------------------------ 누구인지(new_entry가 채운다)

## "local"(이 화면의 사람), "bot", "peer"(접속한 사람).
var kind := ""
var name := ""
## 몸(game/player/player.gd). 형식을 적지 않는다: player.gd가 화면을 거쳐 이 파일을 쓰는 스크립트(match_score.gd,
## killstreaks.gd)를 읽어 서로 물리고, 단위 테스트는 가짜 몸을 넣는다.
var player
## 팀 번호. 개인전은 한 사람이 한 팀이다. 규칙이 옮긴다(roster.gd, infection.gd).
var team := 0
## 레벨, 칭호, 명함(game/core/calling_card.gd). 봇은 0이다.
var badge := 0
## 봇의 머리(bot_director.gd가 붙인다). 사람은 null.
var bot: CombatBot
## 접속한 사람의 통신 상태(net_server.gd가 붙인다). 봇과 혼자 하는 사람은 null.
var link: PeerLink
## 혼자 하는 경기에서 다른 참가자에게 붙이는 몸체(game/player/remote_avatar.gd). player와 같은 까닭으로
## 노드로만 적는다.
var avatar: Node3D

# ------------------------------------------------ 이번 목숨(authority.gd, session_combat.gd)

## 지난 스냅샷 뒤로 쏘았는지. 스냅샷을 만들 때 지운다.
var fired := false
## 마지막으로 소음기 없이 쏜 시각(ms). 미니맵이 읽는다.
var fired_at := 0
## 마지막으로 다친 뒤 지난 시간(초).
var since_damage := 999.0
## 남은 시간(초): 리스폰 보호, 로드아웃을 바로 바꿀 수 있는 동안, 눈부심, 다시 나올 때까지.
var protected := 0.0
var swap_left := 0.0
var blind := 0.0
var respawn := 0.0
## 지연 보상용 지난 위치: [[틱, 발 위치, 낮은 자세인지], ...].
var history: Array = []
## 방금 나를 맞힌 사람(봇만 읽고 지운다). 없으면 0.
var hurt_by := 0
## 쏜 사람마다 준 피해(assists.gd): id -> [피해 합, 마지막으로 맞힌 시각(초)].
var harm := {}
## 쓰러진 사정과 마지막으로 쓰러뜨린 사정(Authority.death_info). 없으면 빈 목록.
var death: Array = []
var last_kill: Array = []

# ------------------------------------------------ 무기와 몸의 규칙

## 고른 로드아웃 코드(attachments.gd)와, 규칙이 바꾼 뒤 이번 목숨에 드는 것. 고르기 전에는 UNSET.
var wanted := UNSET
var primary := 0
## 따로 정한 최대 체력(생존의 적, 감염). 0이면 몸의 것.
var max_health := 0.0
## 생존이 병과에 맞춰 바꾸기 전의 속도와 수류탄 수(survival.gd). 바꾼 적이 없으면 UNSET.
var base_speed := float(UNSET)
var base_frags := UNSET
## 생존의 저거넛인지.
var boss := false
## 남에게 보이는 남다른 모습(net_protocol.gd의 Look): 중화기병, 저거넛, 감염자.
var look := 0
## 봇이 받은 두 벌의 로드아웃과, 지금 것을 들었을 때의 킬과 데스(bot_loadout.gd). 사람은 빈 목록.
var kit: Array = []
var kit_kills := 0
var kit_deaths := 0
## 수류탄을 채워 주는 규칙에서 기다린 시간(초, match_rules.gd).
var refill := 0.0

# ------------------------------------------------ 이번 판의 기록(match_score.gd의 reset이 지운다)

var kills := 0
var deaths := 0
var assists := 0
var assist_xp := 0
## 점령했거나 놓고 해체한 폭탄, 확인하고 거부한 군번줄, 하드포인트에 있던 시간(초).
var captures := 0
var confirms := 0
var denies := 0
var hill_time := 0.0
## 감염에서 생존자로 버틴 시간(초).
var held := 0.0

# ------------------------------------------------ 방식마다의 상태(roster.gd의 enlist)

## 앞으로 더 나올 수 있는 횟수. -1이면 제한이 없다.
var lives := -1
## 건 게임의 단계.
var tier := 0
## 감염의 첫 감염자인지.
var carrier := false
## 섬멸전과 폭탄전에서 마지막으로 나온 라운드(elimination.gd).
var round_in := 0
## 연속 킬, 얻어 두고 쓰지 않은 킬스트릭, 보급받은 횟수(killstreaks.gd).
var streak := 0
var streaks: Array = []
var supplied := 0
## 봇이지만 생존의 우리 편 봇이 사람처럼 따른다(봇을 재는 tests/telemetry/bot_lab.gd만 켠다).
var leads := false

# ------------------------------------------------ 접속한 사람의 요청(net_server.gd)

## 들어온 시각(서버의 초)과, 마지막으로 규칙을 제안한 판.
var joined := 0.0
var proposed := NEVER
## 제안에 대한 답(next_match.gd). 받아들였으면 빈 글자.
var told := ""
## 요청의 종류 -> 마지막으로 받아 준 시각(server_door.gd).
var asked := {}
## 다음 판 투표에서 고른 후보.
var vote := NO_VOTE


## 본인이 고른 로드아웃. 아직 고르지 않았으면 지금 드는 것.
func chosen() -> int:
	return primary if wanted == UNSET else wanted
