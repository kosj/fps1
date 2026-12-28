# 효과음

어떤 일에 어떤 파일을 얼마나 크게 낼지는 `game/audio/sound_table.gd`에, 만드는 법은 `tools/audio/`에, 원본과
라이선스는 `tools/audio/SOURCES.md`에 있다. 모든 파일은 봉우리 -1 dBTP 아래, 같은 종류끼리 같은 음량이다
(`python3 tools/audio/check_levels.py`가 검사한다).

## 총소리와 폭발: 실제 총 녹음 (CC0)

`tools/audio/make_shots.py`가 Free Firearms SFX Library(Ben Jaszczak, CC0 1.0)의 녹음을 층으로 쌓아 만든다:
첫소리(가까운 마이크), 몸통(총 뒤 마이크), 짧은 저음, 노리쇠, 바깥의 반사음.

| 파일 | 내용 |
|---|---|
| shot_rifle, _smg, _lmg, _dmr, _pistol, _shotgun, _sniper, _quiet | 가까운 총소리. 무기마다 3~4가지(첫 번째는 번호가 없다). quiet는 소음기 |
| shot_revolver, revolver_open, _load, _close | 리볼버의 총소리 3가지와 실린더 젖히기·넣기·닫기(`tools/audio/make_revolver.py`, 같은 CC0 녹음) |
| far_rifle, far_smg, far_heavy, far_shotgun, far_pistol | 멀리서 들리는 총소리. 18~38 m 사이에서 가까운 소리와 섞이며 바뀐다 |
| tail_auto, tail_smg, tail_heavy | 내 연발이 끝난 뒤에 남는 울림(스테레오) |
| explosion, flashbang | 수류탄과 공습, 섬광탄 |

## VARCO Sound (NCSOFT)

`tools/audio/make_world.py`가 자른다(원본 ID와 넣은 글은 SOURCES.md).

| 파일 | 내용 | 쓰는 곳 |
|---|---|---|
| step_metal, _dirt, _snow, _wood 1~5 | 재질마다 다른 군화 발소리 | 내 발소리, 다른 사람의 3D 발소리 |
| impact_metal, _dirt, _snow, _wood 1~3 | 재질마다 다른 탄착 | 탄착 자리 3D |
| near_miss_1~4 | 귀 옆을 스치는 총알 | 적의 총알이 가까이 지날 때 |
| fall_1~3 / death | 장비를 멘 몸이 쓰러지는 소리 | 다른 사람 / 나 |
| wave_horn | 먼 뿔나팔 | 생존 모드의 물결 시작 |
| ambience_harbor, _refinery, _wind, _yard, _desert | 맵의 바탕 소리. 원본 다섯 개를 겹쳐 이은 32초 스테레오 반복 | `ambience.gd` |
| amb_gull, amb_creak, amb_steam, amb_cable, amb_crow, amb_pump | 맵의 자리에서 나는 소리(갈매기, 삐걱이는 컨테이너, 증기, 깃대 줄, 까마귀, 펌프) | `ambience.gd` |

아래는 `tools/audio/cut_varco.py`가 잘랐던 것을 `make_world.py --level`이 음량을 맞추고 다듬은 것이다.

| 파일 | 내용 | 쓰는 곳 |
|---|---|---|
| mag_out / mag_in / pistol_in | 탄창 빼기 / 끼우고 장전 손잡이 당기기 / 권총 탄창과 슬라이드 | 장전(나, 가까운 다른 사람) |
| shell_in / pump / bolt | 산탄 한 발 넣기 / 펌프 / 노리쇠 | 장전, 쏜 뒤 손으로 넘기기 |
| equip | 총을 들어 올리는 옷·장비 소리 | 무기 바꾸기 |
| hitmarker / headshot / kill | 맞힘 / 헬멧 맞힘 / 처치 확인(머리를 맞혀 잡으면 둘이 겹친다) | 맞힘 표시 |
| hurt | 몸에 맞는 둔탁한 소리 | 내가 맞았을 때 |
| step_1~6 / impact_1~3 | 콘크리트 발소리 / 콘크리트 탄착 | 콘크리트 바닥과 벽 |
| land / slide / vault | 착지 / 미끄러지기 / 난간 넘기 | 이동(나, 다른 사람) |
| pin / throw | 수류탄 핀 / 던지기·근접 휘두르기 바람 소리 | 장비, 다른 사람의 근접 공격 |
| bounce | 수류탄 튀는 쇳소리 | 수류탄 3D |
| streak_ready / uav / jam / alarm / tag | 킬스트릭 준비 비프 / UAV 소나 핑 / 재밍 잡음 / 경보 두 번(적의 것) / 인식표 줍기 | 킬스트릭·인식표 알림 |
| jet_flyby | 전투기 저공 통과(도플러) | 공습 |
| medal / level_up | 메달 금속 차임 / 레벨 업 신스 상승음 | 경험치 알림 |
| ui_click | 메뉴 버튼 딸깍 | 모든 메뉴 버튼(자동 로드 UiSound) |

## 그 밖에

| 파일 | 내용 |
|---|---|
| step_dull_1~4 | 벽 뒤의 발소리. step_1~4를 520 Hz 아래로 깎았다. 웹에는 거리에 따른 저역 통과가 없어서 파일로 둔다 |
| count_tick / count_go / heart / ui_hover / ui_back / ui_denied | 코드로 합성한 신호음(`make_world.py`의 SYNTH) |
| dry | 빈 총 격발음(ElevenLabs 효과음 생성) |

귀울림(섬광탄)은 `game/audio/sfx_synth.gd`가 게임 안에서 합성한다.
