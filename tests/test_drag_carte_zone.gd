extends SceneTree

## Drag-drop cartes GROUP_ACTION (main → CardDropZone / PendingActionSlot).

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

	_temp_save = "user://test_drag_carte_zone_save.json"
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
	for _i in range(5):
		await process_frame

	await _check_get_drag_data(main)
	await _check_drag_preview_size_and_center(main)
	await _check_drag_preview_z_front(main)
	await _check_can_drop(main)
	await _check_drop_to_slot(main)
	await _check_fly_starts_from_release(main)
	await _check_slot_face_visible_after_interrupted_fly(main)
	await _check_replace_via_drop(main)
	await _check_origin_hidden_during_drag(main)
	await _check_siblings_stay_visible_on_drag_begin(main)
	await _check_origin_restored_on_drag_cancel(main)
	await _check_drag_cancel_smooth_return(main)
	await _check_drop_no_hand_duplicate(main)
	await _check_click_flow_still_works(main)
	await _check_expanded_drop_region(main)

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


func _reset_to_church(main: Control) -> Control:
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	for _i in range(6):
		await process_frame
	return _find_location(main)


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


func _find_detail(main: Control) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _find_slot(loc: Control) -> Control:
	if loc == null:
		return null
	return loc.get_node_or_null("PendingActionSlot") as Control


func _find_drop_zone(main: Control) -> Control:
	var zone: Control = main.get_node_or_null("%CardDropZone") as Control
	if zone == null:
		zone = main.find_child("CardDropZone", true, false) as Control
	return zone


func _find_expanded_drop_zone(main: Control) -> Control:
	var zone: Control = main.get_node_or_null("%ExpandedActionDropZone") as Control
	if zone == null:
		zone = main.find_child("ExpandedActionDropZone", true, false) as Control
	return zone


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


func _find_card_ctrl(hand: Control, card_id: String) -> Control:
	for node in _card_controls(hand):
		var data: CardData = node.get_meta("card") as CardData
		if data != null and data.id == card_id:
			return node
	return null


func _hand_has_id(hand: Control, card_id: String) -> bool:
	return _find_card_ctrl(hand, card_id) != null


func _prep_heroes_low() -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return null
	if group.heroes.size() < 2:
		var gi: int = int(_gs.get("active_group_index"))
		_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
		_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))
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


func _await_open(detail: Control) -> void:
	for _i in range(12):
		await process_frame
		if detail != null and detail.has_method("is_open") and bool(detail.call("is_open")):
			break
	if detail != null and detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
		await process_frame
		await process_frame


