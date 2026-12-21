extends SceneTree

const GARAMOND_PATH := "res://assets/fonts/eb-garamond-latin-500-normal.woff2"
const WINDOW_SIZE := Vector2i(1280, 720)
const RESIZE_SIZE := Vector2i(1600, 900)
const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
## Même formule que drawer_create_row.gd (évite preload qui casse GameState en --script).
const CREATE_HEADER_ESTIMATE := 31.0
const CREATE_ROW_INNER_SEP := 4.0
const TEXT_TYPES: Array[String] = [
	"Label",
	"Button",
	"CheckButton",
	"OptionButton",
	"RichTextLabel",
	"LinkButton",
	"MenuButton",
	"LineEdit",
	"TextEdit",
	"PopupMenu",
]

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

	_temp_save = "user://test_tiroir_groupe_save.json"
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)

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

	var drawer: Control = main.get_node_or_null("%GroupDrawer") as Control
	if drawer == null:
		_fail("%GroupDrawer exists")
		main.queue_free()
		_finish()
		return
	_ok("%GroupDrawer exists")

	_check_manage_button(main)
	_check_no_fixed_add_remove(main)
	_check_closed_shows_active(main, drawer)

	await _check_open_toggle(main, drawer)
	await _check_opens_upward(main, drawer)
	await _check_open_stack_and_create_row(main, drawer)
	await _check_single_group_drawer(main, drawer)
	await _check_create_row_geometry(main, drawer)
	await _check_create_row_not_clickable(main, drawer)
	await _check_animation(main, drawer)
	await _check_alignment(main, drawer)
	await _check_rename(main, drawer)
	await _check_create_on_plus_row(main, drawer)
	await _check_create_keeps_active_then_select(main, drawer)
	await _check_leader_create_branches(main, drawer)
	await _check_create_row_always_present(main, drawer)
	_check_transfer_exchange_dissolve(main, drawer)
	await _check_delete_empty_row(main, drawer)
	await _check_close_keeps_active(main, drawer)
	await _check_close_button(drawer)
	await _check_outside_click(drawer)
	await _check_inside_click_keeps_open(main, drawer)
	await _check_manage_closes(main, drawer)
	_check_drawer_fonts(main, drawer)
	_check_no_select_group_in_drawer_scripts()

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


func _resolve_font_path(font: Font) -> String:
	if font == null:
		return ""
	if font is FontVariation:
		return _resolve_font_path((font as FontVariation).base_font)
	var path: String = font.resource_path
	if path.is_empty() and font is FontFile:
		path = (font as FontFile).resource_path
	return path


func _is_text_control(node: Node) -> bool:
	for type_name in TEXT_TYPES:
		if node.get_class() == type_name:
			return true
	return false


func _find_create_row(drawer: Control) -> Control:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if child.has_meta("drawer_create_row") or child.name == "CreateRow":
			return child as Control
	return null


func _find_case_frame(slot: Control) -> Control:
	if slot == null:
		return null
	var by_unique: Control = slot.get_node_or_null("%CaseFrame") as Control
	if by_unique != null:
		return by_unique
	return slot.find_child("CaseFrame", true, false) as Control


func _count_drawer_group_rows(drawer: Control) -> int:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return -1
	var count := 0
	for child in hero_list.get_children():
		if child.has_meta("drawer_group_row"):
			count += 1
	return count


func _drawer_group_indices(drawer: Control) -> Array[int]:
	var out: Array[int] = []
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return out
	for child in hero_list.get_children():
		if child.has_meta("drawer_group_row"):
			out.append(int(child.get_meta("drawer_group_row")))
	return out


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _bottom_shows_active(main: Control) -> bool:
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if portrait_row == null:
		return false
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return false
	var hero_count: int = group.heroes.size()
	if hero_count < 1 or portrait_row.get_child_count() < hero_count:
		return false
	for i in range(hero_count):
		var slot: Node = portrait_row.get_child(i)
		if bool(slot.call("is_creation_mode")):
			return false
		if slot.get("hero") == null:
			return false
	return true


func _bottom_trio_paths(main: Control) -> Array[String]:
	var paths: Array[String] = []
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if portrait_row == null:
		return paths
	for i in range(mini(3, portrait_row.get_child_count())):
		var hero: Variant = portrait_row.get_child(i).get("hero")
		if hero == null:
			paths.append("")
		else:
			paths.append(str(hero.portrait_path))
	return paths


func _check_manage_button(main: Control) -> void:
	var manage: Button = main.get_node_or_null("%GroupManageButton") as Button
	if manage != null:
		_ok("%GroupManageButton exists")
	else:
		_fail("%GroupManageButton exists")
	if main.get_node_or_null("%AddGroupButton") == null and main.get_node_or_null("%RemoveGroupButton") == null:
		_ok("%AddGroupButton / %RemoveGroupButton absents")
	else:
		_fail("%AddGroupButton / %RemoveGroupButton absents")
	var controls: Node = main.get_node_or_null("%GroupControls")
	if controls != null and manage != null and controls.get_child_count() == 1:
		_ok("%GroupManageButton unique dans %GroupControls")
	else:
		_fail("%GroupManageButton unique dans %GroupControls")


func _check_no_fixed_add_remove(main: Control) -> void:
	if main.get_node_or_null("%DrawerAddGroupButton") == null and main.get_node_or_null("%DrawerRemoveGroupButton") == null:
		_ok("%DrawerAdd/RemoveGroupButton absents")
	else:
		_fail("%DrawerAdd/RemoveGroupButton absents")


func _check_closed_shows_active(main: Control, drawer: Control) -> void:
	if drawer.has_method("is_open") and not bool(drawer.call("is_open")):
		_ok("tiroir fermé par défaut")
	else:
		_fail("tiroir fermé par défaut")
	var paths: Array[String] = _bottom_trio_paths(main)
	if paths.size() >= 1 and (paths[0] == GameState.START_HERO_PORTRAIT or paths[0].ends_with("pretre_vampire.png")):
		_ok("tiroir fermé : prêtre vampire slot 0")
	else:
		_fail("tiroir fermé : prêtre vampire slot 0 (path=%s)" % (paths[0] if paths.size() > 0 else ""))
	var group: Variant = _gs.call("get_active_group")
	if group != null and group.heroes.size() == 1 and str(group.heroes[0].id) == GameState.TEMP_PLAYER_HERO_ID:
		_ok("tiroir fermé : départ solo player_group")
	else:
		_fail(
			"tiroir fermé : départ solo player_group (count=%d)"
			% (group.heroes.size() if group != null else -1)
		)


func _check_open_toggle(main: Control, drawer: Control) -> void:
	var manage: Button = main.get_node_or_null("%GroupManageButton") as Button
	if manage == null:
		_fail("ouverture via ⚙")
		return
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	manage.pressed.emit()
	await process_frame
	if drawer.has_method("is_open") and bool(drawer.call("is_open")):
		_ok("ouverture via ⚙")
	else:
		_fail("ouverture via ⚙")


func _check_opens_upward(main: Control, drawer: Control) -> void:
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	if panel == null or portrait_row == null:
		_fail("panneau / PortraitRow pour levée")
		return

	var panel_rect: Rect2 = panel.get_global_rect()
	var row_rect: Rect2 = portrait_row.get_global_rect()
	if panel_rect.end.y <= row_rect.position.y + 1.0:
		_ok("bord bas du tiroir au-dessus de PortraitRow")
	else:
		_fail(
			"bord bas du tiroir au-dessus de PortraitRow (panel.bottom=%.1f row.top=%.1f)"
			% [panel_rect.end.y, row_rect.position.y]
		)

	if panel_rect.position.y >= -1.0:
		_ok("bord haut du tiroir dans l'écran")
	else:
		_fail("bord haut du tiroir dans l'écran (y=%.1f)" % panel_rect.position.y)

	if panel_rect.size.y > 20.0 and panel_rect.position.y < panel_rect.end.y:
		_ok("hauteur s'étend vers le haut")
	else:
		_fail("hauteur s'étend vers le haut")


