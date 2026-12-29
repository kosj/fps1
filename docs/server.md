# 멀티플레이 서버 올리기 (Render 무료 요금제)

서버는 `Dockerfile` 하나로 만들어진다. Godot 실행 파일로 프로젝트를 화면 없이 돌리며,
호스팅 서비스가 정해 주는 포트(`PORT`)에서 WebSocket 접속을 받는다.

## 처음 한 번

1. https://render.com 에서 계정을 만든다(GitHub 계정으로 로그인하면 저장소 연결이 쉽다).
2. 대시보드에서 **New → Blueprint** 를 고르고 `kosj/fps1` 저장소를 연결한다.
3. Render가 저장소의 `render.yaml`을 읽어 `fps1-server` 서비스를 보여 준다. **Apply** 를 누른다.
4. 빌드가 끝나면 서비스 화면 위쪽에 `https://fps1-server-xxxx.onrender.com` 형태의 주소가 나온다.
5. 로그에 `server listening on port 10000`이 보이면 준비된 것이다.

Blueprint 대신 **New → Web Service** 로 직접 만들 때는 Runtime을 **Docker**, Instance Type을 **Free**,
Region을 **Singapore** 로 고른다.

## 접속하기

주소의 `https://`를 `wss://`로 바꿔서 쓴다.

- 링크로: `https://kosj.github.io/fps1/?connect=wss://fps1-server-xxxx.onrender.com`
  이 링크를 친구에게 보내면 메뉴 없이 바로 서버에 들어온다.
- 공용 서버로는 `https://kosj.github.io/fps1/?join` 이면 된다(게임의 INVITE FRIENDS가 보내는 링크).
- 메뉴에서: ONLINE의 **OTHER SERVER**를 눌러 주소 칸에 `wss://fps1-server-xxxx.onrender.com` 을 넣고 **CONNECT**.

## 설정

Render의 서비스 → **Environment** 에서 바꾼다. 바꾸면 서버가 다시 뜬다.

| 변수 | 기본값 | 뜻 |
|---|---|---|
| `BOTS` | 5 | 봇 수. 첫 사람은 여기 더해지고, 그다음부터는 사람이 들어올 때마다 봇이 하나씩 비켜 준다(나가면 다시 채운다). 0이면 사람만 |
| `GAME_MODE` | rotate | `rotate`(판마다 돌아가며), `tdm`, `dom`, `kc`, `hp`, `ffa`, `gun`, `bomb`. 예전 이름 `MODE`는 쓰지 않는다 |
| `MAX_PEOPLE` | 12 (`render.yaml`은 6) | 받을 사람 수(1~12). 넘으면 자리가 없다고 알린다. 알맞은 수는 아래의 표. 요금제를 올리면 함께 올린다 |
| `ROOM` | (비움) | `1`이면 친구끼리 쓰는 방. 아래 참고 |

판이 끝날 때마다 다음 맵으로 넘어가고, `rotate`면 경기 방식도 바뀐다. 접속한 클라이언트는 서버가 알려 주는
맵으로 자동으로 바뀐다. 커스텀 게임 규칙으로 돌리려면 실행 인자에 `--rules=<공유 코드>`를 더한다
(코드는 게임의 CUSTOM 화면에서 복사한다).

결과 화면에서는 다음 판의 후보 셋(맵과 방식) 가운데 하나를 투표로 고른다. 아무도 고르지 않으면 원래 차례대로
간다. 사람은 커스텀 규칙 코드도 제안할 수 있다. 절반이 넘게 READY를 누르면 다음 한 판만 그 규칙으로 하고,
그다음은 원래 목록으로 돌아온다. `--rules`로 띄운 서버에서는
맵만 고르고(맵을 돌리는 규칙일 때) 제안은 받지 않는다.

## 친구끼리 쓰는 방

