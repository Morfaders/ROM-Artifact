extends SceneTree

## Fond Escalier pendant le combat Squelette (headless, main.tscn).
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const TEST_SAVE := "user://test_fond_escalier_combat_save.json"
const TEST_SETTINGS := "user://test_fond_escalier_combat_settings.cfg"
const REAL_SAVE := "user://save.json"
const BG_STAIRWAY := "res://assets/backgrounds/escalier.jpg"
const BG_WATER := "res://assets/backgrounds/salle_eau.jpg"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame

	_gs = root.get_node_or_null("/root/GameState")
	if _gs == null:
		_fail("GameState autoload")
		_finish()
		return
	_ok("GameState autoload")

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)

	await _check_dilemma_open_keeps_stairway_background()
	await _check_dilemma_victory_background()
	await _check_dilemma_combat_flee_background()
	await _check_dilemma_defeat_background()
	await _check_dilemma_c00021_flee_background()
	await _check_next_turn_victory_background()
	await _check_next_turn_flee_background()
	await _check_next_turn_defeat_background()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
		_gs.set("stairway_wall_break_force", -1)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(TEST_SETTINGS)


func _finish() -> void:
	_cleanup()
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return null
	_main = packed.instantiate() as Control
	if _main == null:
		return null
	_main.set("settings_path", TEST_SETTINGS)
	root.add_child(_main)
	_main.set("skip_combat_animation", true)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return _main


func _prep_stairway() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.set("stairway_wall_break_force", 0)


func _dilemma_card(card_id: String) -> Variant:
	for c in LocationDecks.make_stairway_dilemma_cards():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _background_path(main: Control) -> String:
	if main == null:
		return ""
	var bg: TextureRect = main.get_node_or_null("%BackgroundImage") as TextureRect
	if bg == null or bg.texture == null:
		return ""
	return str(bg.texture.resource_path)


func _location_script(main: Control) -> String:
	if main == null:
		return ""
	var host: Control = main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() <= 0:
		return ""
	var loc: Node = host.get_child(0)
	if loc == null or loc.get_script() == null:
		return ""
	return str(loc.get_script().resource_path)


func _combat_overlay(main: Control) -> Control:
	if main == null:
		return null
	var overlay: Control = main.get("_combat_overlay") as Control
	if overlay == null or not is_instance_valid(overlay):
		return null
	return overlay


func _dilemma_overlay(main: Control) -> Control:
	if main == null:
		return null
	var overlay: Control = main.get("_dilemma_overlay") as Control
	if overlay == null or not is_instance_valid(overlay):
		return null
	return overlay


func _buff_heroes_for_victory() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = int(hero_entry.max_hp)
		if hero_entry.stats is Dictionary:
			hero_entry.stats["force"] = 400.0
			hero_entry.stats["initiative"] = 300.0
			hero_entry.stats["dexterite"] = 80.0


func _prep_heroes_for_flee() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = 1
		if hero_entry.stats is Dictionary:
			hero_entry.stats["initiative"] = 400.0
			hero_entry.stats["dexterite"] = 90.0


func _kill_heroes() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry != null:
			hero_entry.hp = 0


func _party_fled(result: Dictionary) -> bool:
	var any_fled := false
	var any_active := false
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("team", "")) != "ally":
			continue
		if bool(snap.get("fled", false)):
			any_fled = true
		elif int(snap.get("hp", 0)) > 0 and bool(snap.get("alive", true)):
			any_active = true
	return any_fled and not any_active


func _close_combat_overlay(main: Control) -> void:
	var overlay: Control = _combat_overlay(main)
	if overlay == null:
		return
	if overlay.has_method("skip_to_end"):
		overlay.call("skip_to_end")
	await _wait_frames(8)
	if not is_instance_valid(overlay):
		return
	var cont: Button = overlay.find_child("ContinueButton", true, false) as Button
	if cont != null:
		cont.pressed.emit()
	await _wait_frames(8)


func _open_stairway_dilemma_ui(main: Control) -> Control:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	await _wait_frames(6)
	var overlay: Control = _dilemma_overlay(main)
	if overlay == null:
		if main != null and main.has_method("show_dilemma_overlay"):
			overlay = main.call(
				"show_dilemma_overlay",
				"The wall is collapsing!",
				LocationDecks.make_stairway_dilemma_cards()
			) as Control
	return overlay


