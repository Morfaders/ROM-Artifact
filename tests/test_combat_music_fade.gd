extends SceneTree

## Fondu audio fin de combat -> musique du lieu.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")

const TEST_SETTINGS := "user://test_combat_music_fade_settings.cfg"
const TEST_SAVE := "user://test_combat_music_fade_save.json"
const REAL_SETTINGS := "user://settings.cfg"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _mm: Node = null
var _gs: Node = null
var _saved_settings_path: String = ""
var _saved_save_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_mm = root.get_node_or_null("/root/MusicManager")
	_gs = root.get_node_or_null("/root/GameState")
	if _mm == null:
		_fail("MusicManager autoload")
		_finish()
		return
	_ok("MusicManager autoload")

	var real_settings_before: Dictionary = _file_snapshot(REAL_SETTINGS)
	var real_save_before: Dictionary = _file_snapshot(REAL_SAVE)

	_saved_settings_path = str(_mm.get("settings_path"))
	_mm.set("settings_path", TEST_SETTINGS)
	if _gs != null:
		_saved_save_path = str(_gs.get("save_path"))
		_gs.set("save_path", TEST_SAVE)

	_mm.call("set_muted", false)
	_mm.call("start_music_for_current_step")
	await process_frame
	await process_frame

	await _check_start_then_combat()
	await _check_fade_progress()
	await _check_mute_during_fade()
	await _check_interrupt_by_new_combat()
	await _check_overlay_continue_fade()

	_mm.call("stop_combat_music")
	_restore_paths()
	_check_real_files_untouched(real_settings_before, real_save_before)
	_finish()


func _check_start_then_combat() -> void:
	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer
	var combat_player: AudioStreamPlayer = _mm.get("_combat_player") as AudioStreamPlayer
	if player != null and player.playing:
		_ok("location music started")
	else:
		_fail("location music started")

	_mm.call("play_combat_music")
	await process_frame
	if player != null and player.stream_paused:
		_ok("play_combat_music pauses location")
	else:
		_fail("play_combat_music pauses location")
	if combat_player != null and combat_player.playing:
		_ok("play_combat_music starts combat player")
	else:
		_fail("play_combat_music starts combat player")


func _check_fade_progress() -> void:
	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer
	var combat_player: AudioStreamPlayer = _mm.get("_combat_player") as AudioStreamPlayer
	var combat_full_db: float = float(_mm.get("COMBAT_MUSIC_VOLUME_DB"))

	_mm.call("stop_combat_music_with_fade", 0.35, 0.45)

	if bool(_mm.get("_combat_fading_out")):
		_ok("fade starts: _combat_fading_out")
	else:
		_fail("fade starts: _combat_fading_out")
	if combat_player != null and combat_player.playing:
		_ok("fade starts: combat still playing")
	else:
		_fail("fade starts: combat still playing")
	if player != null and not player.stream_paused:
		_ok("fade starts: location unpaused")
	else:
		_fail("fade starts: location unpaused")
	if player != null and player.volume_db <= -40.0:
		_ok("fade starts: location silent (%.2f dB)" % player.volume_db)
	else:
		_fail("fade starts: location silent (got %s)" % (player.volume_db if player else "null"))

	await _wait_sec(0.20)
	var combat_db_mid: float = combat_player.volume_db if combat_player != null else 0.0
	if combat_player != null and combat_db_mid < combat_full_db - 0.05:
		_ok("mid fade: combat volume down (%.2f dB)" % combat_db_mid)
	else:
		_fail("mid fade: combat volume down (got %.2f, full %.2f)" % [combat_db_mid, combat_full_db])
	var loc_mid: float = player.volume_db if player != null else -80.0
	var loc_linear_mid: float = float(_mm.get("_location_fade_linear"))
	if loc_linear_mid > 0.0 or loc_mid > -79.0:
		_ok("mid fade: location rising (linear=%.4f, %.2f dB)" % [loc_linear_mid, loc_mid])
	else:
		_fail("mid fade: location rising (linear=%.4f, %.2f dB)" % [loc_linear_mid, loc_mid])

	await _wait_sec(0.50)
	if not bool(_mm.get("_combat_fading_out")):
		_ok("end fade: _combat_fading_out false")
	else:
		_fail("end fade: _combat_fading_out false")
	if combat_player != null and not combat_player.playing:
		_ok("end fade: combat stopped")
	else:
		_fail("end fade: combat stopped")
	if player != null and player.playing and not player.stream_paused:
		_ok("end fade: location playing")
	else:
		_fail("end fade: location playing")
	if player != null and absf(player.volume_db) < 0.05:
		_ok("end fade: location volume ~ 0 dB")
	else:
		_fail("end fade: location volume ~ 0 dB (got %s)" % (player.volume_db if player else "null"))


