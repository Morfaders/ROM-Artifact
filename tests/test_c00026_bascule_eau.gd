extends SceneTree

## Salle d'eau : C00026 bascule sur card_c00026.png dès l'utilisation de B00012, sans recharger l'écran.

const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const TEST_SAVE := "user://test_c00026_bascule_eau_save.json"
const REAL_SAVE := "user://save.json"
const TEST_SETTINGS := "user://test_c00026_bascule_eau_settings.cfg"
const REAL_SETTINGS := "user://settings.cfg"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""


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

	_mm = root.get_node_or_null("/root/MusicManager")
	if _mm != null:
		_saved_settings_path = str(_mm.get("settings_path"))
		_mm.set("settings_path", TEST_SETTINGS)

	await _check_switch_on_displayed_scene()
	_finish()


func _cleanup() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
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


func _prepare_water_chamber() -> void:
	_gs.call("restart_campaign")
	## B00012 exige Nat vivante dans le groupe actif.
	_gs.call(
		"add_hero_to_group",
		int(_gs.get("active_group_index")),
		_gs.call("make_doublure_hero")
	)
	_gs.set("stairway_combat_fled", true)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)


func _check_switch_on_displayed_scene() -> void:
	_prepare_water_chamber()

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return
	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		return
	main.set("settings_path", TEST_SETTINGS)
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _i in range(6):
		await process_frame

	var loc: Control = _find_step_scene(main)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	if loc == null:
		_fail("scène Salle d'eau affichée")
		main.queue_free()
		return
	_ok("scène Salle d'eau affichée")
	if hand == null:
		_fail("CardHand Salle d'eau")
		main.queue_free()
		return
	_ok("CardHand Salle d'eau")
	if detail == null:
		_fail("CardDetailPanel")
		main.queue_free()
		return
	_ok("CardDetailPanel")

	if int(_gs.get("current_step")) != int(_gs.Step.WATER_CHAMBER):
		_fail("joueur déjà en Salle d'eau")
		main.queue_free()
		return
	_ok("joueur déjà en Salle d'eau")

	var loc_id: int = loc.get_instance_id()
	var c26_before: CardData = _find_visible_card(hand, "C00026")
	var b12: CardData = _find_visible_card(hand, "B00012")
	if c26_before == null:
		_fail("C00026 visible avant B00012")
		main.queue_free()
		return
	_ok("C00026 visible avant B00012")
	if b12 == null:
		_fail("B00012 visible (fuite Escalier, B00011 non posée)")
		main.queue_free()
		return
	_ok("B00012 visible (fuite Escalier, B00011 non posée)")

	if str(c26_before.art_path) == LocationDecks.ART_B00011:
		_ok("avant B00012 : C00026 art_path = B00011")
	else:
		_fail("avant B00012 : C00026 art_path = B00011 (got %s)" % str(c26_before.art_path))

	var face_before: String = _hand_face_tex(hand, "C00026")
	if face_before == LocationDecks.ART_B00011:
		_ok("avant B00012 : C00026 affichée dans la main = card_b00011.png")
	else:
		_fail("avant B00012 : C00026 affichée dans la main = card_b00011.png (got %s)" % face_before)

	await _open_detail(detail, c26_before)
	if _detail_face_tex(detail) == LocationDecks.ART_B00011:
		_ok("avant B00012 : panneau détail C00026 = card_b00011.png")
	else:
		_fail(
			"avant B00012 : panneau détail C00026 = card_b00011.png (got %s)"
			% _detail_face_tex(detail)
		)
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame

	var act: Dictionary = _gs.call("activate_card", b12) as Dictionary
	if bool(act.get("ok", false)) and bool(_gs.call("was_card_used", "B00012")):
		_ok("utilisation de B00012")
	else:
		_fail("utilisation de B00012 (%s)" % str(act.get("message", "")))
	await process_frame
	await process_frame

	if int(_gs.get("current_step")) != int(_gs.Step.WATER_CHAMBER):
		_fail("après B00012 : lieu inchangé")
	else:
		_ok("après B00012 : lieu inchangé")

	loc = _find_step_scene(main)
	if loc != null and loc.get_instance_id() == loc_id:
		_ok("après B00012 : écran Salle d'eau non rechargé")
	else:
		_fail("après B00012 : écran Salle d'eau non rechargé")

	hand = _find_hand(loc)
	var c26_after: CardData = _find_visible_card(hand, "C00026")
	if c26_after == null:
		_fail("C00026 encore visible après B00012")
	else:
		_ok("C00026 encore visible après B00012")
		if str(c26_after.art_path) == LocationDecks.ART_C00026:
			_ok("après B00012 : C00026 art_path = card_c00026.png")
		else:
			_fail(
				"après B00012 : C00026 art_path = card_c00026.png (got %s)"
				% str(c26_after.art_path)
			)

	var face_after: String = _hand_face_tex(hand, "C00026")
	if face_after == LocationDecks.ART_C00026:
		_ok("après B00012 : C00026 affichée dans la main = card_c00026.png")
	else:
		_fail(
			"après B00012 : C00026 affichée dans la main = card_c00026.png (got %s)"
			% face_after
		)

	if _find_visible_card(hand, "B00012") == null:
		_ok("après B00012 : B00012 retirée de la main")
	else:
		_fail("après B00012 : B00012 retirée de la main")

	if c26_after != null:
		await _open_detail(detail, c26_after)
		if _detail_face_tex(detail) == LocationDecks.ART_C00026:
			_ok("après B00012 : panneau détail C00026 = card_c00026.png")
		else:
			_fail(
				"après B00012 : panneau détail C00026 = card_c00026.png (got %s)"
				% _detail_face_tex(detail)
			)
		## Navigation : depuis C00026 vers une autre carte puis retour.
		if detail.has_method("_navigate"):
			detail.call("_navigate", 1)
			await process_frame
			detail.call("_navigate", -1)
			await process_frame
			var nav_card: Variant = detail.call("current_card") if detail.has_method("current_card") else null
			if (
				nav_card != null
				and str(nav_card.id) == "C00026"
				and _detail_face_tex(detail) == LocationDecks.ART_C00026
			):
				_ok("après B00012 : navigation panneau vers C00026 = card_c00026.png")
			else:
				_fail(
					"après B00012 : navigation panneau vers C00026 = card_c00026.png (id=%s face=%s)"
					% [
						str(nav_card.id) if nav_card != null else "null",
						_detail_face_tex(detail),
					]
				)
		if detail.has_method("close_panel"):
			detail.call("close_panel")
		await process_frame

	await _check_detail_open_during_b00012(main)
	await _check_pending_slot_during_b00012(main)

	main.queue_free()
	await process_frame


