# 아나운서 음성

VARCO Sound 음성 합성(varco_text_to_speech, 목소리 David, `emotion=neutral`)으로 여러 줄을 한 번에 읽힌 뒤,
`tools/audio/make_voice.py`가 줄마다 자르고 같은 처리를 했다: 줄마다 높이의 가운데를 98 Hz로 맞추고 오르내림을
4분의 3으로 줄임, 무전기처럼 좁힌 대역과 가벼운 압축, 음량 -17 LUFS(모노 한 채널, 가장 큰 400 ms). 대사가 맞게
읽혔는지는 `--check`가 whisper로 받아써 확인한다. 원본 ID는 `tools/audio/SOURCES.md`에 있다.

| 파일 | 대사 | 쓰는 때 |
|---|---|---|
| start_tdm | Eliminate the enemy. | 팀전 시작 |
| start_dom | Secure the objectives. | 점령전 시작 |
| start_kc | Collect enemy tags. | 킬 컨펌드 시작 |
| start_hp | Hold the hardpoint. | 하드포인트 시작 |
| start_ffa | Free for all. | 개인전 시작 |
| start_gun | Gun game. | 건 게임 시작 |
| start_surv | Survive. | 생존 시작 |
| victory | Victory. | 이김 |
| defeat | Defeat. | 짐 |
| draw | Draw. | 비김 |
| one_minute | One minute remaining. | 남은 시간 1분 |
| thirty_seconds | Thirty seconds left. | 남은 시간 30초 |
| ten_seconds | Ten seconds. | 남은 시간 10초 |
| zone_a_taken | Alpha secured. | 거점 A를 얻음 |
| zone_b_taken | Bravo secured. | 거점 B를 얻음 |
| zone_c_taken | Charlie secured. | 거점 C를 얻음 |
| zone_a_lost | Alpha lost. | 거점 A를 잃음 |
| zone_b_lost | Bravo lost. | 거점 B를 잃음 |
| zone_c_lost | Charlie lost. | 거점 C를 잃음 |
| zone_all | We hold all objectives. | 거점을 모두 차지함 |
| hill_online | Hardpoint online. | 하드포인트가 열림 |
| hill_moving | Hardpoint moving. | 10초 뒤 옮김 |
| hill_contested | Hardpoint contested. | 두 팀이 함께 서 있음 |
| hill_taken | Hardpoint secured. | 우리가 차지함 |
| hill_lost | Hardpoint lost. | 적이 차지함 |
| overtime | Overtime. | 연장전 |
| match_point | Match point. | 우리가 한 점(점령전·하드포인트는 10점) 남음 |
| enemy_match_point | Enemy match point. | 상대가 한 점 남음 |
| lead_taken | Lead taken. | 역전함 |
| lead_lost | Lead lost. | 역전당함 |
| zone_taken | Objective secured. | 거점을 얻음(글자를 모를 때) |
| zone_lost | Objective lost. | 거점을 잃음(글자를 모를 때) |
| tag_confirmed | Kill confirmed. | 내가 적의 군번줄을 주움 |
| tag_denied | Kill denied. | 내가 아군의 군번줄을 주움 |
| last_life | Last life. | 마지막 목숨 |
| final_weapon | Final weapon. | 건 게임 마지막 무기 |
| demoted | Demoted. | 건 게임 한 단계 내려감 |
| get_ready | Get ready. | 물결 시작 5초 전 |
| uav_ready | UAV ready. | UAV를 얻음 |
| counter_uav_ready | Counter UAV ready. | 카운터 UAV를 얻음 |
| airstrike_ready | Airstrike ready. | 공습을 얻음 |
| uav_friendly | Friendly UAV online. | 우리 UAV |
| uav_enemy | Enemy UAV spotted. | 적 UAV |
| counter_uav_friendly | Friendly counter UAV online. | 우리 카운터 UAV |
| counter_uav_enemy | Enemy counter UAV online. | 적 카운터 UAV |
| airstrike_friendly | Friendly airstrike inbound. | 우리 공습 |
| airstrike_enemy | Enemy airstrike, take cover. | 적 공습 |
| wave_start | Wave incoming. | 물결 시작 |
| wave_cleared | Wave cleared. | 물결을 다 막음 |
| wave_final | Final wave. | 마지막 물결 |
| wave_boss | Juggernaut incoming. | 저거너트 물결 |
| wave_rush | Fast attack incoming. | 돌격 물결 |
| start_inf | Survive the infection. | 감염 시작 |
| start_elim | Eliminate their team. | 섬멸전 시작 |
| outbreak | Infection started. | 첫 감염자가 정해짐 |
| infected | You are infected. | 내가 감염됨 |
| last_survivor | One survivor left. | 생존자가 한 명 남음 |
| round_won / round_lost | Round won. / Round lost. | 섬멸전의 라운드가 끝남 |
| round_next | Next round. | 섬멸전의 다음 라운드 |
| round_draw | Round draw. | 섬멸전의 라운드가 점수 없이 끝남 |
| grenade / grenade_2 | Grenade! / Grenade, move! | 위험한 수류탄이 발밑에 머묾 |

자주 나오는 말은 뜻이 같은 다른 표현이 `_2`로 하나 더 있고 번갈아 쓴다(`announcer.gd`의 TAKES, 대사는
`make_voice.py`의 BATCHES).
