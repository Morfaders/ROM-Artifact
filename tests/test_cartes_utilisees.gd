extends SceneTree

## RM129 : carte utilisée (GROUP_ACTION / BONUS) absente définitivement jusqu'à restart.

const CardDataScript := preload("res://scripts/cards/card_data.gd")
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const TEST_SAVE := "user://test_cartes_utilisees_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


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
	_unlock_post_combat_cards()

	_check_group_action_persists_after_turn()
	_check_other_action_playable_next_turn()
	_check_pending_cancel_not_used()
	_check_bonus_repas_gourde_persist()
	_check_save_load_used_cards()
	_check_legacy_save_no_used()
	_check_restart_clears_used_and_guardian()

	_cleanup()
	_finish()


func _cleanup() -> void:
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


func _active_group() -> Variant:
	return _gs.call("get_active_group")


func _card_by_id_from_deck(card_id: String) -> Variant:
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == card_id:
			return c
	## C00020 / C00021 : cartes du dilemme Escalier (hors main normale).
	## Ne pas changer de lieu ici (Repas / combat du lieu courant).
	if card_id == "C00020" or card_id == "C00021":
		for dcard in LocationDecks.make_stairway_dilemma_cards():
			if dcard != null and str(dcard.id) == card_id:
				return dcard
	for c2 in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c2 != null and str(c2.id) == card_id:
			return c2
	for c3 in LocationDecks.build_hand(_gs.Step.WATER_CHAMBER):
		if c3 != null and str(c3.id) == card_id:
			return c3
	for c4 in LocationDecks.build_hand(_gs.Step.DOCKS):
		if c4 != null and str(c4.id) == card_id:
			return c4
	return null


func _make_repas() -> Variant:
	return ChurchDeck.make_repas()


func _make_gourde() -> Variant:
	return ChurchDeck.make_gourde()


func _unlock_post_combat_cards() -> void:
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs != null and _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _assert_used(card: Variant, label: String) -> void:
	var gate: Dictionary = _gs.call("can_activate_card", card) as Dictionary
	if card != null and bool(card.needs_target):
		gate = _gs.call("can_activate_card", card, -1, [0]) as Dictionary
	var held: bool = bool(_gs.call("is_card_held_out_of_hand", card))
	var refused: bool = (
		held
		and not bool(gate.get("ok", true))
		and str(gate.get("reason", "")) == "Card already used"
	)
	if refused:
		_ok(label)
	else:
		_fail(
			"%s (held=%s ok=%s reason=%s)"
			% [label, str(held), str(gate.get("ok")), str(gate.get("reason", ""))]
		)


func _check_group_action_persists_after_turn() -> void:
	_gs.call("restart_campaign")
	var card: Variant = _card_by_id_from_deck("C00020")
	if card == null:
		_fail("GROUP_ACTION résolue absente au tour suivant")
		return
	var r: Dictionary = _gs.call("activate_card", card) as Dictionary
	if not bool(r.get("ok", false)):
		_fail("GROUP_ACTION résolue absente au tour suivant (activation)")
		return
	_gs.call("resolve_turn")
	_assert_used(card, "GROUP_ACTION résolue absente au tour suivant")
	_gs.call("resolve_turn")
	_assert_used(card, "GROUP_ACTION toujours absente plus tard")


func _check_other_action_playable_next_turn() -> void:
	_gs.call("restart_campaign")
	var first: Variant = _card_by_id_from_deck("C00020")
	var other: Variant = _card_by_id_from_deck("C00021")
	if first == null or other == null:
		_fail("autre carte action jouable au tour suivant")
		return
	_gs.call("activate_card", first)
	_gs.call("resolve_turn")
	var group: Variant = _active_group()
	var flag_ok: bool = group != null and not bool(group.group_action_used_this_turn)
	var gate: Dictionary = _gs.call("can_activate_card", other) as Dictionary
	if flag_ok and bool(gate.get("ok", false)):
		_ok("autre carte action jouable au tour suivant")
	else:
		_fail(
			"autre carte action jouable (flag=%s ok=%s reason=%s)"
			% [str(flag_ok), str(gate.get("ok")), str(gate.get("reason", ""))]
		)


