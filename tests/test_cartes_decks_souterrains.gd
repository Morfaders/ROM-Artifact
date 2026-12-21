extends SceneTree

## Decks Escalier / Salle d'eau / Souterrains + ordre des lieux (Page cartes).

const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const TEST_SAVE := "user://test_cartes_decks_souterrains_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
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
	_gs.set("stairway_wall_break_force", 0)

	_check_step_enum_and_order()
	_check_stairway_hand()
	_check_b00009_interdiction_icon()
	_check_stairway_b00009_hides_combat()
	_check_stairway_arrival_via_church_next_turn()
	_check_stairway_flag_save_load()
	await _check_stairway_scene_hand_after_next_turn()
	_check_water_hand_and_flee()
	_check_questions_gate_water()
	_check_water_voyage_turn_4()
	_check_souterrains_hand_and_night()
	_check_veilleur_prince_and_vampire()
	_check_path_water_souterrains_docks()
	_check_old_save_step_3_docks()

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


func _hand_ids(step: Variant) -> Array:
	var ids: Array = []
	for c in LocationDecks.build_hand(step):
		if c != null:
			ids.append(str(c.id))
	return ids


func _has_id(ids: Array, card_id: String) -> bool:
	return ids.has(card_id)


func _find(step: Variant, card_id: String) -> Variant:
	for c in LocationDecks.build_hand(step):
		if c != null and str(c.id) == card_id:
			return c
	if card_id == "C00020" or card_id == "C00021":
		for d in LocationDecks.make_stairway_dilemma_cards():
			if d != null and str(d.id) == card_id:
				return d
	return null


func _check_step_enum_and_order() -> void:
	## DOCKS reste 3 ; SOUTERRAINS = 4 ; parcours via STEP_ORDER.
	if int(_gs.Step.DOCKS) == 3 and int(_gs.Step.SOUTERRAINS) == 4:
		_ok("enum : DOCKS=3, SOUTERRAINS=4")
	else:
		_fail("enum : DOCKS=3, SOUTERRAINS=4")
	var order: Array = _gs.get("STEP_ORDER") as Array
	var want: Array = [
		int(_gs.Step.CHURCH),
		int(_gs.Step.STAIRWAY),
		int(_gs.Step.WATER_CHAMBER),
		int(_gs.Step.SOUTERRAINS),
		int(_gs.Step.DOCKS),
	]
	if order == want:
		_ok("STEP_ORDER : Église → Escalier → Eau → Souterrains → Docks")
	else:
		_fail("STEP_ORDER (got %s)" % str(order))
	if (
		int(_gs.call("next_step_in_order", _gs.Step.WATER_CHAMBER)) == int(_gs.Step.SOUTERRAINS)
		and int(_gs.call("next_step_in_order", _gs.Step.SOUTERRAINS)) == int(_gs.Step.DOCKS)
		and int(_gs.call("next_step_in_order", _gs.Step.DOCKS)) == int(_gs.Step.DOCKS)
	):
		_ok("next_step_in_order suit le parcours")
	else:
		_fail("next_step_in_order suit le parcours")


func _unlock_stairway_mission_cards() -> void:
	## C00020 / C00021 : seulement après un Next Turn déjà dans l'Escalier.
	if int(_gs.get("current_step")) != int(_gs.Step.STAIRWAY):
		_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")


func _check_stairway_hand() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var ids_arrive: Array = _hand_ids(_gs.Step.STAIRWAY)
	var arrive_ok := (
		_has_id(ids_arrive, "fouille_niches")
		and _has_id(ids_arrive, "B00010")
		and _has_id(ids_arrive, "B00011")
		and _has_id(ids_arrive, "voyage")
		and not _has_id(ids_arrive, "C00020")
		and not _has_id(ids_arrive, "C00021")
		and not bool(_gs.get("stairway_turn_passed"))
	)
	if arrive_ok:
		_ok("Escalier arrivée : pas de Combat/Fuite, Voyage présent")
	else:
		_fail("Escalier arrivée : pas de Combat/Fuite, Voyage présent (got %s)" % str(ids_arrive))

	_gs.call("resolve_turn")
	var ids: Array = _hand_ids(_gs.Step.STAIRWAY)
	var ok := (
		_has_id(ids, "fouille_niches")
		and _has_id(ids, "B00010")
		and _has_id(ids, "B00011")
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and _has_id(ids, "voyage")
		and not _has_id(ids, "descente_prudente")
		and not _has_id(ids, "eclaireur_marches")
		and bool(_gs.get("stairway_turn_passed"))
	)
	if ok:
		_ok("Escalier : main Page (sans descente/éclaireur)")
	else:
		_fail("Escalier : main Page (got %s)" % str(ids))
	var niches: Variant = _find(_gs.Step.STAIRWAY, "fouille_niches")
	var CardDataScript := preload("res://scripts/cards/card_data.gd")
	if (
		niches != null
		and int(niches.type) == int(CardDataScript.CardType.BONUS)
		and int(niches.category) == int(CardDataScript.Category.INTERDICTION)
	):
		_ok("B00009 fouille_niches : bonus Interdiction")
	else:
		_fail("B00009 fouille_niches : bonus Interdiction")