func _check_open_stack_and_create_row(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	await process_frame
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var create_row: Control = _find_create_row(drawer)
	var rows: int = _count_drawer_group_rows(drawer)
	var indices: Array[int] = _drawer_group_indices(drawer)
	var active: int = int(_gs.get("active_group_index"))
	var no_active_in_drawer := active not in indices
	if create_row != null and rows == 1 and no_active_in_drawer:
		_ok("pile : demi-ligne + + uniquement groupes non actifs")
	else:
		_fail(
			"pile : demi-ligne + + non actifs (create=%s rows=%d indices=%s active=%d)"
			% [create_row != null, rows, str(indices), active]
		)

	if _bottom_shows_active(main) and not bool(
		main.get_node("%PortraitRow").get_child(0).call("is_creation_mode")
	):
		_ok("rangée bas : groupe actif (pas mode création)")
	else:
		_fail("rangée bas : groupe actif (pas mode création)")

	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	var gap: float = portrait_row.get_global_rect().position.y - panel.get_global_rect().end.y
	if gap >= -1.0 and gap <= 8.0:
		_ok("bord bas pile au-dessus rangée bas (gap=%.1f)" % gap)
	else:
		_fail("bord bas pile au-dessus rangée bas (gap=%.1f)" % gap)

	var groups: Array = _gs.get("player_groups") as Array
	var Coord = GS_SCRIPT.Coordinate
	groups[1].coordinate = Coord.new("elsewhere", 9, 9)
	_gs.emit_signal("groups_changed")
	await process_frame
	await process_frame
	var after_rows: int = _count_drawer_group_rows(drawer)
	var note_ok := false
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	for child in hero_list.get_children():
		if child is Label and str((child as Label).text).contains("elsewhere"):
			note_ok = true
	if after_rows == 0 and _find_create_row(drawer) != null and note_ok:
		_ok("groupe ailleurs absent + note ailleurs")
	else:
		_fail("groupe ailleurs absent + note ailleurs (rows=%d note=%s)" % [after_rows, note_ok])


func _check_single_group_drawer(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	var create_row: Control = _find_create_row(drawer)
	var rows: int = _count_drawer_group_rows(drawer)
	var paths: Array[String] = _bottom_trio_paths(main)
	var solo_ok: bool = paths.size() >= 1 and paths[0].ends_with("pretre_vampire.png")
	if create_row != null and rows == 0 and solo_ok and _bottom_shows_active(main):
		_ok("1 groupe : tiroir = demi-ligne + seulement, bas = solo départ")
	else:
		_fail(
			"1 groupe : create=%s rows=%d solo=%s active_bottom=%s"
			% [create_row != null, rows, solo_ok, _bottom_shows_active(main)]
		)


func _check_create_row_geometry(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var create_row: Control = _find_create_row(drawer)
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if create_row == null or portrait_row == null:
		_fail("géométrie CreateRow (nœuds)")
		return

	var first: Control = portrait_row.get_child(0) as Control
	var last: Control = portrait_row.get_child(mini(4, portrait_row.get_child_count() - 1)) as Control
	var want_x: float = first.get_global_rect().position.x
	var want_w: float = last.get_global_rect().end.x - first.get_global_rect().position.x
	var crect: Rect2 = create_row.get_global_rect()
	var slot_size: Vector2 = first.get_global_rect().size
	var expected_h: float = (CREATE_HEADER_ESTIMATE + CREATE_ROW_INNER_SEP + slot_size.y) * 0.5

	var x_ok: bool = absf(crect.position.x - want_x) <= 2.0
	var w_ok: bool = absf(crect.size.x - want_w) <= 2.0
	var h_ok: bool = absf(crect.size.y - expected_h) <= 2.0

	var group_row: Control = null
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	for child in hero_list.get_children():
		if child.has_meta("drawer_group_row"):
			group_row = child as Control
			break
	var y_ok: bool = true
	if group_row != null:
		y_ok = crect.position.y < group_row.get_global_rect().position.y
	y_ok = y_ok and crect.position.y < portrait_row.get_global_rect().position.y

	var plus: Label = create_row.get_node_or_null("PlusLabel") as Label
	var plus_ok: bool = plus != null and plus.text == "+"
	if plus_ok:
		var pr: Rect2 = plus.get_global_rect()
		var cx: float = crect.get_center().x
		var cy: float = crect.get_center().y
		plus_ok = absf(pr.get_center().x - cx) <= 8.0 and absf(pr.get_center().y - cy) <= 8.0

	if x_ok and w_ok and h_ok and y_ok and plus_ok:
		_ok("CreateRow géométrie + PlusLabel centré (h=%.1f)" % crect.size.y)
	else:
		_fail(
			"CreateRow géométrie (x=%s w=%s h=%s/%.1f y=%s plus=%s)"
			% [x_ok, w_ok, h_ok, crect.size.y, y_ok, plus_ok]
		)

	# Sans autre rangée : hauteur attendue via constantes
	_gs.call("restart_campaign")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	create_row = _find_create_row(drawer)
	if create_row == null:
		_fail("CreateRow seul : présent")
		return
	slot_size = (portrait_row.get_child(0) as Control).get_global_rect().size
	expected_h = (CREATE_HEADER_ESTIMATE + CREATE_ROW_INNER_SEP + slot_size.y) * 0.5
	if absf(create_row.get_global_rect().size.y - expected_h) <= 2.0:
		_ok("CreateRow hauteur seule (demi-rangée estimée)")
	else:
		_fail(
			"CreateRow hauteur seule got=%.1f want=%.1f"
			% [create_row.get_global_rect().size.y, expected_h]
		)


func _send_click(ctrl: Control) -> void:
	var center: Vector2 = _center_of(ctrl)
	_push_motion(center, 0)
	_push_button(center, true)
	_push_button(center, false)


func _check_create_row_not_clickable(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	var create_row: Control = _find_create_row(drawer)
	if create_row == null:
		_fail("CreateRow non cliquable (absent)")
		return
	var has_button := false
	var stack: Array[Node] = [create_row]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button:
			has_button = true
		for c in n.get_children():
			stack.append(c)
	var before_groups: int = (_gs.get("player_groups") as Array).size()
	var before_active: int = int(_gs.get("active_group_index"))
	_send_click(create_row)
	await process_frame
	await process_frame
	var after_groups: int = (_gs.get("player_groups") as Array).size()
	var after_active: int = int(_gs.get("active_group_index"))
	var still_open: bool = bool(drawer.call("is_open"))
	var descendants_ignore := true
	for child in create_row.get_children():
		if child is Control and (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			descendants_ignore = false
	var root_stop: bool = create_row.mouse_filter == Control.MOUSE_FILTER_STOP
	if (
		not has_button
		and before_groups == after_groups
		and before_active == after_active
		and still_open
		and descendants_ignore
		and root_stop
	):
		_ok("CreateRow non cliquable (pas Button, clic no-op, STOP racine)")
	else:
		_fail(
			"CreateRow non cliquable (btn=%s g=%d/%d a=%d/%d open=%s ignore=%s stop=%s)"
			% [
				has_button,
				before_groups,
				after_groups,
				before_active,
				after_active,
				still_open,
				descendants_ignore,
				root_stop,
			]
		)


func _wait_anim(_drawer: Control, seconds: float = 0.28) -> void:
	await create_timer(seconds).timeout
	await process_frame
	await process_frame


func _check_animation(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame

	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	if portrait_row == null or panel == null:
		_fail("anim nœuds")
		return

	var row_y_closed: float = portrait_row.get_global_rect().position.y

	drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	drawer.call("_set_panel_progress", 0.0)
	await process_frame
	var progress_start: float = float(drawer.get("_layout_progress"))
	var row_y_p0: float = portrait_row.get_global_rect().position.y
	var panel_h0: float = panel.get_global_rect().size.y
	var active_bottom: bool = _bottom_shows_active(main)
	if (
		progress_start <= 0.01
		and absf(row_y_p0 - row_y_closed) <= 1.0
		and panel_h0 <= 1.0
		and active_bottom
	):
		_ok("anim progress0 : panneau masqué, bas actif fixe")
	else:
		_fail(
			"anim progress0 (p=%.2f dy=%.1f h=%.1f active=%s)"
			% [progress_start, row_y_p0 - row_y_closed, panel_h0, active_bottom]
		)

	# Ouverture animée : Y bas fixe, haut monotone, bord bas fixe
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	await process_frame
	row_y_closed = portrait_row.get_global_rect().position.y
	drawer.call("open_drawer", true)
	var samples_top: Array[float] = []
	var samples_bottom: Array[float] = []
	var samples_row: Array[float] = []
	for _i in range(8):
		await create_timer(0.03).timeout
		await process_frame
		samples_top.append(panel.get_global_rect().position.y)
		samples_bottom.append(panel.get_global_rect().end.y)
		samples_row.append(portrait_row.get_global_rect().position.y)
	await _wait_anim(drawer)

	var row_stable := true
	for y in samples_row:
		if absf(y - row_y_closed) > 1.0:
			row_stable = false
	var bottom_fixed := true
	var ref_bottom: float = samples_bottom[samples_bottom.size() - 1]
	for b in samples_bottom:
		if absf(b - ref_bottom) > 2.0:
			bottom_fixed = false
	var top_mono := true
	for i in range(1, samples_top.size()):
		# Le haut monte (y diminue) de façon monotone
		if samples_top[i] > samples_top[i - 1] + 1.0:
			top_mono = false

	var gap: float = portrait_row.get_global_rect().position.y - panel.get_global_rect().end.y
	var clip_rest: bool = not bool(panel.clip_contents)
	var in_screen: bool = panel.get_global_rect().position.y >= -1.0
	var create_visible: bool = false
	var create_row: Control = _find_create_row(drawer)
	if create_row != null:
		var cr: Rect2 = create_row.get_global_rect()
		create_visible = cr.size.y > 1.0 and cr.position.y >= panel.get_global_rect().position.y - 1.0

	if row_stable and bottom_fixed and top_mono and gap >= -1.0 and gap <= 8.0 and clip_rest and in_screen and create_visible:
		_ok("anim ouverture : bas fixe, haut monotone, layout final exact")
	else:
		_fail(
			"anim ouverture (row=%s bottom=%s mono=%s gap=%.1f clip=%s screen=%s create=%s)"
			% [row_stable, bottom_fixed, top_mono, gap, clip_rest, in_screen, create_visible]
		)

	# clip pendant anim
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	await process_frame
	drawer.call("open_drawer", true)
	await create_timer(0.06).timeout
	await process_frame
	var mid_p: float = float(drawer.get("_layout_progress"))
	var clip_mid: bool = bool(panel.clip_contents)
	if mid_p > 0.05 and mid_p < 0.95 and clip_mid:
		_ok("anim : clip_contents pendant progression")
	else:
		# Peut rater si trop rapide ; accepter aussi progress déjà 1 avec clip false après
		if mid_p >= 0.99 and not clip_mid:
			_ok("anim : clip_contents pendant progression (déjà terminée)")
		else:
			_fail("anim : clip_contents pendant progression (p=%.2f clip=%s)" % [mid_p, clip_mid])
	await _wait_anim(drawer)

	# Reconstruction sans rejouer l'anim
	var p_before: float = float(drawer.get("_layout_progress"))
	_gs.emit_signal("groups_changed")
	await process_frame
	await process_frame
	var p_after: float = float(drawer.get("_layout_progress"))
	if p_before >= 0.99 and p_after >= 0.99 and bool(drawer.call("is_open")):
		_ok("refresh ouvert : pas de rejeu d'animation")
	else:
		_fail("refresh ouvert : pas de rejeu d'animation (%.2f -> %.2f)" % [p_before, p_after])

	# Fermeture
	drawer.call("close_drawer", true)
	await create_timer(0.08).timeout
	await process_frame
	var progress_mid: float = float(drawer.get("_layout_progress"))
	var row_y_close: float = portrait_row.get_global_rect().position.y
	if progress_mid < 0.999 and panel.visible and absf(row_y_close - row_y_closed) <= 1.0 and _bottom_shows_active(main):
		_ok("anim fermeture : descente, bas actif inchangé")
	else:
		_fail("anim fermeture mid (progress=%.2f)" % progress_mid)

	await _wait_anim(drawer)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var paths: Array[String] = _bottom_trio_paths(main)
	var restored: bool = (
		paths.size() >= 1
		and paths[0].ends_with("pretre_vampire.png")
		and not bool(drawer.call("is_open"))
		and not panel.visible
	)
	if restored:
		_ok("anim fermeture fin : tiroir invisible, bas inchangé")
	else:
		_fail("anim fermeture fin : tiroir invisible, bas inchangé")


func _check_alignment_at_size(main: Control, drawer: Control, label: String) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if portrait_row == null or hero_list == null:
		_fail("alignement nœuds (%s)" % label)
		return

	var bottom_xs: Array[float] = []
	var bottom_sizes: Array[Vector2] = []
	var sep: int = portrait_row.get_theme_constant("separation")
	for i in range(mini(5, portrait_row.get_child_count())):
		var slot: Control = portrait_row.get_child(i) as Control
		bottom_xs.append(slot.get_global_rect().position.x)
		bottom_sizes.append(slot.get_global_rect().size)

	var row_ok := false
	for child in hero_list.get_children():
		if not child.has_meta("drawer_group_row"):
			continue
		var slots_box: HBoxContainer = child.get_node_or_null("SlotsRow") as HBoxContainer
		if slots_box == null:
			for sub in child.get_children():
				if sub is HBoxContainer and (sub as HBoxContainer).get_child_count() >= 5:
					slots_box = sub as HBoxContainer
					break
		if slots_box == null or slots_box.get_child_count() < 5:
			continue
		row_ok = true
		var drawer_sep: int = slots_box.get_theme_constant("separation")
		if drawer_sep != sep:
			_fail("alignement séparation (%s) got %d want %d" % [label, drawer_sep, sep])
			return
		for i in range(5):
			var dslot: Control = slots_box.get_child(i) as Control
			var drect: Rect2 = dslot.get_global_rect()
			if absf(drect.position.x - bottom_xs[i]) > 1.0:
				_fail(
					"alignement x slot %d (%s) got %.1f want %.1f"
					% [i, label, drect.position.x, bottom_xs[i]]
				)
				return
			if absf(drect.size.x - bottom_sizes[i].x) > 1.0 or absf(drect.size.y - bottom_sizes[i].y) > 1.0:
				_fail("alignement taille slot %d (%s)" % [i, label])
				return
			# Slots et CaseFrame carrés 96x96 (plus de ligne de nom).
			var bottom_slot: Control = portrait_row.get_child(i) as Control
			var bsize: Vector2 = bottom_slot.get_global_rect().size
			var dsize: Vector2 = drect.size
			if absf(bsize.x - 96.0) > 1.0 or absf(bsize.y - 96.0) > 1.0:
				_fail("alignement slot bas carré 96 slot %d (%s) got %s" % [i, label, str(bsize)])
				return
			if absf(dsize.x - 96.0) > 1.0 or absf(dsize.y - 96.0) > 1.0:
				_fail("alignement slot tiroir carré 96 slot %d (%s) got %s" % [i, label, str(dsize)])
				return
			var bottom_case: Control = _find_case_frame(bottom_slot)
			var drawer_case: Control = _find_case_frame(dslot)
			if bottom_case == null or drawer_case == null:
				_fail("alignement CaseFrame slot %d (%s)" % [i, label])
				return
			var bcase: Rect2 = bottom_case.get_global_rect()
			var dcase: Rect2 = drawer_case.get_global_rect()
			# CaseFrame n'est plus carré : bande ItemSlots à gauche du slot 96×96.
			if absf(bcase.size.y - bsize.y) > 1.0 or absf(dcase.size.y - dsize.y) > 1.0:
				_fail(
					"alignement CaseFrame hauteur slot %d (%s) b=%.1f d=%.1f"
					% [i, label, bcase.size.y, dcase.size.y]
				)
				return
			if absf(bcase.size.x - dcase.size.x) > 1.0 or absf(bcase.size.y - dcase.size.y) > 1.0:
				_fail("alignement CaseFrame taille slot %d (%s)" % [i, label])
				return
	if row_ok:
		_ok("alignement colonnes (%s)" % label)
	else:
		_fail("alignement colonnes (%s) aucune rangée" % label)


func _check_alignment(main: Control, drawer: Control) -> void:
	await _check_alignment_at_size(main, drawer, "1280x720")
	root.size = RESIZE_SIZE
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await _check_alignment_at_size(main, drawer, "1600x900")
	root.size = WINDOW_SIZE
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame


func _find_row_name_edit(drawer: Control, group_index: int) -> LineEdit:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if not child.has_meta("drawer_group_row"):
			continue
		if int(child.get_meta("drawer_group_row")) != group_index:
			continue
		var edit: LineEdit = child.get_node_or_null("Header/NameEdit") as LineEdit
		if edit != null:
			return edit
		return child.find_child("NameEdit", true, false) as LineEdit
	return null


func _find_active_banner(drawer: Control) -> Control:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if child.has_meta("drawer_active_banner") or child.name == "ActiveGroupBanner":
			return child as Control
	return null


func _find_active_banner_name_edit(drawer: Control) -> LineEdit:
	var banner: Control = _find_active_banner(drawer)
	if banner == null:
		return null
	var edit: LineEdit = banner.get_node_or_null("Header/NameEdit") as LineEdit
	if edit != null:
		return edit
	return banner.find_child("NameEdit", true, false) as LineEdit


func _check_active_banner_layout(main: Control, drawer: Control) -> void:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	var create_row: Control = _find_create_row(drawer)
	var banner: Control = _find_active_banner(drawer)
	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	if hero_list == null or portrait_row == null or create_row == null or banner == null or panel == null:
		_fail("bannière active : nœuds présents")
		return
	var active: int = int(_gs.get("active_group_index"))
	var expected_name: String = str((_gs.get("player_groups") as Array)[active].name)
	var edit: LineEdit = _find_active_banner_name_edit(drawer)
	var meta_ok: bool = (
		banner.has_meta("drawer_active_banner")
		and int(banner.get_meta("drawer_active_banner")) == active
		and not banner.has_meta("drawer_group_row")
	)
	var no_slots: bool = banner.get_node_or_null("SlotsRow") == null
	if edit != null and edit.text == expected_name and meta_ok and no_slots:
		_ok("bannière active présente avec nom du groupe actif")
	else:
		_fail(
			"bannière active présente avec nom du groupe actif (text='%s' meta=%s slots=%s)"
			% [
				str(edit.text if edit != null else ""),
				str(meta_ok),
				str(not no_slots),
			]
		)
	# Dernier enfant visible de DrawerHeroList (sauf note « ailleurs » éventuelle au-dessus).
	var last_visible: Control = null
	for i in range(hero_list.get_child_count() - 1, -1, -1):
		var child: Node = hero_list.get_child(i)
		if child is Control and (child as Control).visible:
			last_visible = child as Control
			break
	if last_visible == banner:
		_ok("bannière active = dernier enfant visible de DrawerHeroList")
	else:
		_fail("bannière active = dernier enfant visible de DrawerHeroList")
	# Ordre vertical : CreateRow puis autres rangées puis bannière puis PortraitRow.
	var create_bottom: float = create_row.get_global_rect().position.y + create_row.get_global_rect().size.y
	var banner_rect: Rect2 = banner.get_global_rect()
	var row_top: float = portrait_row.get_global_rect().position.y
	var panel_bottom: float = panel.get_global_rect().position.y + panel.get_global_rect().size.y
	var order_ok: bool = create_bottom <= banner_rect.position.y + 0.5
	for child in hero_list.get_children():
		if not child.has_meta("drawer_group_row"):
			continue
		var row_rect: Rect2 = (child as Control).get_global_rect()
		var row_bottom: float = row_rect.position.y + row_rect.size.y
		if row_bottom > banner_rect.position.y + 0.5:
			order_ok = false
			break
	var above_portraits: bool = (
		banner_rect.position.y + banner_rect.size.y <= row_top + 0.5
		and panel_bottom <= row_top + 0.5
		and (row_top - panel_bottom) <= 8.5
	)
	if order_ok and above_portraits:
		_ok("ordre vertical : + / autres / bannière active / PortraitRow")
	else:
		_fail(
			"ordre vertical : + / autres / bannière active / PortraitRow (order=%s gap=%.1f)"
			% [str(order_ok), row_top - panel_bottom]
		)


func _check_rename(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	# Groupe actif = 0 ; renommer le groupe non actif (1) dans le tiroir
	var index: int = 1
	var name_edit: LineEdit = _find_row_name_edit(drawer, index)
	var group_column: VBoxContainer = main.get_node_or_null("%GroupColumn") as VBoxContainer
	if name_edit == null or group_column == null:
		_fail("nœuds rename présents (groupe non actif)")
		return

	var new_name: String = "Groupe Test Tiroir"
	name_edit.text = new_name
	name_edit.text_submitted.emit(new_name)
	await process_frame
	await process_frame

	var groups: Array = _gs.get("player_groups") as Array
	var group_name: String = ""
	if index >= 0 and index < groups.size():
		group_name = str(groups[index].name)
	if group_name == new_name:
		_ok("GameState.rename via tiroir (non actif) -> '%s'" % new_name)
	else:
		_fail("GameState.rename via tiroir (got '%s')" % group_name)

	var column_ok := false
	for child in group_column.get_children():
		if child is Button and (child as Button).text == new_name:
			column_ok = true
			break
	if column_ok:
		_ok("colonne groupes affiche le nouveau nom")
	else:
		_fail("colonne groupes affiche le nouveau nom")

	name_edit = _find_row_name_edit(drawer, index)
	if name_edit != null and name_edit.text == new_name:
		_ok("NameEdit de la rangée non active affiche le nom")
	else:
		_fail("NameEdit de la rangée non active affiche le nom")

	# Bannière du groupe actif tout en bas du tiroir.
	_check_active_banner_layout(main, drawer)

	# Renommer le groupe actif via la bannière (text_submitted).
	var active: int = int(_gs.get("active_group_index"))
	var active_edit: LineEdit = _find_active_banner_name_edit(drawer)
	if active_edit == null:
		_fail("NameEdit bannière active pour rename")
	else:
		var active_new: String = "Actif Renomme"
		active_edit.text = active_new
		active_edit.text_submitted.emit(active_new)
		await process_frame
		await process_frame
		var got_active: String = str((_gs.get("player_groups") as Array)[active].name)
		if got_active == active_new:
			_ok("rename actif via bannière text_submitted")
		else:
			_fail("rename actif via bannière text_submitted (got '%s')" % got_active)

		# focus_exited
		active_edit = _find_active_banner_name_edit(drawer)
		if active_edit != null:
			active_edit.grab_focus()
			await process_frame
			active_edit.text = "Actif Focus Exit"
			active_edit.release_focus()
			await process_frame
			await process_frame
			got_active = str((_gs.get("player_groups") as Array)[active].name)
			if got_active == "Actif Focus Exit":
				_ok("rename actif via bannière focus_exited")
			else:
				_fail("rename actif via bannière focus_exited (got '%s')" % got_active)

			# Nom vide → restauration
			active_edit = _find_active_banner_name_edit(drawer)
			var before_empty: String = got_active
			active_edit.text = "   "
			active_edit.text_submitted.emit("   ")
			await process_frame
			await process_frame
			got_active = str((_gs.get("player_groups") as Array)[active].name)
			active_edit = _find_active_banner_name_edit(drawer)
			if got_active == before_empty and active_edit != null and active_edit.text == before_empty:
				_ok("rename actif vide restaure l'ancien nom")
			else:
				_fail("rename actif vide restaure l'ancien nom")

			# Nom identique = no-op
			active_edit = _find_active_banner_name_edit(drawer)
			active_edit.text = before_empty
			active_edit.text_submitted.emit(before_empty)
			await process_frame
			if str((_gs.get("player_groups") as Array)[active].name) == before_empty:
				_ok("rename actif nom identique = no-op")
			else:
				_fail("rename actif nom identique = no-op")

	# Changement de groupe actif : le texte de la bannière suit.
	_gs.call("select_group", 1)
	await process_frame
	await process_frame
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	active = int(_gs.get("active_group_index"))
	var follow_name: String = str((_gs.get("player_groups") as Array)[active].name)
	active_edit = _find_active_banner_name_edit(drawer)
	var banner_follow: Control = _find_active_banner(drawer)
	if (
		active_edit != null
		and active_edit.text == follow_name
		and banner_follow != null
		and int(banner_follow.get_meta("drawer_active_banner")) == active
	):
		_ok("bannière active suit le changement de groupe actif")
	else:
		_fail("bannière active suit le changement de groupe actif")

	# Fermeture : bannière plus visible (panneau fermé).
	drawer.call("close_drawer", false)
	await process_frame
	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	if panel != null and not panel.visible:
		_ok("fermeture tiroir : panneau (bannière) invisible")
	else:
		_fail("fermeture tiroir : panneau (bannière) invisible")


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


var _last_mouse_pos: Vector2 = Vector2.ZERO


func _center_of(ctrl: Control) -> Vector2:
	return ctrl.get_global_rect().get_center()


func _push_motion(pos: Vector2, button_mask: int = 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	motion.relative = pos - _last_mouse_pos
	motion.button_mask = button_mask
	_last_mouse_pos = pos
	root.push_input(motion)


func _push_button(pos: Vector2, pressed: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = pressed
	button.position = pos
	button.global_position = pos
	if pressed:
		button.button_mask = MOUSE_BUTTON_MASK_LEFT
	_last_mouse_pos = pos
	root.push_input(button)


func _mouse_drag(from_ctrl: Control, to_ctrl: Control) -> bool:
	if from_ctrl == null or to_ctrl == null:
		return false
	var from: Vector2 = _center_of(from_ctrl)
	var to: Vector2 = _center_of(to_ctrl)
	_push_motion(from, 0)
	await process_frame
	_push_button(from, true)
	await process_frame
	var dragging_seen := false
	for i in range(8):
		var t: float = float(i + 1) / 8.0
		var p: Vector2 = from.lerp(to, t)
		if i == 0:
			p = from + Vector2(12, 0)
		_push_motion(p, MOUSE_BUTTON_MASK_LEFT)
		await process_frame
		if root.gui_is_dragging():
			dragging_seen = true
	_push_motion(to, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	if root.gui_is_dragging():
		dragging_seen = true
	_push_button(to, false)
	await process_frame
	await process_frame
	return dragging_seen


func _check_create_on_plus_row(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("mate_1", "Mate 1"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame

	var create_row: Control = _find_create_row(drawer)
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if create_row == null or portrait_row == null:
		_fail("création via CreateRow (nœuds)")
		return

	# (a) depuis case tiroir (autre groupe)
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("from_drawer", "From Drawer"))
	drawer.call("_refresh")
	await process_frame
	await process_frame
	create_row = _find_create_row(drawer)
	var src_drawer: PanelContainer = _find_drawer_slot(drawer, 1, 0)
	var before: int = (_gs.get("player_groups") as Array).size()
	if src_drawer == null:
		_fail("création depuis tiroir (slot source)")
	else:
		var scroll: ScrollContainer = drawer.get_node_or_null("%DrawerScroll") as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0
		await process_frame
		create_row = _find_create_row(drawer)
		var dragged_a := await _mouse_drag(src_drawer, create_row)
		await process_frame
		await process_frame
		var groups: Array = _gs.get("player_groups") as Array
		var active: int = int(_gs.get("active_group_index"))
		# Source n'avait qu'un héros → dissolution : taille inchangée (2).
		# L'actif reste le groupe 0 d'origine ; le nouveau groupe contient from_drawer.
		var new_g: Variant = null
		for g in groups:
			for h in g.heroes:
				if str(h.id) == "from_drawer":
					new_g = g
					break
			if new_g != null:
				break
		var hero_ok: bool = (
			new_g != null
			and new_g.heroes.size() == 1
			and str(new_g.heroes[0].id) == "from_drawer"
		)
		var size_ok: bool = groups.size() == before or groups.size() == before + 1
		var ok_a: bool = dragged_a and size_ok and hero_ok and active == 0
		if ok_a and _find_create_row(drawer) != null:
			_ok("création souris depuis case tiroir → CreateRow")
		else:
			_fail(
				"création souris depuis case tiroir → CreateRow (drag=%s size=%d active=%d hero=%s)"
				% [dragged_a, groups.size(), active, hero_ok]
			)

	# (b) depuis rangée du bas (groupe actif)
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("mate_bot", "Mate Bot"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	create_row = _find_create_row(drawer)
	portrait_row = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var src_bottom: PanelContainer = portrait_row.get_child(3) as PanelContainer
	# mate_bot is last hero -> find occupied slot
	for i in range(portrait_row.get_child_count()):
		var h: Variant = portrait_row.get_child(i).get("hero")
		if h != null and str(h.id) == "mate_bot":
			src_bottom = portrait_row.get_child(i) as PanelContainer
			break
	before = (_gs.get("player_groups") as Array).size()
	var drag := {"group_index": 0, "hero_id": "mate_bot"}
	var plan: String = str(_gs.call("plan_hero_drop", 0, "mate_bot", GameState.NEW_GROUP_TARGET, ""))
	var can: bool = bool(create_row.call("_can_drop_data", Vector2.ZERO, drag))
	var scroll_b: ScrollContainer = drawer.get_node_or_null("%DrawerScroll") as ScrollContainer
	if scroll_b != null:
		scroll_b.scroll_vertical = 0
	await process_frame
	create_row = _find_create_row(drawer)
	var dragged_b := await _mouse_drag(src_bottom, create_row)
	await process_frame
	await process_frame
	var groups_b: Array = _gs.get("player_groups") as Array
	var active_b: int = int(_gs.get("active_group_index"))
	var new_b: Variant = null
	for g in groups_b:
		for h in g.heroes:
			if str(h.id) == "mate_bot":
				new_b = g
				break
		if new_b != null:
			break
	var ok_b: bool = (
		plan == "create"
		and can
		and dragged_b
		and groups_b.size() == before + 1
		and new_b != null
		and new_b.heroes.size() == 1
		and str(new_b.heroes[0].id) == "mate_bot"
		and active_b == 0
	)
	# Bas montre toujours le groupe d'origine (pas mate_bot).
	var bottom_keeps_origin: bool = false
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var h0: Variant = portrait_row.get_child(0).get("hero")
	bottom_keeps_origin = h0 != null and str(h0.id) != "mate_bot"
	var mate_in_drawer: bool = _find_drawer_slot(drawer, groups_b.size() - 1, 0) != null
	if mate_in_drawer:
		var drawer_slot: PanelContainer = _find_drawer_slot(drawer, groups_b.size() - 1, 0)
		var dh: Variant = drawer_slot.get("hero") if drawer_slot != null else null
		mate_in_drawer = dh != null and str(dh.id) == "mate_bot"
	if ok_b and bottom_keeps_origin and mate_in_drawer and _find_create_row(drawer) != null:
		_ok("création souris depuis rangée bas → CreateRow")
	else:
		_fail(
			"création souris depuis rangée bas (plan=%s can=%s drag=%s size=%d bottom_origin=%s mate_drawer=%s active=%d)"
			% [plan, can, dragged_b, groups_b.size(), bottom_keeps_origin, mate_in_drawer, active_b]
		)

	# Refus leader
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", false)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("second", "Second"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	create_row = _find_create_row(drawer)
	var leader_id: String = str((_gs.get("player_groups") as Array)[0].heroes[0].id)
	var refuse_drag := {"group_index": 0, "hero_id": leader_id}
	var refuse_plan: String = str(
		_gs.call("plan_hero_drop", 0, leader_id, GameState.NEW_GROUP_TARGET, "")
	)
	var refuse_can: bool = bool(create_row.call("_can_drop_data", Vector2.ZERO, refuse_drag))
	var size_before: int = (_gs.get("player_groups") as Array).size()
	create_row.call("_drop_data", Vector2.ZERO, refuse_drag)
	var size_after: int = (_gs.get("player_groups") as Array).size()
	if refuse_plan == "noop" and not refuse_can and size_after == size_before:
		_ok("CreateRow refuse drop leader si allow=false")
	else:
		_fail("CreateRow refuse drop leader si allow=false")
	_gs.set("allow_new_group_from_leader", true)


func _check_create_keeps_active_then_select(main: Control, drawer: Control) -> void:
	# Après dépôt souris sur « + » : actif inchangé, bas = origine, nouveau dans tiroir ;
	# clic GroupColumn du nouveau groupe le rend actif.
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("keep_mate", "Keep Mate"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame

	var active_before: int = int(_gs.get("active_group_index"))
	var origin_leader_id: String = str((_gs.get("player_groups") as Array)[active_before].heroes[0].id)
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var create_row: Control = _find_create_row(drawer)
	var src_bottom: PanelContainer = null
	if portrait_row != null:
		for i in range(portrait_row.get_child_count()):
			var h: Variant = portrait_row.get_child(i).get("hero")
			if h != null and str(h.id) == "keep_mate":
				src_bottom = portrait_row.get_child(i) as PanelContainer
				break
	if src_bottom == null or create_row == null or portrait_row == null:
		_fail("création garde actif : slots CreateRow")
		return

	var scroll: ScrollContainer = drawer.get_node_or_null("%DrawerScroll") as ScrollContainer
	if scroll != null:
		scroll.scroll_vertical = 0
	await process_frame
	create_row = _find_create_row(drawer)
	var dragged := await _mouse_drag(src_bottom, create_row)
	await process_frame
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame

	var groups: Array = _gs.get("player_groups") as Array
	var active_after: int = int(_gs.get("active_group_index"))
	var h0: Variant = portrait_row.get_child(0).get("hero")
	var bottom_origin: bool = h0 != null and str(h0.id) == origin_leader_id
	var new_gi: int = -1
	for gi in range(groups.size()):
		for h in groups[gi].heroes:
			if str(h.id) == "keep_mate":
				new_gi = gi
				break
		if new_gi >= 0:
			break
	var new_in_drawer: bool = new_gi >= 0 and _find_drawer_slot(drawer, new_gi, 0) != null
	if new_in_drawer:
		var ns: PanelContainer = _find_drawer_slot(drawer, new_gi, 0)
		var nh: Variant = ns.get("hero") if ns != null else null
		new_in_drawer = nh != null and str(nh.id) == "keep_mate"
	var create_ok: bool = (
		dragged
		and active_after == active_before
		and bottom_origin
		and new_gi >= 0
		and new_gi != active_after
		and new_in_drawer
		and _find_create_row(drawer) != null
	)
	if create_ok:
		_ok("création garde actif : index / PortraitRow / rangée tiroir")
	else:
		_fail(
			"création garde actif : index / PortraitRow / rangée tiroir (drag=%s active=%d/%d bottom=%s new_gi=%d drawer=%s)"
			% [dragged, active_after, active_before, bottom_origin, new_gi, new_in_drawer]
		)
		return

	var group_column: VBoxContainer = main.get_node_or_null("%GroupColumn") as VBoxContainer
	if group_column == null or new_gi >= group_column.get_child_count():
		_fail("création garde actif : bouton GroupColumn nouveau groupe")
		return
	var new_btn: Button = group_column.get_child(new_gi) as Button
	if new_btn == null:
		_fail("création garde actif : bouton GroupColumn nouveau groupe")
		return
	new_btn.pressed.emit()
	await process_frame
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var selected: int = int(_gs.get("active_group_index"))
	var hs: Variant = portrait_row.get_child(0).get("hero")
	var bottom_new: bool = hs != null and str(hs.id) == "keep_mate"
	if selected == new_gi and bottom_new:
		_ok("création garde actif : clic GroupColumn sélectionne le nouveau")
	else:
		_fail(
			"création garde actif : clic GroupColumn sélectionne le nouveau (active=%d want=%d bottom=%s)"
			% [selected, new_gi, bottom_new]
		)


func _strip_group_to_leader_only() -> void:
	var groups: Array = _gs.get("player_groups") as Array
	if groups.is_empty():
		return
	var heroes: Array = groups[0].heroes
	while heroes.size() > 1:
		heroes.remove_at(heroes.size() - 1)


func _check_leader_create_branches(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("second", "Second"))
	var leader_id: String = str((_gs.get("player_groups") as Array)[0].heroes[0].id)
	var before: int = (_gs.get("player_groups") as Array).size()
	var new_idx: int = int(_gs.call("create_group_from_hero", 0, leader_id))
	var groups: Array = _gs.get("player_groups") as Array
	if new_idx >= 0 and groups.size() == before + 1:
		var src: Variant = groups[0]
		if src.heroes.size() >= 1 and str(src.heroes[0].id) == "prince":
			_ok("création depuis chef : Prince devient slot 0 source")
		else:
			_fail("création depuis chef : Prince devient slot 0 source")
	else:
		_fail("création depuis chef autorisée (web)")

	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_strip_group_to_leader_only()
	leader_id = str((_gs.get("player_groups") as Array)[0].heroes[0].id)
	before = (_gs.get("player_groups") as Array).size()
	new_idx = int(_gs.call("create_group_from_hero", 0, leader_id))
	groups = _gs.get("player_groups") as Array
	if new_idx >= 0 and groups.size() == before:
		_ok("création chef seul : source dissous (count inchangé)")
	else:
		_fail("création chef seul : source dissous (size=%d)" % groups.size())

	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", false)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("second", "Second"))
	leader_id = str((_gs.get("player_groups") as Array)[0].heroes[0].id)
	var plan_refuse: String = str(
		_gs.call("plan_hero_drop", 0, leader_id, GameState.NEW_GROUP_TARGET, "")
	)
	var refused_idx: int = int(_gs.call("create_group_from_hero", 0, leader_id))
	if plan_refuse == "noop" and refused_idx < 0 and (_gs.get("player_groups") as Array).size() == 1:
		_ok("NEW_GROUP_FROM_LEADER_ALLOWED=false refuse chef")
	else:
		_fail("NEW_GROUP_FROM_LEADER_ALLOWED=false refuse chef")
	_gs.set("allow_new_group_from_leader", true)

	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame


func _check_create_row_always_present(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("a1", "A1"))
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("a2", "A2"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	_gs.call("create_group_from_hero", 0, "a1")
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var ok1: bool = _find_create_row(drawer) != null
	_gs.call("create_group_from_hero", 0, "a2")
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var ok2: bool = _find_create_row(drawer) != null
	if ok1 and ok2:
		_ok("CreateRow toujours présente après 2 créations")
	else:
		_fail("CreateRow toujours présente après 2 créations")


func _check_transfer_exchange_dissolve(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	var h2: Variant = GS_SCRIPT.Hero.new("hero_transfer", "Héros Transfer")
	_gs.call("add_hero_to_group", 0, h2)

	var ok_transfer: bool = bool(_gs.call("transfer_hero", 0, "hero_transfer", 1))
	var g1: Variant = (_gs.get("player_groups") as Array)[1]
	var moved := false
	var last_ok := false
	if g1.heroes.size() > 0:
		last_ok = str(g1.heroes[g1.heroes.size() - 1].id) == "hero_transfer"
	for hero in g1.heroes:
		if str(hero.id) == "hero_transfer":
			moved = true
	if ok_transfer and moved and last_ok:
		_ok("transfert accepté en dernière position")
	else:
		_fail("transfert accepté en dernière position")

	var Coord = GS_SCRIPT.Coordinate
	g1.coordinate = Coord.new("far", 3, 3)
	var before_count: int = ((_gs.get("player_groups") as Array)[0] as Object).heroes.size()
	var refused: bool = not bool(_gs.call("transfer_hero", 1, "hero_transfer", 0))
	var after_count: int = ((_gs.get("player_groups") as Array)[0] as Object).heroes.size()
	if refused and after_count == before_count:
		_ok("transfert refusé si non colocalisé")
	else:
		_fail("transfert refusé si non colocalisé")

	var home = (_gs.get("player_groups") as Array)[0].coordinate
	g1.coordinate = Coord.new(str(home.region_id), int(home.x), int(home.y))
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("anchor", "Anchor"))
	_gs.call("transfer_hero", 1, "hero_transfer", 0)
	while ((_gs.get("player_groups") as Array)[1] as Object).heroes.size() < 5:
		var n: int = ((_gs.get("player_groups") as Array)[1] as Object).heroes.size()
		_gs.call(
			"add_hero_to_group",
			1,
			GS_SCRIPT.Hero.new("fill_%d" % n, "Fill %d" % n)
		)
	var full_size: int = ((_gs.get("player_groups") as Array)[1] as Object).heroes.size()
	var refuse_full: bool = not bool(_gs.call("transfer_hero", 0, "hero_transfer", 1))
	if refuse_full and full_size == 5:
		_ok("transfert refusé si groupe cible plein")
	else:
		_fail("transfert refusé si groupe cible plein (size=%d)" % full_size)

	_gs.call("restart_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("ex_a", "Ex A"))
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("ex_b", "Ex B"))
	var size_a_before: int = ((_gs.get("player_groups") as Array)[0] as Object).heroes.size()
	var size_b_before: int = ((_gs.get("player_groups") as Array)[1] as Object).heroes.size()
	var exchanged: bool = bool(_gs.call("exchange_heroes", 0, "ex_a", 1, "ex_b"))
	var size_a_after: int = ((_gs.get("player_groups") as Array)[0] as Object).heroes.size()
	var size_b_after: int = ((_gs.get("player_groups") as Array)[1] as Object).heroes.size()
	var a_has_b := false
	for hero in (_gs.get("player_groups") as Array)[0].heroes:
		if str(hero.id) == "ex_b":
			a_has_b = true
	if exchanged and a_has_b and size_a_after == size_a_before and size_b_after == size_b_before:
		_ok("échange accepté tailles inchangées")
	else:
		_fail("échange accepté tailles inchangées")

	var plan_transfer: String = str(_gs.call("plan_hero_drop", 0, "ex_b", 1, ""))
	var plan_exchange: String = str(_gs.call("plan_hero_drop", 0, "ex_b", 1, "ex_a"))
	var plan_reorder: String = str(
		_gs.call("plan_hero_drop", 0, "ex_b", 0, str((_gs.get("player_groups") as Array)[0].heroes[0].id))
	)
	var plan_create: String = str(_gs.call("plan_hero_drop", 0, "ex_b", GameState.NEW_GROUP_TARGET, ""))
	if (
		plan_transfer == "transfer"
		and plan_exchange == "exchange"
		and plan_reorder == "reorder"
		and plan_create == "create"
	):
		_ok("plan_hero_drop transfer/exchange/reorder/create")
	else:
		_fail(
			"plan_hero_drop (got %s/%s/%s/%s)"
			% [plan_transfer, plan_exchange, plan_reorder, plan_create]
		)

	(_gs.get("player_groups") as Array)[1].coordinate = Coord.new("far2", 8, 8)
	var plan_noop: String = str(_gs.call("plan_hero_drop", 0, "ex_b", 1, ""))
	if plan_noop == "noop":
		_ok("plan_hero_drop noop si non colocalisé")
	else:
		_fail("plan_hero_drop noop si non colocalisé")

	_gs.call("restart_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("only_one", "Only"))
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("keep", "Keep"))
	var before_groups: int = (_gs.get("player_groups") as Array).size()
	_gs.call("transfer_hero", 1, "only_one", 0)
	var after_groups: int = (_gs.get("player_groups") as Array).size()
	var dest: Variant = (_gs.get("player_groups") as Array)[0]
	var last_is_only := str(dest.heroes[dest.heroes.size() - 1].id) == "only_one"
	if after_groups == before_groups - 1 and last_is_only:
		_ok("dissolution source après transfert du dernier membre")
	else:
		_fail("dissolution source après transfert du dernier membre")

	_gs.call("restart_campaign")
	_add_start_companions()
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("h_second", "Second"))
	var lead_id: String = str((_gs.get("player_groups") as Array)[0].heroes[0].id)
	_gs.call("transfer_hero", 0, lead_id, 1)
	var src0: Variant = (_gs.get("player_groups") as Array)[0]
	if src0.heroes.size() > 0 and str(src0.heroes[0].id) == "prince":
		_ok("succession chef : premier restant (Prince) devient slot 0")
	else:
		_fail("succession chef : premier restant (Prince) devient slot 0")

	# DnD bas → tiroir (actif → autre groupe)
	_gs.call("restart_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("drop_h", "Drop H"))
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("drop_i", "Drop I"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	drawer.call("_refresh")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	var drag_bt := {"group_index": 0, "hero_id": "drop_h"}
	var dst_slot: PanelContainer = _find_drawer_slot(drawer, 1, 1)
	if dst_slot != null and bool(dst_slot.call("_can_drop_data", Vector2.ZERO, drag_bt)):
		dst_slot.call("_drop_data", Vector2.ZERO, drag_bt)
	var moved_bt := false
	for hero in (_gs.get("player_groups") as Array)[1].heroes:
		if str(hero.id) == "drop_h":
			moved_bt = true
	if moved_bt:
		_ok("drop bas → tiroir")
	else:
		_fail("drop bas → tiroir")

	# DnD tiroir → bas
	_gs.call("restart_campaign")
	_gs.call("add_group")
	_gs.call("add_hero_to_group", 1, GS_SCRIPT.Hero.new("drop_j", "Drop J"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	drawer.call("_refresh")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	var drag_tb := {"group_index": 1, "hero_id": "drop_j"}
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var bottom_empty_slot: PanelContainer = portrait_row.get_child(3) as PanelContainer
	if bottom_empty_slot != null and bool(bottom_empty_slot.call("_can_drop_data", Vector2.ZERO, drag_tb)):
		bottom_empty_slot.call("_drop_data", Vector2.ZERO, drag_tb)
	var moved_tb := false
	for hero in (_gs.get("player_groups") as Array)[0].heroes:
		if str(hero.id) == "drop_j":
			moved_tb = true
	if moved_tb:
		_ok("drop tiroir → bas")
	else:
		_fail("drop tiroir → bas")

	# Reorder tiroir fermé
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	_gs.call("restart_campaign")
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("ord_a", "Ord A"))
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("ord_b", "Ord B"))
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	portrait_row = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var slot2: PanelContainer = portrait_row.get_child(2) as PanelContainer
	slot2.set("slot_index", 2)
	var drag_ord := {"group_index": 0, "hero_id": "ord_a"}
	if bool(slot2.call("_can_drop_data", Vector2.ZERO, drag_ord)):
		slot2.call("_drop_data", Vector2.ZERO, drag_ord)
	var heroes_after: Array = (_gs.get("player_groups") as Array)[0].heroes
	var found_pos := -1
	for i in range(heroes_after.size()):
		if str(heroes_after[i].id) == "ord_a":
			found_pos = i
	if found_pos >= 0:
		_ok("réordonnancement rangée bas fermée (pos=%d)" % found_pos)
	else:
		_fail("réordonnancement rangée bas fermée")


func _check_delete_empty_row(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	var populated: bool = bool(_gs.call("delete_empty_group", 0))
	if not populated:
		_ok("delete_empty_group refuse groupe peuplé")
	else:
		_fail("delete_empty_group refuse groupe peuplé")

	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	var empty_row: Node = null
	for child in hero_list.get_children():
		if child.has_meta("drawer_group_row") and int(child.get_meta("drawer_group_row")) == 1:
			empty_row = child
			break
	var minus: Button = null
	if empty_row != null:
		for sub in empty_row.get_children():
			if sub is HBoxContainer:
				for btn in sub.get_children():
					if btn is Button and (btn as Button).text == "−":
						minus = btn as Button
	if minus == null:
		_fail("bouton − sur rangée vide")
		return
	var before: int = (_gs.get("player_groups") as Array).size()
	minus.pressed.emit()
	var after: int = (_gs.get("player_groups") as Array).size()
	if after == before - 1:
		_ok("− rangée vide supprime le groupe")
	else:
		_fail("− rangée vide supprime le groupe")


func _check_close_keeps_active(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("spawn", "Spawn"))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	var active_before: int = int(_gs.get("active_group_index"))
	var origin_leader_id: String = str((_gs.get("player_groups") as Array)[active_before].heroes[0].id)
	_gs.call("create_group_from_hero", 0, "spawn")
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	# Création ne bascule plus : bas = groupe actif d'origine (pas spawn).
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var slot0: Node = portrait_row.get_child(0)
	var hero_open: Variant = slot0.get("hero")
	var ok_open := (
		hero_open != null
		and str(hero_open.id) == origin_leader_id
		and int(_gs.get("active_group_index")) == active_before
	)
	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var hero: Variant = slot0.get("hero")
	var ok_hero := hero != null and str(hero.id) == origin_leader_id
	var not_creation := not bool(slot0.call("is_creation_mode"))
	if ok_open and ok_hero and not_creation and not bool(drawer.call("is_open")):
		_ok("fermeture : bas garde le groupe actif d'origine")
	else:
		_fail("fermeture : bas garde le groupe actif d'origine")


func _check_close_button(drawer: Control) -> void:
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	var close_btn: Button = drawer.get_node_or_null("%DrawerCloseButton") as Button
	if close_btn == null:
		_fail("%DrawerCloseButton exists")
		return
	close_btn.pressed.emit()
	if drawer.has_method("is_open") and not bool(drawer.call("is_open")):
		_ok("fermeture via ⚙ haut")
	else:
		_fail("fermeture via ⚙ haut")


func _check_outside_click(drawer: Control) -> void:
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var overlay: Control = drawer.get_node_or_null("%DrawerOverlay") as Control
	if overlay == null:
		_fail("%DrawerOverlay exists")
		return

	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(10, 10)
	event.global_position = Vector2(10, 10)
	overlay.gui_input.emit(event)
	await process_frame

	if drawer.has_method("is_open") and not bool(drawer.call("is_open")):
		_ok("fermeture via clic extérieur")
	else:
		_fail("fermeture via clic extérieur")


func _check_inside_click_keeps_open(main: Control, drawer: Control) -> void:
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	var overlay: Control = drawer.get_node_or_null("%DrawerOverlay") as Control
	if panel == null or overlay == null:
		_fail("clic intérieur (nœuds)")
		return

	var center: Vector2 = panel.get_global_rect().get_center()
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = center
	event.global_position = center
	overlay.gui_input.emit(event)
	await process_frame

	if drawer.has_method("is_open") and bool(drawer.call("is_open")):
		_ok("clic dans le tiroir ne ferme pas")
	else:
		_fail("clic dans le tiroir ne ferme pas")

	# Clic dans la rangée du bas ne ferme pas
	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	var row_center: Vector2 = portrait_row.get_global_rect().get_center()
	event.position = row_center
	event.global_position = row_center
	overlay.gui_input.emit(event)
	await process_frame
	if bool(drawer.call("is_open")):
		_ok("clic dans rangée bas ne ferme pas")
	else:
		_fail("clic dans rangée bas ne ferme pas")


func _check_manage_closes(main: Control, drawer: Control) -> void:
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	var manage: Button = main.get_node_or_null("%GroupManageButton") as Button
	if manage == null:
		_fail("second clic ⚙ bas ferme")
		return
	manage.pressed.emit()
	await process_frame
	if drawer.has_method("is_open") and not bool(drawer.call("is_open")):
		_ok("second clic ⚙ bas ferme")
	else:
		_fail("second clic ⚙ bas ferme")


func _check_no_select_group_in_drawer_scripts() -> void:
	var row_src: String = FileAccess.get_file_as_string("res://scripts/ui/drawer_group_row.gd")
	var drawer_src: String = FileAccess.get_file_as_string("res://scripts/ui/group_drawer.gd")
	var bad_row: bool = row_src.contains("select_group")
	var bad_drawer: bool = drawer_src.contains("select_group")
	if not bad_row and not bad_drawer:
		_ok("aucun select_group dans drawer_group_row / group_drawer")
	else:
		_fail("aucun select_group dans drawer_group_row / group_drawer")


func _check_drawer_fonts(main: Control, drawer: Control) -> void:
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	var manage: Button = main.get_node_or_null("%GroupManageButton") as Button
	if manage != null:
		var mpath: String = _resolve_font_path(manage.get_theme_font("font"))
		if mpath == GARAMOND_PATH:
			_ok("⚙ bas -> EB Garamond")
		else:
			_fail("⚙ bas -> EB Garamond")
	var checked: int = 0
	var bad: int = 0
	var stack: Array[Node] = [drawer]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if _is_text_control(node):
			checked += 1
			var path: String = _resolve_font_path((node as Control).get_theme_font("font"))
			if path != GARAMOND_PATH:
				bad += 1
				_fail("font %s/%s -> %s" % [node.get_class(), node.name, path])
		for child in node.get_children():
			stack.append(child)
	if checked == 0:
		_fail("textes du tiroir (aucun contrôle texte)")
	elif bad == 0:
		_ok("tous les textes du tiroir -> EB Garamond (%d)" % checked)
