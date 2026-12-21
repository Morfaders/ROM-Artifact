extends SceneTree

## Panneau description unifié : header, EffectChips, cibles, BottomBar.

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

	_temp_save = "user://test_panneau_bonus_save.json"
	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)

	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")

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
	for _i in range(6):
		await process_frame

	await _check_bonus_panel_at_step(main, _gs.Step.CHURCH, "Église")
	await _check_bonus_panel_at_step(main, _gs.Step.DOCKS, "Docks")
	await _check_green_panels(main)
	await _check_guardians(main)
	await _check_cost_visibility(main)
	await _check_nav_toggle(main)
	await _check_sizes_and_close_geometry(main)
	await _check_activate_bonus(main)
	await _check_target_preselection(main)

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


func _close_detail(detail: Control) -> void:
	if detail != null and detail.has_method("close_panel"):
		detail.call("close_panel")
	for _i in range(4):
		await process_frame


func _unlock_post_combat_cards() -> void:
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs != null and _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _goto_step(main: Control, step: Variant) -> Control:
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	if int(step) == int(_gs.Step.CHURCH):
		if _gs.has_method("restart_campaign"):
			_gs.call("restart_campaign")
	else:
		_gs.call("set_step", step)
	_unlock_post_combat_cards()
	for _i in range(6):
		await process_frame
	return _find_location(main)


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _prep_heroes() -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return null
	if group.heroes.size() < 2:
		_add_start_companions()
		group = _gs.call("get_active_group")
		if group == null:
			return null
	for h in group.heroes:
		h.stamina = 40
		h.max_stamina = 100
		h.cargo_bonus = 0
		h.bonus_action_used_this_turn = false
		if h.has_method("recompute_stats"):
			h.recompute_stats()
		h.max_hp = 100
		h.hp = 50
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	group.bonus_used_this_turn = {}
	group.used_card_ids = {}
	return group


func _selected_target_indices(detail: Control) -> Array:
	var raw: Variant = detail.get("_selected_targets") if detail != null else null
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for t in raw as Array:
		out.append(int(t))
	return out


func _fill_hero_item_slots(hero: Variant) -> void:
	if hero == null:
		return
	var filler: Dictionary = {
		"id": "filler_block",
		"name": "Bloc",
		"icon_path": "",
		"effect_text": "test",
		"lifetime": "persistent",
		"stat_bonuses": {},
	}
	for _i in range(3):
		_gs.call("attach_item_to_hero", hero, filler)


func _clear_hero_item_slots(hero: Variant) -> void:
	if hero == null:
		return
	var saved_hp: int = int(hero.hp)
	var saved_max: int = int(hero.max_hp)
	for i in range(hero.item_slots.size()):
		hero.item_slots[i] = ""
	if hero.has_method("recompute_stats"):
		hero.recompute_stats()
	## max_hp de test (souvent 100) doit rester après recompute_stats (formule PV).
	hero.max_hp = saved_max
	hero.hp = mini(saved_hp, saved_max)


func _click_target_slot(detail: Control, index: int = 0) -> void:
	## Assure la sélection (ne pas toggle-off si déjà présélectionné).
	var already: Array = _selected_target_indices(detail)
	if already.has(index):
		return
	var slot: Control = detail.find_child("TargetSlot_%d" % index, true, false) as Control
	if slot == null:
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	slot.gui_input.emit(ev)


func _chip_texts(detail: Control) -> Array[String]:
	var out: Array[String] = []
	var chips: Control = detail.find_child("EffectChips", true, false) as Control
	if chips == null or not chips.visible:
		return out
	for child in chips.get_children():
		var lbl: Label = child.find_child("ChipLabel", true, false) as Label
		if lbl != null:
			out.append(lbl.text)
		elif child is Label:
			out.append((child as Label).text)
	return out


func _assert_legacy_bonus_nodes_gone(detail: Control, prefix: String) -> void:
	var gone: bool = (
		detail.find_child("BonusNameLabel", true, false) == null
		and detail.find_child("BonusDescriptionLabel", true, false) == null
		and detail.find_child("BonusUsageBlock", true, false) == null
		and detail.find_child("BonusUsageTitle", true, false) == null
		and detail.find_child("BonusUsageLabel", true, false) == null
	)
	if gone:
		_ok("%s : anciens nœuds Bonus* absents" % prefix)
	else:
		_fail("%s : anciens nœuds Bonus* absents" % prefix)


