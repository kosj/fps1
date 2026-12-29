extends RefCounted
## 봇 하나가 이번 틱에 아는 것. 봇 감독(bot_director.gd)이 채우고 combat_bot.gd가 읽는다.
## 봇마다 하나를 만들어 계속 다시 쓴다(틱마다 새로 만들지 않는다). 노드와 무관해 단위 테스트에서
## 직접 채워 넣을 수 있다.

## 할 일의 종류: 돌아다니기, 그곳으로 가기, 그 근처를 지키기, 사람을 따라다니기, 그 자리에 멈춰 서서
## 폭탄을 놓거나 해체하기.
enum Order { ROAM, GO, HOLD, ESCORT, USE }

const CoverMap := preload("res://game/bots/cover_map.gd")

## 지난 판단 뒤 흐른 시간(초)과, 그 사이에 손(조준, 방아쇠)만 움직이는 간격(초).
var delta := 1.0 / 60.0
var hand := 1.0 / 60.0
## 이번 판에서 흐른 시간(초).
var now := 0.0
var eye := Vector3(0.0, 1.6, 0.0)
var feet := Vector3.ZERO
var velocity := Vector3.ZERO
## 남은 체력(최대 체력에 대한 비율).
var health := 1.0
var low := false

## 들고 있는 무기의 데이터와 상태. slot 0은 주무기(primary), 1은 권총(sidearm이 있을 때).
var weapon: Resource:
	set(value):
		weapon = value
		if primary == null:
			primary = value
var primary: Resource
var primary_ammo := 30
var slot := 0
var ammo := 30
var ready := true
var reloading := false
## 정조준이 끝난 정도(0~1).
var aimed := 1.0
var sidearm: Resource
var sidearm_ammo := 0
## 탄 규칙(커스텀 게임): 한 발 규칙이면 재장전이 없어 칼로 싸워야 할 때가 있다.
var one_round := false
## 머리만 맞는 규칙이면 머리를 노린다.
var headshots := false
var frags := 0
var flashes := 0
## 고른 장비가 점착 폭탄인지, 연막탄인지(game/match/field_kit.gd).
var sticky := false
var smokes := false
## 눈이 연기 속인지. 그 안에 서 있으면 아무것도 보이지 않는다.
var in_smoke := false
var blind := false

## 볼 수 있는 적: [id, 발 위치, 속도, 겨눌 높이(m), 나를 보고 있는지, 지금 쏘는지, 보호 중인지,
## 칼을 들었는지].
var enemies: Array = []
## 방금 들린 소리: [위치, 크기(m, 들리는 거리)].
var noises: Array = []
## 이번 틱에 나를 맞힌 사람의 위치(없으면 INF)와 id.
var hurt_from := Vector3.INF
var hurt_by := 0
## 가까운 우리 편의 발 위치와, 곧 터질 곳(수류탄, 공습).
var mates: Array = []
var dangers: Array = []

## 할 일: 종류, 자리, 벗어나도 되는 거리(m), 서두를지, 살필 곳들(비었으면 봇이 고른다).
var order := Order.ROAM
var spot := Vector3.ZERO
var leash := 0.0
var urgent := false
## 몸을 사리지 않는다(감염자는 쓰러져도 다시 나오므로 숨어 있을 까닭이 없다).
var fearless := false
## 멀리서 보이지 않는 길로 다닌다(산탄총, 기관단총).
var quiet := false
var watch: Array = []
## 그 자리를 지금 적이 잡고 있는지(들어가기 전에 섬광탄을 던진다).
var hot := false
## 이 자리에 가기 전에 들를 곳(통로를 나눠 쓰게 한다). 없으면 INF.
var via := Vector3.INF

## 길찾기 그래프(NavGraph), 엄폐물 목록, 두 점 사이가 비었는지 보는 함수(없으면 늘 빈 것으로 본다).
var navigator: RefCounted
var cover: CoverMap
var sees: Callable
## 우리 편이 최근에 수류탄을 던졌으면 참는다.
var may_throw := true


## 맡은 자리(spot)를 벗어나면 안 되는지.
func holds() -> bool:
	return order in [Order.HOLD, Order.USE]


## from에서 to까지 벽이 없는지.
func clear(from: Vector3, to: Vector3) -> bool:
	return not sees.is_valid() or bool(sees.call(from, to))
