extends RefCounted
## 기기가 벅찰 때 3D 해상도를 낮추는 규칙(game/core/frame_governor.gd). 기기를 흉내 내어 몇 분을 돌려 본다.

const FrameGovernor := preload("res://game/core/frame_governor.gd")
const BUDGET := 1000.0 / 60.0 * 1.25
const LOWEST := 0.5


## 점을 칠하는 데 fill ms(배율 1일 때), 그 밖에 base ms가 드는 기기. 60Hz 화면이라 그보다 빨라지지는 않는다.
func _device(judge: FrameGovernor.Judge, base: float, fill: float, windows: int) -> Array:
	var scales: Array = []
	for index in windows:
		judge.look(maxf(base + fill * judge.scale * judge.scale, 16.7), BUDGET, LOWEST)
		scales.append(judge.scale)
	return scales


func test_a_weak_gpu_gets_fewer_pixels() -> String:
	var judge := FrameGovernor.Judge.new()
	var scales := _device(judge, 6.0, 24.0, 60)
	var frame: float = 6.0 + 24.0 * scales[30] * scales[30]
	if frame > BUDGET:
		return "a minute later a frame still takes %.1f ms at scale %.2f" % [frame, scales[30]]
	return "" if scales[30] > 0.6 else "went down to %.2f, further than needed" % scales[30]


func test_a_weak_cpu_keeps_its_pixels() -> String:
	# 봇 계산에 40ms가 드는 기기는 해상도를 낮춰도 그대로다. 흐린 화면만 남기지 않는다.
	var judge := FrameGovernor.Judge.new()
	var scales := _device(judge, 40.0, 1.0, 120)
	var blurry := scales.filter(func(scale: float) -> bool: return scale < 0.99).size()
	return "" if blurry <= 12 and scales[-1] > 0.99 else "blurry for %d of 120 looks" % blurry


func test_a_fast_device_is_left_alone() -> String:
	var scales := _device(FrameGovernor.Judge.new(), 5.0, 6.0, 60)
	return "" if scales.min() == 1.0 else "went down to %.2f" % scales.min()


func test_pixels_come_back_when_the_scene_gets_lighter() -> String:
	var judge := FrameGovernor.Judge.new()
	_device(judge, 6.0, 24.0, 20)
	var low := judge.scale
	_device(judge, 6.0, 8.0, 60)
	return "" if low < 1.0 and judge.scale == 1.0 else "from %.2f to %.2f" % [low, judge.scale]


func test_it_does_not_flicker_between_two_scales() -> String:
	# 올리면 느려지고 내리면 넉넉한 기기에서 10분 동안 바뀌는 횟수.
	var scales := _device(FrameGovernor.Judge.new(), 6.0, 20.0, 300)
	var changes := 0
	for index in range(1, scales.size()):
		changes += int(scales[index] != scales[index - 1])
	return "" if changes <= 16 else "changed %d times in 10 minutes" % changes


func test_one_long_frame_is_not_a_slow_device() -> String:
	var frames := PackedFloat32Array()
	for index in 120:
		frames.append(120.0 if index % 24 == 0 else 16.7)
	return "" if FrameGovernor.slow_frame(frames) < BUDGET else "hitches count as a slow device"