func _assert_bonus_layout(
	detail: Control,
	want_name: String,
	want_chips: Array,
	prefix: String
) -> void:
	_assert_legacy_bonus_nodes_gone(detail, prefix)

	var name_lbl: Label = detail.find_child("NameLabel", true, false) as Label
	var type_badge: Label = detail.find_child("TypeBadge", true, false) as Label
	var header_line: Control = detail.find_child("HeaderLine", true, false) as Control
	var desc: Label = detail.find_child("DescriptionLabel", true, false) as Label
	var cost_row: Control = detail.find_child("CostRow", true, false) as Control
	var bottom: Control = detail.find_child("BottomBar", true, false) as Control
	var target_row: Control = detail.find_child("TargetRow", true, false) as Control
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var chips_host: Control = detail.find_child("EffectChips", true, false) as Control

	var header_ok: bool = (
		header_line != null
		and header_line.visible
		and name_lbl != null
		and name_lbl.visible
		and name_lbl.text == want_name
		and type_badge != null
		and type_badge.text == "Bonus action"
	)
	if header_ok:
		_ok("%s : header nom + Action bonus" % prefix)
	else:
		_fail(
			"%s : header nom + Action bonus (name='%s' type='%s')"
			% [prefix, name_lbl.text if name_lbl else "?", type_badge.text if type_badge else "?"]
		)

	var chip_texts: Array[String] = _chip_texts(detail)
	var chips_ok: bool = chips_host != null and chips_host.visible and chip_texts.size() == want_chips.size()
	if chips_ok:
		for i in range(want_chips.size()):
			if chip_texts[i].findn(str(want_chips[i])) < 0 and chip_texts[i] != str(want_chips[i]):
				chips_ok = false
				break
	## Côte à côte : même y, x croissants.
	var side_by_side: bool = chips_ok and chip_texts.size() >= 1
	if side_by_side and chips_host != null and chips_host.get_child_count() >= 2:
		var y0: float = (chips_host.get_child(0) as Control).get_global_rect().position.y
		var prev_x: float = -INF
		for child in chips_host.get_children():
			var r: Rect2 = (child as Control).get_global_rect()
			if absf(r.position.y - y0) > 2.0 or r.position.x <= prev_x:
				side_by_side = false
				break
			prev_x = r.position.x
	if chips_ok and side_by_side:
		_ok("%s : EffectChips corrects côte à côte" % prefix)
	else:
		_fail("%s : EffectChips corrects côte à côte (got %s)" % [prefix, str(chip_texts)])

	var desc_ok: bool = (
		desc != null
		and desc.visible
		and desc.text.strip_edges() != ""
		and desc.text.findn("Mode d'emploi") < 0
		and desc.text.findn("Ouvre la carte") < 0
	)
	if desc_ok:
		_ok("%s : DescriptionLabel sans mode d'emploi" % prefix)
	else:
		_fail("%s : DescriptionLabel sans mode d'emploi" % prefix)

	var cost_hidden: bool = cost_row == null or not cost_row.visible
	if cost_hidden:
		_ok("%s : CostRow masqué (coût 0)" % prefix)
	else:
		_fail("%s : CostRow masqué (coût 0)" % prefix)

	var target_ok: bool = target_row != null and target_row.visible
	var slots_ok: bool = true
	var hero_count: int = 0
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		hero_count = group.heroes.size()
	for i in range(5):
		var slot: Control = detail.find_child("TargetSlot_%d" % i, true, false) as Control
		if slot == null:
			slots_ok = false
			break
		var portrait: TextureRect = slot.find_child("Portrait", true, false) as TextureRect
		if i < hero_count:
			if portrait == null or portrait.texture == null:
				slots_ok = false
		else:
			if portrait != null and portrait.texture != null and portrait.visible:
				slots_ok = false
	if target_ok and slots_ok and bottom != null:
		_ok("%s : TargetRow 5 slots / %d portraits" % [prefix, hero_count])
	else:
		_fail("%s : TargetRow 5 slots / portraits" % prefix)

	## Présélection : Activer actif dès l'ouverture si ≥1 héros éligible.
	var expect_enabled: bool = hero_count >= 1
	var btn_state_ok: bool = (
		action_btn != null
		and action_btn.text == "Activate"
		and action_btn.disabled == (not expect_enabled)
	)
	var status_lbl: Label = detail.find_child("StatusLabel", true, false) as Label
	var status_ok: bool = (
		not expect_enabled
		or (status_lbl != null and status_lbl.text == "")
	)
	if btn_state_ok and status_ok:
		_ok("%s : Activer actif (présélection)" % prefix)
	else:
		_fail(
			"%s : Activer actif (présélection) (disabled=%s heroes=%d status='%s')"
			% [
				prefix,
				str(action_btn.disabled) if action_btn else "?",
				hero_count,
				status_lbl.text if status_lbl else "?",
			]
		)

	## Ordre vertical : titre < chips < description < barre du bas.
	var order_ok: bool = false
	if name_lbl != null and chips_host != null and desc != null and bottom != null:
		var y_name: float = name_lbl.get_global_rect().position.y
		var y_chips: float = chips_host.get_global_rect().position.y
		var y_desc: float = desc.get_global_rect().position.y
		var y_bot: float = bottom.get_global_rect().position.y
		order_ok = y_name < y_chips and y_chips < y_desc and y_desc < y_bot
	if order_ok:
		_ok("%s : ordre vertical titre < chips < desc < bas" % prefix)
	else:
		_fail("%s : ordre vertical titre < chips < desc < bas" % prefix)