func _check_detail_open_during_b00012(main: Control) -> void:
	_prepare_water_chamber()
	for _i in range(4):
		await process_frame
	var loc: Control = _find_step_scene(main)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	var c26: CardData = _find_visible_card(hand, "C00026")
	var b12: CardData = _find_visible_card(hand, "B00012")
	if loc == null or hand == null or detail == null or c26 == null or b12 == null:
		_fail("détail ouvert : préconditions Salle d'eau")
		return
	await _open_detail(detail, c26)
	var act: Dictionary = _gs.call("activate_card", b12) as Dictionary
	if not bool(act.get("ok", false)):
		_fail("détail ouvert : utilisation de B00012")
		return
	await process_frame
	await process_frame
	var still_open: bool = detail.has_method("is_open") and bool(detail.call("is_open"))
	var cur: Variant = detail.call("current_card") if detail.has_method("current_card") else null
	if (
		still_open
		and cur != null
		and str(cur.id) == "C00026"
		and str(cur.art_path) == LocationDecks.ART_C00026
		and _detail_face_tex(detail) == LocationDecks.ART_C00026
	):
		_ok("détail C00026 ouvert : bascule immédiate après B00012")
	else:
		_fail(
			"détail C00026 ouvert : bascule immédiate après B00012 (open=%s id=%s art=%s face=%s)"
			% [
				str(still_open),
				str(cur.id) if cur != null else "null",
				str(cur.art_path) if cur != null else "null",
				_detail_face_tex(detail),
			]
		)
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame


