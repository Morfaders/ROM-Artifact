extends SceneTree

## Menu de démarrage : Continue / New Game + TopRightButtons (⚙ / ✕) + SettingsPanel.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_start_menu_save.json"
const TEST_SETTINGS := "user://test_start_menu_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _dm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _saved_fullscreen: bool = true
var _last_mouse_pos: Vector2 = Vector2.ZERO


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = WINDOW_SIZE
	await process_frame

	_gs = root.get_node_or_null("/root/GameState")
	_mm = root.get_node_or_null("/root/MusicManager")
	_dm = root.get_node_or_null("/root/DisplayManager")
	if _gs == null or _mm == null or _dm == null:
		_fail("GameState / MusicManager / DisplayManager autoload")
		_finish()
		return
	_ok("GameState / MusicManager / DisplayManager autoload")

	var real_save_before: Dictionary = _file_snapshot(REAL_SAVE)
	var real_settings_before: Dictionary = _file_snapshot(REAL_SETTINGS)
	_saved_fullscreen = bool(_dm.call("is_fullscreen"))

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))

	_saved_settings_path = str(_mm.get("settings_path"))
	_mm.set("settings_path", TEST_SETTINGS)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))

	_gs.call("start_new_campaign")
	_gs.call("save_campaign")

	var packed: PackedScene = load("res://scenes/start_menu.tscn") as PackedScene
	if packed == null:
		_fail("load start_menu.tscn")
		_check_real_files_untouched(real_save_before, real_settings_before)
		_finish()
		return
	_ok("load start_menu.tscn")

	var menu: Control = packed.instantiate() as Control
	if menu == null:
		_fail("instantiate start_menu.tscn")
		_check_real_files_untouched(real_save_before, real_settings_before)
		_finish()
		return
	_ok("instantiate start_menu.tscn")

	menu.set("settings_path", TEST_SETTINGS)
	root.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await process_frame

	_check_main_buttons(menu)
	_check_top_right_buttons(menu)
	_check_settings_panel_contents(menu)
	_check_main_buttons_functional(menu)
	await _check_settings_panel_behavior(menu)
	_check_quit_button(menu)
	await _check_settings_sync(menu)

	menu.queue_free()
	await process_frame

	_dm.call("set_fullscreen", _saved_fullscreen)
	_check_real_files_untouched(real_save_before, real_settings_before)
	_finish()


func _check_main_buttons(menu: Control) -> void:
	var column: Node = menu.get_node_or_null("MenuColumn")
	if column == null:
		_fail("MenuColumn exists")
		return
	_ok("MenuColumn exists")

	var fullscreen_in_column: bool = false
	for child in column.get_children():
		if str(child.name) == "FullscreenButton":
			fullscreen_in_column = true
		if child is BaseButton and str((child as BaseButton).text) == "Fullscreen":
			fullscreen_in_column = true
	if fullscreen_in_column:
		_fail("Fullscreen absent des boutons principaux")
	else:
		_ok("Fullscreen absent des boutons principaux")

	var continue_btn: Button = menu.get_node_or_null("%ContinueButton") as Button
	var restart_btn: Button = menu.get_node_or_null("%RestartButton") as Button
	if continue_btn != null and continue_btn.get_parent() == column:
		_ok("ContinueButton présent dans MenuColumn")
	else:
		_fail("ContinueButton présent dans MenuColumn")
	if continue_btn != null and _text_is(continue_btn.text, ["Continue", "Continuer"]):
		_ok("bouton Continuer / Continue présent")
	else:
		var got: String = continue_btn.text if continue_btn != null else "<missing>"
		_fail("bouton Continuer / Continue présent (got '%s')" % got)

	if restart_btn != null and restart_btn.get_parent() == column and restart_btn.text == "New Game":
		_ok("bouton New Game présent")
	else:
		_fail("bouton New Game présent")

	var menu_src: String = _read_text("res://scripts/start_menu.gd")
	if "pending_intro_cinematic = true" in menu_src and "_on_restart_pressed" in menu_src:
		_ok("New Game conserve pending_intro_cinematic")
	else:
		_fail("New Game conserve pending_intro_cinematic")
	if "pending_intro_cinematic = false" in menu_src and "_on_continue_pressed" in menu_src:
		_ok("Continue conserve pending_intro_cinematic")
	else:
		_fail("Continue conserve pending_intro_cinematic")


