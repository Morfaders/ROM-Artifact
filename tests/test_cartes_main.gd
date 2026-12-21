extends SceneTree

const TEST_SAVE := "user://test_cartes_main_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _last_mouse_pos: Vector2 = Vector2.ZERO


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	## Force 16:9 réel (le headless peut sinon rester en 1280×1280).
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

	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")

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
	await process_frame
	await process_frame
	await process_frame
	await process_frame
	await process_frame

	var church: Control = _find_church(main)
	if church == null:
		_fail("church step scene exists")
		main.queue_free()
		_finish()
		return
	_ok("church step scene exists")

	var hand: Control = church.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = church.find_child("CardHand", true, false) as Control
	if hand == null:
		_fail("CardHand exists")
		main.queue_free()
		_finish()
		return
	_ok("CardHand exists")

	_check_card_assets_and_categories()
	await _check_combat_red_border()
	_check_church_deck_categories()
	_check_hand_card_faces(hand)
	await _check_fan_layout(main, church, hand)
	await _check_hover_spread(main, church, hand)
	await _check_rest_pose_return(main, church, hand)
	await _check_detail_open(main, church, hand)
	await _check_stamina_cost_on_fiche(main, church, hand)
	await _check_detail_card_faces(main, church, hand)
	await _check_nav_buttons_and_shift(main, church, hand)
	await _check_card_navigation(main, church, hand)
	await _check_group_action_rules(main, church, hand)
	await _check_bonus_rules(main, church, hand)
	await _check_close_modes(main, church, hand)

	main.queue_free()
	_cleanup()
	_finish()


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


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


func _find_church(main: Control) -> Control:
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null:
		return null
	for child in step_host.get_children():
		if child is Control and String(child.name) == "Church":
			return child as Control
	if step_host.get_child_count() > 0:
		return step_host.get_child(0) as Control
	return null


func _find_detail(main: Control, church: Control) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = church.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _card_controls(hand: Control) -> Array[Control]:
	var out: Array[Control] = []
	if hand.has_method("get_card_controls"):
		var got: Variant = hand.call("get_card_controls")
		if got is Array:
			for entry in got as Array:
				if entry is Control:
					out.append(entry as Control)
			return out
	for child in hand.get_children():
		if child is Control and String(child.name).begins_with("Card_"):
			out.append(child as Control)
	return out


func _rotated_aabb(ctrl: Control) -> Rect2:
	var size: Vector2 = ctrl.size
	var xf: Transform2D = ctrl.get_global_transform()
	var corners: Array[Vector2] = [
		xf * Vector2(0, 0),
		xf * Vector2(size.x, 0),
		xf * Vector2(size.x, size.y),
		xf * Vector2(0, size.y),
	]
	var min_x: float = corners[0].x
	var max_x: float = corners[0].x
	var min_y: float = corners[0].y
	var max_y: float = corners[0].y
	for i in range(1, corners.size()):
		min_x = minf(min_x, corners[i].x)
		max_x = maxf(max_x, corners[i].x)
		min_y = minf(min_y, corners[i].y)
		max_y = maxf(max_y, corners[i].y)
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _center_of(ctrl: Control) -> Vector2:
	var r: Rect2 = ctrl.get_global_rect()
	return r.position + r.size * 0.5


