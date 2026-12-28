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
##   --mode=tdm|dom|kc|hp|rotate 방식: 팀 데스매치(기본), 점령전, 킬 컨펌드, 하드포인트, 돌아가며
##   --rules=<코드>              커스텀 게임 규칙(메뉴의 CUSTOM에서 만든 공유 코드). --mode와 --bots를 대신한다
##   --difficulty=easy|normal|hard|veteran 봇 난이도
##   --bots=5                    봇 수(로컬 대전 기본 5, 서버 기본 0)
##   --seed=<n>                  봇의 난수 씨앗을 바꾼다(균형 측정용)
##   --spectate                  로컬 대전을 사람 없이 봇끼리만 진행(자동 테스트)
##   --server --port=7777        서버로 실행
##   --connect=127.0.0.1:7777    서버에 접속 (wss://host/path 형식도 가능, 웹은 주소창에 ?connect=...)
##   --map=res://...tscn         맵 지정
##   --bot=strafer|shooter|runner 사람 대신 봇이 조작(자동 테스트)
##   --net-delay-ms=50           클라이언트 송수신에 인위적 지연 추가(자동 테스트)
##   --no-lagcomp                지연 보상 끄기(비교 테스트)
##   --exit-after=10             N초 뒤 통계를 출력하고 종료
##   --expect-...                종료 시 검증할 조건(자동 테스트)

enum Mode { RANGE, LOCAL_MATCH, SERVER, CLIENT }

