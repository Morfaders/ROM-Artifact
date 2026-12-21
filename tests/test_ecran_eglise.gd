extends SceneTree

const TEST_SAVE := "user://test_ecran_eglise_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	## Force 16:9 réel (le headless peut sinon rester en 1280×1280).
	root.size = Vector2i(1280, 720)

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
	elif "current_step" in _gs:
		_gs.set("current_step", _gs.Step.CHURCH)
	_check_fin_du_tour_card_data()
	_check_fin_du_tour_locked_before_combat()
	## RM179 : Fin du tour / Repas exigent un combat terminé dans le lieu courant.
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	_check_fin_du_tour_available_after_combat()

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
	await process_frame
	await process_frame
	await process_frame
	await process_frame

	if int(_gs.get("current_step")) != int(_gs.Step.CHURCH):
		_fail("current_step == CHURCH (got %s)" % str(_gs.get("current_step")))
	else:
		_ok("current_step == CHURCH")

	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null:
		_fail("StepHost exists")
		main.queue_free()
		_finish()
		return
	_ok("StepHost exists")

	var church: Control = null
	for child in step_host.get_children():
		if child is Control and String(child.name) == "Church":
			church = child as Control
			break
	if church == null and step_host.get_child_count() > 0:
		church = step_host.get_child(0) as Control
	if church == null:
		_fail("church step scene exists")
		main.queue_free()
		_finish()
		return
	_ok("church step scene exists")

	_check_removed_nodes(church)
	_check_forbidden_texts(church)
	_check_title(main, church)
	_check_no_launch_button(main, church)
	await _check_fin_du_tour_advances(main, church)

	main.queue_free()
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


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _find_eglise_title(root_node: Node) -> Label:
	if root_node is Label:
		var label: Label = root_node as Label
		if label.visible and label.text.strip_edges() == "Church":
			return label
	for child in root_node.get_children():
		var found: Label = _find_eglise_title(child)
		if found != null:
			return found
	return null


func _check_removed_nodes(church: Control) -> void:
	if church.get_node_or_null("Body") != null:
		_fail("no Body node")
	else:
		_ok("no Body node")
	if church.get_node_or_null("PriestRow") != null:
		_fail("no PriestRow")
	else:
		_ok("no PriestRow")
	if church.get_node_or_null("PriestRow/PriestMarker") != null or church.find_child("PriestMarker", true, false) != null:
		_fail("no PriestMarker")
	else:
		_ok("no PriestMarker")
	if church.get_node_or_null("PriestRow/PriestLabel") != null or church.find_child("PriestLabel", true, false) != null:
		_fail("no PriestLabel")
	else:
		_ok("no PriestLabel")
	if church.get_node_or_null("Content") != null:
		_fail("no Content container")
	else:
		_ok("no Content container")


func _check_forbidden_texts(church: Control) -> void:
	var has_pretre_label := false
	var has_accueille := false
	var stack: Array[Node] = [church]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Label:
			var text: String = (node as Label).text
			if text.strip_edges() == "Prêtre":
				has_pretre_label = true
			if text.to_lower().contains("accueille"):
				has_accueille = true
		for child in node.get_children():
			stack.append(child)
	if has_pretre_label:
		_fail("no Label 'Prêtre'")
	else:
		_ok("no Label 'Prêtre'")
	if has_accueille:
		_fail("no description containing 'accueille'")
	else:
		_ok("no description containing 'accueille'")


