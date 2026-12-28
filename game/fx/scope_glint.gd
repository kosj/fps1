extends RefCounted
## 저격 조준경의 반짝임. 배율 조준경으로 이쪽을 겨누고 있는 사람은 멀리서도 눈에 띈다: 먼 저격수에게
## 이유 없이 쓰러지지 않게 하는 신호다(소총의 조준경은 반짝이지 않는다). 벽과 연기에는 가린다.

const FxHub := preload("res://game/fx/fx_hub.gd")
## 이 각도(도) 안에서 나를 겨눌 때, 이 거리(m)보다 멀 때만 보인다.
const CONE := 9.0
const NEAREST := 14.0
const EVERY := 0.08
const LIFE := 0.15


## 때가 됐으면 한 번 반짝이고, 다음에 반짝일 때까지의 시간을 돌려준다. at은 조준경의 앞, look은 겨누는 방향.
static func shine(parent: Node3D, at: Vector3, look: Vector3, wait: float) -> float:
	if wait > 0.0:
		return wait
	var camera := parent.get_viewport().get_camera_3d()
	var hub := FxHub.of(parent)
	if camera == null or hub == null:
		return EVERY
	var offset := camera.global_position - at
	var distance := offset.length()
	var facing := look.angle_to(offset)
	if distance < NEAREST or facing > deg_to_rad(CONE):
		return EVERY
	var strength := 1.0 - facing / deg_to_rad(CONE) * 0.6
	hub.call("emit",
		at, Vector3.ZERO, Vector2(0.0, LIFE), Vector2.ONE * clampf(distance * 0.03, 0.5, 2.2) * strength,
		Vector2i(FxHub.STAR, FxHub.BIG), Color(1.0, 1.0, 1.0, 0.9), Vector3.ZERO, -1.2
	)
	return EVERY