func _assert_green_layout(detail: Control, card: CardData, prefix: String) -> void:
	var is_guardian: bool = card != null and card.show_plus_badge and card.guardian_name != ""
	var header_line: Control = detail.find_child("HeaderLine", true, false) as Control
	var name_lbl: Label = detail.find_child("NameLabel", true, false) as Label
	var type_badge: Label = detail.find_child("TypeBadge", true, false) as Label
	var type_icon: Control = detail.find_child("HeaderTypeBadgeIcon", true, false) as Control
	var guardian: Control = detail.find_child("GuardianHeader", true, false) as Control
	var guardian_name: Label = detail.find_child("GuardianNameLabel", true, false) as Label
	var header_rule: Control = detail.find_child("HeaderRule", true, false) as Control
	var chips_rule: Control = detail.find_child("ChipsRule", true, false) as Control
	var desc: Label = detail.find_child("DescriptionLabel", true, false) as Label
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var target_row: Control = detail.find_child("TargetRow", true, false) as Control
	var chips_host: Control = detail.find_child("EffectChips", true, false) as Control

	if is_guardian:
		var name_size: int = int(name_lbl.get_theme_font_size("font_size")) if name_lbl != null else 0
		var badge_color: Color = (
			type_badge.get_theme_color("font_color") if type_badge != null else Color.BLACK
		)
		var y_header: float = header_rule.get_global_rect().position.y if header_rule != null else -1.0
		var y_gname: float = (
			guardian_name.get_global_rect().position.y if guardian_name != null else -1.0
		)
		var y_chips_rule: float = chips_rule.get_global_rect().position.y if chips_rule != null else -1.0
		var y_desc: float = desc.get_global_rect().position.y if desc != null else -1.0
		var between_rules: bool = (
			header_rule != null
			and header_rule.visible
			and chips_rule != null
			and chips_rule.visible
			and guardian_name != null
			and guardian_name.visible
			and y_header < y_gname
			and y_gname < y_chips_rule
			and y_chips_rule < y_desc
		)
		var g_ok: bool = (
			header_line != null
			and header_line.visible
			and name_lbl != null
			and name_lbl.visible
			and name_lbl.text == "Choose a guardian"
			and name_size == 26
			and type_badge != null
			and type_badge.visible
			and type_badge.text == "Action"
			and badge_color.is_equal_approx(Color(0.361, 0.729, 0.494, 1))
			and type_icon != null
			and type_icon.visible
			and (guardian == null or not guardian.visible)
			and guardian_name != null
			and guardian_name.visible
			and guardian_name.text == card.guardian_name
			and chips_host != null
			and chips_host.visible
			and between_rules
			and (target_row == null or not target_row.visible)
			and action_btn != null
			and action_btn.text == "Choose"
		)
		if g_ok:
			_ok("%s : gardien %s + Choisir centré" % [prefix, card.guardian_name])
		else:
			_fail("%s : gardien %s + Choisir centré" % [prefix, card.guardian_name])
		return

	var type_ok: bool = type_badge != null and type_badge.text == "Action"
	var name_ok: bool = name_lbl != null and name_lbl.visible and card != null and name_lbl.text == card.name
	var desc_ok: bool = desc != null and desc.visible and desc.text.strip_edges() != ""
	var no_target: bool = target_row == null or not target_row.visible
	var btn_ok: bool = action_btn != null and action_btn.text == "Choose"
	var chips_ok: bool = true
	if card != null and not card.effect_chips.is_empty():
		var got: Array[String] = _chip_texts(detail)
		chips_ok = got.size() == card.effect_chips.size()
		if chips_ok:
			for i in range(card.effect_chips.size()):
				if got[i] != str(card.effect_chips[i]):
					chips_ok = false
	elif chips_host != null and chips_host.visible:
		chips_ok = false

	if type_ok and name_ok and desc_ok and no_target and btn_ok and chips_ok:
		_ok("%s : panneau vert (Action, chips, pas TargetRow, Choisir)" % prefix)
	else:
		_fail(
			"%s : panneau vert (type='%s' name='%s' chips=%s btn='%s')"
			% [
				prefix,
				type_badge.text if type_badge else "?",
				name_lbl.text if name_lbl else "?",
				str(_chip_texts(detail)),
				action_btn.text if action_btn else "?",
			]
		)