func _assert_stairway_visible(main: Control, label: String) -> bool:
	var bg: String = _background_path(main)
	var scene: String = _location_script(main)
	if bg == BG_STAIRWAY and scene.ends_with("stairway.gd"):
		_ok(label)
		return true
	_fail("%s (bg=%s scene=%s)" % [label, bg, scene])
	return false


func _assert_water_visible(main: Control, label: String) -> bool:
	var bg: String = _background_path(main)
	var scene: String = _location_script(main)
	if (
		bg == BG_WATER
		and scene.ends_with("water_chamber.gd")
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
	):
		_ok(label)
		return true
	_fail("%s (bg=%s scene=%s step=%s)" % [label, bg, scene, str(_gs.get("current_step"))])
	return false


func _check_dilemma_open_keeps_stairway_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(6)
	var dilemma: Control = await _open_stairway_dilemma_ui(main)
	var open: bool = (
		dilemma != null
		and dilemma.has_method("is_dilemma_open")
		and bool(dilemma.call("is_dilemma_open"))
	)
	if not open:
		_fail("dilemme Escalier ouvert")
		return
	_ok("dilemme Escalier ouvert")
	_assert_stairway_visible(main, "dilemme ouvert : fond Escalier + scène STAIRWAY")


func _check_dilemma_victory_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	await _wait_frames(6)
	_buff_heroes_for_victory()
	var dilemma: Control = _dilemma_overlay(main)
	var combat: Variant = _dilemma_card("C00020")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	await _wait_frames(8)

	var overlay: Control = _combat_overlay(main)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var reason: String = str(last.get("end_reason", "")) if last != null else ""
	if overlay == null:
		_fail("victoire dilemme C00020 : overlay ouvert (reason=%s)" % reason)
		return
	if reason != "allies_won" and reason != "heroes_won":
		_fail("victoire dilemme C00020 : allies_won (got %s)" % reason)
	else:
		_ok("victoire dilemme C00020 : overlay ouvert")
	if int(_gs.get("current_step")) != int(_gs.Step.WATER_CHAMBER):
		_fail("victoire dilemme C00020 : état WATER_CHAMBER pendant overlay")
	_assert_stairway_visible(main, "victoire dilemme C00020 pendant overlay : fond Escalier")
	await _close_combat_overlay(main)
	_assert_water_visible(main, "victoire dilemme C00020 après overlay : fond Salle d'eau")


func _check_dilemma_combat_flee_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	await _wait_frames(6)
	_prep_heroes_for_flee()
	var dilemma: Control = _dilemma_overlay(main)
	var combat: Variant = _dilemma_card("C00020")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	await _wait_frames(8)

	var overlay: Control = _combat_overlay(main)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	if overlay == null or last == null or not _party_fled(last):
		_fail(
			"fuite combat dilemme C00020 : overlay + groupe en fuite (open=%s fled=%s)"
			% [overlay != null, str(last != null and _party_fled(last))]
		)
		if overlay != null:
			await _close_combat_overlay(main)
		return
	_ok("fuite combat dilemme C00020 : overlay ouvert")
	_assert_stairway_visible(main, "fuite combat dilemme C00020 pendant overlay : fond Escalier")
	await _close_combat_overlay(main)
	_assert_water_visible(main, "fuite combat dilemme C00020 après overlay : fond Salle d'eau")


func _check_dilemma_defeat_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	await _wait_frames(6)
	_kill_heroes()
	var dilemma: Control = _dilemma_overlay(main)
	var combat: Variant = _dilemma_card("C00020")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	await _wait_frames(8)

	var overlay: Control = _combat_overlay(main)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var reason: String = str(last.get("end_reason", "")) if last != null else ""
	if overlay == null or reason != "enemies_won":
		_fail("défaite dilemme C00020 : overlay + enemies_won (open=%s reason=%s)" % [overlay != null, reason])
		if overlay != null:
			await _close_combat_overlay(main)
		return
	_ok("défaite dilemme C00020 : overlay ouvert")
	_assert_stairway_visible(main, "défaite dilemme C00020 pendant overlay : fond Escalier")
	await _close_combat_overlay(main)
	if int(_gs.get("current_step")) != int(_gs.Step.STAIRWAY):
		_fail("défaite dilemme C00020 : reste STAIRWAY (got %s)" % str(_gs.get("current_step")))
	_assert_stairway_visible(main, "défaite dilemme C00020 après overlay : fond Escalier")


