extends CanvasLayer
## 전투 HUD. 부품을 만들고 경기가 넘겨주는 값을 나눠 준다. 자리는 hud/hud_layout.gd가 정한다.
## - 위 가운데 묶음: 점수판(시간, 점수, 방식, 거점), 짧은 알림, 시작 카운트다운(터치에서는 팁도)
## - 왼쪽 위: 미니맵과 킬 로그 / 가운데: 조준선과 히트마커, 거점 방향 표시
## - 체력, 무기와 탄약, 킬스트릭, 사망 카드(다시 나올 때까지 남은 초), 처음 하는 사람의 팁
## - 판이 끝나면 결과 화면(hud/result_screen.gd)이 덮는다. 사격장에서는 점수판 자리에 단계 카드가 온다(drill).
## 경기 진행(match_view.gd)이 상태마다 마지막에 follow를 부른다. 웹 글꼴에 한글이 없어 문구는 영문이다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const Crosshair := preload("res://game/ui/crosshair.gd")
const DangerRing := preload("res://game/ui/hud/danger_ring.gd")
const ScoreBar := preload("res://game/ui/hud/score_bar.gd")
const KillFeed := preload("res://game/ui/hud/kill_feed.gd")
const AmmoPanel := preload("res://game/ui/hud/ammo_panel.gd")
const HealthBar := preload("res://game/ui/hud/health_bar.gd")
const Scoreboard := preload("res://game/ui/hud/scoreboard.gd")
const ResultScreen := preload("res://game/ui/hud/result_screen.gd")
const DeathCard := preload("res://game/ui/hud/death_card.gd")
const Minimap := preload("res://game/ui/hud/minimap.gd")
const LinkWarning := preload("res://game/ui/hud/link_warning.gd")
const AreaLabel := preload("res://game/ui/hud/area_label.gd")
const StreakPanel := preload("res://game/ui/hud/streak_panel.gd")
const MatchBanner := preload("res://game/ui/hud/match_banner.gd")
const HillBadge := preload("res://game/ui/hud/hill_badge.gd")
const NoticeStack := preload("res://game/ui/hud/notice_stack.gd")
const TipCard := preload("res://game/ui/hud/tip_card.gd")
const DrillCard := preload("res://game/ui/hud/drill_card.gd")
const WorldLabels := preload("res://game/ui/hud/world_labels.gd")
const ObjectiveMarkers := preload("res://game/ui/hud/objective_markers.gd")
const CallMarks := preload("res://game/ui/hud/call_marks.gd")
const MarkerRing := preload("res://game/ui/hud/marker_ring.gd")
const MatchEvents := preload("res://game/ui/hud/match_events.gd")
const HintRules := preload("res://game/ui/hud/hint_rules.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const HudLayout := preload("res://game/ui/hud/hud_layout.gd")
const InputReader := preload("res://game/player/input_reader.gd")
const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
## FPS 표시를 새로 쓰는 간격(초). 매 프레임 바꾸면 숫자가 떨려 읽을 수 없다.
const FPS_REFRESH := 0.5
## 팁이 필요한지 살피는 간격(초).
const TIP_EVERY := 0.1

## 왼쪽 위 미니맵. 경기 진행(match_view)이 위치와 거점을 넣어 준다.
var minimap: Minimap
## 접속 상태 경고(온라인에서만 세션이 매 틱 알린다).
var link: LinkWarning
## 킬스트릭 상태. 경기 진행이 Killstreaks.status_for 결과를 넣어 준다.
var streaks: StreakPanel
## 우리 편의 신호와 말 바퀴(game/net/team_radio.gd가 넣는다).
var calls: CallMarks
## 시작 카운트다운과 연장전 글씨.
var banner: MatchBanner
## 하드포인트 칸(점수 막대 아래). 하드포인트 판에서만 보인다.
var hill: HillBadge
## 판이 끝난 뒤의 화면. 단추를 누르면 requested 신호를 낸다(pause_menu.gd가 듣는다).
var result: ResultScreen
## 결과 화면에서 CONTINUE를 눌렀는지. 세션이 읽고 다음 판을 시작한다(MatchClock.skip).
var wants_next := false
## 지금 판의 정보(follow가 받은 것: mode, limit, map, own, other ...). 일시 정지 화면이 읽는다.
var match_info := {}
## 사격장의 단계 카드(game/match/range_course.gd가 넣는다). 점수판 대신 그 자리에 놓는다.
var drill: DrillCard:
	set(value):
		drill = value
		_score.visible = false
		_parts["drill"] = drill
		_top.add_child(drill)
		_top.move_child(drill, 0)
		_arrange()
## 왼쪽 위 모서리의 FPS 표시(설정). 일시 정지 화면에서 바로 켜고 끈다.
var show_fps := false:
	set(value):
		show_fps = value
		if _fps != null:
			_fps.visible = value
## 조준선. 총격 연출(player_feedback.gd)이 산탄 원, 수류탄 경고 같은 값을 바로 넣는다.
var crosshair: Crosshair:
	get:
		return _crosshair
## 일시정지 화면이 위에 떠 있다(pause_menu.gd). HUD가 비쳐 보이지 않게 감춘다.
var behind_menu := false
var _root: Control
var _crosshair: Crosshair
var _ring: DangerRing
var _damage: TextureRect
var _top: VBoxContainer
var _score: ScoreBar
var _feed: KillFeed
var _ammo: AmmoPanel
var _health: HealthBar
var _death: DeathCard
var _notices: NoticeStack
var _tip: TipCard
var _labels: WorldLabels
var _markers: ObjectiveMarkers
var _events := MatchEvents.new()
var _scoreboard: Scoreboard
var _touch: Control
## 이름 -> 노드. hud_layout.gd가 자리를 정한다.
var _parts := {}
var _dead := false
var _watching := false
var _hardcore := false
var _solo_board := false
var _frags := 2
var _flashes := 1
var _ammo_part := 1.0
var _last_ammo := -1
var _fired := false
var _reloading := false
var _hurt := 0.0
## 체력이 낮은 동안 사라지지 않고 남는 붉은 기운(HealthBar.alarm).
var _alarm := 0.0
## 경기 점수 [내 팀, 적]. 점수판 머리글이 위의 점수 막대와 같은 수를 보인다.
var _totals: Array = []
var _fps: Label
var _fps_left := 0.0
var _tip_left := 0.0


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_damage = _damage_vignette()
	_root.add_child(_damage)
	_labels = WorldLabels.new()
	_root.add_child(_labels)
	_markers = ObjectiveMarkers.new()
	_root.add_child(_markers)
	_crosshair = Crosshair.new()
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_crosshair)

	_top = UiStyle.column(8)
	_score = ScoreBar.new()
	_top.add_child(_score)
	hill = HillBadge.new()
	hill.visible = false
	_score.add_child(hill)
	_notices = NoticeStack.new()
	_top.add_child(_notices)
	banner = MatchBanner.new()
	_top.add_child(banner)
	minimap = Minimap.new()
	_feed = KillFeed.new()
	_ammo = AmmoPanel.new()
	_health = HealthBar.new()
	streaks = StreakPanel.new()
	_tip = TipCard.new()
	# 아래 가운데: 데스캠이 비추는 적과 점수판을 가리지 않는다.
	_death = DeathCard.new()
	_death.visible = false
	_fps = UiStyle.label("", UiStyle.SIZE_XS, UiStyle.TEXT, UiStyle.FONT_BOLD)
	_fps.add_theme_constant_override("outline_size", 4)
	_fps.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_parts = {
		"top": _top, "minimap": minimap, "feed": _feed, "ammo": _ammo, "health": _health,
		"streaks": streaks, "death": _death, "tip": _tip, "fps": _fps,
	}
	for part: Control in _parts.values():
		_root.add_child(part)
	_root.add_child(AreaLabel.new(minimap))
	calls = CallMarks.new(minimap, _feed, _markers)
	_root.add_child(calls)
	# 표시가 안내 카드의 글을 가리지 않게 판들 밑에 둔다(말 바퀴는 스스로 위로 올라온다).
	_root.move_child(calls, _crosshair.get_index())
	link = LinkWarning.new(minimap)
	_root.add_child(link)
	_ring = DangerRing.new(_crosshair)
	_root.add_child(_ring)
	_parts["notices"] = _notices
	streaks.changed.connect(func(states: Dictionary) -> void:
		if _touch != null:
			_touch.set("streaks", states))
	result = ResultScreen.new()
	add_child(result)
	result.requested.connect(func(what: String) -> void:
		wants_next = wants_next or what == "continue")
	show_fps = Settings.show_fps()
	get_viewport().size_changed.connect(_arrange)
	# 경험치 알림처럼 나중에 붙는 것도 자리를 받는다.
	child_entered_tree.connect(func(_node: Node) -> void: _arrange.call_deferred())
	_arrange()


