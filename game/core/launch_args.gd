extends RefCounted
## 실행 인자. 명령줄의 --이름=값 과, 웹 빌드에서는 주소창의 값(FROM_ADDRESS)을 읽는다.
##
## 명령줄 인자(godot ... -- 뒤에 붙인다):
##   --range                     사격 연습장
##   --mode=tdm|dom|kc|hp|ffa|gun|bomb|rotate 방식: 팀 데스매치(기본), 점령전, 킬 컨펌드, 하드포인트,
##                               개인전, 건 게임, 폭탄전, 돌아가며
##   --rules=<코드>              커스텀 게임 규칙(메뉴의 CUSTOM에서 만든 공유 코드). --mode와 --bots를 대신한다
##   --difficulty=easy|normal|hard|veteran 봇 난이도
##   --bots=5                    봇 수(로컬 대전 기본 5, 서버 기본 0)
##   --seed=<n>                  난수 씨앗을 정한다. --fixed-fps와 함께면 같은 경기가 되풀이된다
##   --spectate                  로컬 대전을 사람 없이 봇끼리만 진행(자동 테스트)
##   --server --port=7777        서버로 실행
##   --room                      친구끼리 쓰는 방: 먼저 들어온 사람이 규칙을 정한다(docs/server.md)
##   --connect=127.0.0.1:7777    서버에 접속 (wss://host/path 형식도 가능, 웹은 주소창에 ?connect=...)
##   --map=res://...tscn         맵 지정
##   --bot=strafer|shooter|runner|thrower|hunter 사람 대신 봇이 조작(자동 테스트)
##   --vote=1 --propose=<코드>   그 봇이 다음 판 투표에서 고를 번호와, 제안할 규칙 코드(자동 테스트)
##   --net-delay-ms=50           나쁜 회선 흉내(자동 테스트). 흔들림과 막힘은 game/net/test_line.gd
##   --no-lagcomp                지연 보상 끄기(비교 테스트)
##   --protocol=1                다른 버전인 척 접속한다(자동 테스트)
##   --speedhack                 입력을 두 배로 보낸다(서버가 막는지 보는 자동 테스트)
##   --match-seconds=90          한 판의 시간(자동 테스트)
##   --perf                      5초마다 프레임 시간과 통신량을 찍는다(웹은 ?perf=1)
##   --print=<글자>              내용 지문(game/net/content_print.gd)을 셈하지 않고 이것으로 한다(자동 테스트)
##   --cut-at=9                  접속하고 9초 뒤에 회선이 끊긴 척한다(다시 붙는지 보는 자동 테스트)
##   --stop-file=<경로>          이 파일이 생기면 접속한 사람들에게 알리고 서버를 끈다(tools/serve.sh)
##   --exit-after=10             N초 뒤 통계를 출력하고 종료. --crash도 주면 인사 없이 죽는다(자동 테스트)
##   --expect-...                종료 시 검증할 조건(자동 테스트)

const Catalog := preload("res://maps/catalog.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
## 주소에서 받는 이름: ?connect=서버, ?custom=규칙 코드, ?map=harbor&mode=dom&bots=9(바로 봇 경기), ?perf=1.
## 공용 서버로 부르는 링크는 값 없이 ?join만 있으면 된다(game/ui/invite.gd).
const FROM_ADDRESS := ["connect", "map", "mode", "bots", "custom", "perf"]
const MAX_BOTS := 11
## 이 인자가 하나라도 있으면 메뉴 없이 바로 시작한다(서버, 자동 테스트, 웹 주소창 접속).
const DIRECT_START_ARGS := [
	"server", "connect", "range", "spectate", "bots", "bot", "exit-after", "rules",
]


## 시작 화면을 거치지 않고 바로 시작하는 실행인지.
static func starts_at_once(args: Dictionary) -> bool:
	return OS.has_feature("dedicated_server") or DIRECT_START_ARGS.any(
		func(key: String) -> bool: return args.has(key))


static func parse() -> Dictionary:
	var args := {}
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--"):
			continue
		var parts := argument.substr(2).split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""
	# 웹 빌드에는 명령줄이 없으므로 주소창의 ?connect=호스트:포트 를 읽는다.
	if OS.has_feature("web"):
		args.merge(from_address(str(JavaScriptBridge.eval("window.location.search", true))), true)
	return args


## --seed=<n>이 있으면 모든 난수(봇의 판단, 스폰 자리, 탄 퍼짐)를 여기 한곳에서 정한다. --fixed-fps와 함께 쓰면
## 같은 번호의 경기는 킬 하나까지 똑같이 되풀이된다(tests/checks.sh의 repeat가 확인한다).
static func seed_luck(args: Dictionary) -> void:
	if args.has("seed"):
		seed(hash("ironyard %s" % args["seed"]))


## 주소의 ? 뒤를 읽는다. 링크는 누구나 만들 수 있으므로, 모르는 이름과 맵과 방식은 버리고 봇 수는 자른다.
static func from_address(query: String) -> Dictionary:
	var args := {}
	for pair in query.trim_prefix("?").split("&", false):
		var parts := pair.split("=", true, 1)
		if parts.size() == 2 and parts[0] in FROM_ADDRESS:
			args[parts[0]] = parts[1].uri_decode()
		elif parts[0] == "join":
			args["connect"] = Protocol.PUBLIC_SERVER
	if args.has("map") and not str(args["map"]) in Catalog.names():
		args.erase("map")
	if args.has("mode") and not str(args["mode"]) in MatchRules.MODES:
		args.erase("mode")
	if args.has("bots"):
		args["bots"] = str(clampi(int(str(args["bots"])), 1, MAX_BOTS))
	return args