func _check_dilemma_c00021_flee_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	var dilemma: Control = await _open_stairway_dilemma_ui(main)
	_assert_stairway_visible(main, "C00021 avant choix : fond Escalier")
	var flee: Variant = _dilemma_card("C00021")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", flee)
	else:
		_gs.call("resolve_dilemma_choice", flee)
	await _wait_frames(8)
	if _combat_overlay(main) != null:
		_fail("C00021 : pas d'overlay de combat")
	else:
		_ok("C00021 : pas d'overlay de combat")
	_assert_water_visible(main, "fuite dilemme C00021 : fond Salle d'eau")


func _queue_stairway_combat_card() -> bool:
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	var combat: Variant = _dilemma_card("C00020")
	var gate: Dictionary = _gs.call("select_pending_group_action", combat) as Dictionary
	return bool(gate.get("ok", false))


func _press_next_turn(main: Control) -> void:
	var next_btn: Button = main.get_node_or_null("%NextTurnButton") as Button
	if next_btn != null:
		next_btn.pressed.emit()
	elif main.has_method("_on_next_turn_pressed"):
		main.call("_on_next_turn_pressed")


func _check_next_turn_victory_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	_prep_stairway()
	await _wait_frames(6)
	_buff_heroes_for_victory()
	if not _queue_stairway_combat_card():
		_fail("victoire Next Turn C00020 : carte mise en attente")
		return
	_press_next_turn(main)
	await _wait_frames(8)
	var overlay: Control = _combat_overlay(main)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var reason: String = str(last.get("end_reason", "")) if last != null else ""
	if overlay == null:
		_fail("victoire Next Turn C00020 : overlay ouvert (reason=%s)" % reason)
		return
	_ok("victoire Next Turn C00020 : overlay ouvert")
	if int(_gs.get("current_step")) != int(_gs.Step.WATER_CHAMBER):
		_fail("victoire Next Turn C00020 : état WATER_CHAMBER pendant overlay")
	_assert_stairway_visible(main, "victoire Next Turn C00020 pendant overlay : fond Escalier")
	await _close_combat_overlay(main)
	_assert_water_visible(main, "victoire Next Turn C00020 après overlay : fond Salle d'eau")


func _check_next_turn_flee_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	_prep_stairway()
	await _wait_frames(6)
	_prep_heroes_for_flee()
	if not _queue_stairway_combat_card():
		_fail("fuite Next Turn C00020 : carte mise en attente")
		return
	_press_next_turn(main)
	await _wait_frames(8)
	var overlay: Control = _combat_overlay(main)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	if overlay == null or last == null or not _party_fled(last):
		_fail(
			"fuite Next Turn C00020 : overlay + groupe en fuite (open=%s fled=%s)"
			% [overlay != null, str(last != null and _party_fled(last))]
		)
		if overlay != null:
			await _close_combat_overlay(main)
		return
	_ok("fuite Next Turn C00020 : overlay ouvert")
	_assert_stairway_visible(main, "fuite Next Turn C00020 pendant overlay : fond Escalier")
	await _close_combat_overlay(main)
	_assert_water_visible(main, "fuite Next Turn C00020 après overlay : fond Salle d'eau")


func _check_next_turn_defeat_background() -> void:
	var main: Control = _ensure_main()
	await _wait_frames(4)
	_prep_stairway()
	await _wait_frames(6)
	_kill_heroes()
	if not _queue_stairway_combat_card():
		_fail("défaite Next Turn C00020 : carte mise en attente")
		return
	_press_next_turn(main)
	await _wait_frames(8)
	var overlay: Control = _combat_overlay(main)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var reason: String = str(last.get("end_reason", "")) if last != null else ""
	if overlay == null or reason != "enemies_won":
		_fail("défaite Next Turn C00020 : overlay + enemies_won (open=%s reason=%s)" % [overlay != null, reason])
		if overlay != null:
			await _close_combat_overlay(main)
		return
	_ok("défaite Next Turn C00020 : overlay ouvert")
	_assert_stairway_visible(main, "défaite Next Turn C00020 pendant overlay : fond Escalier")
	await _close_combat_overlay(main)
	if int(_gs.get("current_step")) != int(_gs.Step.STAIRWAY):
		_fail("défaite Next Turn C00020 : reste STAIRWAY (got %s)" % str(_gs.get("current_step")))
	_assert_stairway_visible(main, "défaite Next Turn C00020 après overlay : fond Escalier")