func _check_b00009_interdiction_icon() -> void:
	const ICON_PATH := "res://assets/cards/icon_interdiction.png"
	var CardDataScript := preload("res://scripts/cards/card_data.gd")
	var tex: Texture2D = load(ICON_PATH) as Texture2D
	if tex != null:
		_ok("icon_interdiction.png se charge en Texture2D")
	else:
		_fail("icon_interdiction.png se charge en Texture2D")
	var got_path: String = CardDataScript.category_icon_path(CardDataScript.Category.INTERDICTION)
	if got_path == ICON_PATH:
		_ok("category_icon_path(INTERDICTION) = icon_interdiction.png")
	else:
		_fail("category_icon_path(INTERDICTION) = icon_interdiction.png (got %s)" % got_path)
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var niches: Variant = _find(_gs.Step.STAIRWAY, "fouille_niches")
	if (
		niches != null
		and int(niches.type) == int(CardDataScript.CardType.BONUS)
		and int(niches.category) == int(CardDataScript.Category.INTERDICTION)
	):
		_ok("B00009 : CardType.BONUS + Category.INTERDICTION")
	else:
		_fail(
			"B00009 : CardType.BONUS + Category.INTERDICTION (type=%s cat=%s)"
			% [
				str(niches.type) if niches != null else "null",
				str(niches.category) if niches != null else "null",
			]
		)


func _check_stairway_b00009_hides_combat() -> void:
	## B00009 avant le Next Turn dans l'Escalier.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var niches: Variant = _find(_gs.Step.STAIRWAY, "fouille_niches")
	var r: Dictionary = _gs.call("activate_card", niches) as Dictionary
	_gs.call("resolve_turn")
	var ids: Array = _hand_ids(_gs.Step.STAIRWAY)
	if (
		bool(r.get("ok", false))
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and _has_id(ids, "voyage")
		and _has_id(ids, "fouille_niches")
	):
		_ok("B00009 jouée → pas de Combat/Fuite")
	else:
		_fail("B00009 jouée → pas de Combat/Fuite (ids=%s)" % str(ids))

	## B00009 après le Next Turn : Combat/Fuite restent hors main.
	_gs.call("restart_campaign")
	_gs.set("stairway_wall_break_force", 0)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	var ids_before: Array = _hand_ids(_gs.Step.STAIRWAY)
	niches = _find(_gs.Step.STAIRWAY, "fouille_niches")
	r = _gs.call("activate_card", niches) as Dictionary
	var ids_after: Array = _hand_ids(_gs.Step.STAIRWAY)
	if (
		not _has_id(ids_before, "C00020")
		and not _has_id(ids_before, "C00021")
		and bool(r.get("ok", false))
		and not _has_id(ids_after, "C00020")
		and not _has_id(ids_after, "C00021")
		and _has_id(ids_after, "voyage")
	):
		_ok("B00009 après Next Turn → Combat/Fuite hors main, Voyage présent")
	else:
		_fail(
			"B00009 après Next Turn → Combat/Fuite hors main (before=%s after=%s)"
			% [str(ids_before), str(ids_after)]
		)


func _check_stairway_arrival_via_church_next_turn() -> void:
	## Le Next Turn qui fait ARRIVER de l'Église à l'Escalier ne compte pas.
	_gs.call("restart_campaign")
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var voyage: Variant = null
	for c in LocationDecks.build_hand(_gs.Step.CHURCH):
		if c != null and str(c.id) == "fin_du_tour":
			voyage = c
			break
	_gs.call("select_pending_group_action", voyage)
	_gs.call("resolve_turn")
	var ids: Array = _hand_ids(_gs.Step.STAIRWAY)
	if (
		int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and not bool(_gs.get("stairway_turn_passed"))
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and _has_id(ids, "voyage")
	):
		_ok("Next Turn Église → Escalier : pas encore Combat/Fuite")
	else:
		_fail(
			"Next Turn Église → Escalier (step=%s flag=%s ids=%s)"
			% [str(_gs.get("current_step")), str(_gs.get("stairway_turn_passed")), str(ids)]
		)
	_gs.call("resolve_turn")
	ids = _hand_ids(_gs.Step.STAIRWAY)
	if (
		bool(_gs.get("stairway_turn_passed"))
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and _has_id(ids, "voyage")
	):
		_ok("Next Turn dans l'Escalier → Voyage, Combat/Fuite hors main")
	else:
		_fail("Next Turn dans l'Escalier → Voyage, Combat/Fuite hors main (ids=%s)" % str(ids))