func _check_title(main: Control, church: Control) -> void:
	var title: Label = _find_eglise_title(main)
	if title == null:
		title = _find_eglise_title(church)
	if title == null:
		_fail("title 'Church' exists")
		return
	_ok("title 'Church' exists")
	if not title.visible:
		_fail("title visible")
	else:
		_ok("title visible")

	var vp: Rect2 = main.get_viewport_rect()
	var title_rect: Rect2 = title.get_global_rect()
	if title_rect.position.y <= 40.0:
		_ok("title top <= 40px (got %.1f)" % title_rect.position.y)
	else:
		_fail("title top <= 40px (got %.1f)" % title_rect.position.y)

	var title_cx: float = title_rect.position.x + title_rect.size.x * 0.5
	var screen_cx: float = vp.size.x * 0.5
	var dx: float = absf(title_cx - screen_cx)
	if dx <= 8.0:
		_ok("title centered horizontally (dx=%.1f)" % dx)
	else:
		_fail("title centered horizontally (dx=%.1f, title_cx=%.1f screen_cx=%.1f)" % [dx, title_cx, screen_cx])

	var top_right: Control = main.get_node_or_null("TopRightButtons") as Control
	var group_column: Control = main.get_node_or_null("%GroupColumn") as Control
	if top_right != null and _rects_overlap(title_rect, top_right.get_global_rect()):
		_fail("title does not overlap TopRightButtons")
	else:
		_ok("title does not overlap TopRightButtons")
	if group_column != null and _rects_overlap(title_rect, group_column.get_global_rect()):
		_fail("title does not overlap GroupColumn")
	else:
		_ok("title does not overlap GroupColumn")


func _check_no_launch_button(main: Control, church: Control) -> void:
	var launch: Button = church.get_node_or_null("%LaunchButton") as Button
	if launch == null:
		launch = church.find_child("LaunchButton", true, false) as Button
	if launch == null:
		_ok("LaunchButton absent")
	else:
		_fail("LaunchButton absent")

	var turn_col: Control = main.get_node_or_null("TurnColumn") as Control
	if turn_col == null:
		turn_col = main.find_child("TurnColumn", true, false) as Control
	var next_turn: Control = main.get_node_or_null("%NextTurnButton") as Control
	var turn_lbl: Control = main.get_node_or_null("%TurnLabel") as Control
	var drop_zone: Control = main.get_node_or_null("%CardDropZone") as Control
	if drop_zone == null and turn_col != null:
		drop_zone = turn_col.get_node_or_null("CardDropZone") as Control

	## Colonne visuelle : CardDropZone au-dessus TurnLabel au-dessus NextTurnButton.
	if drop_zone != null and turn_lbl != null and next_turn != null:
		var order_box: Control = turn_lbl.get_parent() as Control
		if order_box == null or not (order_box is PanelContainer):
			order_box = turn_lbl
		var drop_r: Rect2 = drop_zone.get_global_rect()
		var turn_r: Rect2 = order_box.get_global_rect()
		var next_r: Rect2 = next_turn.get_global_rect()
		var drop_bottom: float = drop_r.position.y + drop_r.size.y
		var turn_bottom: float = turn_r.position.y + turn_r.size.y
		if drop_bottom <= turn_r.position.y + 0.5 and turn_bottom <= next_r.position.y + 0.5:
			_ok("CardDropZone au-dessus TurnLabel au-dessus NextTurnButton")
		else:
			_fail(
				"CardDropZone au-dessus TurnLabel au-dessus NextTurnButton (drop_bot=%.1f turn_top=%.1f turn_bot=%.1f next_top=%.1f)"
				% [drop_bottom, turn_r.position.y, turn_bottom, next_r.position.y]
			)
	else:
		_fail("CardDropZone au-dessus TurnLabel au-dessus NextTurnButton (nœuds manquants)")


func _find_church_card(card_id: String) -> Variant:
	var LocationDecksScript := preload("res://scripts/cards/location_decks.gd")
	for c in LocationDecksScript.build_hand(_gs.Step.CHURCH):
		if c != null and str(c.id) == card_id:
			return c
	return null