func _check_bonus_panel_at_step(main: Control, step: Variant, place: String) -> void:
	var loc: Control = await _goto_step(main, step)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	if loc == null or hand == null or detail == null:
		_fail("%s : setup panneau bonus" % place)
		return
	_prep_heroes()

	for case in [
		{"id": "repas", "name": "Meal", "chips": ["100% ♥ HP", "100% Stamina"]},
		{"id": "gourde", "name": "Flask", "chips": ["+10 Cargo"]},
	]:
		var idx: int = _find_card_index(hand, str(case["id"]))
		if idx < 0:
			_fail("%s : carte %s présente" % [place, str(case["name"])])
			continue
		_open_card(hand, idx)
		await _await_open(detail)
		for _i in range(3):
			await process_frame
		await _assert_bonus_layout(
			detail,
			str(case["name"]),
			case["chips"] as Array,
			"%s / %s" % [place, str(case["name"])]
		)
		await _close_detail(detail)


func _check_green_panels(main: Control) -> void:
	var cases: Array = [
		{"step": _gs.Step.CHURCH, "place": "Église", "ids": ["marche_forcee"]},
		{"step": _gs.Step.WATER_CHAMBER, "place": "Eau", "ids": ["C00025"]},
		{"step": _gs.Step.DOCKS, "place": "Docks", "ids": ["reperer_quais"]},
	]
	for case in cases:
		var loc: Control = await _goto_step(main, case["step"])
		var hand: Control = _find_hand(loc)
		var detail: Control = _find_detail(main)
		if loc == null or hand == null or detail == null:
			_fail("%s : setup vertes" % str(case["place"]))
			continue
		_prep_heroes()
		for card_id in case["ids"] as Array:
			var idx: int = _find_card_index(hand, str(card_id))
			if idx < 0:
				_fail("%s : carte verte %s" % [str(case["place"]), str(card_id)])
				continue
			_open_card(hand, idx)
			await _await_open(detail)
			for _i in range(3):
				await process_frame
			var card: CardData = null
			if detail.has_method("current_card"):
				card = detail.call("current_card") as CardData
			_assert_green_layout(detail, card, "%s / %s" % [str(case["place"]), str(card_id)])
			await _close_detail(detail)


func _check_guardians(main: Control) -> void:
	var loc: Control = await _goto_step(main, _gs.Step.CHURCH)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	if loc == null or hand == null or detail == null:
		_fail("gardiens : setup")
		return
	_prep_heroes()
	for case in [
		{"id": "priere_collective", "guardian": "Fairy"},
		{"id": "veillee", "guardian": "Owl"},
		{"id": "marche_forcee", "guardian": "Magic Stone"},
	]:
		var idx: int = _find_card_index(hand, str(case["id"]))
		if idx < 0:
			_fail("gardien %s présent" % str(case["guardian"]))
			continue
		_open_card(hand, idx)
		await _await_open(detail)
		for _i in range(3):
			await process_frame
		var card: CardData = detail.call("current_card") as CardData if detail.has_method("current_card") else null
		_assert_green_layout(detail, card, "gardien / %s" % str(case["guardian"]))
		await _close_detail(detail)


func _check_cost_visibility(main: Control) -> void:
	var detail: Control = _find_detail(main)
	if detail == null:
		_fail("coût gold_cost>0 : setup")
		return
	var fake := CardData.new(
		"fake_paid",
		"Carte payante",
		CardData.CardType.BONUS,
		"Test",
		"Détail",
		10,
		"none",
		"Activer",
		CardData.Category.MARCHAND
	)
	fake.detailed_description = "Carte factice à 10 or."
	if detail.has_method("open_card"):
		detail.call("open_card", fake, Rect2(100, 100, 80, 120))
	await _await_open(detail)
	for _i in range(3):
		await process_frame
	var cost_row: Control = detail.find_child("CostRow", true, false) as Control
	if cost_row != null and cost_row.visible:
		_ok("CostRow visible si gold_cost > 0")
	else:
		_fail("CostRow visible si gold_cost > 0")
	await _close_detail(detail)


