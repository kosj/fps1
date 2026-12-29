extends RefCounted
## 네트워크 공통 상수. 서버와 클라이언트가 같은 값을 써야 한다.

## 남다른 모습: 생존의 중화기병과 저거넛, 감염자. avatar_look.gd가 그린다.
enum Look {PLAIN, HEAVY, BOSS, INFECTED}

## 서버와 클라이언트가 주고받는 형식의 번호. RPC, 스냅샷, 상태 칸, 규칙 코드의 뜻이 바뀌면 올린다.
## 접속할 때 서로 확인해, 다르면 새로 고치라고 알린다(tests/test_wire.gd가 형식이 바뀐 것을 알아챈다).
const VERSION := 10
const DEFAULT_PORT := 7777
## 누구나 들어오는 공용 서버(Render 무료 요금제. 아무도 없으면 잠든다). 이미 나간 링크에도 적혀 있다.
const PUBLIC_SERVER := "wss://fps1-server.onrender.com"
const TICK_RATE := 60
## 서버가 스냅샷을 보내는 간격(틱). 2틱이면 초당 30회.
const SNAPSHOT_INTERVAL := 2
## 점수판을 보내는 간격(틱). 킬 때도 보내지만 점령·하드포인트 점수는 킬 없이 오르므로 1초마다 맞춘다.
## SNAPSHOT_INTERVAL의 배수여야 한다(스냅샷을 보낼 때 함께 확인한다).
const SCORE_INTERVAL := 60
## 경기 상태를 달라진 칸만이 아니라 통째로 보내는 간격(틱). 받는 쪽 버퍼가 넘쳐 패킷이 버려져도 곧 맞는다.
const FULL_STATUS_INTERVAL := 120
## 접속의 첫 인사(WebSocket의 HTTP 왕복)를 기다리는 시간(초). 엔진의 기본(3초)은 방금 깨어난 무료 서버나
## 느린 휴대폰에는 짧아, 되었을 접속이 끊기고 처음부터 다시 하게 된다.
const HANDSHAKE_TIME := 10.0
## 다른 플레이어를 이만큼 과거 시점으로 보간해 그린다(틱). 6틱은 100ms.
const INTERP_TICKS := 6
## 지연 보상으로 되감을 수 있는 최대 틱. 18틱은 300ms.
const MAX_REWIND_TICKS := 18
## 서버가 플레이어별로 쌓아 두는 입력의 최대 개수.
const MAX_QUEUE := 24
## 예측 위치와 서버 위치가 이보다 더 벌어지면 보정한다(m).
const RECONCILE_TOLERANCE := 0.02
const RESPAWN_TIME := 3.0
const MAX_HEALTH := 100.0
const FLAG_LOW := 1
const FLAG_ALIVE := 2
## 지난 스냅샷 이후 발사했음. 다른 플레이어의 총소리를 내는 데 쓴다.
const FLAG_FIRED := 4
## 들고 있는 총에 소음기가 있다(game/weapons/attachments.gd). 총소리가 작고 미니맵에 뜨지 않는다.
const FLAG_SUPPRESSED := 8
## 정조준 중. 다른 플레이어가 총을 어깨에 붙인 모습을 그린다.
const FLAG_AIMING := 16
## 방금(FLINCH_WINDOW초 안) 맞았다. 상대가 움찔하는 모습을 그린다.
const FLAG_HURT := 32
const FLINCH_WINDOW := 0.05
## 들고 있는 무기 번호(game/weapons/armory.gd, 0~15)는 플래그의 6~9번 비트에,
## 부착물 빌드 코드(0~17)는 10~14번 비트에 싣는다. 다른 플레이어의 총에도 부착물이 보인다.
const SLOT_SHIFT := 6
const SLOT_MASK := 15
const BUILD_SHIFT := 10
const BUILD_MASK := 31
## 장전하고 있다. 가까이 있는 사람에게 장전 소리를 들려준다.
const FLAG_RELOADING := 32768
## 남다른 모습(Look)은 스냅샷에서 팀 칸(1바이트)의 6~7번째 비트에 함께 싣는다. 팀은 많아야 사람 수(개인전)라
## 아래 5비트면 넉넉하다.
const TEAM_MASK := 31
const LOOK_SHIFT := 5
const LOOK_MASK := 3
## 방금 태어나 아직 맞지 않는다(vitals.gd의 SPAWN_PROTECTION). 쏜 사람에게 피 대신 "막혔다"를 보인다.
## 플래그의 16비트가 다 차서, 바이트로는 팀 칸의 맨 윗비트로 간다(snapshot_codec.gd).
const FLAG_PROTECTED := 65536
