extends SceneTree

## RM179 — Repas et Voyage jouables seulement après un combat terminé dans le lieu courant.

const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const TEST_SAVE := "user://test_rm179_repas_voyage_apres_combat_save.json"
const REAL_SAVE := "user://save.json"
const LOCK_REASON := "Available after a combat"
const DRAG_KIND := "group_action_card"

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

	_gs.call("restart_campaign")

	await _check_locked_before_combat()
	_check_other_cards_available_before_combat()
	_check_unlocked_after_combat_mark()
	_check_locked_again_after_step_change()
	await _check_ui_absent_until_combat()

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


func _repas() -> Variant:
	return ChurchDeck.make_repas()


func _voyage() -> Variant:
	return LocationDecks.make_voyage("stairway")


func _fin_du_tour() -> Variant:
	return LocationDecks.make_fin_du_tour()


func _assert_locked(card: Variant, label: String) -> void:
	var gate: Dictionary = _gs.call("can_activate_card", card, -1, [0] if card != null and bool(card.needs_target) else []) as Dictionary
	var locked_flag: bool = bool(_gs.call("is_card_locked_until_combat_ended", card))
	var ok_gate: bool = (
		not bool(gate.get("ok", true))
		and str(gate.get("reason", "")) == LOCK_REASON
		and locked_flag
	)
	if ok_gate:
		_ok(label)
	else:
		_fail(
			"%s (ok=%s reason=%s locked=%s)"
			% [label, str(gate.get("ok")), str(gate.get("reason")), str(locked_flag)]
		)


func _assert_unlocked(card: Variant, label: String) -> void:
	var targets: Array = [0] if card != null and bool(card.needs_target) else []
	var gate: Dictionary = _gs.call("can_activate_card", card, -1, targets) as Dictionary
	var locked_flag: bool = bool(_gs.call("is_card_locked_until_combat_ended", card))
	if bool(gate.get("ok", false)) and not locked_flag:
		_ok(label)
	else:
		_fail(
			"%s (ok=%s reason=%s locked=%s)"
			% [label, str(gate.get("ok")), str(gate.get("reason")), str(locked_flag)]
		)


func _check_locked_before_combat() -> void:
	if not bool(_gs.get("combat_ended_at_current_location")):
		_ok("avant combat : combat_ended_at_current_location == false")
	else:
		_fail("avant combat : combat_ended_at_current_location == false")
	_assert_locked(_repas(), "avant combat : Repas can_activate refusé")
	_assert_locked(_voyage(), "avant combat : Voyage can_activate refusé")
	_assert_locked(_fin_du_tour(), "avant combat : Fin du tour can_activate refusé")
	var sel: Dictionary = _gs.call("select_pending_group_action", _voyage()) as Dictionary
	if not bool(sel.get("ok", true)) and str(sel.get("reason", "")) == LOCK_REASON:
		_ok("avant combat : select_pending Voyage refusé")
	else:
		_fail("avant combat : select_pending Voyage refusé (%s)" % str(sel))
	var sel_fin: Dictionary = _gs.call("select_pending_group_action", _fin_du_tour()) as Dictionary
	if not bool(sel_fin.get("ok", true)) and str(sel_fin.get("reason", "")) == LOCK_REASON:
		_ok("avant combat : select_pending Fin du tour refusé")
	else:
		_fail("avant combat : select_pending Fin du tour refusé (%s)" % str(sel_fin))


func _check_other_cards_available_before_combat() -> void:
	var gourde: Variant = ChurchDeck.make_gourde()
	var gate_g: Dictionary = _gs.call("can_activate_card", gourde, -1, [0]) as Dictionary
	var priere: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "priere_collective":
			priere = c
			break
	var gate_p: Dictionary = {}
	if priere != null:
		gate_p = _gs.call("can_activate_card", priere) as Dictionary
	if bool(gate_g.get("ok", false)) and bool(gate_p.get("ok", false)):
		_ok("avant combat : Gourde et prière_collective disponibles")
	else:
		_fail(
			"avant combat : autres cartes (gourde=%s priere=%s)"
			% [str(gate_g.get("ok")), str(gate_p.get("ok"))]
		)


func _check_unlocked_after_combat_mark() -> void:
	_gs.call("mark_combat_ended_at_current_location")
	if bool(_gs.get("combat_ended_at_current_location")):
		_ok("après mark : combat_ended_at_current_location == true")
	else:
		_fail("après mark : combat_ended_at_current_location == true")
	_assert_unlocked(_repas(), "après combat : Repas disponible")
	_assert_unlocked(_voyage(), "après combat : Voyage disponible")
	_assert_unlocked(_fin_du_tour(), "après combat : Fin du tour disponible")
	var sel: Dictionary = _gs.call("select_pending_group_action", _voyage()) as Dictionary
	if bool(sel.get("ok", false)):
		_ok("après combat : select_pending Voyage ok")
		_gs.call("cancel_pending_group_action")
	else:
		_fail("après combat : select_pending Voyage ok (%s)" % str(sel))
	var sel_fin: Dictionary = _gs.call("select_pending_group_action", _fin_du_tour()) as Dictionary
	if bool(sel_fin.get("ok", false)):
		_ok("après combat : select_pending Fin du tour ok")
		_gs.call("cancel_pending_group_action")
	else:
		_fail("après combat : select_pending Fin du tour ok (%s)" % str(sel_fin))


