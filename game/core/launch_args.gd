extends RefCounted
## 실행 인자. 명령줄의 --이름=값 과, 웹 빌드에서는 주소창의 값(FROM_ADDRESS)을 읽는다.

const Catalog := preload("res://maps/catalog.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
## 주소에서 받는 이름: ?connect=서버, ?custom=규칙 코드, ?map=harbor&mode=dom&bots=9(바로 봇 경기), ?perf=1.
const FROM_ADDRESS := ["connect", "map", "mode", "bots", "custom", "perf"]
const MAX_BOTS := 11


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
	if args.has("map") and not str(args["map"]) in Catalog.names():
		args.erase("map")
	if args.has("mode") and not str(args["mode"]) in MatchRules.MODES:
		args.erase("mode")
	if args.has("bots"):
		args["bots"] = str(clampi(int(str(args["bots"])), 1, MAX_BOTS))
	return args