func _check_top_right_buttons(menu: Control) -> void:
	var scene_src: String = _read_text("res://scenes/start_menu.tscn")
	if "TopRightButtons" in scene_src:
		_ok("TopRightButtons présent dans start_menu.tscn")
	else:
		_fail("TopRightButtons présent dans start_menu.tscn")
	if "SettingsButton" in scene_src:
		_ok("SettingsButton présent dans start_menu.tscn")
	else:
		_fail("SettingsButton présent dans start_menu.tscn")
	if "QuitButton" in scene_src:
		_ok("QuitButton présent dans start_menu.tscn")
	else:
		_fail("QuitButton présent dans start_menu.tscn")
	if "SettingsPanel" in scene_src:
		_ok("SettingsPanel présent dans start_menu.tscn")
	else:
		_fail("SettingsPanel présent dans start_menu.tscn")

	var top_right: HBoxContainer = menu.get_node_or_null("TopRightButtons") as HBoxContainer
	if top_right != null:
		_ok("nœud TopRightButtons présent")
	else:
		_fail("nœud TopRightButtons présent")
		return

	if is_equal_approx(top_right.anchor_left, 1.0) and is_equal_approx(top_right.anchor_right, 1.0):
		_ok("TopRightButtons ancré en haut à droite")
	else:
		_fail("TopRightButtons ancré en haut à droite")
	if (
		is_equal_approx(top_right.offset_left, -104.0)
		and is_equal_approx(top_right.offset_top, 8.0)
		and is_equal_approx(top_right.offset_right, -8.0)
		and is_equal_approx(top_right.offset_bottom, 48.0)
	):
		_ok("TopRightButtons offsets -104 / 8 / -8 / 48")
	else:
		_fail(
			"TopRightButtons offsets (l=%.1f t=%.1f r=%.1f b=%.1f)"
			% [top_right.offset_left, top_right.offset_top, top_right.offset_right, top_right.offset_bottom]
		)
	if int(top_right.get_theme_constant("separation")) == 4:
		_ok("TopRightButtons separation = 4")
	else:
		_fail("TopRightButtons separation = 4 (got %d)" % int(top_right.get_theme_constant("separation")))

	var rect: Rect2 = top_right.get_global_rect()
	var near_top_right: bool = (
		rect.position.x > float(WINDOW_SIZE.x) * 0.7
		and rect.position.y < 24.0
		and rect.end.x <= float(WINDOW_SIZE.x) + 1.0
	)
	if near_top_right:
		_ok("TopRightButtons positionné en haut à droite")
	else:
		_fail("TopRightButtons positionné en haut à droite (rect=%s)" % str(rect))

	var settings_btn: Button = menu.get_node_or_null("%SettingsButton") as Button
	var quit_btn: Button = menu.get_node_or_null("%QuitButton") as Button
	if settings_btn != null and settings_btn.get_parent() == top_right:
		_ok("SettingsButton enfant de TopRightButtons")
	else:
		_fail("SettingsButton enfant de TopRightButtons")
	if quit_btn != null and quit_btn.get_parent() == top_right:
		_ok("QuitButton enfant de TopRightButtons")
	else:
		_fail("QuitButton enfant de TopRightButtons")

	if settings_btn != null and settings_btn.custom_minimum_size == Vector2(40, 40):
		_ok("SettingsButton 40×40")
	else:
		_fail("SettingsButton 40×40")
	if quit_btn != null and quit_btn.custom_minimum_size == Vector2(40, 40):
		_ok("QuitButton 40×40")
	else:
		_fail("QuitButton 40×40")

	if settings_btn != null and settings_btn.text == "⚙":
		_ok("SettingsButton icône ⚙")
	else:
		var got_s: String = settings_btn.text if settings_btn != null else "<missing>"
		_fail("SettingsButton icône ⚙ (got '%s')" % got_s)
	if quit_btn != null and quit_btn.text == "✕":
		_ok("QuitButton icône ✕")
	else:
		var got_q: String = quit_btn.text if quit_btn != null else "<missing>"
		_fail("QuitButton icône ✕ (got '%s')" % got_q)

	var panel: PanelContainer = menu.get_node_or_null("%SettingsPanel") as PanelContainer
	if panel != null:
		_ok("nœud SettingsPanel présent")
	else:
		_fail("nœud SettingsPanel présent")
		return
	if not panel.visible:
		_ok("SettingsPanel masqué au démarrage")
	else:
		_fail("SettingsPanel masqué au démarrage")