## 터치 조작용 배치로 바꾼다. controls는 터치 조작 노드(남은 수류탄과 킬스트릭을 단추에 그린다).
## null이면 키보드·마우스 배치로 되돌린다.
func use_touch_layout(controls: Control = null) -> void:
	_touch = controls
	if _touch != null:
		_touch.set("badges", {"grenade": _frags, "tactical": _flashes})
		_touch.set("labels", HintRules.is_new_player())
	_arrange()


func _arrange() -> void:
	var touch := _touch != null
	streaks.touch_mode = touch
	streaks.visible = not touch and not _hardcore
	# 세로로 든 휴대폰은 아래가 단추로 차므로 팁을 점수판 아래에 넣는다.
	var tall := UiScreen.view(self).y > UiScreen.view(self).x
	var home: Node = _top if touch and tall else _root
	if _tip.get_parent() != home:
		_tip.reparent(home, false)
	var canvas := UiScreen.view(self)
	var buttons := {}
	if touch:
		# 터치 조작이 아직 크기를 못 받았을 수 있어 안전 영역에서 바로 구한다.
		var inset := UiScreen.insets(self)
		var corner := Vector2(inset.x, inset.y)
		buttons = TouchLayout.current(canvas - corner - Vector2(inset.z, inset.w))
		for button: String in buttons:
			buttons[button][0] += corner
	for popup in get_tree().get_nodes_in_group(&"hud_popups"):
		if is_ancestor_of(popup):
			popup.set("spot", _award_spot(canvas))
	if drill != null:
		drill.touch = touch
	HudLayout.arrange(_parts, canvas, UiScreen.insets(self), buttons)
	_markers.ring = PackedFloat32Array() if buttons.is_empty() else MarkerRing.around(buttons, canvas)


