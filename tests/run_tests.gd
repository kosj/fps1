extends SceneTree
## 헤드리스 테스트 러너.
## 실행: godot --headless --script res://tests/run_tests.gd
## 각 스위트의 test_ 로 시작하는 메서드를 호출한다. 빈 문자열이면 통과, 아니면 실패 메시지.

const SUITES := {
	"move_math": preload("res://tests/test_move_math.gd"),
	"weapon_state": preload("res://tests/test_weapon_state.gd"),
	"core": preload("res://tests/test_core.gd"),
	"net": preload("res://tests/test_net.gd"),
	"bot": preload("res://tests/test_bot.gd"),
	"bot_weapons": preload("res://tests/test_bot_weapons.gd"),
	"bot_loadout": preload("res://tests/test_bot_loadout.gd"),
	"rounds": preload("res://tests/test_rounds.gd"),
	"bomb": preload("res://tests/test_bomb.gd"),
	"progress": preload("res://tests/test_progress.gd"),
	"weapons": preload("res://tests/test_weapons.gd"),
	"trigger": preload("res://tests/test_trigger.gd"),
	"domination": preload("res://tests/test_domination.gd"),
	"touch": preload("res://tests/test_touch.gd"),
	"controls": preload("res://tests/test_controls.gd"),
	"ui": preload("res://tests/test_ui.gd"),
	"screens": preload("res://tests/test_screens.gd"),
	"practice": preload("res://tests/test_practice.gd"),
	"readability": preload("res://tests/test_readability.gd"),
	"nav": preload("res://tests/test_nav.gd"),
	"rules": preload("res://tests/test_rules.gd"),
	"minimap": preload("res://tests/test_minimap.gd"),
	"killstreaks": preload("res://tests/test_killstreaks.gd"),
	"kit": preload("res://tests/test_kit.gd"),
	"dog_tags": preload("res://tests/test_dog_tags.gd"),
	"hardpoint": preload("res://tests/test_hardpoint.gd"),
	"scores": preload("res://tests/test_scores.gd"),
	"death": preload("res://tests/test_death.gd"),
	"spectate": preload("res://tests/test_spectate.gd"),
	"attachments": preload("res://tests/test_attachments.gd"),
	"grenades": preload("res://tests/test_grenades.gd"),
	"sounds": preload("res://tests/test_sounds.gd"),
	"reload_sounds": preload("res://tests/test_reload_sounds.gd"),
	"voice_pool": preload("res://tests/test_voice_pool.gd"),
	"audio_gate": preload("res://tests/test_audio_gate.gd"),
	"din": preload("res://tests/test_din.gd"),
	"callouts": preload("res://tests/test_callouts.gd"),
	"casings": preload("res://tests/test_casings.gd"),
	"recoil": preload("res://tests/test_recoil.gd"),
	"gun_poses": preload("res://tests/test_gun_poses.gd"),
	"soldier_voice": preload("res://tests/test_soldier_voice.gd"),
	"audio": preload("res://tests/test_audio.gd"),
	"custom": preload("res://tests/test_custom.gd"),
	"match_flow": preload("res://tests/test_match_flow.gd"),
	"next_match": preload("res://tests/test_next_match.gd"),
	"wire": preload("res://tests/test_wire.gd"),
	"server_door": preload("res://tests/test_server_door.gd"),
	"calls": preload("res://tests/test_calls.gd"),
	"status_desk": preload("res://tests/test_status_desk.gd"),
	"seats": preload("res://tests/test_seats.gd"),
	"shape_batch": preload("res://tests/test_shape_batch.gd"),
	"map_merge": preload("res://tests/test_map_merge.gd"),
	"sight": preload("res://tests/test_sight.gd"),
	"gun_hold": preload("res://tests/test_gun_hold.gd"),
	"content_print": preload("res://tests/test_content_print.gd"),
	"peer_link": preload("res://tests/test_peer_link.gd"),
	"governor": preload("res://tests/test_governor.gd"),
	"server_load": preload("res://tests/test_server_load.gd"),
	"hits": preload("res://tests/test_hits.gd"),
	"hit_cue": preload("res://tests/test_hit_cue.gd"),
	"prediction": preload("res://tests/test_prediction.gd"),
	"look": preload("res://tests/test_look.gd"),
	"layout": preload("res://tests/test_layout.gd"),
	"covers": preload("res://tests/test_covers.gd"),
	"spawns": preload("res://tests/test_spawns.gd"),
	"gun_motion": preload("res://tests/test_gun_motion.gd"),
	"fx": preload("res://tests/test_fx.gd"),
	"soldier": preload("res://tests/test_soldier.gd"),
	"falls": preload("res://tests/test_falls.gd"),
	"gait": preload("res://tests/test_gait.gd"),
}



## 스크립트 오류를 센다. 반환 형식이 String인 함수는 오류가 나도 빈 문자열을 돌려주어 통과처럼 보인다.
class ErrorCounter:
	extends Logger
	var script_errors := 0

	func _log_error(
		_function: String, _file: String, _line: int, _code: String, _rationale: String,
		_notify: bool, error_type: int, _traces: Array[ScriptBacktrace]
	) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			script_errors += 1


func _init() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	for suite_name: String in SUITES:
		var suite: RefCounted = SUITES[suite_name].new()
		for method: Dictionary in suite.get_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			var errors_before := errors.script_errors
			var result: Variant = suite.call(method_name)
			var message := str(result) if result is String else "no result"
			if errors.script_errors > errors_before:
				message = "script error (see above)"
			if message.is_empty():
				passed += 1
			else:
				failed += 1
				printerr("FAIL %s.%s: %s" % [suite_name, method_name, message])
	print("tests: %d passed, %d failed" % [passed, failed])
	if passed == 0 and failed == 0:
		printerr("no tests were found")
		quit(1)
		return
	quit(1 if failed > 0 else 0)
