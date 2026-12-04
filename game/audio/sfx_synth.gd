extends RefCounted
## 임시 효과음을 코드로 합성한다.
## ElevenLabs로 만든 사운드가 들어오기 전까지 타격감과 타이밍 조정에 쓴다. 바이너리 에셋이 필요 없다.

const MIX_RATE := 22050

static var _suppressed: AudioStreamWAV


## 총성: 날카로운 초기 노이즈 + 저역 몸통 + 짧은 저주파 타격.
static func gunshot() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var count := int(MIX_RATE * 0.22)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.3)
		var crack := noise * exp(-t * 90.0) * 0.8
		var body := low * exp(-t * 22.0) * 0.9
		var thump := sin(TAU * 70.0 * t) * exp(-t * 30.0) * 0.7
		samples[i] = crack + body + thump
	return _to_stream(samples)


## 소음기 총성: 큰 폭음 없이 짧고 둔한 "퓻"(걸러진 바람 소리 + 낮은 둔탁음)과 노리쇠 금속음.
## 무기를 바꿀 때마다 부르므로 한 번만 만든다.
static func suppressed_shot() -> AudioStreamWAV:
	if _suppressed != null:
		return _suppressed
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var count := int(MIX_RATE * 0.16)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var band := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.22)
		band = lerpf(band, low, 0.35)
		var puff := (low - band * 0.7) * exp(-t * 60.0) * 1.3
		var thud := sin(TAU * 110.0 * t) * exp(-t * 50.0) * 0.4
		var bolt := t - 0.03
		var clack := 0.0
		if bolt > 0.0:
			clack = (sin(TAU * 2300.0 * bolt) * 0.5 + noise * 0.5) * exp(-bolt * 180.0) * 0.22
		samples[i] = puff + thud + clack
	_suppressed = _to_stream(samples)
	return _suppressed


## 짧은 감쇠 사인음. 히트마커와 처치 확인음에 쓴다.
static func tone(frequency: float, duration: float, decay: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var attack := minf(t * 400.0, 1.0)
		samples[i] = sin(TAU * frequency * t) * exp(-t * decay) * attack * 0.6
	return _to_stream(samples)


## 근접 공격의 휘두르는 소리: 높아졌다 낮아지는 잡음.
static func whoosh() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var count := int(MIX_RATE * 0.28)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var band := 0.0
	for i in count:
		var t := float(i) / count
		# 필터가 열렸다 닫힌다: 바람을 가르는 소리.
		var open := sin(PI * t)
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.05 + 0.35 * open)
		band = lerpf(band, low, 0.5)
		samples[i] = (low - band * 0.6) * open * open * 1.6
	return _to_stream(samples)


## 섬광탄을 맞은 뒤의 귀울림: 사인음 두 개가 살짝 어긋나 맥놀이를 만든다.
## 먹먹해진 소리(저역 통과)를 지나도 들리도록 너무 높지 않게 둔다.
static func ringing(duration: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var fade := minf(t * 30.0, 1.0) * pow(1.0 - float(i) / count, 1.6)
		samples[i] = (sin(TAU * 1180.0 * t) + sin(TAU * 1186.0 * t)) * 0.22 * fade
	return _to_stream(samples)


## 두 음이 이어지는 처치 확인음.
static func kill_confirm() -> AudioStreamWAV:
	var count := int(MIX_RATE * 0.22)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var frequency := 1100.0 if t < 0.07 else 1650.0
		var local := t if t < 0.07 else t - 0.07
		samples[i] = sin(TAU * frequency * t) * exp(-local * 22.0) * 0.55
	return _to_stream(samples)


## 금속성 딸깍 소리. 빈 탄창과 재장전에 쓴다.
static func click(brightness: float, duration: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, brightness)
		var ring := sin(TAU * 2400.0 * t) * 0.3
		samples[i] = (low + ring) * exp(-t * 70.0) * 0.6
	return _to_stream(samples)


## 둔탁한 발소리.
static func footstep() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var count := int(MIX_RATE * 0.12)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.08)
		samples[i] = low * exp(-t * 35.0) * 1.6
	return _to_stream(samples)


