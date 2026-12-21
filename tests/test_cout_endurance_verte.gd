extends SceneTree

## Coût endurance par membre à la résolution d'une verte en attente :
## combat 20 %, voyage (Category.TRAVEL hors gardien) 10 %, gardiens / autres vertes / bonus 0 %.

const WINDOW_SIZE := Vector2i(1280, 720)
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const TEST_SAVE := "user://test_cout_endurance_verte_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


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

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)

	_gs.call("restart_campaign")
	_gs.set("stairway_wall_break_force", 0)
	_unlock_post_combat_cards()

	_check_combat_gardien_20pct()
	_check_stairway_combat_20pct()
	_check_marche_forcee_net()
	_check_guardians_no_stamina_cost()
	_check_voyage_lieu_fuite()
	_check_voyage_per_member_max()
	_check_other_green_no_cost()
	_check_bonus_repas_gourde_no_cost()
	_check_floor_at_zero()
	_check_rounding()
	_check_select_cancel_no_cost()
	_check_turn_without_green()
	_check_panel_description_cost_lines()
	await _check_fiche_stamina_cost_display()
	await _check_launch_pays_travel_cost()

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


func _find_church(card_id: String) -> Variant:
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _find_location_card(step: int, card_id: String) -> Variant:
	var source: Array = LocationDecks.build_hand(step)
	for c in source:
		if c != null and str(c.id) == card_id:
			return c
	if card_id == "C00020" or card_id == "C00021":
		for d in LocationDecks.make_stairway_dilemma_cards():
			if d != null and str(d.id) == card_id:
				return d
	return null


func _unlock_post_combat_cards() -> void:
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs != null and _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _apply_stamina_all(group: Variant, stam: int, max_stam: int) -> void:
	if group == null:
		return
	for h in group.heroes:
		h.max_stamina = max_stam
		h.stamina = stam


func _prep_group_multi(stam: int = 40, max_stam: int = 100) -> Variant:
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))
	var group: Variant = _gs.call("get_active_group")
	_apply_stamina_all(group, stam, max_stam)
	group.group_action_used_this_turn = false
	group.used_card_ids = {}
	return group


func _all_stamina_equal(group: Variant, expected: int) -> bool:
	for h in group.heroes:
		if int(h.stamina) != expected:
			return false
	return true


func _stamina_list(group: Variant) -> String:
	var parts: PackedStringArray = []
	for h in group.heroes:
		parts.append(str(int(h.stamina)))
	return ",".join(parts)


func _check_combat_gardien_20pct() -> void:
	## Choisir Fée → résoudre combat_gardien_fee : chaque membre −20 %.
	var group: Variant = _prep_group_multi(100, 100)
	group.heroes[1].max_stamina = 50
	group.heroes[1].stamina = 50
	_gs.call("select_pending_group_action", _find_church("priere_collective"))
	_gs.call("resolve_turn")
	## Prière = autre verte (0 %) ; on re-fixe pour isoler le combat.
	for h in group.heroes:
		h.stamina = int(h.max_stamina)
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var combat: Variant = null
	for c in _gs.call("get_granted_action_cards") as Array:
		if c != null and str(c.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			combat = c
			break
	if combat == null:
		_fail("combat_gardien_fee : carte absente après choix Fée")
		return
	_gs.call("select_pending_group_action", combat)
	_gs.call("resolve_turn")
	var chef_ok: bool = int(group.heroes[0].stamina) == 80
	var member_ok: bool = int(group.heroes[1].stamina) == 40
	var rest_ok := true
	for i in range(2, group.heroes.size()):
		if int(group.heroes[i].stamina) != 80:
			rest_ok = false
	if chef_ok and member_ok and rest_ok:
		_ok("combat_gardien_fee : chaque membre −20 % (100→80, max50→40)")
	else:
		_fail(
			"combat_gardien_fee −20 %% (chef=%d member=%d rest_ok=%s stams=%s)"
			% [
				group.heroes[0].stamina,
				group.heroes[1].stamina,
				rest_ok,
				_stamina_list(group),
			]
		)


func _check_stairway_combat_20pct() -> void:
	## C00020 (COMBAT) → −20 % chacun.
	var group: Variant = _prep_group_multi(100, 100)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 100, 100)
	_gs.call("resolve_turn")
	var card: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00020")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	if _all_stamina_equal(group, 80):
		_ok("C00020 resolve_turn : chaque membre −20 %")
	else:
		_fail(
			"C00020 −20 %% (stams=%s)"
			% [_stamina_list(group)]
		)