func _check_pending_cancel_not_used() -> void:
	_gs.call("restart_campaign")
	var card: Variant = _card_by_id_from_deck("priere_collective")
	if card == null:
		_fail("annulation ≠ utilisation")
		return
	var sel: Dictionary = _gs.call("select_pending_group_action", card) as Dictionary
	if not bool(sel.get("ok", false)):
		_fail("annulation ≠ utilisation (select)")
		return
	_gs.call("cancel_pending_group_action")
	var group: Variant = _active_group()
	var not_marked: bool = (
		group != null and not bool(group.used_card_ids.get("priere_collective", false))
	)
	var held: bool = bool(_gs.call("is_card_held_out_of_hand", card))
	var gate: Dictionary = _gs.call("can_activate_card", card) as Dictionary
	_gs.call("resolve_turn")
	var gate2: Dictionary = _gs.call("can_activate_card", card) as Dictionary
	if (
		not_marked
		and not held
		and bool(gate.get("ok", false))
		and bool(gate2.get("ok", false))
	):
		_ok("annulation ≠ utilisation (revient en main, jouable au tour suivant)")
	else:
		_fail("annulation ≠ utilisation")


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _check_bonus_repas_gourde_persist() -> void:
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	_add_start_companions()
	var repas: Variant = _make_repas()
	var gourde: Variant = _make_gourde()
	var r1: Dictionary = _gs.call("activate_card", repas, -1, [0]) as Dictionary
	var r2: Dictionary = _gs.call("activate_card", gourde, -1, [1]) as Dictionary
	if not bool(r1.get("ok", false)) or not bool(r2.get("ok", false)):
		_fail("BONUS Repas/Gourde absents au tour suivant (activation)")
		return
	_gs.call("resolve_turn")
	_assert_used(repas, "Repas absent / refusé au tour suivant")
	_assert_used(gourde, "Gourde absente / refusée au tour suivant")


func _check_save_load_used_cards() -> void:
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	var card: Variant = _card_by_id_from_deck("C00020")
	var repas: Variant = _make_repas()
	_gs.call("activate_card", card)
	_gs.call("activate_card", repas, -1, [0])
	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("save used_card_ids")
		return
	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load used_card_ids")
		return
	_ok("save→load used_card_ids")
	_assert_used(card, "GROUP_ACTION absente après load")
	_assert_used(repas, "Repas absente après load")


func _check_legacy_save_no_used() -> void:
	_gs.call("restart_campaign")
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"turn": 1,
			}
		)
	)
	file = null
	var loaded: bool = bool(_gs.call("load_campaign"))
	var group: Variant = _active_group()
	var empty: bool = (
		loaded
		and group != null
		and group.used_card_ids.is_empty()
	)
	var card: Variant = _card_by_id_from_deck("C00020")
	var gate: Dictionary = _gs.call("can_activate_card", card) as Dictionary if card else {}
	if empty and bool(gate.get("ok", false)):
		_ok("ancienne sauvegarde sans used_card_ids → rien mémorisé")
	else:
		_fail("ancienne sauvegarde sans used_card_ids → rien mémorisé")


func _check_restart_clears_used_and_guardian() -> void:
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	var gardien: Variant = _card_by_id_from_deck("priere_collective")
	var repas: Variant = _make_repas()
	_gs.call("activate_card", gardien)
	_gs.call("activate_card", repas, -1, [0])
	if str(_gs.get("guardian_id")) == "":
		_fail("restart_campaign vide used_card_ids + guardian_id (setup)")
		return
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	var group: Variant = _active_group()
	var cleared: bool = (
		group != null
		and group.used_card_ids.is_empty()
		and str(_gs.get("guardian_id")) == ""
	)
	var gate_g: Dictionary = _gs.call("can_activate_card", gardien) as Dictionary
	var gate_r: Dictionary = _gs.call("can_activate_card", repas, -1, [0]) as Dictionary
	if (
		cleared
		and bool(gate_g.get("ok", false))
		and bool(gate_r.get("ok", false))
		and not bool(_gs.call("is_card_held_out_of_hand", gardien))
		and not bool(_gs.call("is_card_held_out_of_hand", repas))
	):
		_ok("restart_campaign vide used_card_ids + guardian_id")
	else:
		_fail("restart_campaign vide used_card_ids + guardian_id")