func _push_motion(pos: Vector2, button_mask: int = 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	motion.relative = pos - _last_mouse_pos
	motion.button_mask = button_mask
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


func _mouse_click(ctrl: Control) -> void:
	var pos: Vector2 = _center_of(ctrl)
	_push_motion(pos, 0)
	await process_frame
	_push_button(pos, true)
	await process_frame
	_push_button(pos, false)
	await process_frame
	await process_frame


func _click_outside(detail: Control) -> void:
	## Hors SheetPanel ET hors CardPreview.
	var pos := Vector2(12, 12)
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var preview: Control = detail.find_child("CardPreview", true, false) as Control
	if sheet != null:
		var r: Rect2 = sheet.get_global_rect()
		pos = Vector2(8, r.position.y + r.size.y * 0.5)
		if preview != null:
			var pr: Rect2 = preview.get_global_rect()
			if pr.has_point(pos):
				pos = Vector2(8, 8)
	_push_motion(pos, 0)
	await process_frame
	_push_button(pos, true)
	await process_frame
	_push_button(pos, false)
	await process_frame
	await process_frame


func _press_escape() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	await process_frame
	key = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = false
	root.push_input(key)
	await process_frame
	await process_frame


func _is_open(detail: Control) -> bool:
	if detail != null and detail.has_method("is_open"):
		return bool(detail.call("is_open"))
	return detail != null and detail.visible


func _open_card_by_index(hand: Control, index: int) -> Control:
	var cards: Array[Control] = _card_controls(hand)
	if index < 0 or index >= cards.size():
		return null
	var card_ctrl: Control = cards[index]
	if hand.has_signal("card_clicked") and card_ctrl.has_meta("card"):
		hand.emit_signal("card_clicked", card_ctrl.get_meta("card"), card_ctrl.get_global_rect())
	return card_ctrl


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


func _get_card_data(hand: Control, index: int) -> CardData:
	var cards: Array[Control] = _card_controls(hand)
	if index < 0 or index >= cards.size():
		return null
	return cards[index].get_meta("card") as CardData


func _find_card_index_by_id(hand: Control, card_id: String) -> int:
	var cards: Array[Control] = _card_controls(hand)
	for i in range(cards.size()):
		var data: CardData = cards[i].get_meta("card") as CardData
		if data != null and data.id == card_id:
			return i
	return -1


func _deck_card_by_id(hand: Control, card_id: String) -> CardData:
	if hand != null and hand.has_method("get_deck_cards"):
		for entry in hand.call("get_deck_cards") as Array:
			var data: CardData = entry as CardData
			if data != null and data.id == card_id:
				return data
	if hand != null and hand.has_method("get_cards"):
		for entry2 in hand.call("get_cards") as Array:
			var data2: CardData = entry2 as CardData
			if data2 != null and data2.id == card_id:
				return data2
	return null


func _await_open(detail: Control) -> void:
	for _i in range(12):
		await process_frame
		if _is_open(detail):
			break
	## Animation 2 temps : forcer l'état final avant de chercher ActionButton / contenu.
	if detail != null and detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
		await process_frame
		await process_frame


func _is_returning(detail: Control) -> bool:
	if detail != null and detail.has_method("is_returning"):
		return bool(detail.call("is_returning"))
	return false


func _await_closed(detail: Control) -> void:
	## Retour pile ≈ 0,34 s + marge (frames headless).
	for _i in range(72):
		await process_frame
		if detail == null:
			return
		if not _is_open(detail) and not _is_returning(detail):
			return
	## Filet : fermeture immédiate si l'anim n'a pas fini (évite test bloqué).
	if detail != null and detail.has_method("close_panel"):
		detail.call("close_panel")
		await process_frame
		await process_frame


func _hand_modulate_restored(hand: Control) -> bool:
	for c in _card_controls(hand):
		if absf(c.modulate.a - 1.0) > 0.05 or absf(c.modulate.r - 1.0) > 0.05:
			return false
	return true


func _check_combat_red_border() -> void:
	## RM194 : liseré rouge sous CardFrame, visible seulement sur cartes Combat.
	const CardFaceScript := preload("res://scripts/ui/card_face.gd")
	const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
	const ChurchDeckScript := preload("res://scripts/cards/church_deck.gd")
	const BORDER_PATH := "res://assets/cards/card_combat_red_border.png"

	var combat_card: CardData = GuardianCards.make_combat_card_for_guardian("fee") as CardData
	var travel_card: CardData = null
	for entry in ChurchDeckScript.build_example_hand():
		var c: CardData = entry as CardData
		if c != null and c.category == CardData.Category.TRAVEL:
			travel_card = c
			break
	if travel_card == null:
		for entry2 in ChurchDeckScript.build_example_hand():
			var c2: CardData = entry2 as CardData
			if c2 != null and (
				c2.category != CardData.Category.COMBAT
				and c2.get_action_kind() != CardData.ActionKind.COMBAT
			):
				travel_card = c2
				break

	if combat_card == null:
		_fail("RM194 : carte Combat disponible")
		return
	if travel_card == null:
		_fail("RM194 : carte non-Combat disponible")
		return

	var combat_face: Control = CardFaceScript.new() as Control
	root.add_child(combat_face)
	combat_face.call("setup", combat_card)
	await process_frame

	var border: TextureRect = combat_face.get_node_or_null("CombatRedBorder") as TextureRect
	var portrait: TextureRect = combat_face.get_node_or_null("PortraitArt") as TextureRect
	var event_art: TextureRect = combat_face.get_node_or_null("EventArt") as TextureRect
	var frame: TextureRect = combat_face.get_node_or_null("CardFrame") as TextureRect
	var combat_ok: bool = (
		border != null
		and border.visible
		and _tex_path(border.texture) == BORDER_PATH
		and frame != null
		and border.get_index() < frame.get_index()
	)
	var art_idx: int = -1
	if portrait != null and portrait.visible:
		art_idx = portrait.get_index()
	elif event_art != null:
		art_idx = event_art.get_index()
	if art_idx >= 0:
		combat_ok = combat_ok and border.get_index() > art_idx
	if combat_ok:
		_ok("RM194 : CombatRedBorder visible sous CardFrame (carte Combat)")
	else:
		_fail(
			"RM194 : CombatRedBorder visible sous CardFrame (vis=%s tex=%s idx=%s frame=%s art=%s)"
			% [
				str(border.visible) if border else "?",
				_tex_path(border.texture) if border else "?",
				str(border.get_index()) if border else "?",
				str(frame.get_index()) if frame else "?",
				str(art_idx),
			]
		)
	combat_face.queue_free()

	var other_face: Control = CardFaceScript.new() as Control
	root.add_child(other_face)
	other_face.call("setup", travel_card)
	await process_frame
	var other_border: TextureRect = other_face.get_node_or_null("CombatRedBorder") as TextureRect
	var other_ok: bool = other_border == null or not other_border.visible
	if other_ok:
		_ok("RM194 : CombatRedBorder masqué (carte non-Combat)")
	else:
		_fail("RM194 : CombatRedBorder masqué (carte non-Combat)")
	other_face.queue_free()


func _check_card_assets_and_categories() -> void:
	var pngs: Array[String] = [
		"res://assets/cards/card_frame.png",
		"res://assets/cards/card_combat_red_border.png",
		"res://assets/cards/badge_action_green.png",
		"res://assets/cards/badge_bonus_orange.png",
		"res://assets/cards/icon_marchand_white.png",
		"res://assets/cards/icon_travel_white.png",
		"res://assets/cards/icon_combat_white.png",
		"res://assets/cards/icon_upgrade_white.png",
		"res://assets/cards/icon_tresor_white.png",
		"res://assets/cards/icon_mystere_white.png",
		"res://assets/cards/icon_interdiction.png",
		"res://assets/cards/icon_plus_white.png",
		"res://assets/cards/logo_assistant_fee.png",
		"res://assets/cards/logo_assistant_peluche.png",
		"res://assets/cards/logo_assistant_caillou.png",
		"res://assets/cards/bonus_repas.png",
		"res://assets/cards/bonus_gourde.png",
	]
	var missing: Array[String] = []
	for path in pngs:
		if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
			missing.append(path)
	if missing.is_empty():
		_ok("17 PNG assets/cards présents")
	else:
		_fail("17 PNG assets/cards présents (missing %s)" % str(missing))

	var expected: Dictionary = {
		CardData.Category.MARCHAND: "res://assets/cards/icon_marchand_white.png",
		CardData.Category.TRAVEL: "res://assets/cards/icon_travel_white.png",
		CardData.Category.COMBAT: "res://assets/cards/icon_combat_white.png",
		CardData.Category.UPGRADE: "res://assets/cards/icon_upgrade_white.png",
		CardData.Category.TRESOR: "res://assets/cards/icon_tresor_white.png",
		CardData.Category.MYSTERE: "res://assets/cards/icon_mystere_white.png",
		CardData.Category.INTERDICTION: "res://assets/cards/icon_interdiction.png",
	}
	var cat_ok := true
	for cat in expected.keys():
		var got: String = CardData.category_icon_path(cat as CardData.Category)
		if got != str(expected[cat]):
			cat_ok = false
			_fail(
				"catégorie → icône (cat=%s got=%s want=%s)"
				% [str(cat), got, str(expected[cat])]
			)
	if cat_ok:
		_ok("7 catégories → 7 icônes")


func _check_church_deck_categories() -> void:
	var repas: CardData = ChurchDeck.make_repas()
	const UPGRADE_ICON := "res://assets/cards/icon_upgrade_white.png"
	if repas != null and repas.category == CardData.Category.UPGRADE:
		_ok("make_repas().category == UPGRADE")
	else:
		_fail(
			"make_repas().category == UPGRADE (got %s)"
			% [str(repas.category) if repas else "null"]
		)
	if repas != null and not bool(repas.grants_item):
		_ok("make_repas().grants_item == false (consommable)")
	else:
		_fail("make_repas().grants_item == false (consommable)")
	if repas != null and repas.icon_path() == UPGRADE_ICON:
		_ok("make_repas().icon_path() == icon_upgrade_white.png")
	else:
		_fail(
			"make_repas().icon_path() == icon_upgrade_white.png (got %s)"
			% [repas.icon_path() if repas else "?"]
		)
	_check_item_type_description_prefixes(repas)

	var hand_data: Array = ChurchDeck.build_example_hand()
	var want: Dictionary = {
		"priere_collective": CardData.Category.UPGRADE,
		"marche_forcee": CardData.Category.TRAVEL,
		"veillee": CardData.Category.MYSTERE,
		"repas": CardData.Category.UPGRADE,
		"gourde": CardData.Category.TRESOR,
	}
	var ok := true
	for card_v in hand_data:
		var card: CardData = card_v as CardData
		if card == null:
			ok = false
			continue
		if not want.has(card.id):
			continue
		if card.category != want[card.id]:
			ok = false
			_fail(
				"mapping Église %s → catégorie (got %s)"
				% [card.id, str(card.category)]
			)
	if ok and hand_data.size() >= 5:
		_ok("mapping 5 cartes Église → catégories")
	elif ok:
		_fail("mapping 5 cartes Église → catégories (hand size=%d)" % hand_data.size())
	_check_church_deck_assistant_logos(hand_data)


func _check_item_type_description_prefixes(repas: CardData) -> void:
	## Préfixe type dans panel_description() uniquement (chaînes stockées inchangées).
	const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
	var gourde: CardData = ChurchDeck.make_gourde()
	var repas_panel: String = str(repas.panel_description()) if repas != null else ""
	var gourde_panel: String = str(gourde.panel_description()) if gourde != null else ""
	if repas_panel.begins_with("[Consumable] "):
		_ok("Repas panel_description préfixe [Consommable]")
	else:
		_fail("Repas panel_description préfixe [Consommable]")
	if gourde_panel.begins_with("[Item] "):
		_ok("Gourde panel_description préfixe [Objet]")
	else:
		_fail("Gourde panel_description préfixe [Objet]")
	if repas != null and str(repas.detailed_description) == "a hot meal to recover strength":
		_ok("Repas detailed_description sans préfixe stocké")
	else:
		_fail("Repas detailed_description sans préfixe stocké")
	if gourde != null and str(gourde.detailed_description) == "a flask lying around in the church":
		_ok("Gourde detailed_description sans préfixe stocké")
	else:
		_fail("Gourde detailed_description sans préfixe stocké")
	## Pas de double préfixe.
	var once: String = CardData.with_item_type_prefix(
		"[Consumable] déjà préfixé", CardData.PREFIX_CONSOMMABLE
	)
	if once == "[Consumable] déjà préfixé":
		_ok("with_item_type_prefix ne double pas")
	else:
		_fail("with_item_type_prefix ne double pas")
	## Cartes gardiens (GROUP_ACTION) : pas de préfixe.
	var hand: Array = ChurchDeck.build_example_hand()
	var guardian_ok := true
	for card_v in hand:
		var card: CardData = card_v as CardData
		if card == null or card.type != CardData.CardType.GROUP_ACTION:
			continue
		var desc: String = str(card.panel_description())
		if desc.begins_with("[Consumable]") or desc.begins_with("[Item]"):
			guardian_ok = false
			break
	if guardian_ok:
		_ok("cartes gardiens panel_description sans préfixe item")
	else:
		_fail("cartes gardiens panel_description sans préfixe item")
	## Gardiens (y compris Caillou, Category.TRAVEL) : pas de ligne de coût endurance.
	var marche: CardData = null
	var veillee: CardData = null
	for card_v2 in hand:
		var c2: CardData = card_v2 as CardData
		if c2 == null:
			continue
		if str(c2.id) == "marche_forcee":
			marche = c2
		elif str(c2.id) == "veillee":
			veillee = c2
	if marche != null and not str(marche.panel_description()).contains("Cost: −"):
		_ok("marche_forcee panel_description sans ligne coût")
	else:
		_fail("marche_forcee panel_description sans ligne coût")
	if veillee != null and not str(veillee.panel_description()).contains("Cost: −"):
		_ok("veillee panel_description sans ligne coût")
	else:
		_fail("veillee panel_description sans ligne coût")


func _check_church_deck_assistant_logos(hand_data: Array) -> void:
	var want_portrait: Dictionary = {
		"priere_collective": "res://assets/cards/logo_assistant_fee.png",
		"marche_forcee": "res://assets/cards/logo_assistant_caillou.png",
		"veillee": "res://assets/cards/logo_assistant_peluche.png",
		"repas": "res://assets/cards/bonus_repas.png",
		"gourde": "res://assets/cards/bonus_gourde.png",
	}
	var ok := true
	for card_v in hand_data:
		var card: CardData = card_v as CardData
		if card == null:
			ok = false
			continue
		if not want_portrait.has(card.id):
			continue
		var expected: String = str(want_portrait[card.id])
		if card.portrait_path != expected:
			ok = false
			_fail(
				"portrait_path %s (got %s want %s)"
				% [card.id, card.portrait_path, expected]
			)
		elif not ResourceLoader.exists(expected) and not FileAccess.file_exists(expected):
			ok = false
			_fail("portrait PNG manquant %s" % expected)
		elif card.icon_path() != CardData.category_icon_path(card.category):
			ok = false
			_fail(
				"icon_path() catégorie %s (got %s want %s)"
				% [card.id, card.icon_path(), CardData.category_icon_path(card.category)]
			)
	if ok:
		_ok("3 actions → portraits assistants ; 2 bonus → bonus_repas/gourde")
	_check_church_deck_plus_badge(hand_data)


func _check_church_deck_plus_badge(hand_data: Array) -> void:
	var green_ids: Array[String] = ["priere_collective", "veillee", "marche_forcee"]
	var bonus_ids: Array[String] = ["repas", "gourde"]
	var ok := true
	for card_v in hand_data:
		var card: CardData = card_v as CardData
		if card == null:
			ok = false
			continue
		if card.id in green_ids:
			if not card.show_plus_badge:
				ok = false
				_fail("show_plus_badge true sur %s" % card.id)
		elif card.id in bonus_ids:
			if card.show_plus_badge:
				ok = false
				_fail("show_plus_badge false sur bonus %s" % card.id)
	if ok:
		_ok("show_plus_badge : 3 actions vertes true, 2 bonus false")


func _tex_path(tex: Texture2D) -> String:
	if tex == null:
		return ""
	return tex.resource_path


func _assert_card_face_layers(face: Control, card: CardData, label: String) -> void:
	if face == null:
		_fail("%s : CardFace présent" % label)
		return
	_ok("%s : CardFace présent" % label)

	var event_bg: ColorRect = face.get_node_or_null("EventBg") as ColorRect
	var event_art: TextureRect = face.get_node_or_null("EventArt") as TextureRect
	var portrait_art: TextureRect = face.get_node_or_null("PortraitArt") as TextureRect
	var card_frame: TextureRect = face.get_node_or_null("CardFrame") as TextureRect
	var type_badge: TextureRect = face.get_node_or_null("TypeBadgeIcon") as TextureRect
	var cat_icon: TextureRect = face.get_node_or_null("CategoryIcon") as TextureRect
	var plus_badge: Control = face.get_node_or_null("PlusBadge") as Control

	## PlusBadge retiré : le « + » est désormais CategoryIcon (icon_plus_white).
	if plus_badge == null:
		_ok("%s : PlusBadge absent" % label)
	else:
		_fail("%s : PlusBadge absent (nœud encore présent)" % label)

	var bg_ok: bool = (
		(event_bg != null and event_bg.visible and event_bg.color == Color(0, 0, 0, 1))
		or (event_art != null and event_art.visible and event_art.texture != null)
	)
	if bg_ok:
		_ok("%s : couche fond EventBg/EventArt" % label)
	else:
		_fail("%s : couche fond EventBg/EventArt" % label)

	if portrait_art == null:
		_fail("%s : PortraitArt présent" % label)
	else:
		_ok("%s : PortraitArt présent" % label)
		var bg_idx: int = event_bg.get_index() if event_bg != null else -1
		var portrait_idx: int = portrait_art.get_index()
		var frame_idx: int = card_frame.get_index() if card_frame != null else -1
		if bg_idx >= 0 and portrait_idx > bg_idx and frame_idx >= 0 and portrait_idx < frame_idx:
			_ok("%s : PortraitArt entre EventBg et CardFrame" % label)
		else:
			_fail(
				"%s : PortraitArt ordre enfants (bg=%d portrait=%d frame=%d)"
				% [label, bg_idx, portrait_idx, frame_idx]
			)
		if portrait_art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			_ok("%s : PortraitArt KEEP_ASPECT_CENTERED" % label)
		else:
			_fail("%s : PortraitArt KEEP_ASPECT_CENTERED (got %d)" % [label, portrait_art.stretch_mode])
		var want_portrait: String = ""
		if card != null:
			want_portrait = card.portrait_path
		if want_portrait != "":
			var tex_ok: bool = (
				portrait_art.visible
				and _tex_path(portrait_art.texture) == want_portrait
			)
			if tex_ok:
				_ok("%s : PortraitArt = %s" % [label, want_portrait.get_file()])
			else:
				_fail(
					"%s : PortraitArt texture (vis=%s got %s want %s)"
					% [
						label,
						str(portrait_art.visible),
						_tex_path(portrait_art.texture),
						want_portrait,
					]
				)
		else:
			if not portrait_art.visible and portrait_art.texture == null:
				_ok("%s : PortraitArt invisible (bonus / vide)" % label)
			else:
				_fail(
					"%s : PortraitArt invisible (vis=%s tex=%s)"
					% [label, str(portrait_art.visible), _tex_path(portrait_art.texture)]
				)

	var frame_ok: bool = (
		card_frame != null
		and _tex_path(card_frame.texture) == "res://assets/cards/card_frame.png"
	)
	if frame_ok:
		_ok("%s : CardFrame = card_frame.png" % label)
	else:
		_fail("%s : CardFrame = card_frame.png" % label)

	var want_badge: String = "res://assets/cards/badge_action_green.png"
	if card != null and card.type == CardData.CardType.BONUS:
		want_badge = "res://assets/cards/badge_bonus_orange.png"
	var badge_ok: bool = type_badge != null and _tex_path(type_badge.texture) == want_badge
	if badge_ok:
		_ok("%s : TypeBadgeIcon = %s" % [label, want_badge.get_file()])
	else:
		_fail(
			"%s : TypeBadgeIcon (got %s want %s)"
			% [label, _tex_path(type_badge.texture) if type_badge else "?", want_badge]
		)

	const PLUS_ICON := "res://assets/cards/icon_plus_white.png"
	var want_icon: String = CardData.category_icon_path(CardData.Category.MYSTERE)
	if card != null and card.show_plus_badge:
		want_icon = PLUS_ICON
	elif card != null:
		want_icon = CardData.category_icon_path(card.category)
	var icon_ok: bool = cat_icon != null and _tex_path(cat_icon.texture) == want_icon
	if icon_ok:
		_ok("%s : CategoryIcon = %s" % [label, want_icon.get_file()])
	else:
		_fail(
			"%s : CategoryIcon (got %s want %s)"
			% [label, _tex_path(cat_icon.texture) if cat_icon else "?", want_icon]
		)
	## Cartes hors show_plus_badge : jamais icon_plus_white.
	if card != null and not card.show_plus_badge and _tex_path(cat_icon.texture if cat_icon else null) == PLUS_ICON:
		_fail("%s : CategoryIcon ne doit pas être icon_plus_white" % label)

	## Positions relatives pastille / logo catégorie (tolérance ~1 %).
	if type_badge != null and cat_icon != null and face.size.x > 1.0 and face.size.y > 1.0:
		var badge_cx: float = (type_badge.anchor_left + type_badge.anchor_right) * 0.5
		var badge_cy: float = (type_badge.anchor_top + type_badge.anchor_bottom) * 0.5
		var badge_hw: float = (type_badge.anchor_right - type_badge.anchor_left) * 0.5
		var badge_hh: float = (type_badge.anchor_bottom - type_badge.anchor_top) * 0.5
		var cat_cx: float = (cat_icon.anchor_left + cat_icon.anchor_right) * 0.5
		var cat_cy: float = (cat_icon.anchor_top + cat_icon.anchor_bottom) * 0.5
		var cat_hw: float = (cat_icon.anchor_right - cat_icon.anchor_left) * 0.5
		var cat_hh: float = (cat_icon.anchor_bottom - cat_icon.anchor_top) * 0.5
		const TOL := 0.01
		var pos_ok: bool = (
			absf(badge_cx - 330.0 / 660.0) <= TOL
			and absf(badge_cy - 46.0 / 990.0) <= TOL
			and absf(badge_hw - 38.0 / 660.0) <= TOL
			and absf(badge_hh - 38.0 / 990.0) <= TOL
			and absf(cat_cx - 330.0 / 660.0) <= TOL
			and absf(cat_cy - 914.0 / 990.0) <= TOL
			and absf(cat_hw - 52.0 / 660.0) <= TOL
			and absf(cat_hh - 52.0 / 990.0) <= TOL
		)
		if pos_ok:
			_ok("%s : ancrages pastille/logo (±1%%)" % label)
		else:
			_fail(
				"%s : ancrages pastille/logo (badge=%.3f,%.3f±%.3f/%.3f cat=%.3f,%.3f±%.3f/%.3f)"
				% [label, badge_cx, badge_cy, badge_hw, badge_hh, cat_cx, cat_cy, cat_hw, cat_hh]
			)
	else:
		_fail("%s : ancrages pastille/logo (nœuds/taille)" % label)


func _check_hand_card_faces(hand: Control) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if cards.is_empty():
		_fail("main : CardFace sur chaque carte")
		return
	var all_ok := true
	for i in range(cards.size()):
		var card_ctrl: Control = cards[i]
		var face: Control = card_ctrl.get_node_or_null("CardFace") as Control
		if face == null:
			face = card_ctrl.find_child("CardFace", true, false) as Control
		var emblem: Control = card_ctrl.get_node_or_null("Emblem") as Control
		if emblem != null and emblem.visible:
			_fail("main carte %d : plus d'Emblem étoile visible" % i)
			all_ok = false
		var data: CardData = card_ctrl.get_meta("card") as CardData
		if face == null:
			_fail("main carte %d : CardFace présent" % i)
			all_ok = false
			continue
		_assert_card_face_layers(face, data, "main[%d]" % i)
	if all_ok and cards.size() == 6:
		_ok("main : 6 cartes sans Emblem étoile")
	elif all_ok:
		_fail("main : 6 cartes sans Emblem étoile (got %d)" % cards.size())


func _check_detail_card_faces(main: Control, church: Control, hand: Control) -> void:
	## GROUP_ACTION (prière) puis BONUS (repas).
	var cases: Array[Dictionary] = [
		{"id": "priere_collective", "label": "fiche GROUP_ACTION"},
		{"id": "repas", "label": "fiche BONUS"},
	]
	for case in cases:
		var idx: int = _find_card_index_by_id(hand, str(case["id"]))
		if idx < 0:
			_fail("%s : carte %s trouvée" % [str(case["label"]), str(case["id"])])
			continue
		_open_card_by_index(hand, idx)
		var detail: Control = _find_detail(main, church)
		await _await_open(detail)
		for _i in range(4):
			await process_frame
		var preview: Control = detail.find_child("CardPreview", true, false) as Control
		var face: Control = null
		if preview != null:
			face = preview.find_child("CardFace", true, false) as Control
		var data: CardData = _get_card_data(hand, idx)
		_assert_card_face_layers(face, data, str(case["label"]))
		if detail.has_method("close_panel"):
			detail.call("close_panel")
		await process_frame
		await process_frame


func _check_fan_layout(main: Control, church: Control, hand: Control) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if cards.size() == 6:
		_ok("6 cartes affichées")
	else:
		_fail("6 cartes affichées (got %d)" % cards.size())
		return

	## Agrandissement cible : au moins ~1,45 × 110 px de large (≈ 160).
	const MIN_CARD_W := 160.0
	var size_ok := true
	var sample_w: float = 0.0
	var sample_h: float = 0.0
	for c in cards:
		sample_w = c.size.x
		sample_h = c.size.y
		print(
			"INFO: carte %s size=%.1fx%.1f viewport=%s"
			% [c.name, c.size.x, c.size.y, str(main.get_viewport_rect().size)]
		)
		if c.size.x + 0.5 < MIN_CARD_W:
			size_ok = false
	if size_ok:
		_ok("cartes agrandies (≥%.0fpx large, got %.1fx%.1f)" % [MIN_CARD_W, sample_w, sample_h])
	else:
		_fail("cartes agrandies (≥%.0fpx large, got %.1fx%.1f)" % [MIN_CARD_W, sample_w, sample_h])

	var vp: Rect2 = main.get_viewport_rect()
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	var rotations: Array[float] = []
	for c in cards:
		var aabb: Rect2 = _rotated_aabb(c)
		min_x = minf(min_x, aabb.position.x)
		max_x = maxf(max_x, aabb.position.x + aabb.size.x)
		min_y = minf(min_y, aabb.position.y)
		max_y = maxf(max_y, aabb.position.y + aabb.size.y)
		rotations.append(c.rotation_degrees)

	var hand_cx: float = (min_x + max_x) * 0.5
	var screen_cx: float = vp.size.x * 0.5
	var dx: float = absf(hand_cx - screen_cx)
	if dx <= 16.0:
		_ok("éventail centré horizontalement (dx=%.1f)" % dx)
	else:
		_fail("éventail centré horizontalement (dx=%.1f)" % dx)

	var non_zero := false
	for r in rotations:
		if absf(r) > 0.5:
			non_zero = true
			break
	if non_zero:
		_ok("rotations non nulles")
	else:
		_fail("rotations non nulles")

	## Symétrie approximative : première et dernière de signes opposés.
	if rotations.size() >= 2 and rotations[0] * rotations[rotations.size() - 1] < 0.0:
		_ok("rotations symétriques-ish")
	else:
		_fail("rotations symétriques-ish (first=%.1f last=%.1f)" % [rotations[0], rotations[rotations.size() - 1]])

	var fan_rect := Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))
	var obstacles: Array[Dictionary] = [
		{"name": "title Église", "node": church.get_node_or_null("Title")},
		{"name": "GroupColumn", "node": main.get_node_or_null("%GroupColumn")},
		{"name": "TopRightButtons", "node": main.get_node_or_null("TopRightButtons")},
		{"name": "PortraitLine", "node": main.get_node_or_null("%PortraitLine")},
		{"name": "PortraitRow", "node": main.get_node_or_null("%PortraitRow")},
		{"name": "NextTurnButton", "node": main.get_node_or_null("%NextTurnButton")},
		{"name": "TurnColumn", "node": main.get_node_or_null("TurnColumn")},
	]
	var overlap_fail := false
	for entry in obstacles:
		var node: Variant = entry["node"]
		if node == null or not (node is Control):
			continue
		var ctrl: Control = node as Control
		if not ctrl.is_visible_in_tree():
			continue
		if _rects_overlap(fan_rect, ctrl.get_global_rect()):
			_fail("éventail ne chevauche pas %s" % str(entry["name"]))
			overlap_fail = true
	if not overlap_fail:
		_ok("éventail sans chevauchement HUD")


