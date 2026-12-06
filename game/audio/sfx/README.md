# 효과음

발사음·폭발음·배경음 일부는 ElevenLabs 효과음 생성(eleven_text_to_sound_v2)으로, 나머지는 VARCO Sound
(NCSOFT, text-to-sound)로 만들었다. VARCO는 한 파일에 같은 소리를 여러 번 담아 주는 일이 많아서
`tools/audio/cut_varco.py`가 쓸 구간을 잘라(시작점 다듬기, 끝 페이드, 피크 -3 dB 맞춤) OGG로 저장한다.
어느 생성물의 몇 초를 썼는지는 그 파일의 MANIFEST에 있다.

| 파일 | 내용 |
|---|---|
| shot_rifle / shot_smg / shot_shotgun / shot_sniper | 무기별 발사음 |
| dry | 빈 총 격발음 |
| ambience_yard | 야적장 배경음(바람, 먼 기계음). 1.4초 반복 |
| explosion | 수류탄 폭발음. 1초짜리 원본에 잔향 꼬리를 더했다 |
| shot_pistol | 권총 발사음. 원본(세 발 연속)에서 첫 발만 잘라 짧은 잔향을 더했다 |
| ambience_wind | Outpost 바람 소리. ElevenLabs가 아니라 `tools/audio/compose_wind.py`로 합성한 20초 반복(돌풍과 휘파람 소리) |

## VARCO Sound

| 파일 | 내용 | 쓰는 곳 |
|---|---|---|
| suppressed | 소음기 단 총의 둔한 발사음 | 소음기 부착 시(나, 다른 사람) |
| mag_out / mag_in | 탄창 빼기 / 끼우고 장전 손잡이 당기기 | 소총·기관단총 장전 시작·끝 |
| pistol_in | 권총 탄창 끼우기와 슬라이드 놓기 | 권총 장전 끝 |
| shell_in / pump | 산탄 한 발 넣기 / 펌프 | 산탄총 장전(넣기 4번, 끝에 펌프), 쏜 뒤 펌프 |
| bolt | 노리쇠 열고 닫기 | 저격총 장전 끝, 쏜 뒤 |
| equip | 총을 들어 올리는 옷·장비 소리 | 무기 바꾸기 |
| hitmarker / headshot / kill | 맞힘 / 헬멧 맞힘 / 처치 확인 | 맞힘 표시 |
| hurt | 몸에 맞는 둔탁한 소리 | 내가 맞았을 때 |
| impact_1~3 | 콘크리트 탄착(튀는 소리) | 탄착 자리 3D |
| step_1~6 | 콘크리트 위 군화 발소리(한 파일의 여러 걸음을 잘랐다) | 내 발소리, 달리는 적의 3D 발소리 |
| land / slide / vault | 착지 / 미끄러지기 / 난간 넘기 | 이동 |
| pin / throw | 수류탄 핀 / 던지기·근접 휘두르기 바람 소리 | 장비 |
| bounce / flashbang | 수류탄 튀는 쇳소리 / 섬광탄 파열음 | 수류탄 3D |
| streak_ready / uav / jam / alarm / tag | 킬스트릭 준비 비프 / UAV 소나 핑 / 재밍 잡음 / 경보 두 번 / 인식표 줍기 | 킬스트릭·인식표 알림 |
| jet_flyby | 전투기 저공 통과(도플러) | 공습 |
| medal / level_up | 메달 금속 차임 / 레벨 업 신스 상승음 | 경험치 알림 |
| ui_click | 메뉴 버튼 딸깍 | 모든 메뉴 버튼(자동 로드 UiSound) |
| shot_distant | 멀리서 들리는 총성과 건물 사이 메아리 | 40 m보다 먼 다른 사람의 발사 |
| ambience_refinery / ambience_harbor / ambience_yard | 정유 시설 기계음·증기 / 항구 물결·갈매기 / 컨테이너 야적장 바람 | 맵 배경음(VARCO looping으로 이음매를 맞춘 반복음) |

귀울림(섬광탄)과 예비 총성만 `game/audio/sfx_synth.gd`로 합성한다.