func _check_marche_forcee_net() -> void:
	## Gardien Caillou : +20, sans coût −10 % → tous 50.
	var group: Variant = _prep_group_multi(30, 100)
	_gs.call("select_pending_group_action", _find_church("marche_forcee"))
	_gs.call("resolve_turn")
	if _all_stamina_equal(group, 50):
		_ok("Marche forcée : chaque membre = 30 + 20 = 50")
	else:
		_fail("Marche forcée net (stams=%s)" % _stamina_list(group))


func _check_guardians_no_stamina_cost() -> void:
	## Les 3 gardiens : coût panneau 0, et aucune déduction à resolve_turn.
	var ids: Array[String] = ["priere_collective", "marche_forcee", "veillee"]
	for card_id in ids:
		var card: Variant = _find_church(card_id)
		if card == null:
			_fail("gardien %s : carte absente" % card_id)
			continue
		if (
			int(card.panel_group_action_stamina_cost_percent()) == 0
			and str(card.panel_stamina_cost_line()) == ""
		):
			_ok("gardien %s : panel coût 0 %% et ligne vide" % card_id)
		else:
			_fail(
				"gardien %s : panel coût (pct=%s line=%s)"
				% [
					card_id,
					card.panel_group_action_stamina_cost_percent(),
					card.panel_stamina_cost_line(),
				]
			)

	for card_id in ids:
		var group: Variant = _prep_group_multi(40, 100)
		_gs.call("select_pending_group_action", _find_church(card_id))
		_gs.call("resolve_turn")
		## Caillou restaure +20 ; les deux autres n'ont pas d'effet stamina.
		var expected: int = 60 if card_id == "marche_forcee" else 40
		if _all_stamina_equal(group, expected):
			_ok("resolve_turn gardien %s : aucune déduction d'endurance" % card_id)
		else:
			_fail(
				"resolve_turn gardien %s (attendu %d, stams=%s)"
				% [card_id, expected, _stamina_list(group)]
			)


func _check_voyage_lieu_fuite() -> void:
	## C00021 Fuite (TRAVEL, pas d'effet stamina) : −10 % de max → 30.
	var group: Variant = _prep_group_multi(40, 100)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 40, 100)
	_gs.call("resolve_turn")
	var card: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00021")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	if _all_stamina_equal(group, 30):
		_ok("C00021 Fuite : chaque membre = 40 − 10 = 30")
	else:
		_fail("C00021 Fuite voyage (stams=%s)" % _stamina_list(group))


func _check_voyage_per_member_max() -> void:
	## Voyage : max 100 → −10 ; max 50 → −5 (C00021 sans gain).
	var group: Variant = _prep_group_multi(40, 100)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 40, 100)
	group.heroes[1].max_stamina = 50
	group.heroes[1].stamina = 40
	_gs.call("resolve_turn")
	var card: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00021")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	## Chef : 40−10 = 30. Membre max 50 : 40 − 5 → 35.
	var chef_ok: bool = int(group.heroes[0].stamina) == 30
	var member_ok: bool = int(group.heroes[1].stamina) == 35
	var rest_ok := true
	for i in range(2, group.heroes.size()):
		if int(group.heroes[i].stamina) != 30:
			rest_ok = false
	if chef_ok and member_ok and rest_ok:
		_ok("voyage max propre : chef −10 (max 100), membre −5 (max 50)")
	else:
		_fail(
			"voyage max propre (chef=%d member=%d rest_ok=%s)"
			% [group.heroes[0].stamina, group.heroes[1].stamina, rest_ok]
		)


