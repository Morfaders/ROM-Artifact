extends SceneTree

## UI veilleur de nuit Souterrains : choix obligatoire + B00019.

const WINDOW_SIZE := Vector2i(1280, 720)
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const TEST_SAVE := "user://test_souterrains_night_watch_ui_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = WINDOW_SIZE
	root.size = WINDOW_SIZE
	DisplayServer.window_set_size(WINDOW_SIZE)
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

	await _check_camp_opens_watch_overlay()
	await _check_prince_watch_then_b00019()
	await _check_vampire_watch_then_b00019()
	await _check_b00019_without_watch_opens_ui()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)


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


func _find(step: Variant, card_id: String) -> Variant:
	for c in LocationDecks.build_hand(step):
		if c != null and str(c.id) == card_id:
			return c
	return null


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return null
	_main = packed.instantiate() as Control
	if _main == null:
		return null
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return _main


func _prep_souterrains() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)


func _overlay() -> Control:
	if _main == null or not is_instance_valid(_main):
		return null
	return _main.get("_dilemma_overlay") as Control


func _overlay_open() -> bool:
	var overlay: Control = _overlay()
	return (
		overlay != null
		and is_instance_valid(overlay)
		and overlay.has_method("is_dilemma_open")
		and bool(overlay.call("is_dilemma_open"))
	)


func _displayed_ids(overlay: Control) -> Array:
	var ids: Array = []
	if overlay == null or not overlay.has_method("get_displayed_cards"):
		return ids
	for c in overlay.call("get_displayed_cards") as Array:
		if c != null:
			ids.append(str(c.id))
	return ids


func _displayed_names(overlay: Control) -> Array:
	var names: Array = []
	if overlay == null or not overlay.has_method("get_displayed_cards"):
		return names
	for c in overlay.call("get_displayed_cards") as Array:
		if c != null:
			names.append(str(c.name))
	return names


func _click_slot(overlay: Control, card_id: String) -> void:
	var slot: Control = overlay.find_child("DilemmaCard_%s" % card_id, true, false) as Control
	if slot == null:
		return
	var mb := InputEventMouseButton.new()
	mb.pressed = true
	mb.button_index = MOUSE_BUTTON_LEFT
	slot.gui_input.emit(mb)


func _finish_anim(overlay: Control) -> void:
	if overlay != null and overlay.has_method("finish_animation_for_test"):
		overlay.call("finish_animation_for_test")


func _emit_escape(overlay: Control) -> void:
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	if overlay.has_method("_input"):
		overlay.call("_input", esc)


func _choose_via_ui(card_id: String) -> bool:
	var overlay: Control = _overlay()
	if overlay == null or not _overlay_open():
		return false
	_click_slot(overlay, card_id)
	await process_frame
	_finish_anim(overlay)
	await process_frame
	if overlay.has_method("confirm_inspected_card"):
		overlay.call("confirm_inspected_card")
	else:
		var choose: Button = overlay.find_child("ChooseButton", true, false) as Button
		if choose == null:
			choose = overlay.find_child("ActionButton", true, false) as Button
		if choose != null:
			choose.pressed.emit()
	for _i in range(6):
		await process_frame
	return true


func _wait_overlay() -> void:
	for _i in range(8):
		await process_frame


