extends Node
## 게임 한 판(팀 데스매치)을 진행한다. 실행 방식은 네 가지다.
## - LOCAL_MATCH: 서버 없이 봇과 대전한다(기본값). 서버와 같은 판정 코드를 한 프로세스에서 돌린다.
## - RANGE: 혼자 사격장에서 더미를 쏜다(--range).
## - SERVER: 권위 서버. 클라이언트 입력으로 플레이어를 움직이고, 판정하고, 스냅샷을 보낸다.
## - CLIENT: 자기 플레이어를 먼저 움직여 보이고(예측) 서버 결과와 다르면 되돌려 다시 계산한다(보정).
##   다른 플레이어는 조금 과거 시점으로 보간해 그린다.
##
## 서버는 탄 판정 때 쏜 사람이 화면에서 보던 시점으로 상대 위치를 되감는다(지연 보상).
##
## 명령줄 인자(godot ... -- 뒤에 붙인다):
##   --range                     사격 연습장
##   --mode=tdm|dom|kc|hp|ffa|gun|rotate 방식: 팀 데스매치(기본), 점령전, 킬 컨펌드, 하드포인트,
##                               개인전, 건 게임, 돌아가며
##   --rules=<코드>              커스텀 게임 규칙(메뉴의 CUSTOM에서 만든 공유 코드). --mode와 --bots를 대신한다
##   --difficulty=easy|normal|hard|veteran 봇 난이도
##   --bots=5                    봇 수(로컬 대전 기본 5, 서버 기본 0)
##   --seed=<n>                  난수 씨앗을 정한다. --fixed-fps와 함께면 같은 경기가 되풀이된다
##   --spectate                  로컬 대전을 사람 없이 봇끼리만 진행(자동 테스트)
##   --server --port=7777        서버로 실행
##   --connect=127.0.0.1:7777    서버에 접속 (wss://host/path 형식도 가능, 웹은 주소창에 ?connect=...)
##   --map=res://...tscn         맵 지정
##   --bot=strafer|shooter|runner 사람 대신 봇이 조작(자동 테스트)
##   --vote=1 --propose=<코드>   그 봇이 다음 판 투표에서 고를 번호와, 제안할 규칙 코드(자동 테스트)
##   --net-delay-ms=50           나쁜 회선 흉내(자동 테스트). 흔들림과 막힘은 game/net/test_line.gd
##   --no-lagcomp                지연 보상 끄기(비교 테스트)
##   --protocol=1                다른 버전인 척 접속한다(자동 테스트)
##   --speedhack                 입력을 두 배로 보낸다(서버가 막는지 보는 자동 테스트)
##   --match-seconds=90          한 판의 시간(자동 테스트)
##   --perf                      5초마다 프레임 시간과 통신량을 찍는다(웹은 ?perf=1)
##   --exit-after=10             N초 뒤 통계를 출력하고 종료. --crash도 주면 인사 없이 죽는다(자동 테스트)
##   --expect-...                종료 시 검증할 조건(자동 테스트)

enum Mode { RANGE, LOCAL_MATCH, SERVER, CLIENT }