func _check_nav_toggle(main: Control) -> void:
	var loc: Control = await _goto_step(main, _gs.Step.CHURCH)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	if loc == null or hand == null or detail == null:
		_fail("nav ←/→ : setup")
		return
	_prep_heroes()
	var idx_green: int = _find_card_index(hand, "priere_collective")
	var idx_bonus: int = _find_card_index(hand, "repas")
	if idx_green < 0 or idx_bonus < 0:
		_fail("nav ←/→ : cartes présentes")
		return
	_open_card(hand, idx_green)
	await _await_open(detail)
	for _i in range(3):
		await process_frame
	var card: CardData = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	_assert_green_layout(detail, card, "nav départ verte")

	var next_btn: Button = detail.find_child("NextCardButton", true, false) as Button
	var guard := 0
	while guard < 8:
		card = detail.call("current_card") as CardData if detail.has_method("current_card") else null
		if card != null and card.id == "repas":
			break
		if next_btn != null:
			next_btn.pressed.emit()
		await process_frame
		await process_frame
		guard += 1
	for _i in range(2):
		await process_frame
	await _assert_bonus_layout(
		detail,
		"Meal",
		["100% ♥ HP", "100% Stamina"],
		"nav → Repas"
	)

	var prev_btn: Button = detail.find_child("PrevCardButton", true, false) as Button
	guard = 0
	while guard < 8:
		card = detail.call("current_card") as CardData if detail.has_method("current_card") else null
		if card != null and card.type == CardData.CardType.GROUP_ACTION:
			break
		if prev_btn != null:
			prev_btn.pressed.emit()
		await process_frame
		await process_frame
		guard += 1
	for _i in range(2):
		await process_frame
	card = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	_assert_green_layout(detail, card, "nav ← verte")
	await _close_detail(detail)


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _assert_sheet_content_fit(detail: Control, prefix: String) -> void:
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var detail_area: Control = detail.find_child("DetailArea", true, false) as Control
	var bottom: Control = detail.find_child("BottomBar", true, false) as Control
	var close_btn: Control = detail.find_child("CloseButton", true, false) as Control
	var name_lbl: Label = detail.find_child("NameLabel", true, false) as Label
	var desc: Label = detail.find_child("DescriptionLabel", true, false) as Label
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if sheet == null or detail_area == null or bottom == null or close_btn == null:
		_fail("%s : nœuds SheetPanel/DetailArea/BottomBar/CloseButton" % prefix)
		return
	var sr: Rect2 = sheet.get_global_rect()
	var cr: Rect2 = close_btn.get_global_rect()
	var top_frac: float = (cr.position.y - sr.position.y) / maxf(sr.size.y, 1.0)
	var in_top: bool = top_frac <= 0.06
	var in_right: bool = (cr.position.x + cr.size.x * 0.5) >= sr.position.x + sr.size.x * 0.55
	## × collé au haut (top_off ≥ 6) ; les autres bords restent ≥ 10 px.
	var inside_sheet: bool = (
		cr.position.x >= sr.position.x + 10.0
		and cr.position.y >= sr.position.y + 6.0
		and cr.position.x + cr.size.x <= sr.position.x + sr.size.x - 10.0
		and cr.position.y + cr.size.y <= sr.position.y + sr.size.y - 10.0
	)
	if in_top and in_right and inside_sheet:
		_ok("%s : CloseButton coin HD intérieur (top_frac=%.3f)" % [prefix, top_frac])
	else:
		_fail(
			"%s : CloseButton coin HD (top=%.3f right=%s inside=%s)"
			% [prefix, top_frac, in_right, inside_sheet]
		)

	## Zéro chevauchement × ↔ badge (icône + libellé) et titre.
	var name_lbl_rect: Control = detail.find_child("NameLabel", true, false) as Control
	var type_badge_rect: Control = detail.find_child("TypeBadge", true, false) as Control
	var type_icon_rect: Control = detail.find_child("HeaderTypeBadgeIcon", true, false) as Control
	var overlap_close := false
	var overlap_info := ""
	if name_lbl_rect == null:
		overlap_close = true
		overlap_info = "NameLabel manquant"
	else:
		for node in [name_lbl_rect, type_badge_rect, type_icon_rect]:
			if node == null or not node.visible:
				continue
			if _rects_overlap(cr, node.get_global_rect()):
				overlap_close = true
				overlap_info = "%s rect=%s close=%s" % [node.name, str(node.get_global_rect()), str(cr)]
				break
	if not overlap_close:
		_ok("%s : CloseButton sans chevauchement badge/titre" % prefix)
	else:
		_fail("%s : CloseButton sans chevauchement badge/titre (%s)" % [prefix, overlap_info])

	var name_size: int = 0
	if name_lbl != null and name_lbl.visible:
		name_size = int(name_lbl.get_theme_font_size("font_size"))
	var desc_size: int = int(desc.get_theme_font_size("font_size")) if desc != null else 0
	if name_size >= 24 and desc_size >= 16:
		_ok("%s : polices nom≥24 desc≥16 (nom=%d desc=%d)" % [prefix, name_size, desc_size])
	else:
		_fail("%s : polices nom≥24 desc≥16 (nom=%d desc=%d)" % [prefix, name_size, desc_size])

	var slot0: Control = detail.find_child("TargetSlot_0", true, false) as Control
	var slot_ok: bool = true
	if slot0 != null and slot0.is_visible_in_tree():
		slot_ok = slot0.size.x >= 56.0 and slot0.size.y >= 56.0
		if slot_ok:
			_ok("%s : TargetSlot ≥56 (%.0fx%.0f)" % [prefix, slot0.size.x, slot0.size.y])
		else:
			_fail("%s : TargetSlot ≥56 (%.0fx%.0f)" % [prefix, slot0.size.x, slot0.size.y])

	if action_btn != null:
		## Ancien 160×38 ; doit rester nettement plus grand.
		var bigger: bool = action_btn.size.x >= 180.0 and action_btn.size.y >= 44.0
		if bigger:
			_ok(
				"%s : ActionButton agrandi (%.0fx%.0f)"
				% [prefix, action_btn.size.x, action_btn.size.y]
			)
		else:
			_fail(
				"%s : ActionButton agrandi (%.0fx%.0f)"
				% [prefix, action_btn.size.x, action_btn.size.y]
			)

	var fit_ok: bool = true
	var fit_info: String = ""
	for node in [detail_area, bottom, desc, action_btn]:
		if node == null or not node.visible:
			continue
		var nr: Rect2 = node.get_global_rect()
		var bad_l: bool = nr.position.x < sr.position.x + 8.0
		var bad_t: bool = nr.position.y < sr.position.y + 8.0
		var bad_r: bool = nr.position.x + nr.size.x > sr.position.x + sr.size.x - 8.0
		var bad_b: bool = nr.position.y + nr.size.y > sr.position.y + sr.size.y - 8.0
		if bad_l or bad_t or bad_r or bad_b:
			fit_ok = false
			fit_info = (
				"%s LTRB=%s%s%s%s rect=%s sheet=%s"
				% [node.name, bad_l, bad_t, bad_r, bad_b, str(nr), str(sr)]
			)
			break
	## Description longue entièrement visible (pas coupée en bas hors feuille).
	if desc != null and desc.visible:
		var dr: Rect2 = desc.get_global_rect()
		if dr.position.y + dr.size.y > sr.position.y + sr.size.y - 8.0:
			fit_ok = false
			fit_info = "desc bottom overflow rect=%s sheet=%s" % [str(dr), str(sr)]
	if fit_ok:
		_ok("%s : DetailArea + barre bas dans SheetPanel" % prefix)
	else:
		_fail("%s : DetailArea + barre bas dans SheetPanel (%s)" % [prefix, fit_info])