const Protocol := preload("res://game/net/net_protocol.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const Effects := preload("res://game/fx/effects.gd")
const Authority := preload("res://game/net/authority.gd")
const SessionCombat := preload("res://game/net/session_combat.gd")
const Connector := preload("res://game/net/connector.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Catalog := preload("res://maps/catalog.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Prediction := preload("res://game/net/prediction.gd")
const XpTracker := preload("res://game/match/xp_tracker.gd")
const Progression := preload("res://game/core/progression.gd")
const Names := preload("res://game/core/names.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const FlashBlind := preload("res://game/fx/flash_blind.gd")
const ScriptBot := preload("res://game/bots/script_bot.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const Roster := preload("res://game/match/roster.gd")
const ZoneMarker := preload("res://game/match/zone_marker.gd")
const Settings := preload("res://game/core/settings.gd")
const SessionReport := preload("res://game/net/session_report.gd")
const MainMenu := preload("res://game/ui/main_menu.gd")
const PauseMenu := preload("res://game/ui/pause_menu.gd")
## 이 인자가 하나라도 있으면 메뉴 없이 바로 시작한다(서버, 자동 테스트, 웹 주소창 접속).
const DIRECT_START_ARGS := [
	"server", "connect", "range", "spectate", "bots", "bot", "exit-after", "rules",
]
const PLAYER_SCENE := preload("res://game/player/player.tscn")
const NavGraph := preload("res://game/bots/nav_graph.gd")
const DEFAULT_MAP := "res://maps/depot/depot.tscn"
const RANGE_MAP := "res://maps/graybox/graybox.tscn"
const HISTORY_SIZE := 64
const PENDING_LIMIT := 240
const LOCAL_ID := 1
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
	"melee_hits": 0,
	"score_rows": 0,
	"snapshots": 0,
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

var _args := {}
var _started := false
var _menu: MainMenu
## 점수판 줄(클라이언트는 킬 통보와 함께 받는다). [id, 팀, 킬, 데스, 봇 여부].
var _score_rows: Array = []
var _pause: PauseMenu
var _map: Node
var _tick := 0
var _elapsed := 0.0
var _exit_after := 0.0
var _bot: ScriptBot
var _local = null
# 판정 권한이 있는 쪽(서버, 로컬 대전)의 참가자 목록.
# id -> {kind("peer"|"bot"|"local"), player, team, bot, avatar, queue, last_seq, queued_seq,
#        history, respawn, kills, deaths}
var _peers := {}
var _team_scores: Array = [0, 0]
var _clock := MatchClock.new()
var _nav_points: Array = []
var _navigator: NavGraph
var _last_local_health := Protocol.MAX_HEALTH
## 경기 방식별 규칙(팀 데스매치, 점령전, 킬 컨펌드). 판정 권한이 있는 쪽이 갱신한다.
var _rules := MatchRules.new()
var _view := MatchView.new()
var _grenades := Grenades.new()
var _streaks := Killstreaks.new()
var _spawns := SpawnPicker.new()
var _combat := SessionCombat.new(self)
var _difficulty := "normal"
# 클라이언트 전용
var _seq := 0
## 아직 서버 확인을 받지 못한 입력. 각 항목은 [seq, 입력, 그 입력을 적용한 뒤의 예측 상태].
var _pending: Array = []
var _avatars := {}
var _latest_tick := -1
var _render_tick := 0.0
var _delay_ticks := 0
var _out_queue: Array = []
var _in_queue: Array = []
var _remote_min_x := INF
var _remote_max_x := -INF


func _ready() -> void:
	var window := get_tree().root
	Settings.apply_ui_scale(window)
	var rescale := Settings.apply_ui_scale.bind(window)
	if not window.size_changed.is_connected(rescale):
		window.size_changed.connect(rescale)
	_args = LaunchArgs.parse()
	add_child(_grenades)
	_grenades.exploded.connect(_on_grenade_exploded)
	if _left_game:
		# 링크(?connect=)로 들어왔다가 나온 뒤에는 다시 자동 접속하지 않고 시작 화면을 보여 준다.
		_args.erase("connect")
	_exit_after = float(_args.get("exit-after", "0"))
	_combat.lag_comp = not _args.has("no-lagcomp")
	_delay_ticks = int(round(float(_args.get("net-delay-ms", "0")) * Protocol.TICK_RATE / 1000.0))
	if _args.has("bot"):
		_bot = ScriptBot.new(str(_args["bot"]))
	_load_map(Catalog.path(str(_args.get("map", RANGE_MAP if _args.has("range") else DEFAULT_MAP))))

	var direct := OS.has_feature("dedicated_server")
	for key: String in DIRECT_START_ARGS:
		direct = direct or _args.has(key)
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
	_nav_points = _map.call("nav_points")
	_navigator = null
	if _map.has_method("nav_graph"):
		_navigator = NavGraph.new(_map.call("nav_graph"), _map.get_world_3d())


## 경기 중에 맵을 바꾼다(판 사이의 맵 순환, 서버가 알려 준 맵). 같은 맵이면 아무것도 하지 않는다.
func _change_map(map_name: String) -> void:
	# 같은 맵이어도 남긴다: 접속 확인(CI의 휴대폰 접속 검사)이 이 줄을 본다.
	print("map: %s" % map_name)
	if Catalog.path(map_name) == _map.scene_file_path:
		return
	_load_map(Catalog.path(map_name))
	_apply_quality()
	_view.clear_zones()
	_rules.change_map(_map)
	for id: int in _peers:
		if _peers[id]["bot"] != null:
			_peers[id]["bot"].use_navigator(_navigator)


## 세부 규칙을 바꾼다. 서버는 --rules로, 클라이언트는 서버가 맵 이름에 붙여 보낸 코드로 정해진다.
func _use_rules(custom: CustomRules) -> void:
	_rules.custom = custom
	_view.custom = custom
	_streaks.enabled = bool(custom.value("streaks"))
	if _local != null:
		_local.apply_rules(custom)


func is_started() -> bool:
	return _started


func local_player():
	return _local


func participant_count() -> int:
	return _peers.size()


func menu() -> MainMenu:
	return _menu


func pause_menu() -> PauseMenu:
	return _pause


func _start_from_args() -> void:
	_started = true
	_difficulty = str(_args.get("difficulty", "normal"))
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
		_change_map(str(_args.get("map", custom.value("map"))))
	_set_game_mode(game_mode)
	if _args.has("server") or OS.has_feature("dedicated_server"):
		_start_server(int(_args.get("port", str(Protocol.DEFAULT_PORT))))
		_add_bots(bots)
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
			_local = _add_participant(LOCAL_ID, "local")["player"]
			_start_xp()
		_add_bots(bots)


func _on_start_requested(kind: String, options: Dictionary) -> void:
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
			_difficulty = str(options.get("difficulty", Settings.difficulty()))
			_start_local(str(options.get("map", "depot")), str(options.get("mode", "tdm")),
				int(options.get("bots", 5)))
	_apply_quality()
	_add_pause_menu()


## 서버 없이 봇과 하는 경기.
func _start_local(map_name: String, game_mode: String, bots: int) -> void:
	mode = Mode.LOCAL_MATCH
	_change_map(map_name)
	_set_game_mode(game_mode)
	_local = _add_participant(LOCAL_ID, "local")["player"]
	Authority.choose_primary(_peers[LOCAL_ID], _saved_primary(), _rules)
	_start_xp()
	_add_bots(bots)


## 사격 연습장: 혼자서 과녁을 쏜다. 고른 주무기를 들고 시작한다.
func _start_range() -> void:
	mode = Mode.RANGE
	if _map.has_method("spawn_offline_targets"):
		_map.call("spawn_offline_targets")
	_local = _spawn_player(true, 0)
	_local.set_primary(_saved_primary())


func _add_pause_menu() -> void:
	_pause = PauseMenu.new()
	_pause.visible = false
	_pause.local_player = local_player
	_pause.choose_primary = choose_primary
	_pause.menu_requested.connect(_return_to_menu)
	add_child(_pause)


## 점령전은 맵에 거점이 있을 때만 켠다. 없으면 팀 데스매치로 진행한다.
func _set_game_mode(game_mode: String) -> void:
	_rules.setup(game_mode, _map)
	_start_clock()


## 새 판의 시계. 생존은 첫 물결 전의 쉬는 시간이 있어 카운트다운이 없다.
func _start_clock() -> void:
	_clock.start(float(_rules.custom.value("time")),
		0.0 if _rules.survival != null or _args.has("no-countdown") else MatchClock.COUNTDOWN)


func _apply_quality() -> void:
	Settings.apply_quality(_map, get_viewport())


func _return_to_menu() -> void:
	_left_game = true
	multiplayer.multiplayer_peer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()


func _physics_process(delta: float) -> void:
	if not _started:
		return
	# 혼자 하는 봇 대전은 일시 정지하면 실제로 멈춘다. 네트워크 대전은 멈출 수 없다.
	if mode == Mode.LOCAL_MATCH and _pause != null and _pause.visible:
		return
	_tick += 1
	_elapsed += delta
	match mode:
		Mode.SERVER, Mode.LOCAL_MATCH:
			_tick_authority(delta)
		Mode.CLIENT:
			_tick_client(delta)
		_:
			if _local != null:
				_local.simulate(_next_local_cmd(delta), delta)
	_grenades.tick(delta)
	if _local != null:
		_view.track_others(_local, _avatars if mode == Mode.CLIENT else _peers, mode == Mode.CLIENT)
	if _exit_after > 0.0 and _elapsed >= _exit_after:
		_finish()


func _process(_delta: float) -> void:
	if _pause != null:
		# 접속 중에는 접속 안내 화면(BACK 버튼)이 대신한다.
		_pause.visible = _local != null and not _local.input_active()
	if not _started or mode != Mode.CLIENT:
		return
	var render_tick := _render_tick + Engine.get_physics_interpolation_fraction()
	for id: int in _avatars:
		var avatar: RemoteAvatar = _avatars[id]
		avatar.sample(render_tick)
		if avatar.alive:
			_remote_min_x = minf(_remote_min_x, avatar.position.x)
			_remote_max_x = maxf(_remote_max_x, avatar.position.x)


# ---------------------------------------------------------------- 공통


func _spawn_player(local: bool, spawn_index: int):
	var player = PLAYER_SCENE.instantiate()
	player.is_local = local
	player.auto_simulate = false
	if not local or _bot != null:
		player.view_from_cmd = true
		player.require_mouse_capture = false
	add_child(player)
	player.apply_rules(_rules.custom)
	_place_at(player, _map.call("spawn_point", spawn_index))
	return player


func _place_at(player, spawn: Transform3D) -> void:
	player.global_position = spawn.origin
	player.rotation.y = spawn.basis.get_euler().y
	player.velocity = Vector3.ZERO


func _next_local_cmd(delta: float) -> InputCmd:
	if _bot == null:
		return _local.gather_cmd()
	var targets: Array = []
	for id: int in _avatars:
		var avatar: RemoteAvatar = _avatars[id]
		if avatar.alive:
			targets.append(avatar.position)
	return _bot.make_cmd(delta, _local.eye_position(), targets)


# ---------------------------------------------------------------- 서버


func _start_server(port: int) -> void:
	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_server(port)
	if error != OK:
		printerr("could not listen on port %d (error %d)" % [port, error])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	mode = Mode.SERVER
	print("server listening on port %d" % port)


func _on_peer_connected(id: int) -> void:
	_add_participant(id, "peer")
	_send_map(id, Catalog.name_of(_map.scene_file_path))
	_send_scores()
	print("peer %d joined (%d players)" % [id, _peers.size()])


## 맵을 알린다. 커스텀 게임이면 규칙 코드를 붙여, 클라이언트도 같은 규칙으로 예측하고 그리게 한다.
func _send_map(id: int, map_name: String) -> void:
	_rpc_map.rpc_id(id, CustomCode.map_with_rules(map_name, _rules.custom))


func _on_peer_disconnected(id: int) -> void:
	if not _peers.has(id):
		return
	_peers[id]["player"].queue_free()
	_peers.erase(id)
	_send_scores()
	print("peer %d left (%d players)" % [id, _peers.size()])


func _add_bots(count: int) -> void:
	for index in count:
		var id := 1000 + index
		var entry := _add_participant(id, "bot")
		var bot_seed := (id + int(_args.get("seed", "0"))) * 7919
		var bot := CombatBot.new(bot_seed, entry["player"].rotation.y)
		# 봇은 소총, 기관단총, 산탄총을 든다(저격총은 봇의 조준 방식과 맞지 않아 뺀다).
		# 팀이 번갈아 배정되므로 둘씩 같은 무기를 줘서 양 팀의 무기 구성을 맞춘다.
		Authority.choose_primary(entry, Authority.bot_loadout(index), _rules)
		bot.navigator = _navigator
		bot.set_difficulty(
			_rules.custom.bot_difficulty(index) if _rules.custom.custom else _difficulty
		)
		entry["bot"] = bot
	_rules.players = _peers.size()
	_rules.begin(_peers)


## 참가자를 만들어 팀(Roster.team_for, 보통은 인원이 적은 쪽)에 넣는다.
func _add_participant(id: int, kind: String) -> Dictionary:
	var team := Roster.team_for(_rules, kind, id - 1000, _peers, mode == Mode.LOCAL_MATCH)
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
	player.set_primary(int(entry["primary"]))
	_place_at(player, _pick_spawn(team, id))
	_recolor_avatars()
	stats["peak_players"] = maxi(stats["peak_players"], _peers.size())
	return entry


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
		entry["avatar"].set_weapon(entry["player"].weapon.weapon_id())
		entry["avatar"].play_shot(quiet)


## 태어날 자리. 개인전과 생존의 적은 맵 전체에서 고른다.
func _pick_spawn(team: int, id: int) -> Transform3D:
	var open: bool = _rules.custom.is_solo() or (_rules.survival != null and team == 1)
	return _spawns.choose(_map, _peers, id, team, open)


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
	if mode != Mode.SERVER:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _peers.has(id) or str(_peers[id]["kind"]) != "peer":
		return
	var entry: Dictionary = _peers[id]
	var cmd: InputCmd = InputCmd.from_array(data)
	var queue: Array = entry["queue"]
	if cmd == null or cmd.seq <= int(entry["queued_seq"]) or queue.size() >= Protocol.MAX_QUEUE:
		stats["rejected_inputs"] += 1
		return
	entry["queued_seq"] = cmd.seq
	queue.append(cmd)


## 판정 권한이 있는 쪽의 한 틱. 서버와 로컬 대전이 함께 쓴다.
func _tick_authority(delta: float) -> void:
	_update_match(delta)
	_spawns.tick(delta)
	for bomb: Array in _streaks.tick(_peers, delta):
		_on_grenade_exploded(bomb[0], bomb[1], "airstrike")
	var frozen := _clock.frozen()
	for id: int in _peers:
		var entry: Dictionary = _peers[id]
		var player = entry["player"]
		if not player.alive and not frozen:
			entry["respawn"] = float(entry["respawn"]) - delta
			if float(entry["respawn"]) <= 0.0 and Roster.may_respawn(_rules, entry, id - 1000):
				_respawn(id, entry)
		player.health = Vitals.regenerate(player.health, Authority.max_health(entry),
			float(entry["since_damage"]), delta, _rules.custom.regen())
		match str(entry["kind"]):
			"peer":
				_simulate_peer(entry, delta, frozen)
			"bot":
				_combat.view_tick = float(_tick)
				var cmd := InputCmd.new()
				if not frozen and player.alive:
					cmd = Authority.bot_cmd(_peers, id, _rules.objective(), _nav_points, delta)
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
			entry["avatar"].set_pose(player.is_low(), player.alive)
	if mode == Mode.SERVER and _tick % Protocol.SNAPSHOT_INTERVAL == 0:
		_send_snapshots()
	if mode == Mode.LOCAL_MATCH and _local != null:
		_update_local_hud()


## 입력이 도착한 만큼만 시뮬레이션한다. 그래야 서버 상태가 항상 "last_seq까지 적용한 결과"가 되어
## 클라이언트가 자기 예측과 정확히 비교할 수 있다. 밀렸으면 한 틱에 두 개까지 따라잡는다.
func _simulate_peer(entry: Dictionary, delta: float, frozen: bool) -> void:
	var queue: Array = entry["queue"]
	var steps := 2 if queue.size() > 2 else 1
	for step in steps:
		if queue.is_empty():
			break
		var cmd: InputCmd = queue.pop_front()
		entry["last_seq"] = cmd.seq
		_combat.view_tick = cmd.view_tick
		if frozen:
			cmd.move = Vector2.ZERO
			cmd.buttons = 0
		entry["player"].simulate(cmd, delta)


## 판의 흐름을 한 틱 진행한다: 점수와 제한 시간으로 판을 끝내고, 결과 화면 뒤에 새 판을 연다.
func _update_match(delta: float) -> void:
	if _clock.scoring():
		_rules.update(delta, _peers, _team_scores, stats)
	var decided := _clock.scoring() and Roster.is_over(_rules, _peers, _team_scores)
	match _clock.tick(delta, decided, Roster.is_tied(_rules, _peers, _team_scores)):
		MatchClock.FINISHED:
			stats["matches_finished"] += 1
			print("match over: %s" % " - ".join(PackedStringArray(_team_scores.map(str))))
		MatchClock.NEXT:
			_start_new_match()


func _start_new_match() -> void:
	_team_scores = [0, 0]
	_rules.reset()
	_streaks.reset(_peers)
	# 판마다 다음 맵으로 넘어간다. 목록에 없는 맵(테스트용)과 "같은 맵" 규칙은 그대로 둔다.
	var following := Catalog.name_of(_map.scene_file_path)
	if bool(_rules.custom.value("rotate")):
		following = Catalog.next(following)
	_change_map(following)
	_rules.next_match(_map)
	_rules.players = _peers.size()
	_start_clock()
	# 지난 판의 자리는 스폰을 고를 때 세지 않는다.
	_spawns.reset()
	for id: int in _peers:
		_peers[id]["player"].alive = false
	for id: int in _peers:
		var entry: Dictionary = _peers[id]
		if str(entry["kind"]) == "peer":
			_send_map(id, following)
		Authority.reset_match_stats(entry)
		Roster.enlist(_rules, entry, _team_scores)
		_respawn(id, entry)
	_rules.begin(_peers)
	_send_scores()


## 점수판은 킬과 함께, 들어오고 나갈 때, 새 판에, 그리고 1초마다(목표 점수) 보낸다.
func _send_scores() -> void:
	for id: int in _peers:
		if str(_peers[id]["kind"]) == "peer":
			_rpc_scores.rpc_id(id, Authority.score_rows(_peers))


func _respawn(id: int, entry: Dictionary) -> void:
	_place_at(entry["player"], _pick_spawn(int(entry["team"]), id))
	Authority.reset_for_spawn(entry, float(_rules.custom.value("protection")))


func _send_snapshots() -> void:
	if _tick % Protocol.SCORE_INTERVAL == 0:
		_send_scores()
	var rows := Authority.snapshot_rows(_peers)
	for id: int in _peers:
		var entry: Dictionary = _peers[id]
		if str(entry["kind"]) != "peer":
			continue
		var player = entry["player"]
		var others := rows.filter(func(row: Array) -> bool: return int(row[0]) != id)
		var over := _clock.is_over()
		var pair := Roster.score_pair(_rules, _team_scores, int(entry["team"]))
		var status := [
			player.health, player.alive, player.weapon.state.ammo, entry["kills"], entry["deaths"],
			entry["team"], pair[0], pair[1], _clock.time_left, over,
			player.weapon.slot, _rules.zone_state(), player.grenades, player.loadout_code,
			player.flashes, _streaks.status_for(entry), _rules.tag_status(entry),
			_rules.hill_status(entry), entry.get("death", []), entry.get("last_kill", []),
			Roster.extra_status(_rules, entry, _peers, _clock, _team_scores),
		]
		_rpc_snapshot.rpc_id(id, _tick, entry["last_seq"], player.capture_state(), status, others)


## 로컬 대전에서 내 HUD를 갱신한다.
func _update_local_hud() -> void:
	var entry: Dictionary = _peers[LOCAL_ID]
	_view.own_team = int(entry["team"])
	_view.death_info = entry.get("death", [])
	_view.last_kill = entry.get("last_kill", [])
	var over := _clock.is_over()
	var pair := Roster.score_pair(_rules, _team_scores, int(entry["team"]))
	_view.extra = Roster.extra_status(_rules, entry, _peers, _clock, _team_scores)
	_view.show_zones(self, _local.hud, _map, _rules.zone_state())
	_view.show_hill(self, _local.hud, _map, _rules.hill_status(entry))
	_view.show_tags(self, _local.hud, _rules.tag_status(entry))
	if _local.health < _last_local_health:
		_local.hud.flash_damage()
	_last_local_health = _local.health
	_local.hud.set_health(_local.health, Authority.max_health(entry))
	_view.show_match(
		_local.hud,
		[
			entry["team"], pair[0], pair[1], _clock.time_left, over, entry["kills"],
			entry["deaths"],
			_local.alive,
		]
	)
	var show_scores: bool = not _local.alive or over
	_view.show_scores(_local.hud, Authority.score_rows(_peers), LOCAL_ID, show_scores)
	_view.show_streaks(self, _local.hud, _streaks.status_for(entry))


func _on_grenade_exploded(owner_id: int, at: Vector3, kind: String) -> void:
	if mode != Mode.CLIENT:
		_combat.explode(owner_id, at, kind)


# 아래는 session_combat.gd가 부른다.


func peers() -> Dictionary:
	return _peers


func rules() -> MatchRules:
	return _rules


func streaks() -> Killstreaks:
	return _streaks


func tick_number() -> int:
	return _tick


## 킬을 점수에 반영한다. 판이 끝난 뒤의 킬은 세지 않는다.
func score_kill(killer: Dictionary, victim: Dictionary, at: Vector3, cause: String) -> void:
	_spawns.note_death(at)
	if _clock.scoring():
		_rules.on_kill(_team_scores, killer, victim, at, cause)


## 한 사람에게 이 노드의 RPC를 보낸다.
func send_to(id: int, method: StringName, arguments: Array) -> void:
	callv("rpc_id", [id, method] + arguments)


func throw_grenade(owner_id: int, origin: Vector3, direction: Vector3, kind: String) -> void:
	_grenades.throw(owner_id, origin, direction, kind)
	for id: int in _peers:
		if str(_peers[id]["kind"]) == "peer":
			_rpc_grenade.rpc_id(id, origin, direction, kind)


func announce_kill(killer: int, victim: int, killer_team: int, headshot: bool) -> void:
	if mode == Mode.LOCAL_MATCH:
		var hud = _local.hud if _local != null else null
		_view.learn_names(Authority.score_rows(_peers))
		_view.show_kill(hud, killer, victim, killer_team, headshot, LOCAL_ID)
		return
	for id: int in _peers:
		if str(_peers[id]["kind"]) == "peer":
			_rpc_kill.rpc_id(id, killer, victim, killer_team, headshot, Authority.score_rows(_peers))


# ---------------------------------------------------------------- 클라이언트


func _start_client(address: String) -> void:
	mode = Mode.CLIENT
	var connector := Connector.new()
	add_child(connector)
	connector.connected.connect(_on_connected)
	connector.failed.connect(_on_connection_lost)
	connector.start(address)


func _on_connected() -> void:
	stats["connected"] = true
	_local = _spawn_player(true, 0)
	_local.weapon.resolve_shot = _client_resolve_shot
	_rpc_loadout.rpc_id(1, _saved_primary())
	_rpc_name.rpc_id(1, Names.saved() if _bot == null else "Test-" + str(_args["bot"]))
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
	_local.weapon.resolve_visual_only(origin, direction)


func _tick_client(delta: float) -> void:
	# 인위적 지연이 있으면 정해진 틱이 될 때까지 송수신을 미룬다.
	while not _in_queue.is_empty() and int(_in_queue[0][0]) <= _tick:
		var packet: Array = _in_queue.pop_front()
		_apply_snapshot(packet[1], packet[2], packet[3], packet[4], packet[5], delta)
	if _local == null:
		return
	_advance_render_tick()

	var cmd := _next_local_cmd(delta)
	if _view.is_frozen():
		# 서버가 움직임을 막는 동안(카운트다운, 결과 화면)은 예측도 멈춘다.
		cmd.move = Vector2.ZERO
		cmd.buttons = 0
	_seq += 1
	cmd.seq = _seq
	cmd.view_tick = _render_tick
	_local.simulate(cmd, delta)
	_pending.append([_seq, cmd, _local.capture_state()])
	if _pending.size() > PENDING_LIMIT:
		_pending.pop_front()

	_out_queue.append([_tick + _delay_ticks, cmd.to_array()])
	while not _out_queue.is_empty() and int(_out_queue[0][0]) <= _tick:
		var outgoing: Array = _out_queue.pop_front()
		_rpc_input.rpc_id(1, outgoing[1])


## 다른 플레이어를 그릴 시점을 "최신 스냅샷보다 INTERP_TICKS 과거"로 부드럽게 맞춘다.
func _advance_render_tick() -> void:
	if _latest_tick < 0:
		return
	var target := float(_latest_tick - Protocol.INTERP_TICKS)
	_render_tick += 1.0
	var drift := target - _render_tick
	if absf(drift) > 6.0:
		_render_tick = target
	else:
		_render_tick += drift * 0.1


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(tick: int, last_seq: int, own: Array, status: Array, others: Array) -> void:
	if mode != Mode.CLIENT:
		return
	_in_queue.append([_tick + _delay_ticks, tick, last_seq, own, status, others])


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(headshot: bool, killed: bool, at: Vector3) -> void:
	if mode != Mode.CLIENT or _local == null:
		return
	Effects.hit_puff(self, at)
	stats["hits"] += 1
	if killed:
		stats["kills"] += 1
	_local.show_hit(headshot, killed)


@rpc("authority", "call_remote", "reliable")
func _rpc_damaged(from: Vector3) -> void:
	if mode == Mode.CLIENT and _local != null:
		_local.show_damage_from(from)


## 로드아웃 선택(일시 정지 화면). 바로 바뀌었으면 true, 다음 리스폰 때 바뀌면 false.
## 서버에 접속 중이면 서버가 정하므로 false를 돌려주고, 바뀐 결과는 스냅샷으로 받는다.
func choose_primary(id: int) -> bool:
	Settings.write(Settings.PRIMARY, id)
	var code := Armory.Attachments.saved_code(id)
	if mode == Mode.CLIENT:
		_rpc_loadout.rpc_id(1, code)
	elif mode == Mode.RANGE and _local != null:
		_local.set_primary(code)
		return true
	elif _peers.has(LOCAL_ID):
		return Authority.choose_primary(_peers[LOCAL_ID], code, _rules)
	return false


## 고른 주무기와 부착물(로드아웃 코드). 테스트용 스크립트 봇(--bot)은 설정 대신 --primary와
## --build(부착물 빌드 코드)를 쓴다. 사람은 레벨이 모자라 잠긴 총을 고를 수 없다.
func _saved_primary() -> int:
	if _bot != null:
		return Armory.Attachments.pack(int(_args.get("primary", 0)), int(_args.get("build", 0)))
	var saved := int(Settings.read(Settings.PRIMARY, Armory.DEFAULT_PRIMARY))
	return Armory.Attachments.saved_code(Progression.allowed_primary(saved, Armory.DEFAULT_PRIMARY))


## 경험치와 아나운서(연습장 제외). 테스트용 스크립트 봇과 화면 없는 실행은 경험치를 세기만 하고
## 저장하지 않으며 아나운서도 없다.
func _start_xp() -> void:
	if _local != null:
		var keep := _bot == null and DisplayServer.get_name() != "headless"
		_view.xp = XpTracker.new(_local.hud, keep)
		if keep:
			_view.announcer = Announcer.new()
			add_child(_view.announcer)


## 접속한 사람의 이름. 다듬어서 다른 사람과 겹치지 않게 한 뒤 모두에게 점수판으로 알린다.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_name(wanted: String) -> void:
	if mode == Mode.SERVER and Names.rename(_peers, multiplayer.get_remote_sender_id(), wanted):
		_send_scores()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_loadout(id: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if mode == Mode.SERVER and _peers.has(sender):
		Authority.choose_primary(_peers[sender], id, _rules)


@rpc("authority", "call_remote", "reliable")
func _rpc_grenade(origin: Vector3, direction: Vector3, kind: String) -> void:
	_grenades.throw(0, origin, direction, kind)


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
	_score_rows = scores
	stats["score_rows"] = scores.size()


@rpc("authority", "call_remote", "reliable")
func _rpc_kill(killer: int, victim: int, team: int, headshot: bool, scores: Array) -> void:
	_score_rows = scores
	_view.learn_names(scores)
	if mode == Mode.CLIENT and _local != null:
		var own_id := multiplayer.get_unique_id()
		_view.show_kill(_local.hud, killer, victim, team, headshot, own_id)


func _apply_snapshot(
	tick: int, last_seq: int, own: Array, status: Array, others: Array, delta: float
) -> void:
	stats["snapshots"] += 1
	_latest_tick = maxi(_latest_tick, tick)
	_view.own_team = int(status[5])
	_view.death_info = status[18] if status.size() > 18 else []
	_view.last_kill = status[19] if status.size() > 19 else []
	_view.extra = status[20] if status.size() > 20 else {}

	_view.update_avatars(self, _avatars, tick, others)

	if _local == null:
		return
	# 새 버전을 올리는 몇 분 동안은 예전 서버가 주무기 칸 없이 보낼 수 있다.
	var server_primary: int = status[13] if status.size() > 13 else _local.loadout_code
	_local.apply_net_status(
		float(status[0]), bool(status[1]), int(status[2]), int(status[10]), server_primary
	)
	if _local.grenades != int(status[12]):
		_local.grenades = int(status[12])
	if status.size() > 14 and _local.flashes != int(status[14]):
		_local.flashes = int(status[14])
	_view.show_match(
		_local.hud,
		[status[5], status[6], status[7], status[8], status[9], status[3], status[4], status[1]]
	)
	var show_scores: bool = not bool(status[1]) or bool(status[9])
	_view.show_scores(_local.hud, _score_rows, multiplayer.get_unique_id(), show_scores)
	_view.show_zones(self, _local.hud, _map, status[11])
	_view.show_streaks(self, _local.hud, status[15] if status.size() > 15 else [])
	_view.show_hill(self, _local.hud, _map, status[17] if status.size() > 17 else [])
	_view.show_tags(self, _local.hud, status[16] if status.size() > 16 else [])
	Prediction.reconcile(_local, _pending, last_seq, own, delta, stats)


# ---------------------------------------------------------------- 종료와 검증


## 통계를 출력하고, --expect 조건을 검사해 종료 코드로 결과를 알린다.
func _finish() -> void:
	_exit_after = 0.0
	SessionReport.collect(stats, _local, _view, _streaks.used, _remote_max_x - _remote_min_x)
	var role := "local"
	if mode == Mode.SERVER:
		role = "server"
	elif mode == Mode.CLIENT:
		role = "client:%s" % str(_args.get("bot", "human"))
	get_tree().quit(0 if SessionReport.report(role, mode == Mode.CLIENT, _args, stats) else 1)
