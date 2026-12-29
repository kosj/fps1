extends RefCounted
## 맞혔다는 신호: 피해가 클수록 크게 보이고 들리는지, 방탄복과 막힘이 보통 명중과 갈라지는지, 숫자가 더해지는지.

const HitCue := preload("res://game/combat/hit_cue.gd")
const HitMarker := preload("res://game/ui/hit_marker.gd")


func test_a_heavy_hit_looks_and_sounds_heavier() -> String:
	var before := [-1.0, -INF, INF]
	# 산탄 한 알, 돌격소총 몸통과 머리, 산탄 다섯 알.
	for dealt: float in [17.0, 28.0, 46.0, 85.0]:
		var marker := HitMarker.new()
		marker.hit(false, false, dealt, false)
		if marker.weight < before[0] or HitCue.tick_db(dealt) < before[1] \
				or HitCue.tick_pitch(dealt) > before[2]:
			return "%d damage says less than a weaker hit" % dealt
		before = [marker.weight, HitCue.tick_db(dealt), HitCue.tick_pitch(dealt)]
	if HitCue.tick_db(85.0) - HitCue.tick_db(17.0) < 6.0:
		return "five pellets are not clearly louder than one"
	return "" if HitCue.weight(5.0) == 0.0 and HitCue.weight(400.0) == 1.0 else "weight left 0..1"


func test_only_more_than_full_health_counts_as_armor() -> String:
	if HitCue.is_armored(100.0, 100.0) or HitCue.is_armored(40.0, 100.0):
		return "a plain full-health enemy looks armored"
	if not HitCue.is_armored(150.0, 100.0):
		return "50 armor on top of 100 health does not show"
	# 체력 200 규칙에서는 200이 보통이다.
	return "" if not HitCue.is_armored(200.0, 200.0) else "a health rule looks like armor"


func test_a_blocked_shot_never_hides_a_real_hit() -> String:
	var marker := HitMarker.new()
	if not marker.block() or not marker.blocked:
		return "the first blocked pellet showed nothing"
	if marker.block():
		return "every pellet of one shell ticks"
	marker.hit(false, false, 34.0, false)
	if marker.blocked or marker.block() or marker.blocked:
		return "a blocked pellet covered the pellet that hurt someone"
	marker.tick(0.2)
	return "" if marker.block() else "the next shot into a shield showed nothing"


func test_one_blast_shows_its_kill() -> String:
	var marker := HitMarker.new()
	marker.hit(false, true, 100.0, false)
	marker.hit(false, false, 20.0, false)
	if not marker.killed or marker.weight < 1.0:
		return "someone grazed by the same blast hid the kill"
	marker.tick(0.1)
	marker.hit(false, false, 20.0, false)
	return "" if not marker.killed else "the next bullet still says kill"


func test_damage_numbers_add_up_over_a_burst() -> String:
	var marker := HitMarker.new()
	for shot in 3:
		marker.hit(false, false, 28.0, false)
		marker.tick(0.09)
	if roundi(marker.total) != 84:
		return "three hits of 28 add up to %d" % roundi(marker.total)
	marker.hit(false, true, 16.0, false)
	if roundi(marker.total) != 100:
		return "a kill from full health shows %d" % roundi(marker.total)
	marker.tick(0.2)
	marker.hit(false, false, 28.0, false)
	if roundi(marker.total) != 28:
		return "the next enemy starts at %d" % roundi(marker.total)
	marker.tick(HitCue.SUM_TIME + 0.1)
	marker.hit(false, false, 30.0, false)
	return "" if roundi(marker.total) == 30 else "an old burst was kept: %d" % roundi(marker.total)


func test_the_crosshair_steps_back_while_the_marker_is_up() -> String:
	var marker := HitMarker.new()
	if marker.lines_alpha() != 1.0:
		return "the crosshair is faded with nothing to show"
	marker.hit(false, false, 28.0, false)
	if marker.lines_alpha() > 0.45 or marker.lines_alpha() < 0.25:
		return "the crosshair is at %.2f under a fresh marker" % marker.lines_alpha()
	marker.tick(0.5)
	return "" if marker.lines_alpha() == 1.0 and not marker.showing() else "it never came back"
