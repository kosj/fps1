extends Node
## 브라우저가 실제로 내는 소리를 재는 첫 장면(tools/audio/web_capture.sh가 게임 대신 이것을 띄운다).
## 상황은 데스크톱과 같다(capture_scenes.gd). 녹음은 페이지 쪽(web_capture.mjs)이 하고, 여기서는 상황이
## 시작하고 끝나는 때만 알린다. 주소의 parts=fight,crowd로 일부만 돌린다.

const Mixer := preload("res://game/audio/mixer.gd")
const Scenes := preload("res://tools/audio/capture_scenes.gd")


func _ready() -> void:
	Mixer.set_small_speakers(false)
	# 그림은 그리지 않는다. 화면 카드가 없는 기계에서는 그리는 데 프레임마다 0.1초가 넘게 걸려 소리가 밀린다.
	RenderingServer.render_loop_enabled = false
	# 브라우저가 녹음기를 다 붙일 때까지.
	await get_tree().create_timer(3.0).timeout
	var scenes := Scenes.new()
	scenes.begin = _mark.bind("begin")
	scenes.finish = _mark.bind("finish")
	scenes.clock = func() -> float:
		return float(JavaScriptBridge.eval("window.captureClock ? window.captureClock() : 0", true))
	add_child(scenes)
	var asked := str(JavaScriptBridge.eval(
		"new URLSearchParams(location.search).get('parts') || ''", true))
	await scenes.run(Array(asked.split(",", false)))
	JavaScriptBridge.eval("window.captureFacts = %s" % JSON.stringify(scenes.facts), true)
	_mark("", "done")


func _mark(title: String, kind: String) -> void:
	JavaScriptBridge.eval("window.captureMark && window.captureMark('%s', '%s')" % [kind, title], true)