func _check_camp_opens_watch_overlay() -> void:
	_prep_souterrains()
	var main: Control = _ensure_main()
	await _wait_overlay()
	var camp: Variant = _find(_gs.Step.SOUTERRAINS, "C00029")
	_gs.call("select_pending_group_action", camp)
	_gs.call("resolve_turn")
	await _wait_overlay()
	var overlay: Control = _overlay()
	var ids: Array = _displayed_ids(overlay)
	var names: Array = _displayed_names(overlay)
	var title: Label = overlay.find_child("TitleLabel", true, false) as Label if overlay != null else null
	var subtitle: Label = overlay.find_child("SubtitleLabel", true, false) as Label if overlay != null else null
	var pending: bool = bool(_gs.call("has_pending_night_watch_ui")) if _gs.has_method("has_pending_night_watch_ui") else false
	var open_ok: bool = _overlay_open()
	if open_ok:
		_emit_escape(overlay)
		await process_frame
	var still_open: bool = _overlay_open()
	var next_blocked: Dictionary = {}
	if main != null and main.has_method("_on_next_turn_pressed"):
		var turn_before: int = int(_gs.get("turn"))
		main.call("_on_next_turn_pressed")
		next_blocked = {"turn_same": int(_gs.get("turn")) == turn_before}
	var ok := (
		bool(_gs.get("souterrains_night_active"))
		and pending
		and open_ok
		and still_open
		and ids.has("prince")
		and ids.has("player_group")
		and ids.has("doublure")
		and names.has("The Prince")
		and names.has("Player Group")
		and names.has("Nat")
		and title != null
		and title.text == "Choose who stays on watch."
		and subtitle != null
		and subtitle.text == "Mandatory choice"
		and bool(next_blocked.get("turn_same", false))
		and str(_gs.get("night_watch_hero_id")) == ""
	)
	if ok:
		_ok("C00029 : overlay veilleur obligatoire (Prince / Groupe du joueur / Nat)")
	else:
		_fail(
			"C00029 overlay (night=%s pending=%s open=%s still=%s ids=%s names=%s title=%s sub=%s turn_same=%s watch=%s)"
			% [
				str(_gs.get("souterrains_night_active")),
				pending,
				open_ok,
				still_open,
				str(ids),
				str(names),
				title.text if title != null else "null",
				subtitle.text if subtitle != null else "null",
				str(next_blocked.get("turn_same", false)),
				str(_gs.get("night_watch_hero_id")),
			]
		)


func _check_prince_watch_then_b00019() -> void:
	_prep_souterrains()
	_gs.set("guardian_id", "chouette")
	var main: Control = _ensure_main()
	await _wait_overlay()
	var camp: Variant = _find(_gs.Step.SOUTERRAINS, "C00029")
	_gs.call("select_pending_group_action", camp)
	_gs.call("resolve_turn")
	await _wait_overlay()
	if not await _choose_via_ui("prince"):
		_fail("Prince : choix UI veilleur")
		return
	var watch_ok: bool = str(_gs.get("night_watch_hero_id")) == "prince"
	var overlay_closed: bool = not _overlay_open()
	var pending_cleared: bool = (
		not _gs.has_method("has_pending_night_watch_ui")
		or not bool(_gs.call("has_pending_night_watch_ui"))
	)
	if watch_ok and overlay_closed and pending_cleared:
		_ok("UI : veilleur Le Prince choisi")
	else:
		_fail(
			"UI prince (watch=%s closed=%s pending=%s)"
			% [str(_gs.get("night_watch_hero_id")), overlay_closed, not pending_cleared]
		)
		return
	var action: Variant = _find(_gs.Step.SOUTERRAINS, "B00019")
	var r: Dictionary = _gs.call("activate_card", action) as Dictionary
	var msg: String = str(r.get("message", ""))
	if (
		bool(r.get("ok", false))
		and msg.find("no watcher chosen") < 0
		and bool(_gs.get("event_prince_dreamed"))
	):
		_ok("B00019 prince : résolu sans « aucun veilleur choisi »")
	else:
		_fail("B00019 prince (r=%s dreamed=%s)" % [str(r), str(_gs.get("event_prince_dreamed"))])
	if main == null:
		_fail("B00019 prince : main")


