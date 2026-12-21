extends SceneTree

## Bouton ponctuel « Passer » pendant la lecture du combat.
## Visible uniquement en combat actif, centré dans CardDropZone (slot bas-droite).
## Clic → skip_to_end / écran de résultat. Aucune persistance settings.cfg / save.json.

const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const CombatantScript := preload("res://scripts/combat/combatant.gd")

const WINDOW_SIZE := Vector2i(1280, 720)
const HD_SIZE := Vector2i(1920, 1080)
const TEST_SAVE := "user://test_bouton_skip_combat_save.json"
const TEST_SETTINGS := "user://test_bouton_skip_combat_settings.cfg"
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
	main.set("skip_combat_animation", false)
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait_frames(8)

	var skip_before: Button = main.find_child("SkipCombatButton", true, false) as Button
	if skip_before == null or not skip_before.is_visible_in_tree():
		_ok("hors combat : bouton Passer caché / absent")
	else:
		_fail("hors combat : bouton Passer caché / absent")

	var drop_zone: Control = _find_card_drop_zone(main)
	if drop_zone == null:
		_fail("CardDropZone présent")
		main.queue_free()
		_finish()
		return
	_ok("CardDropZone présent")

	var zone: Rect2 = drop_zone.get_global_rect()
	if zone.size.x > 8.0 and zone.size.y > 8.0:
		_ok("slot CardDropZone mesurable")
	else:
		_fail("slot CardDropZone mesurable (got %s)" % zone)

	var settings_before: Dictionary = _file_snapshot(REAL_SETTINGS)
	var save_before: Dictionary = _file_snapshot(REAL_SAVE)

	var result: Dictionary = _make_combat_result()
	var overlay: Control = main.call("show_combat_overlay", result) as Control
	await _wait_frames(6)
	if overlay == null or not is_instance_valid(overlay) or not overlay.visible:
		_fail("show_combat_overlay ouvre l'overlay")
		main.queue_free()
		_finish()
		return
	_ok("show_combat_overlay ouvre l'overlay")

	var skip_btn: Button = overlay.find_child("SkipCombatButton", true, false) as Button
	if skip_btn == null:
		skip_btn = main.find_child("SkipCombatButton", true, false) as Button
	if skip_btn != null and skip_btn.is_visible_in_tree() and str(skip_btn.text) == "Skip":
		_ok("pendant combat : bouton Passer visible")
	else:
		_fail(
			"pendant combat : bouton Passer visible (btn=%s vis=%s text=%s)"
			% [
				skip_btn,
				skip_btn.is_visible_in_tree() if skip_btn != null else false,
				skip_btn.text if skip_btn != null else "",
			]
		)
		if overlay.has_method("skip_to_end"):
			overlay.call("skip_to_end")
		main.queue_free()
		_finish()
		return

	if overlay.has_method("is_playing") and bool(overlay.call("is_playing")):
		_ok("pendant combat : overlay en lecture")
	else:
		_fail("pendant combat : overlay en lecture")

	var playing_banner: String = str(overlay.call("get_banner_text"))
	if playing_banner == "":
		_ok("pendant combat : écran de résultat pas encore affiché")
	else:
		_fail("pendant combat : écran de résultat pas encore affiché (got '%s')" % playing_banner)

	_assert_skip_in_slot(main, skip_btn, Vector2(WINDOW_SIZE), "1280x720")

	## Resize pendant la lecture : le bouton doit suivre CardDropZone.
	await _set_viewport_size(HD_SIZE)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait_frames(8)
	skip_btn = overlay.find_child("SkipCombatButton", true, false) as Button
	if skip_btn == null:
		skip_btn = main.find_child("SkipCombatButton", true, false) as Button
	if skip_btn != null and skip_btn.is_visible_in_tree():
		_ok("1920x1080 : Passer encore visible après resize")
	else:
		_fail("1920x1080 : Passer encore visible après resize")
	_assert_skip_in_slot(main, skip_btn, Vector2(HD_SIZE), "1920x1080")

	await _set_viewport_size(WINDOW_SIZE)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait_frames(6)
	skip_btn = overlay.find_child("SkipCombatButton", true, false) as Button
	if skip_btn == null:
		skip_btn = main.find_child("SkipCombatButton", true, false) as Button

	var continue_btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if continue_btn == null or not continue_btn.is_visible_in_tree():
		_ok("pendant combat : Continuer de l'écran de résultat masqué")
	else:
		_fail("pendant combat : Continuer de l'écran de résultat masqué")

	await _click_control(skip_btn)
	await _wait_frames(4)

	var end_banner: String = str(overlay.call("get_banner_text"))
	continue_btn = overlay.find_child("ContinueButton", true, false) as Button
	if end_banner != "" and continue_btn != null and continue_btn.is_visible_in_tree():
		_ok("clic Passer : écran de résultat affiché (%s)" % end_banner)
	else:
		_fail(
			"clic Passer : écran de résultat affiché (banner='%s' btn=%s)"
			% [end_banner, continue_btn]
		)

	if overlay.has_method("is_playing") and not bool(overlay.call("is_playing")):
		_ok("clic Passer : lecture terminée (skip_to_end)")
	else:
		_fail("clic Passer : lecture terminée (skip_to_end)")

	if skip_btn == null or not is_instance_valid(skip_btn) or not skip_btn.is_visible_in_tree():
		_ok("après skip : bouton Passer caché")
	else:
		_fail("après skip : bouton Passer caché")

	if continue_btn != null and continue_btn.is_visible_in_tree():
		if await _hover_is(continue_btn, continue_btn):
			_ok("après skip : Continuer reste cliquable (z-order)")
		else:
			_fail("après skip : Continuer reste cliquable (hit=%s)" % _hover_name())
	else:
		_fail("après skip : ContinueButton visible")

	var settings_after_click: Dictionary = _file_snapshot(REAL_SETTINGS)
	var save_after_click: Dictionary = _file_snapshot(REAL_SAVE)
	if (
		settings_before["exists"] == settings_after_click["exists"]
		and settings_before["mtime"] == settings_after_click["mtime"]
	):
		_ok("clic Passer : settings.cfg non modifié")
	else:
		_fail("clic Passer : settings.cfg non modifié")
	if save_before["exists"] == save_after_click["exists"] and save_before["mtime"] == save_after_click["mtime"]:
		_ok("clic Passer : save.json non modifié")
	else:
		_fail("clic Passer : save.json non modifié")

	if FileAccess.file_exists(TEST_SETTINGS):
		_fail("clic Passer : aucun settings.cfg de test écrit")
	else:
		_ok("clic Passer : aucun settings.cfg de test écrit")

	if continue_btn != null:
		continue_btn.emit_signal("pressed")
		await _wait_frames(5)

	if main.get("_combat_overlay") == null:
		_ok("Continuer ferme l'overlay")
	else:
		_fail("Continuer ferme l'overlay")

	var skip_after: Button = main.find_child("SkipCombatButton", true, false) as Button
	if skip_after == null or not skip_after.is_visible_in_tree():
		_ok("après fermeture combat : bouton Passer caché")
	else:
		_fail("après fermeture combat : bouton Passer caché")

	## Fin naturelle (skip_to_end API) : bouton aussi masqué sur l'écran de résultat.
	main.set("skip_combat_animation", false)
	var overlay2: Control = main.call("show_combat_overlay", result) as Control
	await _wait_frames(5)
	var skip2: Button = overlay2.find_child("SkipCombatButton", true, false) as Button if overlay2 != null else null
	if skip2 != null and skip2.is_visible_in_tree():
		_ok("second combat : Passer à nouveau visible")
	else:
		_fail("second combat : Passer à nouveau visible")
	if overlay2 != null and overlay2.has_method("skip_to_end"):
		overlay2.call("skip_to_end")
		await _wait_frames(3)
	var skip2_after: Button = overlay2.find_child("SkipCombatButton", true, false) as Button if overlay2 != null and is_instance_valid(overlay2) else null
	if skip2_after == null or not skip2_after.is_visible_in_tree():
		_ok("après fin combat : bouton Passer caché")
	else:
		_fail("après fin combat : bouton Passer caché")
	if overlay2 != null and is_instance_valid(overlay2):
		var cont2: Button = overlay2.find_child("ContinueButton", true, false) as Button
		if cont2 != null:
			cont2.emit_signal("pressed")
		else:
			overlay2.queue_free()
		await _wait_frames(4)

	_check_real_files_untouched(real_settings_before, real_save_before)

	main.queue_free()
	await process_frame
	_finish()