## 경험치 알림이 뜨는 곳: 조준선 아래. 휴대폰은 단추를 피해, 가로로 들면 단추 반대쪽 옆, 세로로 들면 위.
func _award_spot(canvas: Vector2) -> String:
	if _touch == null:
		return "below"
	if canvas.y > canvas.x:
		return "above"
	return "right" if Options.on("touch_left") else "left"


func set_ammo(ammo: int, magazine_size: int) -> void:
	_fired = _fired or (_last_ammo >= 0 and ammo == _last_ammo - 1)
	_last_ammo = ammo
	_ammo_part = float(ammo) / maxf(magazine_size, 1.0)
	_ammo.set_ammo(ammo, magazine_size)


func set_health(health: float, max_health: float) -> void:
	_health.set_health(health, max_health)
	_alarm = HealthBar.alarm(health / maxf(max_health, 1.0), Options.on("calm_flashes"))


## 커스텀 규칙이 바꾸는 표시.
## - "hardcore": 조준선, 탄약, 체력, 미니맵, 킬스트릭 칸을 감춘다(히트마커와 점수판은 남긴다).
## - "out": 목숨을 다 썼으면 사망 카드가 남은 초 대신 ELIMINATED를 보인다.
## - "watching": 우리 편을 관전하는 중이다(spectate_bar.gd). 사망 카드와 내 체력·탄약을 감춘다.
## - "solo": 개인전 점수판. 팀을 나누지 않고 한 줄로 순위를 매긴다.
func set_rule(rule: String, on: bool) -> void:
	match rule:
		"hardcore":
			_hardcore = on
			for node: Control in [_ammo, _health]:
				node.visible = not on
			streaks.visible = not on and not streaks.touch_mode
		"out":
			_death.out = on
		"watching":
			_watching = on
			_death.visible = _dead and not on
		"solo":
			_solo_board = on
			if _scoreboard != null:
				_scoreboard.solo = on