func _check_mute_during_fade() -> void:
	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer
	var combat_player: AudioStreamPlayer = _mm.get("_combat_player") as AudioStreamPlayer

	_mm.call("play_combat_music")
	await process_frame
	_mm.call("stop_combat_music_with_fade", 0.35, 0.45)
	await _wait_sec(0.10)

	_mm.call("set_muted", true)
	if player != null and player.volume_db <= -79.0 and combat_player != null and combat_player.volume_db <= -79.0:
		_ok("mute during fade: both players -80 dB")
	else:
		_fail(
			"mute during fade: both players -80 dB (loc=%s combat=%s)"
			% [player.volume_db if player else "null", combat_player.volume_db if combat_player else "null"]
		)

	await _wait_sec(0.10)
	if player != null and player.volume_db <= -79.0 and combat_player != null and combat_player.volume_db <= -79.0:
		_ok("mute during fade: stays -80 while tween advances")
	else:
		_fail(
			"mute during fade: stays -80 (loc=%s combat=%s)"
			% [player.volume_db if player else "null", combat_player.volume_db if combat_player else "null"]
		)

	_mm.call("set_muted", false)
	var loc_linear: float = float(_mm.get("_location_fade_linear"))
	var combat_linear: float = float(_mm.get("_combat_fade_linear"))
	var loc_ok: bool = false
	var combat_ok: bool = false
	if player != null:
		if loc_linear <= 0.0001:
			loc_ok = player.volume_db <= -79.0
		else:
			loc_ok = absf(player.volume_db - linear_to_db(loc_linear)) < 0.15
	if combat_player != null:
		if combat_linear <= 0.0001:
			combat_ok = combat_player.volume_db <= -79.0
		else:
			var expected: float = float(_mm.get("COMBAT_MUSIC_VOLUME_DB")) + linear_to_db(combat_linear)
			combat_ok = absf(combat_player.volume_db - expected) < 0.15
	if loc_ok and combat_ok:
		_ok("unmute restores current fade levels")
	else:
		_fail(
			"unmute restores current fade levels (loc=%s lin=%.4f combat=%s lin=%.4f)"
			% [
				player.volume_db if player else "null",
				loc_linear,
				combat_player.volume_db if combat_player else "null",
				combat_linear,
			]
		)

	await _wait_sec(0.50)
	_mm.call("stop_combat_music")


func _check_interrupt_by_new_combat() -> void:
	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer
	var combat_player: AudioStreamPlayer = _mm.get("_combat_player") as AudioStreamPlayer
	var combat_full_db: float = float(_mm.get("COMBAT_MUSIC_VOLUME_DB"))

	_mm.call("play_combat_music")
	await process_frame
	_mm.call("stop_combat_music_with_fade", 0.35, 0.45)
	await _wait_sec(0.10)

	_mm.call("play_combat_music")
	await process_frame

	if not bool(_mm.get("_combat_fading_out")):
		_ok("interrupt: _combat_fading_out false")
	else:
		_fail("interrupt: _combat_fading_out false")
	if _mm.get("_fade_tween") == null:
		_ok("interrupt: fade tween cleared")
	else:
		_fail("interrupt: fade tween cleared")
	if combat_player != null and combat_player.playing:
		_ok("interrupt: combat playing")
	else:
		_fail("interrupt: combat playing")
	if combat_player != null and absf(combat_player.volume_db - combat_full_db) < 0.05:
		_ok("interrupt: combat at COMBAT_MUSIC_VOLUME_DB")
	else:
		_fail("interrupt: combat at COMBAT_MUSIC_VOLUME_DB (got %s)" % (combat_player.volume_db if combat_player else "null"))
	if player != null and player.stream_paused:
		_ok("interrupt: location paused")
	else:
		_fail("interrupt: location paused")

	_mm.call("stop_combat_music")


func _check_overlay_continue_fade() -> void:
	var overlay: Control = CombatOverlayScript.new() as Control
	if overlay == null:
		_fail("instantiate CombatOverlay")
		return
	_ok("instantiate CombatOverlay")
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set("playback_speed", 1000.0)

	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"rounds": [],
		"combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 10, "max_hp": 100, "fled": false, "alive": true},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 0, "max_hp": 80, "fled": false, "alive": false},
		],
		"initial_combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 100, "max_hp": 100, "portrait_path": ""},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 80, "max_hp": 80, "portrait_path": ""},
		],
	}
	overlay.call("start_combat", result)
	overlay.set("_cancel_auto", true)
	await process_frame
	await process_frame

	var combat_player: AudioStreamPlayer = _mm.get("_combat_player") as AudioStreamPlayer
	if combat_player != null and combat_player.playing:
		_ok("overlay start_combat plays combat music")
	else:
		_fail("overlay start_combat plays combat music")

	overlay.call("_on_continue_pressed")
	await process_frame
	await process_frame

	if not is_instance_valid(overlay):
		_ok("continue frees overlay")
	else:
		_fail("continue frees overlay")
	if bool(_mm.get("_combat_fading_out")):
		_ok("overlay continue starts fade after queue_free")
	else:
		_fail("overlay continue starts fade after queue_free")
	if combat_player != null and combat_player.playing:
		_ok("overlay continue: combat still fading, not cut")
	else:
		_fail("overlay continue: combat still fading, not cut")

	await _wait_sec(2.0)
	_mm.call("stop_combat_music")


func _wait_sec(sec: float) -> void:
	await create_timer(sec).timeout


func _restore_paths() -> void:
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
	if _gs != null:
		_gs.set("save_path", _saved_save_path if _saved_save_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))


func _finish() -> void:
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _file_snapshot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "mtime": -1.0}
	return {
		"exists": true,
		"mtime": FileAccess.get_modified_time(path),
	}


func _check_real_files_untouched(settings_before: Dictionary, save_before: Dictionary) -> void:
	var settings_after: Dictionary = _file_snapshot(REAL_SETTINGS)
	var save_after: Dictionary = _file_snapshot(REAL_SAVE)

	if settings_before["exists"] == settings_after["exists"] and settings_before["mtime"] == settings_after["mtime"]:
		_ok("real user://settings.cfg untouched")
	else:
		_fail("real user://settings.cfg untouched")

	if save_before["exists"] == save_after["exists"] and save_before["mtime"] == save_after["mtime"]:
		_ok("real user://save.json untouched")
	else:
		_fail("real user://save.json untouched")
