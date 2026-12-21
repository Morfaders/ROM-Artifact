extends SceneTree

## Flux carte verte en attente → PendingActionSlot → consommation au Tour suivant.
## Bonus orange : activation immédiate + retrait de la main jusqu'à end_turn.

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _temp_save: String = ""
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

	_temp_save = "user://test_action_verte_attente_save.json"
	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)

	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	_gs.set("stairway_wall_break_force", 0)
	_unlock_post_combat_cards()

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		_finish()
		return
	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		_finish()
		return
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _i in range(5):
		await process_frame

	await _check_select_no_effect(main)
	await _check_fly_animation(main)
	await _check_slot_no_overlap(main)
	await _check_replace_and_cancel(main)
	await _check_next_turn_consumes(main)
	await _check_voyage_advances(main)
	await _check_bonus_immediate_and_removed(main)
	await _check_end_turn_resolves(main)
	await _check_all_locations(main)
	await _check_autoselect_single_green(main)

	main.queue_free()
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	if _saved_path != "":
		_gs.set("save_path", _saved_path)
	_finish()


func _finish() -> void:
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _unlock_post_combat_cards() -> void:
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs != null and _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _reset_to_church(main: Control) -> Control:
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	for _i in range(6):
		await process_frame
	return _find_location(main)


func _find_location(main: Control) -> Control:
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null:
		return null
	if step_host.get_child_count() == 0:
		return null
	return step_host.get_child(0) as Control


func _find_hand(loc: Control) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_detail(main: Control) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _find_slot(loc: Control) -> Control:
	if loc == null:
		return null
	return loc.get_node_or_null("PendingActionSlot") as Control


func _press_next_turn(main: Control) -> void:
	var next_btn: Button = main.get_node_or_null("%NextTurnButton") as Button
	if next_btn != null:
		next_btn.pressed.emit()
	elif _gs.has_method("resolve_turn"):
		_gs.call("resolve_turn")


func _card_controls(hand: Control) -> Array[Control]:
	var out: Array[Control] = []
	if hand == null:
		return out
	if hand.has_method("get_card_controls"):
		var nodes: Array = hand.call("get_card_controls")
		for n in nodes:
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


func _hand_has_id(hand: Control, card_id: String) -> bool:
	return _find_card_index(hand, card_id) >= 0


func _click_target_slot(detail: Control, index: int = 0) -> void:
	if detail == null:
		return
	## Assure la sélection (ne pas toggle-off si déjà présélectionné).
	var raw: Variant = detail.get("_selected_targets")
	if typeof(raw) == TYPE_ARRAY and (raw as Array).has(index):
		return
	var slot: Control = detail.find_child("TargetSlot_%d" % index, true, false) as Control
	if slot == null:
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	slot.gui_input.emit(ev)


func _open_card(hand: Control, index: int) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if index < 0 or index >= cards.size():
		return
	var node: Control = cards[index]
	var data: CardData = node.get_meta("card") as CardData
	if data == null:
		return
	hand.emit_signal("card_clicked", data, node.get_global_rect())


func _await_open(detail: Control) -> void:
	for _i in range(12):
		await process_frame
		if detail != null and detail.has_method("is_open") and bool(detail.call("is_open")):
			break
	if detail != null and detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
		await process_frame
		await process_frame


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _prep_heroes_low() -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return null
	if group.heroes.size() < 2:
		_add_start_companions()
		group = _gs.call("get_active_group")
		if group == null:
			return null
	for h in group.heroes:
		h.stamina = 30
		h.max_stamina = 100
		h.cargo_bonus = 0
		if h.has_method("recompute_stats"):
			h.recompute_stats()
		h.max_hp = 100
		h.hp = 40
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	group.bonus_used_this_turn = {}
	return group


