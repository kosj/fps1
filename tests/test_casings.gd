extends RefCounted
## 내 발치에 떨어지는 탄피(casings.gd): 쏜 뒤에 떨어지고, 연사하는 동안에는 자리를 쓰지 않고, 총과 바닥을 따른다.

const Casings := preload("res://game/audio/casings.gd")
const Table := preload("res://game/audio/sound_table.gd")
const Armory := preload("res://game/weapons/armory.gd")
const STEP := 1.0 / 60.0


func test_one_shot_drops_one_casing_after_a_moment() -> String:
	var casings := Casings.new()
	casings.fired()
	var heard: Array[int] = []
	for frame in 120:
		if casings.advance(STEP):
			heard.append(frame)
	if heard.size() != 1:
		return "one shot dropped %d casings" % heard.size()
	var at := heard[0] * STEP
	return "" if at > 0.4 and at < 0.8 else "it landed after %.2f s" % at


## 연사하는 동안에는 총소리에 묻히므로 내지 않고, 멈춘 뒤에 몇 개만 떨어진다.
func test_a_burst_is_followed_by_a_few_casings() -> String:
	var casings := Casings.new()
	var during := 0
	var after := 0
	for frame in 240:
		var firing := frame < 120
		if firing and frame % 5 == 0:
			casings.fired()
		if casings.advance(STEP):
			if firing:
				during += 1
			else:
				after += 1
	if during > 0:
		return "%d casings were heard under the burst" % during
	return "" if after >= 1 and after <= Casings.MOST else "%d casings after the burst" % after


func test_the_casing_fits_the_gun_and_the_floor() -> String:
	for id in Armory.WEAPONS.size():
		var data: Resource = Armory.WEAPONS[id]
		var gun := Table.gun(data)
		var drops := not Casings.sound(gun, "concrete").is_empty()
		# 리볼버는 탄피를 실린더에 두었다가 장전할 때 버린다.
		if drops == (bool(data.get("blade")) or gun == "revolver"):
			return "%s should%s drop a casing" % [gun, " not" if drops else ""]
	for surface: String in Table.IMPACTS:
		if not Table.CASINGS.has(Casings.sound("rifle", surface)[0]):
			return "no casing sound for %s" % surface
	if Casings.sound("rifle", "dirt")[0] == Casings.sound("rifle", "concrete")[0]:
		return "dirt should not ring like concrete"
	if Casings.sound("sniper", "metal")[1] >= Casings.sound("smg", "metal")[1]:
		return "a big casing should ring lower"
	return ""
