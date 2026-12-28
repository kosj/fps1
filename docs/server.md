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
- 메뉴에서: ONLINE의 **OTHER SERVER**를 눌러 주소 칸에 `wss://fps1-server-xxxx.onrender.com` 을 넣고 **CONNECT**.

## 설정

Render의 서비스 → **Environment** 에서 바꾼다. 바꾸면 서버가 다시 뜬다.

| 변수 | 기본값 | 뜻 |
|---|---|---|
| `BOTS` | 5 | 봇 수. 첫 사람은 여기 더해지고, 그다음부터는 사람이 들어올 때마다 봇이 하나씩 비켜 준다(나가면 다시 채운다). 0이면 사람만 |
| `GAME_MODE` | rotate | `rotate`(판마다 돌아가며), `tdm`, `dom`, `kc`, `hp`. 예전 이름 `MODE`는 쓰지 않는다 |

판이 끝날 때마다 다음 맵으로 넘어가고, `rotate`면 경기 방식도 바뀐다. 접속한 클라이언트는 서버가 알려 주는
맵으로 자동으로 바뀐다. 커스텀 게임 규칙으로 돌리려면 실행 인자에 `--rules=<공유 코드>`를 더한다
(코드는 게임의 CUSTOM 화면에서 복사한다).

## 서버가 지키는 것

`game/net/server_door.gd`에 모여 있고 `tests/test_server_door.gd`와 `tests/net/run_net_test.sh door`가 확인한다.

- **버전**: 접속하면 클라이언트가 먼저 버전(`net_protocol.gd`의 `VERSION`)을 보낸다. 다르면 새로 고치라고
  알리고 끊는다. 주고받는 형식을 바꾸면 이 번호를 올린다(`tests/test_wire.gd`가 빠뜨린 것을 잡는다).
- **정원**: 사람은 12명까지. 넘으면 자리가 없다고 알린다.
- **속도**: 입력은 서버 시간만큼만 처리한다. 입력을 두 배로 보내도 두 배로 움직이지 못한다.
- **지연 보상**: 되감는 시간은 최대 300ms이고, 그 사람의 평소 지연에서 갑자기 벗어나지 못한다.
- **자리 비움**: 12초 동안 응답이 없거나 2분 동안 아무것도 하지 않으면 내보낸다.

## 무료 요금제에서 알아둘 것

- 15분 동안 접속이 없으면 서버가 내려가고, 다음 접속 때 다시 뜨는 데 1분쯤 걸린다.
  첫 사람은 **JOIN SERVER** 후 잠시 기다리거나 한 번 더 눌러야 할 수 있다.
- Render가 무료 서비스를 언제든 다시 시작할 수 있어 경기가 끊길 수 있다.
- CPU가 약하다. 사람이 많아지거나 봇이 많으면 버벅일 수 있으니 `BOTS`를 줄여 본다.
- `main`에 새 커밋이 올라가고 CI가 통과하면 서버도 자동으로 다시 빌드된다(진행 중인 경기는 끊긴다).

## 내 PC에서 돌려 보기

```
docker build -t fps1-server .
docker run -p 10000:10000 -e BOTS=2 fps1-server
```

같은 PC의 게임에서 주소 `127.0.0.1:10000`으로 접속한다.