func _snapshot_stats(group: Variant) -> Dictionary:
	var hp: int = 0
	var stam: int = 0
	var gold: int = 0
	var cargo: int = 0
	var croy: Variant = null
	if group != null and group.heroes.size() > 0:
		hp = int(group.heroes[0].hp)
		stam = int(group.heroes[0].stamina)
		gold = int(group.heroes[0].gold)
		cargo = int(group.heroes[0].cargo_bonus)
		croy = group.heroes[0].croyance
	return {
		"hp": hp,
		"stam": stam,
		"gold": gold,
		"cargo": cargo,
		"croy": croy,
		"used": bool(group.group_action_used_this_turn) if group else false,
	}


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _choose_green(main: Control, loc: Control, hand: Control, card_id: String) -> bool:
	var idx: int = _find_card_index(hand, card_id)
	if idx < 0:
		return false
	_open_card(hand, idx)
	var detail: Control = _find_detail(main)
	await _await_open(detail)
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if action_btn == null or action_btn.disabled or action_btn.text != "Choose":
		return false
	action_btn.pressed.emit()
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	return true


func _check_select_no_effect(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var group: Variant = _prep_heroes_low()
	if loc == null or hand == null or group == null:
		_fail("sélection verte : setup")
		return
	var before: Dictionary = _snapshot_stats(group)
	var count_before: int = _card_controls(hand).size()
	var ok_choose: bool = await _choose_green(main, loc, hand, "priere_collective")
	if not ok_choose:
		_fail("sélection verte : Choisir")
		return
	var after: Dictionary = _snapshot_stats(group)
	var slot: Control = _find_slot(loc)
	var pending: bool = bool(_gs.call("has_pending_group_action"))
	var gone: bool = not _hand_has_id(hand, "priere_collective")
	var slot_vis: bool = slot != null and slot.visible
	var unchanged: bool = (
		int(after["hp"]) == int(before["hp"])
		and int(after["stam"]) == int(before["stam"])
		and int(after["gold"]) == int(before["gold"])
		and int(after["cargo"]) == int(before["cargo"])
		and not bool(after["used"])
	)
	var count_after: int = _card_controls(hand).size()
	if pending and gone and slot_vis and unchanged and count_after == count_before - 1:
		_ok("sélection verte : slot visible, absente main, effet non appliqué")
	else:
		_fail(
			"sélection verte : slot visible, absente main, effet non appliqué (pending=%s gone=%s slot=%s unchanged=%s count %d→%d)"
			% [pending, gone, slot_vis, unchanged, count_before, count_after]
		)


func _check_fly_animation(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("animation vol : setup")
		return
	var idx: int = _find_card_index(hand, "marche_forcee")
	if idx < 0:
		_fail("animation vol : carte")
		return
	_open_card(hand, idx)
	var detail: Control = _find_detail(main)
	await _await_open(detail)
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if action_btn == null:
		_fail("animation vol : bouton")
		return
	action_btn.pressed.emit()
	await process_frame
	var mid_ok: bool = false
	if loc.has_method("is_pending_fly_active") and bool(loc.call("is_pending_fly_active")):
		mid_ok = true
	else:
		## Au moins une frame où le slot n'affiche pas encore la face opaque.
		var slot: Control = _find_slot(loc)
		if slot != null and slot.visible:
			var face: Control = slot.get_node_or_null("CardFace") as Control
			if face != null and face.modulate.a < 0.5:
				mid_ok = true
		## Filet : fly card encore présente sous main.
		var fly: Node = main.get_node_or_null("PendingFlyCard")
		if fly != null:
			mid_ok = true
	for _i in range(3):
		await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	var slot2: Control = _find_slot(loc)
	var final_ok: bool = (
		slot2 != null
		and slot2.visible
		and absf(slot2.size.x - 110.0) <= 2.0
		and absf(slot2.size.y - 165.0) <= 2.0
	)
	if mid_ok and final_ok:
		_ok("animation vol : frame intermédiaire puis position slot")
	else:
		_fail(
			"animation vol : frame intermédiaire puis position slot (mid=%s final=%s)"
			% [mid_ok, final_ok]
		)


func _check_slot_no_overlap(main: Control) -> void:
	## Slot centré DANS CardDropZone ; pas de chevauchement Tour / Next Turn.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	await _choose_green(main, loc, hand, "priere_collective")
	var slot: Control = _find_slot(loc)
	var turn_label: Control = main.get_node_or_null("%TurnLabel") as Control
	var next_turn: Control = main.get_node_or_null("%NextTurnButton") as Control
	var drop_zone: Control = main.get_node_or_null("%CardDropZone") as Control
	if slot == null or not slot.visible:
		_fail("slot dans CardDropZone (slot manquant)")
		return
	var sr: Rect2 = slot.get_global_rect()
	var vp: Rect2 = main.get_viewport_rect()
	var in_screen: bool = (
		sr.position.x >= -1.0
		and sr.position.y >= -1.0
		and sr.position.x + sr.size.x <= vp.size.x + 1.0
		and sr.position.y + sr.size.y <= vp.size.y + 1.0
	)
	var overlap := false
	if turn_label != null and _rects_overlap(sr, turn_label.get_global_rect()):
		overlap = true
	if next_turn != null and _rects_overlap(sr, next_turn.get_global_rect()):
		overlap = true
	var in_zone := false
	var centered := false
	if drop_zone != null and is_instance_valid(drop_zone):
		var dr: Rect2 = drop_zone.get_global_rect()
		in_zone = (
			sr.position.x >= dr.position.x - 1.0
			and sr.position.y >= dr.position.y - 1.0
			and sr.position.x + sr.size.x <= dr.position.x + dr.size.x + 1.0
			and sr.position.y + sr.size.y <= dr.position.y + dr.size.y + 1.0
		)
		var slot_cx: float = sr.position.x + sr.size.x * 0.5
		var slot_cy: float = sr.position.y + sr.size.y * 0.5
		var zone_cx: float = dr.position.x + dr.size.x * 0.5
		var zone_cy: float = dr.position.y + dr.size.y * 0.5
		centered = absf(slot_cx - zone_cx) <= 1.0 and absf(slot_cy - zone_cy) <= 1.0
	if in_screen and not overlap and in_zone and centered:
		_ok("slot dans l'écran, dans CardDropZone centré, sans chevauchement Turn")
	else:
		_fail(
			"slot dans CardDropZone centré sans chevauchement Turn (in=%s overlap=%s in_zone=%s centered=%s rect=%s)"
			% [in_screen, overlap, in_zone, centered, sr]
		)


func _check_replace_and_cancel(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	await _choose_green(main, loc, hand, "priere_collective")
	var first_gone: bool = not _hand_has_id(hand, "priere_collective")
	await _choose_green(main, loc, hand, "marche_forcee")
	var first_back: bool = _hand_has_id(hand, "priere_collective")
	var second_gone: bool = not _hand_has_id(hand, "marche_forcee")
	var pending: Variant = _gs.call("get_pending_group_action")
	var one_pending: bool = (
		pending != null and str(pending.id) == "marche_forcee" and first_back and second_gone
	)
	if first_gone and one_pending:
		_ok("remplacement : 2ᵉ verte prend le slot, 1ʳᵉ revient en main")
	else:
		_fail("remplacement : 2ᵉ verte prend le slot, 1ʳᵉ revient en main")

	## Clic slot = annulation.
	var slot: Control = _find_slot(loc)
	if slot != null:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = slot.size * 0.5
		slot.gui_input.emit(ev)
	await process_frame
	await process_frame
	var cancelled: bool = (
		not bool(_gs.call("has_pending_group_action"))
		and _hand_has_id(hand, "marche_forcee")
		and (slot == null or not slot.visible)
	)
	if cancelled:
		_ok("clic slot : annule et remet en main")
	else:
		_fail("clic slot : annule et remet en main")


func _check_next_turn_consumes(main: Control) -> void:
	## Église : Next Turn consomme la verte (sans avancer — pas DEPLACEMENT).
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var group: Variant = _prep_heroes_low()
	await _choose_green(main, loc, hand, "priere_collective")
	var before_hp: int = int(group.heroes[0].hp)
	var step_before: int = int(_gs.get("current_step"))
	_press_next_turn(main)
	for _i in range(6):
		await process_frame
	var after_hp: int = int(group.heroes[0].hp)
	var no_pending: bool = not bool(_gs.call("has_pending_group_action"))
	var step_same: bool = int(_gs.get("current_step")) == step_before
	var gid_ok: bool = str(_gs.get("guardian_id")) == "fee"
	var loc2: Control = _find_location(main)
	var slot2: Control = _find_slot(loc2)
	var slot_empty: bool = slot2 == null or not slot2.visible
	if after_hp == before_hp + 15 and no_pending and step_same and slot_empty and gid_ok:
		_ok("Next Turn : effet appliqué, slot vidé, lieu inchangé, gardien")
	else:
		_fail(
			"Next Turn : effet appliqué, slot vidé, lieu inchangé (hp %d→%d step=%s gid=%s)"
			% [before_hp, after_hp, _gs.get("current_step"), _gs.get("guardian_id")]
		)

	## Docks : Next Turn consomme DEPLACEMENT, étape inchangée (advance no-op).
	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	if _gs.has_method("set_step"):
		_gs.call("set_step", _gs.Step.DOCKS)
	for _i in range(6):
		await process_frame
	loc = _find_location(main)
	hand = _find_hand(loc)
	group = _prep_heroes_low()
	var green_id := "reperer_quais"
	var ok_docks: bool = await _choose_green(main, loc, hand, green_id)
	if not ok_docks:
		_fail("Next Turn aux Docks : sélection")
		return
	var stam_before: int = int(group.heroes[0].stamina)
	_press_next_turn(main)
	for _i in range(6):
		await process_frame
	var stam_after: int = int(group.heroes[0].stamina)
	var still_docks: bool = int(_gs.get("current_step")) == int(_gs.Step.DOCKS)
	var no_pending_docks: bool = not bool(_gs.call("has_pending_group_action"))
	loc2 = _find_location(main)
	slot2 = _find_slot(loc2)
	slot_empty = slot2 == null or not slot2.visible
	## +10 endurance puis coût −10 (10 % de max 100) → net 0 ; heroes[0] seul vérifié ici.
	if stam_after == stam_before and still_docks and no_pending_docks and slot_empty:
		_ok("Next Turn aux Docks : effet consommé, étape inchangée, slot vidé")
	else:
		_fail(
			"Next Turn aux Docks : effet consommé, étape inchangée, slot vidé (stam %d→%d)"
			% [stam_before, stam_after]
		)


func _check_voyage_advances(main: Control) -> void:
	## Voyage + Next Turn = avance (remplace l'ancien Lancer sans attente).
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	var ok_v: bool = await _choose_green(main, loc, hand, "fin_du_tour")
	if not ok_v:
		_fail("Fin du tour + Next Turn = avance (sélection)")
		return
	_press_next_turn(main)
	for _i in range(6):
		await process_frame
	if int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY):
		_ok("Fin du tour + Next Turn = avance")
	else:
		_fail("Fin du tour + Next Turn = avance (got %s)" % str(_gs.get("current_step")))


func _check_bonus_immediate_and_removed(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var group: Variant = _prep_heroes_low()
	## Mettre une verte en attente pour vérifier que les bonus marchent quand même.
	await _choose_green(main, loc, hand, "veillee")
	var pending_still: bool = bool(_gs.call("has_pending_group_action"))
	var count0: int = _card_controls(hand).size()
	var idx_repas: int = _find_card_index(hand, "repas")
	if idx_repas < 0:
		_fail("bonus Repas/Gourde immédiats + retirés")
		return
	_open_card(hand, idx_repas)
	var detail: Control = _find_detail(main)
	await _await_open(detail)
	_click_target_slot(detail, 0)
	await process_frame
	await process_frame
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var hp_before: int = int(group.heroes[0].hp)
	var hp_other: int = int(group.heroes[1].hp) if group.heroes.size() > 1 else -1
	if action_btn != null and not action_btn.disabled:
		action_btn.pressed.emit()
	for _i in range(4):
		await process_frame
	var repas_gone: bool = not _hand_has_id(hand, "repas")
	var count1: int = _card_controls(hand).size()
	var repas_effect: bool = int(group.heroes[0].hp) == int(group.heroes[0].max_hp)
	if hp_other >= 0 and int(group.heroes[1].hp) != hp_other:
		repas_effect = false
	var panel_closed: bool = detail == null or not bool(detail.call("is_open"))
	var slot: Control = _find_slot(loc)
	var not_in_slot: bool = true
	if slot != null and slot.visible:
		var face_card: Variant = _gs.call("get_pending_group_action")
		if face_card != null and str(face_card.id) == "repas":
			not_in_slot = false
	## Gourde sur héros 1 (RM130 : 1 action bonus / héros / tour ; héros 0 a eu Repas).
	var idx_gourde: int = _find_card_index(hand, "gourde")
	if idx_gourde < 0:
		_fail("bonus Repas/Gourde immédiats + retirés (gourde absente trop tôt)")
		return
	_open_card(hand, idx_gourde)
	detail = _find_detail(main)
	await _await_open(detail)
	var gourde_target: int = 1 if group.heroes.size() > 1 else 0
	_click_target_slot(detail, gourde_target)
	await process_frame
	await process_frame
	action_btn = detail.find_child("ActionButton", true, false) as Button
	var cargo_before: int = int(group.heroes[gourde_target].cargo_bonus)
	var cargo_other_idx: int = 0 if gourde_target != 0 else 1
	var cargo_other: int = (
		int(group.heroes[cargo_other_idx].cargo_bonus)
		if group.heroes.size() > cargo_other_idx
		else -1
	)
	if action_btn != null and not action_btn.disabled:
		action_btn.pressed.emit()
	for _i in range(4):
		await process_frame
	var gourde_gone: bool = not _hand_has_id(hand, "gourde")
	var count2: int = _card_controls(hand).size()
	var gourde_effect: bool = int(group.heroes[gourde_target].cargo_bonus) == cargo_before + 10
	if cargo_other >= 0 and int(group.heroes[cargo_other_idx].cargo_bonus) != cargo_other:
		gourde_effect = false
	var pending_kept: bool = pending_still and bool(_gs.call("has_pending_group_action"))
	var gate_repas: Dictionary = {}
	if hand.has_method("get_deck_cards"):
		for c in hand.call("get_deck_cards") as Array:
			if c != null and str(c.id) == "repas":
				gate_repas = _gs.call("can_activate_card", c, -1, [0]) as Dictionary
				break
	var cannot_replay: bool = not bool(gate_repas.get("ok", true))
	if (
		repas_gone
		and gourde_gone
		and repas_effect
		and gourde_effect
		and count1 == count0 - 1
		and count2 == count0 - 2
		and panel_closed
		and not_in_slot
		and pending_kept
		and cannot_replay
	):
		_ok("bonus Repas/Gourde immédiats, retirés, jamais dans le slot")
	else:
		_fail(
			"bonus Repas/Gourde immédiats, retirés, jamais dans le slot (counts %d→%d→%d)"
			% [count0, count1, count2]
		)

	## end_turn résout la verte (gardien) : bonus utilisés restent absents ; cartes gardiennes hors main.
	_gs.call("end_turn")
	for _i in range(4):
		await process_frame
	if (
		not _hand_has_id(hand, "repas")
		and not _hand_has_id(hand, "gourde")
		and not _hand_has_id(hand, "veillee")
		and str(_gs.get("guardian_id")) == "chouette"
	):
		_ok("bonus utilisés restent absents ; verte gardien résolue après end_turn")
	else:
		_fail("bonus utilisés restent absents ; verte gardien résolue après end_turn")


func _check_end_turn_resolves(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var group: Variant = _prep_heroes_low()
	var hp_before: int = int(group.heroes[0].hp)
	await _choose_green(main, loc, hand, "priere_collective")
	_gs.call("end_turn")
	for _i in range(4):
		await process_frame
	var slot: Control = _find_slot(loc)
	var ok_resolve: bool = (
		not bool(_gs.call("has_pending_group_action"))
		and int(group.heroes[0].hp) == hp_before + 15
		and str(_gs.get("guardian_id")) == "fee"
		and not _hand_has_id(hand, "priere_collective")
		and (slot == null or not slot.visible)
	)
	if ok_resolve:
		_ok("fin de tour résout l'attente (effet + gardien)")
	else:
		_fail("fin de tour résout l'attente (effet + gardien)")


func _check_all_locations(main: Control) -> void:
	## Lieux avec set : flux attente (vertes).
	var steps: Array = [
		{"step": _gs.Step.CHURCH, "id": "priere_collective", "label": "Église"},
		{"step": _gs.Step.WATER_CHAMBER, "id": "C00025", "label": "Eau"},
		{"step": _gs.Step.STAIRWAY, "id": "voyage", "label": "Escalier"},
		{"step": _gs.Step.DOCKS, "id": "reperer_quais", "label": "Docks"},
	]
	var all_ok := true
	for case in steps:
		if _gs.has_method("restart_campaign"):
			_gs.call("restart_campaign")
		if int(case["step"]) != int(_gs.Step.CHURCH):
			_gs.call("set_step", case["step"])
		## Escalier : Voyage jouable après un combat du lieu (C00020 n'est plus en main).
		if int(case["step"]) == int(_gs.Step.STAIRWAY):
			_gs.call("resolve_turn")
			_unlock_post_combat_cards()
		for _i in range(6):
			await process_frame
		var loc: Control = _find_location(main)
		var hand: Control = _find_hand(loc)
		_prep_heroes_low()
		var pending_now: Variant = _gs.call("get_pending_group_action") if _gs.has_method("get_pending_group_action") else null
		var already_pending: bool = pending_now != null and str(pending_now.id) == str(case["id"])
		var chosen: bool = already_pending or await _choose_green(main, loc, hand, str(case["id"]))
		var slot: Control = _find_slot(loc)
		var details: Array = main.find_children("CardDetailPanel", "", true, false)
		var one_panel: bool = details.size() <= 1
		var slot_ok: bool = slot != null and slot.visible and bool(_gs.call("has_pending_group_action"))
		if not (chosen and slot_ok and one_panel):
			all_ok = false
			_fail(
				"%s : flux attente + 1 CardDetailPanel (chosen=%s slot=%s panels=%d)"
				% [case["label"], chosen, slot_ok, details.size()]
			)
		else:
			_ok("%s : flux attente + 1 CardDetailPanel" % case["label"])
		if _gs.has_method("cancel_pending_group_action"):
			_gs.call("cancel_pending_group_action")
	if all_ok:
		pass


func _count_playable_greens(hand: Control) -> int:
	var n: int = 0
	if hand == null or not hand.has_method("get_cards"):
		return 0
	for entry in hand.call("get_cards") as Array:
		var card: CardData = entry as CardData
		if card == null:
			continue
		if int(card.type) != int(CardData.CardType.GROUP_ACTION):
			continue
		if _gs.has_method("is_card_locked_until_combat_ended") and bool(_gs.call("is_card_locked_until_combat_ended", card)):
			continue
		var gate: Dictionary = _gs.call("can_activate_card", card) as Dictionary
		if bool(gate.get("ok", false)):
			n += 1
	return n


func _detail_current_id(main: Control) -> String:
	var detail: Control = _find_detail(main)
	if detail == null or not detail.has_method("current_card"):
		return ""
	var card: Variant = detail.call("current_card")
	if card == null:
		return ""
	return str(card.id)


func _check_autoselect_single_green(main: Control) -> void:
	## (b) 2+ vertes jouables → aucune sélection auto.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	if loc == null or hand == null:
		_fail("autoselect (b) : setup Église")
		return
	for _i in range(6):
		await process_frame
	var playable_church: int = _count_playable_greens(hand)
	var selected_b: Variant = loc.get("selected_card")
	var open_b: bool = detail != null and detail.has_method("is_open") and bool(detail.call("is_open"))
	var pending_b: bool = bool(_gs.call("has_pending_group_action"))
	if playable_church >= 2 and selected_b == null and not open_b and not pending_b:
		_ok("autoselect (b) : 2+ vertes jouables → aucune sélection")
	else:
		_fail(
			"autoselect (b) : 2+ vertes jouables → aucune sélection (playable=%d selected=%s open=%s pending=%s)"
			% [playable_church, str(selected_b), open_b, pending_b]
		)

	## (a) 1 verte jouable → sélectionnée, non jouée.
	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	if _gs.has_method("start_souterrains_night"):
		_gs.call("start_souterrains_night")
	for _j in range(8):
		await process_frame
	loc = _find_location(main)
	hand = _find_hand(loc)
	detail = _find_detail(main)
	if loc == null or hand == null:
		_fail("autoselect (a) : setup Souterrains nuit")
		return
	var group: Variant = _gs.call("get_active_group")
	var used_before: bool = bool(group.group_action_used_this_turn) if group != null else true
	var playable_night: int = _count_playable_greens(hand)
	var selected_a: Variant = loc.get("selected_card")
	var selected_id: String = str(selected_a.id) if selected_a != null else ""
	var open_a: bool = detail != null and detail.has_method("is_open") and bool(detail.call("is_open"))
	var pending_a: bool = bool(_gs.call("has_pending_group_action"))
	var used_after: bool = bool(group.group_action_used_this_turn) if group != null else true
	var night_flag: bool = bool(_gs.get("souterrains_night_active"))
	if (
		playable_night == 1
		and selected_id == "C00030"
		and open_a
		and _detail_current_id(main) == "C00030"
		and not pending_a
		and not used_after
		and used_before == used_after
		and night_flag
	):
		_ok("autoselect (a) : 1 verte jouable → sélectionnée, non jouée")
	else:
		_fail(
			"autoselect (a) : 1 verte jouable → sélectionnée, non jouée (playable=%d selected=%s open=%s pending=%s used=%s night=%s detail=%s)"
			% [playable_night, selected_id, open_a, pending_a, used_after, night_flag, _detail_current_id(main)]
		)

	## (c) 1 verte jouable + 1 verte non jouable → la jouable est sélectionnée.
	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	_gs.call("set_step", _gs.Step.DOCKS)
	_unlock_post_combat_cards()
	for _k in range(8):
		await process_frame
	loc = _find_location(main)
	hand = _find_hand(loc)
	detail = _find_detail(main)
	if loc == null or hand == null:
		_fail("autoselect (c) : setup Docks")
		return
	if detail != null and detail.has_method("close_panel"):
		detail.call("close_panel")
	loc.set("selected_card", null)
	var playable_card: CardData = null
	var blocked_card: CardData = null
	for entry in hand.call("get_cards") as Array:
		var card_c: CardData = entry as CardData
		if card_c == null or int(card_c.type) != int(CardData.CardType.GROUP_ACTION):
			continue
		if playable_card == null:
			playable_card = card_c
		elif blocked_card == null:
			blocked_card = card_c
	if playable_card == null or blocked_card == null:
		_fail("autoselect (c) : pas assez de vertes aux Docks")
		return
	group = _gs.call("get_active_group")
	if group != null:
		group.used_card_ids[str(blocked_card.id)] = true
	## Garder la verte non jouable dans la main visible pour le cas (c).
	var mixed: Array = [playable_card, blocked_card]
	hand.set("_cards", mixed)
	loc.call("_try_autoselect_single_playable_green")
	await process_frame
	var selected_c: Variant = loc.get("selected_card")
	var selected_c_id: String = str(selected_c.id) if selected_c != null else ""
	var pending_c: bool = bool(_gs.call("has_pending_group_action"))
	var used_c: bool = bool(group.group_action_used_this_turn) if group != null else true
	var blocked_gate: Dictionary = _gs.call("can_activate_card", blocked_card) as Dictionary
	var playable_gate: Dictionary = _gs.call("can_activate_card", playable_card) as Dictionary
	if (
		selected_c_id == str(playable_card.id)
		and bool(playable_gate.get("ok", false))
		and not bool(blocked_gate.get("ok", true))
		and not pending_c
		and not used_c
	):
		_ok("autoselect (c) : 1 jouable + 1 verte non jouable → la jouable sélectionnée")
	else:
		_fail(
			"autoselect (c) : 1 jouable + 1 verte non jouable → la jouable sélectionnée (selected=%s want=%s pending=%s used=%s play_ok=%s block_ok=%s)"
			% [
				selected_c_id,
				str(playable_card.id),
				pending_c,
				used_c,
				str(playable_gate.get("ok")),
				str(blocked_gate.get("ok")),
			]
		)