func _emit_card_hover(card_ctrl: Control, hovered: bool) -> void:
	if hovered:
		card_ctrl.mouse_entered.emit()
	else:
		card_ctrl.mouse_exited.emit()


func _await_hover_settle() -> void:
	## Tween HOVER_SEC ≈ 0,15 s + marge.
	for _i in range(24):
		await process_frame


func _hud_obstacles(main: Control, church: Control) -> Array[Dictionary]:
	return [
		{"name": "title Église", "node": church.get_node_or_null("Title")},
		{"name": "GroupColumn", "node": main.get_node_or_null("%GroupColumn")},
		{"name": "TopRightButtons", "node": main.get_node_or_null("TopRightButtons")},
		{"name": "PortraitLine", "node": main.get_node_or_null("%PortraitLine")},
		{"name": "PortraitRow", "node": main.get_node_or_null("%PortraitRow")},
		{"name": "NextTurnButton", "node": main.get_node_or_null("%NextTurnButton")},
		{"name": "TurnColumn", "node": main.get_node_or_null("TurnColumn")},
	]


func _assert_no_hud_overlap(main: Control, church: Control, cards: Array[Control], label: String) -> void:
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	for c in cards:
		var aabb: Rect2 = _rotated_aabb(c)
		min_x = minf(min_x, aabb.position.x)
		max_x = maxf(max_x, aabb.position.x + aabb.size.x)
		min_y = minf(min_y, aabb.position.y)
		max_y = maxf(max_y, aabb.position.y + aabb.size.y)
	var fan_rect := Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))
	var overlap_fail := false
	for entry in _hud_obstacles(main, church):
		var node: Variant = entry["node"]
		if node == null or not (node is Control):
			continue
		var ctrl: Control = node as Control
		if not ctrl.is_visible_in_tree():
			continue
		if _rects_overlap(fan_rect, ctrl.get_global_rect()):
			_fail("%s : pas de chevauchement avec %s" % [label, str(entry["name"])])
			overlap_fail = true
	if not overlap_fail:
		_ok("%s : pas de chevauchement HUD" % label)


func _check_hover_spread(main: Control, church: Control, hand: Control) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if cards.size() < 5:
		_fail("survol écartement (moins de 5 cartes)")
		return

	var rest_pos: Array[Vector2] = []
	var rest_rot: Array[float] = []
	for c in cards:
		rest_pos.append(c.position)
		rest_rot.append(c.rotation_degrees)

	## 1) Survol carte du milieu (index 2).
	_emit_card_hover(cards[2], true)
	await _await_hover_settle()

	var left_ok := true
	for i in [0, 1]:
		if cards[i].position.x >= rest_pos[i].x - 0.5:
			left_ok = false
	var right_ok := true
	for i in [3, 4]:
		if cards[i].position.x <= rest_pos[i].x + 0.5:
			right_ok = false
	if left_ok and right_ok:
		_ok("survol milieu : voisines écartées (G/D)")
	else:
		_fail(
			"survol milieu : voisines écartées (G/D) dx=[%.1f,%.1f | %.1f,%.1f]"
			% [
				cards[0].position.x - rest_pos[0].x,
				cards[1].position.x - rest_pos[1].x,
				cards[3].position.x - rest_pos[3].x,
				cards[4].position.x - rest_pos[4].x,
			]
		)

	var mid: Control = cards[2]
	var lift_ok: bool = mid.position.y < rest_pos[2].y - 5.0
	var z_ok := true
	for i in range(cards.size()):
		if i == 2:
			continue
		if mid.z_index <= cards[i].z_index:
			z_ok = false
	var rot_ok: bool = absf(mid.rotation_degrees) <= 0.5
	if lift_ok and z_ok and rot_ok:
		_ok("survol milieu : carte soulevée, z_index max, rotation ≈ 0°")
	else:
		_fail(
			"survol milieu : soulevée/z/rot (dy=%.1f z=%d rot=%.2f)"
			% [mid.position.y - rest_pos[2].y, mid.z_index, mid.rotation_degrees]
		)

	## 2) Pas de chevauchement HUD en état survolé (milieu).
	_assert_no_hud_overlap(main, church, cards, "survol milieu")

	## 3) Sortie du survol → retour au repos.
	_emit_card_hover(cards[2], false)
	await _await_hover_settle()
	await process_frame
	await process_frame

	var back_ok := true
	for i in range(cards.size()):
		if cards[i].position.distance_to(rest_pos[i]) > 1.0:
			back_ok = false
		if absf(cards[i].rotation_degrees - rest_rot[i]) > 0.5:
			back_ok = false
	if back_ok:
		_ok("sortie survol : retour position/rotation de repos")
	else:
		_fail("sortie survol : retour position/rotation de repos")

	## 4) Survol carte de bord (index 0) : les autres vers la droite.
	rest_pos.clear()
	rest_rot.clear()
	for c in cards:
		rest_pos.append(c.position)
		rest_rot.append(c.rotation_degrees)

	_emit_card_hover(cards[0], true)
	await _await_hover_settle()

	var edge_ok := true
	for i in range(1, cards.size()):
		if cards[i].position.x <= rest_pos[i].x + 0.5:
			edge_ok = false
	if edge_ok:
		_ok("survol bord (0) : autres décalées à droite")
	else:
		_fail("survol bord (0) : autres décalées à droite")

	_assert_no_hud_overlap(main, church, cards, "survol bord")

	_emit_card_hover(cards[0], false)
	await _await_hover_settle()
	await process_frame
	await process_frame


func _check_rest_pose_return(main: Control, church: Control, hand: Control) -> void:
	## get_rest_rotation_for reste oblique même si la carte est survolée (droite).
	## close_with_return() ramène la fiche vers cette rotation de repos.
	var cards: Array[Control] = _card_controls(hand)
	if cards.is_empty():
		_fail("rest pose : cartes")
		return
	var card_ctrl: Control = cards[0]
	var data: CardData = card_ctrl.get_meta("card") as CardData
	var rest_rot: float = float(card_ctrl.get_meta("rest_rot", card_ctrl.rotation_degrees))
	if data == null or absf(rest_rot) <= 0.5:
		_fail("rest pose : carte d'extrémité oblique")
		return
	if not hand.has_method("get_rest_rotation_for") or not hand.has_method("get_rest_rect_for"):
		_fail("rest pose : helpers get_rest_* manquants")
		return

	_emit_card_hover(card_ctrl, true)
	await _await_hover_settle()
	var hover_rot: float = card_ctrl.rotation_degrees
	var api_rest: float = float(hand.call("get_rest_rotation_for", data))
	var rest_rect: Rect2 = hand.call("get_rest_rect_for", data) as Rect2
	var rest_ok: bool = (
		absf(hover_rot) <= 0.6
		and absf(api_rest - rest_rot) <= 0.15
		and rest_rect.size.x >= 8.0
		and rest_rect.size.y >= 8.0
	)
	if rest_ok:
		_ok("get_rest_rotation_for = rest_rot oblique même en survol")
	else:
		_fail(
			"get_rest_rotation_for = rest_rot oblique même en survol (hover=%.2f api=%.2f rest=%.2f rect=%s)"
			% [hover_rot, api_rest, rest_rot, str(rest_rect)]
		)

	_open_card_by_index(hand, 0)
	var detail: Control = _find_detail(main, church)
	await _await_open(detail)
	if detail == null or not _is_open(detail):
		_fail("rest pose : fiche ouverte")
		_emit_card_hover(card_ctrl, false)
		return
	if detail.has_method("close_with_return"):
		detail.call("close_with_return")
	else:
		_fail("rest pose : close_with_return manquant")
		return

	var preview: Control = detail.find_child("CardPreview", true, false) as Control
	var reached_oblique := false
	var last_preview_rot: float = 0.0
	for _i in range(72):
		await process_frame
		if preview != null and is_instance_valid(preview) and preview.visible:
			last_preview_rot = preview.rotation_degrees
			if absf(last_preview_rot - rest_rot) <= 1.2:
				reached_oblique = true
		if not _is_open(detail) and not _is_returning(detail):
			break
	if reached_oblique:
		_ok("close_with_return cible la rotation oblique de repos")
	else:
		_fail(
			"close_with_return cible la rotation oblique de repos (last=%.2f rest=%.2f)"
			% [last_preview_rot, rest_rot]
		)

	cards = _card_controls(hand)
	if cards.is_empty():
		_fail("rest pose : carte main après retour")
		return
	card_ctrl = cards[0]
	if absf(card_ctrl.rotation_degrees - rest_rot) <= 0.8:
		_ok("après retour fiche : carte main en rest_rot oblique")
	else:
		_fail(
			"après retour fiche : carte main en rest_rot oblique (got %.2f want %.2f)"
			% [card_ctrl.rotation_degrees, rest_rot]
		)