func _check_locked_again_after_step_change() -> void:
	_gs.call("set_step", _gs.Step.STAIRWAY)
	if not bool(_gs.get("combat_ended_at_current_location")):
		_ok("changement de lieu : flag remis à false")
	else:
		_fail("changement de lieu : flag remis à false")
	_assert_locked(_repas(), "après changement de lieu : Repas indisponible")
	_assert_locked(LocationDecks.make_voyage("water_chamber"), "après changement de lieu : Voyage indisponible")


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


func _find_location(main: Control) -> Control:
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null or step_host.get_child_count() == 0:
		return null
	return step_host.get_child(0) as Control


func _find_hand(loc: Control) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_card_ctrl(hand: Control, card_id: String) -> Control:
	if hand == null or not hand.has_method("get_card_controls"):
		return null
	for node in hand.call("get_card_controls") as Array:
		if node == null or not (node is Control):
			continue
		var data: CardData = (node as Control).get_meta("card") as CardData
		if data != null and str(data.id) == card_id:
			return node as Control
	return null


func _check_ui_absent_until_combat() -> void:
	_gs.call("restart_campaign")
	var main: Control = _ensure_main()
	if main == null:
		_fail("UI : main.tscn")
		return
	for _i in range(6):
		await process_frame

	var loc: Control = _find_location(main)
	var hand: Control = _find_hand(loc)
	if loc == null or hand == null:
		_fail("UI : lieu / main")
		return

	## Avant combat : absentes de la main (pas grisées / pas de placeholder).
	var voyage_node: Control = _find_card_ctrl(hand, "voyage")
	var fin_node: Control = _find_card_ctrl(hand, "fin_du_tour")
	var repas_node: Control = _find_card_ctrl(hand, "repas")
	if voyage_node == null and fin_node == null and repas_node == null:
		_ok("UI avant combat : Repas, Voyage et Fin du tour absents de la main")
	else:
		_fail(
			"UI avant combat : absents (voyage=%s fin=%s repas=%s)"
			% [str(voyage_node != null), str(fin_node != null), str(repas_node != null)]
		)

	## Dépôt refusé même avec une carte fabriquée (gate GameState).
	var drop_ok := true
	if loc.has_method("can_drop_group_action_card"):
		var payload := {
			"kind": DRAG_KIND,
			"card": _fin_du_tour(),
			"source_rect": Rect2(0, 0, 10, 10),
		}
		drop_ok = not bool(loc.call("can_drop_group_action_card", payload))
	if drop_ok:
		_ok("UI avant combat : dépôt Fin du tour refusé")
	else:
		_fail("UI avant combat : dépôt Fin du tour refusé")

	## Après fin de combat (mark) : présentes + modulate normal.
	_gs.call("mark_combat_ended_at_current_location")
	for _j in range(4):
		await process_frame
	voyage_node = _find_card_ctrl(hand, "voyage")
	fin_node = _find_card_ctrl(hand, "fin_du_tour")
	repas_node = _find_card_ctrl(hand, "repas")
	var unlocked_visual := (
		voyage_node == null
		and fin_node != null
		and repas_node != null
		and fin_node.modulate.is_equal_approx(Color(1, 1, 1, 1))
		and repas_node.modulate.is_equal_approx(Color(1, 1, 1, 1))
	)
	var gate_v: Dictionary = _gs.call("can_activate_card", _fin_du_tour()) as Dictionary
	var gate_r: Dictionary = _gs.call("can_activate_card", _repas(), -1, [0]) as Dictionary
	if unlocked_visual and bool(gate_v.get("ok", false)) and bool(gate_r.get("ok", false)):
		_ok("UI après combat : Repas/Fin du tour présents et jouables")
	else:
		_fail(
			"UI après combat : présents / jouables (voyage=%s fin=%s repas=%s gate_v=%s gate_r=%s)"
			% [
				str(voyage_node != null),
				str(fin_node != null),
				str(repas_node != null),
				str(gate_v.get("ok")),
				str(gate_r.get("ok")),
			]
		)

	## Changement de lieu → de nouveau absentes.
	_gs.call("set_step", _gs.Step.STAIRWAY)
	for _k in range(6):
		await process_frame
	loc = _find_location(main)
	hand = _find_hand(loc)
	voyage_node = _find_card_ctrl(hand, "voyage")
	repas_node = _find_card_ctrl(hand, "repas")
	var relocked := (
		voyage_node == null
		and repas_node == null
		and not bool(_gs.get("combat_ended_at_current_location"))
	)
	if relocked:
		_ok("UI après changement de lieu : de nouveau absentes")
	else:
		_fail(
			"UI après changement de lieu : de nouveau absentes (voyage=%s repas=%s flag=%s)"
			% [
				str(voyage_node != null),
				str(repas_node != null),
				str(_gs.get("combat_ended_at_current_location")),
			]
		)
