extends RefCounted
## 내용 지문(game/net/content_print.gd): 판정에 쓰는 숫자가 다르면 다르고, 겉모습만 다르면 같다. 그리고 숫자는
## 그대로인데 이동을 계산하는 방법이 바뀌면 형식 번호를 올렸는지.

const ContentPrint := preload("res://game/net/content_print.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const MoveMath := preload("res://game/movement/move_math.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Catalog := preload("res://maps/catalog.gd")
## 지금 VERSION에서 정해진 입력으로 계산한 이동과 피해의 지문. 아래 테스트가 실패하면 net_protocol.gd의
## VERSION을 올리고 실패 메시지에 나온 새 지문을 여기에 적는다.
const VERSION := 11
const TRACE := 2529207725


func test_changing_how_things_are_computed_needs_a_new_version() -> String:
	var found := _trace()
	if found != TRACE or Protocol.VERSION != VERSION:
		return "movement or damage is computed differently: raise Protocol.VERSION (now %d) " \
			% Protocol.VERSION + "and set TRACE := %d" % found
	return ""


func test_a_retuned_gun_changes_the_print() -> String:
	var gun: Resource = Armory.WEAPONS[0]
	var plain := ContentPrint.of({"gun": ContentPrint.weapon(gun)})
	var other: Resource = gun.duplicate()
	other.recoil_recovery = float(gun.recoil_recovery) + 0.5
	if ContentPrint.of({"gun": ContentPrint.weapon(other)}) == plain:
		return "a different recoil has the same print"
	other = gun.duplicate()
	other.display_name = "ANOTHER NAME"
	other.model_path = ""
	if ContentPrint.of({"gun": ContentPrint.weapon(other)}) != plain:
		return "a new name or model locks out old clients"
	return ""


func test_a_moved_box_changes_the_print() -> String:
	var layout := ContentPrint.layout("harbor")
	if ContentPrint.of({"map": layout}) != ContentPrint.of({"map": ContentPrint.layout("harbor")}):
		return "the same map has two prints"
	if (layout["half_boxes"] as Array).is_empty() or (layout["half_spawns"] as Array).is_empty():
		return "the layout of the map is not read"
	var boxes: Array = (layout["half_boxes"] as Array).duplicate(true)
	boxes[0] = [boxes[0][0] + Vector3(0.0, 0.0, 0.25)] + (boxes[0] as Array).slice(1)
	layout["half_boxes"] = boxes
	var moved := ContentPrint.of({"map": layout})
	return "" if moved != ContentPrint.of({"map": ContentPrint.layout("harbor")}) \
		else "a box moved by 25 cm has the same print"


func test_everything_that_matters_is_in_the_print() -> String:
	var parts := ContentPrint.contents()
	for map_name: String in Catalog.names():
		if not parts.has("map " + map_name):
			return "%s is missing" % map_name
	var gun: Dictionary = parts["weapon 0"]
	for field: String in ["damage", "fire_interval", "recoil_pattern", "move_scale", "hip_spread_deg"]:
		if not gun.has(field):
			return "%s is missing from the guns" % field
	return "" if gun.keys().all(func(name: String) -> bool: return not name.contains("sound")) \
		else "sounds are compared"


func test_text_and_resources_are_left_out() -> String:
	var kept: Variant = ContentPrint.numbers(
		{"a": 1, "b": "text", "c": [Vector3.ONE, null], "d": RefCounted})
	return "" if kept == [["a", 1], ["c", [Vector3.ONE, null]]] else "kept %s" % [kept]


## 달리고, 미끄러지고, 멈추고, 넘는 동안의 속도와 자리, 총마다 거리에 따른 피해와 반동을 한 수로.
func _trace() -> int:
	var lines := PackedStringArray()
	var speed := Vector3.ZERO
	for tick in 60:
		var wish := MoveMath.wish_velocity(Vector2(0.3, -1.0), tick * 0.05, tick < 40, tick > 50)
		speed = MoveMath.accelerate(speed, wish, tick % 20 < 15, 1.0 / 60.0)
		if tick % 10 == 0:
			lines.append(_short(speed))
	speed = MoveMath.slide_start_velocity(speed)
	for tick in 20:
		speed = MoveMath.slide_step(speed, 1.0 / 60.0)
	lines.append(_short(speed))
	lines.append(_short(MoveMath.mantle_position(Vector3.ZERO, Vector3(1.0, 1.2, 0.5), 0.4)))
	for step in 9:
		lines.append("%s %s" % [MoveMath.can_mantle(step * 0.25), MoveMath.can_climb(step * 0.25, 0.3)])
	for id in Armory.WEAPONS.size():
		var gun = Attachments.apply(Armory.WEAPONS[id], 13)
		for distance: float in [5.0, 30.0, 70.0]:
			lines.append("%.3f" % WeaponState.damage_at(gun, distance, false))
		lines.append("%.4v" % WeaponState.kick_at(gun, 5))
	return "|".join(lines).hash()


static func _short(at: Vector3) -> String:
	return "%.3f %.3f %.3f" % [at.x, at.y, at.z]