func _check_panel_description_cost_lines() -> void:
	## RM-182 : ligne de coût dans panel_description() seulement (textes stockés inchangés).
	const COST_COMBAT := "Cost: −20% of max Stamina per member"
	const COST_TRAVEL := "Cost: −10% of max Stamina per member"
	_gs.call("restart_campaign")
	_gs.call("select_pending_group_action", _find_church("priere_collective"))
	_gs.call("resolve_turn")
	var combat_cards: Array = _gs.call("get_granted_action_cards") as Array
	var combat: Variant = combat_cards[0] if not combat_cards.is_empty() else null
	if combat != null and str(combat.panel_description()).ends_with(COST_COMBAT):
		_ok("panel_description combat : ligne coût −20 %")
	else:
		_fail("panel_description combat : ligne coût −20 %")
	if combat != null and not str(combat.detailed_description).contains(COST_COMBAT):
		_ok("detailed_description combat : sans ligne coût stockée")
	else:
		_fail("detailed_description combat : sans ligne coût stockée")

	var voyage: Variant = LocationDecks.make_voyage("stairway")
	_gs.set("stairway_turn_passed", true)
	var fuite: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00021")
	if voyage != null and str(voyage.panel_description()).ends_with(COST_TRAVEL):
		_ok("panel_description Voyage : ligne coût −10 %")
	else:
		_fail("panel_description Voyage : ligne coût −10 %")
	if fuite != null and str(fuite.panel_description()).ends_with(COST_TRAVEL):
		_ok("panel_description voyage (C00021) : ligne coût −10 %")
	else:
		_fail("panel_description voyage (C00021) : ligne coût −10 %")

	var question: Variant = _find_location_card(_gs.Step.WATER_CHAMBER, "C00025")
	if question != null and not str(question.panel_description()).contains("Cost: −"):
		_ok("panel_description C00025 : pas de ligne coût")
	else:
		_fail("panel_description C00025 : pas de ligne coût")


func _check_other_green_no_cost() -> void:
	## C00025 (MYSTERE) : pas de coût endurance.
	var group: Variant = _prep_group_multi(40, 100)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var card: Variant = _find_location_card(_gs.Step.WATER_CHAMBER, "C00025")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	if _all_stamina_equal(group, 40):
		_ok("C00025 (autre verte) : endurance inchangée")
	else:
		_fail("C00025 sans coût (stams=%s)" % _stamina_list(group))

	## veillee (MYSTERE) : même règle.
	group = _prep_group_multi(40, 100)
	_gs.call("select_pending_group_action", _find_church("veillee"))
	_gs.call("resolve_turn")
	if _all_stamina_equal(group, 40):
		_ok("veillee (autre verte) : endurance inchangée")
	else:
		_fail("veillee sans coût (stams=%s)" % _stamina_list(group))


func _check_bonus_repas_gourde_no_cost() -> void:
	## Bonus via activate_card : restauration / cargo, aucun coût d'endurance supplémentaire.
	var group: Variant = _prep_group_multi(40, 100)
	var repas: Variant = _find_church("repas")
	var r_repas: Dictionary = _gs.call("activate_card", repas, -1, [0]) as Dictionary
	var repas_ok: bool = (
		bool(r_repas.get("ok", false))
		and int(group.heroes[0].stamina) == int(group.heroes[0].max_stamina)
	)
	for i in range(1, group.heroes.size()):
		if int(group.heroes[i].stamina) != 40:
			repas_ok = false
	if repas_ok:
		_ok("Repas (activate_card) : 100 % endurance cible, pas de coût groupe")
	else:
		_fail(
			"Repas sans coût (stam0=%d stams=%s)"
			% [group.heroes[0].stamina, _stamina_list(group)]
		)

	group = _prep_group_multi(40, 100)
	var cargo_before: int = int(group.heroes[0].cargo_bonus)
	var gourde: Variant = _find_church("gourde")
	var r_gourde: Dictionary = _gs.call("activate_card", gourde, -1, [0]) as Dictionary
	var gourde_ok: bool = (
		bool(r_gourde.get("ok", false))
		and int(group.heroes[0].cargo_bonus) == cargo_before + 10
		and _all_stamina_equal(group, 40)
	)
	if gourde_ok:
		_ok("Gourde (activate_card) : cargo +10, endurance inchangée")
	else:
		_fail(
			"Gourde sans coût (cargo=%d stams=%s)"
			% [group.heroes[0].cargo_bonus, _stamina_list(group)]
		)


func _check_floor_at_zero() -> void:
	## Combat avec peu d'endurance → plancher 0.
	var group: Variant = _prep_group_multi(2, 100)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 2, 100)
	_gs.call("resolve_turn")
	var card: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00020")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	if _all_stamina_equal(group, 0):
		_ok("plancher endurance à 0 (combat)")
	else:
		_fail("plancher endurance à 0 (stams=%s)" % _stamina_list(group))