공개 서버와 따로 **New → Web Service** 로 하나 더 만들고 `ROOM=1`을 넣는다. 그 주소의 링크
(`?connect=wss://...`)를 아는 사람만 들어온다. 먼저 들어온 사람이 주인이다. 주인이 일시 정지 화면의
PROPOSE에서 규칙을 고르거나 코드를 붙여 넣고 START를 누르면 지금 판이 끝나고 바로 그 규칙으로 새 판이 된다.
투표도 기다림도 없고, 다른 규칙을 고를 때까지 이어진다. 주인이 나가면 그다음에 들어온 사람이 주인이 된다.
주소를 아는지 말고는 막는 것이 없다: 비밀번호는 없고, 서버 하나가 방 하나다.

### A private room for friends

(게임의 WITH FRIENDS? 단추가 여는 영어 안내. 위의 내용과 같게 둔다.)

The menu cannot open a private room, because one free server runs one match for everybody. Run a second
server for your group instead. It is free and takes about ten minutes.

1. Fork `kosj/fps1` on GitHub.
2. Make a free account at https://render.com and sign in with GitHub.
3. Press **New → Web Service** and pick the repository. Set Runtime to **Docker** and Instance Type to **Free**.
4. Under **Environment**, add `ROOM` = `1`. Add `BOTS` = `0` if you want people only.
5. When the log says `server listening on port 10000`, copy the address at the top of the page, for example
   `https://my-room.onrender.com`.
6. Send your friends this link, with your own address in it:
   `https://kosj.github.io/fps1/?connect=wss://my-room.onrender.com`

Whoever comes in first is the host. The host pauses, opens **PROPOSE**, picks the rules and presses START, and the
new match begins at once. There is no password: anyone with the link can join. The server sleeps after 15 minutes
without players and takes up to a minute to wake up. When the public game is updated, press **Manual Deploy** on
Render, or the room turns people away as out of date.

## 서버가 지키는 것

`game/net/server_door.gd`에 모여 있고 `tests/test_server_door.gd`와 `tests/net/run_net_test.sh door`가 확인한다.

- **버전**: 접속하면 클라이언트가 먼저 버전(`net_protocol.gd`의 `VERSION`)을 보낸다. 다르면 새로 고치라고
  알리고 끊는다. 주고받는 형식을 바꾸면 이 번호를 올린다(`tests/test_wire.gd`가 빠뜨린 것을 잡는다).
- **내용**: 형식이 같아도 맵의 상자, 무기의 값, 움직임과 규칙의 상수가 다르면 총이 벽에 막히고 몸이 튄다. 그래서
  그것들의 지문(`game/net/content_print.gd`)도 함께 보내 견준다. 웹은 만들 때 셈해 페이지에 적고(`window.fps1.print`),
  서버 이미지는 만들 때 `tools/bake_print.gd`가 셈해 둔다. 이동과 피해를 셈하는 **방법**이 바뀐 것은
  `tests/test_content_print.gd`가 잡아 `VERSION`을 올리라고 한다. 서버는 뜰 때 자기 지문을 기록에 적는다.
- **정원**: 사람은 `MAX_PEOPLE`명까지. 넘으면 자리가 없다고 알린다. 접속만 하고 인사하지 않는 소켓은 20초 뒤에 끊고,
  판에 들지 않은 소켓이 24개면 더 받지 않는다.
- **속도**: 입력은 서버 시간만큼만 처리하고(`game/net/peer_link.gd`), 번호를 건너뛰거나 되돌리지 못한다.
  넘친 입력은 버리고, 계속 넘치게 보내면 내보낸다. 회선이 잠깐 막혔다 한꺼번에 온 것은 받아 준다.
- **지연 보상**: 쏜 사람이 본 화면의 시각으로 최대 300ms 되감는다. 그 시각은 서버가 잰 왕복 시간과 어긋나지
  못하므로, 지연을 지어내어 먼 과거를 쏠 수 없다.
- **규칙 제안**(`game/match/rules_proposal.gd`): 코드는 서버가 풀어 보고 틀리면 버린다. 아군 사격은 끄고 판 길이(10분),
  수류탄(4), 섬광탄(2)에 끝을 둔다. 한 번에 하나만, 들어온 지 30초 뒤부터, 서버에서 1분에 하나, 같은 사람은 세 판에
  한 번 받는다. 글은 실을 수 없다.
