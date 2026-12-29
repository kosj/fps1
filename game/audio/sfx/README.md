# 효과음

어떤 일에 어떤 파일을 얼마나 크게 낼지는 `game/audio/sound_table.gd`에, 만드는 법은 `tools/audio/`에, 원본과
라이선스는 `tools/audio/SOURCES.md`에 있다. 모든 파일은 봉우리 -1 dBTP 아래, 같은 종류끼리 같은 음량이다
(`python3 tools/audio/check_levels.py`가 검사한다).

## 총소리와 폭발: 실제 총 녹음 (CC0)

`tools/audio/make_shots.py`가 Free Firearms SFX Library(Ben Jaszczak, CC0 1.0)의 녹음을 층으로 쌓아 만든다:
첫소리(가까운 마이크), 몸통(총 뒤 마이크), 짧은 저음, 노리쇠, 바깥의 반사음.

| 파일 | 내용 |
|---|---|
| shot_rifle, _smg, _lmg, _dmr, _pistol, _shotgun, _sniper | 가까운 총소리. 무기마다 3~4가지(첫 번째는 번호가 없다) |
| shot_quiet_light, _rifle, _heavy | 소음기를 단 총소리 셋, 각각 3가지. 가스가 새는 첫소리는 진짜 소음기를 단 총의 녹음이고, 몸통과 노리쇠와 꼬리는 light는 기관단총, rifle은 소총, heavy는 지정사수 소총과 저격총의 녹음이다. 총마다의 크기와 높낮이는 소리 표의 QUIET |
| shot_revolver, revolver_open, _load, _close | 리볼버의 총소리 3가지와 실린더 젖히기·넣기·닫기(`tools/audio/make_revolver.py`, 같은 CC0 녹음) |
| back_shot_* 1~2 | 등 뒤에서 나는 총소리. 귓바퀴가 가리는 높은 대역을 덜었다. 웹에는 소리마다 거는 필터가 없어서 파일로 둔다 |
| far_rifle, _smg, _lmg, _dmr, _sniper, _shotgun, _pistol, _revolver | 멀리서 들리는 총소리. 18~38 m 사이에서 가까운 소리와 섞이며 바뀐다 |
| tail_auto(돌격소총), _smg, _heavy(경기관총) / tail_dmr, _pistol, _shotgun, _sniper 1~2 | 바깥에서 쏜 뒤의 울림(스테레오). 연발총은 연사가 끝난 뒤, 나머지는 쏠 때마다 둘 가운데 하나 |
| room_light, _rifle, _heavy | 지붕 아래에서 쏠 때의 짧은 울림(스테레오) |
| explosion_1~3, flashbang | 수류탄과 공습, 섬광탄 |
| far_explosion_1~2 | 멀거나 벽에 가린 폭발. 25~55 m 사이에서 가까운 소리와 섞이며 바뀐다. 1.5 kHz 위가 없는 긴 우르릉거림 |

## 총을 다루는 소리: 실제 총 녹음 (CC0)

`tools/audio/make_gear.py`가 같은 자료의 탄창, 노리쇠, 덮개 소리로 만든다. 가까이서 녹음한 쇳소리에 없는
150~400 Hz의 무게를 채웠다. 언제 트는지는 재장전 동작에서 찾는다(`game/audio/reload_cues.gd`).

| 파일 | 내용 |
|---|---|
| rl_<총>_out / _in | 탄창 빼기 / 꽂기. 총마다 다르다 |
| rl_<총>_rack / _slam | 다 비웠을 때 장전 손잡이를 당기고 놓는 소리 |
| rl_sniper_open / _close | 노리쇠를 열고 닫기 |
| rl_lmg_open / _belt / _close | 덮개 열기 / 탄띠 얹기(VARCO) / 덮개 닫기 |
| shell_in_1~3 / pump / bolt | 산탄 한 발 넣기 / 쏜 뒤의 펌프 / 쏜 뒤의 노리쇠 |
| pouch_1~2 / grip | 조끼에서 새 탄창을 꺼내는 소리(VARCO) / 손이 덮개로 돌아가는 소리 |
| equip_light, _heavy, _knife | 권총·기관단총 / 저격총·경기관총·산탄총 / 칼을 꺼내 드는 소리. 나머지는 equip |
| casing_hard 1~3 / casing_wood 1~2 / casing_soft 1~2 | 내가 쏜 탄피가 발치에 떨어지는 소리(VARCO): 콘크리트와 쇠 / 나무 / 흙과 눈. 연사가 끝난 뒤에 난다(`game/audio/casings.gd`) |
| aim_in / aim_out | 정조준할 때와 풀 때 |
| dry / low_ammo | 빈 총의 방아쇠 / 마지막 다섯 발에 겹치는 쇳소리 |
| hurt_2~3, bounce_2~3, slide_2 | 아래 표에 있는 소리의 다른 변형 |