func _check_rounding() -> void:
	## Voyage C00021 (sans gain) : max 50 → −5 ; max 25 → −3. Combat : max 50 → −10.
	var group: Variant = _prep_group_multi(40, 50)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 40, 50)
	_gs.call("resolve_turn")
	var card: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00021")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	## 40 − 5 = 35
	var ok_travel50: bool = _all_stamina_equal(group, 35)

	group = _prep_group_multi(40, 25)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 40, 25)
	_gs.call("resolve_turn")
	card = _find_location_card(_gs.Step.STAIRWAY, "C00021")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	## 40 − 3 puis clamp max 25 → 25
	var ok_travel25: bool = _all_stamina_equal(group, 25)

	group = _prep_group_multi(50, 50)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	group = _gs.call("get_active_group")
	_apply_stamina_all(group, 50, 50)
	_gs.call("resolve_turn")
	card = _find_location_card(_gs.Step.STAIRWAY, "C00020")
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	## Coût combat 20 % de max 50 = 10 → 40.
	var ok_combat50: bool = _all_stamina_equal(group, 40)

	if ok_travel50 and ok_travel25 and ok_combat50:
		_ok("arrondi : voyage max50→5 / max25→3 ; combat max50→10")
	else:
		_fail(
			"arrondi (travel50=%s travel25=%s combat50=%s)"
			% [ok_travel50, ok_travel25, ok_combat50]
		)


func _check_select_cancel_no_cost() -> void:
	var group: Variant = _prep_group_multi(40, 100)
	var before: Array[int] = []
	for h in group.heroes:
		before.append(int(h.stamina))
	_gs.call("select_pending_group_action", _find_church("marche_forcee"))
	_gs.call("cancel_pending_group_action")
	var unchanged := true
	for i in range(group.heroes.size()):
		if int(group.heroes[i].stamina) != before[i]:
			unchanged = false
	if unchanged and not bool(_gs.call("has_pending_group_action")):
		_ok("sélection puis annulation : aucun coût")
	else:
		_fail("sélection puis annulation : aucun coût")


func _check_turn_without_green() -> void:
	var group: Variant = _prep_group_multi(40, 100)
	var before: Array[int] = []
	for h in group.heroes:
		before.append(int(h.stamina))
	_gs.call("resolve_turn")
	var unchanged := true
	for i in range(group.heroes.size()):
		if int(group.heroes[i].stamina) != before[i]:
			unchanged = false
	if unchanged:
		_ok("tour sans verte : aucune perte due au coût")
	else:
		_fail("tour sans verte : aucune perte due au coût")


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate() as Control
	root.add_child(_main)
	return _main


func _find_location(main: Control) -> Control:
	var host: Control = main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() == 0:
		return null
	return host.get_child(0) as Control


func _find_hand(loc: Control) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_detail(main: Control) -> Control:
	if main == null:
		return null
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _card_controls(hand: Control) -> Array[Control]:
	var out: Array[Control] = []
	if hand == null:
		return out
	if hand.has_method("get_card_controls"):
		for n in hand.call("get_card_controls") as Array:
			if n is Control:
				out.append(n as Control)
		return out
	for child in hand.get_children():
		if child is Control and str(child.name).begins_with("Card_"):
			out.append(child as Control)
	return out


func _find_card_index(hand: Control, card_id: String) -> int:
	var cards: Array[Control] = _card_controls(hand)
	for i in range(cards.size()):
		var data: CardData = cards[i].get_meta("card") as CardData
		if data != null and data.id == card_id:
			return i
	return -1


func _open_card_by_id(hand: Control, card_id: String) -> void:
	var idx: int = _find_card_index(hand, card_id)
	if idx < 0:
		return
	var cards: Array[Control] = _card_controls(hand)
	var node: Control = cards[idx]
	var data: CardData = node.get_meta("card") as CardData
	if data == null:
		return
	hand.emit_signal("card_clicked", data, node.get_global_rect())


func _await_detail_open(detail: Control) -> void:
	for _i in range(12):
		await process_frame
		if detail != null and detail.has_method("is_open") and bool(detail.call("is_open")):
			break
	if detail != null and detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
		await process_frame
		await process_frame