- **자리 비움**: 12초 동안 응답이 없거나 2분 동안 아무것도 하지 않으면 내보낸다.
- **벽 뒤의 적**(`game/net/sight.gd`): 곧 볼 수 있거나, 소리가 들리거나, 미니맵에 뜨는 적만 보낸다. 조용히 숨은 적의
  자리는 고친 클라이언트도 모른다. 얼마나 가리고 늦는지는 `tests/telemetry/sight_check.tscn`이 잰다.
  열둘이 겨룰 때 맵마다 적의 줄 21~30 %를 빼고, 왕복 200ms인 사람에게는 나타나는 적의 3~6 %가 늦게(대개 0.1초,
  길면 0.5초) 보인다. 늦은 것은 거의 10 m보다 멀었고, 가장 가까운 것이 7 m였다.

막지 못하는 것:

- 뛰거나 쏘는 적은 소리의 자리가 필요하므로 벽 뒤에 있어도 보낸다. 곧 보일 적도 조금 앞질러 보낸다. 고친 클라이언트는
  그것을 벽 너머로 그릴 수 있다.
- 탄 퍼짐의 난수 씨앗은 예측에 쓰므로 클라이언트가 안다. 고친 클라이언트는 퍼짐을 미리 셈해 맞춰 조준할 수 있다.
- 무기와 부착물의 레벨 잠금은 클라이언트만 지킨다. 계정이 없어 서버는 누가 몇 레벨인지 모르고, 있는 조합이면 받는다.
- 처음부터 끝까지 일부러 늦춘 회선은 정말 느린 회선과 구별되지 않는다(되감기는 300ms까지).
- 사람 대신 조준해 주는 프로그램은 찾아내지 않는다.

## 끊겼을 때

- **회선이 잠깐 끊기면** 클라이언트가 스스로 다시 붙는다(150초까지, 화면에 남은 시간을 보여 준다). 서버는 60초 동안 자리를
  맡아 두었다가(`game/net/seats.gd`) 같은 판이면 팀, 점수, 킬, 데스, 킬스트릭을 돌려준다. 접속할 때 준 표(난수)로
  알아본다. 스스로 나간 사람과 쫓겨난 사람의 자리는 맡지 않는다.
- **서버가 새로 뜨면**(새 버전 배포) `tools/serve.sh`가 SIGTERM을 받아 서버에 알리고, 서버는 사람들에게 곧 돌아온다고
  말한 뒤 끝난다. 클라이언트는 새 서버를 기다렸다가 새 판으로 들어간다. 받은 XP는 그 자리에서 저장된다.
  새 버전의 내용이 다르면 들어가지 못하고 새로 고치라는 말을 듣는다(아래의 "새 버전을 올릴 때").
- `tests/net/run_net_test.sh`의 `reconnect`와 `restart`가 실제 프로세스로 확인한다.

## 몇 명까지 되는가

한 틱(60분의 1초)에 드는 CPU를 잰 값이다(Depot, 점령전, `BOTS=5`. 봇은 사람이 들어오면 비켜 준다). 늦은 틱은
코어의 그만큼만 받는 서버에서 제때 시작하지 못할 틱의 비율이고, 5 %를 넘으면 서버가 봇을 줄인다.

| 사람 + 봇 | 한 틱 | 코어의 몫 | 늦은 틱: 코어 0.1 | 0.15 | 0.25 |
|---|---|---|---|---|---|
| 1 + 3 | 1.1 ms | 7 % | 1 % | 0 % | 0 % |
| 1 + 5 | 1.4 ms | 8 % | 10 % | 0 % | 0 % |
| 4 + 2 | 1.7 ms | 10 % | 20 % | 6 % | 0 % |
| 6 + 0 | 1.3~1.5 ms | 8~9 % | 1~15 % | 0 % | 0 % |
| 8 + 0 | 1.7 ms | 10 % | 16 % | 0 % | 0 % |
| 12 + 0 | 2.1 ms | 13 % | 22 % | 4 % | 0 % |