const Protocol := preload("res://game/net/net_protocol.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const Effects := preload("res://game/fx/effects.gd")
const Authority := preload("res://game/net/authority.gd")
const SessionCombat := preload("res://game/net/session_combat.gd")
const MatchFlow := preload("res://game/net/match_flow.gd")
const Connector := preload("res://game/net/connector.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Catalog := preload("res://maps/catalog.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const Armory := preload("res://game/weapons/armory.gd")
const FrameGovernor := preload("res://game/core/frame_governor.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const NetClient := preload("res://game/net/net_client.gd")
const NetServer := preload("res://game/net/net_server.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const XpTracker := preload("res://game/match/xp_tracker.gd")
const Progression := preload("res://game/core/progression.gd")
const Names := preload("res://game/core/names.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const FlashBlind := preload("res://game/fx/flash_blind.gd")
const ScriptBot := preload("res://game/bots/script_bot.gd")
const BotDirector := preload("res://game/bots/bot_director.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const Roster := preload("res://game/match/roster.gd")
const ZoneMarker := preload("res://game/match/zone_marker.gd")
const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const SessionReport := preload("res://game/net/session_report.gd")
const MainMenu := preload("res://game/ui/main_menu.gd")
const LoadingScreen := preload("res://game/ui/loading_screen.gd")
const PerfLog := preload("res://game/core/perf_log.gd")
const AssetPack := preload("res://game/core/asset_pack.gd")
const PauseMenu := preload("res://game/ui/pause_menu.gd")
## 이 인자가 하나라도 있으면 메뉴 없이 바로 시작한다(서버, 자동 테스트, 웹 주소창 접속).
const DIRECT_START_ARGS := [
	"server", "connect", "range", "spectate", "bots", "bot", "exit-after", "rules",
]
const PLAYER_SCENE := preload("res://game/player/player.tscn")
const DEFAULT_MAP_NAME := "depot"
const RANGE_MAP := "res://maps/graybox/graybox.tscn"
const HISTORY_SIZE := 64
## 봇의 번호는 여기서부터. 접속한 사람의 번호는 훨씬 크다.
const BOT_ID := 1000
const LOCAL_ID := 1
## 화면 글자를 다시 그리는 간격(틱). 체력처럼 눈에 띄는 칸이 바뀌면 기다리지 않는다.
const HUD_INTERVAL := 6
const URGENT := [
	MatchStatus.Field.HEALTH, MatchStatus.Field.ALIVE, MatchStatus.Field.KILLS,
	MatchStatus.Field.SCORE_A, MatchStatus.Field.SCORE_B, MatchStatus.Field.OVER,
]
const ModeLine := preload("res://game/match/mode_line.gd")
const NextMatch := preload("res://game/net/next_match.gd")
const Playlist := preload("res://game/match/playlist.gd")
const QuickMatch := preload("res://game/match/quick_match.gd")
const RangeCourse := preload("res://game/match/range_course.gd")
const MatchView := preload("res://game/net/match_view.gd")
const MatchClock := preload("res://game/match/match_clock.gd")
const Vitals := preload("res://game/match/vitals.gd")
const SpawnPicker := preload("res://game/match/spawn_picker.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")

## 한 번이라도 경기에서 시작 화면으로 나왔는지. 화면을 다시 불러와도 남는다.
static var _left_game := false

var mode := Mode.LOCAL_MATCH
var stats := {
	"connected": false,
	"grenades": 0,
	"blast_hits": 0,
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
}
## 판과 판 사이의 흐름(match_flow.gd). 점수와 봇의 수도 거기 있다.
var flow: MatchFlow
## 서버가 벅차서 줄인 봇의 수(net_server.gd).
var fewer_bots := 0

var _args := {}
var _started := false
var _menu: MainMenu
var _pause: PauseMenu
var _map: Node
## 맵을 받거나 짓는 동안의 화면. 떠 있는 동안 경기는 멈춘다(접속한 쪽은 가만히 서 있는다).
var _loading: LoadingScreen
## 마지막으로 바꾸라고 한 맵. 받는 사이에 또 바뀌면 앞의 것은 버린다.
var _wanted_map := ""
var _tick := 0
var _elapsed := 0.0
## 첫 틱의 벽시계(ms). 자동 테스트가 제 속도로 돌았는지 본다.
var _began := 0
var _exit_after := 0.0
var _bot: ScriptBot
var _local = null
# 판정 권한이 있는 쪽(서버, 로컬 대전)의 참가자 목록.
# id -> {kind("peer"|"bot"|"local"), player, team, bot, avatar, queue, last_seq, queued_seq,
#        history, respawn, kills, deaths}
var _peers := {}
var _clock := MatchClock.new()
var _director := BotDirector.new()
## 서버에 접속한 쪽의 예측과 보간. 접속했을 때만 있다.
var _client: NetClient
## 접속을 받는 쪽의 통신. 서버일 때만 있다.
var _server: NetServer
## 지난번에 화면에 그린 상태(혼자 하는 경기).
var _shown: Array = []
## 경기 방식별 규칙(팀 데스매치, 점령전, 킬 컨펌드). 판정 권한이 있는 쪽이 갱신한다.
var _rules := MatchRules.new()
var _view := MatchView.new()
var _grenades := Grenades.new()
var _streaks := Killstreaks.new()
var _spawns := SpawnPicker.new()
var _combat := SessionCombat.new(self)
var _team_scores: Array:
	get:
		return flow.scores
	set(value):
		flow.scores = value


func _init() -> void:
	flow = MatchFlow.new(self, _clock, _rules, _spawns)


func _ready() -> void:
	var window := get_tree().root
	Settings.apply_ui_scale(window)
	Options.apply_frame_rate()
	var rescale := Settings.apply_ui_scale.bind(window)
	if not window.size_changed.is_connected(rescale):
		window.size_changed.connect(rescale)
	_args = LaunchArgs.parse()
	LaunchArgs.seed_luck(_args)
	var governor := FrameGovernor.new()
	governor.strained.connect(_on_strained)
	add_child(governor)
	if DisplayServer.get_name() != "headless":
		GunModels.warm_up(Armory.WEAPONS.map(func(gun: Resource) -> String: return gun.model_path))
	flow.args = _args
	add_child(_grenades)
	_grenades.exploded.connect(_on_grenade_exploded)
	_grenades.body_of = _body_of
	_combat.watch(_grenades)
	_view.smoke = _grenades.smoke
	_director.smoke = _grenades.smoke
	if _left_game:
		# 링크(?connect=, ?bots=, ?rules=)로 들어왔다가 나온 뒤에는 다시 시작하지 않고 시작 화면을 보여 준다.
		for key: String in ["connect", "bots", "rules"]:
			_args.erase(key)
	if _args.has("perf"):
		add_child(PerfLog.new())
	_exit_after = float(_args.get("exit-after", "0"))
	_combat.lag_comp = not _args.has("no-lagcomp")
	if _args.has("bot"):
		_bot = ScriptBot.new(str(_args["bot"]))
		_bot.wants_vote = int(_args.get("vote", "-1"))
		_bot.wants_rules = str(_args.get("propose", ""))
	var direct := OS.has_feature("dedicated_server")
	for key: String in DIRECT_START_ARGS:
		direct = direct or _args.has(key)
	# 메뉴는 배경을 따로 그리므로 가벼운 맵만 깔아 둔다. 서버에 접속할 때도 맵은 서버가 알려 준다.
	# 웹에서 아직 받지 않은 맵도 깔지 않는다. 바로 시작하는 주소(?map=harbor&bots=5)는 받은 뒤에 바꾼다.
	var bare := not _args.has("map") and (not direct or _args.has("range"))
	var first := str(_args.get("map", DEFAULT_MAP_NAME))
	bare = bare or not AssetPack.has_map(first)
	_load_map(RANGE_MAP if bare else Catalog.path(first))
	if direct:
		_start_from_args()
	else:
		_menu = MainMenu.new()
		_menu.start_requested.connect(_on_start_requested)
		add_child(_menu)
		# 커스텀 게임 링크(?custom=코드)로 들어오면 그 규칙을 펼쳐 둔다.
		var shared: CustomRules = CustomCode.decode(str(_args.get("custom", "")))
		if shared != null:
			_menu.custom.load_rules(shared)
			_menu.show_section("custom")


func _load_map(path: String) -> void:
	if _map != null:
		remove_child(_map)
		_map.queue_free()
	_map = load(path).instantiate()
	add_child(_map)
	_director.use_map(_map)


## 맵을 바꾼다(판 사이의 맵 순환, 서버가 알려 준 맵). 같은 맵이면 아무것도 하지 않는다.
## 화면이 있으면 불러오는 화면을 덮고, 웹이면 맵 파일을 받는 동안 기다린다. 화면이 없으면 곧바로 끝난다.
func _change_map(map_name: String, heading := "") -> void:
	# 같은 맵이어도 남긴다: 접속 확인(CI의 휴대폰 접속 검사)이 이 줄을 본다.
	print("map: %s" % map_name)
	_wanted_map = map_name
	# 맵을 받는 동안 서버가 알려 줄 연기까지 지우지 않게 먼저 치운다.
	_grenades.clear()
	if Catalog.path(map_name) == _map.scene_file_path:
		# 다른 맵을 받던 중에 되돌아왔으면 그 맵은 버린다.
		if _loading != null:
			_loading.close()
			_loading = null
		return
	if DisplayServer.get_name() != "headless" and not await _wait_for_map(map_name, heading):
		return
	_load_map(Catalog.path(map_name))
	_apply_quality()
	_view.clear_zones()
	_rules.change_map(_map)


## 불러오는 화면을 띄우고 맵 파일을 기다린다. 그사이 다른 맵으로 바뀌었거나 받지 못했으면 false.
func _wait_for_map(map_name: String, heading: String) -> bool:
	if _loading != null:
		_loading.queue_free()
	var screen := LoadingScreen.new()
	_loading = screen
	add_child(screen)
	screen.setup(map_name, heading)
	if not AssetPack.has_map(map_name):
		screen.progress = 0.0
		screen.offer_back()
		screen.cancelled.connect(_return_to_menu)
	var arrived: bool = await AssetPack.fetch_map(get_tree(), map_name)
	# 화면이 한 번 그려진 뒤에 맵을 짓는다(짓는 동안은 멈춘다).
	for frame in 2:
		await get_tree().process_frame
	if _loading != screen:
		return false
	_loading = null
	screen.close()
	if not arrived:
		MainMenu.notice = "Could not download the map. Check your connection."
		_return_to_menu()
	return arrived


func is_loading() -> bool:
	return _loading != null


## 세부 규칙을 바꾼다. 서버는 --rules나 다음 판의 투표로, 클라이언트는 서버가 맵 이름에 붙여 보낸
## 코드로 정해진다.
func _use_rules(custom: CustomRules) -> void:
	_rules.custom = custom
	_view.custom = custom
	_streaks.use_rules(custom)
	if _local != null and mode == Mode.CLIENT:
		_local.apply_rules(custom)
	for entry: Dictionary in _peers.values():
		Authority.use_rules(entry, custom)


func is_started() -> bool:
	return _started


func local_player():
	return _local


func menu() -> MainMenu:
	return _menu


func pause_menu() -> PauseMenu:
	return _pause


func _start_from_args() -> void:
	_started = true
	flow.difficulty = str(_args.get("difficulty", "normal"))
	var bots := int(_args.get("bots", "0" if _args.has("server") else "5"))
	var game_mode := str(_args.get("mode", "tdm"))
	if _args.has("rules"):
		var custom: CustomRules = CustomCode.decode(str(_args["rules"]))
		if custom == null:
			printerr("bad --rules code: %s" % _args["rules"])
			get_tree().quit(1)
			return
		_use_rules(custom)
		game_mode = str(custom.value("mode"))
		bots = custom.bot_total()
		await _change_map(str(_args.get("map", custom.value("map"))))
	elif not _args.has("connect") and not _args.has("range"):
		var map_name := str(_args.get("map", DEFAULT_MAP_NAME))
		if not AssetPack.has_map(map_name):
			await _change_map(map_name, ModeLine.title(game_mode))
	_set_game_mode(game_mode)
	if _args.has("server") or OS.has_feature("dedicated_server"):
		_start_server(int(_args.get("port", str(Protocol.DEFAULT_PORT))))
		flow.add_bots(bots)
	elif _args.has("connect"):
		_start_client(str(_args["connect"]))
		# 주소창의 ?connect= 링크로 바로 들어온 사람도 일시 정지 화면을 쓸 수 있어야 한다.
		if DisplayServer.get_name() != "headless":
			_add_pause_menu()
	elif _args.has("range"):
		_start_range()
	else:
		mode = Mode.LOCAL_MATCH
		if not _args.has("spectate"):
			_local = add_participant(LOCAL_ID, "local")["player"]
			_start_xp()
		flow.add_bots(bots)


func _on_start_requested(kind: String, options: Dictionary) -> void:
	# 사격장에서 바로 시작할 때는 메뉴가 없다.
	if _menu != null:
		_menu.queue_free()
		_menu = null
	_started = true
	match kind:
		"join":
			_start_client(str(options["address"]))
		"range":
			_load_map(RANGE_MAP)
			_start_range()
		"custom":
			var custom: CustomRules = options["rules"]
			_use_rules(custom)
			_start_local(str(custom.value("map")), str(custom.value("mode")), custom.bot_total())
		_:
			flow.difficulty = str(options.get("difficulty", Settings.difficulty()))
			_start_local(str(options.get("map", "depot")), str(options.get("mode", "tdm")),
				int(options.get("bots", 5)))
	_apply_quality()
	if _pause == null:
		_add_pause_menu()


## 서버 없이 봇과 하는 경기.
func _start_local(map_name: String, game_mode: String, bots: int) -> void:
	await _change_map(map_name, ModeLine.title(game_mode))
	if _wanted_map != map_name:
		return
	mode = Mode.LOCAL_MATCH
	_set_game_mode(game_mode)
	_local = add_participant(LOCAL_ID, "local")["player"]
	Authority.choose_primary(_peers[LOCAL_ID], _saved_primary(), _rules)
	_start_xp()
	flow.add_bots(bots)


## 사격 연습장: 혼자서 과녁을 쏜다. 고른 주무기를 들고 시작한다.
func _start_range() -> void:
	mode = Mode.RANGE
	if _map.has_method("spawn_offline_targets"):
		_map.call("spawn_offline_targets")
	_local = _spawn_player(true, 0)
	_local.set_primary(_saved_primary())
	var course := RangeCourse.new(_local, _grenades, _map)
	course.start_requested.connect(_leave_range)
	_local.add_child(course)


## 사격장의 START MATCH: PLAY 판에서 마지막으로 고른 경기를 시작한다.
func _leave_range() -> void:
	_local.queue_free()
	_local = null
	var wanted := QuickMatch.request(QuickMatch.saved())
	_on_start_requested(wanted[0], wanted[1])


func _add_pause_menu() -> void:
	_pause = PauseMenu.new()
	_pause.visible = false
	_pause.local_player = local_player
	_pause.choose_primary = choose_primary
	_pause.menu_requested.connect(_return_to_menu)
	_pause.colors_changed.connect(_recolor_avatars)
	_pause.custom_rules = func(): return _rules.custom if _rules.custom.custom else null
	if mode == Mode.CLIENT:
		_pause.propose = _propose
	add_child(_pause)


## 점령전은 맵에 거점이 있을 때만 켠다. 없으면 팀 데스매치로 진행한다. 커스텀 게임이 아니면 방식마다
## 정해 둔 규칙(playlist.gd)을 쓴다.
func _set_game_mode(game_mode: String) -> void:
	_rules.setup(game_mode, _map)
	if not _rules.custom.custom:
		_use_rules(Playlist.rules_for(_rules.mode))
	flow.start_clock()


func _apply_quality() -> void:
	Settings.apply_quality(_map, get_viewport())


func _return_to_menu() -> void:
	_left_game = true
	multiplayer.multiplayer_peer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()


## 기기가 벅차면 봇이 판단을 덜 자주 한다. 혼자 하는 경기에서만: 서버의 봇은 접속한 기기와 상관없다.
func _on_strained(on: bool) -> void:
	var tired := on and mode == Mode.LOCAL_MATCH
	_director.brain_ticks = BotDirector.TIRED_BRAIN_TICKS if tired else BotDirector.BRAIN_TICKS


func _physics_process(delta: float) -> void:
	if not _started:
		return
	# 혼자 하는 봇 대전은 일시 정지하면 실제로 멈춘다. 네트워크 대전은 멈출 수 없다.
	if mode == Mode.LOCAL_MATCH and _pause != null and _pause.visible:
		return
	if _loading != null:
		_loading.progress = AssetPack.progress(_wanted_map)
		if mode != Mode.CLIENT:
			return
	_tick += 1
	_elapsed += delta
	if _began == 0:
		_began = Time.get_ticks_msec()
	match mode:
		Mode.SERVER, Mode.LOCAL_MATCH:
			_tick_authority(delta)
		Mode.CLIENT:
			if _client.tick(_local, _view, delta):
				_present(_client.status, _client.score_rows, multiplayer.get_unique_id())
				if _bot != null:
					_local.hud.wants_next = _bot.speak(
						_client.status[MatchStatus.Field.NEXT], _elapsed, _cast_vote, _propose)
			if _local != null:
				_local.hud.link.follow(_client.late_for(), _view.own_ping, delta)
		_:
			if _local != null:
				_local.simulate(next_cmd(delta), delta)
	_grenades.tick(delta)
	if _local != null:
		var client := mode == Mode.CLIENT
		_view.track_others(_local, _client.avatars if client else _peers, client)
	if _exit_after > 0.0 and _elapsed >= _exit_after:
		_finish()


func _process(_delta: float) -> void:
	if _pause != null:
		# 접속 중에는 접속 안내 화면(BACK 버튼)이 대신한다.
		_pause.visible = _local != null and _pause.wanted(_local)
	if not _started or mode != Mode.CLIENT:
		return
	_client.draw(Engine.get_physics_interpolation_fraction())


# ---------------------------------------------------------------- 공통


func _spawn_player(local: bool, spawn_index: int):
	var player = PLAYER_SCENE.instantiate()
	player.is_local = local
	player.auto_simulate = false
	if not local or _bot != null:
		player.view_from_cmd = true
		player.require_mouse_capture = false
	add_child(player)
	if local:
		player.hud.result.voted.connect(_cast_vote)
	player.apply_rules(_rules.custom)
	_place_at(player, _map.call("spawn_point", spawn_index))
	return player


func _place_at(player, spawn: Transform3D) -> void:
	player.global_position = spawn.origin
	player.rotation.y = spawn.basis.get_euler().y
	player.velocity = Vector3.ZERO


## 내 캐릭터의 이번 틱 입력. 자동 테스트에서는 봇이 만든다.
func next_cmd(delta: float) -> InputCmd:
	if _bot == null:
		return _local.gather_cmd()
	var targets: Array = _client.target_positions() if _client != null else []
	return _bot.make_cmd(delta, _local.eye_position(), targets)


# ---------------------------------------------------------------- 서버


func _start_server(port: int) -> void:
	_server = NetServer.new(self)
	_server.smoke = _grenades.smoke
	if _server.listen(port):
		mode = Mode.SERVER
	else:
		get_tree().quit(1)


## 접속한 사람의 첫 인사: [버전, 이름, 로드아웃]. 이것을 받아야 판에 넣는다.
## 이름이 가장 앞이라 RPC 번호가 늘 0이다(고도는 이름순으로 번호를 매긴다). 그래서 다른 버전끼리도 통한다.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_0_hello(version: int, wanted_name: String, loadout: int) -> void:
	if _server != null:
		_server.welcome(multiplayer.get_remote_sender_id(), version, wanted_name, loadout)


@rpc("authority", "call_remote", "reliable")
func _rpc_1_refused(reason: String) -> void:
	stats["refused"] = reason
	_on_connection_lost(reason)


## 참가자를 만들어 팀(Roster.team_for, 보통은 인원이 적은 쪽)에 넣는다.
func add_participant(id: int, kind: String) -> Dictionary:
	var team := Roster.team_for(_rules, kind, id - BOT_ID, _peers, mode == Mode.LOCAL_MATCH)
	var player = _spawn_player(kind == "local", 0)
	if kind != "local":
		player.view_from_cmd = true
		player.require_mouse_capture = false
	player.weapon.fired.connect(_on_participant_fired.bind(id))
	_combat.attach(player, id)
	var entry := Authority.new_entry(kind, player, team, Names.first_name(id, kind))
	# 같은 프로세스에서 화면에 보여야 하는 다른 참가자에게는 임시 몸체를 붙인다.
	if mode == Mode.LOCAL_MATCH and kind != "local":
		var avatar := RemoteAvatar.new()
		player.add_child(avatar)
		entry["avatar"] = avatar
	_peers[id] = entry
	Roster.enlist(_rules, entry, _team_scores)
	Authority.arm(entry)
	place(entry, id)
	_recolor_avatars()
	stats["peak_players"] = maxi(stats["peak_players"], _peers.size())
	return entry


## 나간 사람을 판에서 뺀다. 판에 없던 사람이면 false.
func remove_participant(id: int) -> bool:
	if not _peers.has(id):
		return false
	_peers[id]["player"].queue_free()
	_peers.erase(id)
	_director.remove_bot(id)
	return true


func map_name() -> String:
	return Catalog.name_of(_map.scene_file_path)


## 참가자가 발사했을 때: 총소리를 들려주고(소음기면 작게, 미니맵에 안 뜨게) 리스폰 보호를 푼다.
func _on_participant_fired(_kick: Vector2, id: int) -> void:
	if not _peers.has(id):
		return
	var entry: Dictionary = _peers[id]
	entry["fired"] = true
	var quiet: bool = entry["player"].weapon.data.suppressed
	entry["fired_at"] = int(entry.get("fired_at", 0)) if quiet else Time.get_ticks_msec()
	entry["protected"] = 0.0
	entry["swap_left"] = 0.0
	if entry["avatar"] != null:
		entry["avatar"].follow(entry["player"])
		entry["avatar"].play_shot(quiet)


## 태어날 자리로 옮긴다. 개인전, 생존의 적, 감염자는 맵 전체에서 고른다.
func place(entry: Dictionary, id: int) -> void:
	var team := int(entry["team"])
	_place_at(entry["player"], _spawns.choose(_map, _peers, id, team,
		Roster.spawns_anywhere(_rules, team), SpawnPicker.goals(_rules, team)))


func _recolor_avatars() -> void:
	if _peers.has(LOCAL_ID):
		_view.own_team = int(_peers[LOCAL_ID]["team"])
	for id: int in _peers:
		var avatar: RemoteAvatar = _peers[id]["avatar"]
		if avatar != null:
			avatar.set_color(_view.relative_color(int(_peers[id]["team"])))
			avatar.set_tag(_peers[id]["name"], int(_peers[id]["team"]) == _view.own_team)


## 클라이언트가 보낸 입력을 받는다. 보낸 쪽을 믿지 않고 형식, 순서, 양을 모두 검사한다.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(data: Array) -> void:
	if _server != null:
		_server.take_input(multiplayer.get_remote_sender_id(), data)


## 판정 권한이 있는 쪽의 한 틱. 서버와 로컬 대전이 함께 쓴다.
func _tick_authority(delta: float) -> void:
	if _server != null and _server.rests():
		return
	if flow.tick(delta, _local != null and _local.hud.wants_next):
		_start_new_match()
	_combat.armed = not _clock.is_over()
	if _rules.teams_changed:
		_rules.teams_changed = false
		_recolor_avatars()
	_spawns.tick(delta)
	for bomb: Array in _streaks.tick(_peers, delta):
		_on_grenade_exploded(bomb[0], bomb[1], "airstrike")
	_director.tick(_peers, _rules, _grenades, _streaks, delta)
	var frozen := _clock.frozen()
	for id: int in _peers:
		var entry: Dictionary = _peers[id]
		var player = entry["player"]
		if not player.alive and (not frozen or _rules.elimination != null):
			entry["respawn"] = float(entry["respawn"]) - delta
			if float(entry["respawn"]) <= 0.0 and Roster.may_respawn(_rules, entry):
				flow.respawn(id, entry)
		player.health = Vitals.regenerate(player.health, Authority.max_health(entry),
			float(entry["since_damage"]), delta, _rules.custom.regen())
		match str(entry["kind"]):
			"peer":
				_server.simulate(entry, delta, frozen, _combat)
			"bot":
				_combat.view_tick = float(_tick)
				var cmd := InputCmd.new()
				if not frozen and player.alive:
					cmd = _director.command(_peers, id, _rules, delta)
				player.simulate(cmd, delta)
			_:
				_combat.view_tick = float(_tick)
				var cmd: InputCmd = player.gather_cmd()
				if frozen:
					cmd.move = Vector2.ZERO
					cmd.buttons = 0
				player.simulate(cmd, delta)
		_combat.check_fall(id, entry)
		Authority.tick_entry(entry, _tick, delta, HISTORY_SIZE)
		if entry["avatar"] != null:
			entry["avatar"].follow(player)
	if mode == Mode.SERVER:
		_server.tick(delta)
	elif _local != null:
		_update_local_hud()


func _start_new_match() -> void:
	_grenades.clear()
	_rules.reset()
	_streaks.reset(_peers)
	_director.reset()
	var plan := flow.next.take(map_name(), _peers)
	await _change_map(plan["map"], ModeLine.title(plan["mode"]))
	var changed := not NextMatch.same(plan["rules"], _rules.custom)
	if changed:
		_use_rules(plan["rules"])
	flow.open_match(_map, plan["mode"], changed)
	if _server != null:
		_server.announce_match(plan["map"])


## 결과 화면에서 다음 판을 골랐다(next_vote.gd의 후보 번호).
func _cast_vote(choice: int) -> void:
	if mode == Mode.CLIENT:
		_rpc_vote.rpc_id(1, choice)
	elif _peers.has(LOCAL_ID):
		flow.next.vote.cast(_peers[LOCAL_ID], choice)


## 서버에 다음 판의 규칙 코드를 제안한다.
func _propose(code: String) -> void:
	if mode == Mode.CLIENT:
		_rpc_propose.rpc_id(1, code)


func status_of(entry: Dictionary) -> Array:
	return MatchStatus.build(entry, _peers, _rules, _streaks, _clock, _team_scores,
		flow.next.status_for(entry, map_name(), _peers))


## 혼자 하는 경기의 화면. 글자와 점수판은 HUD_INTERVAL마다, 눈에 띄는 칸이 바뀌면 바로 다시 그린다.
func _update_local_hud() -> void:
	var status := status_of(_peers[LOCAL_ID])
	var urgent := URGENT.any(func(field: int) -> bool:
		return _shown.is_empty() or _shown[field] != status[field])
	if not urgent and _tick % HUD_INTERVAL != 0:
		return
	_shown = status
	_present(status, Authority.score_rows(_peers), LOCAL_ID)


func _present(status: Array, rows: Array, own_id: int) -> void:
	_local.hud.result.can_skip = mode in [Mode.LOCAL_MATCH, Mode.CLIENT]
	_local.hud.result.online = mode == Mode.CLIENT
	_view.present(self, _local.hud, _map, status, rows, own_id)
	_local.hud.set_health(_local.health, _local.max_health)


func _on_grenade_exploded(owner_id: int, at: Vector3, kind: String) -> void:
	if mode != Mode.CLIENT:
		_combat.explode(owner_id, at, kind)


## 살아 있는 참가자의 몸(붙은 점착 폭탄이 따라간다). 없거나 쓰러졌으면 null.
func _body_of(id: int) -> Node3D:
	var body: Node3D = _peers[id]["player"] if _peers.has(id) else null
	if mode == Mode.CLIENT:
		body = _local if id == multiplayer.get_unique_id() else _client.avatars.get(id)
	return body if body != null and body.get("alive") else null


# 아래는 session_combat.gd가 부른다.


func peers() -> Dictionary:
	return _peers


func rules() -> MatchRules:
	return _rules


func streaks() -> Killstreaks:
	return _streaks


func director() -> BotDirector:
	return _director


func tick_number() -> int:
	return _tick


## 한 사람에게 이 노드의 RPC를 보낸다.
func send_to(id: int, method: StringName, arguments: Array) -> void:
	callv("rpc_id", [id, method] + arguments)


## 던진 것에 생긴 일(던짐, 붙음, 연기)을 접속한 모두에게 알린다.
func tell_all(method: StringName, arguments: Array) -> void:
	if _server != null:
		_server.to_all(method, arguments)


## kill은 [죽인 사람, 죽은 사람, 죽인 사람의 팀, 헤드샷, [원인(총이면 빈 글자), 무기 번호]].
func announce_kill(kill: Array) -> void:
	if mode == Mode.LOCAL_MATCH:
		var hud = _local.hud if _local != null else null
		_view.learn_names(Authority.score_rows(_peers))
		_view.show_kill(hud, kill[0], kill[1], kill[2], kill[3], LOCAL_ID, kill[4])
		return
	_server.to_all(&"_rpc_kill", [kill, Authority.score_rows(_peers)])


# ---------------------------------------------------------------- 클라이언트


func _start_client(address: String) -> void:
	mode = Mode.CLIENT
	_client = NetClient.new(self, stats, _args.has("perf"))
	_client.line = NetClient.TestLine.new(_args)
	_client.speedhack = _args.has("speedhack")
	var connector := Connector.new()
	add_child(connector)
	connector.connected.connect(_on_connected)
	connector.failed.connect(_on_connection_lost)
	connector.start(address)


func _on_connected() -> void:
	stats["connected"] = true
	_local = _spawn_player(true, 0)
	_local.weapon.resolve_shot = _client_resolve_shot
	_rpc_0_hello.rpc_id(1, int(_args.get("protocol", Protocol.VERSION)),
		Names.saved() if _bot == null else "Test-" + str(_args["bot"]), _saved_primary())
	_start_xp()
	print("connected as peer %d" % multiplayer.get_unique_id())


func _on_connection_lost(reason: String) -> void:
	printerr("network: %s" % reason)
	if _exit_after > 0.0:
		_finish()
	elif _menu == null and DisplayServer.get_name() != "headless":
		# 사람이 하던 중이면 이유를 알려 주고 시작 화면으로 돌아간다.
		MainMenu.notice = reason
		_return_to_menu()


func _client_resolve_shot(origin: Vector3, direction: Vector3) -> void:
	stats["shots"] += 1
	var reach := _view.avatar_distance(origin, direction)
	if _local.weapon.resolve_visual_only(origin, direction, reach):
		_view.show_own_hit(self, origin + direction * reach, _local.global_position, false, false)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(data: PackedByteArray, changes: Array) -> void:
	if mode == Mode.CLIENT:
		_client.on_snapshot(data, changes)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(headshot: bool, killed: bool, at: Vector3) -> void:
	if mode != Mode.CLIENT or _local == null:
		return
	stats["hits"] += 1
	if killed:
		stats["kills"] += 1
	_local.show_hit(headshot, killed)
	_local.melee_busy = _local.MELEE_BUSY
	_view.show_own_hit(self, at, _local.global_position, headshot, true)


@rpc("authority", "call_remote", "reliable")
func _rpc_damaged(from: Vector3, lost: float) -> void:
	if mode == Mode.CLIENT and _local != null:
		_local.show_damage_from(from, lost)


## 로드아웃 선택(일시 정지 화면). 바로 바뀌었으면 true, 다음 리스폰 때 바뀌면 false.
## 서버에 접속 중이면 서버가 정하므로 false를 돌려주고, 바뀐 결과는 스냅샷으로 받는다.
func choose_primary(id: int) -> bool:
	Settings.write(Settings.PRIMARY, id)
	var code := Progression.allowed_code(
		Armory.Attachments.saved_code(id), Armory.DEFAULT_PRIMARY)
	if mode == Mode.CLIENT:
		_rpc_loadout.rpc_id(1, code)
	elif mode == Mode.RANGE and _local != null:
		_local.set_primary(code)
		return true
	elif _peers.has(LOCAL_ID):
		return Authority.choose_primary(_peers[LOCAL_ID], code, _rules)
	return false


## 고른 주무기와 부착물(로드아웃 코드). 테스트용 스크립트 봇(--bot)은 설정 대신 --primary와
## --build(부착물 빌드 코드), --kit(장비 코드)을 쓴다. 사람은 레벨이 모자라 잠긴 총을 고를 수 없다.
func _saved_primary() -> int:
	if _bot != null:
		return Armory.Attachments.pack(
			int(_args.get("primary", 0)), int(_args.get("build", 0)), int(_args.get("kit", 0)))
	var saved := int(Settings.read(Settings.PRIMARY, Armory.DEFAULT_PRIMARY))
	return Progression.allowed_code(
		Armory.Attachments.saved_code(saved), Armory.DEFAULT_PRIMARY)


## 경험치와 아나운서(연습장 제외). 테스트용 스크립트 봇과 화면 없는 실행은 경험치를 세기만 하고
## 저장하지 않으며 아나운서도 없다.
func _start_xp() -> void:
	if _local != null:
		var keep := _bot == null and DisplayServer.get_name() != "headless"
		_view.xp = XpTracker.new(_local.hud, keep)
		if keep:
			_view.announcer = Announcer.new()
			add_child(_view.announcer)


## 접속한 뒤에 로드아웃을 바꾼다. 너무 자주 보내면 듣지 않는다.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_loadout(id: int) -> void:
	if _server != null:
		_server.take_loadout(multiplayer.get_remote_sender_id(), id, _elapsed)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote(choice: int) -> void:
	if _server != null:
		_server.take_vote(multiplayer.get_remote_sender_id(), choice)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_propose(code: String) -> void:
	if _server != null:
		_server.take_proposal(multiplayer.get_remote_sender_id(), code)


@rpc("authority", "call_remote", "reliable")
func _rpc_grenade(item: Array) -> void:
	_grenades.callv("throw", item)


## 가까운 누가 핀을 뽑았다. 몸의 상태(스냅샷)에 자리가 없어 따로 온다.
@rpc("authority", "call_remote", "unreliable")
func _rpc_pin(id: int) -> void:
	if _client != null and _client.avatars.has(id):
		_client.avatars[id].pull_pin()


## 점착 폭탄이 누구에게 붙었는지. 사람에게 붙는 것은 서버만 정한다.
@rpc("authority", "call_remote", "reliable")
func _rpc_stuck(number: int, id: int, offset: Vector3) -> void:
	_grenades.stick(number, id, offset)


## 연기 덩이들: [[터진 자리, 지난 시간(초)], ...]. 새로 터졌을 때와, 늦게 들어왔을 때 받는다.
@rpc("authority", "call_remote", "reliable")
func _rpc_smoke(rows: Array) -> void:
	stats["smokes"] += rows.size()
	for row: Array in rows:
		_grenades.add_smoke(row[0], row[1])


@rpc("authority", "call_remote", "reliable")
func _rpc_flashed(amount: float) -> void:
	if _local != null:
		FlashBlind.apply(_local.hud, amount)


@rpc("authority", "call_remote", "reliable")
func _rpc_map(map_name: String) -> void:
	var parts := CustomCode.split_map(map_name)
	_use_rules(parts[1])
	_change_map(parts[0])


@rpc("authority", "call_remote", "reliable")
func _rpc_scores(scores: Array) -> void:
	_client.score_rows = scores
	stats["score_rows"] = scores.size()


@rpc("authority", "call_remote", "reliable")
func _rpc_kill(kill: Array, scores: Array) -> void:
	_client.score_rows = scores
	_view.learn_names(scores)
	if mode == Mode.CLIENT and _local != null:
		var own_id := multiplayer.get_unique_id()
		_view.show_kill(_local.hud, kill[0], kill[1], kill[2], kill[3], own_id, kill[4])


# ---------------------------------------------------------------- 종료와 검증


## 통계를 출력하고, --expect 조건을 검사해 종료 코드로 결과를 알린다.
func _finish() -> void:
	_exit_after = 0.0
	if _args.has("crash"):
		OS.kill(OS.get_process_id())
	SessionReport.collect(stats, _local, _view, _streaks.used,
		_client.remote_span() if _client != null else -1.0)
	var role := "local"
	if mode == Mode.SERVER:
		role = "server"
		stats.merge(_server.totals())
	elif mode == Mode.CLIENT:
		role = "client:%s" % str(_args.get("bot", "human"))
	var fair := SessionReport.fair(_args, _elapsed, (Time.get_ticks_msec() - _began) / 1000.0)
	get_tree().quit(0 if SessionReport.report(role, mode == Mode.CLIENT, fair, stats) else 1)
