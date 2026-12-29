extends "res://game/bots/combat_bot.gd"
## 봇 난이도를 재는 자: 보통 실력의 사람을 흉내 낸 상대(bot_lab.gd의 --human).
## 걷기와 판단은 봇과 같이 쓰지만 손은 봇의 조준(bot_aim.gd)과 다른 모델이다. 사람의 조준 연구에서
## 알려진 대로, 한 번에 크게 옮긴 뒤(걸리는 시간은 피츠의 법칙) 눈으로 보고 다시 고치기를 되풀이한다.

## 봇과 함께 쓰는 부분(둘러보기, 던지기)의 값. 봇의 난이도를 고쳐도 자는 그대로이도록 여기에 적어 둔다.
const STEADY := {
	"lag": 0.19, "lead": 0.55, "turn": 5.5, "spring": 10.0, "damping": 0.7,
	"error_start": 0.105, "error_min": 0.033, "settle": 1.7,
}
## 어른 게이머의 단순 반응 0.25초에 알아보고 정하는 시간을 더한 값.
const REACTION := 0.36


func _init(p_seed: int = 1, start_yaw: float = 0.0) -> void:
	super(p_seed, start_yaw)
	difficulty = "human"
	for key: String in STEADY:
		skill.set(key, STEADY[key])
	skill.reaction = REACTION
	skill.recoil = 0.6
	skill.slop = 1.5
	skill.dodge = 0.6
	skill.cover = 0.5
	skill.hearing = 0.8
	skill.head = 0.1
	skill.throws = 0.5
	aim = HumanAim.new(_rng, skill, start_yaw)


class HumanAim:
	extends "res://game/bots/bot_aim.gd"
	## 피츠의 법칙: 시간 = BASE + SLOPE * log2(1 + 2 * 거리 / 너비).
	const BASE := 0.08
	const SLOPE := 0.08
	## 큰 움직임의 끝이 어긋나는 정도(움직인 각도에 대한 비율)와, 다시 고치기까지의 시간(초).
	const SCATTER := 0.09
	const FEEDBACK := 0.11
	## 움직이는 표적을 따라가는 손의 속도(표적의 속도에 대한 비율)와 눈의 늦음(초).
	const PURSUIT := 0.85
	const EYE_DELAY := 0.1

	var _from := Vector2.ZERO
	var _move := Vector2.ZERO
	var _time := 0.0
	var _span := 0.0
	var _pause := 0.0
	var _seen := Vector2.INF
	var _pursuit := Vector2.ZERO

	func track(eye: Vector3, point: Vector3, velocity: Vector3, calm: float, delta: float) -> void:
		_remember(point)
		var delay := mini(roundi(EYE_DELAY / delta), _trail.size() - 1)
		var seen := _trail[posmod(_trail_at - 1 - delay, _trail.size())]
		var wanted := angles(eye, seen + velocity * EYE_DELAY * 0.6)
		if _seen != Vector2.INF:
			var rate := Vector2(angle_difference(_seen.x, wanted.x), wanted.y - _seen.y) / delta
			_pursuit = _pursuit.lerp(rate.limit_length(3.0) * PURSUIT, 0.12)
		_seen = wanted
		yaw += _pursuit.x * delta
		pitch += _pursuit.y * delta
		var width := 0.5 / maxf(eye.distance_to(point), 1.0)
		_pause -= delta
		if _span > 0.0:
			_time += delta
			var ease := smoothstep(0.0, 1.0, minf(_time / _span, 1.0))
			var step := _move * ease - _from
			_from += step
			yaw += step.x
			pitch += step.y
			if _time >= _span:
				_span = 0.0
				_pause = FEEDBACK * _rng.randf_range(0.7, 1.4)
		elif _pause <= 0.0:
			var off := Vector2(angle_difference(yaw, wanted.x), wanted.y - pitch)
			if off.length() > width * 0.3:
				var loose := SCATTER * lerpf(1.5, 1.0, calm)
				_move = off * (1.0 + _rng.randfn(0.0, loose)) \
					+ off.orthogonal() * _rng.randfn(0.0, loose)
				_span = BASE + SLOPE * log(1.0 + 2.0 * off.length() / width) / log(2.0)
				_time = 0.0
				_from = Vector2.ZERO
		yaw = wrapf(yaw, -PI, PI)
		pitch = clampf(pitch, -PITCH_LIMIT, PITCH_LIMIT)
		var real := angles(eye, point)
		off_target = absf(angle_difference(yaw, real.x)) * cos(pitch) + absf(pitch - real.y) * 0.7

	func reset(start_yaw := INF, switched := false) -> void:
		super(start_yaw, switched)
		_span = 0.0
		_pause = 0.0
		_seen = Vector2.INF
		_pursuit = Vector2.ZERO
