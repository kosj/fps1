extends RefCounted
## 시야각 계산.
## - 설정의 시야각은 Call of Duty(PC)처럼 16:9 화면의 가로 각도(도)로 다룬다(기본 80, 범위 60~120이 그쪽 관례).
##   카메라(Camera3D.keep_aspect = KEEP_HEIGHT)에는 세로 각도로 넣는다. 화면이 16:9보다 넓은 휴대폰에서는
##   가로가 더 넓어진다(Hor+).
## - 정조준 시야는 총마다 정한 배율을 지킨다(맨눈 시야를 바꿔도 같은 배율로 당겨 보인다).
## - 1인칭 총 모델은 카메라와 같은 시야로 그려지므로, 시야를 바꾸면 총이 늘어나거나 줄어 보인다.
##   총 모델을 카메라 기준 화면 방향(x, y)으로만 view_model_scale만큼 늘이면 원래 시야에서처럼 보인다.

const ASPECT := 16.0 / 9.0
## 달리기로 시야가 넓어지고 돌아오는 빠르기(1/초).
const RUSH_SPEED := 12.0


static func vertical_from_horizontal(horizontal: float, aspect := ASPECT) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(horizontal) / 2.0) / aspect))


static func horizontal_from_vertical(vertical: float, aspect := ASPECT) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(vertical) / 2.0) * aspect))


## 정조준 세로 시야. 기본 시야 base에서 ads로 당기던 배율(반각 탄젠트의 비)을 맨눈 시야 hip에도 적용한다.
static func ads_fov(hip: float, ads: float, base: float) -> float:
	var zoom := tan(deg_to_rad(ads) / 2.0) / tan(deg_to_rad(base) / 2.0)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(hip) / 2.0) * zoom))


## 총 모델을 기본 시야 base에서처럼 보이게 하는 화면 방향(x, y) 배율. 정조준 중에도 그대로 맞는다.
static func view_model_scale(hip: float, base: float) -> float:
	return tan(deg_to_rad(hip) / 2.0) / tan(deg_to_rad(base) / 2.0)


## 화면에 쓸 세로 시야. 정조준 정도(aim, 0~1)를 그대로 따른다: 조준기가 가운데 온 순간에 다 당겨져 있다.
## rush는 달릴 때 넓어진 만큼(도)이고, 겨누면 사라진다.
static func shown(hip: float, ads: float, aim: float, rush: float) -> float:
	return lerpf(hip, ads, smoothstep(0.0, 1.0, aim)) + rush * (1.0 - aim)


## 넓어진 만큼을 목표로 부드럽게 옮긴다. 프레임 속도와 상관없이 같은 시간이 걸린다.
static func ease_rush(now: float, target: float, delta: float) -> float:
	return lerpf(target, now, exp(-RUSH_SPEED * delta))