## 위 가운데 점수판. limit는 목표 점수, mode_title은 경기 방식 이름.
func set_match_score(
	mine: int, theirs: int, seconds: int, limit: int, mode_title: String
) -> void:
	_totals = [mine, theirs]
	_score.set_score(mine, theirs, seconds, limit, mode_title)


## 죽었을 때의 카드. killer가 비어 있으면 남은 초만 보인다.
## info는 사망 정보(Authority.death_info, 없으면 이름만), color는 죽인 사람의 팀 색, badge는 그 사람의
## 레벨과 칭호와 명함(calling_card.gd, 봇은 0).
func set_death(
	dead: bool, killer: String, info: Array = [], color := UiStyle.enemy(), badge := 0
) -> void:
	_dead = dead
	_death.visible = dead and not _watching
	# 죽어 있는 동안은 조준선을 지운다(데스캠이 죽인 사람을 가운데에 비춘다).
	_crosshair.visible = not dead
	if dead:
		# 낮은 화면에서 점수판을 함께 열면 남은 초만 남긴다.
		_death.brief = _is_board_open() and UiScreen.is_short(UiScreen.view(self))
		_death.show_killer(killer, info, color, badge)


## 판 결과. outcome이 비어 있으면 숨긴다(victory, defeat, draw).
## podium은 상위 3명([[이름, 아군인지, 점수, 킬, 데스, 나인지, 명함], ...]). 비어 있으면 없다.
func set_result(outcome: String, mine: int, theirs: int, podium: Array = []) -> void:
	if outcome.is_empty():
		wants_next = false
		result.close()
		return
	var player := get_parent()
	result.frees_mouse = _touch == null and player != null \
		and bool(player.get("require_mouse_capture"))
	result.show_result(outcome, mine, theirs, podium)


func is_result_open() -> bool:
	return result != null and result.visible


## 상태마다 마지막에 한 번. info: mode, limit, map, own, other, over, time, zones, team, row(내 점수판 줄),
## rank, players, objective, medals, career(career_data.gd의 report), custom,
## extra(Roster.extra_status).
func follow(info: Dictionary) -> void:
	match_info = info
	var extra: Dictionary = info["extra"]
	_death.wait = float(extra.get("respawn", -1.0))
	result.follow(info)
	var live := not bool(info["over"]) and float(extra.get("start", 0.0)) <= 0.0
	for line in _events.read(float(info["time"]), live, info["zones"], int(info["team"])):
		_notices.push(line)


## 점수판. lines는 [팀, 이름, 킬, 데스, 나인지, 봇인지, 점수, 목표, 도움, 명함]. 내 팀이 왼쪽에 온다.
## objective는 목표 칸 머리글(CAPS, TAGS, TIME). 팀 데스매치는 비워 칸을 없앤다.
## 판이 끝났으면 결과 화면 안의 점수판에 싣는다.
func set_scoreboard(shown: bool, lines: Array, own_team: int, objective := "") -> void:
	if is_result_open():
		if shown:
			result.set_lines(lines, own_team, objective, _solo_board)
		shown = false
	if _scoreboard == null:
		if not shown:
			return
		_scoreboard = Scoreboard.new()
		_root.add_child(_scoreboard)
	_scoreboard.visible = shown
	if not shown:
		return
	var canvas := UiScreen.view(self)
	_scoreboard.solo = _solo_board
	_scoreboard.totals = _totals
	_scoreboard.compact = UiScreen.is_short(canvas)
	_scoreboard.room = canvas.x - 24.0
	_scoreboard.set_lines(lines, own_team, objective)
	# 가운데에 두되 위의 점수판과 겹치지 않게 내린다.
	var tall := _scoreboard.get_combined_minimum_size().y
	var under := _top.position.y + _score.get_combined_minimum_size().y + 10.0
	if canvas.y < HudLayout.LOW_HEIGHT:
		under = 6.0
	HudLayout.place(_scoreboard, Control.PRESET_CENTER_TOP,
		Vector2(0.0, maxf(under, (canvas.y - tall) * (0.5 if canvas.y > 600.0 else 0.3))))


