# IRONYARD

Windows와 웹에서 서비스하는 6v6 멀티플레이 1인칭 슈터입니다. Godot 4.7로 개발합니다.

시작 화면에서 **봇 대전**(팀 데스매치, 점령전, 킬 컨펌드, 하드포인트, 개인전, 건 게임, 폭탄전, 생존, 감염, 섬멸전), 사격 연습장(PLAY의 PRACTICE. 걷기부터 수류탄까지 일곱 단계를 해 보고 START MATCH로 바로 경기를 시작한다), 서버 접속 중 하나를 고릅니다.
한 판은 4~6분입니다. 팀 데스매치는 6명이면 45킬, 10명부터 75킬, 점령전은 거점 A·B·C를 차지해 200점, 킬 컨펌드는 쓰러진
적의 군번줄을 6명이면 25개, 10명이면 40개 먼저 모으는 쪽이 이기고, 10분(킬 컨펌드는 5분)이 지나면 앞선 쪽이 이깁니다(비겼으면 1분 연장). 킬 컨펌드에서 아군의 군번줄을 주우면 상대 점수를 막고, 줍지 않은 군번줄은 30초 뒤 사라집니다
(적 군번줄 +75, 아군 군번줄 +50 경험치). 하드포인트는 맵마다 다섯 자리 가운데 한 곳만 열려(시작 5초 뒤, 처음 가는 쪽은 판마다 다르다)
45초마다 옮기고, 옮기기 10초 전에 다음 자리를 알립니다. 한 팀만 안에 있으면 초당 1점, 두 팀이 함께 있으면 경합이라
아무도 점수를 얻지 못하며 100점을 먼저 얻는 쪽이 이깁니다(하드포인트 위 5초마다 +25 경험치). Esc를 누르면 일시 정지 화면에서 감도를 바꾸거나 시작 화면으로 돌아갈 수 있습니다. 서버를 띄우면 여러 명이 접속해 대전할 수 있습니다. 캐릭터는 Varco 3D, 총기·엄폐물은 Blender 스크립트, 맵 재질은 Poly Haven CC0, 총소리는 실제 녹음(CC0), 나머지 효과음·음악은 VARCO Sound로 만들었습니다(아래 "에셋" 참고).

웹에서 바로 해 보기: https://kosj.github.io/fps1/ (START MATCH를 누르면 바로 시작합니다)

## 실행