## VARCO Sound (NCSOFT)

`tools/audio/make_world.py`가 자른다(원본 ID와 넣은 글은 SOURCES.md).

| 파일 | 내용 | 쓰는 곳 |
|---|---|---|
| step_1~6(콘크리트), step_metal, _dirt, _snow, _wood 1~5 | 재질마다 다른 군화 발소리. 한 재질은 한 원본에서 잘라 같은 바닥으로 들린다 | 내 발소리, 다른 사람의 3D 발소리 |
| impact_metal, _dirt, _snow, _wood 1~3 | 재질마다 다른 탄착 | 탄착 자리 3D |
| near_miss_1~4 | 귀 옆을 스치는 총알 | 적의 총알이 가까이 지날 때 |
| flesh_1~3 | 남이 총에 맞는 소리 | 맞은 사람 3D |
| smoke_pop / smoke_hiss | 연막탄이 터지는 순간 / 연기가 새는 반복음 | 연막탄(소리 표의 WORLD, LOOPS) |
| fall_1~3 / death | 장비를 멘 몸이 쓰러지는 소리 | 다른 사람 / 나 |
| wave_horn | 먼 뿔나팔 | 생존 모드의 물결 시작 |
| ambience_harbor, _refinery, _wind, _yard, _desert | 맵의 바탕 소리. 원본 다섯 개를 겹쳐 이은 32초 스테레오 반복 | `ambience.gd` |
| amb_gull, amb_creak, amb_steam, amb_cable, amb_crow, amb_pump | 맵의 자리에서 나는 소리(갈매기, 삐걱이는 컨테이너, 증기, 깃대 줄, 까마귀, 펌프) (증기는 연막탄이 새는 소리로도 쓴다) | `ambience.gd` |

아래는 `tools/audio/cut_varco.py`가 잘랐던 것을 `make_world.py --level`이 음량을 맞추고 다듬은 것이다.

| 파일 | 내용 | 쓰는 곳 |
|---|---|---|
| mag_out / mag_in / pistol_in | 예전 장전 소리. 무기 데이터(`reload_*_sound`)가 가리키지만, 소리 표의 GEAR에 없는 총에만 쓴다 | 새 총을 더할 때 |
| equip | 총을 들어 올리는 옷·장비 소리 | 무기 바꾸기 |
| hitmarker / headshot / kill | 맞힘 / 헬멧 맞힘 / 처치 확인(머리를 맞혀 잡으면 둘이 겹친다) | 맞힘 표시 |
| hurt | 몸에 맞는 둔탁한 소리 | 내가 맞았을 때 |
| impact_1~3 | 콘크리트 탄착 | 콘크리트 벽 |
| land / slide_1 / vault | 착지 / 미끄러지기 / 난간 넘기(높여서 작게 틀면 뛰는 소리) | 이동(나, 다른 사람) |
| pin / throw | 수류탄 핀 / 던지기·근접 휘두르기 바람 소리 | 장비, 다른 사람의 수류탄과 근접 공격 |
| bounce_1 | 수류탄 튀는 쇳소리 | 수류탄 3D |
| streak_ready / uav / jam / alarm / tag | 킬스트릭 준비 비프 / UAV 소나 핑 / 재밍 잡음 / 경보 두 번(적의 것) / 인식표 줍기 | 킬스트릭·인식표 알림 |
| jet_flyby | 전투기 저공 통과(도플러) | 공습 |
| medal / level_up | 메달 금속 차임 / 레벨 업 신스 상승음 | 경험치 알림 |
| ui_click | 메뉴 버튼 딸깍 | 모든 메뉴 버튼(자동 로드 UiSound) |

## 그 밖에

| 파일 | 내용 |
|---|---|
| step_dull_1~4 | 벽 뒤의 발소리. step_1~4를 520 Hz 아래로 깎았다. 웹에는 거리에 따른 저역 통과가 없어서 파일로 둔다 |
| plant_beep / bomb_beep / defuse_loop / sticky | 폭탄 설치 단추 / 시한 장치의 신호음 / 해체하는 반복음 / 붙는 폭약. 코드로 합성했다(SYNTH) |
| count_tick / count_go / heart / ui_hover / ui_back / ui_denied | 코드로 합성한 신호음(`make_world.py`의 SYNTH) |

귀울림(섬광탄)은 `game/audio/sfx_synth.gd`가 게임 안에서 합성한다.