func _check_detail_open(main: Control, church: Control, hand: Control) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if cards.is_empty():
		_fail("clic ouvre la fiche (pas de cartes)")
		return

	## Clic souris sur la 1ʳᵉ carte ; fallback signal si besoin.
	## Ne pas finish immédiatement : vérifier le Temps 1 (description invisible).
	await _mouse_click(cards[0])
	var detail: Control = _find_detail(main, church)
	if detail == null or not _is_open(detail):
		_open_card_by_index(hand, 0)
		detail = _find_detail(main, church)
		for _i in range(8):
			await process_frame
			if _is_open(detail):
				break

	if detail != null and _is_open(detail):
		_ok("clic ouvre CardDetailPanel")
	else:
		_fail("clic ouvre CardDetailPanel")
		return

	## Temps 1 : panneau description pas encore visible.
	var desc_hidden_ok := true
	if detail.has_method("is_description_visible"):
		desc_hidden_ok = not bool(detail.call("is_description_visible"))
	else:
		var sheet_early: Control = detail.find_child("SheetPanel", true, false) as Control
		desc_hidden_ok = (
			sheet_early == null
			or not sheet_early.visible
			or sheet_early.modulate.a < 0.15
		)
	if desc_hidden_ok:
		_ok("Temps 1 : description invisible")
	else:
		_fail("Temps 1 : description invisible")

	if detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
	await process_frame
	await process_frame

	var card_placed := true
	var desc_visible := true
	if detail.has_method("is_card_in_place"):
		card_placed = bool(detail.call("is_card_in_place"))
	if detail.has_method("is_description_visible"):
		desc_visible = bool(detail.call("is_description_visible"))
	if card_placed and desc_visible:
		_ok("Temps 2 : carte en place + description visible")
	else:
		_fail("Temps 2 : carte en place + description visible (card=%s desc=%s)" % [card_placed, desc_visible])

	var image_frame: Control = detail.find_child("ImageFrame", true, false) as Control
	var name_box: Control = detail.find_child("NameBox", true, false) as Control
	var name_label: Label = detail.find_child("NameLabel", true, false) as Label
	var header_line: Control = detail.find_child("HeaderLine", true, false) as Control
	var bottom_bar: Control = detail.find_child("BottomBar", true, false) as Control
	var detail_area: Control = detail.find_child("DetailArea", true, false) as Control
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	var card_preview: Control = detail.find_child("CardPreview", true, false) as Control
	var card_face: Control = null
	if card_preview != null:
		card_face = card_preview.find_child("CardFace", true, false) as Control

	if image_frame != null and detail_area != null and action_btn != null and close_btn != null:
		_ok("fiche : ImageFrame/DetailArea/ActionButton/CloseButton")
	else:
		_fail("fiche : ImageFrame/DetailArea/ActionButton/CloseButton")

	## Ancien NameBox sous la carte : absent ; nom dans HeaderLine du panneau.
	var header_ok: bool = (
		name_box == null
		and header_line != null
		and name_label != null
		and bottom_bar != null
	)
	if header_ok:
		_ok("fiche : HeaderLine/NameLabel + BottomBar (sans NameBox)")
	else:
		_fail("fiche : HeaderLine/NameLabel + BottomBar (sans NameBox)")

	## Détachement CardPreview ↔ SheetPanel (≥ 20 px).
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var layout_pr := Rect2()
	var layout_sr := Rect2()
	var layout_gap: float = -1.0
	if card_preview != null and sheet != null:
		layout_pr = card_preview.get_global_rect()
		layout_sr = sheet.get_global_rect()
		layout_gap = layout_sr.position.x - (layout_pr.position.x + layout_pr.size.x)
		if layout_gap >= 20.0:
			_ok("détachement CardPreview/SheetPanel (gap=%.1f)" % layout_gap)
		else:
			_fail("détachement CardPreview/SheetPanel (gap=%.1f)" % layout_gap)
	else:
		_fail("détachement CardPreview/SheetPanel (nœuds manquants)")

	## CardPreview ratio 2:3 ; SheetPanel centré verticalement sur CardPreview si plus court.
	if card_preview != null and sheet != null:
		var preview_ratio: float = layout_pr.size.x / maxf(1.0, layout_pr.size.y)
		var target_ratio: float = 2.0 / 3.0
		if absf(preview_ratio - target_ratio) <= target_ratio * 0.01:
			_ok("CardPreview ratio 2:3 (%.4f)" % preview_ratio)
		else:
			_fail("CardPreview ratio 2:3 (%.4f want ≈%.4f)" % [preview_ratio, target_ratio])
		var preview_cy: float = layout_pr.position.y + layout_pr.size.y * 0.5
		var sheet_cy: float = layout_sr.position.y + layout_sr.size.y * 0.5
		var center_delta: float = absf(preview_cy - sheet_cy)
		var inside_card_span: bool = (
			layout_sr.position.y >= layout_pr.position.y - 2.0
			and (layout_sr.position.y + layout_sr.size.y) <= (layout_pr.position.y + layout_pr.size.y) + 2.0
		)
		if center_delta <= 2.0 and inside_card_span:
			_ok("SheetPanel centré sur CardPreview (Δcentre=%.1f)" % center_delta)
		else:
			_fail(
				"SheetPanel centré sur CardPreview (Δcentre=%.1f inside=%s)"
				% [center_delta, inside_card_span]
			)
		if card_face != null:
			var face_r: Rect2 = card_face.get_global_rect()
			var face_w_ok: bool = absf(face_r.size.x - layout_pr.size.x) <= 2.0
			var face_h_ok: bool = absf(face_r.size.y - layout_pr.size.y) <= 2.0
			var face_ratio: float = face_r.size.x / maxf(1.0, face_r.size.y)
			var face_ratio_ok: bool = absf(face_ratio - target_ratio) <= target_ratio * 0.01
			print(
				"INFO: CardFace size=%.1fx%.1f | CardPreview size=%.1fx%.1f"
				% [face_r.size.x, face_r.size.y, layout_pr.size.x, layout_pr.size.y]
			)
			if face_w_ok and face_h_ok and face_ratio_ok:
				_ok("CardFace remplit CardPreview 2:3 (%.1fx%.1f)" % [face_r.size.x, face_r.size.y])
			else:
				_fail(
					"CardFace remplit CardPreview 2:3 (face=%.1fx%.1f preview=%.1fx%.1f ratio=%.4f)"
					% [face_r.size.x, face_r.size.y, layout_pr.size.x, layout_pr.size.y, face_ratio]
				)
		else:
			_fail("CardFace remplit CardPreview 2:3 (CardFace manquant)")
	else:
		_fail("CardPreview ratio/alignement (nœuds manquants)")

	## CloseButton dans le quart supérieur droit du SheetPanel (pas au centre).
	if close_btn != null and sheet != null:
		var sr_c: Rect2 = sheet.get_global_rect()
		var cr: Rect2 = close_btn.get_global_rect()
		var cx: float = cr.position.x + cr.size.x * 0.5
		var cy: float = cr.position.y + cr.size.y * 0.5
		var in_right_half: bool = cx >= sr_c.position.x + sr_c.size.x * 0.5
		var in_top_quarter: bool = cy <= sr_c.position.y + sr_c.size.y * 0.25
		var sheet_cx: float = sr_c.position.x + sr_c.size.x * 0.5
		var sheet_cy: float = sr_c.position.y + sr_c.size.y * 0.5
		var not_center: bool = (
			absf(cx - sheet_cx) > sr_c.size.x * 0.18
			or absf(cy - sheet_cy) > sr_c.size.y * 0.18
		)
		if in_right_half and in_top_quarter and not_center:
			_ok("CloseButton quart supérieur droit")
		else:
			_fail(
				"CloseButton quart supérieur droit (cx=%.1f cy=%.1f sheet=%s right=%s topQ=%s)"
				% [cx, cy, str(sr_c), in_right_half, in_top_quarter]
			)
	else:
		_fail("CloseButton quart supérieur droit (nœuds manquants)")

	## Disposition 1280×720 : carte décalée (place pour ←), sheet nettement plus large.
	var vp_size: Vector2 = main.get_viewport_rect().size
	if card_preview != null and sheet != null and vp_size.x >= 1200.0:
		var left_ratio: float = layout_pr.position.x / maxf(1.0, vp_size.x)
		## Ancien ~11,5 % ; nouveau ≥ left_pad+58 (~15–18 %), centré avec nav.
		if left_ratio > 0.115 and left_ratio <= 0.28:
			_ok("CardPreview décalé à droite (%.1f%%)" % (left_ratio * 100.0))
		else:
			_fail("CardPreview décalé à droite (%.1f%%)" % (left_ratio * 100.0))
		var sheet_left_ratio: float = layout_sr.position.x / maxf(1.0, vp_size.x)
		var sheet_right_ratio: float = (layout_sr.position.x + layout_sr.size.x) / maxf(1.0, vp_size.x)
		if sheet_left_ratio >= 0.30 and sheet_right_ratio <= 0.92:
			_ok(
				"SheetPanel dans zone utile (%.1f%%–%.1f%%)"
				% [sheet_left_ratio * 100.0, sheet_right_ratio * 100.0]
			)
		else:
			_fail(
				"SheetPanel dans zone utile (%.1f%%–%.1f%%)"
				% [sheet_left_ratio * 100.0, sheet_right_ratio * 100.0]
			)
		if layout_sr.size.x >= layout_pr.size.x * 1.8:
			_ok(
				"SheetPanel ≥ 1,8× CardPreview (%.1f / %.1f)"
				% [layout_sr.size.x, layout_pr.size.x]
			)
		else:
			_fail(
				"SheetPanel ≥ 1,8× CardPreview (%.1f / %.1f)"
				% [layout_sr.size.x, layout_pr.size.x]
			)
		if layout_sr.size.y <= layout_pr.size.y + 2.0 and layout_sr.size.y >= 180.0:
			_ok(
				"SheetPanel hauteur selon contenu (%.1f / carte %.1f)"
				% [layout_sr.size.y, layout_pr.size.y]
			)
		else:
			_fail(
				"SheetPanel hauteur selon contenu (%.1f / carte %.1f)"
				% [layout_sr.size.y, layout_pr.size.y]
			)
		## Remontée verticale : clearance sur haut visible (~0,05014×h) ; y < 125.
		var preview_y: float = layout_pr.position.y
		var sheet_y: float = layout_sr.position.y
		print(
			"INFO: CardPreview y=%.1f size=%.1fx%.1f | SheetPanel y=%.1f size=%.1fx%.1f"
			% [preview_y, layout_pr.size.x, layout_pr.size.y, sheet_y, layout_sr.size.x, layout_sr.size.y]
		)
		## Seuil 125 : la carte reste haute ; la fiche peut descendre si elle est centrée.
		var sheet_in_card: bool = (
			sheet_y >= preview_y - 1.0
			and (sheet_y + layout_sr.size.y) <= (preview_y + layout_pr.size.y) + 2.0
		)
		if preview_y < 125.0 and sheet_in_card:
			_ok("CardPreview/SheetPanel remontés (y=%.1f / %.1f)" % [preview_y, sheet_y])
		else:
			_fail("CardPreview/SheetPanel remontés (y=%.1f / %.1f)" % [preview_y, sheet_y])

		var title_node: Control = church.get_node_or_null("Title") as Control
		var title_ok := true
		if title_node != null and title_node.is_visible_in_tree():
			var title_r: Rect2 = title_node.get_global_rect()
			## Haut visible du cadre : (71 − 36) / 698 = 35/698 (marge transparente haute).
			var frame_top: float = minf(preview_y, sheet_y) - layout_sr.size.y * (35.0 / 698.0)
			print(
				"INFO: title bottom=%.1f | frame_top≈%.1f | panel bottom=%.1f"
				% [title_r.position.y + title_r.size.y, frame_top, layout_pr.position.y + layout_pr.size.y]
			)
			if frame_top < title_r.position.y + title_r.size.y - 0.5:
				title_ok = false
			if _rects_overlap(layout_pr, title_r) or _rects_overlap(layout_sr, title_r):
				title_ok = false
		if title_ok:
			_ok("fiche ne chevauche pas le titre Église")
		else:
			_fail("fiche ne chevauche pas le titre Église")

		var portraits_node: Control = main.get_node_or_null("%PortraitLine") as Control
		if portraits_node == null:
			portraits_node = main.get_node_or_null("%PortraitRow") as Control
		var gap_ok := false
		var gap_px: float = -1.0
		if portraits_node != null and portraits_node.is_visible_in_tree():
			var port_top: float = portraits_node.get_global_rect().position.y
			var panel_bottom: float = maxf(
				layout_pr.position.y + layout_pr.size.y,
				layout_sr.position.y + layout_sr.size.y
			)
			gap_px = port_top - panel_bottom
			print("INFO: gap fiche→portraits=%.1f (portraits_top=%.1f)" % [gap_px, port_top])
			gap_ok = gap_px > 115.0
		if gap_ok:
			_ok("bande libre fiche→portraits > 115 px (%.1f)" % gap_px)
		else:
			_fail("bande libre fiche→portraits > 115 px (%.1f)" % gap_px)
	else:
		_fail("disposition 1280×720 (nœuds / viewport manquants)")

	## DimBackdrop transparent (pas de voile sombre).
	var dim: ColorRect = detail.find_child("DimBackdrop", true, false) as ColorRect
	if dim != null and dim.color.a == 0.0:
		_ok("DimBackdrop alpha 0 (pas de voile)")
	else:
		var dim_a: float = dim.color.a if dim != null else -1.0
		_fail("DimBackdrop alpha 0 (pas de voile) a=%.2f" % dim_a)

	## Translucidité fond SheetPanel.
	if sheet != null:
		var style: StyleBox = sheet.get_theme_stylebox("panel")
		if not (style is StyleBoxFlat):
			var body: Control = sheet.find_child("SheetBody", true, false) as Control
			if body != null:
				style = body.get_theme_stylebox("panel")
		if style is StyleBoxFlat:
			var bg_a: float = (style as StyleBoxFlat).bg_color.a
			if bg_a < 0.9:
				_ok("SheetPanel translucide (a=%.2f)" % bg_a)
			else:
				_fail("SheetPanel translucide (a=%.2f)" % bg_a)
		else:
			_fail("SheetPanel translucide (pas de StyleBoxFlat)")
	else:
		_fail("SheetPanel translucide (SheetPanel manquant)")

	## Effet Système doré : NinePatch + glow shader + particules.
	_assert_system_frame_fx(detail)

	if sheet == null:
		_fail("fiche ne recouvre pas le HUD (SheetPanel manquant)")
		return
	var hud_nodes: Array[Node] = [
		main.get_node_or_null("%GroupColumn"),
		main.get_node_or_null("%PortraitRow"),
		main.get_node_or_null("TopRightButtons"),
		main.get_node_or_null("%NextTurnButton"),
	]
	var hud_ok := true
	var panels: Array[Control] = [sheet]
	if card_preview != null:
		panels.append(card_preview)
	for panel in panels:
		var panel_rect: Rect2 = panel.get_global_rect()
		for node in hud_nodes:
			if node == null or not (node is Control):
				continue
			var ctrl: Control = node as Control
			if not ctrl.is_visible_in_tree():
				continue
			if _rects_overlap(panel_rect, ctrl.get_global_rect()):
				_fail("fiche ne recouvre pas %s (%s)" % [ctrl.name, panel.name])
				hud_ok = false
	if hud_ok:
		_ok("fiche ne recouvre pas GroupColumn/PortraitRow/TopRight/NextTurn")

	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame


func _assert_fiche_stamina_cost(detail: Control, want_pct: int, label: String) -> void:
	var desc: Label = detail.find_child("DescriptionLabel", true, false) as Label
	var stam_row: Control = detail.find_child("StaminaCostRow", true, false) as Control
	var stam_icon: TextureRect = detail.find_child("StaminaCostIcon", true, false) as TextureRect
	var stam_lbl: Label = detail.find_child("StaminaCostLabel", true, false) as Label
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var bottom: Control = detail.find_child("BottomBar", true, false) as Control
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
		ok = (
			desc != null
			and desc.text.find("Cost:") < 0
			and (stam_row == null or not stam_row.visible)
		)
	if ok and sheet != null and bottom != null:
		var sr: Rect2 = sheet.get_global_rect()
		var br: Rect2 = bottom.get_global_rect()
		ok = br.end.y <= sr.end.y + 4.0 and br.position.y >= sr.position.y - 2.0
	if ok:
		_ok(label)
	else:
		_fail(label)


func _check_stamina_cost_on_fiche(main: Control, church: Control, hand: Control) -> void:
	var detail: Control = _find_detail(main, church)
	if detail == null:
		_fail("fiche coût endurance : CardDetailPanel")
		return
	var idx_travel: int = _find_card_index_by_id(hand, "marche_forcee")
	if idx_travel < 0:
		_fail("fiche coût endurance : marche_forcee absente")
		return
	_open_card_by_index(hand, idx_travel)
	await _await_open(detail)
	_assert_fiche_stamina_cost(detail, 0, "fiche Marche forcée : coût endurance masqué")
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame

	var idx_no_cost: int = _find_card_index_by_id(hand, "veillee")
	if idx_no_cost < 0:
		_fail("fiche coût endurance : veillee absente")
		return
	_open_card_by_index(hand, idx_no_cost)
	await _await_open(detail)
	_assert_fiche_stamina_cost(detail, 0, "fiche Veillée : coût endurance masqué")
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame

	var idx_bonus: int = _find_card_index_by_id(hand, "gourde")
	if idx_bonus < 0:
		_fail("fiche coût endurance : gourde absente")
		return
	_open_card_by_index(hand, idx_bonus)
	await _await_open(detail)
	_assert_fiche_stamina_cost(detail, 0, "fiche Gourde : coût endurance masqué")
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame


func _press_key(keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	key.echo = false
	root.push_input(key)
	await process_frame
	key = InputEventKey.new()
	key.keycode = keycode
	key.pressed = false
	key.echo = false
	root.push_input(key)
	await process_frame
	await process_frame


func _detail_other_alpha() -> float:
	return 0.42


func _check_nav_buttons_and_shift(main: Control, church: Control, hand: Control) -> void:
	_open_card_by_index(hand, 0)
	var detail: Control = _find_detail(main, church)
	await _await_open(detail)
	if detail == null or not _is_open(detail):
		_fail("nav : fiche ouverte")
		return

	var prev_btn: Button = detail.find_child("PrevCardButton", true, false) as Button
	var next_btn: Button = detail.find_child("NextCardButton", true, false) as Button
	var preview: Control = detail.find_child("CardPreview", true, false) as Control
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	if prev_btn == null or next_btn == null:
		_fail("PrevCardButton / NextCardButton existent")
		return
	_ok("PrevCardButton / NextCardButton existent")

	if prev_btn.visible and next_btn.visible:
		_ok("boutons nav visibles (fiche ouverte, ≥2 cartes)")
	else:
		_fail("boutons nav visibles (fiche ouverte, ≥2 cartes)")

	var vp: Vector2 = main.get_viewport_rect().size
	var pr: Rect2 = preview.get_global_rect() if preview != null else Rect2()
	var sr: Rect2 = sheet.get_global_rect() if sheet != null else Rect2()
	var pbr: Rect2 = prev_btn.get_global_rect()
	var nbr: Rect2 = next_btn.get_global_rect()

	if preview != null and not _rects_overlap(pbr, pr) and pbr.position.x + pbr.size.x <= pr.position.x + 0.5:
		_ok("PrevCardButton à gauche de CardPreview sans chevauchement")
	else:
		_fail("PrevCardButton à gauche de CardPreview sans chevauchement")
	if sheet != null and not _rects_overlap(nbr, sr) and nbr.position.x >= sr.position.x + sr.size.x - 0.5:
		_ok("NextCardButton à droite de SheetPanel sans chevauchement")
	else:
		_fail("NextCardButton à droite de SheetPanel sans chevauchement")

	var block_cy: float = pr.position.y + pr.size.y * 0.5
	var prev_cy: float = pbr.position.y + pbr.size.y * 0.5
	var next_cy: float = nbr.position.y + nbr.size.y * 0.5
	if absf(prev_cy - block_cy) <= 2.0 and absf(next_cy - block_cy) <= 2.0:
		_ok("boutons nav centrés verticalement (±2)")
	else:
		_fail("boutons nav centrés verticalement (±2) prev_dy=%.1f next_dy=%.1f" % [absf(prev_cy - block_cy), absf(next_cy - block_cy)])

	var in_screen: bool = (
		pbr.position.x >= 0.0 and pbr.position.y >= 0.0
		and pbr.position.x + pbr.size.x <= vp.x + 0.5
		and pbr.position.y + pbr.size.y <= vp.y + 0.5
		and nbr.position.x >= 0.0 and nbr.position.y >= 0.0
		and nbr.position.x + nbr.size.x <= vp.x + 0.5
		and nbr.position.y + nbr.size.y <= vp.y + 0.5
	)
	if in_screen:
		_ok("boutons nav entièrement dans l'écran")
	else:
		_fail("boutons nav entièrement dans l'écran")

	var group_col: Control = main.get_node_or_null("%GroupColumn") as Control
	if group_col != null:
		var gr: Rect2 = group_col.get_global_rect()
		if pbr.position.x >= gr.position.x + gr.size.x - 0.5:
			_ok("PrevCardButton à droite de GroupColumn")
		else:
			_fail("PrevCardButton à droite de GroupColumn")
	else:
		_fail("PrevCardButton à droite de GroupColumn (GroupColumn manquant)")

	## Décalage carte : > 147 px et ≥ left_pad + 58 ; taille 280×420.
	var left_pad_est: float = vp.x * 0.11
	if group_col != null:
		var g2: Rect2 = group_col.get_global_rect()
		left_pad_est = maxf(left_pad_est, g2.position.x + g2.size.x + 12.0)
	if pr.position.x > 147.0 and pr.position.x >= left_pad_est + 58.0 - 1.0:
		_ok("CardPreview décalé (card_x=%.1f ≥ left_pad+58)" % pr.position.x)
	else:
		_fail("CardPreview décalé (card_x=%.1f left_pad=%.1f)" % [pr.position.x, left_pad_est])
	if absf(pr.size.x - 280.0) <= 1.0 and absf(pr.size.y - 420.0) <= 1.0:
		_ok("CardPreview 280×420")
	else:
		_fail("CardPreview 280×420 (%.1fx%.1f)" % [pr.size.x, pr.size.y])

	var portraits: Control = main.get_node_or_null("%PortraitLine") as Control
	if portraits == null:
		portraits = main.get_node_or_null("%PortraitRow") as Control
	if portraits != null and sheet != null:
		var gap: float = portraits.get_global_rect().position.y - (sr.position.y + sr.size.y)
		if gap >= 115.0:
			_ok("bande libre fiche→portraits ≥ 115 (%.1f)" % gap)
		else:
			_fail("bande libre fiche→portraits ≥ 115 (%.1f)" % gap)
	else:
		_fail("bande libre fiche→portraits ≥ 115 (nœuds manquants)")

	var hud_ok := true
	for node in [
		main.get_node_or_null("TopRightButtons"),
		main.get_node_or_null("%NextTurnButton"),
	]:
		if node == null or not (node is Control):
			continue
		var ctrl: Control = node as Control
		if not ctrl.is_visible_in_tree():
			continue
		if sheet != null and _rects_overlap(sr, ctrl.get_global_rect()):
			_fail("SheetPanel ne chevauche pas %s" % ctrl.name)
			hud_ok = false
	if hud_ok:
		_ok("SheetPanel sans chevauchement TopRight/NextTurn")

	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame
	if not prev_btn.visible and not next_btn.visible:
		_ok("boutons nav masqués après close_panel")
	else:
		_fail("boutons nav masqués après close_panel")


func _check_card_navigation(main: Control, church: Control, hand: Control) -> void:
	var cards: Array = hand.call("get_cards") as Array if hand.has_method("get_cards") else []
	var count: int = cards.size()
	if count < 2:
		_fail("navigation : main ≥ 2 cartes")
		return

	_open_card_by_index(hand, 0)
	var detail: Control = _find_detail(main, church)
	await _await_open(detail)
	var card0: CardData = cards[0] as CardData
	var card1: CardData = cards[1] as CardData
	var card_last: CardData = cards[count - 1] as CardData

	var next_btn: Button = detail.find_child("NextCardButton", true, false) as Button
	var prev_btn: Button = detail.find_child("PrevCardButton", true, false) as Button
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if next_btn == null or prev_btn == null:
		_fail("navigation : boutons présents")
		return

	## Clic → : index 0 → 1
	await _mouse_click(next_btn)
	await process_frame
	await process_frame
	var cur: CardData = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	var nav_ok := cur != null and card1 != null and cur.id == card1.id
	var expected_label := ""
	if card1 != null:
		expected_label = (
			"Choose"
			if card1.type == CardData.CardType.GROUP_ACTION
			else card1.button_label
		)
	var label_ok := action_btn != null and card1 != null and action_btn.text == expected_label
	var still_open := _is_open(detail)
	if nav_ok and label_ok and still_open:
		_ok("nav → : carte index 1 + ActionButton + fiche ouverte")
	else:
		_fail(
			"nav → : carte index 1 + ActionButton + fiche ouverte (id=%s label=%s open=%s)"
			% [cur.id if cur else "?", action_btn.text if action_btn else "?", still_open]
		)

	var hand_nodes: Array[Control] = _card_controls(hand)
	var focus_ok := true
	if hand_nodes.size() >= 2:
		if absf(hand_nodes[1].modulate.a) > 0.05:
			focus_ok = false
		for i in range(hand_nodes.size()):
			if i == 1:
				continue
			if absf(hand_nodes[i].modulate.a - _detail_other_alpha()) > 0.05:
				focus_ok = false
	if focus_ok:
		_ok("nav → : main focus (carte 1 a=0, autres DETAIL_OTHER_ALPHA)")
	else:
		_fail("nav → : main focus (carte 1 a=0, autres DETAIL_OTHER_ALPHA)")

	## Clic ← : retour index 0
	await _mouse_click(prev_btn)
	await process_frame
	cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	if cur != null and card0 != null and cur.id == card0.id and _is_open(detail):
		_ok("nav ← : retour carte index 0")
	else:
		_fail("nav ← : retour carte index 0")

	## Boucle ← depuis 0 → dernière
	await _mouse_click(prev_btn)
	await process_frame
	cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	if cur != null and card_last != null and cur.id == card_last.id:
		_ok("nav ← depuis 0 : boucle dernière carte")
	else:
		_fail("nav ← depuis 0 : boucle dernière carte")

	## Boucle → depuis dernière → 0
	await _mouse_click(next_btn)
	await process_frame
	cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	if cur != null and card0 != null and cur.id == card0.id:
		_ok("nav → depuis dernière : boucle index 0")
	else:
		_fail("nav → depuis dernière : boucle index 0")

	## Touches clavier
	await _press_key(KEY_RIGHT)
	cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	if cur != null and card1 != null and cur.id == card1.id:
		_ok("KEY_RIGHT : carte index 1")
	else:
		_fail("KEY_RIGHT : carte index 1")
	await _press_key(KEY_LEFT)
	cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	if cur != null and card0 != null and cur.id == card0.id:
		_ok("KEY_LEFT : carte index 0")
	else:
		_fail("KEY_LEFT : carte index 0")

	## → puis fermetures : source = carte affichée ; main restaurée
	await _mouse_click(next_btn)
	await process_frame
	cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
	var expected_src := Rect2()
	if hand.has_method("get_source_rect_for") and cur != null:
		expected_src = hand.call("get_source_rect_for", cur) as Rect2
	var src_match := false
	if detail.get("_source_rect") != null:
		var actual_src: Rect2 = detail.get("_source_rect") as Rect2
		src_match = (
			absf(actual_src.position.x - expected_src.position.x) <= 2.0
			and absf(actual_src.position.y - expected_src.position.y) <= 2.0
			and absf(actual_src.size.x - expected_src.size.x) <= 2.0
			and absf(actual_src.size.y - expected_src.size.y) <= 2.0
		)
	if src_match:
		_ok("après → : _source_rect = get_source_rect_for(carte affichée)")
	else:
		_fail("après → : _source_rect = get_source_rect_for(carte affichée)")

	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.emit()
	await _await_closed(detail)
	if _hand_modulate_restored(hand):
		_ok("après → + × : main restaurée")
	else:
		_fail("après → + × : main restaurée")
	if prev_btn != null and not prev_btn.visible and next_btn != null and not next_btn.visible:
		_ok("boutons nav masqués après close_with_return (×)")
	else:
		_fail("boutons nav masqués après close_with_return (×)")

	_open_card_by_index(hand, 0)
	await _await_open(detail)
	await _mouse_click(detail.find_child("NextCardButton", true, false) as Button)
	await process_frame
	await _press_escape()
	await _await_closed(detail)
	if _hand_modulate_restored(hand):
		_ok("après → + Échap : main restaurée")
	else:
		_fail("après → + Échap : main restaurée")

	_open_card_by_index(hand, 0)
	await _await_open(detail)
	next_btn = detail.find_child("NextCardButton", true, false) as Button
	await _mouse_click(next_btn)
	await process_frame
	## Clic nav ne ferme pas
	if _is_open(detail):
		_ok("clic → ne ferme pas la fiche")
	else:
		_fail("clic → ne ferme pas la fiche")
	await _click_outside(detail)
	await _await_closed(detail)
	if _hand_modulate_restored(hand):
		_ok("après → + clic extérieur : main restaurée")
	else:
		_fail("après → + clic extérieur : main restaurée")

	## Utiliser exécute la carte affichée après navigation (Repas).
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		group.group_action_used_this_turn = false
		group.bonus_used_this_turn = {}
		if group.heroes.size() > 0:
			group.heroes[0].hp = 50
			group.heroes[0].max_hp = 100
			group.heroes[0].stamina = 40
			group.heroes[0].max_stamina = 100
	var idx_repas: int = _find_card_index_by_id(hand, "repas")
	if idx_repas < 0:
		_fail("Utiliser après nav : carte repas")
	else:
		var idx_open: int = 0 if idx_repas != 0 else 1
		_open_card_by_index(hand, idx_open)
		detail = _find_detail(main, church)
		await _await_open(detail)
		var target_id: String = (cards[idx_repas] as CardData).id
		var guard := 0
		while guard < count + 2:
			cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
			if cur != null and cur.id == target_id:
				break
			next_btn = detail.find_child("NextCardButton", true, false) as Button
			if next_btn != null:
				await _mouse_click(next_btn)
			guard += 1
			await process_frame
		cur = detail.call("current_card") as CardData if detail.has_method("current_card") else null
		action_btn = detail.find_child("ActionButton", true, false) as Button
		var hp_before: int = 0
		var stam_before: int = 0
		if group != null and group.heroes.size() > 0:
			hp_before = int(group.heroes[0].hp)
			stam_before = int(group.heroes[0].stamina)
		_click_target_slot(detail, 0)
		await process_frame
		await process_frame
		action_btn = detail.find_child("ActionButton", true, false) as Button
		if action_btn != null and not action_btn.disabled:
			action_btn.pressed.emit()
			await process_frame
			await process_frame
		var hp_after: int = hp_before
		var stam_after: int = stam_before
		if group != null and group.heroes.size() > 0:
			hp_after = int(group.heroes[0].hp)
			stam_after = int(group.heroes[0].stamina)
		var max_hp: int = int(group.heroes[0].max_hp) if group != null and group.heroes.size() > 0 else 0
		var max_stam: int = int(group.heroes[0].max_stamina) if group != null and group.heroes.size() > 0 else 0
		if (
			cur != null
			and cur.id == target_id
			and hp_after == max_hp
			and stam_after == max_stam
		):
			_ok("Utiliser après nav : exécute la carte affichée")
		else:
			_fail(
				"Utiliser après nav : exécute la carte affichée (id=%s hp %d→%d stam %d→%d)"
				% [cur.id if cur else "?", hp_before, hp_after, stam_before, stam_after]
			)
		if detail.has_method("close_panel"):
			detail.call("close_panel")
		await process_frame

	## ≤ 1 carte : boutons masqués (faux hand sans get_cards / count 0).
	_open_card_by_index(hand, 0)
	await _await_open(detail)
	prev_btn = detail.find_child("PrevCardButton", true, false) as Button
	next_btn = detail.find_child("NextCardButton", true, false) as Button
	if prev_btn != null and prev_btn.visible and next_btn != null and next_btn.visible:
		_ok("nav visibles si main ≥ 2")
	else:
		_fail("nav visibles si main ≥ 2")
	var empty_hand := Node.new()
	main.add_child(empty_hand)
	if detail.has_method("bind_hand"):
		detail.call("bind_hand", empty_hand)
	if detail.has_method("_update_nav_visibility"):
		detail.call("_update_nav_visibility")
	await process_frame
	if prev_btn != null and not prev_btn.visible and next_btn != null and not next_btn.visible:
		_ok("nav masqués si main ≤ 1")
	else:
		_fail("nav masqués si main ≤ 1")
	if detail.has_method("bind_hand"):
		detail.call("bind_hand", hand)
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame
	if is_instance_valid(empty_hand):
		empty_hand.queue_free()


func _check_group_action_rules(main: Control, church: Control, hand: Control) -> void:
	## Prépare PV/endurance bas pour voir les effets.
	## Verte : Choisir = attente (pas d'effet) ; effet appliqué au Tour suivant / consume.
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		_fail("groupe actif pour GROUP_ACTION")
		return
	var heroes: Array = group.heroes
	for h in heroes:
		h.hp = 40
		h.max_hp = 100
		h.stamina = 30
		h.max_stamina = 100
	var leader = heroes[0]
	leader.croyance = 20
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	group.bonus_used_this_turn = {}
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")

	var idx_priere: int = _find_card_index_by_id(hand, "priere_collective")
	var idx_marche: int = _find_card_index_by_id(hand, "marche_forcee")
	if idx_priere < 0 or idx_marche < 0:
		_fail("cartes GROUP_ACTION présentes")
		return

	_open_card_by_index(hand, idx_priere)
	var detail: Control = _find_detail(main, church)
	await _await_open(detail)
	for _i in range(6):
		await process_frame

	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var choisir_ok: bool = (
		action_btn != null and not action_btn.disabled and action_btn.text == "Choose"
	)
	if not choisir_ok:
		_fail("1ʳᵉ GROUP_ACTION utilisable")
	else:
		action_btn.pressed.emit()
		await process_frame
		await process_frame
		if church.has_method("finish_pending_fly_for_test"):
			church.call("finish_pending_fly_for_test")
		await process_frame
		var hp_after_choose: int = int(heroes[0].hp)
		var pending_ok: bool = (
			_gs.has_method("has_pending_group_action")
			and bool(_gs.call("has_pending_group_action"))
			and not bool(group.group_action_used_this_turn)
			and hp_after_choose == 40
		)
		if pending_ok:
			_ok("1ʳᵉ GROUP_ACTION utilisable")
		else:
			_fail("1ʳᵉ GROUP_ACTION utilisable")

		## Effet appliqué au consume (équivalent resolve_turn sans changer d'écran).
		var consume: Dictionary = _gs.call("consume_pending_group_action") as Dictionary
		await process_frame
		await process_frame
		var hp0: int = int(heroes[0].hp)
		if bool(consume.get("ok", false)) and hp0 == 55 and bool(group.group_action_used_this_turn):
			_ok("effet Prière collective (+15 PV)")
		else:
			_fail("effet Prière collective (+15 PV) got hp=%d" % hp0)

	## 2ᵉ GROUP_ACTION refusée (après consommation).
	idx_marche = _find_card_index_by_id(hand, "marche_forcee")
	var marche_card: CardData = null
	if hand.has_method("get_deck_cards"):
		for c in hand.call("get_deck_cards") as Array:
			if c != null and str(c.id) == "marche_forcee":
				marche_card = c as CardData
				break
	if idx_marche >= 0:
		_open_card_by_index(hand, idx_marche)
		await _await_open(detail)
		for _i in range(4):
			await process_frame
		action_btn = detail.find_child("ActionButton", true, false) as Button
	else:
		action_btn = null
	var gate: Dictionary = {}
	if marche_card != null:
		gate = _gs.call("can_activate_card", marche_card) as Dictionary
	elif idx_marche >= 0:
		gate = _gs.call("can_activate_card", _get_card_data(hand, idx_marche)) as Dictionary
	var stamina_before: int = int(heroes[0].stamina)
	var refused: bool = not bool(gate.get("ok", true))
	if action_btn != null:
		refused = refused and action_btn.disabled
	if refused:
		_ok("2ᵉ GROUP_ACTION refusée (bouton + can_activate)")
	else:
		_fail("2ᵉ GROUP_ACTION refusée (bouton + can_activate)")
	if int(heroes[0].stamina) == stamina_before:
		_ok("valeurs inchangées après refus")
	else:
		_fail("valeurs inchangées après refus")

	## Gardien choisi : les cartes gardiennes restent hors main / refusées.
	if _gs.has_method("end_turn"):
		_gs.call("end_turn")
	await process_frame
	await process_frame
	idx_marche = _find_card_index_by_id(hand, "marche_forcee")
	var guardian_locked: bool = idx_marche < 0
	if marche_card != null:
		gate = _gs.call("can_activate_card", marche_card) as Dictionary
		guardian_locked = guardian_locked or (
			not bool(gate.get("ok", true)) and str(gate.get("reason", "")) == "Guardian already chosen"
		)
	if guardian_locked and str(_gs.get("guardian_id")) == "fee":
		_ok("cartes gardiennes verrouillées après choix")
	else:
		_fail("cartes gardiennes verrouillées après choix")

	## Next turn remet la disponibilité des vertes non-gardiennes.
	var stair_card: Variant = null
	if hand.has_method("get_deck_cards"):
		for c in hand.call("get_deck_cards") as Array:
			if c != null and str(c.id) == "fin_du_tour":
				stair_card = c
				break
	gate = {}
	if stair_card != null:
		gate = _gs.call("can_activate_card", stair_card) as Dictionary
	if stair_card != null and bool(gate.get("ok", false)):
		_ok("GROUP_ACTION de nouveau utilisable après end_turn")
	else:
		_fail("GROUP_ACTION de nouveau utilisable après end_turn")

	if detail != null and detail.has_method("close_panel"):
		detail.call("close_panel")


func _check_bonus_rules(main: Control, church: Control, hand: Control) -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		_fail("groupe actif pour BONUS")
		return
	## Repas + Gourde le même tour : besoin ≥2 héros (1 bonus / héros).
	if group.heroes.size() < 2:
		_add_start_companions()
		group = _gs.call("get_active_group")
		if group == null:
			_fail("groupe actif pour BONUS")
			return
	var heroes: Array = group.heroes
	for h in heroes:
		h.stamina = 40
		h.max_stamina = 100
		h.cargo_bonus = 0
		h.recompute_stats()
		h.max_hp = 100
		h.hp = 50
	## Consomme l'action de groupe pour vérifier que les bonus restent OK.
	## Remet Repas/Gourde en main si un check précédent les a déjà utilisées.
	group.group_action_used_this_turn = true
	group.bonus_used_this_turn = {}
	group.used_card_ids.erase("repas")
	group.used_card_ids.erase("gourde")
	_gs.emit_signal("cards_state_changed")
	await process_frame
	await process_frame

	var idx_repas: int = _find_card_index_by_id(hand, "repas")
	var idx_gourde: int = _find_card_index_by_id(hand, "gourde")
	if idx_repas < 0 or idx_gourde < 0:
		_fail("cartes BONUS présentes")
		return

	## Fiche détail Repas : header + description + cibles + Activer.
	_open_card_by_index(hand, idx_repas)
	var detail: Control = _find_detail(main, church)
	await _await_open(detail)
	for _i in range(4):
		await process_frame
	var name_lbl: Label = detail.find_child("NameLabel", true, false) as Label
	var type_badge: Label = detail.find_child("TypeBadge", true, false) as Label
	var desc_lbl: Label = detail.find_child("DescriptionLabel", true, false) as Label
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var target_row: Control = detail.find_child("TargetRow", true, false) as Control
	var repas_card: CardData = _get_card_data(hand, idx_repas)
	var repas_desc_ok: bool = (
		repas_card != null
		and repas_card.name == "Meal"
		and name_lbl != null
		and name_lbl.visible
		and name_lbl.text == "Meal"
		and type_badge != null
		and type_badge.text == "Bonus action"
		and desc_lbl != null
		and desc_lbl.visible
		and desc_lbl.text == "[Consumable] a hot meal to recover strength"
		and target_row != null
		and target_row.visible
		and action_btn != null
		and action_btn.text == "Activate"
	)
	if repas_desc_ok:
		_ok("fiche Repas : titre / description / Activer")
	else:
		_fail("fiche Repas : titre / description / Activer")

	var hp_before: Array[int] = []
	var stam_before: Array[int] = []
	for h0 in heroes:
		hp_before.append(int(h0.hp))
		stam_before.append(int(h0.stamina))
	var flag_before: bool = bool(group.group_action_used_this_turn)
	_click_target_slot(detail, 0)
	await process_frame
	await process_frame
	action_btn = detail.find_child("ActionButton", true, false) as Button
	if action_btn != null and not action_btn.disabled:
		action_btn.pressed.emit()
		await process_frame
		await process_frame
		var hp_ok: bool = int(heroes[0].hp) == int(heroes[0].max_hp)
		var stam_ok: bool = int(heroes[0].stamina) == int(heroes[0].max_stamina)
		var others_ok: bool = true
		for i in range(1, heroes.size()):
			if int(heroes[i].hp) != hp_before[i] or int(heroes[i].stamina) != stam_before[i]:
				others_ok = false
		var feedback: Label = detail.find_child("FeedbackLabel", true, false) as Label
		var msg_ok: bool = (
			feedback != null
			and feedback.text.findn("Meal activated") >= 0
			and feedback.text.findn("HP and Stamina restored") >= 0
		)
		if hp_ok and stam_ok and others_ok:
			_ok("Repas activable malgré GROUP_ACTION (100%% PV / endurance ciblés)")
		else:
			_fail("Repas activable malgré GROUP_ACTION (100%% PV / endurance ciblés)")
		if msg_ok:
			_ok("feedback Repas : PV et endurance restaurés à la cible")
		else:
			_fail("feedback Repas : PV et endurance restaurés à la cible")
	else:
		_fail("Repas activable malgré GROUP_ACTION utilisée")
	if bool(group.group_action_used_this_turn) == flag_before:
		_ok("BONUS ne modifie pas group_action_used_this_turn")
	else:
		_fail("BONUS ne modifie pas group_action_used_this_turn")

	## Repas 2ᵉ fois refusée (retirée de la main + can_activate).
	await process_frame
	await process_frame
	idx_repas = _find_card_index_by_id(hand, "repas")
	var repas_ref: CardData = _deck_card_by_id(hand, "repas")
	var gate: Dictionary = {}
	if repas_ref != null:
		gate = _gs.call("can_activate_card", repas_ref, -1, [0]) as Dictionary
	var repas_gone: bool = idx_repas < 0 and not bool(gate.get("ok", true))
	if repas_gone:
		_ok("Repas 1 fois / tour")
	else:
		_fail("Repas 1 fois / tour")

	## Gourde : +10 cargo_bonus au héros ciblé uniquement.
	idx_gourde = _find_card_index_by_id(hand, "gourde")
	if idx_gourde < 0:
		_fail("Gourde utilisable (0 or, 1 fois / tour)")
		if detail.has_method("close_panel"):
			detail.call("close_panel")
		return
	_open_card_by_index(hand, idx_gourde)
	await _await_open(detail)
	for _i in range(3):
		await process_frame
	name_lbl = detail.find_child("NameLabel", true, false) as Label
	desc_lbl = detail.find_child("DescriptionLabel", true, false) as Label
	action_btn = detail.find_child("ActionButton", true, false) as Button
	var gourde_card: CardData = _get_card_data(hand, idx_gourde)
	var gourde_desc_ok: bool = (
		gourde_card != null
		and gourde_card.name == "Flask"
		and name_lbl != null
		and name_lbl.visible
		and name_lbl.text == "Flask"
		and desc_lbl != null
		and desc_lbl.visible
		and desc_lbl.text == "[Item] a flask lying around in the church"
		and action_btn != null
		and action_btn.text == "Activate"
	)
	if gourde_desc_ok:
		_ok("fiche Gourde : titre / description / Activer")
	else:
		_fail("fiche Gourde : titre / description / Activer")
	flag_before = bool(group.group_action_used_this_turn)
	var bonus_before: Array[int] = []
	var effective_before: Array[int] = []
	for h3 in heroes:
		bonus_before.append(int(h3.cargo_bonus))
		effective_before.append(int(h3.stats.get("cargo", 0)))
	## RM130 : 1 bonus / héros / tour — Gourde sur héros 1 (héros 0 a déjà eu Repas).
	var gourde_target: int = 1 if heroes.size() > 1 else 0
	_click_target_slot(detail, gourde_target)
	await process_frame
	await process_frame
	action_btn = detail.find_child("ActionButton", true, false) as Button
	if action_btn != null and not action_btn.disabled:
		action_btn.pressed.emit()
		await process_frame
		await process_frame
		var cargo_ok := (
			int(heroes[gourde_target].cargo_bonus) == bonus_before[gourde_target] + 10
			and int(heroes[gourde_target].stats.get("cargo", 0))
			== effective_before[gourde_target] + 10
		)
		for i in range(heroes.size()):
			if i == gourde_target:
				continue
			if int(heroes[i].cargo_bonus) != bonus_before[i]:
				cargo_ok = false
			if int(heroes[i].stats.get("cargo", 0)) != effective_before[i]:
				cargo_ok = false
		var feedback2: Label = detail.find_child("FeedbackLabel", true, false) as Label
		var msg2_ok: bool = (
			feedback2 != null
			and feedback2.text.findn("Flask activated") >= 0
			and feedback2.text.findn("+10 Cargo") >= 0
		)
		if cargo_ok:
			_ok("Gourde : +10 cargo_bonus au héros ciblé")
		else:
			_fail("Gourde : +10 cargo_bonus au héros ciblé")
		if msg2_ok:
			_ok("feedback Gourde : +10 cargo à la cible")
		else:
			_fail("feedback Gourde : +10 cargo à la cible")
	else:
		_fail("Gourde utilisable (0 or, 1 fois / tour)")
	if bool(group.group_action_used_this_turn) == flag_before:
		_ok("Gourde ne touche pas group_action_used_this_turn")
	else:
		_fail("Gourde ne touche pas group_action_used_this_turn")

	## Gourde 2ᵉ fois refusée (retirée de la main + can_activate).
	await process_frame
	await process_frame
	idx_gourde = _find_card_index_by_id(hand, "gourde")
	var gourde_ref: CardData = _deck_card_by_id(hand, "gourde")
	gate = {}
	if gourde_ref != null:
		gate = _gs.call("can_activate_card", gourde_ref, -1, [0]) as Dictionary
	var gourde_gone: bool = idx_gourde < 0 and not bool(gate.get("ok", true))
	if gourde_gone:
		_ok("Gourde 1 fois / tour")
	else:
		_fail("Gourde 1 fois / tour")

	## Plafond Repas : PV / endurance ne dépassent pas le max (cible uniquement).
	## Héros 2 encore dispo (0=Repas, 1=Gourde) ; sinon on libère les flags de test.
	for h4 in heroes:
		h4.hp = 98
		h4.max_hp = 100
		h4.stamina = 95
		h4.max_stamina = 100
	group.bonus_used_this_turn.erase("repas")
	group.used_card_ids.erase("repas")
	var repas_cap_target: int = 2 if heroes.size() > 2 else 0
	if repas_cap_target == 0:
		for hx in heroes:
			hx.bonus_action_used_this_turn = false
	_gs.emit_signal("cards_state_changed")
	await process_frame
	await process_frame
	idx_repas = _find_card_index_by_id(hand, "repas")
	if idx_repas < 0:
		_fail("Repas restaure PV et endurance au max (100%%) (bouton)")
		if detail.has_method("close_panel"):
			detail.call("close_panel")
		return
	_open_card_by_index(hand, idx_repas)
	await _await_open(detail)
	for _i in range(3):
		await process_frame
	_click_target_slot(detail, repas_cap_target)
	await process_frame
	await process_frame
	action_btn = detail.find_child("ActionButton", true, false) as Button
	if action_btn != null and not action_btn.disabled:
		action_btn.pressed.emit()
		await process_frame
		await process_frame
		var cap_ok := (
			int(heroes[repas_cap_target].hp) == 100
			and int(heroes[repas_cap_target].stamina) == 100
		)
		for i in range(heroes.size()):
			if i == repas_cap_target:
				continue
			if int(heroes[i].hp) != 98 or int(heroes[i].stamina) != 95:
				cap_ok = false
		if cap_ok:
			_ok("Repas restaure PV et endurance au max (100%%)")
		else:
			_fail("Repas restaure PV et endurance au max (100%%)")
	else:
		_fail("Repas restaure PV et endurance au max (100%%) (bouton)")

	## Repas / Gourde utilisés : absents et refusés au tour suivant.
	if _gs.has_method("end_turn"):
		_gs.call("end_turn")
	await process_frame
	await process_frame
	idx_repas = _find_card_index_by_id(hand, "repas")
	idx_gourde = _find_card_index_by_id(hand, "gourde")
	repas_ref = _deck_card_by_id(hand, "repas")
	gourde_ref = _deck_card_by_id(hand, "gourde")
	gate = {}
	if repas_ref != null:
		gate = _gs.call("can_activate_card", repas_ref, -1, [0]) as Dictionary
	var repas_gone_next: bool = (
		idx_repas < 0
		and repas_ref != null
		and bool(_gs.call("is_card_held_out_of_hand", repas_ref))
		and not bool(gate.get("ok", true))
		and str(gate.get("reason", "")) == "Card already used"
	)
	if repas_gone_next:
		_ok("Repas absent / refusé au tour suivant")
	else:
		_fail("Repas absent / refusé au tour suivant")
	gate = {}
	if gourde_ref != null:
		gate = _gs.call("can_activate_card", gourde_ref, -1, [0]) as Dictionary
	var gourde_gone_next: bool = (
		idx_gourde < 0
		and gourde_ref != null
		and bool(_gs.call("is_card_held_out_of_hand", gourde_ref))
		and not bool(gate.get("ok", true))
		and str(gate.get("reason", "")) == "Card already used"
	)
	if gourde_gone_next:
		_ok("Gourde absente / refusée au tour suivant")
	else:
		_fail("Gourde absente / refusée au tour suivant")

	if detail.has_method("close_panel"):
		detail.call("close_panel")


func _assert_system_frame_fx(detail: Control) -> void:
	var frame: Node = detail.find_child("SystemFrame", true, false)
	if frame == null:
		_fail("SystemFrame présent sur la fiche")
		_fail("SystemFrame FrameTex frame_ethere_2.png")
		_fail("SystemFrame GlowTex ShaderMaterial system_frame_glow.gdshader")
		_fail("SystemFrame GoldParticles texture gold_spark.png")
		_fail("SystemFrame débord FrameTex cohérent")
		_fail("SystemFrame contenu intérieur filets")
		_fail("SystemFrame sans NinePatchRect")
		_fail("SystemFrame absence référence anciens cadres")
		_fail("SystemFrame uniforms d'animation")
		_fail("SystemFrame glow second_speed_ratio ≈ π")
		_fail("SystemFrame MagicBranches ShaderMaterial system_frame_branches.gdshader")
		return
	_ok("SystemFrame présent sur la fiche")

	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var frame_tex: TextureRect = frame.find_child("FrameTex", true, false) as TextureRect
	var glow_tex: TextureRect = frame.find_child("GlowTex", true, false) as TextureRect

	var frame_tex_ok := false
	if frame_tex != null and frame_tex.texture != null:
		frame_tex_ok = frame_tex.texture.resource_path == "res://assets/ui/frame_ethere_2.png"
	if frame_tex_ok:
		_ok("SystemFrame FrameTex frame_ethere_2.png")
	else:
		_fail("SystemFrame FrameTex frame_ethere_2.png")

	var glow_ok := false
	var glow_sm: ShaderMaterial = null
	if glow_tex != null and glow_tex.texture != null:
		var same_tex: bool = glow_tex.texture.resource_path == "res://assets/ui/frame_ethere_2.png"
		var mat: Material = glow_tex.material
		if same_tex and mat is ShaderMaterial:
			glow_sm = mat as ShaderMaterial
			var sh: Shader = glow_sm.shader
			var sp: String = sh.resource_path if sh != null else ""
			glow_ok = sp == "res://shaders/system_frame_glow.gdshader"
	if glow_ok:
		_ok("SystemFrame GlowTex ShaderMaterial system_frame_glow.gdshader")
	else:
		_fail("SystemFrame GlowTex ShaderMaterial system_frame_glow.gdshader")

	var parts: Node = frame.find_child("GoldParticles", true, false)
	var spark_ok := false
	if parts != null and (parts is GPUParticles2D or parts is CPUParticles2D):
		var ptex: Texture2D = parts.get("texture") as Texture2D
		var ppath: String = ptex.resource_path if ptex != null else ""
		spark_ok = ppath == "res://assets/ui/gold_spark.png"
	if spark_ok:
		_ok("SystemFrame GoldParticles texture gold_spark.png")
	else:
		_fail("SystemFrame GoldParticles texture gold_spark.png")

	## Débord ≈ 76/1012 × largeur / 71/698 × hauteur (±2 px).
	var overhang_ok := false
	if frame_tex != null and sheet != null:
		var sr: Rect2 = sheet.get_global_rect()
		var fr: Rect2 = frame_tex.get_global_rect()
		var exp_x: float = sr.size.x * (76.0 / 1012.0)
		var exp_y: float = sr.size.y * (71.0 / 698.0)
		var left_oh: float = sr.position.x - fr.position.x
		var right_oh: float = (fr.position.x + fr.size.x) - (sr.position.x + sr.size.x)
		var top_oh: float = sr.position.y - fr.position.y
		var bot_oh: float = (fr.position.y + fr.size.y) - (sr.position.y + sr.size.y)
		print(
			"INFO: FrameTex overhang L/R/T/B=%.1f/%.1f/%.1f/%.1f (exp≈%.1f/%.1f)"
			% [left_oh, right_oh, top_oh, bot_oh, exp_x, exp_y]
		)
		overhang_ok = (
			absf(left_oh - exp_x) <= 2.0
			and absf(right_oh - exp_x) <= 2.0
			and absf(top_oh - exp_y) <= 2.0
			and absf(bot_oh - exp_y) <= 2.0
		)
	if overhang_ok:
		_ok("SystemFrame débord FrameTex cohérent")
	else:
		_fail("SystemFrame débord FrameTex cohérent")

	## Contenu ≥ 10 px à l'intérieur de SheetPanel ; CloseButton coin HD (près du haut).
	var content_ok := true
	if sheet == null:
		content_ok = false
	else:
		var sr2: Rect2 = sheet.get_global_rect()
		var header: Control = detail.find_child("HeaderLine", true, false) as Control
		var header_node: Control = header if header != null and header.visible else null
		var desc: Control = detail.find_child("DescriptionLabel", true, false) as Control
		var action_btn: Control = detail.find_child("ActionButton", true, false) as Control
		var close_btn: Control = detail.find_child("CloseButton", true, false) as Control
		for node in [header_node, desc, action_btn]:
			if node == null:
				content_ok = false
				break
			var nr: Rect2 = node.get_global_rect()
			if (
				nr.position.x < sr2.position.x + 10.0
				or nr.position.y < sr2.position.y + 10.0
				or nr.position.x + nr.size.x > sr2.position.x + sr2.size.x - 10.0
				or nr.position.y + nr.size.y > sr2.position.y + sr2.size.y - 10.0
			):
				content_ok = false
				break
		if content_ok and close_btn != null:
			var cr: Rect2 = close_btn.get_global_rect()
			var orn_w: float = sr2.size.x * 0.0958
			var orn_h: float = sr2.size.y * 0.1762
			## × collé au haut (top_off ≥ 6) et dans le panneau.
			var top_frac: float = (cr.position.y - sr2.position.y) / maxf(sr2.size.y, 1.0)
			var near_top: bool = top_frac <= 0.06
			var inside_close: bool = (
				cr.position.x >= sr2.position.x + 10.0
				and cr.position.y >= sr2.position.y + 6.0
				and cr.position.x + cr.size.x <= sr2.position.x + sr2.size.x - 10.0
				and cr.position.y + cr.size.y <= sr2.position.y + sr2.size.y - 10.0
			)
			if not inside_close or not near_top:
				content_ok = false
			print(
				"INFO: CloseButton @ (%.1f,%.1f) size=%.0fx%.0f | orn_h=%.1f orn_w=%.1f top_frac=%.3f"
				% [cr.position.x, cr.position.y, cr.size.x, cr.size.y, orn_h, orn_w, top_frac]
			)
		elif close_btn == null:
			content_ok = false
	if content_ok:
		_ok("SystemFrame contenu intérieur filets")
	else:
		_fail("SystemFrame contenu intérieur filets")

	var no_nine := true
	for child in frame.get_children():
		if child is NinePatchRect:
			no_nine = false
			break
	if no_nine:
		_ok("SystemFrame sans NinePatchRect")
	else:
		_fail("SystemFrame sans NinePatchRect")

	## Absence de référence active aux anciens cadres dans les scripts UI.
	var sf_src: String = FileAccess.get_file_as_string("res://scripts/ui/system_frame.gd")
	var cdp_src: String = FileAccess.get_file_as_string("res://scripts/ui/card_detail_panel.gd")
	var no_old_refs := (
		sf_src.find("frame_imagine_1") < 0
		and sf_src.find("frame_system_gold") < 0
		and sf_src.find("frame_sobre_2") < 0
		and cdp_src.find("frame_imagine_1") < 0
		and cdp_src.find("frame_system_gold") < 0
		and cdp_src.find("frame_sobre_2") < 0
	)
	if no_old_refs:
		_ok("SystemFrame absence référence anciens cadres")
	else:
		_fail("SystemFrame absence référence anciens cadres")

	## Uniforms d'animation du flux lumineux.
	var anim_ok := false
	var glow_sh: Shader = load("res://shaders/system_frame_glow.gdshader") as Shader
	if glow_sh != null:
		var code: String = glow_sh.code
		var code_ok := (
			code.find("flow_speed") >= 0
			and code.find("second_speed_ratio") >= 0
			and code.find("pulse_speed") >= 0
			and code.find("glow_strength") >= 0
			and code.find("wave_width") >= 0
			and code.find("gold_tint") >= 0
			and code.find("blend_add") >= 0
		)
		var mat_ok := false
		if glow_sm != null and glow_sm.shader != null:
			var ulist: Array = glow_sm.shader.get_shader_uniform_list()
			var names: PackedStringArray = PackedStringArray()
			for u in ulist:
				if u is Dictionary and u.has("name"):
					names.append(str(u["name"]))
			mat_ok = (
				names.has("flow_speed")
				and names.has("second_speed_ratio")
				and names.has("pulse_speed")
				and names.has("glow_strength")
				and names.has("wave_width")
				and names.has("gold_tint")
			)
		anim_ok = code_ok and mat_ok
	if anim_ok:
		_ok("SystemFrame uniforms d'animation")
	else:
		_fail("SystemFrame uniforms d'animation")

	## Ratio irrationnel 1:π — second_speed_ratio défaut ≈ 3.14159265.
	var pi_ok := false
	if glow_sh != null:
		var glow_code: String = glow_sh.code
		pi_ok = glow_code.find("second_speed_ratio") >= 0 and glow_code.find("3.14159265") >= 0
		if pi_ok and glow_sm != null:
			var ratio_val: Variant = glow_sm.get_shader_parameter("second_speed_ratio")
			if typeof(ratio_val) == TYPE_FLOAT:
				pi_ok = absf(float(ratio_val) - 3.14159265) < 0.0001
	if pi_ok:
		_ok("SystemFrame glow second_speed_ratio ≈ π")
	else:
		_fail("SystemFrame glow second_speed_ratio ≈ π")

	## Branches magiques — ColorRect + shader dédié.
	var branches: ColorRect = frame.find_child("MagicBranches", true, false) as ColorRect
	var branches_ok := false
	if branches != null:
		var bmat: Material = branches.material
		if bmat is ShaderMaterial:
			var bsm := bmat as ShaderMaterial
			var bsh: Shader = bsm.shader
			var bsp: String = bsh.resource_path if bsh != null else ""
			if bsp == "res://shaders/system_frame_branches.gdshader" and bsh != null:
				var blist: Array = bsh.get_shader_uniform_list()
				var bnames: PackedStringArray = PackedStringArray()
				for u in blist:
					if u is Dictionary and u.has("name"):
						bnames.append(str(u["name"]))
				branches_ok = (
					bnames.has("branch_strength")
					and bnames.has("wave_speed")
					and bnames.has("boost")
					and bnames.has("rect_size")
					and bnames.has("pad")
				)
	if branches_ok:
		_ok("SystemFrame MagicBranches ShaderMaterial system_frame_branches.gdshader")
	else:
		_fail("SystemFrame MagicBranches ShaderMaterial system_frame_branches.gdshader")


func _check_close_modes(main: Control, church: Control, hand: Control) -> void:
	## × → animation de retour vers la pile, puis fiche cachée + main restaurée.
	_open_card_by_index(hand, 0)
	var detail: Control = _find_detail(main, church)
	await _await_open(detail)
	for _i in range(4):
		await process_frame
	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.emit()
		await process_frame
		await process_frame
	if _is_returning(detail) or not _is_open(detail):
		_ok("fermeture × : retour vers la pile démarré")
	else:
		_fail("fermeture × : retour vers la pile démarré")
	await _await_closed(detail)
	if not _is_open(detail) and not _is_returning(detail) and (not detail.visible):
		_ok("fermeture via ×")
	else:
		_fail("fermeture via ×")
	if _hand_modulate_restored(hand):
		_ok("fermeture × : main restaurée (modulate=1)")
	else:
		_fail("fermeture × : main restaurée (modulate=1)")

	_open_card_by_index(hand, 1)
	await _await_open(detail)
	for _i in range(4):
		await process_frame
	await _press_escape()
	await process_frame
	if _is_returning(detail) or not _is_open(detail):
		_ok("fermeture Échap : retour vers la pile démarré")
	else:
		_fail("fermeture Échap : retour vers la pile démarré")
	await _await_closed(detail)
	if not _is_open(detail) and not detail.visible:
		_ok("fermeture via Échap")
	else:
		_fail("fermeture via Échap")
	if _hand_modulate_restored(hand):
		_ok("fermeture Échap : main restaurée (modulate=1)")
	else:
		_fail("fermeture Échap : main restaurée (modulate=1)")

	_open_card_by_index(hand, 2)
	await _await_open(detail)
	for _i in range(4):
		await process_frame
	await _click_outside(detail)
	await process_frame
	if _is_returning(detail) or not _is_open(detail):
		_ok("fermeture clic extérieur : retour vers la pile démarré")
	else:
		_fail("fermeture clic extérieur : retour vers la pile démarré")
	await _await_closed(detail)
	if not _is_open(detail) and not detail.visible:
		_ok("fermeture via clic extérieur")
	else:
		_fail("fermeture via clic extérieur")
	if _hand_modulate_restored(hand):
		_ok("fermeture clic extérieur : main restaurée (modulate=1)")
	else:
		_fail("fermeture clic extérieur : main restaurée (modulate=1)")

	## close_panel() reste immédiat (pas d'anim) — utile tests / changement d'écran.
	_open_card_by_index(hand, 0)
	await _await_open(detail)
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame
	await process_frame
	if not _is_open(detail) and not _is_returning(detail) and not detail.visible:
		_ok("close_panel() fermeture immédiate")
	else:
		_fail("close_panel() fermeture immédiate")