func _make_combat_result() -> Dictionary:
	var ally: RefCounted = CombatantScript.create("a", "A", "ally", "mdps", 100, 100, 40.0, 50.0)
	var enemy: RefCounted = CombatantScript.create("e", "E", "enemy", "tank", 80, 80, 10.0, 50.0)
	ally.call("set_combat_stats", 50, 0, 0, 0, 0)
	enemy.call("set_combat_stats", 0, 0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	return CombatEngineScript.run_combat([ally, enemy], rng, {"max_rounds": 3})


func _set_viewport_size(size: Vector2i) -> void:
	root.content_scale_size = size
	root.size = size
	DisplayServer.window_set_size(size)
	await process_frame
	await process_frame


func _viewport_size() -> Vector2:
	var vis: Rect2 = root.get_visible_rect()
	if vis.size.x > 2.0 and vis.size.y > 2.0:
		return vis.size
	return Vector2(root.size)


func _find_card_drop_zone(main: Control) -> Control:
	if main == null:
		return null
	var zone: Control = main.get_node_or_null("%CardDropZone") as Control
	if zone == null:
		zone = main.find_child("CardDropZone", true, false) as Control
	return zone


func _assert_skip_in_slot(main: Control, skip_btn: Button, vp: Vector2, tag: String) -> void:
	if skip_btn == null or not is_instance_valid(skip_btn):
		_fail("%s : SkipCombatButton pour placement" % tag)
		return
	var drop_zone: Control = _find_card_drop_zone(main)
	if drop_zone == null:
		_fail("%s : CardDropZone pour placement" % tag)
		return
	var slot: Rect2 = drop_zone.get_global_rect()
	var btn_rect: Rect2 = skip_btn.get_global_rect()
	var btn_center: Vector2 = btn_rect.get_center()
	var slot_center: Vector2 = slot.get_center()
	var inside: bool = slot.grow(1.0).encloses(btn_rect)
	var centered: bool = (
		absf(btn_center.x - slot_center.x) <= 4.0
		and absf(btn_center.y - slot_center.y) <= 4.0
	)
	if inside and centered and btn_rect.size.x > 8.0 and btn_rect.size.y > 8.0:
		_ok("%s : Passer centré dans CardDropZone" % tag)
	else:
		_fail(
			"%s : Passer centré dans CardDropZone (btn=%s slot=%s inside=%s centered=%s)"
			% [tag, btn_rect, slot, inside, centered]
		)

	var turn_lbl: Control = main.get_node_or_null("%TurnLabel") as Control
	var next_turn: Control = main.get_node_or_null("%NextTurnButton") as Control
	var turn_box: Control = turn_lbl.get_parent() as Control if turn_lbl != null else null
	if turn_box == null:
		turn_box = turn_lbl
	var above_turn := true
	if turn_box != null:
		var turn_r: Rect2 = turn_box.get_global_rect()
		above_turn = btn_rect.position.y + btn_rect.size.y <= turn_r.position.y + 0.5
		above_turn = above_turn and not btn_rect.intersects(turn_r)
	var above_next := true
	if next_turn != null:
		var next_r: Rect2 = next_turn.get_global_rect()
		above_next = btn_rect.position.y + btn_rect.size.y <= next_r.position.y + 0.5
		above_next = above_next and not btn_rect.intersects(next_r)
	if above_turn and above_next:
		_ok("%s : Passer au-dessus de Tour / Next Turn" % tag)
	else:
		_fail(
			"%s : Passer au-dessus de Tour / Next Turn (btn=%s turn=%s next=%s)"
			% [
				tag,
				btn_rect,
				turn_box.get_global_rect() if turn_box != null else Rect2(),
				next_turn.get_global_rect() if next_turn != null else Rect2(),
			]
		)

	var actual_vp: Vector2 = _viewport_size()
	if actual_vp.x < 2.0 or actual_vp.y < 2.0:
		actual_vp = vp
	var size_ok: bool = absf(actual_vp.x - vp.x) <= 2.0 and absf(actual_vp.y - vp.y) <= 2.0
	if size_ok:
		_ok("%s : viewport %dx%d" % [tag, int(vp.x), int(vp.y)])
	else:
		_fail("%s : viewport %dx%d (got %s)" % [tag, int(vp.x), int(vp.y), actual_vp])
	var in_right: bool = btn_center.x > actual_vp.x * 0.5
	var on_screen: bool = (
		btn_rect.position.x >= -0.5
		and btn_rect.position.y >= -0.5
		and btn_rect.position.x + btn_rect.size.x <= actual_vp.x + 0.5
		and btn_rect.position.y + btn_rect.size.y <= actual_vp.y + 0.5
	)
	if in_right and on_screen:
		_ok("%s : Passer moitié droite et dans l'écran" % tag)
	else:
		_fail(
			"%s : Passer moitié droite et dans l'écran (btn=%s vp=%s right=%s on=%s)"
			% [tag, btn_rect, actual_vp, in_right, on_screen]
		)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _hover_is(target: Control, expected: Control) -> bool:
	await _hover_at(target.get_global_rect().get_center())
	var hit: Control = root.gui_get_hovered_control()
	return _is_under(hit, expected)


func _hover_name() -> String:
	var hit: Control = root.gui_get_hovered_control()
	if hit == null:
		return "<null>"
	return str(hit.name)


func _is_under(node: Node, ancestor: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur == ancestor:
			return true
		cur = cur.get_parent()
	return false


func _hover_at(pos: Vector2) -> void:
	_push_motion(pos)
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