func _check_get_drag_data(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("_get_drag_data : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null or not green.has_method("_get_drag_data"):
		_fail("_get_drag_data : carte action / méthode")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	var ok := false
	var preview_size_ok := false
	if typeof(payload) == TYPE_DICTIONARY:
		var d: Dictionary = payload
		var card: CardData = d.get("card") as CardData
		ok = (
			str(d.get("kind", "")) == "group_action_card"
			and card != null
			and card.id == "priere_collective"
			and card.type == CardData.CardType.GROUP_ACTION
		)
		if d.has("preview_size") and d["preview_size"] is Vector2:
			var ps: Vector2 = d["preview_size"] as Vector2
			preview_size_ok = (
				ps.distance_to(green.size) < 2.0
				and ps.x >= 100.0
				and absf(ps.x - 110.0) > 1.0
			)
	if ok:
		_ok("_get_drag_data carte action → payload")
	else:
		_fail("_get_drag_data carte action → payload (%s)" % str(payload))
	if preview_size_ok:
		_ok("_get_drag_data : preview_size = taille carte main (≠ 110×165)")
	else:
		_fail("_get_drag_data : preview_size = taille carte main (≠ 110×165)")
	if green.has_method("_restore_origin_in_hand"):
		green.call("_restore_origin_in_hand")
	elif green.has_method("notification"):
		green.notification(Control.NOTIFICATION_DRAG_END)

	## Bonus : pas de drag.
	var bonus: Control = null
	for node in _card_controls(hand):
		var data: CardData = node.get_meta("card") as CardData
		if data != null and data.type == CardData.CardType.BONUS:
			bonus = node
			break
	if bonus != null and bonus.has_method("_get_drag_data"):
		var bonus_payload: Variant = bonus.call("_get_drag_data", Vector2(8, 8))
		if bonus_payload == null:
			_ok("_get_drag_data bonus → null")
		else:
			_fail("_get_drag_data bonus → null (%s)" % str(bonus_payload))
	else:
		_ok("_get_drag_data bonus → null (pas de carte bonus / pas de méthode)")


func _check_drag_preview_size_and_center(main: Control) -> void:
	## Aperçu : racine taille 0 + CardFace à -size/2 (centré curseur), taille = main.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("aperçu centré : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("aperçu centré : carte")
		return
	var card: CardData = green.get_meta("card") as CardData
	var card_size: Vector2 = green.size
	if card_size.x < 1.0:
		_fail("aperçu centré : taille carte")
		return
	if not green.has_method("make_centered_drag_preview"):
		_fail("aperçu centré : make_centered_drag_preview manquant")
		return
	var preview: Control = green.call("make_centered_drag_preview", card, card_size) as Control
	if preview == null:
		_fail("aperçu centré : preview null")
		return
	var face: Control = preview.get_node_or_null("CardFace") as Control
	var root_ok: bool = (
		preview.size.length() < 0.5
		and preview.mouse_filter == Control.MOUSE_FILTER_IGNORE
	)
	var face_ok: bool = (
		face != null
		and face.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and face.size.distance_to(card_size) < 1.0
		and face.position.distance_to(-card_size * 0.5) < 1.0
	)
	preview.free()
	if root_ok and face_ok:
		_ok("aperçu drag : racine nulle + face centrée (-size/2), taille main")
	else:
		_fail(
			"aperçu drag : racine nulle + face centrée (root_ok=%s face_ok=%s)"
			% [root_ok, face_ok]
		)


func _check_drag_preview_z_front(main: Control) -> void:
	## Aperçu / vol au premier plan : z absolu > cartes survolées et panneaux UI concernés.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("aperçu z-front : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null or not green.has_method("make_centered_drag_preview"):
		_fail("aperçu z-front : carte / méthode")
		return
	var card: CardData = green.get_meta("card") as CardData
	var card_size: Vector2 = green.size if green.size.x >= 1.0 else Vector2(165, 247.5)
	var preview: Control = green.call("make_centered_drag_preview", card, card_size) as Control
	if preview == null:
		_fail("aperçu z-front : preview null")
		return

	## Seuils UI connus (effectifs) : CardHand 5 + hover 20 → 25 ; slot 15 ; detail 30 ; popup 100.
	var hand_z: int = hand.z_index
	var hover_card_z: int = 20
	var detail: Control = _find_detail(main)
	var detail_z: int = detail.z_index if detail != null else 30
	var popup: Control = main.find_child("HoverDetailPopup", true, false) as Control
	var popup_z: int = popup.z_index if popup != null else 100
	var slot: Control = _find_slot(loc)
	var slot_z: int = slot.z_index if slot != null else 15
	var max_ui_z: int = maxi(
		hand_z + hover_card_z,
		maxi(detail_z, maxi(popup_z, slot_z))
	)

	var preview_z_ok: bool = (
		not preview.z_as_relative
		and preview.z_index > max_ui_z
	)
	var face: Control = preview.get_node_or_null("CardFace") as Control
	var face_z_ok: bool = (
		face != null
		and not face.z_as_relative
		and face.z_index > max_ui_z
	)
	preview.free()

	## Vol : même priorité de plan.
	var zone: Control = _find_drop_zone(main)
	if zone == null:
		_fail("aperçu z-front : zone")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	zone.call("_drop_data", Vector2.ZERO, payload)
	await process_frame
	var fly: Control = main.get_node_or_null("PendingFlyCard") as Control
	var fly_z_ok: bool = (
		fly != null
		and is_instance_valid(fly)
		and not fly.z_as_relative
		and fly.z_index > max_ui_z
	)
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	if is_instance_valid(green) and green.has_method("_restore_origin_in_hand"):
		green.call("_restore_origin_in_hand")

	if preview_z_ok and face_z_ok and fly_z_ok:
		_ok("aperçu/vol : z-index premier plan (>%d, z_as_relative=false)" % max_ui_z)
	else:
		_fail(
			"aperçu/vol : z-index premier plan (preview=%s face=%s fly=%s max_ui=%d)"
			% [preview_z_ok, face_z_ok, fly_z_ok, max_ui_z]
		)


func _check_slot_face_visible_after_interrupted_fly(main: Control) -> void:
	## Vol interrompu (finish_pending_fly_for_test / sync false) → face slot alpha 1, visible.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var zone: Control = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or zone == null:
		_fail("face slot après vol interrompu : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("face slot après vol interrompu : carte")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	green.notification(Control.NOTIFICATION_DRAG_BEGIN)
	zone.call("_drop_data", Vector2.ZERO, payload)
	if is_instance_valid(green):
		green.notification(Control.NOTIFICATION_DRAG_END)
	await process_frame
	## Vol encore actif : face slot masquée pendant l'anim.
	if not (loc.has_method("is_pending_fly_active") and bool(loc.call("is_pending_fly_active"))):
		_fail("face slot après vol interrompu : vol non démarré")
		return
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame

	var slot: Control = _find_slot(loc)
	var face: Control = slot.get_node_or_null("CardFace") as Control if slot != null else null
	var pending: Variant = _gs.call("get_pending_group_action")
	var face_ok: bool = (
		pending != null
		and str(pending.id) == "priere_collective"
		and slot != null
		and slot.visible
		and face != null
		and face.visible
		and absf(face.modulate.a - 1.0) <= 0.05
		and absf(face.self_modulate.a - 1.0) <= 0.05
	)
	if face_ok:
		_ok("vol interrompu : slot visible, face alpha 1")
	else:
		_fail(
			"vol interrompu : slot visible, face alpha 1 (slot=%s face_a=%.3f pending=%s)"
			% [
				slot.visible if slot else false,
				face.modulate.a if face else -1.0,
				str(pending.id) if pending else "null",
			]
		)

	## Drop refusé / annulé : carte de retour en main, alpha 1.
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	await process_frame
	hand = _find_hand(loc)
	var back: Control = _find_card_ctrl(hand, "priere_collective")
	var back_ok: bool = (
		back != null
		and back.visible
		and absf(back.modulate.a - 1.0) <= 0.05
		and absf(back.self_modulate.a - 1.0) <= 0.05
	)
	if back_ok:
		_ok("après annulation pending : carte visible en main (alpha 1)")
	else:
		_fail(
			"après annulation pending : carte visible en main (a=%.3f)"
			% [back.modulate.a if back else -1.0]
		)


func _check_fly_starts_from_release(main: Control) -> void:
	## Au dépôt : vol démarre du rectangle aperçu au lâcher (centré drop, taille main).
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var zone: Control = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or zone == null:
		_fail("vol depuis lâcher : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null or not green.has_method("_get_drag_data"):
		_fail("vol depuis lâcher : carte")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	if typeof(payload) != TYPE_DICTIONARY:
		_fail("vol depuis lâcher : payload")
		return
	var preview_size: Vector2 = (payload as Dictionary).get("preview_size", green.size) as Vector2
	## Point de lâcher hors main, dans la zone cadre (coords globales → locales zone).
	var drop_center := Vector2(1180.0, 480.0)
	var zone_rect: Rect2 = zone.get_global_rect()
	if not zone_rect.has_point(drop_center):
		drop_center = zone_rect.get_center()
	var local_at: Vector2 = drop_center - zone.global_position
	if not bool(zone.call("_can_drop_data", local_at, payload)):
		_fail("vol depuis lâcher : can_drop")
		return
	zone.call("_drop_data", local_at, payload)
	await process_frame
	var fly: Control = main.get_node_or_null("PendingFlyCard") as Control
	var expected_pos: Vector2 = drop_center - preview_size * 0.5
	var start_ok: bool = false
	if fly != null and is_instance_valid(fly):
		start_ok = (
			fly.global_position.distance_to(expected_pos) < 3.0
			and fly.size.distance_to(preview_size) < 3.0
		)
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	if start_ok:
		_ok("vol depuis lâcher : départ = aperçu centré sur drop (taille main)")
	else:
		_fail(
			"vol depuis lâcher : départ = aperçu centré sur drop (fly=%s want_pos=%s want_size=%s)"
			% [fly.global_position if fly else "null", expected_pos, preview_size]
		)


func _check_can_drop(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var zone: Control = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or zone == null:
		_fail("_can_drop_data : setup")
		return
	if not zone.has_method("_can_drop_data"):
		_fail("_can_drop_data : méthode zone")
		return

	var green: Control = _find_card_ctrl(hand, "priere_collective")
	var usable: Variant = green.call("_get_drag_data", Vector2.ZERO) if green else null
	var can_ok: bool = bool(zone.call("_can_drop_data", Vector2.ZERO, usable))
	if can_ok:
		_ok("_can_drop_data zone : carte action utilisable = true")
	else:
		_fail("_can_drop_data zone : carte action utilisable = true")

	## Non utilisable ce tour.
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		group.group_action_used_this_turn = true
	var can_busy: bool = bool(zone.call("_can_drop_data", Vector2.ZERO, usable))
	if group != null:
		group.group_action_used_this_turn = false
	if not can_busy:
		_ok("_can_drop_data zone : carte non utilisable = false")
	else:
		_fail("_can_drop_data zone : carte non utilisable = false")

	var foreign_ok: bool = bool(zone.call("_can_drop_data", Vector2.ZERO, {"group_index": 0, "hero_id": "x"}))
	var junk_ok: bool = bool(zone.call("_can_drop_data", Vector2.ZERO, "nope"))
	if not foreign_ok and not junk_ok:
		_ok("_can_drop_data zone : payload étranger = false")
	else:
		_fail("_can_drop_data zone : payload étranger = false")

	## PendingActionSlot (via API écran) quand une carte est déjà en attente.
	if loc.has_method("can_drop_group_action_card"):
		var can_slot: bool = bool(loc.call("can_drop_group_action_card", usable))
		if can_slot:
			_ok("_can_drop_data slot/écran : carte action utilisable = true")
		else:
			_fail("_can_drop_data slot/écran : carte action utilisable = true")
	else:
		_fail("_can_drop_data slot/écran : méthode manquante")


func _check_drop_to_slot(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var zone: Control = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or zone == null:
		_fail("_drop_data : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("_drop_data : carte")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	if not bool(zone.call("_can_drop_data", Vector2.ZERO, payload)):
		_fail("_drop_data : can_drop refusé")
		return
	zone.call("_drop_data", Vector2.ZERO, payload)
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame

	var pending: Variant = _gs.call("get_pending_group_action")
	var slot: Control = _find_slot(loc)
	var face: Control = slot.get_node_or_null("CardFace") as Control if slot != null else null
	var pending_ok: bool = pending != null and str(pending.id) == "priere_collective"
	var slot_vis: bool = slot != null and slot.visible
	var face_vis: bool = (
		face != null
		and face.visible
		and absf(face.modulate.a - 1.0) <= 0.05
		and absf(face.self_modulate.a - 1.0) <= 0.05
	)
	var gone: bool = not _hand_has_id(hand, "priere_collective")
	if pending_ok and slot_vis and face_vis and gone:
		_ok("_drop_data : pending + slot visible + face alpha 1 + retirée de la main")
	else:
		_fail(
			"_drop_data : pending + slot + face (pending=%s slot=%s face=%s gone=%s)"
			% [pending_ok, slot_vis, face_vis, gone]
		)


func _check_replace_via_drop(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var zone: Control = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or zone == null:
		_fail("remplacement drop : setup")
		return

	var first: Control = _find_card_ctrl(hand, "priere_collective")
	var p1: Variant = first.call("_get_drag_data", Vector2.ZERO)
	zone.call("_drop_data", Vector2.ZERO, p1)
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame

	var second: Control = _find_card_ctrl(hand, "marche_forcee")
	if second == null:
		_fail("remplacement drop : 2ᵉ carte")
		return
	var p2: Variant = second.call("_get_drag_data", Vector2.ZERO)
	## Dépôt via API écran (slot visible / zone IGNORE) — même effet.
	if loc.has_method("drop_group_action_card"):
		loc.call("drop_group_action_card", p2)
	else:
		zone.call("_drop_data", Vector2.ZERO, p2)
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame

	var pending: Variant = _gs.call("get_pending_group_action")
	var first_back: bool = _hand_has_id(hand, "priere_collective")
	var second_gone: bool = not _hand_has_id(hand, "marche_forcee")
	var ok: bool = (
		pending != null
		and str(pending.id) == "marche_forcee"
		and first_back
		and second_gone
	)
	if ok:
		_ok("remplacement drop : 2ᵉ verte au slot, 1ʳᵉ revient en main")
	else:
		_fail(
			"remplacement drop : 2ᵉ verte au slot, 1ʳᵉ revient en main (pending=%s back=%s gone2=%s)"
			% [str(pending.id) if pending else "null", first_back, second_gone]
		)


func _check_origin_hidden_during_drag(main: Control) -> void:
	## Début du drag → carte d'origine masquée (alpha 0), place/rect inchangée.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("masque drag : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null or not green.has_method("_get_drag_data"):
		_fail("masque drag : carte")
		return
	var rect_before: Rect2 = green.get_global_rect()
	var size_before: Vector2 = green.size
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	green.notification(Control.NOTIFICATION_DRAG_BEGIN)
	await process_frame
	## Re-résoudre le nœud (si rebuild) : doit rester masqué.
	green = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("masque drag : carte absente après begin")
		return
	var alpha_ok: bool = absf(green.modulate.a) <= 0.05
	var rect_after: Rect2 = green.get_global_rect()
	var place_ok: bool = (
		rect_before.position.distance_to(rect_after.position) < 2.0
		and absf(rect_before.size.x - rect_after.size.x) < 2.0
		and absf(rect_before.size.y - rect_after.size.y) < 2.0
		and green.visible
		and size_before.distance_to(green.size) < 2.0
	)
	var payload_ok: bool = typeof(payload) == TYPE_DICTIONARY
	if alpha_ok and place_ok and payload_ok:
		_ok("début drag : origine alpha 0, place inchangée")
	else:
		_fail(
			"début drag : origine alpha 0, place inchangée (a=%.3f place=%s payload=%s)"
			% [green.modulate.a, place_ok, payload_ok]
		)
	## Nettoyage sans dépôt.
	green.notification(Control.NOTIFICATION_DRAG_END)
	await process_frame


func _check_siblings_stay_visible_on_drag_begin(main: Control) -> void:
	## DRAG_BEGIN est diffusé à tous les HandCard : seules la source doit s'effacer.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("siblings drag : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null or not green.has_method("_get_drag_data"):
		_fail("siblings drag : carte")
		return
	var others_before: Array[Control] = []
	for node in _card_controls(hand):
		if node != green:
			others_before.append(node)
	if others_before.is_empty():
		_fail("siblings drag : pas d'autres cartes")
		return
	green.call("_get_drag_data", Vector2(8, 8))
	## Comme le moteur : chaque HandCard reçoit NOTIFICATION_DRAG_BEGIN.
	for node in _card_controls(hand):
		node.notification(Control.NOTIFICATION_DRAG_BEGIN)
	await process_frame
	green = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("siblings drag : source absente après begin")
		return
	var source_hidden: bool = absf(green.modulate.a) <= 0.05
	var others_visible := true
	for node in _card_controls(hand):
		if node == green:
			continue
		if absf(node.modulate.a - 1.0) > 0.05:
			others_visible = false
			break
	if source_hidden and others_visible:
		_ok("début drag : autres cartes restent visibles (alpha 1)")
	else:
		_fail(
			"début drag : autres cartes restent visibles (source_a=%.3f others_ok=%s)"
			% [green.modulate.a, others_visible]
		)
	## Fin drag annulé → toutes visibles.
	for node in _card_controls(hand):
		node.notification(Control.NOTIFICATION_DRAG_END)
	await process_frame
	var all_visible := true
	for node in _card_controls(hand):
		if absf(node.modulate.a - 1.0) > 0.05:
			all_visible = false
			break
	if all_visible:
		_ok("fin drag annulé : toutes les cartes visibles")
	else:
		_fail("fin drag annulé : toutes les cartes visibles")


func _check_origin_restored_on_drag_cancel(main: Control) -> void:
	## Fin du drag sans dépôt → carte de nouveau visible.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("restore drag cancel : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("restore drag cancel : carte")
		return
	green.call("_get_drag_data", Vector2(8, 8))
	green.notification(Control.NOTIFICATION_DRAG_BEGIN)
	await process_frame
	green = _find_card_ctrl(hand, "priere_collective")
	if green == null or absf(green.modulate.a) > 0.05:
		_fail("restore drag cancel : pas masquée avant END")
		return
	green.notification(Control.NOTIFICATION_DRAG_END)
	await process_frame
	green = _find_card_ctrl(hand, "priere_collective")
	var pending: Variant = _gs.call("get_pending_group_action")
	var visible_ok: bool = (
		green != null
		and absf(green.modulate.a - 1.0) <= 0.05
		and _hand_has_id(hand, "priere_collective")
		and pending == null
	)
	if visible_ok:
		_ok("fin drag sans dépôt : carte de nouveau visible")
	else:
		_fail(
			"fin drag sans dépôt : carte de nouveau visible (a=%.3f pending=%s)"
			% [green.modulate.a if green else -1.0, pending != null]
		)


func _find_oblique_action_card(hand: Control) -> Control:
	var fallback: Control = null
	for node in _card_controls(hand):
		var data: CardData = node.get_meta("card") as CardData
		if data == null or data.type != CardData.CardType.GROUP_ACTION:
			continue
		if fallback == null:
			fallback = node
		if absf(float(node.get_meta("rest_rot", 0.0))) > 0.5:
			return node
	return fallback


func _await_drag_return_settle() -> void:
	## DRAG_RETURN_SEC ≈ 0,20 s + marge frames headless.
	for _i in range(28):
		await process_frame


func _check_drag_cancel_smooth_return(main: Control) -> void:
	## Relâchement hors zone : tween unique vers (base_local, rest_rot, scale 1),
	## rotation progressive vers l'oblique (sans snap 0° → rest_rot), survol annule.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("retour drag fluide : setup")
		return
	var green: Control = _find_oblique_action_card(hand)
	if green == null:
		_fail("retour drag fluide : carte action oblique")
		return
	var rest_rot: float = float(green.get_meta("rest_rot", 0.0))
	var base_local: Vector2 = green.get_meta("base_local", green.position) as Vector2
	var rest_z: int = int(green.get_meta("rest_z", green.z_index))
	if absf(rest_rot) <= 0.5:
		_fail("retour drag fluide : rest_rot non nul (got %.2f)" % rest_rot)
		return

	green.mouse_entered.emit()
	for _h in range(16):
		await process_frame
	green.call("_get_drag_data", Vector2(8, 8))
	green.notification(Control.NOTIFICATION_DRAG_BEGIN)
	await process_frame
	green = _find_oblique_action_card(hand)
	if green == null:
		_fail("retour drag fluide : carte absente après begin")
		return
	green.notification(Control.NOTIFICATION_DRAG_END)

	var alpha_ok: bool = absf(green.modulate.a - 1.0) <= 0.05
	var tw_var: Variant = green.get_meta("hover_tween") if green.has_meta("hover_tween") else null
	var tween_ok: bool = tw_var is Tween and is_instance_valid(tw_var)
	var rot_start: float = green.rotation_degrees
	if not (alpha_ok and tween_ok):
		_fail(
			"retour drag fluide : tween unique immédiat (a=%.3f tween=%s rot=%.2f)"
			% [green.modulate.a, tween_ok, rot_start]
		)
		return
	_ok("retour drag fluide : alpha 1 + tween unique au relâchement")

	var prev_rot: float = rot_start
	var max_step: float = 0.0
	var progressed := false
	var snapped_from_zero := false
	var stayed_zero_frames: int = 0
	for _i in range(20):
		await process_frame
		if not is_instance_valid(green):
			break
		var rot: float = green.rotation_degrees
		var step: float = absf(rot - prev_rot)
		max_step = maxf(max_step, step)
		if absf(rot_start) <= 1.0 and absf(rot) <= 0.35:
			stayed_zero_frames += 1
		if absf(rot - rest_rot) + 0.35 < absf(rot_start - rest_rot):
			progressed = true
		## Snap : rester ~0 puis sauter d'un coup vers rest_rot.
		if stayed_zero_frames >= 6 and absf(prev_rot) <= 0.5 and absf(rot - rest_rot) <= 0.6:
			snapped_from_zero = true
		prev_rot = rot

	await _await_drag_return_settle()
	green = _find_oblique_action_card(hand)
	if green == null:
		_fail("retour drag fluide : carte absente en fin de tween")
		return
	base_local = green.get_meta("base_local", base_local) as Vector2
	rest_rot = float(green.get_meta("rest_rot", rest_rot))
	rest_z = int(green.get_meta("rest_z", rest_z))
	var end_ok: bool = (
		green.position.distance_to(base_local) <= 1.5
		and absf(green.rotation_degrees - rest_rot) <= 0.6
		and green.scale.distance_to(Vector2.ONE) <= 0.02
		and green.z_index == rest_z
	)
	var smooth_ok: bool = progressed and not snapped_from_zero and max_step < absf(rest_rot) * 0.85
	if smooth_ok:
		_ok("retour drag fluide : rotation progresse vers rest_rot sans snap")
	else:
		_fail(
			"retour drag fluide : rotation progresse vers rest_rot sans snap (prog=%s snap=%s max_step=%.2f rest=%.2f)"
			% [progressed, snapped_from_zero, max_step, rest_rot]
		)
	if end_ok:
		_ok("retour drag fluide : fin = (base_local, rest_rot, rest_z)")
	else:
		_fail(
			"retour drag fluide : fin = (base_local, rest_rot, rest_z) pos=%s rot=%.2f z=%d want_z=%d"
			% [str(green.position), green.rotation_degrees, green.z_index, rest_z]
		)

	## Survol pendant le retour : le tween précédent est annulé proprement.
	green.mouse_entered.emit()
	for _h2 in range(16):
		await process_frame
	green.call("_get_drag_data", Vector2(8, 8))
	green.notification(Control.NOTIFICATION_DRAG_BEGIN)
	await process_frame
	green = _find_oblique_action_card(hand)
	if green == null:
		_fail("retour drag fluide : carte absente avant survol pendant retour")
		return
	green.notification(Control.NOTIFICATION_DRAG_END)
	var return_tw: Variant = green.get_meta("hover_tween") if green.has_meta("hover_tween") else null
	green.mouse_entered.emit()
	await process_frame
	var after_tw: Variant = green.get_meta("hover_tween") if green.has_meta("hover_tween") else null
	var return_killed := true
	if return_tw is Tween and is_instance_valid(return_tw):
		return_killed = not (return_tw as Tween).is_valid()
	var hover_replaced: bool = after_tw is Tween and is_instance_valid(after_tw) and after_tw != return_tw
	if return_killed and hover_replaced:
		_ok("retour drag fluide : survol pendant le retour annule le tween précédent")
	else:
		_fail(
			"retour drag fluide : survol pendant le retour annule le tween précédent (killed=%s replaced=%s)"
			% [return_killed, hover_replaced]
		)
	green.mouse_exited.emit()
	await _await_drag_return_settle()


func _check_drop_no_hand_duplicate(main: Control) -> void:
	## Dépôt réussi → pending + slot, pas de doublon visible dans la main.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var zone: Control = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or zone == null:
		_fail("drop sans doublon : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("drop sans doublon : carte")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	green.notification(Control.NOTIFICATION_DRAG_BEGIN)
	await process_frame
	if not bool(zone.call("_can_drop_data", Vector2.ZERO, payload)):
		_fail("drop sans doublon : can_drop refusé")
		return
	zone.call("_drop_data", Vector2.ZERO, payload)
	## Simule fin de drag moteur après dépôt.
	if is_instance_valid(green):
		green.notification(Control.NOTIFICATION_DRAG_END)
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame

	var pending: Variant = _gs.call("get_pending_group_action")
	var slot: Control = _find_slot(loc)
	var pending_ok: bool = pending != null and str(pending.id) == "priere_collective"
	var slot_vis: bool = slot != null and slot.visible
	var gone: bool = not _hand_has_id(hand, "priere_collective")
	if pending_ok and slot_vis and gone:
		_ok("dépôt réussi : pending + slot, pas de doublon en main")
	else:
		_fail(
			"dépôt réussi : pending + slot, pas de doublon en main (pending=%s slot=%s gone=%s)"
			% [pending_ok, slot_vis, gone]
		)


func _check_click_flow_still_works(main: Control) -> void:
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	_prep_heroes_low()
	if loc == null or hand == null:
		_fail("flux clic : setup")
		return
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("flux clic : carte")
		return
	## Simule clic au relâché (nouveau comportement GROUP_ACTION).
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = green.size * 0.5
	press.global_position = green.global_position + green.size * 0.5
	green.gui_input.emit(press)
	await process_frame
	var detail: Control = _find_detail(main)
	var opened_on_press := false
	if detail != null and detail.has_method("is_open"):
		opened_on_press = bool(detail.call("is_open"))
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = press.position
	release.global_position = press.global_position
	green.gui_input.emit(release)
	await _await_open(detail)
	var opened: bool = detail != null and detail.has_method("is_open") and bool(detail.call("is_open"))
	if opened_on_press:
		_fail("flux clic : fiche ne doit pas s'ouvrir au pressé")
		return
	if not opened:
		_fail("flux clic : fiche au relâché")
		return
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if action_btn == null or action_btn.disabled or action_btn.text != "Choose":
		_fail("flux clic : bouton Choisir")
		return
	action_btn.pressed.emit()
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	var pending: Variant = _gs.call("get_pending_group_action")
	var slot: Control = _find_slot(loc)
	if pending != null and str(pending.id) == "priere_collective" and slot != null and slot.visible:
		_ok("flux clic : carte → fiche → Choisir toujours OK")
	else:
		_fail("flux clic : carte → fiche → Choisir toujours OK")


func _check_expanded_drop_region(main: Control) -> void:
	## RM-180 : région bas-droite (hors cadre coins) + dépôt sur Next Turn + hors région + refus.
	var loc: Control = await _reset_to_church(main)
	var hand: Control = _find_hand(loc)
	var expanded: Control = _find_expanded_drop_zone(main)
	var frame: Control = _find_drop_zone(main)
	var next_btn: Button = main.get_node_or_null("%NextTurnButton") as Button
	_prep_heroes_low()
	if loc == null or hand == null or expanded == null or next_btn == null:
		_fail("région élargie : setup")
		return
	if not expanded.has_method("_can_drop_data") or not expanded.has_method("_drop_data"):
		_fail("région élargie : méthodes drop")
		return

	## Géométrie : proportions 765/1280 × 210/720 à 1280×720.
	await process_frame
	await process_frame
	var er: Rect2 = expanded.get_global_rect()
	var geom_ok: bool = (
		absf(er.position.x - 765.0) < 2.0
		and absf(er.position.y - 210.0) < 2.0
		and absf(er.end.x - 1280.0) < 2.0
		and absf(er.end.y - 720.0) < 2.0
	)
	if geom_ok:
		_ok("région élargie : rect ≈ (765,210)-(1280,720)")
	else:
		_fail(
			"région élargie : rect ≈ (765,210)-(1280,720) (got %s)" % str(er)
		)

	## 1) Dépôt hors cadre, dans la région (près du bord droit).
	var green: Control = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("région élargie : carte")
		return
	var payload: Variant = green.call("_get_drag_data", Vector2(8, 8))
	var local_right := Vector2(er.size.x - 20.0, er.size.y * 0.55)
	## S'assurer que ce point n'est pas dans CardDropZone.
	var global_right: Vector2 = er.position + local_right
	if frame != null and frame.get_global_rect().has_point(global_right):
		local_right = Vector2(er.size.x - 8.0, er.size.y - 8.0)
		global_right = er.position + local_right
	if not bool(expanded.call("_can_drop_data", local_right, payload)):
		_fail("région élargie : can_drop bord droit")
		return
	expanded.call("_drop_data", local_right, payload)
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	var pending: Variant = _gs.call("get_pending_group_action")
	var slot: Control = _find_slot(loc)
	if pending != null and str(pending.id) == "priere_collective" and slot != null and slot.visible:
		_ok("région élargie : dépôt hors cadre → pending")
	else:
		_fail("région élargie : dépôt hors cadre → pending")
		return

	## Reset pour dépôt sur Next Turn.
	loc = await _reset_to_church(main)
	hand = _find_hand(loc)
	_prep_heroes_low()
	green = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("Next Turn drop : carte")
		return
	payload = green.call("_get_drag_data", Vector2(8, 8))
	## Même API que la zone (forwarding → mêmes can/drop).
	if not bool(expanded.call("_can_drop_data", Vector2.ZERO, payload)):
		_fail("Next Turn drop : can_drop")
		return
	## Simule dépôt « sur » Next Turn via forwarding (mêmes callbacks que la zone).
	expanded.call("_drop_data", Vector2.ZERO, payload)
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	pending = _gs.call("get_pending_group_action")
	slot = _find_slot(loc)
	var drop_next_ok: bool = (
		pending != null
		and str(pending.id) == "priere_collective"
		and slot != null
		and slot.visible
	)
	## Clic Next Turn toujours reçu (bouton cliquable, pas bloqué par zone STOP).
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	await process_frame
	## has_point de la zone élargie doit exclure le bouton.
	var btn_center_local: Vector2 = next_btn.get_global_rect().get_center() - er.position
	var excludes_btn := true
	if expanded.has_method("_has_point"):
		excludes_btn = not bool(expanded.call("_has_point", btn_center_local))
	## Zone élargie IGNORE hors drag + exclut le bouton → clics Next Turn OK.
	var expanded_idle_ok: bool = expanded.mouse_filter == Control.MOUSE_FILTER_IGNORE
	var clickable: bool = (
		next_btn.mouse_filter == Control.MOUSE_FILTER_STOP
		and next_btn.visible
		and not next_btn.disabled
		and excludes_btn
		and expanded_idle_ok
	)
	## Signal pressed toujours émissible (handler main + test).
	var press_flag: Dictionary = {"n": 0}
	var on_press := func() -> void: press_flag["n"] = int(press_flag["n"]) + 1
	next_btn.pressed.connect(on_press)
	next_btn.pressed.emit()
	await process_frame
	if next_btn.pressed.is_connected(on_press):
		next_btn.pressed.disconnect(on_press)
	var pressed_ok: bool = int(press_flag["n"]) >= 1
	if drop_next_ok and clickable and pressed_ok:
		_ok("Next Turn : dépôt OK + clic toujours reçu")
	else:
		_fail(
			"Next Turn : dépôt OK + clic (drop=%s exclude=%s clickable=%s press=%s)"
			% [drop_next_ok, excludes_btn, clickable, pressed_ok]
		)

	## 3) Hors région (centre écran) : la zone élargie ne couvre pas ce point.
	var center := Vector2(640.0, 360.0)
	var outside: bool = not er.has_point(center)
	if outside:
		_ok("hors région : centre écran hors ExpandedActionDropZone")
	else:
		_fail("hors région : centre écran hors ExpandedActionDropZone")

	## 4) Carte non utilisable refusée (règles inchangées).
	loc = await _reset_to_church(main)
	hand = _find_hand(loc)
	_prep_heroes_low()
	green = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("refus non utilisable : carte")
		return
	payload = green.call("_get_drag_data", Vector2.ZERO)
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		group.group_action_used_this_turn = true
	var refused: bool = not bool(expanded.call("_can_drop_data", Vector2.ZERO, payload))
	if group != null:
		group.group_action_used_this_turn = false
	if refused:
		_ok("région élargie : carte non utilisable refusée")
	else:
		_fail("région élargie : carte non utilisable refusée")

	## Bonus : _has_point sur le cadre coins → false (CardDropZone prioritaire / exclue).
	if frame != null and expanded.has_method("_has_point"):
		var frame_local: Vector2 = frame.get_global_rect().get_center() - er.position
		if not bool(expanded.call("_has_point", frame_local)):
			_ok("région élargie : _has_point exclut CardDropZone")
		else:
			_fail("région élargie : _has_point exclut CardDropZone")
	else:
		_ok("région élargie : _has_point exclut CardDropZone (N/A)")

	## 5) Avec carte déjà posée : région élargie reste active (hits) + remplacement hors cadre.
	loc = await _reset_to_church(main)
	hand = _find_hand(loc)
	expanded = _find_expanded_drop_zone(main)
	frame = _find_drop_zone(main)
	_prep_heroes_low()
	if loc == null or hand == null or expanded == null:
		_fail("région élargie pending : setup")
		return
	green = _find_card_ctrl(hand, "priere_collective")
	if green == null:
		_fail("région élargie pending : 1ʳᵉ carte")
		return
	payload = green.call("_get_drag_data", Vector2(8, 8))
	expanded.call("_drop_data", Vector2(er.size.x - 20.0, er.size.y * 0.55), payload)
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame

	## Géométrie inchangée + hits toujours autorisés (pas de set_drop_hits_enabled false).
	er = expanded.get_global_rect()
	var geom_pending_ok: bool = (
		absf(er.position.x - 765.0) < 2.0
		and absf(er.position.y - 210.0) < 2.0
		and absf(er.end.x - 1280.0) < 2.0
		and absf(er.end.y - 720.0) < 2.0
	)
	var hits_ok: bool = true
	if expanded.has_method("is_drop_hits_enabled"):
		hits_ok = bool(expanded.call("is_drop_hits_enabled"))
	## Hors drag : toujours IGNORE (ne bloque pas clic annulation / UI).
	var idle_ignore: bool = expanded.mouse_filter == Control.MOUSE_FILTER_IGNORE
	slot = _find_slot(loc)
	var slot_clickable: bool = (
		slot != null
		and slot.visible
		and slot.mouse_filter == Control.MOUSE_FILTER_STOP
	)
	if geom_pending_ok and hits_ok and idle_ignore and slot_clickable:
		_ok(
			"avec pending : région ≈515×510 hits ON, IGNORE hors drag, slot cliquable"
		)
	else:
		_fail(
			"avec pending : région hits/slot (geom=%s hits=%s ignore=%s slot=%s rect=%s)"
			% [geom_pending_ok, hits_ok, idle_ignore, slot_clickable, str(er)]
		)

	## Remplacement via point hors cadre / hors slot (bord droit région élargie).
	var second: Control = _find_card_ctrl(hand, "marche_forcee")
	if second == null:
		_fail("région élargie replace : 2ᵉ carte")
		return
	var p2: Variant = second.call("_get_drag_data", Vector2(8, 8))
	var replace_local := Vector2(er.size.x - 20.0, er.size.y * 0.55)
	var replace_global: Vector2 = er.position + replace_local
	if frame != null and frame.get_global_rect().has_point(replace_global):
		replace_local = Vector2(er.size.x - 8.0, er.size.y - 8.0)
		replace_global = er.position + replace_local
	if slot != null and slot.get_global_rect().has_point(replace_global):
		replace_local = Vector2(er.size.x - 8.0, 40.0)
		replace_global = er.position + replace_local
	if not bool(expanded.call("_can_drop_data", replace_local, p2)):
		_fail("région élargie replace : can_drop")
		return
	expanded.call("_drop_data", replace_local, p2)
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	pending = _gs.call("get_pending_group_action")
	var first_back: bool = _hand_has_id(hand, "priere_collective")
	var second_gone: bool = not _hand_has_id(hand, "marche_forcee")
	var replace_ok: bool = (
		pending != null
		and str(pending.id) == "marche_forcee"
		and first_back
		and second_gone
	)
	if replace_ok:
		_ok("région élargie : remplacement hors cadre (2ᵉ verte → slot, 1ʳᵉ revient)")
	else:
		_fail(
			"région élargie : remplacement hors cadre (pending=%s back=%s gone2=%s)"
			% [str(pending.id) if pending else "null", first_back, second_gone]
		)