func _check_settings_panel_contents(menu: Control) -> void:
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
		var label: Label = menu.find_child(label_name, true, false) as Label
		var slider: HSlider = menu.get_node_or_null("%" + slider_name) as HSlider
		if label != null and label.text == label_text:
			_ok("settings label %s == %s" % [label_name, label_text])
		else:
			var got_text: String = label.text if label != null else "<missing>"
			_fail("settings label %s == %s (got '%s')" % [label_name, label_text, got_text])
		if slider != null:
			_ok("settings slider %s exists" % slider_name)
		else:
			_fail("settings slider %s exists" % slider_name)

	var mute: CheckButton = menu.get_node_or_null("%MuteCheck") as CheckButton
	var fullscreen: CheckButton = menu.get_node_or_null("%FullscreenButton") as CheckButton
	var skip_check: CheckButton = menu.get_node_or_null("%SkipCombatCheck") as CheckButton
	if mute != null and mute.text == "Mute":
		_ok("MuteCheck présent")
	else:
		_fail("MuteCheck présent")
	if fullscreen != null and fullscreen.text == "Fullscreen":
		_ok("FullscreenButton présent dans SettingsPanel")
	else:
		_fail("FullscreenButton présent dans SettingsPanel")
	if skip_check != null and skip_check.text == "Skip combat animation":
		_ok("SkipCombatCheck présent")
	else:
		_fail("SkipCombatCheck présent")


func _check_main_buttons_functional(menu: Control) -> void:
	var continue_btn: Button = menu.get_node_or_null("%ContinueButton") as Button
	var restart_btn: Button = menu.get_node_or_null("%RestartButton") as Button
	if continue_btn == null or restart_btn == null:
		_fail("ContinueButton et RestartButton existent pour le câblage")
		return
	_ok("ContinueButton et RestartButton existent pour le câblage")

	if _is_wired(continue_btn, "_on_continue_pressed"):
		_ok("Continue connecté à _on_continue_pressed")
	else:
		_fail("Continue connecté à _on_continue_pressed")
	if _is_wired(restart_btn, "_on_restart_pressed"):
		_ok("New Game connecté à _on_restart_pressed")
	else:
		_fail("New Game connecté à _on_restart_pressed")

	if bool(_gs.call("has_save")) and not continue_btn.disabled:
		_ok("Continue actif quand une sauvegarde existe")
	else:
		_fail("Continue actif quand une sauvegarde existe")
	if not restart_btn.disabled:
		_ok("New Game actif")
	else:
		_fail("New Game actif")

	if continue_btn.mouse_filter == Control.MOUSE_FILTER_STOP and restart_btn.mouse_filter == Control.MOUSE_FILTER_STOP:
		_ok("Continue et New Game interactifs")
	else:
		_fail("Continue et New Game interactifs")