func _check_pending_slot_during_b00012(main: Control) -> void:
	_prepare_water_chamber()
	for _i in range(4):
		await process_frame
	var loc: Control = _find_step_scene(main)
	var hand: Control = _find_hand(loc)
	var c26: CardData = _find_visible_card(hand, "C00026")
	var b12: CardData = _find_visible_card(hand, "B00012")
	if loc == null or hand == null or c26 == null or b12 == null:
		_fail("slot en attente : préconditions Salle d'eau")
		return
	var sel: Dictionary = _gs.call("select_pending_group_action", c26) as Dictionary
	if not bool(sel.get("ok", false)):
		_fail("slot en attente : C00026 mise en attente")
		return
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	if _pending_face_tex(loc) == LocationDecks.ART_B00011:
		_ok("slot C00026 avant B00012 = card_b00011.png")
	else:
		_fail("slot C00026 avant B00012 = card_b00011.png (got %s)" % _pending_face_tex(loc))

	hand = _find_hand(loc)
	b12 = _find_visible_card(hand, "B00012")
	if b12 == null:
		_fail("slot en attente : B00012 encore en main")
		return
	var act: Dictionary = _gs.call("activate_card", b12) as Dictionary
	if not bool(act.get("ok", false)):
		_fail("slot en attente : utilisation de B00012")
		return
	await process_frame
	await process_frame
	if _pending_face_tex(loc) == LocationDecks.ART_C00026:
		_ok("slot C00026 après B00012 = card_c00026.png")
	else:
		_fail("slot C00026 après B00012 = card_c00026.png (got %s)" % _pending_face_tex(loc))
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	await process_frame


func _open_detail(detail: Control, card: CardData) -> void:
	if detail == null or card == null or not detail.has_method("open_card"):
		return
	detail.call("open_card", card, Rect2(100, 100, 165, 247), 0.0)
	if detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
	await process_frame


func _find_step_scene(main: Node) -> Control:
	var host: Node = main.get_node_or_null("%StepHost")
	if host == null:
		host = main.find_child("StepHost", true, false)
	if host == null or host.get_child_count() == 0:
		return null
	return host.get_child(0) as Control


func _find_hand(loc: Node) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_detail(main: Node) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _find_visible_card(hand: Control, card_id: String) -> CardData:
	if hand == null or not hand.has_method("get_cards"):
		return null
	for c in hand.call("get_cards"):
		if c != null and str(c.id) == card_id:
			return c as CardData
	return null


func _face_tex_path(face: Control) -> String:
	if face == null:
		return ""
	var event_art: TextureRect = face.get_node_or_null("EventArt") as TextureRect
	if event_art == null or event_art.texture == null:
		return ""
	return str(event_art.texture.resource_path)


func _hand_face_tex(hand: Control, card_id: String) -> String:
	if hand == null or not hand.has_method("get_card_controls"):
		return ""
	for node in hand.call("get_card_controls"):
		var ctrl: Control = node as Control
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		var data: CardData = ctrl.get_meta("card") as CardData
		if data == null or str(data.id) != card_id:
			continue
		var face: Control = ctrl.get_node_or_null("CardFace") as Control
		if face == null:
			face = ctrl.find_child("CardFace", true, false) as Control
		return _face_tex_path(face)
	return ""


func _detail_face_tex(detail: Control) -> String:
	if detail == null:
		return ""
	var face: Control = detail.find_child("CardFace", true, false) as Control
	return _face_tex_path(face)


func _pending_face_tex(loc: Node) -> String:
	if loc == null:
		return ""
	var slot: Node = loc.get_node_or_null("PendingActionSlot")
	if slot == null:
		slot = loc.find_child("PendingActionSlot", true, false)
	if slot == null:
		return ""
	var face: Control = slot.get_node_or_null("CardFace") as Control
	return _face_tex_path(face)