func _check_vampire_watch_then_b00019() -> void:
	_prep_souterrains()
	_ensure_main()
	await _wait_overlay()
	var camp: Variant = _find(_gs.Step.SOUTERRAINS, "C00029")
	_gs.call("select_pending_group_action", camp)
	_gs.call("resolve_turn")
	await _wait_overlay()
	if not await _choose_via_ui("player_group"):
		_fail("Vampire : choix UI veilleur")
		return
	var overlay: Control = _overlay()
	var ids: Array = _displayed_ids(overlay)
	var names: Array = _displayed_names(overlay)
	var vampire_overlay: bool = (
		_overlay_open()
		and str(_gs.get("night_watch_hero_id")) == "player_group"
		and ids.has("chasser")
		and ids.has("prier")
		and ids.has("observer")
		and names.has("Hunt")
		and names.has("Pray")
		and names.has("Observe")
	)
	if vampire_overlay:
		_ok("UI : vampire choisi → Chasser / Prier / Observer")
	else:
		_fail(
			"UI vampire overlay (open=%s watch=%s ids=%s names=%s)"
			% [_overlay_open(), str(_gs.get("night_watch_hero_id")), str(ids), str(names)]
		)
		return
	if not await _choose_via_ui("observer"):
		_fail("Vampire : choix UI Observer")
		return
	var choice_ok: bool = str(_gs.get("vampire_watch_choice")) == "observer"
	var closed: bool = not _overlay_open()
	if choice_ok and closed:
		_ok("UI : vampire Observer choisi")
	else:
		_fail("UI observer (choice=%s closed=%s)" % [str(_gs.get("vampire_watch_choice")), closed])
		return
	var action: Variant = _find(_gs.Step.SOUTERRAINS, "B00019")
	var r: Dictionary = _gs.call("activate_card", action) as Dictionary
	var msg: String = str(r.get("message", ""))
	var vamp: Variant = _gs.get("player_hero")
	var has_trait := false
	if vamp != null and vamp.has_method("get_permanent_traits"):
		for t in vamp.get_permanent_traits():
			if typeof(t) == TYPE_DICTIONARY and str(t.get("id", "")) == "vampire_observed_prince_nat":
				has_trait = true
	if (
		bool(r.get("ok", false))
		and msg.find("no watcher chosen") < 0
		and msg.find("no choice") < 0
		and has_trait
	):
		_ok("B00019 vampire : résolu sans « aucun veilleur choisi »")
	else:
		_fail("B00019 vampire (r=%s trait=%s)" % [str(r), has_trait])


func _check_b00019_without_watch_opens_ui() -> void:
	_prep_souterrains()
	_gs.call("start_souterrains_night")
	_ensure_main()
	await _wait_overlay()
	## start_souterrains_night seul ne force pas l'UI ; B00019 si.
	if _overlay_open():
		_fail("Nuit sans C00029 : overlay déjà ouvert")
		return
	_ok("Nuit sans C00029 : pas d'overlay tant que B00019 n'est pas jouée")
	var action: Variant = _find(_gs.Step.SOUTERRAINS, "B00019")
	var blocked: Dictionary = _gs.call("activate_card", action) as Dictionary
	await _wait_overlay()
	var overlay: Control = _overlay()
	var ids: Array = _displayed_ids(overlay)
	var still_unused: bool = not bool(_gs.call("was_card_used", "B00019"))
	if (
		not bool(blocked.get("ok", true))
		and _overlay_open()
		and ids.has("prince")
		and still_unused
	):
		_ok("B00019 sans veilleur : overlay ouvert, carte non consommée")
	else:
		_fail(
			"B00019 sans veilleur (ok=%s open=%s ids=%s used=%s)"
			% [str(blocked.get("ok", true)), _overlay_open(), str(ids), not still_unused]
		)
		return
	if not await _choose_via_ui("prince"):
		_fail("B00019 : choix UI après interception")
		return
	var used: bool = bool(_gs.call("was_card_used", "B00019"))
	var msg_ok: bool = str(_gs.get("night_watch_hero_id")) == "prince"
	if used and msg_ok and not _overlay_open():
		_ok("B00019 après choix UI prince : carte résolue")
	else:
		_fail(
			"B00019 après choix UI (used=%s watch=%s open=%s)"
			% [used, str(_gs.get("night_watch_hero_id")), _overlay_open()]
		)
