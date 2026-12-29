extends Resource
## 무기 한 종의 밸런스 데이터. 코드 수정 없이 .tres 파일로 조정한다.

const GunModels := preload("res://game/weapons/gun_models.gd")
const RecoilProfile := preload("res://game/weapons/recoil_profile.gd")

@export var display_name := "Rifle"
@export var automatic := true
## 칼: 쏘지 않고, 발사 버튼이 근접 공격이 된다.
@export var blade := false
## 부착물(game/weapons/attachments.gd)을 달 수 있는지.
@export var takes_attachments := true

## 한 번 쏠 때 나가는 탄 수. 산탄총은 여러 발이다.
@export var pellets := 1
## 산탄이 조준점 주위로 퍼지는 각도(지향 사격, 정조준).
@export var pellet_spread_deg := 0.0
@export var ads_pellet_spread_deg := 0.0
## 몇 발마다 예광탄 줄을 그릴지. 연사 총은 매 발 그리면 화면이 어지럽다.
@export var tracer_every := 1

@export_group("Sound")
## 발사음. 비우면 합성음을 쓴다.
@export var shot_sound: AudioStream
## 장전 소리: 시작(탄창 빼기), 중간(reload_mid_count번 고르게, 산탄 한 발씩 넣기), 끝(끼우고 장전).
@export var reload_start_sound: AudioStream
@export var reload_mid_sound: AudioStream
@export var reload_mid_count := 0
@export var reload_end_sound: AudioStream
## 쏜 뒤 손으로 넘기는 소리(산탄총 펌프, 저격총 노리쇠). 비우면 내지 않는다.
@export var cycle_sound: AudioStream

@export_group("Model")
## 재장전 동작(game/weapons/reload_track.gd): "mag", "slap", "pistol", "revolver", "shells", "bolt",
## "belt".
@export var reload_style := "mag"
## 1인칭 모델(GLB)의 경로. body / mag / action 부품과 muzzle 위치를 담고 있다. 비우면 임시 상자 모델.
## 웹은 총 모델을 늦게 받으므로 데이터와 함께 읽지 않는다. 꺼내 쓸 때는 model을 부른다: 아직 없으면
## 대신할 모델이 나온다(gun_models.gd).
@export_file("*.glb") var model_path := ""
## 정조준할 때 화면 중앙에 올 조준선 높이(총열 축 기준, m).
@export var sight_height := 0.085
## 조준경을 올리는 기준 높이(총열 축 기준, m). 가늠자의 조준선보다 조금 낮다(attachments.gd).
@export var optic_base := 0.078
## 정조준할 때 눈에서 총 원점까지의 거리(m). 개머리판이 긴 총은 줄여서 눈을 뒤쪽에 둔다.
@export var aim_distance := 0.2
## 가늠쇠 구슬만 있는 총은 정조준할 때 총구를 이만큼(도) 들어, 리시버가 과녁 아래를 가리지 않게 한다.
## 총 원점에서 bead_distance(m) 앞의 구슬이 그대로 화면 가운데에 남는다.
@export var aim_tilt := 0.0
@export var bead_distance := 0.0
## 1인칭 손목 위치(총 원점 기준, m). 오른손은 손잡이를 쥐고, 왼손은 총열 덮개를 왼쪽 아래에서 감싼다.
@export var grip_point := Vector3(0.02, -0.1, 0.07)
@export var support_point := Vector3(-0.022, -0.085, -0.21)
## 오른팔 팔꿈치 자리와 오른손 비틀기(도. 90이면 손등이 오른쪽을 본다).
@export var grip_elbow := Vector3(0.14, -0.3, 0.5)
@export var grip_roll := 90.0
## 지향 사격 때 총 위치를 기본 자리에서 옮기는 양(m). 작은 권총은 위로, 가운데로 당긴다.
@export var hip_offset := Vector3.ZERO
## 왼팔 팔꿈치 자리와 왼손 비틀기(도). 소총은 왼쪽 아래에서 올라온 팔로 손바닥을 위로 조금 비틀어
## 덮개를 감싸고(192: 손가락이 덮개 오른쪽을 감아 오른다), 권총은 오른손을 왼쪽에서 감싼다(270).
@export var support_elbow := Vector3(-0.22, -0.28, 0.06)
@export var support_roll := 175.0
## 재장전에서 왼손이 장전 손잡이를 당기는 자리와, 오른손이 노리쇠를 잡는 자리(손목, 총 원점 기준).
@export var rack_point := Vector3(-0.055, 0.0, 0.17)
@export var bolt_point := Vector3(0.075, -0.04, 0.145)
## 왼손도 손잡이를 쥐는 모양(권총을 두 손으로 감싸 쥘 때). 아니면 덮개를 받치는 모양.
@export var support_grips := false
## 조준경이 화면을 가리는 총은 정조준 중에 모델을 숨긴다.
@export var hide_when_aimed := false

@export_group("Feel")
## 쏠 때 화면이 받는 충격(game/player/shot_punch.gd): 옆으로 기우는 각도(도), 시야가 넓어지는 각도(도, 시야각 80 기준),
## 돌아오는 시간(초). 조준점은 움직이지 않는다.
@export var shot_roll_deg := 0.15
@export var shot_fov_deg := 0.4
@export var shot_return := 0.09
## 손안에서 총이 튀는 모양(game/weapons/recoil_profile.gd). 조준점은 움직이지 않는다.
@export var kick_profile: RecoilProfile
## 총을 다루는 몸짓의 갈래(game/weapons/carry_styles.gd): "pistol", "light", "rifle", "long", "heavy",
## "blade".
@export var carry := "rifle"
## 장전 손잡이가 노리쇠와 따로 노는지(AR 계열). 쏠 때 노리쇠만 오간다.
@export var loose_handle := false
## 뱉는 탄피(game/fx/casing_pool.gd의 KINDS): "556", "762", "9mm", "357", "12g". 비우면 쏠 때 뱉지 않는다.
@export var casing := ""
## 배출구의 가운데(총 원점 기준 m)와 탄피가 튀어 나가는 빠르기(m/s. +x 오른쪽, +y 위, +z 몸 쪽).
@export var eject_point := Vector3(0.025, 0.02, -0.09)
@export var eject_way := Vector3(2.8, 1.4, 0.4)
## 탄띠 고리가 나오는 자리(경기관총). 영벡터면 고리가 없다.
@export var link_point := Vector3.ZERO

