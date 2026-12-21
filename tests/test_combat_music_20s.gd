extends SceneTree

## Musique de combat : COMBAT_MUSIC_PATH charge un AudioStreamMP3 ~56,8 s et boucle.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const EXPECTED_PATH := "res://assets/audio/music/combat_piano_heartbeat.mp3"
const REAL_SETTINGS := "user://settings.cfg"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _mm: Node = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_mm = root.get_node_or_null("/root/MusicManager")
	if _mm == null:
		_fail("MusicManager autoload")
		_finish()
		return
	_ok("MusicManager autoload")

	var real_settings_before: Dictionary = _file_snapshot(REAL_SETTINGS)
	var real_save_before: Dictionary = _file_snapshot(REAL_SAVE)

	var path: String = str(_mm.get("COMBAT_MUSIC_PATH"))
	if path == EXPECTED_PATH:
		_ok("COMBAT_MUSIC_PATH == 20s track")
	else:
		_fail("COMBAT_MUSIC_PATH == 20s track (got '%s')" % path)

	if ResourceLoader.exists(EXPECTED_PATH):
		_ok("20s combat music exists")
	else:
		_fail("20s combat music exists")
		_check_real_files_untouched(real_settings_before, real_save_before)
		_finish()
		return

	var stream: Resource = load(EXPECTED_PATH)
	if stream != null and stream is AudioStreamMP3:
		_ok("COMBAT_MUSIC_PATH loads AudioStreamMP3")
	else:
		_fail("COMBAT_MUSIC_PATH loads AudioStreamMP3")
		_check_real_files_untouched(real_settings_before, real_save_before)
		_finish()
		return

	var length: float = (stream as AudioStreamMP3).get_length()
	if length >= 56.3 and length <= 57.3:
		_ok("combat music length ~56.8s (got %.3f)" % length)
	else:
		_fail("combat music length ~56.8s (got %.3f)" % length)

	_mm.call("play_combat_music")
	await process_frame
	var combat_player: AudioStreamPlayer = _mm.get("_combat_player") as AudioStreamPlayer
	if combat_player != null and combat_player.playing:
		_ok("play_combat_music starts player")
	else:
		_fail("play_combat_music starts player")

	if combat_player != null and combat_player.stream is AudioStreamMP3:
		var playing_mp3: AudioStreamMP3 = combat_player.stream as AudioStreamMP3
		if playing_mp3.loop:
			_ok("combat stream loop == true")
		else:
			_fail("combat stream loop == true")
		var play_len: float = playing_mp3.get_length()
		if play_len >= 56.3 and play_len <= 57.3:
			_ok("playing combat stream length ~56.8s (got %.3f)" % play_len)
		else:
			_fail("playing combat stream length ~56.8s (got %.3f)" % play_len)
	else:
		_fail("combat player stream is AudioStreamMP3")

	_mm.call("stop_combat_music")
	if combat_player != null and not combat_player.playing:
		_ok("stop_combat_music stops player")
	else:
		_fail("stop_combat_music stops player")

	_check_real_files_untouched(real_settings_before, real_save_before)
	_finish()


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
