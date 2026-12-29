extends RefCounted
## 맵의 구조물 합치기(game/world/map_look.gd의 merge)와 실내등: 합친 뒤에도 등은 전에 비추던 것을 모두 비추고,
## 닿지 않던 것은 비추지 않는다(메시 하나에 닿는 등을 모두 픽셀마다 셈하므로 느려진다).

const MapLook := preload("res://game/world/map_look.gd")
const BOX := Vector3(2.0, 2.0, 2.0)


func test_a_lamp_still_reaches_what_it_lit_and_nothing_else() -> String:
	var lamps := []
	for side: float in [1.0, -1.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(3.0, 2.0, 30.0 * side)
		lamp.omni_range = 9.0
		lamps.append(lamp)
	# 남쪽 방, 북쪽 방, 등이 닿지 않는 가운데, 남쪽 방 등의 바로 바깥.
	var spots := [
		Vector3(0.0, 1.0, 30.0), Vector3(0.0, 1.0, -30.0), Vector3.UP, Vector3(3.0, 1.0, 18.0)
	]
	var reach := {}
	var layers := []
	for spot: Vector3 in spots:
		var part := [Transform3D(Basis.IDENTITY, spot), BOX]
		layers.append(MapLook.LIT_LAYERS[MapLook.lit_side(part, lamps, reach)])
	MapLook.aim_lamps(lamps, reach)
	var failure := ""
	for lamp: OmniLight3D in lamps:
		for index in spots.size():
			var near: bool = (spots[index] as Vector3).distance_to(lamp.position) < lamp.omni_range
			if near != (int(layers[index]) & lamp.light_cull_mask != 0):
				failure = "lamp at %s, box at %s: near %s" % [lamp.position, spots[index], near]
		if lamp.light_cull_mask & 1 == 0:
			failure = "the lamp no longer lights the soldiers"
	for lamp: OmniLight3D in lamps:
		lamp.free()
	return failure


func test_a_long_box_is_lit_from_its_end() -> String:
	# 상자의 가운데가 멀어도 끝이 등 가까이 있으면 비춰야 한다.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 2.0, 20.0)
	lamp.omni_range = 5.0
	var reach := {}
	var part := [Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 2.0)), Vector3(0.3, 2.0, 30.0)]
	var side := MapLook.lit_side(part, [lamp], reach)
	lamp.free()
	return "" if side == 1 else "side %d" % side
