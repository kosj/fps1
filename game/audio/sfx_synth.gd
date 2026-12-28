extends RefCounted
## 코드로 합성하는 소리. 섬광탄 뒤의 귀울림(순음이 맞는 소리)만 남아 있다.

const MIX_RATE := 22050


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
