extends SceneTree

## Pendant un combat actif, Paramètres et Quitter restent cliquables.
## L'overlay continue d'absorber les clics au centre. Après fermeture, HUD normal.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const CombatantScript := preload("res://scripts/combat/combatant.gd")

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_combat_boutons_parametres_quitter_save.json"
const TEST_SETTINGS := "user://test_combat_boutons_parametres_quitter_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _quit_presses: int = 0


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

	_gs.call("restart_campaign")

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		_finish()
		return
	_ok("load main.tscn")

	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		_finish()
		return
	_ok("instantiate main.tscn")

	main.set("settings_path", TEST_SETTINGS)
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait_frames(6)

	var settings_button: Button = main.get_node_or_null("%SettingsButton") as Button
	var quit_button: Button = main.get_node_or_null("%QuitButton") as Button
	var settings_panel: PanelContainer = main.get_node_or_null("%SettingsPanel") as PanelContainer
	var top_right: Control = main.get_node_or_null("TopRightButtons") as Control
	var skip_check: CheckButton = main.get_node_or_null("%SkipCombatCheck") as CheckButton
	var volume_slider: HSlider = main.get_node_or_null("%VolumeSlider") as HSlider
	if (
		settings_button == null
		or quit_button == null
		or settings_panel == null
		or top_right == null
		or skip_check == null
		or volume_slider == null
	):
		_fail("HUD Paramètres / Quitter / panneau existent")
		main.queue_free()
		_finish()
		return
	_ok("HUD Paramètres / Quitter / panneau existent")

	var z_top_before: int = top_right.z_index
	var z_panel_before: int = settings_panel.z_index

	## Hors combat : hover + ouverture du panneau.
	if await _hover_is(settings_button, settings_button):
		_ok("hors combat : hover Paramètres")
	else:
		_fail("hors combat : hover Paramètres (hit=%s)" % _hover_name())
	await _click_control(settings_button)
	await process_frame
	if settings_panel.visible:
		_ok("hors combat : Paramètres ouvre le panneau")
	else:
		_fail("hors combat : Paramètres ouvre le panneau")
	await _click_control(settings_button)
	await process_frame
	if not settings_panel.visible:
		_ok("hors combat : Paramètres referme le panneau")
	else:
		_fail("hors combat : Paramètres referme le panneau")

	if await _hover_is(quit_button, quit_button):
		_ok("hors combat : hover Quitter")
	else:
		_fail("hors combat : hover Quitter (hit=%s)" % _hover_name())

	_disconnect_quit_scene_change(main, quit_button)

	var result: Dictionary = _make_combat_result()
	var overlay: Control = main.call("show_combat_overlay", result) as Control
	await _wait_frames(4)
	if overlay == null or not is_instance_valid(overlay) or not overlay.visible:
		_fail("show_combat_overlay ouvre l'overlay")
		main.queue_free()
		_finish()
		return
	_ok("show_combat_overlay ouvre l'overlay")

	if overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
		_ok("overlay mouse_filter STOP")
	else:
		_fail("overlay mouse_filter STOP")

	if top_right.z_index > overlay.z_index and settings_panel.z_index > overlay.z_index:
		_ok(
			"pendant combat : HUD au-dessus de l'overlay (top=%d panel=%d overlay=%d)"
			% [top_right.z_index, settings_panel.z_index, overlay.z_index]
		)
	else:
		_fail(
			"pendant combat : HUD au-dessus de l'overlay (top=%d panel=%d overlay=%d)"
			% [top_right.z_index, settings_panel.z_index, overlay.z_index]
		)

	if await _hover_is(settings_button, settings_button):
		_ok("pendant combat : hover Paramètres")
	else:
		_fail("pendant combat : hover Paramètres (hit=%s)" % _hover_name())

	await _click_control(settings_button)
	await _wait_frames(2)
	if settings_panel.visible:
		_ok("pendant combat : Paramètres ouvre le panneau")
	else:
		_fail("pendant combat : Paramètres ouvre le panneau")

	if settings_panel.visible and settings_panel.z_index > overlay.z_index:
		_ok("pendant combat : panneau visible au-dessus de l'overlay")
	else:
		_fail(
			"pendant combat : panneau visible au-dessus (vis=%s z=%d overlay=%d)"
			% [settings_panel.visible, settings_panel.z_index, overlay.z_index]
		)

	if await _hover_is(volume_slider, volume_slider):
		_ok("pendant combat : hover slider Volume")
	else:
		_fail("pendant combat : hover slider Volume (hit=%s)" % _hover_name())

	var skip_before: bool = skip_check.button_pressed
	if await _hover_is(skip_check, skip_check):
		_ok("pendant combat : hover SkipCombatCheck")
	else:
		_fail("pendant combat : hover SkipCombatCheck (hit=%s)" % _hover_name())
	await _click_control(skip_check)
	await process_frame
	if skip_check.button_pressed != skip_before and settings_panel.visible:
		_ok("pendant combat : panneau utilisable (SkipCombatCheck basculé)")
	else:
		_fail(
			"pendant combat : panneau utilisable (skip %s -> %s vis=%s)"
			% [skip_before, skip_check.button_pressed, settings_panel.visible]
		)

	await _click_control(settings_button)
	await process_frame
	if not settings_panel.visible:
		_ok("pendant combat : Paramètres referme le panneau")
	else:
		_fail("pendant combat : Paramètres referme le panneau")

	if await _hover_is(quit_button, quit_button):
		_ok("pendant combat : hover Quitter")
	else:
		_fail("pendant combat : hover Quitter (hit=%s)" % _hover_name())

	_quit_presses = 0
	await _click_control(quit_button)
	await process_frame
	if _quit_presses == 1:
		_ok("pendant combat : clic Quitter émet pressed")
	else:
		_fail("pendant combat : clic Quitter émet pressed (n=%d)" % _quit_presses)

	var center := Vector2(WINDOW_SIZE.x * 0.5, WINDOW_SIZE.y * 0.5)
	await _hover_at(center)
	var center_hit: Control = root.gui_get_hovered_control()
	if _is_under(center_hit, overlay):
		_ok("pendant combat : clic centre absorbé par l'overlay")
	else:
		_fail("pendant combat : clic centre absorbé par l'overlay (hit=%s)" % _hover_name())

	## Overlay encore actif : bannière / Continuer si skip déjà appliqué, sinon skip.
	if overlay.has_method("skip_to_end") and str(overlay.call("get_banner_text")) == "":
		overlay.call("skip_to_end")
		await _wait_frames(2)
	var cont: Button = overlay.find_child("ContinueButton", true, false) as Button
	if cont != null and cont.visible:
		if await _hover_is(cont, cont):
			_ok("pendant combat : Continuer de l'overlay reste cliquable")
		else:
			_fail("pendant combat : Continuer hover (hit=%s)" % _hover_name())
		cont.emit_signal("pressed")
		await _wait_frames(4)
	else:
		_fail("pendant combat : ContinueButton présent")
		if is_instance_valid(overlay):
			overlay.queue_free()
			await _wait_frames(3)

	if main.get("_combat_overlay") == null and (overlay == null or not is_instance_valid(overlay)):
		_ok("Continuer ferme l'overlay")
	else:
		_fail("Continuer ferme l'overlay")
		if overlay != null and is_instance_valid(overlay):
			overlay.queue_free()
			await _wait_frames(3)

	if top_right.z_index == z_top_before and settings_panel.z_index == z_panel_before:
		_ok("après combat : z_index HUD restauré")
	else:
		_fail(
			"après combat : z_index HUD restauré (top=%d/%d panel=%d/%d)"
			% [top_right.z_index, z_top_before, settings_panel.z_index, z_panel_before]
		)

	if await _hover_is(settings_button, settings_button):
		_ok("après combat : hover Paramètres")
	else:
		_fail("après combat : hover Paramètres (hit=%s)" % _hover_name())

	await _click_control(settings_button)
	await process_frame
	if settings_panel.visible:
		_ok("après combat : Paramètres ouvre le panneau")
	else:
		_fail("après combat : Paramètres ouvre le panneau")
	await _click_control(settings_button)
	await process_frame

	if await _hover_is(quit_button, quit_button):
		_ok("après combat : hover Quitter")
	else:
		_fail("après combat : hover Quitter (hit=%s)" % _hover_name())

	await _hover_at(center)
	var after_hit: Control = root.gui_get_hovered_control()
	if after_hit == null or not str(after_hit.name).contains("CombatOverlay"):
		_ok("après combat : centre plus bloqué par l'overlay")
	else:
		_fail("après combat : centre plus bloqué par l'overlay (hit=%s)" % _hover_name())

	## Disposition / apparence des boutons non touchées : taille 40×40 conservée.
	if settings_button.custom_minimum_size == Vector2(40, 40) and quit_button.custom_minimum_size == Vector2(40, 40):
		_ok("taille des boutons Paramètres / Quitter inchangée")
	else:
		_fail("taille des boutons Paramètres / Quitter inchangée")

	main.queue_free()
	await process_frame
	_check_real_files_untouched(real_settings_before, real_save_before)
	_finish()


func _disconnect_quit_scene_change(main: Control, quit_button: Button) -> void:
	if quit_button.pressed.is_connected(main._on_quit_pressed):
		quit_button.pressed.disconnect(main._on_quit_pressed)
	quit_button.pressed.connect(_on_quit_pressed_test)


func _on_quit_pressed_test() -> void:
	_quit_presses += 1


func _hover_is(ctrl: Control, expected: Control) -> bool:
	await _hover_at(ctrl.get_global_rect().get_center())
	return _is_under(root.gui_get_hovered_control(), expected)


func _hover_at(pos: Vector2) -> void:
	_push_motion(pos)
	await process_frame
	await process_frame


func _is_under(hit: Control, expected: Node) -> bool:
	var walk: Node = hit
	while walk != null:
		if walk == expected:
			return true
		walk = walk.get_parent()
	return false


func _hover_name() -> String:
	var hit: Control = root.gui_get_hovered_control()
	if hit == null:
		return "null"
	return str(hit.get_path())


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