func _check_stairway_flag_save_load() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	_gs.call("save_campaign")
	## restart_campaign réécrit le fichier : seulement vider l'état mémoire.
	_gs.set("stairway_turn_passed", false)
	var loaded: bool = bool(_gs.call("load_campaign"))
	var ids: Array = _hand_ids(_gs.Step.STAIRWAY)
	if (
		loaded
		and bool(_gs.get("stairway_turn_passed"))
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and _has_id(ids, "voyage")
	):
		_ok("stairway_turn_passed persisté après save/load")
	else:
		_fail(
			"stairway_turn_passed persisté (loaded=%s flag=%s ids=%s)"
			% [loaded, str(_gs.get("stairway_turn_passed")), str(ids)]
		)

	## Ancienne sauvegarde sans la clé → false.
	_gs.call("restart_campaign")
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": int(_gs.Step.STAIRWAY),
				"docks_theme": 0,
				"turn": 2,
			}
		)
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	ids = _hand_ids(_gs.Step.STAIRWAY)
	if (
		loaded
		and not bool(_gs.get("stairway_turn_passed"))
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and _has_id(ids, "voyage")
	):
		_ok("ancienne sauvegarde sans stairway_turn_passed → false")
	else:
		_fail(
			"ancienne sauvegarde sans stairway_turn_passed (flag=%s ids=%s)"
			% [str(_gs.get("stairway_turn_passed")), str(ids)]
		)


func _hand_control_ids(hand: Control) -> Array:
	var ids: Array = []
	if hand == null or not hand.has_method("get_cards"):
		return ids
	for c in hand.call("get_cards") as Array:
		if c != null:
			ids.append(str(c.id))
	return ids


func _deck_control_ids(hand: Control) -> Array:
	var ids: Array = []
	if hand == null or not hand.has_method("get_deck_cards"):
		return ids
	for c in hand.call("get_deck_cards") as Array:
		if c != null:
			ids.append(str(c.id))
	return ids


func _check_stairway_scene_hand_after_next_turn() -> void:
	## Main affichée : C00020/C00021 restent hors main après Next Turn.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var packed: PackedScene = load("res://scenes/stairway.tscn") as PackedScene
	if packed == null:
		_fail("scène Escalier : load stairway.tscn")
		return
	var loc: Control = packed.instantiate() as Control
	if loc == null:
		_fail("scène Escalier : instantiate")
		return
	root.add_child(loc)
	await process_frame
	await process_frame
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	var ids0: Array = _hand_control_ids(hand)
	var deck0: Array = _deck_control_ids(hand)
	if (
		hand != null
		and not _has_id(ids0, "C00020")
		and not _has_id(ids0, "C00021")
		and _has_id(deck0, "voyage")
	):
		_ok("scène Escalier arrivée : pas de C00020/C00021, Voyage présent")
	else:
		_fail("scène Escalier arrivée (cards=%s deck=%s)" % [str(ids0), str(deck0)])

	_gs.call("resolve_turn")
	await process_frame
	await process_frame
	var ids1: Array = _hand_control_ids(hand)
	var deck1: Array = _deck_control_ids(hand)
	if (
		is_instance_valid(loc)
		and not _has_id(ids1, "C00020")
		and not _has_id(ids1, "C00021")
		and _has_id(deck1, "voyage")
	):
		_ok("scène Escalier après Next Turn : C00020/C00021 hors main")
	else:
		_fail("scène Escalier après Next Turn (cards=%s deck=%s)" % [str(ids1), str(deck1)])

	var niches: Variant = _find(_gs.Step.STAIRWAY, "fouille_niches")
	_gs.call("activate_card", niches)
	await process_frame
	await process_frame
	var ids2: Array = _hand_control_ids(hand)
	var deck2: Array = _deck_control_ids(hand)
	if (
		not _has_id(ids2, "C00020")
		and not _has_id(ids2, "C00021")
		and _has_id(deck2, "voyage")
	):
		_ok("scène Escalier après B00009 : C00020/C00021 hors main")
	else:
		_fail("scène Escalier après B00009 (cards=%s deck=%s)" % [str(ids2), str(deck2)])

	if is_instance_valid(loc):
		loc.queue_free()
	await process_frame