@export_group("Damage")
@export var damage := 28.0
@export var min_damage := 18.0
@export var headshot_multiplier := 1.5
## 가슴 위쪽(명치부터 어깨)을 맞혔을 때 곱한다. 저격총은 가슴이나 머리라야 한 발에, 지정사수 소총은 두 발 가운데
## 하나가 가슴이나 머리라야 두 발에 잡는다(배와 다리만 맞히면 한 발씩 더 든다).
@export var chest_multiplier := 1.0
## 이 거리(m)부터 피해가 줄기 시작한다.
@export var falloff_start := 25.0
## 이 거리(m)부터는 min_damage가 적용된다.
@export var falloff_end := 60.0
@export var max_range := 200.0

@export_group("Handling")
## 발사 간격(초). 0.085초는 분당 약 705발.
@export var fire_interval := 0.085
## 아직 쏠 수 없을 때(연사 간격, 재장전 끝) 짧게 누른 방아쇠를 기억하는 시간(초). 쏠 수 있는 첫 틱에 나간다.
## 간격이 긴 총일수록 일찍 누르므로 길게 둔다.
@export var fire_buffer := 0.12
@export var magazine_size := 30
@export var reload_time := 1.9
## 탄창이 다 비었을 때 재장전에 곱한다(노리쇠를 당기는 동작이 더 붙는다).
@export var empty_reload_scale := 1.2
## 한 발씩 넣는 총(산탄총): 한 발에 걸리는 시간(초). 0이면 탄창을 통째로 간다. 넣는 중에 쏘면 끊긴다.
## 이때 reload_time은 넣기 앞뒤 동작에 걸리는 시간이다(절반씩).
@export var shell_time := 0.0
@export var ads_time := 0.2
@export var ads_fov := 55.0
## 달리기를 멈추고 쏠 수 있을 때까지의 시간(초). 정조준은 바로 시작된다.
@export var sprint_out := 0.2
## 이 무기를 꺼내는 데 걸리는 시간(초).
@export var swap_time := 0.4
## 정조준한 채 숨 때문에 조준점이 흔들리는 폭(도, game/weapons/sway.gd). 0이면 흔들리지 않는다.
@export var sway_deg := 0.0

@export_group("Mobility")
## 들고 있을 때와 정조준할 때의 이동 속도 배율.
@export var move_scale := 1.0
@export var ads_move_scale := 0.6

@export_group("Accuracy")
@export var hip_spread_deg := 2.2
@export var ads_spread_deg := 0.15
## 최고 속도로 이동할 때 지향 사격에 더해지는 퍼짐.
@export var move_spread_deg := 1.5
## 지향 사격으로 이어 쏠 때 한 발마다 더 퍼지는 각도(BLOOM_SHOTS발까지 쌓인다). 끊어 쏘면 돌아온다.
@export var hip_bloom_deg := 0.0
## 공중에 떠 있을 때 더해지는 퍼짐. 정조준 중에도 AIR_ADS_SHARE만큼 더해진다.
@export var air_spread_deg := 3.0

@export_group("Recoil")
## 발사 순서별 반동(도). x: 좌우(오른쪽이 +), y: 상승.
## 무작위가 아닌 고정 패턴이라 연습으로 제어할 수 있다.
@export var recoil_pattern := PackedVector2Array()
## 패턴을 다 쓴 뒤 되풀이할 마지막 발수. 좌우의 합이 0에 가까운 구간이라야 한쪽으로 흐르지 않는다.
@export var recoil_loop := 1
## 쏘기를 멈춘 뒤 시점이 돌아오는 빠르기(1/초). 10이면 0.3초쯤 걸린다.
@export var recoil_recovery := 10.0
## 이 시간(초) 동안 쏘지 않으면 패턴이 처음으로 돌아간다.
@export var recoil_reset_time := 0.35
## 정조준과 지향 사격에서 반동에 곱한다.
@export var ads_recoil_scale := 0.5
@export var hip_recoil_scale := 1.0

## 부착물(game/weapons/attachments.gd)을 단 사본에서만 바뀐다. 원래 데이터는 모두 기본값이다.
## base는 원래 데이터, build는 빌드 코드, optic·muzzle은 고른 번호다.
var base: Resource
var build := 0
var optic := 0
var muzzle := 0
var extended_mag := false
## 소음기: 쏴도 적 미니맵에 뜨지 않고 총소리가 작다.
var suppressed := false
## 총 모델의 장면(아직 받지 못한 웹에서는 대신할 모델).
var model: PackedScene:
	get:
		return GunModels.scene(model_path)


## 쏜 뒤 손으로 넘기는 총인지(산탄총 펌프, 저격총 노리쇠).
func hand_cycled() -> bool:
	return cycle_sound != null


## 한 발씩 넣는 총인지.
func loads_shells() -> bool:
	return shell_time > 0.0


## 쏠 때 노리쇠가 뒤로 가는 거리(m).
func bolt_travel() -> float:
	return kick_profile.bolt_travel * 0.001 if kick_profile != null else 0.0
