extends Resource
## 총 하나가 손안에서 튀는 모양(보이는 것만). 조준점이 움직이는 양은 weapon_data.gd의 recoil_pattern이고,
## 여기의 값은 판정과 서버에 아무 영향이 없다. 계산은 recoil_rig.gd가 한다. 길이는 mm, 각도는 도.
## 한 발은 세 겹이다: 두 프레임 안에 튀는 것(back, rise, pitch, yaw, roll) → 어깨가 밀려 연사 동안 쌓이는 것
## (push) → 제자리를 조금 지나쳤다 자리 잡는 것(frequency, damping).

## 튀어 오르는 시간(초)과, 돌아오며 흔들리는 빠르기(Hz)와 감쇠비. 가벼운 총은 빠르게, 무거운 총은 느리게 돌아온다.
@export var attack := 0.022
@export var frequency := 3.4
@export var damping := 0.55
## 지향 사격: 뒤로, 위로 밀리는 거리와 총구가 들리는 각도.
@export var back := 16.0
@export var rise := 2.0
@export var pitch := 1.2
## 발마다 달라지는 좌우와 기울기의 폭.
@export var yaw := 0.35
@export var roll := 1.1
## 도는 중심(총 원점 기준 m): 긴 총은 어깨에 댄 개머리판, 권총은 손목.
@export var pivot := Vector3(0.0, -0.03, 0.36)

@export_group("Shoulder")
## 한 발마다 어깨가 더 밀리는 거리와 그 끝, 그때 들리는 총구. 쏘기를 멈추면 settle초에 걸쳐 되민다.
@export var push := 4.0
@export var push_limit := 14.0
@export var push_pitch := 0.5
@export var settle := 0.16

@export_group("Aimed")
## 정조준: 뒤로 밀리는 거리는 back의 이 몫이다.
@export var aim_back := 0.7
## 가늠쇠가 튀는 각도(위, 옆)와 총이 조준선을 축으로 기우는 각도. 다음 발 전에 0으로 돌아온다(조준선은 늘 탄이
## 가는 곳을 말해야 한다). aim_time은 돌아오는 가장 긴 시간(초): 연사 간격이 더 짧으면 그 안에 끝난다.
@export var aim_jump := 0.35
@export var aim_side := 0.12
@export var aim_roll := 0.9
@export var aim_time := 0.16

@export_group("Action")
## 노리쇠(슬라이드)가 한 번 오가는 시간(초)과 뒤로 가는 거리. 0이면 쏠 때 움직이지 않는다(손으로 넘기는 총).
@export var bolt_time := 0.055
@export var bolt_travel := 45.0
## 마지막 탄을 쏘면 뒤로 걸린 채 서는지.
@export var holds_open := true
## 노리쇠가 닫히며 총을 앞으로 되미는 양(back의 몫).
@export var bolt_slam := 0.12
