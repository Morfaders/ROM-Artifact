extends SceneTree

const WINDOW_SIZE := Vector2i(1280, 720)
const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
const DragPreviewHelper := preload("res://scripts/ui/drag_preview.gd")
var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _temp_save: String = ""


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

	_temp_save = "user://test_drag_drop_souris_save.json"
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()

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
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame

	var drawer: Control = main.get_node_or_null("%GroupDrawer") as Control
	if drawer == null:
		_fail("%GroupDrawer exists")
		main.queue_free()
		_finish()
		return
	_ok("%GroupDrawer exists")

	await _check_slot_mouse_filters(main, drawer)
	await _check_hover_is_slot(main, drawer)
	await _check_no_stop_covering_bottom(main, drawer)
	await _check_drag_preview_filters()
	await _scenario_opacity_during_drag(main, drawer)
	await _scenario_closed_reorder(main, drawer)
	await _scenario_drawer_reorder(main, drawer)
	await _scenario_create_on_empty_line(main, drawer)
	await _scenario_transfer_and_refuse(main, drawer)

	main.queue_free()
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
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


func _portrait_slots(main: Control) -> Array[PanelContainer]:
	var out: Array[PanelContainer] = []
	var row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if row == null:
		return out
	for child in row.get_children():
		if child is PanelContainer:
			out.append(child as PanelContainer)
	return out


func _find_drawer_slot(drawer: Control, group_index: int, slot_index: int) -> PanelContainer:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if not child.has_meta("drawer_group_row"):
			continue
		if int(child.get_meta("drawer_group_row")) != group_index:
			continue
		var box: HBoxContainer = child.get_node_or_null("SlotsRow") as HBoxContainer
		if box == null:
			for sub in child.get_children():
				if sub is HBoxContainer and (sub as HBoxContainer).get_child_count() >= 5:
					box = sub as HBoxContainer
					break
		if box != null and slot_index < box.get_child_count():
			return box.get_child(slot_index) as PanelContainer
	return null


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _find_create_row(drawer: Control) -> Control:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if child.has_meta("drawer_create_row") or child.name == "CreateRow":
			return child as Control
	return null


func _ensure_two_colocated_groups(main: Control = null) -> void:
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()
	if main != null and main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[1].id)
	_gs.call("create_group_from_hero", 0, hero_id)


func _has_button_descendant(node: Node) -> bool:
	for child in node.get_children():
		if child is Button:
			return true
		if _has_button_descendant(child):
			return true
	return false


func _only_root_is_stop(slot: Control) -> bool:
	if slot.mouse_filter != Control.MOUSE_FILTER_STOP:
		return false
	return _descendants_all_ignore(slot)