## 레이더 탐지음: 높은 음이 짧게 미끄러져 내려가는 두 번의 삑. UAV가 적을 훑을 때.
static func radar_ping() -> AudioStreamWAV:
	var count := int(MIX_RATE * 0.36)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var local := fmod(t, 0.18)
		var frequency := lerpf(1500.0, 1050.0, minf(local / 0.12, 1.0))
		phase += TAU * frequency / MIX_RATE
		var attack := minf(local * 300.0, 1.0)
		var level := 0.5 if t < 0.18 else 0.3
		samples[i] = sin(phase) * exp(-local * 26.0) * attack * level
	return _to_stream(samples)


## 전파 방해: 끊기는 잡음. 상대 카운터 UAV가 미니맵을 막을 때.
static func static_burst() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var count := int(MIX_RATE * 0.6)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var band := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		band = lerpf(band, rng.randf_range(-1.0, 1.0), 0.45)
		var gate := 1.0 if fmod(t * 23.0, 1.0) < 0.65 else 0.25
		var fade := minf(t * 60.0, 1.0) * (1.0 - t / 0.6)
		samples[i] = band * gate * fade * 0.55
	return _to_stream(samples)


## 킬스트릭을 얻었을 때: 올라가는 세 음.
static func streak_ready() -> AudioStreamWAV:
	var count := int(MIX_RATE * 0.42)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes := [784.0, 988.0, 1319.0]
	for i in count:
		var t := float(i) / MIX_RATE
		var index := mini(int(t / 0.09), notes.size() - 1)
		var local := t - index * 0.09
		var tail := 3.0 if index == notes.size() - 1 else 20.0
		var value := sin(TAU * float(notes[index]) * t) + 0.3 * sin(TAU * float(notes[index]) * 2.0 * t)
		samples[i] = value * exp(-local * tail) * minf(local * 400.0, 1.0) * 0.38
	return _to_stream(samples)


## 제트기가 낮게 지나가는 소리: 거친 저역 굉음이 커졌다가 높은 쇳소리와 함께 멀어진다.
static func jet_flyby() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var duration := 3.2
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var mid := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.04)
		mid = lerpf(mid, noise, 0.35)
		# 1.4초쯤 머리 위를 지나며 가장 크고, 지나간 뒤 음이 내려간다(도플러 느낌).
		var near := exp(-pow((t - 1.4) / 0.55, 2.0))
		var whine := lerpf(2300.0, 1500.0, clampf((t - 1.0) / 1.0, 0.0, 1.0))
		phase += TAU * whine / MIX_RATE
		var level := 0.15 + near * 0.85
		var fade := minf(t * 3.0, 1.0) * minf((duration - t) * 2.0, 1.0)
		samples[i] = (low * 3.2 + mid * 0.5 * near + sin(phase) * 0.08 * near) * level * fade
	return _to_stream(samples)


## 경보음: 두 음이 번갈아 울린다. 상대 공습이 들어올 때.
static func alarm() -> AudioStreamWAV:
	var count := int(MIX_RATE * 0.9)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var frequency := 880.0 if fmod(t, 0.3) < 0.15 else 660.0
		var square := signf(sin(TAU * frequency * t)) * 0.5 + sin(TAU * frequency * t) * 0.5
		var fade := minf(t * 80.0, 1.0) * minf((0.9 - t) * 10.0, 1.0)
		samples[i] = square * fade * 0.28
	return _to_stream(samples)


## 군번줄을 주울 때: 얇은 금속판 두 장이 부딪히는 짧은 쨍 소리.
static func tag_pickup() -> AudioStreamWAV:
	var count := int(MIX_RATE * 0.32)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var partials := [[2730.0, 1.0], [4110.0, 0.6], [5960.0, 0.35]]
	for i in count:
		var t := float(i) / MIX_RATE
		var value := 0.0
		for hit: float in [0.0, 0.07]:
			var local := t - hit
			if local < 0.0:
				continue
			for partial: Array in partials:
				value += sin(TAU * float(partial[0]) * local) * float(partial[1]) * exp(-local * 18.0)
		samples[i] = value * 0.22 * minf(t * 900.0, 1.0)
	return _to_stream(samples)


static func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	return stream