## 맞았을 때. 잃은 체력(lost)이 클수록 붉게 번진다. 휴대폰과 패드는 짧게 떤다.
func flash_damage(lost := 60.0) -> void:
	var strength := clampf(0.3 + lost / 80.0, 0.0, 1.0)
	_hurt = maxf(_hurt, strength * (0.45 if Options.on("calm_flashes") else 1.0))
	if _touch != null and Options.on("vibration"):
		Input.vibrate_handheld(int(20.0 + 40.0 * strength))
	InputReader.rumble(0.3 * strength, 0.6 * strength, 0.18)


## 점령전 거점. 각 항목은 [글자, 주인 색, 주인이 있는지, 점령 중인 쪽 색, 진행도].
func set_zones(items: Array) -> void:
	_score.set_zones(items)


## 킬 로그 한 줄. mine이면 나와 관련된 줄로 강조한다.
func add_kill(
	killer: String, killer_color: Color, victim: String, victim_color: Color,
	headshot: bool, mine: bool, how := []
) -> void:
	_feed.add(killer, killer_color, victim, victim_color, headshot, mine, how)


## 점수판 아래의 짧은 알림. 겹치면 차례로 보인다. heading을 주면 두 줄짜리 큰 알림이다(LEVEL UP).
func show_notice(text: String, heading := "") -> void:
	_notices.push(text, heading)


func set_weapon(weapon_id: int, slot: int) -> void:
	_ammo.set_weapon(weapon_id, slot)


## 고른 장비와 킬스트릭(game/match/field_kit.gd).
func set_kit(lethal: String, tactical: String, picks: Array) -> void:
	streaks.set_kinds(picks)
	_ammo.set_kit(lethal, tactical)
	if _touch != null:
		_touch.set_kit(lethal, tactical, picks)


## 남은 살상 장비(G)와 전술 장비(F).
func set_grenades(frags: int, flashes: int) -> void:
	_frags = frags
	_flashes = flashes
	_ammo.set_grenades(frags, flashes)
	if _touch != null:
		_touch.set("badges", {"grenade": frags, "tactical": flashes})


func set_reloading(reloading: bool) -> void:
	_reloading = reloading
	_ammo.set_reloading(reloading)


func set_crosshair(spread_deg: float, aim_blend: float, fov: float, scope := 0.0) -> void:
	_crosshair.spread_deg = spread_deg
	_crosshair.aim_blend = aim_blend
	_markers.aim_blend = aim_blend
	_crosshair.fov = fov
	_crosshair.scope_blend = scope


func show_hit(headshot: bool, killed: bool, dealt: float, armored: bool) -> void:
	_crosshair.flash_hit(headshot, killed, dealt, armored)


func _process(delta: float) -> void:
	_hurt = maxf(_hurt - delta * 1.6, 0.0)
	_damage.modulate.a = maxf(_hurt, 0.0 if _dead else _alarm)
	_fps_left -= delta
	if show_fps and _fps_left <= 0.0:
		_fps_left = FPS_REFRESH
		var fps := Engine.get_frames_per_second()
		_fps.text = "%d FPS  ·  %.1f MS" % [fps, 1000.0 / maxf(fps, 1.0)]
	_uncover()
	_tip_left -= delta
	if _tip_left <= 0.0:
		_tip_left = TIP_EVERY
		_tip.yields = _touch != null and (_dead or _awards_shown()
			or _tip.get_parent() == _top and not _notices.current().is_empty())
		# 경기 정보가 없으면(사격장, 접속하는 중) 알려 줄 것이 없다.
		if not match_info.is_empty():
			_tip.tick(TIP_EVERY, _tip_state(), str(match_info["mode"]))