func _descendants_all_ignore(node: Node) -> bool:
	for child in node.get_children():
		if child is Control:
			if (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
				return false
		if not _descendants_all_ignore(child):
			return false
	return true


func _center_of(ctrl: Control) -> Vector2:
	var r: Rect2 = ctrl.get_global_rect()
	return r.position + r.size * 0.5


var _last_mouse_pos: Vector2 = Vector2.ZERO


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


func _mouse_drag(from_ctrl: Control, to_ctrl: Control, check_preview: bool = false) -> bool:
	var from: Vector2 = _center_of(from_ctrl)
	var to: Vector2 = _center_of(to_ctrl)
	_push_motion(from, 0)
	await process_frame
	_push_button(from, true)
	await process_frame
	var dragging_seen := false
	var preview_checked := false
	for i in range(8):
		var t: float = float(i + 1) / 8.0
		var p: Vector2 = from.lerp(to, t)
		# Force > 10 px travel for Godot drag threshold.
		if i == 0:
			p = from + Vector2(12, 0)
		_push_motion(p, MOUSE_BUTTON_MASK_LEFT)
		await process_frame
		if root.gui_is_dragging():
			dragging_seen = true
			if check_preview and not preview_checked:
				_assert_live_preview_ignore_if_any()
				preview_checked = true
	_push_motion(to, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	if root.gui_is_dragging():
		dragging_seen = true
	_push_button(to, false)
	await process_frame
	await process_frame
	return dragging_seen


func _check_slot_mouse_filters(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var bottom_ok := true
	for slot in _portrait_slots(main):
		if not _only_root_is_stop(slot):
			bottom_ok = false
	if bottom_ok and not _portrait_slots(main).is_empty():
		_ok("portrait_slot : seul STOP = racine (tiroir fermé)")
	else:
		_fail("portrait_slot : seul STOP = racine (tiroir fermé)")

	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	# Tiroir ouvert : bas = groupe actif (plus de mode création).
	var bottom_open_ok := true
	for slot in _portrait_slots(main):
		if not _only_root_is_stop(slot):
			bottom_open_ok = false
	if bottom_open_ok:
		_ok("portrait_slot actif (tiroir ouvert) : seul STOP = racine")
	else:
		_fail("portrait_slot actif (tiroir ouvert) : seul STOP = racine")

	var create_row: Control = _find_create_row(drawer)
	var create_ok := (
		create_row != null
		and create_row.mouse_filter == Control.MOUSE_FILTER_STOP
		and _descendants_all_ignore(create_row)
		and not _has_button_descendant(create_row)
	)
	if create_ok:
		_ok("CreateRow : STOP racine, descendants IGNORE, pas de Button")
	else:
		_fail("CreateRow : STOP racine, descendants IGNORE, pas de Button")

	_ensure_two_colocated_groups(main)
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var drawer_ok := true
	var any_drawer := false
	for gi in range((_gs.get("player_groups") as Array).size()):
		for si in range(5):
			var slot: PanelContainer = _find_drawer_slot(drawer, gi, si)
			if slot == null:
				continue
			any_drawer = true
			if not _only_root_is_stop(slot):
				drawer_ok = false
	if drawer_ok and any_drawer:
		_ok("drawer_hero_slot : seul STOP = racine")
	else:
		_fail("drawer_hero_slot : seul STOP = racine")
	drawer.call("close_drawer", false)
	await process_frame


func _check_hover_is_slot(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var closed_ok := true
	for slot in _portrait_slots(main):
		_push_motion(_center_of(slot), 0)
		await process_frame
		if root.gui_get_hovered_control() != slot:
			closed_ok = false
	if closed_ok:
		_ok("hover centre = portrait_slot (fermé)")
	else:
		_fail("hover centre = portrait_slot (fermé)")

	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	# Hit-test : centre des cases bas (tiroir ouvert) = le slot lui-même.
	var open_bottom_ok := true
	for slot in _portrait_slots(main):
		_push_motion(_center_of(slot), 0)
		await process_frame
		if root.gui_get_hovered_control() != slot:
			open_bottom_ok = false
	if open_bottom_ok:
		_ok("hover centre = portrait_slot actif (ouvert)")
	else:
		_fail("hover centre = portrait_slot actif (ouvert)")

	_ensure_two_colocated_groups(main)
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var drawer_hover_ok := true
	var inactive: int = 0 if int(_gs.get("active_group_index")) != 0 else 1
	var slot0: PanelContainer = _find_drawer_slot(drawer, inactive, 1)
	if slot0 == null:
		slot0 = _find_drawer_slot(drawer, inactive, 0)
	if slot0 != null:
		_push_motion(_center_of(slot0), 0)
		await process_frame
		if root.gui_get_hovered_control() != slot0:
			drawer_hover_ok = false
	else:
		drawer_hover_ok = false
	if drawer_hover_ok:
		_ok("hover centre = drawer_hero_slot")
	else:
		_fail("hover centre = drawer_hero_slot")
	drawer.call("close_drawer", false)
	await process_frame


func _check_no_stop_covering_bottom(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var overlay: Control = drawer.get_node_or_null("%DrawerOverlay") as Control
	if overlay != null and overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_ok("DrawerOverlay IGNORE")
	else:
		_fail("DrawerOverlay IGNORE")

	var blocked := false
	for slot in _portrait_slots(main):
		var slot_rect: Rect2 = slot.get_global_rect()
		var offenders: Array = _find_stop_covering(root, slot, slot_rect)
		if not offenders.is_empty():
			blocked = true
	if not blocked:
		_ok("aucun STOP non-descendant ne couvre la rangée bas (ouvert)")
	else:
		_fail("aucun STOP non-descendant ne couvre la rangée bas (ouvert)")
	drawer.call("close_drawer", false)
	await process_frame


func _find_stop_covering(node: Node, slot: Control, slot_rect: Rect2) -> Array:
	var found: Array = []
	if node is Control:
		var c: Control = node as Control
		if (
			c.visible
			and c.mouse_filter == Control.MOUSE_FILTER_STOP
			and c != slot
			and not c.is_ancestor_of(slot)
			and not slot.is_ancestor_of(c)
		):
			var core := Rect2(
				slot_rect.position + slot_rect.size * 0.25, slot_rect.size * 0.5
			)
			var r: Rect2 = c.get_global_rect()
			if r.size.x > 1.0 and r.size.y > 1.0 and r.intersects(core):
				found.append(c)
	for child in node.get_children():
		found.append_array(_find_stop_covering(child, slot, slot_rect))
	return found


func _check_drag_preview_filters() -> void:
	var preview: PanelContainer = DragPreviewHelper.make(
		Vector2(96, 96), Color(0.3, 0.3, 0.3, 0.9), null, "Test", 10
	)
	var ok := preview != null and preview.mouse_filter == Control.MOUSE_FILTER_IGNORE
	if ok:
		ok = _descendants_all_ignore(preview)
	if ok:
		_ok("DragPreview : racine + descendants IGNORE")
	else:
		_fail("DragPreview : racine + descendants IGNORE")
	if preview != null:
		preview.free()


func _assert_live_preview_ignore_if_any() -> void:
	if not root.has_method("gui_get_drag_preview"):
		return
	var preview: Variant = root.call("gui_get_drag_preview")
	if preview == null or not (preview is Control):
		return
	var p: Control = preview as Control
	if p.mouse_filter == Control.MOUSE_FILTER_IGNORE and _descendants_all_ignore(p):
		_ok("aperçu drag live : IGNORE")
	else:
		_fail("aperçu drag live : IGNORE")


func _effective_alpha(node: CanvasItem) -> float:
	var a: float = node.modulate.a
	var p: Node = node.get_parent()
	while p != null:
		if p is CanvasItem:
			a *= (p as CanvasItem).modulate.a
		p = p.get_parent()
	return a


func _alpha_near(node: CanvasItem, want: float, tol: float = 0.02) -> bool:
	return absf(_effective_alpha(node) - want) <= tol


func _create_row_panel_alpha(create_row: Control) -> float:
	if create_row == null:
		return -1.0
	var style: StyleBoxFlat = create_row.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return -1.0
	return style.bg_color.a


func _create_row_border_alpha(create_row: Control) -> float:
	if create_row == null:
		return -1.0
	var style: StyleBoxFlat = create_row.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return -1.0
	return style.border_color.a


func _start_mouse_drag(from_ctrl: Control) -> bool:
	var from: Vector2 = _center_of(from_ctrl)
	_push_motion(from, 0)
	await process_frame
	_push_button(from, true)
	await process_frame
	_push_motion(from + Vector2(12, 0), MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	_push_motion(from + Vector2(24, 8), MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	return root.gui_is_dragging()


func _move_drag_to(ctrl: Control) -> void:
	var to: Vector2 = _center_of(ctrl)
	_push_motion(to, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	await process_frame


func _release_mouse() -> void:
	_push_button(_last_mouse_pos, false)
	await process_frame
	await process_frame


func _scenario_opacity_during_drag(main: Control, drawer: Control) -> void:
	## Drag souris réel (push_input) pour NOTIFICATION_DRAG_* + _can_drop_data moteur.
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame

	var bottom: Array[PanelContainer] = _portrait_slots(main)
	var create_row: Control = _find_create_row(drawer)
	var empty_bottom: PanelContainer = null
	var occupied_bottom: PanelContainer = null
	for slot in bottom:
		if slot.get("hero") == null:
			if empty_bottom == null:
				empty_bottom = slot
		elif occupied_bottom == null:
			occupied_bottom = slot
	if empty_bottom == null or occupied_bottom == null or create_row == null or bottom.size() < 2:
		_fail("opacité drag : setup slots")
		drawer.call("close_drawer", false)
		await process_frame
		return
	_ok("opacité drag : setup slots")

	## 1) Repos tiroir ouvert : vides 0.2, CreateRow 0.2, occupées 1.0.
	var rest_ok := (
		_alpha_near(empty_bottom, 0.2)
		and _alpha_near(occupied_bottom, 1.0)
		and absf(_create_row_panel_alpha(create_row) - 0.2) <= 0.02
		and absf(_create_row_border_alpha(create_row) - 0.2) <= 0.02
		and absf(create_row.modulate.a - 1.0) <= 0.02
	)
	if rest_ok:
		_ok("opacité repos ouvert : vides/CreateRow 0.2, occupées 1.0")
	else:
		_fail(
			"opacité repos ouvert (empty=%.3f occ=%.3f cr=%.3f)"
			% [
				_effective_alpha(empty_bottom),
				_effective_alpha(occupied_bottom),
				_create_row_panel_alpha(create_row),
			]
		)

	## 7) Appel direct _can_drop_data hors drag : pas de changement d'opacité.
	var drag_payload: Dictionary = {"group_index": 0, "hero_id": "prince"}
	var alpha_before_direct: float = _effective_alpha(empty_bottom)
	var cr_before_direct: float = _create_row_panel_alpha(create_row)
	empty_bottom.call("_can_drop_data", Vector2.ZERO, drag_payload)
	create_row.call("_can_drop_data", Vector2.ZERO, drag_payload)
	await process_frame
	if (
		_alpha_near(empty_bottom, alpha_before_direct)
		and absf(_create_row_panel_alpha(create_row) - cr_before_direct) <= 0.02
	):
		_ok("opacité : _can_drop_data hors drag ne change rien")
	else:
		_fail("opacité : _can_drop_data hors drag ne change rien")

	## 2) Drag en cours (hors survol cible) : vides 0.3, CreateRow 0.3, occupées 1.0.
	var src: PanelContainer = bottom[1]
	var started: bool = await _start_mouse_drag(src)
	if not started:
		_fail("opacité drag : drag non démarré")
		await _release_mouse()
		drawer.call("close_drawer", false)
		await process_frame
		return
	## Éloigner le curseur des zones de dépôt pour éviter un hover accidentel.
	var away: Vector2 = _center_of(empty_bottom) + Vector2(0, -80)
	_push_motion(away, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	await process_frame

	var drag_ok := (
		root.gui_is_dragging()
		and _alpha_near(empty_bottom, 0.3)
		and _alpha_near(occupied_bottom, 1.0)
		and absf(_create_row_panel_alpha(create_row) - 0.3) <= 0.02
		and absf(_create_row_border_alpha(create_row) - 0.3) <= 0.02
	)
	if drag_ok:
		_ok("opacité pendant drag : vides/CreateRow 0.3, occupées 1.0")
	else:
		_fail(
			"opacité pendant drag (empty=%.3f occ=%.3f cr=%.3f dragging=%s)"
			% [
				_effective_alpha(empty_bottom),
				_effective_alpha(occupied_bottom),
				_create_row_panel_alpha(create_row),
				str(root.gui_is_dragging()),
			]
		)

	## 3) Survol case vide droppable → 0.4 ; CreateRow droppable → 0.4.
	await _move_drag_to(empty_bottom)
	if _alpha_near(empty_bottom, 0.4):
		_ok("opacité survol empty droppable → 0.4")
	else:
		_fail("opacité survol empty droppable → 0.4 (got %.3f)" % _effective_alpha(empty_bottom))

	## 4) Sortie du survol → retour 0.3.
	_push_motion(away, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	await process_frame
	if _alpha_near(empty_bottom, 0.3):
		_ok("opacité mouse_exited pendant drag → 0.3")
	else:
		_fail("opacité mouse_exited pendant drag → 0.3 (got %.3f)" % _effective_alpha(empty_bottom))

	await _move_drag_to(create_row)
	if (
		absf(_create_row_panel_alpha(create_row) - 0.4) <= 0.02
		and absf(_create_row_border_alpha(create_row) - 0.4) <= 0.02
		and absf(create_row.modulate.a - 1.0) <= 0.02
	):
		_ok("opacité survol CreateRow droppable → 0.4 (sans modulate nœud)")
	else:
		_fail(
			"opacité survol CreateRow (bg=%.3f border=%.3f mod=%.3f)"
			% [
				_create_row_panel_alpha(create_row),
				_create_row_border_alpha(create_row),
				create_row.modulate.a,
			]
		)

	## Annuler hors cible pour ne pas créer de groupe.
	_push_motion(away, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	await _release_mouse()
	await process_frame

	## 5) Survol zone refusée (CreateRow + chef interdit) → reste 0.3.
	_gs.set("allow_new_group_from_leader", false)
	## Chef = slot 0 ; CreateRow refuse → rester à 0.3 au survol.
	var leader: PanelContainer = bottom[0]
	started = await _start_mouse_drag(leader)
	if not started:
		_fail("opacité refus : drag chef non démarré")
		await _release_mouse()
		drawer.call("close_drawer", false)
		await process_frame
		return
	create_row = _find_create_row(drawer)
	await _move_drag_to(create_row)
	var can_refuse: bool = bool(create_row.call("_can_drop_data", Vector2.ZERO, root.gui_get_drag_data()))
	if (
		not can_refuse
		and absf(_create_row_panel_alpha(create_row) - 0.3) <= 0.02
	):
		_ok("opacité survol CreateRow refusé reste 0.3")
	else:
		_fail(
			"opacité survol CreateRow refusé (can=%s a=%.3f)"
			% [str(can_refuse), _create_row_panel_alpha(create_row)]
		)
	_push_motion(away, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	await _release_mouse()
	await process_frame

	## 6) Fin du drag : retour repos 0.2 (ouvert) ; puis fermé → vides bas 0.0.
	_gs.set("allow_new_group_from_leader", true)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	bottom = _portrait_slots(main)
	create_row = _find_create_row(drawer)
	empty_bottom = null
	occupied_bottom = null
	for slot in bottom:
		if slot.get("hero") == null:
			if empty_bottom == null:
				empty_bottom = slot
		elif occupied_bottom == null:
			occupied_bottom = slot
	var after_open_ok := (
		empty_bottom != null
		and occupied_bottom != null
		and create_row != null
		and _alpha_near(empty_bottom, 0.2)
		and _alpha_near(occupied_bottom, 1.0)
		and absf(_create_row_panel_alpha(create_row) - 0.2) <= 0.02
	)
	if after_open_ok:
		_ok("opacité fin drag (ouvert) : repos 0.2 / 1.0")
	else:
		_fail("opacité fin drag (ouvert) : repos 0.2 / 1.0")

	drawer.call("close_drawer", false)
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	bottom = _portrait_slots(main)
	var closed_empty_ok := true
	var closed_occ_ok := true
	for slot in bottom:
		if slot.get("hero") == null:
			if not _alpha_near(slot, 0.0):
				closed_empty_ok = false
		else:
			if not _alpha_near(slot, 1.0):
				closed_occ_ok = false
	if closed_empty_ok and closed_occ_ok:
		_ok("opacité fin drag (fermé) : vides 0.0, occupées 1.0")
	else:
		_fail("opacité fin drag (fermé) : vides 0.0, occupées 1.0")


func _scenario_closed_reorder(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	_add_start_companions()
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var slots: Array[PanelContainer] = _portrait_slots(main)
	if slots.size() < 3:
		_fail("réordonnancement bas fermé (slots manquants)")
		return
	var before: Array = []
	for h in (_gs.get("player_groups") as Array)[0].heroes:
		before.append(str(h.id))
	var dragged: bool = await _mouse_drag(slots[1], slots[2], true)
	if not dragged:
		_fail("réordonnancement bas fermé (drag non démarré)")
		return
	if root.gui_is_dragging():
		_fail("réordonnancement bas fermé (drag encore actif)")
		return
	var after: Array = []
	for h in (_gs.get("player_groups") as Array)[0].heroes:
		after.append(str(h.id))
	# Prince (slot 1) déposé sur Doublure (slot 2) → réordonnancement.
	var prince_moved: bool = after.size() == before.size() and str(after[1]) != "prince"
	if prince_moved and after.has("prince") and after.has("doublure"):
		_ok("souris : réordonnancement bas fermé (Prince → case Doublure)")
	else:
		_fail("souris : réordonnancement bas fermé (got %s)" % [str(after)])


func _scenario_drawer_reorder(main: Control, drawer: Control) -> void:
	# Actif reste le groupe d'origine : 2 groupes colocalisés, réordonner la rangée non active.
	_ensure_two_colocated_groups(main)
	var inactive: int = 0 if int(_gs.get("active_group_index")) != 0 else 1
	# Après création, le nouveau groupe (non actif) n'a qu'1 héros : en ajouter un pour le reorder.
	if (_gs.get("player_groups") as Array)[inactive].heroes.size() < 2:
		_gs.call("add_hero_to_group", inactive, GS_SCRIPT.Hero.new("reorder_mate", "Reorder Mate"))
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	inactive = 0 if int(_gs.get("active_group_index")) != 0 else 1
	var inactive_heroes: Array = (_gs.get("player_groups") as Array)[inactive].heroes
	var src: PanelContainer = _find_drawer_slot(drawer, inactive, 0)
	var dst: PanelContainer = _find_drawer_slot(drawer, inactive, 1)
	# Groupe non actif avec <2 héros → réordonner PortraitRow pendant tiroir ouvert.
	if src == null or dst == null or inactive_heroes.size() < 2:
		var bottom: Array[PanelContainer] = _portrait_slots(main)
		if bottom.size() < 3:
			_fail("souris : réordonnancement tiroir (slots)")
			drawer.call("close_drawer", false)
			return
		src = bottom[1]
		dst = bottom[2]
		var before_active: Array = []
		for h in (_gs.get("player_groups") as Array)[int(_gs.get("active_group_index"))].heroes:
			before_active.append(str(h.id))
		var dragged_pr := await _mouse_drag(src, dst)
		if not dragged_pr:
			_fail("souris : réordonnancement tiroir (drag non démarré)")
			drawer.call("close_drawer", false)
			return
		var after_active: Array = []
		for h in (_gs.get("player_groups") as Array)[int(_gs.get("active_group_index"))].heroes:
			after_active.append(str(h.id))
		var order_changed: bool = str(after_active) != str(before_active)
		if order_changed and bool(drawer.call("is_open")):
			_ok("souris : réordonnancement PortraitRow (tiroir ouvert)")
		elif not bool(drawer.call("is_open")):
			_fail("souris : réordonnancement tiroir a fermé le tiroir")
		else:
			_fail("souris : réordonnancement PortraitRow (got %s)" % [str(after_active)])
		drawer.call("close_drawer", false)
		await process_frame
		return
	var before: Array = []
	for h in inactive_heroes:
		before.append(str(h.id))
	var dragged := await _mouse_drag(src, dst)
	if not dragged:
		_fail("souris : réordonnancement tiroir (drag non démarré)")
		drawer.call("close_drawer", false)
		return
	var after: Array = []
	for h in (_gs.get("player_groups") as Array)[inactive].heroes:
		after.append(str(h.id))
	var ok: bool = str(after) != str(before) and after.size() == before.size()
	if ok and bool(drawer.call("is_open")):
		_ok("souris : réordonnancement tiroir non actif (ouvert reste true)")
	elif not bool(drawer.call("is_open")):
		_fail("souris : réordonnancement tiroir a fermé le tiroir")
	else:
		_fail("souris : réordonnancement tiroir (got %s)" % [str(after)])
	drawer.call("close_drawer", false)
	await process_frame


func _scenario_create_on_empty_line(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var before: int = (_gs.get("player_groups") as Array).size()
	var bottom: Array[PanelContainer] = _portrait_slots(main)
	var create_row: Control = _find_create_row(drawer)
	# Source = case active (PortraitRow) ; cible = CreateRow (plus bottom[0]/bottom[4]).
	var src: PanelContainer = bottom[1] if bottom.size() > 1 else null
	if src == null or create_row == null:
		_fail("souris : création groupe via CreateRow (slots)")
		drawer.call("close_drawer", false)
		await process_frame
		return
	var dragged := await _mouse_drag(src, create_row)
	if not dragged:
		_fail("souris : création groupe via CreateRow (drag)")
		drawer.call("close_drawer", false)
		await process_frame
		return
	if not bool(drawer.call("is_open")):
		_fail("souris : création groupe via CreateRow a fermé le tiroir")
		drawer.call("close_drawer", false)
		await process_frame
		return
	var groups: Array = _gs.get("player_groups") as Array
	if groups.size() != before + 1:
		_fail("souris : création +1 groupe via CreateRow (size=%d)" % groups.size())
		drawer.call("close_drawer", false)
		await process_frame
		return
	var new_g: Variant = groups[groups.size() - 1]
	var hero_ok: bool = new_g.heroes.size() == 1 and str(new_g.heroes[0].id) == "prince"
	var still_in_src := false
	for h in groups[0].heroes:
		if str(h.id) == "prince":
			still_in_src = true
	var create_still: bool = _find_create_row(drawer) != null
	# Création ne bascule plus l'actif : reste le groupe d'origine (0).
	var active_ok: bool = int(_gs.get("active_group_index")) == 0
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var bottom_after: Array[PanelContainer] = _portrait_slots(main)
	var bottom_keeps_origin := false
	if not bottom_after.is_empty():
		var h0: Variant = bottom_after[0].get("hero")
		bottom_keeps_origin = h0 != null and str(h0.id) != "prince"
	if hero_ok and not still_in_src and create_still and active_ok and bottom_keeps_origin:
		_ok("souris : création groupe via CreateRow")
	else:
		_fail("souris : création groupe contenu via CreateRow")
	drawer.call("close_drawer", false)
	await process_frame


func _scenario_transfer_and_refuse(main: Control, drawer: Control) -> void:
	# Transfert tiroir (non actif) → PortraitRow (actif) : un seul groupe dans le tiroir.
	_gs.call("start_new_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("xfer_a", "Xfer A"))
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var src: PanelContainer = _find_drawer_slot(drawer, 1, 0)
	var bottom_xfer: Array[PanelContainer] = _portrait_slots(main)
	var dst: PanelContainer = bottom_xfer[3] if bottom_xfer.size() > 3 else null
	if src == null or dst == null:
		_fail("souris : transfert tiroir→PortraitRow (slots)")
		return
	var before_count: int = (_gs.get("player_groups") as Array)[0].heroes.size()
	var dragged := await _mouse_drag(src, dst)
	if not dragged:
		_fail("souris : transfert tiroir→PortraitRow (drag)")
		return
	var moved := false
	for h in (_gs.get("player_groups") as Array)[0].heroes:
		if str(h.id) == "xfer_a":
			moved = true
	if moved and (_gs.get("player_groups") as Array)[0].heroes.size() == before_count + 1:
		_ok("souris : transfert tiroir→PortraitRow colocalisé")
	else:
		_fail("souris : transfert tiroir→PortraitRow colocalisé")
	if not bool(drawer.call("is_open")):
		_fail("souris : transfert a fermé le tiroir")
	else:
		_ok("souris : tiroir reste ouvert après transfert")

	# Refus : cible pleine (5) — remplir le groupe actif puis tenter un drop depuis le tiroir.
	_gs.call("start_new_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("full_h", "Full H"))
	while (_gs.get("player_groups") as Array)[0].heroes.size() < 5:
		var n: int = (_gs.get("player_groups") as Array)[0].heroes.size()
		_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("pad_%d" % n, "Pad %d" % n))
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	src = _find_drawer_slot(drawer, 1, 0)
	var bottom_full: Array[PanelContainer] = _portrait_slots(main)
	dst = bottom_full[4] if bottom_full.size() > 4 else null
	var g0_before: int = (_gs.get("player_groups") as Array)[0].heroes.size()
	var g1_before: int = (_gs.get("player_groups") as Array)[1].heroes.size()
	if src != null and dst != null:
		await _mouse_drag(src, dst)
	var g0_after: int = (_gs.get("player_groups") as Array)[0].heroes.size()
	var g1_after: int = (_gs.get("player_groups") as Array)[1].heroes.size()
	if g0_after == g0_before and g1_after == g1_before:
		_ok("souris : refus drop sur groupe plein")
	else:
		_fail("souris : refus drop sur groupe plein")

	# Refus non colocalisé
	_gs.call("start_new_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("far_h", "Far H"))
	var Coord = GS_SCRIPT.Coordinate
	(_gs.get("player_groups") as Array)[1].coordinate = Coord.new("far_region", 9, 9)
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	# Groupe 1 non colocalisé n'apparaît pas dans le tiroir → plan + can_drop PortraitRow.
	var plan: String = str(_gs.call("plan_hero_drop", 1, "far_h", 0, ""))
	var bottom: Array[PanelContainer] = _portrait_slots(main)
	var can := false
	if not bottom.is_empty():
		var active_slot: PanelContainer = bottom[4] if bottom.size() > 4 else bottom[0]
		can = bool(active_slot.call("_can_drop_data", Vector2.ZERO, {"group_index": 1, "hero_id": "far_h"}))
	if plan == "noop" and not can:
		_ok("refus non colocalisé (plan + can_drop)")
	else:
		_fail("refus non colocalisé (plan=%s can=%s)" % [plan, str(can)])

	# Appels directs : drag depuis PortraitRow actif, _can_drop sur CreateRow.
	_gs.call("start_new_campaign")
	_add_start_companions()
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var pslots: Array[PanelContainer] = _portrait_slots(main)
	var dslot: PanelContainer = pslots[1] if pslots.size() > 1 else null
	var drag_data: Variant = null
	if dslot != null:
		drag_data = dslot.call("_get_drag_data", Vector2(8, 8))
	var direct_ok: bool = typeof(drag_data) == TYPE_DICTIONARY and str(drag_data["hero_id"]) == "prince"
	var create_target: Control = _find_create_row(drawer)
	if create_target != null and direct_ok:
		direct_ok = bool(create_target.call("_can_drop_data", Vector2.ZERO, drag_data))
	else:
		direct_ok = false
	if direct_ok:
		_ok("appels directs _get/_can_drop_data toujours OK")
	else:
		_fail("appels directs _get/_can_drop_data toujours OK")

	if bool(drawer.call("is_open")):
		_ok("tiroir reste ouvert en fin de scénarios")
	else:
		_fail("tiroir reste ouvert en fin de scénarios")
	drawer.call("close_drawer", false)