func _check_settings_panel_behavior(menu: Control) -> void:
	var settings_btn: Button = menu.get_node_or_null("%SettingsButton") as Button
	var panel: PanelContainer = menu.get_node_or_null("%SettingsPanel") as PanelContainer
	if settings_btn == null or panel == null:
		_fail("SettingsButton / SettingsPanel pour le comportement")
		return
	_ok("SettingsButton / SettingsPanel pour le comportement")

	if _is_wired(settings_btn, "_on_settings_pressed"):
		_ok("SettingsButton connecté à _on_settings_pressed")
	else:
		_fail("SettingsButton connecté à _on_settings_pressed")

	await _click_control(settings_btn)
	await process_frame
	if panel.visible:
		_ok("⚙ ouvre SettingsPanel")
	else:
		_fail("⚙ ouvre SettingsPanel")

	var outside: Vector2 = Vector2(100.0, 650.0)
	if panel.get_global_rect().has_point(outside):
		outside = Vector2(40.0, 600.0)
	await _click_at(outside)
	await process_frame
	if not panel.visible:
		_ok("clic extérieur ferme SettingsPanel")
	else:
		_fail("clic extérieur ferme SettingsPanel")

	await _click_control(settings_btn)
	await process_frame
	if not panel.visible:
		_fail("⚙ rouvre SettingsPanel")
		return
	_ok("⚙ rouvre SettingsPanel")

	await _click_control(settings_btn)
	await process_frame
	if not panel.visible:
		_ok("⚙ referme SettingsPanel")
	else:
		_fail("⚙ referme SettingsPanel")

	await _click_control(settings_btn)
	await process_frame
	if not panel.visible:
		_fail("⚙ ouvre pour clic intérieur")
		return
	var inside: Vector2 = panel.get_global_rect().get_center()
	await _click_at(inside)
	await process_frame
	if panel.visible:
		_ok("clic intérieur garde SettingsPanel ouvert")
	else:
		_fail("clic intérieur garde SettingsPanel ouvert")

	await _push_escape()
	await process_frame
	if not panel.visible:
		_ok("Escape ferme SettingsPanel")
	else:
		_fail("Escape ferme SettingsPanel")


func _check_quit_button(menu: Control) -> void:
	var quit_btn: Button = menu.get_node_or_null("%QuitButton") as Button
	if quit_btn == null:
		_fail("QuitButton existe pour le câblage")
		return
	if _is_wired(quit_btn, "_on_quit_pressed"):
		_ok("QuitButton connecté à _on_quit_pressed")
	else:
		_fail("QuitButton connecté à _on_quit_pressed")

	var menu_src: String = _read_text("res://scripts/start_menu.gd")
	if "func _on_quit_pressed" in menu_src and "get_tree().quit()" in menu_src:
		_ok("QuitButton quitte le jeu via get_tree().quit()")
	else:
		_fail("QuitButton quitte le jeu via get_tree().quit()")
	if quit_btn.mouse_filter == Control.MOUSE_FILTER_STOP:
		_ok("QuitButton interactif")
	else:
		_fail("QuitButton interactif")