## 결과 화면은 모두 덮고, 점수판이 열려 있거나 죽어 있으면 겹치는 것을 숨긴다.
func _uncover() -> void:
	var over := is_result_open()
	var board := _is_board_open()
	_root.visible = not over and not behind_menu
	var canvas := UiScreen.view(self)
	var small := HudLayout.is_small(canvas, _touch != null)
	var counting := small and banner.is_counting()
	var low := board and canvas.y < HudLayout.LOW_HEIGHT
	_top.modulate.a = 0.0 if low else 1.0
	minimap.modulate.a = 0.0 if board or counting or _hardcore else 1.0
	_feed.modulate.a = 0.0 if board or counting else 1.0
	link.modulate.a = 0.0 if board and small else 1.0
	# 죽어 있는 동안 알림을 미룬다. 데스캠은 나를 쓰러뜨린 적을 가운데 위에 비추므로 그 이름표를 덮는다.
	_notices.muted = board or _dead
	banner.modulate.a = 0.0 if board else 1.0
	streaks.modulate.a = 0.0 if board or counting or _dead else 1.0
	_health.modulate.a = 0.0 if low or small and _dead or _watching else 1.0
	_ammo.modulate.a = _health.modulate.a
	_fps.modulate.a = _health.modulate.a
	_crosshair.hide_lines = _hardcore or counting
	_labels.visible = not (board or over)
	calls.visible = not board
	_ring.fit(canvas.y * 0.5, _top.position.y + (_score.size.y if drill == null else drill.size.y))
	_markers.spots = [] if board or _dead else minimap.zones()
	if _touch != null:
		_touch.set("covered", board or over or _dead or counting)
		_touch.set("fallen", _dead and not (board or over or counting))
		_touch.set("asleep", over or behind_menu)
	for popup in get_tree().get_nodes_in_group(&"hud_popups"):
		if popup is CanvasItem and is_ancestor_of(popup):
			(popup as CanvasItem).visible = not (board or over or _dead)


func _is_board_open() -> bool:
	return _scoreboard != null and _scoreboard.visible


## 경험치 알림이 떠 있는지. 휴대폰에서는 팁과 자리가 겹쳐 팁이 비켜 준다.
func _awards_shown() -> bool:
	for popup in get_tree().get_nodes_in_group(&"hud_popups"):
		if is_ancestor_of(popup) and popup.call("has_awards"):
			return true
	return false


## 팁을 고르는 데 쓰는 내 상태(hint_rules.gd).
func _tip_state() -> Dictionary:
	var player := get_parent()
	if player == null or not player.has_method("horizontal_speed"):
		return {"dead": true, "deaths": 0}
	var row: Array = match_info.get("row", [])
	var ready := -1
	for index in 3:
		if ready < 0 and bool(streaks.state_of(index)[2]):
			ready = index
	var active: bool = player.input_active() and not is_result_open() \
		and float((match_info["extra"] as Dictionary).get("start", 0.0)) <= 0.0
	var fired := _fired
	_fired = false
	return {
		"dead": _dead or not active, "speed": player.horizontal_speed(),
		"sprint": player.is_sprinting(), "sliding": player.move_state == 1, "firing": fired,
		"ammo": _ammo_part, "reloading": _reloading, "frags": _frags, "streak": ready,
		"kills": int(row[2]) if row.size() > 2 else 0,
		"deaths": int(row[3]) if row.size() > 3 else 0, "touch": _touch != null,
		"team": calls.wheel.input != null and calls.wheel.input.enabled,
	}


## 피격 표시: 가장자리에서 얼룩지며 번지는 검붉은 피. 가운데 3분의 2는 물들이지 않는다(맞으면서도 겨눠야
## 한다). 적의 군복은 밝고 선명한 빨강이라, 어둡고 탁한 색을 반보다 옅게만 깔아 옆에서 드는 적이 묻히지 않게 한다.
func _damage_vignette() -> TextureRect:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	noise.fractal_octaves = 3
	# 화면에 맞춰 늘린다. 작게 그려야 경기를 여는 시간이 늘지 않는다(10 ms쯤).
	var image := Image.create(112, 63, false, Image.FORMAT_RGBA8)
	for y in 63:
		for x in 112:
			var at := Vector2((x + 0.5) / 56.0 - 1.0, (y + 0.5) / 31.5 - 1.0).abs()
			var rough := noise.get_noise_2d(x, y)
			var out := pow(pow(at.x, 3.0) + pow(at.y, 3.0), 1.0 / 3.0) + rough * 0.24
			var cover := smoothstep(0.72, 1.12, out) * (0.92 + rough * 0.5)
			image.set_pixel(x, y, Color(0.35 - rough * 0.12, 0.02, 0.02, minf(cover, 1.0) * 0.45))
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(image)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate.a = 0.0
	return rect