func _check_water_hand_and_flee() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var ids0: Array = _hand_ids(_gs.Step.WATER_CHAMBER)
	if not _has_id(ids0, "B00012") and _has_id(ids0, "voyage"):
		_ok("Salle d'eau sans fuite : pas de B00012")
	else:
		_fail("Salle d'eau sans fuite : pas de B00012")
	## Fuite Escalier.
	_gs.call("restart_campaign")
	_unlock_stairway_mission_cards()
	var flee: Variant = _find(_gs.Step.STAIRWAY, "C00021")
	_gs.call("activate_card", flee)
	if bool(_gs.get("stairway_combat_fled")):
		_ok("C00021 : flag fuite Escalier")
	else:
		_fail("C00021 : flag fuite Escalier")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var ids1: Array = _hand_ids(_gs.Step.WATER_CHAMBER)
	if _has_id(ids1, "B00012"):
		_ok("Fuite → B00012 en Salle d'eau")
	else:
		_fail("Fuite → B00012 en Salle d'eau (ids=%s)" % str(ids1))
	## Anciennes cartes absentes.
	var gone := (
		not _has_id(ids1, "inspecter_vannes")
		and not _has_id(ids1, "traverser_bassins")
		and not _has_id(ids1, "collecter_debris")
		and not _has_id(ids1, "repas")
		and not _has_id(ids1, "gourde")
	)
	if gone:
		_ok("Salle d'eau : anciennes cartes retirées")
	else:
		_fail("Salle d'eau : anciennes cartes retirées")


func _check_questions_gate_water() -> void:
	_gs.call("restart_campaign")
	## 2 bonus le même tour : besoin de 2 héros (1 action bonus / héros).
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("activate_card", _find(_gs.Step.STAIRWAY, "B00010"))
	_gs.call("activate_card", _find(_gs.Step.STAIRWAY, "B00011"))
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var ids: Array = _hand_ids(_gs.Step.WATER_CHAMBER)
	if not _has_id(ids, "C00025") and not _has_id(ids, "C00026"):
		_ok("Questions Escalier posées → C00025/C00026 absentes")
	else:
		_fail("Questions Escalier posées → C00025/C00026 absentes (ids=%s)" % str(ids))


func _check_water_voyage_turn_4() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	_gs.set("turn", 1)
	var voyage: Variant = _find(_gs.Step.WATER_CHAMBER, "voyage")
	var gate1: Dictionary = _gs.call("can_activate_card", voyage) as Dictionary
	_gs.set("turn", 4)
	var gate4: Dictionary = _gs.call("can_activate_card", voyage) as Dictionary
	## Même après fuite (pas de combat lieu) : Tour 4 suffit.
	_gs.set("stairway_combat_fled", true)
	_gs.set("combat_ended_at_current_location", false)
	var gate_flee: Dictionary = _gs.call("can_activate_card", voyage) as Dictionary
	if (
		not bool(gate1.get("ok", true))
		and str(gate1.get("reason", "")).contains("turn 4")
		and bool(gate4.get("ok", false))
		and bool(gate_flee.get("ok", false))
	):
		_ok("Voyage Salle d'eau : Tour 4 (même sans combat du lieu)")
	else:
		_fail(
			"Voyage Salle d'eau Tour 4 (t1=%s t4=%s flee=%s)"
			% [gate1, gate4, gate_flee]
		)


func _check_souterrains_hand_and_night() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	var ids: Array = _hand_ids(_gs.Step.SOUTERRAINS)
	if (
		_has_id(ids, "C00028")
		and _has_id(ids, "C00029")
		and _has_id(ids, "B00018")
		and not _has_id(ids, "voyage")
		and not _has_id(ids, "C00027")
	):
		_ok("Souterrains entrée : C00028/29, B00018, sans Voyage trop tôt")
	else:
		_fail("Souterrains entrée (ids=%s)" % str(ids))
	var camp: Variant = _find(_gs.Step.SOUTERRAINS, "C00029")
	_gs.call("activate_card", camp)
	if bool(_gs.get("souterrains_night_active")):
		_ok("C00029 : nuit commencée")
	else:
		_fail("C00029 : nuit commencée")
	var night_ids: Array = _hand_ids(_gs.Step.SOUTERRAINS)
	if _has_id(night_ids, "B00019") and _has_id(night_ids, "C00030"):
		_ok("Nuit : B00019 + C00030")
	else:
		_fail("Nuit : B00019 + C00030 (ids=%s)" % str(night_ids))
	## Nouvelle verte le tour suivant (C00029 a consommé l'action de groupe).
	_gs.call("end_turn")
	var end_n: Variant = _find(_gs.Step.SOUTERRAINS, "C00030")
	_gs.call("activate_card", end_n)
	if not bool(_gs.get("souterrains_night_active")):
		_ok("C00030 : nuit terminée")
	else:
		_fail("C00030 : nuit terminée")
	var after_night: Array = _hand_ids(_gs.Step.SOUTERRAINS)
	if _has_id(after_night, "C00027") and not _has_id(after_night, "voyage"):
		_ok("Après C00030 : C00027 Voyage vers les Docks")
	else:
		_fail("Après C00030 : C00027 Voyage vers les Docks (ids=%s)" % str(after_night))


