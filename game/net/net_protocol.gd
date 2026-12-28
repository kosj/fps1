extends RefCounted
## 네트워크 공통 상수. 서버와 클라이언트가 같은 값을 써야 한다.

const DEFAULT_PORT := 7777
const TICK_RATE := 60
## 서버가 스냅샷을 보내는 간격(틱). 2틱이면 초당 30회.
const SNAPSHOT_INTERVAL := 2
## 점수판을 보내는 간격(틱). 킬 때도 보내지만 점령·하드포인트 점수는 킬 없이 오르므로 1초마다 맞춘다.
## SNAPSHOT_INTERVAL의 배수여야 한다(스냅샷을 보낼 때 함께 확인한다).
const SCORE_INTERVAL := 60
## 다른 플레이어를 이만큼 과거 시점으로 보간해 그린다(틱). 6틱은 100ms.
const INTERP_TICKS := 6
## 지연 보상으로 되감을 수 있는 최대 틱. 18틱은 300ms.
const MAX_REWIND_TICKS := 18
## 서버가 플레이어별로 쌓아 두는 입력의 최대 개수.
const MAX_QUEUE := 12
## 예측 위치와 서버 위치가 이보다 더 벌어지면 보정한다(m).
const RECONCILE_TOLERANCE := 0.02
const RESPAWN_TIME := 3.0
const MAX_HEALTH := 100.0
const FLAG_LOW := 1
const FLAG_ALIVE := 2
## 지난 스냅샷 이후 발사했음. 다른 플레이어의 총소리를 내는 데 쓴다.
const FLAG_FIRED := 4
## 들고 있는 무기 번호(game/weapons/armory.gd, 0~7)는 플래그의 4~6번 비트에 싣는다.
const SLOT_SHIFT := 4
const SLOT_MASK := 7
## 들고 있는 총에 소음기가 있다(game/weapons/attachments.gd). 총소리가 작고 미니맵에 뜨지 않는다.
## 예전 클라이언트는 무기 번호를 SLOT_MASK로 잘라 읽으므로 이 비트를 모르고 지나간다.
const FLAG_SUPPRESSED := 128
## 정조준 중. 다른 플레이어가 총을 어깨에 붙인 모습을 그린다.
const FLAG_AIMING := 256
## 방금(FLINCH_WINDOW초 안) 맞았다. 상대가 움찔하는 모습을 그린다.
const FLAG_HURT := 512
const FLINCH_WINDOW := 0.05
## 부착물 빌드 코드(0~17)는 10~14번 비트에 싣는다. 다른 플레이어의 총에도 부착물이 보인다.
const BUILD_SHIFT := 10
const BUILD_MASK := 31
