extends SceneTree

const TEST_SETTINGS_PATH := "user://test_audio_settings.cfg"
const REAL_SETTINGS_PATH := "user://settings.cfg"
const REAL_SAVE_PATH := "user://save.json"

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

	var real_settings_before: Dictionary = _file_snapshot(REAL_SETTINGS_PATH)
	var real_save_before: Dictionary = _file_snapshot(REAL_SAVE_PATH)

	_mm.set("settings_path", TEST_SETTINGS_PATH)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))

	_check_buses()
	_check_music_manager_player()
	_check_bus_volume_api()
	_check_persistence()
	await _check_main_panel()
	_check_real_files_untouched(real_settings_before, real_save_before)

	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))

	_mm.set("settings_path", REAL_SETTINGS_PATH)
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


func _check_buses() -> void:
	var names: Array[String] = ["Master", "Musique", "Paroles", "VFX"]
	for bus_name in names:
		var idx: int = AudioServer.get_bus_index(bus_name)
		if idx >= 0:
			_ok("bus exists: %s (idx %d)" % [bus_name, idx])
		else:
			_fail("bus exists: %s" % bus_name)

	for child_name in ["Musique", "Paroles", "VFX"]:
		var idx: int = AudioServer.get_bus_index(child_name)
		if idx < 0:
			_fail("bus send %s -> Master (missing)" % child_name)
			continue
		var send: String = String(AudioServer.get_bus_send(idx))
		if send == "Master":
			_ok("bus send %s -> Master" % child_name)
		else:
			_fail("bus send %s -> Master (got '%s')" % [child_name, send])


func _check_music_manager_player() -> void:
	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer
	if player == null:
		_fail("MusicManager._player exists")
		return
	_ok("MusicManager._player exists")

	if player.bus == "Musique":
		_ok("MusicManager._player.bus == Musique")
	else:
		_fail("MusicManager._player.bus == Musique (got '%s')" % player.bus)

	_mm.call("set_muted", false)
	if is_equal_approx(player.volume_db, 0.0):
		_ok("MusicManager._player.volume_db == 0 when unmuted")
	else:
		_fail("MusicManager._player.volume_db == 0 when unmuted (got %s)" % player.volume_db)

	_mm.call("set_muted", true)
	if player.volume_db <= -79.0:
		_ok("MusicManager._player.volume_db ~ -80 when muted")
	else:
		_fail("MusicManager._player.volume_db ~ -80 when muted (got %s)" % player.volume_db)
	_mm.call("set_muted", false)


func _check_bus_volume_api() -> void:
	var buses: Array[String] = ["Master", "Musique", "Paroles", "VFX"]
	var values: Array[float] = [0.55, 0.4, 0.25, 0.8]
	for i in range(buses.size()):
		var bus_name: String = buses[i]
		var target: float = values[i]
		_mm.call("set_bus_volume", bus_name, target, false)
		var got: float = float(_mm.call("get_bus_volume", bus_name))
		var idx: int = AudioServer.get_bus_index(bus_name)
		var muted_flag: bool = AudioServer.is_bus_mute(idx)
		if is_equal_approx(got, target) and not muted_flag:
			_ok("set/get bus volume %s=%.2f" % [bus_name, target])
		else:
			_fail("set/get bus volume %s=%.2f (got %.4f mute=%s)" % [bus_name, target, got, muted_flag])

		_mm.call("set_bus_volume", bus_name, 0.0, false)
		got = float(_mm.call("get_bus_volume", bus_name))
		muted_flag = AudioServer.is_bus_mute(idx)
		if is_equal_approx(got, 0.0) and muted_flag:
			_ok("bus %s mute at 0" % bus_name)
		else:
			_fail("bus %s mute at 0 (got %.4f mute=%s)" % [bus_name, got, muted_flag])


func _check_persistence() -> void:
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))

	_mm.set("settings_path", TEST_SETTINGS_PATH)
	_mm.call("set_bus_volume", "Master", 0.61, false)
	_mm.call("set_bus_volume", "Musique", 0.42, false)
	_mm.call("set_bus_volume", "Paroles", 0.33, false)
	_mm.call("set_bus_volume", "VFX", 0.77, false)
	_mm.call("save_audio_settings")

	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		_ok("test settings file written")
	else:
		_fail("test settings file written")
		return

	_mm.call("set_bus_volume", "Master", 1.0, false)
	_mm.call("set_bus_volume", "Musique", 1.0, false)
	_mm.call("set_bus_volume", "Paroles", 1.0, false)
	_mm.call("set_bus_volume", "VFX", 1.0, false)

	_mm.call("load_audio_settings")
	var checks: Dictionary = {
		"Master": 0.61,
		"Musique": 0.42,
		"Paroles": 0.33,
		"VFX": 0.77,
	}
	for bus_name in checks.keys():
		var expected: float = float(checks[bus_name])
		var got: float = float(_mm.call("get_bus_volume", bus_name))
		if is_equal_approx(got, expected):
			_ok("reload bus %s == %.2f" % [bus_name, expected])
		else:
			_fail("reload bus %s == %.2f (got %.4f)" % [bus_name, expected, got])


func _check_main_panel() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return
	_ok("load main.tscn")

	var main: Node = packed.instantiate()
	if main == null:
		_fail("instantiate main.tscn")
		return
	_ok("instantiate main.tscn")
	root.add_child(main)
	await process_frame
	await process_frame

	var expected: Array = [
		["VolumeLabel", "Master", "VolumeSlider"],
		["MusicBusLabel", "Music", "MusicBusSlider"],
		["VoiceBusLabel", "Voices", "VoiceBusSlider"],
		["VfxBusLabel", "VFX", "VfxBusSlider"],
	]
	for row in expected:
		var label_name: String = row[0]
		var label_text: String = row[1]
		var slider_name: String = row[2]
		var label: Label = main.find_child(label_name, true, false) as Label
		var slider: HSlider = main.get_node_or_null("%" + slider_name) as HSlider
		if label != null and label.text == label_text:
			_ok("settings label %s == %s" % [label_name, label_text])
		else:
			var got_text: String = label.text if label != null else "<missing>"
			_fail("settings label %s == %s (got '%s')" % [label_name, label_text, got_text])
		if slider != null:
			_ok("settings slider %s exists" % slider_name)
		else:
			_fail("settings slider %s exists" % slider_name)

	main.queue_free()
	await process_frame


func _check_real_files_untouched(settings_before: Dictionary, save_before: Dictionary) -> void:
	var settings_after: Dictionary = _file_snapshot(REAL_SETTINGS_PATH)
	var save_after: Dictionary = _file_snapshot(REAL_SAVE_PATH)

	if settings_before["exists"] == settings_after["exists"] and settings_before["mtime"] == settings_after["mtime"]:
		_ok("real user://settings.cfg untouched")
	else:
		_fail("real user://settings.cfg untouched")

	if save_before["exists"] == save_after["exists"] and save_before["mtime"] == save_after["mtime"]:
		_ok("real user://save.json untouched")
	else:
		_fail("real user://save.json untouched")