func _check_veilleur_prince_and_vampire() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	## API veilleur.
	var sw: Dictionary = _gs.call("set_night_watch", "prince") as Dictionary
	if bool(sw.get("ok", false)) and str(_gs.get("night_watch_hero_id")) == "prince":
		_ok("set_night_watch(prince)")
	else:
		_fail("set_night_watch(prince)")
	_gs.set("guardian_id", "chouette")
	_gs.call("start_souterrains_night")
	var action: Variant = _find(_gs.Step.SOUTERRAINS, "B00019")
	var r: Dictionary = _gs.call("activate_card", action) as Dictionary
	if bool(r.get("ok", false)) and bool(_gs.get("event_prince_dreamed")):
		_ok("Prince + Chouette : rêve")
	else:
		_fail("Prince + Chouette : rêve (%s)" % str(r))

	## Vampire observer → passif.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	_gs.call("set_night_watch", "player_group")
	var vc: Dictionary = _gs.call("veilleur_vampire_choice", "observer") as Dictionary
	_gs.call("start_souterrains_night")
	action = _find(_gs.Step.SOUTERRAINS, "B00019")
	r = _gs.call("activate_card", action) as Dictionary
	var vamp: Variant = _gs.get("player_hero")
	var has_trait := false
	if vamp != null and vamp.has_method("get_permanent_traits"):
		for t in vamp.get_permanent_traits():
			if typeof(t) == TYPE_DICTIONARY and str(t.get("id", "")) == "vampire_observed_prince_nat":
				has_trait = true
	if bool(r.get("ok", false)) and bool(vc.get("ok", false)) and has_trait:
		_ok("Vampire observer → passif permanent")
	else:
		_fail("Vampire observer → passif permanent (r=%s trait=%s)" % [r, has_trait])

	## Persistance traits.
	_gs.call("save_campaign")
	_gs.call("load_campaign")
	vamp = _gs.get("player_hero")
	has_trait = false
	if vamp != null and vamp.has_method("get_permanent_traits"):
		for t2 in vamp.get_permanent_traits():
			if typeof(t2) == TYPE_DICTIONARY and str(t2.get("id", "")) == "vampire_observed_prince_nat":
				has_trait = true
	if has_trait:
		_ok("passif vampire persisté en sauvegarde")
	else:
		_fail("passif vampire persisté en sauvegarde")


func _check_path_water_souterrains_docks() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	_gs.set("turn", 4)
	var voyage: Variant = _find(_gs.Step.WATER_CHAMBER, "voyage")
	_gs.call("select_pending_group_action", voyage)
	_gs.call("resolve_turn")
	if int(_gs.get("current_step")) == int(_gs.Step.SOUTERRAINS):
		_ok("Salle d'eau → Souterrains")
	else:
		_fail("Salle d'eau → Souterrains (got %s)" % str(_gs.get("current_step")))
	## « voyage » déjà utilisé depuis la Salle d'eau → C00028 Continuer.
	var continuer: Variant = _find(_gs.Step.SOUTERRAINS, "C00028")
	_gs.call("select_pending_group_action", continuer)
	_gs.call("resolve_turn")
	if int(_gs.get("current_step")) == int(_gs.Step.DOCKS):
		_ok("Souterrains → Docks")
	else:
		_fail("Souterrains → Docks (got %s)" % str(_gs.get("current_step")))


func _check_old_save_step_3_docks() -> void:
	_gs.call("restart_campaign")
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 3,
				"docks_theme": 0,
				"turn": 2,
			}
		)
	)
	file = null
	var loaded: bool = bool(_gs.call("load_campaign"))
	if loaded and int(_gs.get("current_step")) == int(_gs.Step.DOCKS):
		_ok("ancienne sauvegarde step=3 → Docks")
	else:
		_fail(
			"ancienne sauvegarde step=3 → Docks (loaded=%s step=%s)"
			% [loaded, str(_gs.get("current_step"))]
		)
