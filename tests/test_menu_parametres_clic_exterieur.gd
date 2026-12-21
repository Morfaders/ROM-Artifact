extends SceneTree

## Menu Paramètres (⚙) : fermeture au clic extérieur, bascule ⚙, clic intérieur.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_menu_parametres_clic_exterieur_save.json"
const TEST_SETTINGS := "user://test_menu_parametres_clic_exterieur_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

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
	if _gs == null:
		_fail("GameState autoload")
		_finish()
		return
	_ok("GameState autoload")

	_mm = root.get_node_or_null("/root/MusicManager")
	if _mm == null:
		_fail("MusicManager autoload")
		_finish()
		return
	_ok("MusicManager autoload")

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)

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

	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await process_frame

	var settings_button: Button = main.get_node_or_null("%SettingsButton") as Button
	var settings_panel: PanelContainer = main.get_node_or_null("%SettingsPanel") as PanelContainer
	if settings_button == null or settings_panel == null:
		_fail("%SettingsButton / %SettingsPanel exist")
		main.queue_free()
		_finish()
		return
	_ok("%SettingsButton / %SettingsPanel exist")

	if settings_panel.visible:
		_fail("panel starts hidden")
	else:
		_ok("panel starts hidden")

	## 1) ⚙ ouvre le panneau
	await _click_control(settings_button)
	await process_frame
	if settings_panel.visible:
		_ok("⚙ opens settings panel")
	else:
		_fail("⚙ opens settings panel")

	## 2) clic extérieur ferme le panneau
	var outside: Vector2 = Vector2(100.0, 650.0)
	if settings_panel.get_global_rect().has_point(outside):
		outside = Vector2(40.0, 600.0)
	await _click_at(outside)
	await process_frame
	if not settings_panel.visible:
		_ok("outside click closes panel")
	else:
		_fail("outside click closes panel")

	## Rouvrir pour les tests suivants
	await _click_control(settings_button)
	await process_frame
	if not settings_panel.visible:
		_fail("⚙ reopens settings panel")
		main.queue_free()
		_finish()
		return
	_ok("⚙ reopens settings panel")

	## 3) clic sur ⚙ quand ouvert : ferme et ne rouvre pas
	await _click_control(settings_button)
	await process_frame
	if not settings_panel.visible:
		_ok("⚙ click while open closes without reopen")
	else:
		_fail("⚙ click while open closes without reopen")

	## Rouvrir pour clic intérieur
	await _click_control(settings_button)
	await process_frame
	if not settings_panel.visible:
		_fail("⚙ opens again for inside click")
		main.queue_free()
		_finish()
		return

	## 4) clic à l'intérieur du panneau : reste ouvert
	var inside: Vector2 = settings_panel.get_global_rect().get_center()
	await _click_at(inside)
	await process_frame
	if settings_panel.visible:
		_ok("inside click keeps panel open")
	else:
		_fail("inside click keeps panel open")

	main.queue_free()
	await process_frame
	_finish()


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


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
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