func _check_sizes_and_close_geometry(main: Control) -> void:
	## Vérifs tailles / × / fit à 1280×720 : Repas, Gourde, verte de lieu, assistant.
	root.size = Vector2i(1280, 720)
	for _i in range(2):
		await process_frame
	var cases: Array = [
		{"step": _gs.Step.CHURCH, "id": "repas", "label": "Repas"},
		{"step": _gs.Step.CHURCH, "id": "gourde", "label": "Gourde"},
		{"step": _gs.Step.WATER_CHAMBER, "id": "C00025", "label": "verte Salle d'eau"},
		{"step": _gs.Step.CHURCH, "id": "priere_collective", "label": "assistant Fée"},
	]
	for case in cases:
		var loc: Control = await _goto_step(main, case["step"])
		var hand: Control = _find_hand(loc)
		var detail: Control = _find_detail(main)
		if loc == null or hand == null or detail == null:
			_fail("%s : setup tailles/géométrie" % str(case["label"]))
			continue
		_prep_heroes()
		var idx: int = _find_card_index(hand, str(case["id"]))
		if idx < 0:
			_fail("%s : carte présente" % str(case["label"]))
			continue
		_open_card(hand, idx)
		await _await_open(detail)
		for _i in range(4):
			await process_frame
		_assert_sheet_content_fit(detail, "1280 / %s" % str(case["label"]))
		await _close_detail(detail)