- **Render 무료 요금제(코어의 약 0.1): 사람과 봇을 더해 여섯까지**(`render.yaml`의 `MAX_PEOPLE`). 그보다 많으면 모두에게
  뚝뚝 끊긴다. 서버가 스스로 재어, 늦은 틱이 5 %를 넘으면 봇부터 하나씩 줄이고 3분 동안 넉넉하면 되돌린다.
- **열두 명**이 겨루려면 코어의 0.25는 받는 서버가 필요하다.
- 아무도 없으면 경기를 멈춘다(CPU 1 % 아래).
- 통신량은 한 사람에 초당 6~10 kB(열두 명이면 모두 120 kB 안팎).
- 벽 뒤의 적을 가리는 일(`game/net/sight.gd`)은 표를 잰 뒤에 들어갔다. 바쁜 컴퓨터에서 있을 때와 없을 때를 번갈아
  재니 틱의 차이는 재는 흔들림(±15 %) 안이고, 통신량은 열두 명에서 19 %, 여섯 명에서 14 % 줄었다.

위의 값은 개발 컴퓨터에서 재어 셈한 것이고(실제 Render에서 재지 않았다) Render의 CPU는 더 느릴 수 있다. 실제 서버에서는 기록(Render의 **Logs**)에 1분마다
나오는 줄을 본다. `late`가 5 %를 넘으면 벅찬 것이다.

```
LOAD 4 people 2 bots | tick mean 1.70 p95 2.90 max 8.1 ms | late 0.2 % | cpu 11 % | out 38 kB/s
LOAD the server is busy: 1 bots fewer than asked for
```

다시 재려면(바쁜 컴퓨터에서도 된다. 벽시계가 아니라 쓴 CPU 시간을 잰다):

```
godot --headless --fixed-fps 60 res://tests/telemetry/server_cost.tscn -- --server --port=7990 \
  --map=depot --mode=dom --seed=1 --no-countdown --people=6 --bots=5 --time=60
```

## 무료 요금제에서 알아둘 것

- 15분 동안 접속이 없으면 서버가 내려가고, 다음 접속 때 다시 뜨는 데 1분쯤 걸린다.
  첫 사람은 **JOIN SERVER** 후 잠시 기다리거나 한 번 더 눌러야 할 수 있다.
- Render가 무료 서비스를 언제든 다시 시작할 수 있어 경기가 끊길 수 있다.
- CPU가 약하다. 몇 명까지 되는지는 위의 표에 있다.
- `main`에 새 커밋이 올라가면 서버도 자동으로 다시 빌드된다(아래).

## 새 버전을 올릴 때

`main`에 커밋이 올라가면 서버(Render)와 웹 페이지(GitHub Pages)가 따로 바뀐다.

- **서버가 먼저다.** `render.yaml`에는 CI가 통과한 커밋만 배포하라고(`autoDeployTrigger: checksPass`) 적혀 있지만 그렇게
  된다고 믿지 않는다. 2026-12-28에는 main이 바뀐 지 3분 만에, GitHub의 검사가 아직 도는 동안 새 서버가 떴다. 까닭은
  확인하지 못했다(서비스가 이 파일과 이어져 있지 않으면 Render 대시보드의 설정을 따른다. 서비스의 **Settings →
  Auto-Deploy**를 본다). 그러니 검사가 실패한 커밋도 서버에 올라갈 수 있다: main에 올리기 전에 검사를 마친다.
- **웹 페이지는 15~20분 뒤에** 모든 검사를 지나야 바뀐다.
- 그사이 옛 페이지로 온 사람은 버전이나 내용의 지문이 달라 들어가지 못하고, 새로 고치라는 말과 그래도 같으면 20분 뒤에
  다시 오라는 말을 듣는다. 글은 서버가 보내므로 옛 페이지에도 나온다. 혼자 하는 경기는 그대로 된다.
- 맵과 총, 규칙의 숫자와 `VERSION`이 그대로인 배포에서는 하던 사람이 새 서버로 옮겨 가고(위의 "끊겼을 때") 판만 처음부터
  시작한다.

## 내 PC에서 돌려 보기

```
docker build -t fps1-server .
docker run -p 10000:10000 -e BOTS=2 fps1-server
```

같은 PC의 게임에서 주소 `127.0.0.1:10000`으로 접속한다.