func _check_settings_sync(menu: Control) -> void:
	var panel: PanelContainer = menu.get_node_or_null("%SettingsPanel") as PanelContainer
	var settings_btn: Button = menu.get_node_or_null("%SettingsButton") as Button
	var volume_slider: HSlider = menu.get_node_or_null("%VolumeSlider") as HSlider
	var music_slider: HSlider = menu.get_node_or_null("%MusicBusSlider") as HSlider
	var voice_slider: HSlider = menu.get_node_or_null("%VoiceBusSlider") as HSlider
	var vfx_slider: HSlider = menu.get_node_or_null("%VfxBusSlider") as HSlider
	var mute: CheckButton = menu.get_node_or_null("%MuteCheck") as CheckButton
	var fullscreen: CheckButton = menu.get_node_or_null("%FullscreenButton") as CheckButton
	var skip_check: CheckButton = menu.get_node_or_null("%SkipCombatCheck") as CheckButton
	if (
		panel == null
		or settings_btn == null
		or volume_slider == null
		or music_slider == null
		or voice_slider == null
		or vfx_slider == null
		or mute == null
		or fullscreen == null
		or skip_check == null
	):
		_fail("contrôles SettingsPanel pour synchro")
		return
	_ok("contrôles SettingsPanel pour synchro")

	if str(menu.get("settings_path")) == TEST_SETTINGS:
		_ok("settings_path remplaçable en test")
	else:
		_fail("settings_path remplaçable en test")

	var menu_src: String = _read_text("res://scripts/start_menu.gd")
	if "var settings_path: String = \"user://settings.cfg\"" in menu_src:
		_ok("start_menu.gd déclare settings_path")
	else:
		_fail("start_menu.gd déclare settings_path")

	if not panel.visible:
		await _click_control(settings_btn)
		await process_frame

	var master_before: float = float(_mm.call("get_bus_volume", "Master"))
	volume_slider.value = 0.42
	await process_frame
	if is_equal_approx(float(_mm.call("get_bus_volume", "Master")), 0.42):
		_ok("slider Master synchronise MusicManager")
	else:
		_fail("slider Master synchronise MusicManager")
	volume_slider.value = master_before
	await process_frame

	var music_before: float = float(_mm.call("get_bus_volume", "Musique"))
	music_slider.value = 0.33
	await process_frame
	if is_equal_approx(float(_mm.call("get_bus_volume", "Musique")), 0.33):
		_ok("slider Music synchronise MusicManager")
	else:
		_fail("slider Music synchronise MusicManager")
	music_slider.value = music_before
	await process_frame

	var voice_before: float = float(_mm.call("get_bus_volume", "Paroles"))
	voice_slider.value = 0.55
	await process_frame
	if is_equal_approx(float(_mm.call("get_bus_volume", "Paroles")), 0.55):
		_ok("slider Voices synchronise MusicManager")
	else:
		_fail("slider Voices synchronise MusicManager")
	voice_slider.value = voice_before
	await process_frame

	var vfx_before: float = float(_mm.call("get_bus_volume", "VFX"))
	vfx_slider.value = 0.66
	await process_frame
	if is_equal_approx(float(_mm.call("get_bus_volume", "VFX")), 0.66):
		_ok("slider VFX synchronise MusicManager")
	else:
		_fail("slider VFX synchronise MusicManager")
	vfx_slider.value = vfx_before
	await process_frame

	var muted_before: bool = bool(_mm.get("muted"))
	mute.button_pressed = not muted_before
	await process_frame
	if bool(_mm.get("muted")) != muted_before:
		_ok("Mute synchronise MusicManager")
	else:
		_fail("Mute synchronise MusicManager")
	mute.button_pressed = muted_before
	await process_frame

	var fs_before: bool = bool(_dm.call("is_fullscreen"))
	fullscreen.button_pressed = not fs_before
	await process_frame
	if bool(_dm.call("is_fullscreen")) != fs_before:
		_ok("Fullscreen synchronise DisplayManager")
	else:
		_fail("Fullscreen synchronise DisplayManager")
	fullscreen.button_pressed = fs_before
	await process_frame

	skip_check.button_pressed = true
	await process_frame
	var cfg := ConfigFile.new()
	if cfg.load(TEST_SETTINGS) == OK and bool(cfg.get_value("gameplay", "skip_combat_animation", false)):
		_ok("Skip combat animation écrit settings.cfg de test")
	else:
		_fail("Skip combat animation écrit settings.cfg de test")
	if bool(menu.get("skip_combat_animation")):
		_ok("skip_combat_animation mis à jour")
	else:
		_fail("skip_combat_animation mis à jour")


func _is_wired(button: Button, method_name: String) -> bool:
	for conn in button.pressed.get_connections():
		var callable: Callable = conn.get("callable") as Callable
		if callable.is_valid() and str(callable.get_method()) == method_name:
			return true
	return false


func _text_is(value: String, allowed: Array) -> bool:
	for item in allowed:
		if value == str(item):
			return true
	return false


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


func _push_escape() -> void:
	var down := InputEventKey.new()
	down.pressed = true
	down.keycode = KEY_ESCAPE
	down.physical_keycode = KEY_ESCAPE
	root.push_input(down)
	var up := InputEventKey.new()
	up.pressed = false
	up.keycode = KEY_ESCAPE
	up.physical_keycode = KEY_ESCAPE
	root.push_input(up)


func _file_snapshot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "mtime": -1.0}
	return {
		"exists": true,
		"mtime": FileAccess.get_modified_time(path),
	}


func _check_real_files_untouched(save_before: Dictionary, settings_before: Dictionary) -> void:
	var save_after: Dictionary = _file_snapshot(REAL_SAVE)
	var settings_after: Dictionary = _file_snapshot(REAL_SETTINGS)
	if save_before["exists"] == save_after["exists"] and save_before["mtime"] == save_after["mtime"]:
		_ok("real user://save.json untouched")
	else:
		_fail("real user://save.json untouched")
	if settings_before["exists"] == settings_after["exists"] and settings_before["mtime"] == settings_after["mtime"]:
		_ok("real user://settings.cfg untouched")
	else:
		_fail("real user://settings.cfg untouched")


func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	return file.get_as_text()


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