func _assert_fiche_cost(detail: Control, want_pct: int, label: String) -> void:
	var desc: Label = detail.find_child("DescriptionLabel", true, false) as Label if detail else null
	var stam_row: Control = detail.find_child("StaminaCostRow", true, false) as Control if detail else null
	var stam_icon: TextureRect = detail.find_child("StaminaCostIcon", true, false) as TextureRect if detail else null
	var stam_lbl: Label = detail.find_child("StaminaCostLabel", true, false) as Label if detail else null
	var ok := false
	if want_pct > 0:
		ok = (
			desc != null
			and desc.text.find("Cost:") < 0
			and stam_row != null
			and stam_row.visible
			and stam_icon != null
			and stam_icon.visible
			and stam_icon.texture != null
			and stam_lbl != null
			and stam_lbl.text == ("−%d %%" % want_pct)
		)
	else:
		ok = desc != null and desc.text.find("Cost:") < 0 and (stam_row == null or not stam_row.visible)
	if ok:
		_ok(label)
	else:
		_fail(label)


func _check_fiche_stamina_cost_display() -> void:
	## Fiche : logo endurance + pourcentage, sans « Coût : » dans la description.
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	var main: Control = _ensure_main()
	for _i in range(8):
		await process_frame
	var loc: Control = _find_location(main)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	if loc == null or hand == null or detail == null:
		_fail("fiche coût endurance : setup Église")
		return
	var guardian_ids: Array[String] = ["priere_collective", "marche_forcee", "veillee"]
	for gid in guardian_ids:
		_open_card_by_id(hand, gid)
		await _await_detail_open(detail)
		_assert_fiche_cost(detail, 0, "fiche gardien %s : coût endurance masqué" % gid)
		if detail.has_method("close_panel"):
			detail.call("close_panel")
		await process_frame

	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	for _i in range(6):
		await process_frame
	loc = _find_location(main)
	hand = _find_hand(loc)
	detail = _find_detail(main)
	if loc == null or hand == null or detail == null:
		_fail("fiche coût endurance : setup Escalier")
		return
	var fuite_fiche: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00021")
	var combat_fiche: Variant = _find_location_card(_gs.Step.STAIRWAY, "C00020")
	if (
		fuite_fiche != null
		and int(fuite_fiche.panel_group_action_stamina_cost_percent()) == 10
	):
		_ok("fiche voyage C00021 : coût −10 %")
	else:
		_fail("fiche voyage C00021 : coût −10 %")
	if (
		combat_fiche != null
		and int(combat_fiche.panel_group_action_stamina_cost_percent()) == 20
	):
		_ok("fiche combat C00020 : coût −20 %")
	else:
		_fail("fiche combat C00020 : coût −20 %")

	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	for _i in range(6):
		await process_frame
	loc = _find_location(main)
	hand = _find_hand(loc)
	detail = _find_detail(main)
	if loc == null or hand == null or detail == null:
		_fail("fiche coût endurance : setup Chambre d'eau")
		return
	_open_card_by_id(hand, "C00025")
	await _await_detail_open(detail)
	_assert_fiche_cost(detail, 0, "fiche C00025 : coût endurance masqué")
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame


func _check_launch_pays_travel_cost() -> void:
	## resolve_turn : même règle voyage (reperer_quais +10 − 10 %).
	_gs.call("restart_campaign")
	_ensure_main()
	for _i in range(8):
		await process_frame
	_gs.call("set_step", _gs.Step.DOCKS)
	for _i in range(6):
		await process_frame
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.stamina = 30
		h.max_stamina = 100
	var card: Variant = _find_location_card(_gs.Step.DOCKS, "reperer_quais")
	var sel: Dictionary = _gs.call("select_pending_group_action", card) as Dictionary
	if not bool(sel.get("ok", false)):
		_fail("resolve_turn voyage coût : sélection")
		return
	_gs.call("resolve_turn")
	for _i in range(8):
		await process_frame
	## +10 puis −10 → 30 pour tous.
	if _all_stamina_equal(group, 30):
		_ok("resolve_turn : voyage +10 − 10 % = net 0")
	else:
		_fail(
			"resolve_turn voyage (stams=%s)"
			% [_stamina_list(group)]
		)
