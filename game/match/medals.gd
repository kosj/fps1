extends RefCounted
## 메달: 화면 주인이 킬을 낼 때 붙는 이름 있는 보너스(Call of Duty의 메달을 따랐다).
## - 짧은 시간(CHAIN_TIME) 안에 연달아 2·3·4·5·6명 이상: DOUBLE / TRIPLE / FURY / FRENZY / SUPER KILL.
## - 죽지 않고 3·5·10·15·20·25명: BERSERKER / BLOODTHIRSTY / MERCILESS / RUTHLESS / RELENTLESS / BRUTAL.
## - FIRST BLOOD: 그 판의 첫 킬(판이 시작하는 것을 본 경우만. 중간에 들어오면 없다).
## - REVENGE: 나를 마지막으로 죽인 적. AVENGER: 방금(AVENGE_TIME) 우리 편을 죽인 적.
## - COMEBACK: 킬 없이 COMEBACK_DEATHS번 이상 죽은 뒤의 첫 킬.
## - KINGSLAYER: 상대 팀에서 점수가 가장 높은 적.
## - LONGSHOT: 총으로 LONGSHOT_DISTANCE m 넘게 떨어진 적(서버가 알려 주는 마지막 킬의 거리로 정한다).
## 나머지는 킬 알림만 보고 정하므로 서버는 모른다. 로컬 대전과 접속 경기에서 똑같이 동작한다.

const CHAIN_TIME := 4.0
const AVENGE_TIME := 5.0
const COMEBACK_DEATHS := 3
## 맵이 가로세로 50~80 m라 30 m면 맵 절반 가까이 떨어진 거리다.
const LONGSHOT_DISTANCE := 30
## 연달아 죽인 수 -> 메달. 6명이 넘어도 SUPER KILL.
const MULTI := ["", "", "DOUBLE KILL", "TRIPLE KILL", "FURY KILL", "FRENZY KILL", "SUPER KILL"]
const STREAKS := {
	3: "BERSERKER", 5: "BLOODTHIRSTY", 10: "MERCILESS", 15: "RUTHLESS", 20: "RELENTLESS",
	25: "BRUTAL",
}
const XP := {
	"DOUBLE KILL": 50, "TRIPLE KILL": 75, "FURY KILL": 100, "FRENZY KILL": 150,
	"SUPER KILL": 200, "BERSERKER": 50, "BLOODTHIRSTY": 100, "MERCILESS": 150, "RUTHLESS": 200,
	"RELENTLESS": 250, "BRUTAL": 300, "FIRST BLOOD": 50, "REVENGE": 50, "AVENGER": 50,
	"COMEBACK": 75, "KINGSLAYER": 100, "LONGSHOT": 50,
}

## 이번 판에 받은 메달 수(자동 검사 보고).
var earned := 0

var _first_blood_open := false
var _chain := 0
var _last_kill_time := -1000.0
var _streak := 0
var _deaths_in_row := 0
var _last_killer := -1
## 우리 편을 죽인 적 id -> 시각.
var _team_killers := {}


## 새 판이 시작하는 것을 봤을 때. 첫 킬 메달이 열린다.
func reset() -> void:
	_first_blood_open = true
	_chain = 0
	_last_kill_time = -1000.0
	_streak = 0
	_deaths_in_row = 0
	_last_killer = -1
	_team_killers.clear()


## 킬 하나를 본다. 화면 주인이 낸 킬이면 받은 메달 이름들을 돌려준다.
## killer_team은 죽인 쪽 팀, leader는 죽은 쪽 팀의 점수 1등 id(없으면 -1), now는 초.
func on_kill(
	killer: int, victim: int, killer_team: int, own_id: int, own_team: int, leader: int,
	now: float
) -> Array:
	var suicide := killer == victim
	if victim == own_id:
		_streak = 0
		_chain = 0
		_deaths_in_row += 1
		if not suicide:
			_last_killer = killer
	elif not suicide and killer_team != own_team:
		_team_killers[killer] = now
	if suicide or killer != own_id:
		_first_blood_open = _first_blood_open and suicide
		return []
	var got: Array = []
	if _first_blood_open:
		got.append("FIRST BLOOD")
	_first_blood_open = false
	_chain = _chain + 1 if now - _last_kill_time <= CHAIN_TIME else 1
	_last_kill_time = now
	if _chain >= 2:
		got.append(MULTI[mini(_chain, MULTI.size() - 1)])
	if victim == _last_killer:
		got.append("REVENGE")
		_last_killer = -1
	elif now - float(_team_killers.get(victim, -1000.0)) <= AVENGE_TIME:
		got.append("AVENGER")
	_team_killers.erase(victim)
	if _deaths_in_row >= COMEBACK_DEATHS:
		got.append("COMEBACK")
	_deaths_in_row = 0
	if victim == leader:
		got.append("KINGSLAYER")
	_streak += 1
	if STREAKS.has(_streak):
		got.append(STREAKS[_streak])
	earned += got.size()
	return got


## 내 킬의 자세한 사정(서버의 Authority.death_info: 원인과 거리). 총으로 멀리서 죽였으면 LONGSHOT.
func on_kill_detail(cause: String, distance: int) -> Array:
	if cause != "gun" or distance < LONGSHOT_DISTANCE:
		return []
	earned += 1
	return ["LONGSHOT"]


static func xp_for(medal: String) -> int:
	return int(XP.get(medal, 0))
