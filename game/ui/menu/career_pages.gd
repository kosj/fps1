extends RefCounted
## CAREER 판의 탭 내용: 레벨마다의 보상 줄, 도전 과제, 전적, 무기 레벨. career_section.gd가 쓴다.
## 값은 career_data.gd(전적은 game/match/career.gd의 summary)에서 온다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const CardArt := preload("res://game/ui/card_art.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const CareerData := preload("res://game/ui/menu/career_data.gd")
const Progression := preload("res://game/core/progression.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const Challenges := preload("res://game/match/challenges.gd")
const Armory := preload("res://game/weapons/armory.gd")
const TILE := Vector2(132.0, 128.0)
const TILE_SHORT := Vector2(122.0, 108.0)
## 보상 종류의 이름과 아이콘(총과 명함은 그림을 쓴다).
const KINDS := {
	"weapon": ["Weapon", "gun"], "part": ["Attachment", "crosshairs"],
	"charm": ["Charm", "star"], "title": ["Title", "ranking-star"], "card": ["Calling card", ""],
}
## 부착물 칸(조준기, 총구, 탄창, 보조 무기, 개머리판)의 아이콘.
const PART_ICONS := ["crosshairs", "burst", "table-list", "right-left", "person-rifle"]
## 장식의 아이콘(없으면 별).
const CHARM_ICONS := {
	"dog_tag": "tags", "bullet": "location-crosshairs", "dice": "dice", "anchor": "anchor",
	"compass": "compass", "gear": "gear", "flame": "fire", "skull": "skull",
	"lightning": "bolt", "crown": "crown", "diamond": "gem", "star": "star",
	"trophy": "trophy",
}


static func card(stripe := Color.TRANSPARENT) -> PanelContainer:
	var style := UiStyle.box(Color(1, 1, 1, 0.045))
	if stripe.a > 0.0:
		style = UiStyle.stripe_box(Color(1, 1, 1, 0.045), stripe, 3)
	var panel := UiStyle.panel(UiStyle.margins(style, 14, 9))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	return panel


static func bar(value: float, most: float, height := 6.0) -> ProgressBar:
	var node := ProgressBar.new()
	node.custom_minimum_size.y = height
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.show_percentage = false
	node.max_value = maxf(most, 0.001)
	node.value = value
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## 레벨마다의 보상을 가로로 늘어놓고, 다음에 풀릴 것이 보이게 밀어 둔다.
static func reward_track(_room: float, short: bool) -> Control:
	var level := Progression.saved_level()
	var tile := TILE_SHORT if short else TILE
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.custom_minimum_size.y = tile.y + 12.0
	var row := UiStyle.row(6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(row)
	var next := 0
	var before := 0
	for at in range(2, Progression.MAX_LEVEL + 1):
		var found := Progression.rewards_at(at)
		if found.is_empty():
			continue
		if next == 0 and at > level:
			next = at
		before += 1 if next == 0 else 0
		for reward: Array in found:
			row.add_child(_reward_tile(reward, tile, at <= level, at == next))
	var offset := maxf((before - 1) * (tile.x + 6.0), 0.0)
	scroll.ready.connect(func() -> void:
		await scroll.get_tree().process_frame
		if is_instance_valid(scroll):
			scroll.scroll_horizontal = int(offset))
	return scroll


static func _reward_tile(reward: Array, size: Vector2, earned: bool, next: bool) -> Control:
	var style := UiStyle.box(Color(1, 1, 1, 0.06 if earned else 0.03),
		UiStyle.ACCENT if next else Color(1, 1, 1, 0.1), 2 if next else 1, 3)
	var tile := UiStyle.panel(UiStyle.margins(style, 9, 6))
	tile.custom_minimum_size = size
	tile.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := UiStyle.column(2)
	tile.add_child(column)
	var head := UiStyle.row(4)
	column.add_child(head)
	head.add_child(UiStyle.label(str(reward[0]), UiStyle.SIZE_M,
		UiStyle.ACCENT if earned or next else UiStyle.TEXT_DIM, UiStyle.display_font()))
	head.add_child(UiStyle.spacer(0.0, 0.0, true))
	if earned or not next:
		head.add_child(UiStyle.icon("check" if earned else "lock", UiStyle.SIZE_XS,
			UiStyle.GOOD if earned else UiStyle.TEXT_FAINT))
	var kind := str(reward[1])
	var picture: Control
	if kind == "weapon":
		picture = MenuKit.picture(Armory.ICONS[reward[2]], Vector2(size.x - 24.0, 34.0))
	elif kind == "card":
		picture = CardArt.swatch(reward[2])
		picture.custom_minimum_size.y = 26.0
	else:
		var ink := UiStyle.TEXT
		var glyph: String = KINDS[kind][1]
		if kind == "charm":
			ink = (Progression.CHARMS[reward[2]][1] as Color).lightened(0.4)
			glyph = CHARM_ICONS.get(reward[2], glyph)
		elif kind == "part":
			glyph = PART_ICONS[reward[2][0]]
		picture = UiStyle.icon(glyph, 26, ink)
		(picture as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.modulate.a = 1.0 if earned or next else 0.65
	column.add_child(picture)
	var title := CareerData.reward_name(reward)
	column.add_child(MenuKit.trimmed(UiStyle.label(title, UiStyle.SIZE_XS,
		UiStyle.TEXT if earned or next else UiStyle.TEXT_DIM, UiStyle.FONT_BOLD), true))
	column.add_child(UiStyle.label(KINDS[kind][0], UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	return tile


## 경험치를 얻는 방법.
static func xp_sources(room: float) -> Control:
	var panel := card()
	var column := UiStyle.column(6)
	panel.add_child(column)
	column.add_child(UiStyle.caption("Earning XP", UiStyle.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2 if room >= 560.0 else 1
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	for item: Array in [
		["Win a match", Progression.WIN_XP], ["Kill", Progression.KILL_XP],
		["Finish a match", Progression.LOSS_XP], ["Headshot bonus", Progression.HEADSHOT_XP],
		["Capture a zone", Progression.CAPTURE_XP],
		["Pick up an enemy dog tag", Progression.CONFIRM_XP],
	]:
		var row := UiStyle.row(8)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(MenuKit.trimmed(UiStyle.label(item[0], UiStyle.SIZE_S)))
		row.add_child(UiStyle.label("+%d" % item[1], UiStyle.SIZE_S, UiStyle.ACCENT,
			UiStyle.FONT_BOLD))
		grid.add_child(row)
	return panel


## 날마다와 주마다의 과제, 평생의 과제.
static func challenges(page: VBoxContainer, room: float, data: Dictionary) -> void:
	var wide := room >= 640.0
	var pair: BoxContainer = UiStyle.row(16) if wide else UiStyle.column(14)
	page.add_child(pair)
	for item: Array in [["Daily", "daily", false], ["Weekly", "weekly", true]]:
		var column := UiStyle.column(6)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair.add_child(column)
		column.add_child(_heading(item[0], "New in %s" % time_left(Challenges.seconds_left(item[2]))))
		for row: Dictionary in data[item[1]]:
			column.add_child(_challenge(row))
	page.add_child(_heading("Lifetime", ""))
	var grid := GridContainer.new()
	grid.columns = 2 if wide else 1
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	page.add_child(grid)
	for row: Dictionary in data["feats"]:
		grid.add_child(_challenge(row))


static func time_left(seconds: int) -> String:
	if seconds >= Challenges.DAY:
		return "%d d %d h" % [seconds / Challenges.DAY, seconds % Challenges.DAY / 3600]
	return "%d h" % (seconds / 3600) if seconds >= 3600 else "%d min" % maxi(seconds / 60, 1)


static func _heading(text: String, side: String) -> Control:
	var row := UiStyle.row(8)
	row.add_child(UiStyle.caption(text, UiStyle.ACCENT, UiStyle.SIZE_S))
	row.add_child(UiStyle.spacer(0.0, 0.0, true))
	if not side.is_empty():
		row.add_child(UiStyle.label(side, UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	return row


## 과제 한 줄: 문구, 보상, 진행 막대. 평생의 과제는 제목과 단계도 보인다.
static func _challenge(row: Dictionary) -> Control:
	var done := bool(row["done"])
	var panel := card(UiStyle.GOOD if done else UiStyle.LINE_STRONG)
	var column := UiStyle.column(4)
	panel.add_child(column)
	var head := UiStyle.row(8)
	column.add_child(head)
	var text := MenuKit.note(str(row["text"]), UiStyle.TEXT_DIM if done else UiStyle.TEXT)
	if row.has("title"):
		var names := UiStyle.column(0)
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.add_child(UiStyle.label("%s  %d / %d"
			% [str(row["title"]).capitalize(), row["tier"], row["tiers"]],
			UiStyle.SIZE_XS, UiStyle.TEXT_DIM, UiStyle.FONT_BOLD))
		names.add_child(text)
		head.add_child(names)
	else:
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(text)
	if done:
		head.add_child(UiStyle.icon("check", UiStyle.SIZE_S, UiStyle.GOOD))
	else:
		head.add_child(UiStyle.label("+%d XP" % row["xp"], UiStyle.SIZE_S, UiStyle.ACCENT,
			UiStyle.FONT_BOLD))
	var foot := UiStyle.row(10)
	column.add_child(foot)
	var progress := bar(row["have"], row["need"], 5.0)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(progress)
	foot.add_child(UiStyle.label("%d / %d" % [row["have"], row["need"]], UiStyle.SIZE_XS,
		UiStyle.TEXT_DIM, UiStyle.FONT_BOLD))
	return panel


## 전적: 큰 숫자 칸, 기록, 방식마다의 승률.
static func record(page: VBoxContainer, room: float, data: Dictionary) -> void:
	if int(data["matches"]) + int(data["kills"]) == 0:
		page.add_child(MenuKit.note("Nothing here yet. Play a match and your record starts.",
			UiStyle.TEXT))
		return
	var hours := int(data["seconds"]) / 3600
	var minutes := int(data["seconds"]) % 3600 / 60
	page.add_child(_tiles(room, [
		["%.2f" % data["kd"], "K / D"], ["%d %%" % roundi(float(data["win_rate"]) * 100.0), "Wins"],
		["%d %%" % roundi(float(data["headshot_rate"]) * 100.0), "Headshots"],
		[str(data["matches"]), "Matches"], [str(data["kills"]), "Kills"],
		[str(data["deaths"]), "Deaths"], [str(data["medals"]), "Medals"],
		["%d h %d min" % [hours, minutes] if hours > 0 else "%d min" % minutes, "Time played"],
	]))
	page.add_child(_heading("Best", ""))
	var best: Array = [
		[str(data["best_kills"]), "Kills in a match"], [str(data["best_streak"]), "Kills in one life"],
		["%d m" % data["longest_kill"], "Longest kill"],
	]
	best.append([str(data["best_wave"]), "Survival wave"] if int(data["best_wave"]) > 0
		else [str(data["favorite_title"]) if int(data["favorite"]) >= 0 else "None", "Favorite weapon"])
	page.add_child(_tiles(room, best))
	if (data["modes"] as Array).is_empty():
		return
	page.add_child(_heading("Modes", "Won / played"))
	for mode: Dictionary in data["modes"]:
		var row := UiStyle.row(14)
		page.add_child(row)
		row.add_child(MenuKit.trimmed(UiStyle.label(str(mode["title"]).capitalize(), UiStyle.SIZE_S)))
		var wins := bar(mode["wins"], mode["matches"], 6.0)
		wins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wins.size_flags_stretch_ratio = 1.4
		row.add_child(wins)
		var count := UiStyle.label("%d / %d" % [mode["wins"], mode["matches"]], UiStyle.SIZE_S,
			UiStyle.TEXT, UiStyle.FONT_BOLD)
		count.custom_minimum_size.x = 76.0
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)


static func _tiles(room: float, items: Array) -> Control:
	var grid := GridContainer.new()
	grid.columns = 4 if room >= 560.0 else 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for item: Array in items:
		var panel := card()
		var column := UiStyle.column(-2)
		panel.add_child(column)
		column.add_child(MenuKit.trimmed(UiStyle.label(str(item[0]), UiStyle.SIZE_L, Color.WHITE,
			UiStyle.display_font()), true))
		column.add_child(MenuKit.trimmed(UiStyle.label(item[1], UiStyle.SIZE_XS, UiStyle.TEXT_DIM)))
		grid.add_child(panel)
	return grid


## 무기마다의 레벨과 기록. 아직 쓰지 않은 총도 레벨 1로 보인다.
static func weapons(page: VBoxContainer, room: float, data: Dictionary) -> void:
	page.add_child(MenuKit.note("Kills with a weapon raise its own level."))
	var seen := {}
	for row: Dictionary in data["weapons"]:
		seen[int(row["id"])] = true
		page.add_child(_weapon(row, room))
	for id in Armory.WEAPONS.size():
		if not seen.has(id) and (id in Armory.PRIMARIES or id in Armory.SIDEARMS):
			page.add_child(_weapon({"id": id, "title": Armory.title(id), "kills": 0, "headshots": 0,
				"longest": 0, "level": 1, "progress": WeaponMastery.progress(0)}, room))


static func _weapon(row: Dictionary, room: float) -> Control:
	var panel := card()
	var line := UiStyle.row(14)
	panel.add_child(line)
	line.add_child(MenuKit.picture(Armory.ICONS[row["id"]],
		Vector2(104.0 if room >= 560.0 else 76.0, 38.0)))
	var text := UiStyle.column(3)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var head := UiStyle.row(8)
	text.add_child(head)
	head.add_child(MenuKit.trimmed(UiStyle.label(str(row["title"]), UiStyle.SIZE_S, UiStyle.TEXT,
		UiStyle.FONT_BOLD)))
	head.add_child(UiStyle.label("Level %d" % row["level"], UiStyle.SIZE_XS, UiStyle.ACCENT,
		UiStyle.FONT_BOLD))
	var need := int(row["progress"][1])
	text.add_child(bar(row["progress"][0] if need > 0 else 1, maxi(need, 1), 5.0))
	var facts := [[str(row["kills"]), "Kills"]]
	if room >= 480.0:
		facts.append(["%d %%" % roundi(100.0 * int(row["headshots"]) / maxf(row["kills"], 1.0)),
			"Headshots"])
		facts.append(["%d m" % row["longest"], "Longest"])
	for fact: Array in facts:
		var column := UiStyle.column(-3)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.custom_minimum_size.x = 68.0
		line.add_child(column)
		for label: Label in [UiStyle.label(fact[0], UiStyle.SIZE_M, Color.WHITE, UiStyle.FONT_BOLD),
				UiStyle.label(fact[1], UiStyle.SIZE_XS, UiStyle.TEXT_DIM)]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			column.add_child(label)
	return panel
