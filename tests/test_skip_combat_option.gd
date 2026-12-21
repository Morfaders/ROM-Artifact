extends SceneTree

## Option « Passer l'animation de combat » : persistance + UI + skip overlay.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const CombatantScript := preload("res://scripts/combat/combatant.gd")

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SETTINGS := "user://test_skip_combat_option_settings.cfg"
const TEST_SAVE := "user://test_skip_combat_option_save.json"
const REAL_SETTINGS := "user://settings.cfg"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _last_mouse_pos: Vector2 = Vector2.ZERO


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = WINDOW_SIZE
	await process_frame

	_gs = root.get_node_or_null("/root/GameState")
	_mm = root.get_node_or_null("/root/MusicManager")
	if _gs == null or _mm == null:
		_fail("GameState / MusicManager autoload")
		_finish()
		return
	_ok("GameState / MusicManager autoload")

	var real_settings_before: Dictionary = _file_snapshot(REAL_SETTINGS)
	var real_save_before: Dictionary = _file_snapshot(REAL_SAVE)

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))

	_saved_settings_path = str(_mm.get("settings_path"))
	_mm.set("settings_path", TEST_SETTINGS)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))

	_check_default_false_when_absent()
	_check_write_reload_preserves_audio()
	await _check_panel_and_combat_skip()
	_check_real_files_untouched(real_settings_before, real_save_before)

	_finish()


func _check_default_false_when_absent() -> void:
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	var cfg := ConfigFile.new()
	## Fichier absent : get_value avec défaut false (même logique que main._load_skip_combat_setting).
	var got: bool = bool(cfg.get_value("gameplay", "skip_combat_animation", false))
	if not got and cfg.load(TEST_SETTINGS) != OK:
		_ok("default skip_combat_animation == false when key absent")
	else:
		_fail("default skip_combat_animation == false when key absent")


func _check_write_reload_preserves_audio() -> void:
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))

	## Pré-remplir [audio] comme MusicManager.
	var seed_cfg := ConfigFile.new()
	seed_cfg.set_value("audio", "master", 0.55)
	seed_cfg.set_value("audio", "musique", 0.41)
	seed_cfg.set_value("audio", "paroles", 0.72)
	seed_cfg.set_value("audio", "vfx", 0.88)
	seed_cfg.save(TEST_SETTINGS)

	## Écriture [gameplay] via load-then-set (comme main._save_skip_combat_setting).
	var play_cfg := ConfigFile.new()
	play_cfg.load(TEST_SETTINGS)
	play_cfg.set_value("gameplay", "skip_combat_animation", true)
	play_cfg.save(TEST_SETTINGS)

	var read_cfg := ConfigFile.new()
	if read_cfg.load(TEST_SETTINGS) != OK:
		_fail("reload temp settings after gameplay write")
		return
	if bool(read_cfg.get_value("gameplay", "skip_combat_animation", false)):
		_ok("write/reload gameplay skip_combat_animation == true")
	else:
		_fail("write/reload gameplay skip_combat_animation == true")

	if (
		is_equal_approx(float(read_cfg.get_value("audio", "master", -1.0)), 0.55)
		and is_equal_approx(float(read_cfg.get_value("audio", "musique", -1.0)), 0.41)
		and is_equal_approx(float(read_cfg.get_value("audio", "paroles", -1.0)), 0.72)
		and is_equal_approx(float(read_cfg.get_value("audio", "vfx", -1.0)), 0.88)
	):
		_ok("gameplay save preserves existing [audio]")
	else:
		_fail("gameplay save preserves existing [audio]")

	## MusicManager.save_audio_settings doit conserver [gameplay].
	_mm.set("settings_path", TEST_SETTINGS)
	_mm.call("set_bus_volume", "Master", 0.61, false)
	_mm.call("set_bus_volume", "Musique", 0.42, false)
	_mm.call("set_bus_volume", "Paroles", 0.33, false)
	_mm.call("set_bus_volume", "Vfx", 0.77, false)
	_mm.call("save_audio_settings")

	var after_audio := ConfigFile.new()
	if after_audio.load(TEST_SETTINGS) != OK:
		_fail("reload after MusicManager.save_audio_settings")
		return
	if bool(after_audio.get_value("gameplay", "skip_combat_animation", false)):
		_ok("MusicManager.save_audio_settings preserves [gameplay]")
	else:
		_fail("MusicManager.save_audio_settings preserves [gameplay]")