func _check_activate_bonus(main: Control) -> void:
	var loc: Control = await _goto_step(main, _gs.Step.CHURCH)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	var group: Variant = _prep_heroes()
	if loc == null or hand == null or detail == null or group == null:
		_fail("Activer bonus : setup")
		return
	var idx: int = _find_card_index(hand, "repas")
	if idx < 0:
		_fail("Activer bonus : Repas présente")
		return
	var hp_before: int = int(group.heroes[0].hp)
	var hp_other: int = int(group.heroes[1].hp) if group.heroes.size() > 1 else -1
	var count_before: int = _card_controls(hand).size()
	_open_card(hand, idx)
	await _await_open(detail)
	_click_target_slot(detail, 0)
	await process_frame
	await process_frame
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if action_btn == null or action_btn.disabled:
		_fail("Activer bonus : bouton Activer")
		return
	action_btn.pressed.emit()
	for _i in range(5):
		await process_frame
	var hp_ok: bool = int(group.heroes[0].hp) == int(group.heroes[0].max_hp)
	var others_ok: bool = hp_other < 0 or int(group.heroes[1].hp) == hp_other
	var gone: bool = _find_card_index(hand, "repas") < 0
	var count_ok: bool = _card_controls(hand).size() == count_before - 1
	var closed: bool = detail == null or not bool(detail.call("is_open"))
	if hp_ok and others_ok and gone and count_ok and closed:
		_ok("Activer Repas : 100%% cible + retrait main + fermeture")
	else:
		_fail(
			"Activer Repas : effet ciblé + retrait (hp %d→%d gone=%s)"
			% [hp_before, int(group.heroes[0].hp), str(gone)]
		)


func _assert_preselect_open(
	detail: Control, want_index: int, prefix: String
) -> void:
	var selected: Array = _selected_target_indices(detail)
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var status_lbl: Label = detail.find_child("StatusLabel", true, false) as Label
	var ok: bool = (
		selected.size() == 1
		and int(selected[0]) == want_index
		and action_btn != null
		and not action_btn.disabled
		and status_lbl != null
		and status_lbl.text == ""
	)
	if ok:
		_ok("%s : présélection héros %d + Activer" % [prefix, want_index])
	else:
		_fail(
			"%s : présélection héros %d + Activer (sel=%s disabled=%s status='%s')"
			% [
				prefix,
				want_index,
				str(selected),
				str(action_btn.disabled) if action_btn else "?",
				status_lbl.text if status_lbl else "?",
			]
		)


