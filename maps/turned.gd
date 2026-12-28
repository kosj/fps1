extends RefCounted
## 비스듬히 놓인 상자의 셈. 배치 상자는 [중심, 크기, 재질 종류, ...]이고, 맨 끝에 숫자가 있으면 위에서 보아
## 시계 반대 방향으로 돌린 각도(도)다. 없으면 0. 충돌, 모양, 미니맵, 발소리, 탄흔, 빛 해시, 평면도가 모두
## 여기서 같은 각도를 읽는다. 순수 계산이라 단위 테스트할 수 있다(tests/test_layout.gd).


## 돌린 각도(도).
static func yaw_of(box: Array) -> float:
	var last: Variant = box[-1]
	return float(last) if last is float or last is int else 0.0


static func basis_of(box: Array) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw_of(box)))


## 상자의 자리: 상자 안의 좌표(중심이 원점, 축이 상자의 변)를 맵의 좌표로 옮긴다.
static func place_of(box: Array) -> Transform3D:
	return Transform3D(basis_of(box), box[0])


## 점에서 상자의 여섯 면까지 거리(축마다, 상자 속이면 음수).
static func gap(box: Array, point: Vector3) -> Vector3:
	var offset: Vector3 = point - (box[0] as Vector3)
	if yaw_of(box) != 0.0:
		offset = offset * basis_of(box)
	return offset.abs() - (box[1] as Vector3) * 0.5


## 돌린 상자를 모두 담는, 축에 나란한 상자의 절반 크기.
static func reach_of(box: Array) -> Vector3:
	var half := (box[1] as Vector3) * 0.5
	var basis := basis_of(box)
	return Vector3(
		absf(basis.x.x) * half.x + absf(basis.z.x) * half.z, half.y,
		absf(basis.x.z) * half.x + absf(basis.z.z) * half.z
	)


## 위에서 본 네 꼭짓점(x, z).
static func corners_of(box: Array) -> PackedVector2Array:
	var place := place_of(box)
	var half := (box[1] as Vector3) * 0.5
	var found := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := place * Vector3(corner.x * half.x, 0.0, corner.y * half.z)
		found.append(Vector2(at.x, at.z))
	return found