func _check_panel_and_combat_skip() -> void:
	_gs.call("restart_campaign")

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return
	_ok("load main.tscn")

	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		return
	_ok("instantiate main.tscn")

	main.set("settings_path", TEST_SETTINGS)
	_mm.set("settings_path", TEST_SETTINGS)
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await process_frame

	var settings_vbox: VBoxContainer = main.find_child("SettingsVBox", true, false) as VBoxContainer
	var fullscreen: CheckButton = main.get_node_or_null("%FullscreenButton") as CheckButton
	var skip_check: CheckButton = main.get_node_or_null("%SkipCombatCheck") as CheckButton
	var debug_label: Label = main.find_child("DebugLabel", true, false) as Label
	if settings_vbox == null or fullscreen == null or skip_check == null or debug_label == null:
		_fail("SkipCombatCheck / FullscreenButton / DebugLabel exist")
		main.queue_free()
		await process_frame
		return
	_ok("SkipCombatCheck exists")

	var idx_full: int = fullscreen.get_index()
	var idx_skip: int = skip_check.get_index()
	var idx_debug: int = debug_label.get_index()
	if idx_skip == idx_full + 1 and idx_debug == idx_skip + 1:
		_ok("SkipCombatCheck between FullscreenButton and DebugLabel")
	else:
		_fail(
			"SkipCombatCheck order (full=%d skip=%d debug=%d)"
			% [idx_full, idx_skip, idx_debug]
		)

	if skip_check.text == "Skip combat animation":
		_ok("SkipCombatCheck label text")
	else:
		_fail("SkipCombatCheck label text (got '%s')" % skip_check.text)

	## Fichier temp a skip=true → case reflète le réglage au démarrage.
	if bool(main.get("skip_combat_animation")) and skip_check.button_pressed:
		_ok("checkbox reflects loaded skip_combat_animation=true")
	else:
		_fail(
			"checkbox reflects loaded setting (var=%s pressed=%s)"
			% [main.get("skip_combat_animation"), skip_check.button_pressed]
		)

	## Resync à l'ouverture Paramètres (set_pressed_no_signal).
	main.set("skip_combat_animation", false)
	skip_check.set_pressed_no_signal(true)
	var settings_button: Button = main.get_node_or_null("%SettingsButton") as Button
	var settings_panel: PanelContainer = main.get_node_or_null("%SettingsPanel") as PanelContainer
	if settings_button != null and settings_panel != null:
		if not settings_panel.visible:
			await _click_control(settings_button)
			await process_frame
		if settings_panel.visible and not skip_check.button_pressed:
			_ok("opening settings resyncs SkipCombatCheck without signal")
		else:
			_fail(
				"opening settings resync (visible=%s pressed=%s)"
				% [settings_panel.visible, skip_check.button_pressed]
			)
		if settings_panel.visible:
			await _click_control(settings_button)
			await process_frame
	else:
		_fail("SettingsButton / SettingsPanel for resync")

	var result: Dictionary = _make_combat_result()

	## Option cochée → bannière immédiate + Continuer ferme l'overlay.
	main.set("skip_combat_animation", true)
	var overlay: Control = main.call("show_combat_overlay", result) as Control
	await _wait_frames(5)
	if overlay == null or not is_instance_valid(overlay):
		_fail("show_combat_overlay with skip returns overlay")
	else:
		var banner: String = str(overlay.call("get_banner_text"))
		var cont: Button = overlay.find_child("ContinueButton", true, false) as Button
		if banner != "" and cont != null:
			_ok("skip on: end banner visible after frames (%s)" % banner)
		else:
			_fail("skip on: end banner visible (banner='%s' btn=%s)" % [banner, cont])

		if cont != null:
			cont.emit_signal("pressed")
			await _wait_frames(4)
			if not is_instance_valid(overlay):
				_ok("skip on: Continuer closes overlay")
			else:
				_fail("skip on: Continuer closes overlay")
				overlay.queue_free()
				await process_frame

	## Option décochée → pas de bannière tout de suite.
	main.set("skip_combat_animation", false)
	var overlay2: Control = main.call("show_combat_overlay", result) as Control
	await _wait_frames(4)
	if overlay2 == null or not is_instance_valid(overlay2):
		_fail("show_combat_overlay without skip returns overlay")
	else:
		var banner2: String = str(overlay2.call("get_banner_text"))
		if banner2 == "":
			_ok("skip off: end banner not shown immediately")
		else:
			_fail("skip off: end banner not shown immediately (got '%s')" % banner2)
		if overlay2.has_method("skip_to_end"):
			overlay2.call("skip_to_end")
		var cont2: Button = overlay2.find_child("ContinueButton", true, false) as Button
		if cont2 != null:
			cont2.emit_signal("pressed")
		await _wait_frames(3)
		if is_instance_valid(overlay2):
			overlay2.queue_free()
			await process_frame

	## Toggle UI écrit dans le fichier temp.
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	main.set("settings_path", TEST_SETTINGS)
	skip_check.button_pressed = true
	await process_frame
	var persisted := ConfigFile.new()
	if (
		persisted.load(TEST_SETTINGS) == OK
		and bool(persisted.get_value("gameplay", "skip_combat_animation", false))
	):
		_ok("toggling checkbox persists skip_combat_animation")
	else:
		_fail("toggling checkbox persists skip_combat_animation")

	main.queue_free()
	await process_frame


func _make_combat_result() -> Dictionary:
	var ally: RefCounted = CombatantScript.create("a", "A", "ally", "mdps", 100, 100, 40.0, 50.0)
	var enemy: RefCounted = CombatantScript.create("e", "E", "enemy", "tank", 80, 80, 10.0, 50.0)
	ally.call("set_combat_stats", 50, 0, 0, 0, 0)
	enemy.call("set_combat_stats", 0, 0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	return CombatEngineScript.run_combat([ally, enemy], rng, {"max_rounds": 3})


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _click_control(ctrl: Control) -> void:
	await _click_at(ctrl.get_global_rect().get_center())


func _click_at(pos: Vector2) -> void:
	_push_motion(pos)
	await process_frame
	_push_button(pos, true)
	await process_frame
	_push_button(pos, false)
	await process_frame


func _push_motion(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	motion.relative = pos - _last_mouse_pos
	_last_mouse_pos = pos
	root.push_input(motion)


func _push_button(pos: Vector2, pressed: bool) -> void:
	var btn := InputEventMouseButton.new()
	btn.button_index = MOUSE_BUTTON_LEFT
	btn.pressed = pressed
	btn.position = pos
	btn.global_position = pos
	if pressed:
		btn.button_mask = MOUSE_BUTTON_MASK_LEFT
	_last_mouse_pos = pos
	root.push_input(btn)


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


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)