func _check_fin_du_tour_card_data() -> void:
	var CardDataScript := preload("res://scripts/cards/card_data.gd")
	var card: Variant = _find_church_card("fin_du_tour")
	var voyage_still: Variant = _find_church_card("voyage")
	if card == null:
		_fail("Église : carte Fin du tour présente")
		return
	_ok("Église : carte Fin du tour présente")
	if voyage_still == null:
		_ok("Église : pas de carte Voyage")
	else:
		_fail("Église : pas de carte Voyage")
	if str(card.name) == "End of Turn":
		_ok("Église : titre Fin du tour")
	else:
		_fail("Église : titre Fin du tour (got %s)" % str(card.name))
	if int(card.category) == int(CardDataScript.Category.MYSTERE):
		_ok("Église : Fin du tour catégorie MYSTERE")
	else:
		_fail("Église : Fin du tour catégorie MYSTERE (got %s)" % str(card.category))
	if str(card.art_path) == "res://assets/cards/card_fin_du_tour.png":
		_ok("Église : Fin du tour art_path")
	else:
		_fail("Église : Fin du tour art_path (got %s)" % str(card.art_path))
	var shown: String = ("%s %s %s" % [str(card.name), str(card.description), str(card.detail)]).to_lower()
	if not shown.contains("voyage") and not shown.contains("travel"):
		_ok("Église : Fin du tour sans mention Voyage/Travel")
	else:
		_fail("Église : Fin du tour sans mention Voyage/Travel")
	if card.has_method("get_action_kind") and int(card.get_action_kind()) == int(CardDataScript.ActionKind.DEPLACEMENT):
		_ok("Église : Fin du tour ActionKind.DEPLACEMENT")
	else:
		_fail("Église : Fin du tour ActionKind.DEPLACEMENT")


func _check_fin_du_tour_locked_before_combat() -> void:
	var card: Variant = _find_church_card("fin_du_tour")
	if card == null:
		_fail("avant combat Église : Fin du tour non jouable (carte absente)")
		return
	var gate: Dictionary = _gs.call("can_activate_card", card) as Dictionary
	var locked_flag: bool = false
	if _gs.has_method("is_card_locked_until_combat_ended"):
		locked_flag = bool(_gs.call("is_card_locked_until_combat_ended", card))
	if not bool(gate.get("ok", true)) and locked_flag:
		_ok("avant combat Église : Fin du tour non jouable")
	else:
		_fail(
			"avant combat Église : Fin du tour non jouable (ok=%s locked=%s reason=%s)"
			% [str(gate.get("ok")), str(locked_flag), str(gate.get("reason", ""))]
		)


func _check_fin_du_tour_available_after_combat() -> void:
	var card: Variant = _find_church_card("fin_du_tour")
	if card == null:
		_fail("après combat Église : Fin du tour disponible (carte absente)")
		return
	var gate: Dictionary = _gs.call("can_activate_card", card) as Dictionary
	var locked_flag: bool = true
	if _gs.has_method("is_card_locked_until_combat_ended"):
		locked_flag = bool(_gs.call("is_card_locked_until_combat_ended", card))
	if bool(gate.get("ok", false)) and not locked_flag:
		_ok("après combat Église : Fin du tour disponible")
	else:
		_fail(
			"après combat Église : Fin du tour disponible (ok=%s locked=%s reason=%s)"
			% [str(gate.get("ok")), str(locked_flag), str(gate.get("reason", ""))]
		)


func _check_fin_du_tour_advances(main: Control, church: Control) -> void:
	var card: Variant = _find_church_card("fin_du_tour")
	if card == null:
		_fail("Fin du tour + resolve_turn -> STAIRWAY (carte absente)")
		return
	var sel: Dictionary = _gs.call("select_pending_group_action", card) as Dictionary
	if not bool(sel.get("ok", false)):
		_fail("Fin du tour + resolve_turn -> STAIRWAY (sélection)")
		return
	var next_btn: Button = main.get_node_or_null("%NextTurnButton") as Button
	if next_btn != null:
		next_btn.pressed.emit()
	else:
		_gs.call("resolve_turn")
	await process_frame
	await process_frame
	if int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY):
		_ok("Fin du tour + Next Turn -> STAIRWAY")
	else:
		_fail("Fin du tour + Next Turn -> STAIRWAY (got %s)" % str(_gs.get("current_step")))