1. [Godot 4.7](https://godotengine.org/download)을 설치합니다.
2. 에디터에서 `project.godot`을 열고 F5를 누릅니다.

| 조작 | 키 |
| --- | --- |
| 이동 | W A S D |
| 달리기 | Shift (전진 중). 저격총으로 겨누고 있을 때는 숨 참기: 3.5초 동안 흔들림이 거의 멈추고, 다 쓰면 숨이 찬다 |
| 점프 / 난간 넘기 | Space (난간 앞에서 누르면 넘기) |
| 앉기 / 슬라이딩 | Ctrl, 웹에서는 C (달리는 중 누르면 슬라이딩). Ctrl+W는 브라우저 탭을 닫는다 |
| 발사 / 정조준 | 마우스 왼쪽 / 오른쪽 |
| 재장전 | R. 폭탄전에서는 자리에 서서 누르고 있으면 폭탄을 놓거나 해체한다. 탄창이 비어 있으면 20 % 더 걸린다. 산탄총은 한 발씩 넣고, 넣는 중에 쏘면 멈춘다. 새 탄창이 꽂히는 순간(끝나기 3분의 1쯤 전)부터 탄이 차므로, 그 뒤에는 무기를 바꿔도 헛일이 되지 않는다 |
| 한 발씩 쏘는 총 | 다음 발이 준비되기 0.12초(산탄총과 저격총은 0.2초) 전에 누른 것도 기억했다가 준비되는 순간 나간다. 한 번 누르면 한 발이고, 무기를 바꾸거나 달리면 잊는다 |
| 반동 | 쏘는 동안 총구가 계속 올라가므로 아래로 눌러 잡는다. 쏘기를 멈추면 눌러 잡지 않은 만큼만 돌아온다. 달리다가, 무기를 꺼내다가는 바로 쏘지 못한다(가벼운 총일수록 빠르다). 잠깐 쉬었다 쏘면 쉰 만큼 약한 반동부터 다시 시작한다. 쏠 때마다 화면이 총에 맞는 만큼 살짝 기울고 넓어졌다가 0.1초 안에 돌아온다(조준점은 그대로이고, 설정의 Camera shake로 끈다) |
| 맞힘 표시 | 흰 빗금 넷은 준 피해만큼 크고, 소리도 그만큼 크다. 헤드샷은 호박색, 방탄복(보급, 저거넛)은 빗금 끝에 파란 가로대, 킬은 적 색 테두리와 고리. 회색 마름모와 둔한 소리는 막혔다는 뜻이다: 방금 리스폰한 적은 잠깐 맞지 않는다. 설정의 HUD에서 피해 숫자를 켤 수 있다 |
| 살상 장비 (목숨당 2개) | G. 로드아웃의 EQUIPMENT에서 세열 수류탄과 점착 폭탄 가운데 하나를 고른다. 수류탄: 팔을 뒤로 젖혔다가 0.3초 뒤 그때 보는 방향으로 던진다(그동안 총은 내린다). 누르고 있으면 쥔 채로 신관이 타고(조준점 둘레의 고리), 놓으면 그만큼 빨리 터진다. 끝까지 쥐고 있으면 손에서 터진다. 정면으로 약 17 m, 20도 위로 약 32 m, 가장 멀리 약 39 m 날아가 튀고 구른 뒤 손을 놓은 지 3.2초에 터진다. 터진 자리에서 3.3 m 안이면 한 번에 쓰러진다. 맞을 수 있는 수류탄이 가까이 떨어지면 그쪽을 가리키는 주황 표시가 뜬다. 점착 폭탄: 벽이나 적에게 닿으면 붙고 2초 뒤에 터진다. 폭발이 좁고(반지름 5 m) 손에서 태울 수 없다 |
| 전술 장비 (목숨당 1개) | F. 섬광탄과 연막탄 가운데 하나를 고른다. 섬광탄: 수류탄과 같은 동작으로 던지고 1.8초에 터진다. 22m 안에서 터지면 화면이 하얘지고 소리가 먹먹해진다. 바라보고 있을수록, 가까울수록 오래. 벽 뒤와 아군은 안전. 연막탄: 1.3초에 터져 9초 동안 반지름 4.6 m의 연기가 남는다. 아무도(봇도, 조준 보정도) 그 너머를 보지 못하고, 봇은 그 안에 서 있지 않는다 |
| 근접 공격 | V. 2.3m 안, 조준점에서 27.5도 안의 적을 개머리판으로 쳐서 한 번에 쓰러뜨린다(0.9초 간격). 맞히면 0.45초, 빗나가면 0.8초 동안 총을 못 쏜다 |
| 무기 교체 | 1 주무기, 2 보조 무기 (마우스 휠로도 가능) |
| 로드아웃 | 시작 화면이나 일시 정지 화면의 LOADOUT에서 주무기(돌격소총 VK-7, 기관단총 Kestrel-9, 산탄총 M90, 경기관총 L75, 지정사수 소총 DR-8, 저격총 LR-12)를 고른다. 거리마다 유리한 총이 다르다(산탄총 5 m, 기관단총 15 m, 돌격소총 25 m, 지정사수 45 m, 저격총 60 m 안팎. 경기관총은 탄 75발로 자리를 지킨다). 보조 무기는 권총 P-9(12발, 빨리 꺼낸다)와 리볼버 RV-6(6발, 가까이서 두 발이나 머리 한 발, 느리게 꺼내고 크게 튄다. 레벨 13) 가운데 하나다. 리스폰 직후 6초 안에 쏘기 전이면 바로, 아니면 다음 리스폰 때 바뀐다 |
| 부착물 | 로드아웃에서 주무기를 고르면 바로 옆에 부착물 네 칸과 보조 무기 칸이 나온다(주무기마다 저장, 레벨이 오르면 풀린다). 조준경: 가늠자 / 레드 닷 / 홀로그래픽(조준점이 깔끔하고 살짝 더 당겨 보인다, 저격총은 붙박이). 총구: 소음기(쏴도 적 미니맵에 안 뜨고 소리가 작다, 사거리 25 % 감소) / 보정기(반동 상승 25 % 감소, 좌우 반동 40 % 증가, 겨눈 채 12 % 느리게 걷기). 탄창: 확장(탄 1/3 더, 재장전 15 % 느림). 개머리판: 무거운 것(반동 감소, 달리다 쏘기와 겨눈 채 걷기가 느림) / 가벼운 것(달리다 빨리 쏘고 겨눈 채 빨리 걷기, 반동과 지향 사격이 나빠짐). 조준경, 총구, 탄창은 정조준을 12~22 % 늦춘다(조준경 16~22, 소음기 18, 확장 탄창 12, 보정기 12). 조준경을 달면 기계식 조준기는 눕는다. 서버가 능력치를 정하고, 봇도 저마다 다른 부착물을 단다 |
| 성장 | 킬 100, 헤드샷 +50, 판 승리 500(무승부 300, 패배 200, 3분 30초보다 짧은 판은 그만큼 적게) 경험치. 도움 25~75(12초 안에 준 피해의 몫만큼), 그리고 방식의 목표(점령, 군번줄, 거점 지키기, 폭탄 놓기와 해체, 생존의 물결, 섬멸전의 라운드, 건 게임의 단계, 감염에서 버틴 시간). 레벨 2부터 30까지 레벨마다 하나나 둘씩 총, 부착물, 장식, 칭호가 풀리고, 그 뒤로는 99까지 칭호와 장식이 띄엄띄엄 풀린다(`game/core/progression.gd`의 REWARDS). 장식은 장비 화면에서 고르면 내 총에 매달린다. 무기마다 레벨이 따로 있고 위장 11가지가 풀린다(장비 화면에서 고르면 총에 입혀지고 남에게도 보인다). 날마다 셋, 주마다 셋의 도전 과제와 평생 과제, 전적과 기록. 쉬운 커스텀 규칙은 경험치를 적게 준다. 판이 끝날 때 기기에 저장된다 |
| 메달 | 킬에 붙는 보너스 경험치(알림 줄에 메달 표시): 연속 킬 DOUBLE·TRIPLE·FURY·FRENZY·SUPER KILL(4초 안), 죽지 않고 3·5·10·15·20·25킬 BERSERKER·BLOODTHIRSTY·MERCILESS·RUTHLESS·RELENTLESS·BRUTAL, FIRST BLOOD, REVENGE, AVENGER, COMEBACK(3번 연속 죽은 뒤), KINGSLAYER(상대 팀 점수 1등), LONGSHOT(총으로 30 m 넘게). 점령전에서 거점을 점령할 때 그 안에 있으면 +200 |
| 이름 | 시작 화면 오른쪽 위 레벨 카드의 이름 칸. 영문, 숫자, 공백, `_-.`만 16자까지. 온라인에서는 서버가 겹치지 않게 뒤에 숫자를 붙인다. 아군 머리 위에 이름이 보인다 |
| 점수판 | Tab을 누르는 동안(터치는 오른쪽 위 표 아이콘), 죽었을 때, 판이 끝났을 때. 점수 순: 킬 100, 점령 200, 군번줄 확인 75·거부 50, 하드포인트 1초 5. 팀 머리글의 수는 승패를 정하는 경기 점수다. A는 도움. 방식별 목표 칸(점령전 CAPS, 킬 컨펌드 TAGS, 하드포인트 TIME, 폭탄전 BOMBS). 이름 옆에 레벨과 칭호. 온라인에서는 사람마다 서버가 잰 왕복 지연(PING, 밀리초)이 붙고, 연결이 늦으면 미니맵 아래에 경고가 뜬다. 판이 끝나면 상위 3명과 MVP. 봇은 이름 옆에 BOT |
| 킬스트릭 | 로드아웃의 EQUIPMENT에서 다섯 가운데 셋을 고른다: 3킬 UAV, 4킬 카운터 UAV, 5킬 보급, 6킬 정밀 공습, 8킬 융단 폭격(기본은 UAV, 카운터 UAV, 정밀 공습). 죽지 않고 그만큼 잡으면 얻고, 싼 것부터 3, 4, 5로 쓴다(터치는 오른쪽 위 세 칸). UAV는 30초 동안 우리 팀 미니맵에 3초마다 적 전원을, 카운터 UAV는 30초 동안 상대 미니맵을 막는다. 공습은 버튼을 누르고 있으면 떨어질 자리가 바닥에 보이고, 놓으면 부른다. 조준한 곳을 가운데로 바라보는 방향을 따라 2.3초 뒤 폭탄 다섯 발(제트기 두 대가 지나간다, 부른 사람과 아군은 무사, 미니맵에 폭격 줄). 융단 폭격은 같은 식으로 여섯 발씩 두 줄. 보급은 나와 12 m 안의 아군의 체력, 탄창, 장비를 채우고 방탄복(체력 +50)을 입힌다. 얻은 것은 죽어도 남고 판이 끝나면 사라진다. 봇은 쓸모 있을 때까지 아낀다(UAV는 우리 것이 없을 때, 카운터 UAV는 상대 UAV가 떴을 때, 보급은 다친 사람이 곁에 있을 때, 공습은 방금 본 적이 지붕 없는 곳에 있을 때) |
| 미니맵 | 왼쪽 위. 내가 가운데에서 위를 보도록 지도가 돈다. 아군은 파란 화살표(죽은 자리엔 잠깐 X), 적은 총을 쏠 때만 그 자리에 빨간 점이 잠깐 뜬다. 점령전 거점은 팀 색 원으로, 범위 밖이면 가장자리에 붙는다 |
| 소리 | 시작 화면 음악(SETTINGS의 AUDIO에서 크기를 바꾼다), 아나운서(시작, 남은 시간, 결과, 거점 글자, 역전, 킬스트릭의 아군·적군, 물결과 라운드, 메달), 마지막 1분의 긴장 음악, 판 결과 음악. 발소리와 탄착은 재질마다 다르고, 벽 뒤와 등 뒤의 소리는 먹먹하다. 지붕 아래에서는 총소리가 다르게 울린다. 장전 소리는 총마다 다르고 손이 움직이는 순간에 난다. 마지막 다섯 발은 쇳소리가 겹치고, 발밑의 수류탄은 아나운서가 알린다. 총알이 귀 옆을 스치면 들린다. 적이 핀을 뽑고, 던지고, 턱을 넘고, 무기를 바꾸는 소리도 가까이서 들린다 |
| 마우스 감도 | - 낮추기, = 높이기 (자동 저장) |
| 설정 | 시작 화면과 일시 정지 화면의 SETTINGS. CONTROLS(감도(숫자로 적기), 정조준과 저격 조준경의 감도, 상하 반전, 정조준·앉기·달리기를 누르는 동안 또는 누를 때마다, 게임패드), KEYS(모든 키와 게임패드 단추 바꾸기), TOUCH(시선 속도, 조준 보조(끔·약하게·보통), 정조준과 앉기를 누를 때마다 또는 누르는 동안, 자동 발사(처음에는 꺼짐), 단추 크기·투명도·자리(세로와 가로를 따로), 왼손잡이), VIDEO(시야각, 저사양, 3D 해상도, UI 크기 80~200 %, 전체 화면, 프레임 상한, 수직 동기화(앱에서만), FPS 표시), AUDIO(전체·효과음·아나운서·음악, 발소리를 키우고 총과 폭발을 줄이는 작은 스피커·밤 모드. 휴대폰에서는 처음부터 켜져 있다), HUD(조준선 모양·색·크기, 색 구분을 돕는 적 색, 번쩍임과 화면 흔들림 줄이기, 처음 하는 사람을 위한 안내), CREDITS(에셋 출처와 라이선스). 탭마다 맨 아래 RESET TAB이 그 탭만, HUD 탭의 RESET ALL이 모두 처음 값으로 되돌린다. 바로 적용되고 기기에 저장된다 |
| 게임패드 | 왼쪽 스틱 이동(누르면 달리기), 오른쪽 스틱 시선, RT 발사, LT 정조준, A 점프, B 앉기, X 재장전, Y 무기 교체, RB 수류탄, LB 섬광탄, 오른쪽 스틱을 누르면 근접 공격, 십자 단추 킬스트릭. 메뉴도 게임패드나 방향키로 고를 수 있다 |
| 마우스 잠금 | START를 누르면 바로 잠기고 시작한다. 브라우저가 막으면 CLICK TO PLAY가 뜬다 |
| 마우스 해제 | Esc |

| 맵 | 분위기 | 특징 |
| --- | --- | --- |
| Depot | 맑은 낮의 화물 철도역 (60 x 80 m) | 노란 갠트리 크레인(거점 B) 밑의 중거리 싸움. 지나갈 수 있는 화차와 기관차가 진영 앞을 막고, 창고(거점 A, C) 2층이 꺾인 다리로 가운데와 이어진다. 다리 양옆으로 50 m쯤 트인 긴 길이 있다 |
| Compound | 해 질 녘의 흙벽 마을 (48 x 64 m) | 가장 작은 근접전 맵. 진영 앞은 골목 넷과 지나갈 수 있는 상점 집, 가운데 집(거점 B)과 옆집(A, C)의 지붕은 널빤지 다리로 이어지고 천장 구멍으로 뛰어내린다 |
| Outpost | 안개 낀 겨울 아침의 산속 전초기지 (56 x 72 m) | 진영의 절반이 바위 턱 위에 있고, 턱과 산등성이가 눈 비탈로 가운데 광장(B)에 닿는다. 통나무 막사(거점 A, C)의 다락은 구름다리로 산등성이와 이어진다 |
| Harbor | 흐린 늦은 오후의 여객선 부두 (60 x 76 m) | 하나뿐인 거울 대칭 맵. 동쪽은 부두에 붙은 카페리(차량 갑판, 화물창의 거점 B, 윗갑판), 서쪽은 관제탑이 선 터미널이고 탑승교가 둘을 잇는다 |
| Refinery | 맑은 저녁 햇빛의 정유 공장 (64 x 80 m) | 가장 큰 맵. 1.8 m 깊이의 배수로가 진영 앞에서 쌍둥이 증류탑 밑(거점 B)까지 파여 있고, 그 위로 배관 다리가 조종실과 탱크 마당을 잇는다. 세 거점이 가운데 선 가까이에서 맵을 가로지른다 |

맵은 남쪽(주황 띠) 절반만 정의하고 180도 돌려(Harbor는 가운데 선에 비춰) 복사하므로 두 팀의 조건이 같다. 거점 A는 남쪽 진영, C는 북쪽 진영에 조금이라도 더 가깝고,
하드포인트는 맵마다 다섯 자리를 차례로 연다. 벽의 글자와 미니맵 밑의 구역 이름(S YARD, BAZAAR 등)으로 있는 곳을 안다.

판이 끝나면 다음 맵으로 넘어간다(Depot → Compound → Outpost → Harbor → Refinery → Depot).

## 멀티플레이 실행

시작 화면 없이 바로 실행하려면 명령줄 인자를 씁니다. 인자는 `--` 뒤에 붙입니다.

```
# 서버 (화면 없이). --mode=tdm|dom|kc|hp|ffa|gun|rotate, --bots=5
godot --headless -- --server --port=7777 --mode=rotate

# 클라이언트
godot -- --connect=127.0.0.1:7777
```

- 내보낸 Windows 빌드는 `ironyard.exe -- --connect=호스트:포트`로 접속합니다.
- 웹 빌드는 주소 뒤에 `?connect=호스트:포트`를 붙입니다. HTTPS 페이지에서는 `?connect=wss://주소` 형식의 TLS 서버가 필요합니다.
- 웹 주소 뒤에 `?map=harbor&mode=dom&bots=9`를 붙이면 메뉴를 거치지 않고 봇 경기로 들어갑니다. `&perf=1`을 더하면 프레임 시간과 그리는 양을 5초마다 보여 줍니다.
- Linux 서버 빌드(`ironyard-linux-server`)는 인자 없이 실행해도 서버로 동작합니다.
- 인자 없이 실행하면 시작 화면이 나옵니다. `--bots=7`을 붙이면 메뉴 없이 봇 7명과 바로 대전합니다.
- `--range`를 붙이면 더미를 쏘는 사격 연습장입니다.
- 서버에 `--bots=5`를 붙이면 빈자리를 봇으로 채웁니다. 첫 사람까지 6명(3대3)이 되고, 사람이 더 들어오면 봇이 하나씩 비켜 줍니다.

구조는 권위 서버 방식입니다. 클라이언트는 자기 움직임을 먼저 보여 주고(예측) 서버 결과와 다르면 고쳐 계산하며(보정),
서버는 쏜 사람이 화면에서 보던 시점으로 상대 위치를 되감아 명중을 판정합니다(지연 보상, 최대 300ms).

## 경기 규칙과 설정

- 맞은 뒤 5초가 지나면 체력이 초당 25씩 회복됩니다.
- 리스폰 직후 1.5초 동안은 피해를 받지 않습니다. 먼저 쏘면 바로 풀립니다.
- 다른 플레이어의 총소리는 방향과 거리가 들립니다.
- 시작 화면에서 봇 난이도(Easy, Normal, Hard)와 저사양 그래픽(Low graphics)을 고를 수 있습니다. 휴대폰에서는 Easy와 저사양이 기본값입니다.
- 시야각은 16:9 화면의 가로 각도로 60–120도이고 기본 112도(원래 화면 그대로)입니다. 바꿔도 정조준 배율과 손에 든 총의 모습은 같습니다.
- 3D 해상도는 3D 장면만 50–100%로 줄여 그리고 UI는 원래 해상도로 그립니다. 저사양 그래픽이면 기본 75%, 아니면 100%입니다.
- 점령전에서 상대 거점은 먼저 중립이 되고, 이어서 우리 것이 됩니다(한 단계에 5초, 둘이면 더 빠르게).
- 폭탄전(SEARCH & DESTROY): 라운드마다 목숨 하나, 먼저 네 라운드. 한 팀은 두 자리 A, B 가운데 하나에 폭탄을 놓고(5초),
  한 팀은 막거나 해체합니다(7초). 놓인 폭탄은 45초 뒤 터집니다. 세 라운드마다 공격과 수비를 바꿉니다. 자리에 서서 재장전
  키를 누르고 있으면 놓거나 해체합니다.
- 다시 나올 수 없게 쓰러지면(폭탄전, 섬멸전, 목숨이 정해진 규칙) 살아 있는 우리 편의 눈으로 지켜봅니다. 발사와 정조준으로
  사람을 바꿉니다.
- 건 게임: 킬마다 총이 바뀌는 19단계. 마지막 단계의 킬로 이깁니다. 개인전과 함께 PLAY와 공개 서버에서도 합니다.
- 봇은 주무기 여섯을 섞은 주머니에서 차례로 받습니다. 두 팀이 같은 총을 들고, 두 판이면 여섯이 모두 나옵니다.
- 커스텀 게임에서는 규칙 32가지를 바꾸고 프리셋 15개에서 고릅니다. 생존, 감염, 섬멸전은 PLAY에서도 바로 시작할 수 있습니다(`game/match/quick_match.gd`).
  - 생존: 물결 10개가 저마다 다릅니다(정찰, 돌격, 저격수, 저거넛, 척탄병, 칼잡이, 중화기, 양쪽 공격, 저거넛 둘). 봇 난이도를 고르면 모든 물결이 함께 쉬워지거나 어려워집니다.
  - 감염: 12초 뒤 봇 몇이 감염자가 되고, 쓰러진 사람은 칼을 든 감염자로 돌아옵니다. 끝까지 한 명이라도 남으면 생존자가 이깁니다. 감염이 느리게 퍼지면 감염자가 질겨지고, 빨리 퍼지면 약해집니다.
  - 섬멸전: 라운드마다 목숨 하나, 먼저 네 라운드.
- 봇 대전은 일시 정지하면 실제로 멈춥니다. 네트워크 대전은 멈추지 않습니다.

## 휴대폰과 태블릿

웹 주소를 휴대폰에서 열면 터치 조작이 켜집니다. 경기를 시작하면 주소창이 사라지고 가로로 고정됩니다(아이폰은 브라우저가 허락하지 않아 직접 돌려야 합니다). 세로로 들고도 할 수 있습니다.

- 화면 왼쪽: 누른 자리에 가상 스틱이 생깁니다. 끝까지 앞으로 밀면 달립니다.
- 화면 오른쪽: 끌어서 시선을 돌립니다. FIRE 버튼을 누른 채 끌어도 됩니다.
- 조준 보조: 조준선이 보이는 적 근처에 가면 시선 이동이 느려지고 적 쪽으로 살짝 끌립니다. TOUCH의 Aim assist에서 줄이거나 끌 수 있습니다.
- SETTINGS의 TOUCH에서 단추의 크기, 투명도, 자리(MOVE BUTTONS)와 왼손잡이 배치, 시선 속도를 바꿉니다. 옮긴 자리는 세워 들었을 때와 눕혀 들었을 때를 따로 기억합니다. 화면이 끊기면 3D 해상도가 저절로 낮아집니다. 그래도 끊기면 VIDEO의 3D resolution을 낮추고 Show frame rate로 확인하세요.
- 단추는 노치와 둥근 모서리를 피해 놓이고, 첫 판에는 단추 밑에 이름이 보입니다.
- 버튼(아이콘): 총알 발사, 조준점 정조준(누를 때마다 전환), 위 화살표 점프와 난간 넘기, 아래 화살표 앉기(누를 때마다 전환, 달리는 중엔 슬라이딩. 뛰어오르거나 달리면 일어선다), 원형 화살표 재장전, 좌우 화살표 주무기/보조 무기 교체, 폭탄 수류탄(점착 폭탄이면 불꽃), 번개 섬광탄(연막탄이면 구름, 숫자는 남은 개수. 누르고 있으면 신관을 태우고, 끌면 던질 곳을 겨눈다), 주먹 근접 공격, 오른쪽 위 II 일시 정지와 표 아이콘 점수판, 그 왼쪽의 고른 킬스트릭 세 칸(전파 UAV, 빗금 친 카운터 UAV, 방패 보급, 제트기 공습(누르고 있는 동안 떨어질 자리가 보인다) — 모으는 중엔 진행 막대, 준비되면 호박색)

## 테스트

CI와 같은 검사를 한 명령으로 돌립니다(목록과 통과 조건은 `tests/checks.sh`).

```
godot --headless --import
GODOT=godot tests/checks.sh                 # 전부
GODOT=godot JOBS=2 tests/checks.sh unit play  # 묶음을 골라서: unit maps play ui bots net soak
GODOT=godot ONLY=dom tests/checks.sh bots   # 이름에 dom이 들어간 것만
```

- `unit`: 이동, 무기, 판정, 입력 검증, 규칙, 스냅샷 형식 같은 순수 계산(`tests/run_tests.gd`)
- `maps`: 맵마다 스폰, 길 찾기 연결, 시야(`tests/smoke/map_check.gd`)
- `play`: 실제 플레이어로 걷기·사격·재장전·슬라이딩·난간 넘기, 메뉴와 커스텀 게임 화면
- `ui`: 모든 화면을 창 크기(1280x720, 1920x1080, 1024x768, 휴대폰 667x375·844x390·932x430과 세로 390x844)와 UI 크기(80~200 %)마다 띄워 잘린 글자, 화면 밖으로 나간 것, 겹친 단추, 단추 밑에 깔린 HUD, 손가락으로 누르기에 작은 단추(CSS 44 px), 바탕과 대비가 모자란 글자(4.5:1, 큰 글자와 아이콘은 3:1)를 찾는다(`tests/ui/ui_check.gd`)
- `bots`: 봇끼리 하는 경기. 방식마다, 맵마다, 커스텀 프리셋마다 킬·점령·군번줄 수를 확인
  - 봇 조율: `godot --headless --fixed-fps 60 res://tests/telemetry/bot_lab.tscn -- --spectate --bots=10 --time=120`이 거리별 명중률, 교전 시간, 무기별 킬, 하는 일의 비율을 찍습니다(`--human`은 사람 흉내, `--one-match`는 판 길이)
  - 봇의 계산량: `godot --headless --fixed-fps 60 res://tests/telemetry/tick_cost.tscn -- --spectate --bots=9 --no-countdown`이 한 틱에 드는 시간과 일(광선, 길찾기, 판단)의 수를 찍습니다. `--check`는 일의 수가 정한 만큼을 넘으면 실패합니다(`tests/checks.sh bots`의 `bots-cost`)
  - 균형 측정: `--seed=<n>`으로 난수를 바꿔 여러 판의 `match over: a - b` 출력을 집계. `--fixed-fps 60`이면 같은
    번호의 경기는 킬 하나까지 똑같이 되풀이됩니다(`repeat-*`가 확인합니다)
  - 서버의 계산량: `server-cost-*`가 열두 명이 있는 서버의 한 틱에 드는 CPU를 잽니다(`tests/telemetry/server_cost.gd`, 표는 `docs/server.md`)
- `net`: 서버와 봇 클라이언트를 실제 프로세스로 띄워 지연을 넣고 확인(`tests/net/run_net_test.sh`)
  - `lagcomp`/`nolagcomp`: 양방향 50ms 지연에서 움직이는 상대를 맞히는지, 지연 보상을 끄면 못 맞히는지
  - `prediction`: 80ms 지연에서 달리기, 슬라이딩, 점프의 예측이 서버 결과와 일치하는지
  - `rough`: 지연이 들쭉날쭉하고 가끔 0.4초씩 막히는 회선에서도 맞히고, 몸이 크게 튀지 않는지
  - `rejoin`: 갑자기 꺼진 사람의 자리를 비우고, 새로 들어온 사람이 바로 싸울 수 있는지
  - `reconnect`, `restart`: 끊긴 사람이 스스로 다시 붙어 하던 판의 점수를 돌려받는지, 새로 뜬 서버로 옮겨 가는지
  - `door`: 버전이나 내용(맵, 무기, 움직임)이 다르면 돌려보내고, 입력을 두 배로 보내는 사람을 막고 내보내는지
  - `custom`, `map`: 커스텀 규칙과 맵, 로드아웃이 클라이언트까지 전해지는지
- `soak`: 나쁜 회선의 열두 명이 맵을 뛰어다니며 2분을 겨룹니다. 총으로 맞히고 쓰러뜨린 수, 보정의 수와 거리, 낡은 화면, 서버의 틱 시간에 한도가 있습니다(코어 넷이 필요해 따로 부릅니다)
- 웹 빌드: `tests/web/check_build.sh`가 휴대폰 크기의 크롬으로 메뉴에서 경기까지 들어가 봅니다
- 성능: `--perf`(웹은 `?perf=1`)를 붙이면 5초마다 프레임 시간, 그리기 수, 통신량을 찍습니다. `tests/web/perf_check.sh`가
  그 줄을 모아 예산과 견줍니다. CI는 맵 다섯과, 네 배 느린 휴대폰 흉내 하나를 봅니다
- 브라우저 엔진: `tests/web/engine_check.mjs`가 크롬, Firefox, WebKit에서 경기를 시작하고 그림과 소리의 길을 봅니다
  (엔진이 없으면 건너뛴다고 적습니다)

`main` 브랜치에 푸시하거나 PR을 열면 GitHub Actions가 린트, 단위 테스트, 내보내기를 수행합니다.
결과물은 Actions 실행 페이지의 Artifacts에서 받습니다. 배포는 Windows에서 실행해 보는 것까지 모든 검사를 지난
다음에만 합니다(`.github/workflows/build.yml`).

릴리스를 내려면 `CHANGELOG.md`에 `## v1.2 (날짜)`처럼 절을 적어 `main`에 합치고 같은 이름의 태그(`v1.2`)를
올립니다. 검사를 지나면 Windows 빌드와 전용 서버가 그 절을 설명으로 달고 GitHub Releases에 올라갑니다.

| 프리셋 | 렌더러 | 산출물 |
| --- | --- | --- |
| Windows Desktop | Forward+ | `ironyard-windows` |
| Web | Compatibility (WebGL 2) | `ironyard-web` |
| Linux Server | 헤드리스 | `ironyard-linux-server` |

웹 빌드는 HTTPS 또는 localhost에서 열어야 합니다.

### 웹 배포

`main`에 병합될 때마다 웹 빌드가 `gh-pages` 브랜치에 올라가 GitHub Pages로 서비스됩니다
(저장소 Settings → Pages에서 Source를 "Deploy from a branch", 브랜치를 `gh-pages`로 지정).
공개 게임 서버는 `wss://fps1-server.onrender.com`이고 메뉴의 ONLINE이 기본으로 이곳에 접속합니다.
공개 서버는 판마다 맵과 경기 방식이 바뀝니다(팀 데스매치 → 점령전 → 킬 컨펌드 → 하드포인트 → 개인전 → 건 게임 → 폭탄전. 맵 수와 방식 수가
서로소가 아니면 맵 한 바퀴마다 한 칸 더 밀어, 맵마다 모든 방식을 한 번씩). 서버 이미지의 `GAME_MODE`(기본 `rotate`, 또는 `tdm`/`dom`/`kc`/`hp`/`ffa`/`gun`/`bomb`)와
`BOTS`로 바꿉니다. 결과 화면에서 다음 판을 투표로 고르고, 일시 정지 화면의 PROPOSE에서 커스텀 규칙 코드를
제안할 수 있습니다. 사람의 절반이 넘게 READY를 누르면 다음 한 판만 그 규칙으로 합니다.

휴대폰이 받는 양을 줄이려고 웹 빌드를 나눕니다(`tools/web/build_site.sh`). 처음 화면까지 약 14 MB를 받고,
메뉴가 떠 있는 동안 병사와 총(7 MB), 고른 맵(하나에 10~13 MB, 여러 맵이 함께 쓰는 재질은 한 번만)을 받습니다.

| 덩어리 | 크기(전송) | 받는 때 | 다시 받는 때 |
| --- | --- | --- | --- |
| 엔진 `engine/<해시>/index.wasm` | 약 10 MB(gzip) | 시작 | Godot 버전을 바꿀 때 |
| `heavy` 팩: 병사, 처음 드는 총(소총, 권총, 칼), 팔 | 약 7 MB | 메뉴 뒤에서, 첫 맵과 함께 | 모델이 바뀔 때 |
| `light` 팩: 효과음, 짧은 음악, UI(글꼴, 아이콘, 맵 사진) | 약 2.1 MB | 시작 | 소리나 UI 에셋을 더할 때 |
| 본 팩 `v/<커밋>/index.pck`: 코드와 장면 | 약 1.2 MB | 시작 | 빌드마다 |
| `map_*` 팩: 하늘, 재질, 배경 소리(같은 맵들이 쓰는 것끼리 묶음) | 0.7~5.6 MB | 맵을 고를 때 | 그 재질이 바뀔 때 |
| `music`, `voice`, `gun_*` 팩: 메뉴 음악, 아나운서, 나머지 총 여섯 | 0.8~1.8 MB | 메뉴와 경기 뒤에서 하나씩 | 그 파일이 바뀔 때 |

- 에셋 팩은 Web 프리셋에서 뺀 파일들을 `tools/web/make_asset_pack.gd`가 묶은 것입니다. 어떤 맵이 무엇을
  쓰는지는 맵을 실제로 지어 보고 알아냅니다. 시작 팩은 `game/core/asset_pack.gd`(자동 로드 맨 앞)가 끼워
  넣고, 맵 팩은 불러오는 화면(`game/ui/loading_screen.gd`)이 떠 있는 동안 받습니다.
- 아직 오지 않은 총도 쓸 수 있습니다. 소총 모델(리볼버는 권총 모델)이 그 총의 색으로 대신 들리고, 오면 바뀝니다. 누가 그 총을 들면
  그 팩부터 받습니다(`game/weapons/gun_models.gd`). 총을 새로 더하면 팩은 저절로 나뉩니다.
- 최신 빌드의 페이지가 사이트의 뿌리에 있습니다. 초대 링크에 빌드 이름이 들어가지 않고, 새로 고치면 새 빌드가
  열립니다. 예전 주소(`v/<커밋>/index.html?connect=...`)는 `404.html`이 뒤의 값을 지킨 채 뿌리로 보냅니다.
- 배포할 때 열려 있던 탭이 맵과 총을 마저 받도록 지난 빌드 둘의 파일을 남깁니다. 그보다 오래 열어 둔 탭에는 새
  버전이 나왔다고 알리고 새로 고치는 단추를 보여 줍니다.
- 크기 예산(시작 14.5 MB, 맵 14 MB, 시작부터 첫 경기까지 34 MB, 뒤에서 받는 것 14 MB)을 넘으면
  `tools/web/stage_site.py`가 실패합니다.
- 배포 전에 `tests/web/check_build.sh`가 휴대폰 크기의 크롬으로 메뉴에서 경기까지 들어가 보고, 그 위에 한 번 더
  배포한 다음 열려 있던 탭, 새로 고침, 옛 링크를 봅니다. `tests/web/perf_check.sh`는 봇 경기의 성능 예산을 봅니다.
- 엔진과 에셋 팩은 내용 해시로 이름을 붙이고, 바뀌지 않았으면 이전 배포의 파일을 그대로 다시 올려
  브라우저 캐시가 유지됩니다. 데스크톱과 서버 빌드는 전처럼 한 팩입니다.
- 로컬에서 웹 빌드를 확인할 때도 `tools/web/build_site.sh`로 만든 사이트 폴더를 띄워야 합니다
  (Web 프리셋만으로 내보낸 index.html에는 에셋이 없습니다). GitHub Pages처럼 `/fps1/` 밑에서 보려면
  `python3 tests/web/pages_server.py build/site 8123`.
- 텍스처는 Basis Universal에 RDO(`compress/rdo_quality_loss=4.0`, 노멀 맵 제외)를 켜서 전송량을 줄였습니다.

## 폴더 구조

```
game/                 core, movement, player, weapons, combat, match, bots, net, ui, audio, fx, world
game/weapons/models/  총기와 1인칭 팔 GLB
game/player/models/   병사 GLB (동작 8종 포함)
game/audio/sfx/       효과음 OGG
maps/                 맵 씬(depot, compound, outpost, harbor, refinery), maps/catalog.gd(맵 목록), maps/arena_base.gd(대칭 맵 공통),
                      maps/textures(재질), maps/props(엄폐물 GLB, 소품 키트, 자국), maps/<맵>/decor_<맵>.gd(소품과 랜드마크)
tests/                단위 테스트, smoke, 네트워크 테스트, shots(화면 캡처)
tools/asset_pipeline/ 에셋 제작 스크립트 (Blender, 하늘)
tools/ui/             UI 글꼴과 아이콘 글꼴 만들기
tools/web/            웹 빌드를 엔진·에셋·본 팩으로 나눠 배치
docs/                 기술 결정 기록, 에셋 품질 기준
```

## 에셋

출처와 라이선스는 `CREDITS.md`에, 버전마다 바뀐 점은 `CHANGELOG.md`에 있습니다.

| 에셋 | 만든 방법 | 다시 만들기 |
|---|---|---|
| 총기 8종(주무기 6, 권총, 리볼버)과 부착물 | Blender 스크립트 모델링(단면 돌출, 회전체, 불리언 구멍: M-LOK 홈, 배출구, 소염기 홈, 총열 홈 등) + 텍스처 세 장(색, AO·러프니스·메탈릭, 노멀). 블렌더는 자리·모서리·가림 지도만 굽고 재질·닳은 모서리·각인은 `gun_paint.py`가 칠한다. 공구는 `gunkit.py`, 총마다의 모양과 각인은 `guns/<이름>.py`(확장 탄창 `mag_ext` 포함), 같이 쓰는 부품은 `guns/parts.py`. 조준경 몸통·소음기·보정기는 `guns/attachments.py` → `attachments.glb` | `python tools/asset_pipeline/build_weapons.py -- game/weapons/models --work <폴더>` (파이썬 모듈 bpy, numpy, scipy, Pillow). 색만 고쳤을 때는 `--repaint`, 모양만 빨리 볼 때 `FAST=1 ONLY=rifle_vk7 ... --preview /tmp/p` |
| 무기 아이콘 | 같은 스크립트의 직교 옆모습 렌더(배경 투명) | `... build_weapons.py -- <임시 폴더> --icons <png 폴더>` 뒤 `python3 tools/asset_pipeline/fit_icons.py <png 폴더> game/ui/icons` (투명 여백을 잘라 384x168 안에 맞춘다) |
| 엄폐물 | Blender 스크립트 모델링(맵에서 쓰는 크기별) | `blender -b --python tools/asset_pipeline/build_props.py -- maps/props` |
| 병사 | Varco 3D: 이미지 → 3D → 리깅 → 소총 동작 8종 | `merge_character.py`로 동작별 GLB를 하나로 합친 뒤 `python tools/asset_pipeline/dress_soldier.py -- <합친 GLB> game/player/models/soldier.glb`(파이썬 모듈 bpy, scipy): 총을 쥔 장갑 손, 어깨 갑옷, 장비를 더하고 UV를 새로 펴서 부위마다 칠한다(`soldier_paint.py`) |
| 1인칭 팔 | 코드로 만든 장갑(`arm_glove.py`: 편 손의 거리장, 가죽·재봉선·관절 보호대)을 자세마다 굽히고(총 손잡이를 쥔 손, 덮개를 감싼 손, 권총을 감싸 쥔 손, 수류탄을 쥔 손) 주름진 소매(`sleeve_folds.py`)를 잇는다. 텍스처는 1K 두 장 | `python tools/asset_pipeline/build_arms.py -- game/weapons/models` (bpy, numpy, scipy, scikit-image, Pillow) |
| 맵 재질 | Poly Haven CC0 (1K) | `maps/textures/README.md` |
| 하늘 | Poly Haven CC0 HDRI를 톤매핑한 파노라마(사진 속 해에 조명 방향을 맞춤) | `python3 tools/asset_pipeline/make_sky.py` (`maps/sky/README.md`) |
| 총소리, 폭발음 | 실제 총 녹음(Free Firearms SFX Library, CC0)을 층으로 쌓아 무기마다 3~4가지와 먼 소리, 등 뒤의 소리, 바깥과 실내의 울림을 굽는다 | `python3 tools/audio/make_shots.py "<라이브러리>/Master Tracks" game/audio/sfx`, 리볼버는 `make_revolver.py`(같은 인수) |
| 발소리, 탄착, 배경음, 결과 음악 | VARCO Sound 생성 후 쓸 구간을 잘라 음량 맞춤(원본 ID는 `tools/audio/SOURCES.md`) | `python3 tools/audio/make_world.py <VARCO 원본 폴더> game/audio` |
| 아나운서 | VARCO Sound 음성 합성(목소리 David)을 줄마다 자르고 무전기 처리 | `python3 tools/audio/make_voice.py <VARCO 원본 폴더> game/audio/voice` |
| 사람의 신음과 비명, 우리 편의 말 | CC0 녹음과 VARCO Sound 음성 합성(목소리 셋)을 자르고, 사람 목소리의 높이와 포먼트인지 잰다 | `python3 tools/audio/make_people.py <CC0 폴더> <VARCO 원본 폴더> game/audio/voice/people` |
| 소리 검사 | 파일의 음량·봉우리·시작·이음매, 게임이 실제로 낸 소리의 음량과 재장전 때맞춤, 앞뒤·안팎의 차이, 아나운서가 들리는지 | `python3 tools/audio/check_levels.py`, `tools/audio/capture.gd`, 브라우저는 `tools/audio/web_capture.sh` |
| 장전, 노리쇠, 무기 꺼내기, 빈 총 | 같은 녹음의 탄창·노리쇠 소리에 저음을 보태 총마다 굽는다 | `python3 tools/audio/make_gear.py "<라이브러리>/Master Tracks" <VARCO 원본 폴더> game/audio/sfx` |
| 장비·알림 효과음 | VARCO Sound 생성 후 쓸 구간을 잘라 음량 맞춤 | `python3 tools/audio/cut_varco.py <VARCO 원본 폴더> game/audio/sfx` (`game/audio/sfx/README.md`) |
| 메뉴 음악 | VARCO Sound 음악 생성(약 3분)에서 92초를 골라 이음매 없이 반복 | `python3 tools/audio/loop_music.py <원본.mp3> game/audio/music/menu_loop.ogg 36.05 128.15` |
| UI 글꼴 | Anton(제목), Roboto Condensed(본문, 가변 글꼴에서 폭 75로 고정) — SIL OFL | `python3 tools/ui/make_fonts.py ...` (`game/ui/fonts/README.md`) |
| UI 아이콘 | Font Awesome Free Solid에서 쓰는 82개만 남긴 글꼴 — CC BY 4.0 | 같은 스크립트 |
| 로고와 앱 아이콘 | 첫 글자를 강철 빔으로 그린 이름(`game/ui/wordmark.gd`)과 같은 치수의 아이콘 | `python3 tools/ui/make_app_icon.py game/ui/icons/app_icon.png` |
| 웹 페이지의 글꼴 | 게임 글꼴에서 영문만 남겨 페이지에 바로 싣는다(약 20 KB) | `python3 tools/web/shell_fonts.py game/ui/fonts tools/web/shell.html` |
| 맵 사진(메뉴) | `views.tscn --menu` 렌더(맵마다 랜드마크가 보이는 자리)를 480x270으로 줄임, 배경은 1280x720 | `python3 tests/shots/menu_pictures.py <렌더 폴더> game/ui/maps` |
| 맵 소품 37종 | Blender 스크립트 모델링, 메시마다 재질 하나를 함께 쓰고 색과 가림은 정점 색 | `blender -b --python tools/asset_pipeline/build_prop_kit.py -- maps/props/kit.glb` (텍스처는 `make_prop_trim.py`) |
| 바닥과 벽의 자국(기름, 바퀴 자국, 번호) | 코드로 그린 1024 한 장(16칸) | `python3 tools/asset_pipeline/make_decals.py maps/props/decals.png game/ui/fonts/Anton-Regular.ttf` |
| 컨테이너의 스텐실(지어낸 회사 이름, 번호, 경고 표지) | 코드로 그린 1024x768 한 장 | `python3 tools/asset_pipeline/make_container_marks.py maps/props/container_marks.png game/ui/fonts` |
| 화면 효과(화염, 연기, 파편, 탄흔) | 코드로 그린 1024 한 장(64칸) | `python3 tools/asset_pipeline/make_fx_atlas.py game/fx/fx_atlas.png` |
| 얼룩, 팔의 잔무늬, 콘크리트 바닥 | 코드로 그린 텍스처 | `tools/asset_pipeline/make_grunge.py`, `make_arm_detail.py`, `make_concrete.py` |
| 맵의 간접광 `maps/<맵>/<맵>_light.png` | 0.5 m 칸마다 하늘이 보이는 정도와 튀는 햇빛을 구운 3D 텍스처 | `godot --headless res://tools/lighting/bake_light.tscn -- --map=depot` (구조물이나 해를 바꾸면 다시 굽는다) |

AI로 만든 메시를 넣기 전에는 `tools/asset_pipeline/analyze.py`로 삼각형 수·UV·파일 크기를 재고,
기준은 `docs/asset_quality.md`를 따릅니다. 각진 물체는 AI 메시 대신 스크립트로 모델링합니다.

휴대폰 확인: `tests/web/phone_check.mjs`가 웹 빌드를 헤드리스 크롬의 휴대폰 에뮬레이션으로 열어 메뉴와 게임 화면을 찍습니다(사용법은 파일 머리말).

손 자세 확인: `xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 --script res://tests/shots/grip_views.gd -- --out=/tmp/grip`
가 총마다 손을 플레이어 시점·옆·아래에서 찍습니다(손 자리는 무기 데이터의 `grip_*`, `support_*`). `--film=reload`(또는 `empty`, `cycle`, `wall`, `equip`)를 주면 그 동작을 여러 장으로 찍습니다.
다른 플레이어의 모습(총마다 쥔 손, 재장전, 달리기, 미끄러지기, 공중, 5·15·40 m, 움찔하기, 쓰러지기)은 `tests/shots/soldier_shots.gd`가, 조준선·킬 마커·피격 표시는 `tests/shots/fight_shots.tscn`이, 폭발이 퍼지는 순간들과 총구 화염, 재질마다의 탄흔, 거점의 고리는 `tests/shots/fx_shots.tscn`이 찍습니다.
`<out>/params.json`에 `{"0": {"optic": 2, "muzzle": 1, "extended_mag": true}}`처럼 부착물을 넣으면 `side` 사진으로 부착물 자리를 봅니다.

화면 확인: 창이 없는 환경에서도 `xvfb-run godot --rendering-driver opengl3 res://tests/shots/shots.tscn -- --out=build/shots`
로 무기별 지향/정조준 화면을 PNG로 저장할 수 있습니다.

UI 확인: `xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 res://tests/shots/ui_shots.tscn -- --shot=menu --out=/tmp/ui`
가 메뉴·온라인·커스텀·설정의 모든 탭·로드아웃·로딩을, `--shot=hud --bots=5 --mode=dom`이 시작 안내·경기 화면(색 조합마다)·정조준·낮은 체력·점수판·일시 정지·결과를 찍습니다.
`--phone`과 `--resolution 1688x780`을 주면 가로 휴대폰(터치 조작, UI 150%)처럼, `--resolution 494x1069`면 세워 든 휴대폰처럼 찍습니다. `--`뒤에 `--skip-draw --fast`, 앞에 `--fixed-fps 60`을 주면 GPU가 없어도 빨리 끝납니다.
화면 하나만 빨리 보려면 `xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 res://tests/ui/ui_check.tscn -- --snap=/tmp/ui --size=844x390 --only=hud`.

맵 그래픽 비교: `xvfb-run godot --rendering-driver opengl3 res://tests/shots/views.tscn -- --map=depot --out=/tmp/views`가 맵마다 같은 자리 일곱 곳(마지막은 하늘 속 해를 향함)을 찍습니다.
장마다 그리기 호출과 삼각형 수(VIEW 줄)와 하늘 가림 그림이 함께 나오고, `python3 tests/shots/check_luma.py /tmp/views/*_[0-9].png`가 밝기가 알맞은지 검사합니다.
맵의 트인 정도: `godot --headless --fixed-fps 60 res://tests/shots/sightlines.tscn -- --map=outpost`가 양 진영 앞 공간에서 서로 보이는 자리 쌍의 비율과, 벽에서 벽까지 또는 40 m 넘게 트인 세로줄의 수를 출력합니다(Depot 0.21, Compound 0.10, Outpost 0.15, Harbor 0.14, Refinery 0.16).
맵 검사: `godot --headless --fixed-fps 60 res://tests/smoke/map_check.tscn -- --map=harbor`가 스폰 시야, 엄폐물, 트인 세로줄,
오르는 길, 경기장 탈출, 봇이 다니는 모든 길을 실제 플레이어 몸으로 확인합니다. 맵의 지점이나 구조물을 옮기면 먼저
`res://tests/smoke/nav_bake.tscn -- --map=harbor`로 이동 그래프(`maps/<맵>/<맵>_nav.gd`)를 다시 굽습니다.
맵의 여러 곳을 골라 찍기: `views.tscn -- --map=harbor --at=x,y,z,x,y,z/...`(카메라 자리와 바라보는 곳).
평면도: `map_check.tscn -- --map=harbor --dump=/tmp/harbor.json` 다음 `python3 tools/telemetry/plan.py harbor.png /tmp/harbor.json`.
3D 해상도별 프레임 비용: `xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1688x780 res://tests/shots/perf_probe.tscn -- --scale=0.6 --bots=5`(같은 기계에서 `--scale=1`과 번갈아 비교).

### 맵 꾸미기

구조물(충돌)과 꾸밈은 따로 둡니다. 구조물은 `maps/<맵>/<맵>.gd`의 표이고, 꾸밈은 `maps/<맵>/decor_<맵>.gd`에 적으면
`game/world/props.gd`가 맵을 지을 때 읽습니다. `HALF`(소품)와 `HALF_MARKS`(자국)는 180도 돌린 짝이 저절로 생기고,
`build(map)`에서는 `game/world/sculpt.gd`로 그 맵에만 있는 랜드마크를 짭니다(메시 하나, 그리기 호출 한 번).

- 꾸밈에는 충돌이 없습니다. 벽에 바짝 붙은 얕은 것, 손이 닿지 않는 위쪽, 경기장 밖에만 둡니다. 길에 서 있거나
  엄폐물을 높이는 것은 `tests/test_look.gd`가 잡습니다. 구조물을 옮기면 그 위의 소품도 여기서 걸립니다.
- 상자의 줄 맨 끝에 숫자를 적으면 그 각도(도)만큼 비스듬히 놓입니다(`maps/turned.gd`). 충돌, 모양, 미니맵, 발소리, 봇의 길과
  빛 굽기가 모두 따라갑니다. 컨테이너, 상자, 차에만 쓰고, 차처럼 꾸밈 스크립트가 그리는 것은 거기 각도도 같이 고칩니다.
- 이름이 `_unseen`으로 끝나는 상자는 충돌만 있고 보이지 않습니다. 트럭, 화차, 바위처럼 상자가 아닌 것의 모습은 꾸밈 스크립트가 그립니다.
- 기계 상자의 패널, 홀로 선 담의 기둥과 갓돌, 계단의 옆판은 `game/world/fittings.gd`가 모든 맵에 저절로 붙입니다.
- 경기장 벽 너머의 집, 창고, 나무는 `maps/outskirts.gd`에 종류와 개수만 적습니다(종류마다 그리기 호출 한 번).
- `map_check`의 `decor:` 줄은 벽에 묻히거나 허공에 뜬 소품과 자국을 자리까지 알려 줍니다.
- 랜드마크: Depot 노란 갠트리 크레인과 화물 열차, Compound 첨탑과 급수탑, Outpost 무전탑과 바위 턱, Harbor 카페리와 관제탑, Refinery 쌍둥이 증류탑과 배수로.
- 적이 붉은색 계열이므로 사람 키 높이의 벽과 상자에는 채도 높은 붉은색을 쓰지 않습니다.
- 같은 소품은 MultiMesh로, 같은 재질의 상자는 메시 하나로 합칩니다. 텍스처를 더하기 전에 맵 팩 크기를 봅니다.

## 코드 규칙

- 이동, 무기 같은 게임 규칙은 노드에 의존하지 않는 순수 계산으로 작성합니다(`game/movement/move_math.gd` 참고).
  서버, 클라이언트 예측, 봇, 테스트가 같은 코드를 쓰기 위해서입니다.
- 전역 `class_name` 대신 `preload` 상수로 스크립트를 참조합니다.
- 바이너리 에셋은 Git LFS로 관리합니다(`.gitattributes` 참고).