func _check_target_preselection(main: Control) -> void:
	var loc: Control = await _goto_step(main, _gs.Step.CHURCH)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(main)
	var group: Variant = _prep_heroes()
	if loc == null or hand == null or detail == null or group == null:
		_fail("présélection : setup")
		return
	if group.heroes.size() < 2:
		_fail("présélection : besoin ≥2 héros")
		return

	for h in group.heroes:
		_clear_hero_item_slots(h)

	## Gourde / Repas : premier héros éligible présélectionné, Activer actif.
	for case in [
		{"id": "repas", "label": "Repas"},
		{"id": "gourde", "label": "Gourde"},
	]:
		var idx: int = _find_card_index(hand, str(case["id"]))
		if idx < 0:
			_fail("présélection %s : carte présente" % str(case["label"]))
			continue
		_open_card(hand, idx)
		await _await_open(detail)
		for _i in range(2):
			await process_frame
		_assert_preselect_open(detail, 0, "présélection %s multi" % str(case["label"]))
		await _close_detail(detail)

	## Premier héros a déjà utilisé son action bonus → suivant.
	group.heroes[0].bonus_action_used_this_turn = true
	var idx_repas: int = _find_card_index(hand, "repas")
	if idx_repas < 0:
		_fail("présélection skip bonus : Repas")
	else:
		_open_card(hand, idx_repas)
		await _await_open(detail)
		for _i in range(2):
			await process_frame
		_assert_preselect_open(detail, 1, "présélection skip bonus used")
		await _close_detail(detail)
	group.heroes[0].bonus_action_used_this_turn = false

	## Gourde : premier héros slots pleins → suivant avec place.
	_fill_hero_item_slots(group.heroes[0])
	var idx_gourde: int = _find_card_index(hand, "gourde")
	if idx_gourde < 0:
		_fail("présélection skip slots : Gourde")
	else:
		_open_card(hand, idx_gourde)
		await _await_open(detail)
		for _i in range(2):
			await process_frame
		_assert_preselect_open(detail, 1, "présélection skip slots pleins")
		await _close_detail(detail)
	_clear_hero_item_slots(group.heroes[0])

	## Aucun héros éligible → aucune sélection, Activer off.
	for h in group.heroes:
		h.bonus_action_used_this_turn = true
	if idx_repas >= 0:
		_open_card(hand, idx_repas)
		await _await_open(detail)
		for _i in range(2):
			await process_frame
		var sel_none: Array = _selected_target_indices(detail)
		var btn_none: Button = detail.find_child("ActionButton", true, false) as Button
		if sel_none.is_empty() and btn_none != null and btn_none.disabled:
			_ok("présélection aucun éligible : vide + Activer off")
		else:
			_fail(
				"présélection aucun éligible (sel=%s disabled=%s)"
				% [str(sel_none), str(btn_none.disabled) if btn_none else "?"]
			)
		await _close_detail(detail)
	for h in group.heroes:
		h.bonus_action_used_this_turn = false

	## Clic sur un autre portrait → sélection change ; Activer applique à ce héros.
	_prep_heroes()
	for h in group.heroes:
		_clear_hero_item_slots(h)
	idx_repas = _find_card_index(hand, "repas")
	if idx_repas < 0 or group.heroes.size() < 2:
		_fail("présélection clic autre : setup")
	else:
		var hp0: int = int(group.heroes[0].hp)
		var hp1: int = int(group.heroes[1].hp)
		_open_card(hand, idx_repas)
		await _await_open(detail)
		for _i in range(2):
			await process_frame
		_click_target_slot(detail, 1)
		await process_frame
		await process_frame
		var sel_click: Array = _selected_target_indices(detail)
		var btn_click: Button = detail.find_child("ActionButton", true, false) as Button
		if sel_click.size() == 1 and int(sel_click[0]) == 1 and btn_click != null and not btn_click.disabled:
			_ok("présélection clic : sélection → héros 1")
		else:
			_fail("présélection clic : sélection → héros 1 (sel=%s)" % str(sel_click))
		if btn_click != null and not btn_click.disabled:
			btn_click.pressed.emit()
			for _i in range(5):
				await process_frame
			var applied: bool = (
				int(group.heroes[0].hp) == hp0
				and int(group.heroes[1].hp) == int(group.heroes[1].max_hp)
			)
			if applied:
				_ok("présélection clic : Activer applique à héros 1")
			else:
				_fail(
					"présélection clic : Activer héros 1 (hp0 %d→%d hp1 %d→%d)"
					% [hp0, int(group.heroes[0].hp), hp1, int(group.heroes[1].hp)]
				)
		await _close_detail(detail)

	## Navigation ← / → vers carte à cible → présélection refaite.
	_prep_heroes()
	for h in group.heroes:
		_clear_hero_item_slots(h)
		h.bonus_action_used_this_turn = false
	loc = await _goto_step(main, _gs.Step.CHURCH)
	hand = _find_hand(loc)
	detail = _find_detail(main)
	group = _prep_heroes()
	if loc == null or hand == null or detail == null or group == null:
		_fail("présélection nav : setup")
		return
	var idx_green: int = _find_card_index(hand, "priere_collective")
	idx_gourde = _find_card_index(hand, "gourde")
	if idx_green < 0 or idx_gourde < 0:
		_fail("présélection nav : cartes")
		return
	group.heroes[0].bonus_action_used_this_turn = true
	_open_card(hand, idx_green)
	await _await_open(detail)
	var next_btn: Button = detail.find_child("NextCardButton", true, false) as Button
	var guard := 0
	while guard < 10:
		var card: CardData = detail.call("current_card") as CardData if detail.has_method("current_card") else null
		if card != null and card.id == "gourde":
			break
		if next_btn != null:
			next_btn.pressed.emit()
		await process_frame
		await process_frame
		guard += 1
	for _i in range(2):
		await process_frame
	_assert_preselect_open(detail, 1, "présélection nav → Gourde")
	await _close_detail(detail)
