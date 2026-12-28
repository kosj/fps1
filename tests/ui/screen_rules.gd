extends RefCounted
## 화면마다 지켜야 할 약속(ui_screens.gd의 extra_problems가 부른다). 한 번 어겼던 것들이라 다시 어기면 잡는다.
## - 피격 방향의 고리는 점수판과 알림에 가리지 않는다.
## - 화면 밖의 거점을 가리키는 표시는 조준선에서 떨어져 있다.
## - 결과 화면은 얻은 것(풀린 무기, 끝낸 과제)을 스크롤하지 않아도 보여 준다.
## - PLAY 판의 맵 카드는 1280x720 창에서 온전히 보이고, 휴대폰에서도 고를 수 있을 만큼 보인다.

const DangerRing := preload("res://game/ui/hud/danger_ring.gd")
const Catalog := preload("res://maps/catalog.gd")
const Hud := preload("res://game/ui/hud.gd")
## 거점 표시의 가운데가 조준선에서 떨어져야 하는 거리(24 px 칸과 거리 글자까지 조준선 밖에 있도록).
const MARKER_CLEAR := 90.0
const DESKTOP := Vector2(1280.0, 720.0)
## 휴대폰에서 스크롤하기 전에 보여야 하는 맵 카드의 높이(이름까지 보이게).
const PEEK := 90.0


static func check_center(found: PackedStringArray, hud: Hud, canvas: Vector2) -> void:
	var middle := canvas * 0.5
	var ring: DangerRing = hud._ring
	var head: Control = hud._score
	if head.is_visible_in_tree() and hud._top.modulate.a > 0.05:
		var top := middle.y - ring.damage_radius - DangerRing.ARC_REACH
		if top < head.get_global_rect().end.y:
			found.append("the damage arc (from y %d) is behind the score (to y %d)" % [
				top, head.get_global_rect().end.y])
	for part: String in hud._parts:
		var node: Control = hud._parts[part]
		if node.get_parent() == ring.get_parent() and node.get_index() > ring.get_index():
			found.append("hud %s is drawn over the damage arc" % part)
	var ring_of: PackedFloat32Array = hud._markers.ring
	for index in ring_of.size():
		if ring_of[index] < MARKER_CLEAR - 0.5:
			found.append("an objective marker can come within %d px of the crosshair" % ring_of[index])
			break


static func check_rewards(found: PackedStringArray, result: Control) -> void:
	var lines := 0
	for node: Control in result.find_children("*", "Control", true, false):
		if not node.has_meta("reward"):
			continue
		lines += 1
		var shown := _visible_part(node)
		if shown.size.y < node.size.y - 1.0:
			found.append("the reward line '%s' is below the fold (%d of %d px shown)" % [
				node.get_meta("reward"), shown.size.y, node.size.y])
	if lines == 0:
		found.append("the result shows no reward line")


static func check_maps(found: PackedStringArray, menu: Node, canvas: Vector2) -> void:
	var names := Catalog.names()
	var first := true
	for card: Button in menu.find_children("*", "Button", true, false):
		if not card.is_visible_in_tree() or not card.get_meta("value", "") in names:
			continue
		var shown := _visible_part(card).size.y
		var wide := canvas.x >= DESKTOP.x and canvas.y >= DESKTOP.y - 1.0
		var wanted := card.size.y - 1.0 if wide else 0.0
		if first and canvas.y >= 480.0:
			wanted = maxf(wanted, PEEK)
		first = false
		if shown < wanted:
			found.append("the map card '%s' shows %d of %d px" % [
				card.get_meta("value"), shown, card.size.y])


## 스크롤 칸에 잘리고 남은, 지금 보이는 부분.
static func _visible_part(node: Control) -> Rect2:
	var rect := node.get_global_rect()
	var parent := node.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			rect = rect.intersection((parent as Control).get_global_rect())
		parent = parent.get_parent()
	return rect
