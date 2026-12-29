# 목소리

## 아나운서

VARCO Sound 음성 합성(varco_text_to_speech, 목소리 David)으로 여러 줄을 한 번에 읽힌 뒤, `tools/audio/make_voice.py`가
줄마다 자르고 다듬었다. 차분한 교신(BATCHES)은 높이의 가운데를 98 Hz로 맞추고 오르내림을 4분의 3으로 줄였다.
외치는 말(ACTED: 시작, 결과, 매치 포인트, 연장전, 남은 시간, 폭탄, 메달)은 감정을 넣어 읽힌 것이라 오르내림을 그대로
두고, 같은 사람으로 들리게 가운데만 100~220 Hz로 내렸다. 둘 다 무전기처럼 좁힌 대역과 가벼운 압축을 거쳐 음량이
-17 LUFS(모노 한 채널, 가장 큰 400 ms)다. 대사가 맞게 읽혔는지는 `--check`가 whisper로 받아써 확인한다(받아쓰기는
Fury를 fairy로 듣는다). 원본 ID는 `tools/audio/SOURCES.md`에 있다.

| 파일 | 대사 | 쓰는 때 |
|---|---|---|
| start_tdm | Weapons free! Eliminate the enemy! | 팀전 시작 |
| start_dom | Move out! Secure the objectives! | 점령전 시작 |
| start_kc | Take them down! Collect their tags! | 킬 컨펌드 시작 |
| start_hp | Go! Take the hardpoint! | 하드포인트 시작 |
| start_ffa | Free for all! Trust no one! | 개인전 시작 |
| start_gun | Gun game! New kill, new weapon! | 건 게임 시작 |
| start_bomb | One life each! Plant the bomb, or stop them! | 폭탄전 시작 |
| start_surv | Hold your ground! Survive! | 생존 시작 |
| victory | Victory! Outstanding work! | 이김 |
| defeat | Defeat. We'll take the next one. | 짐 |
| draw | A draw. Nobody wins this one. | 비김 |
| one_minute | Sixty seconds left! | 남은 시간 1분 |
| thirty_seconds | Thirty seconds, keep moving! | 남은 시간 30초 |
| ten_seconds | Ten seconds, hold on! | 남은 시간 10초 |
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
| overtime | Overtime! This is it! | 연장전 |
| match_point | Match point! Finish it! | 우리가 한 점(점령전·하드포인트는 10점) 남음 |
| enemy_match_point | Enemy match point! Hold them off! | 상대가 한 점 남음 |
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
| resupply_ready | Resupply ready. | 보급을 얻음 |
| carpet_ready | Carpet strike ready. | 융단 폭격을 얻음 |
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
| start_inf | The infection is spreading! Stay alive! | 감염 시작 |
| start_elim | One life each! Eliminate their team! | 섬멸전 시작 |
| outbreak | Infection started. | 첫 감염자가 정해짐 |
| infected | You are infected. | 내가 감염됨 |
| last_survivor | One survivor left. | 생존자가 한 명 남음 |
| round_won / round_lost | Round won. / Round lost. | 섬멸전의 라운드가 끝남 |
| round_next | Next round. | 섬멸전의 다음 라운드 |
| round_draw | Round draw. | 섬멸전의 라운드가 점수 없이 끝남 |
| grenade / grenade_2 | Grenade! / Grenade, move! | 위험한 수류탄이 발밑에 머묾 |
| bomb_planted / bomb_defused | Bomb planted! / Bomb defused! | 폭탄을 설치함 / 해체함 |
| attack / defend | Attack the objective! / Defend the objective! | 공격하는 편 / 막는 편의 라운드 시작 |
| medal_double_kill, _triple_kill, _fury_kill, _frenzy_kill, _super_kill | Double kill! 등 | 연달아 잡음(`medal_sound.gd`) |
| medal_first_blood, _revenge, _kingslayer | First blood! 등 | 그 이름의 메달 |
| medal_bloodthirsty, _merciless, _ruthless, _relentless, _brutal | Bloodthirsty! 등 | 죽지 않고 5, 10, 15, 20, 25명 |

자주 나오는 말은 뜻이 같은 다른 표현이 `_2`로 하나 더 있고 번갈아 쓴다(`announcer.gd`의 TAKES, 대사는
`make_voice.py`의 표).

## 싸우는 사람들 (`people/`)

세 사람(a, b, c)이 저마다 신음 셋, 비명 셋, 외치는 말 다섯을 낸다. 파일 이름은 `<사람>_<말>_<번호>.ogg`다. 신음과 비명은
사람을 녹음한 CC0 자료, 말은 VARCO Sound 음성 합성이고, `tools/audio/make_people.py`가 자르고 다듬은 뒤 사람 목소리의
범위(높이, 포먼트, 길이)인지 잰다. 원본은 `tools/audio/SOURCES.md`에 있다. 누가 언제 입을 여는지는
`game/audio/soldier_voice.gd`가 정한다. 신음과 비명은 누구나 내고, 말은 우리 편만 한다.

| 말 | 대사 | 쓰는 때 |
|---|---|---|
| hurt 1~3 | (신음) | 맞음. 나도 작게 낸다 |
| death 1~3 | (비명) | 쓰러짐. 머리에 맞으면 내지 않는다 |
| reload 1~2 | Reloading! / Cover me, reloading! | 우리 편이 장전을 시작함 |
| grenade_1 | Grenade out! | 우리 편이 수류탄의 핀을 뽑음 |
| down 1~2 | Enemy down! / Got him! | 우리 편이 적을 쓰러뜨림 |
