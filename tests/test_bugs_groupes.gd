extends SceneTree

const WINDOW_SIZE := Vector2i(1280, 720)
const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _temp_save: String = ""
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _active_changed_count: int = 0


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

	_temp_save = "user://test_bugs_groupes_save.json"
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	_gs.call("start_new_campaign")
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

	_check_no_select_group_in_drawer_scripts()
	await _check_bug3_name_edits(main, drawer)
	await _check_bug1_rename(main, drawer)
	await _check_bug4_click_no_select(main, drawer)
	await _check_bug2_refresh_after_drop(main, drawer)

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


func _on_active_changed(_index: int) -> void:
	_active_changed_count += 1


func _portrait_slots(main: Control) -> Array[PanelContainer]:
	var out: Array[PanelContainer] = []
	var row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if row == null:
		return out
	for child in row.get_children():
		if child is PanelContainer:
			out.append(child as PanelContainer)
	return out


func _drawer_rows(drawer: Control) -> Array[Node]:
	var out: Array[Node] = []
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return out
	for child in hero_list.get_children():
		if child.has_meta("drawer_group_row"):
			out.append(child)
	return out


func _find_row(drawer: Control, group_index: int) -> Node:
	for row in _drawer_rows(drawer):
		if int(row.get_meta("drawer_group_row")) == group_index:
			return row
	return null


func _find_create_row(drawer: Control) -> Control:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if child.has_meta("drawer_create_row") or child.name == "CreateRow":
			return child as Control
	return null


func _find_row_name_edit(drawer: Control, group_index: int) -> LineEdit:
	var row: Node = _find_row(drawer, group_index)
	if row == null:
		return null
	var edit: LineEdit = row.get_node_or_null("Header/NameEdit") as LineEdit
	if edit != null:
		return edit
	return row.find_child("NameEdit", true, false) as LineEdit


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


func _find_drawer_slot(drawer: Control, group_index: int, slot_index: int) -> PanelContainer:
	var row: Node = _find_row(drawer, group_index)
	if row == null:
		return null
	var box: HBoxContainer = row.get_node_or_null("SlotsRow") as HBoxContainer
	if box == null:
		for sub in row.get_children():
			if sub is HBoxContainer and (sub as HBoxContainer).get_child_count() >= 5:
				box = sub as HBoxContainer
				break
	if box != null and slot_index < box.get_child_count():
		return box.get_child(slot_index) as PanelContainer
	return null


func _slot_hero_id(slot: PanelContainer) -> String:
	if slot == null:
		return ""
	var hid: Variant = slot.get("hero_id")
	if hid != null and str(hid) != "":
		return str(hid)
	var hero: Variant = slot.get("hero")
	if hero != null:
		return str(hero.id)
	return ""


func _group_column_texts(main: Control) -> Array[String]:
	var out: Array[String] = []
	var col: VBoxContainer = main.get_node_or_null("%GroupColumn") as VBoxContainer
	if col == null:
		return out
	for child in col.get_children():
		if child is Button:
			out.append((child as Button).text)
	return out


func _portrait_hero_ids(main: Control) -> Array[String]:
	var out: Array[String] = []
	for slot in _portrait_slots(main):
		var slot_hero: Variant = slot.get("hero")
		if slot_hero != null:
			out.append(str(slot_hero.id))
		else:
			out.append("")
	return out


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


func _mouse_drag(from_ctrl: Control, to_ctrl: Control) -> bool:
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


func _mouse_click(ctrl: Control) -> void:
	var pos: Vector2 = _center_of(ctrl)
	_push_motion(pos, 0)
	await process_frame
	_push_button(pos, true)
	await process_frame
	_push_button(pos, false)
	await process_frame
	await process_frame


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _ensure_two_colocated_groups() -> void:
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[1].id)
	_gs.call("create_group_from_hero", 0, hero_id)


func _check_no_select_group_in_drawer_scripts() -> void:
	var row_src: String = FileAccess.get_file_as_string("res://scripts/ui/drawer_group_row.gd")
	var drawer_src: String = FileAccess.get_file_as_string("res://scripts/ui/group_drawer.gd")
	if row_src.find("select_group") < 0 and drawer_src.find("select_group") < 0:
		_ok("scripts tiroir sans select_group")
	else:
		_fail("scripts tiroir sans select_group")


func _check_bug3_name_edits(main: Control, drawer: Control) -> void:
	_ensure_two_colocated_groups()
	drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	# Actif = nouveau dernier groupe → tiroir = CreateRow + 1 rangée (l'autre).
	var rows: Array[Node] = _drawer_rows(drawer)
	var create_row: Control = _find_create_row(drawer)
	var active: int = int(_gs.get("active_group_index"))
	if rows.size() == 1 and create_row != null:
		_ok("bug3 : 1 rangée non active + CreateRow")
	else:
		_fail(
			"bug3 : 1 rangée non active + CreateRow (rows=%d create=%s)"
			% [rows.size(), str(create_row != null)]
		)
	var all_edits := true
	var no_name_btn := true
	var no_active_in_drawer := true
	for row in rows:
		var gi: int = int(row.get_meta("drawer_group_row"))
		if gi == active:
			no_active_in_drawer = false
		var edit: LineEdit = row.get_node_or_null("Header/NameEdit") as LineEdit
		if edit == null:
			edit = row.find_child("NameEdit", true, false) as LineEdit
		if edit == null or not edit.editable:
			all_edits = false
		var expected: String = str((_gs.get("player_groups") as Array)[gi].name)
		if edit == null or edit.text != expected:
			all_edits = false
		var header: Node = row.get_node_or_null("Header")
		if header == null and row.get_child_count() > 0:
			header = row.get_child(0)
		if header != null:
			for child in header.get_children():
				if child is Button and (child as Button).text != "−":
					no_name_btn = false
	# Actif n'a pas de rangée avec slots (meta drawer_group_row), mais a une bannière.
	if _find_row_name_edit(drawer, active) != null:
		no_active_in_drawer = false
	if all_edits and rows.size() >= 1:
		_ok("bug3 : NameEdit editable sur rangées non actives affichées")
	else:
		_fail("bug3 : NameEdit editable sur rangées non actives affichées")
	if no_name_btn:
		_ok("bug3 : aucun Button de nom dans les en-têtes")
	else:
		_fail("bug3 : aucun Button de nom dans les en-têtes")
	var banner: Control = _find_active_banner(drawer)
	var banner_edit: LineEdit = _find_active_banner_name_edit(drawer)
	var banner_ok: bool = (
		banner != null
		and banner.has_meta("drawer_active_banner")
		and int(banner.get_meta("drawer_active_banner")) == active
		and not banner.has_meta("drawer_group_row")
		and banner.get_node_or_null("SlotsRow") == null
		and banner_edit != null
		and banner_edit.editable
		and banner_edit.text == str((_gs.get("player_groups") as Array)[active].name)
	)
	if create_row != null and no_active_in_drawer and banner_ok:
		_ok("bug3 : CreateRow présent, actif sans rangée slots, bannière active en bas")
	else:
		_fail(
			"bug3 : CreateRow présent, actif sans rangée slots, bannière active en bas (create=%s no_row=%s banner=%s)"
			% [str(create_row != null), str(no_active_in_drawer), str(banner_ok)]
		)

	# Renommer le groupe actif via la bannière sans crash.
	if banner_edit != null:
		var active_new: String = "Bug3_Actif"
		banner_edit.grab_focus()
		await process_frame
		banner_edit.text = active_new
		banner_edit.text_submitted.emit(active_new)
		await process_frame
		await process_frame
		var got: String = str((_gs.get("player_groups") as Array)[active].name)
		banner_edit = _find_active_banner_name_edit(drawer)
		if got == active_new and banner_edit != null and banner_edit.text == active_new:
			_ok("bug3 : rename actif via bannière sans crash")
		else:
			_fail("bug3 : rename actif via bannière sans crash (got '%s')" % got)
	else:
		_fail("bug3 : rename actif via bannière sans crash")

	drawer.call("close_drawer", false)
	await process_frame


func _check_bug1_rename(main: Control, drawer: Control) -> void:
	_ensure_two_colocated_groups()
	drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	# Uniquement les groupes qui ont une rangée tiroir (non actifs).
	var unique: Array[int] = []
	for row in _drawer_rows(drawer):
		var gi: int = int(row.get_meta("drawer_group_row"))
		if not unique.has(gi):
			unique.append(gi)
	var active: int = int(_gs.get("active_group_index"))
	if unique.has(active):
		unique.erase(active)
	if unique.is_empty():
		_fail("bug1 : aucune rangée non active à renommer")
		drawer.call("close_drawer", false)
		await process_frame
		return

	for gi in unique:
		var row_before: Node = _find_row(drawer, gi)
		var edit: LineEdit = _find_row_name_edit(drawer, gi)
		if edit == null or row_before == null:
			_fail("bug1 : NameEdit groupe %d" % gi)
			continue
		var new_name: String = "Renomme_%d" % gi
		edit.grab_focus()
		await process_frame
		edit.text = new_name
		edit.text_submitted.emit(new_name)
		await process_frame
		await process_frame
		var got: String = str((_gs.get("player_groups") as Array)[gi].name)
		if got == new_name:
			_ok("bug1a : text_submitted groupe %d" % gi)
		else:
			_fail("bug1a : text_submitted groupe %d (got '%s')" % [gi, got])
		edit = _find_row_name_edit(drawer, gi)
		if edit != null and edit.text == new_name:
			_ok("bug1a : LineEdit UI groupe %d" % gi)
		else:
			_fail("bug1a : LineEdit UI groupe %d" % gi)
		var col_texts: Array[String] = _group_column_texts(main)
		if col_texts.has(new_name):
			_ok("bug1a : GroupColumn groupe %d" % gi)
		else:
			_fail("bug1a : GroupColumn groupe %d" % gi)
		var row_after: Node = _find_row(drawer, gi)
		if row_after == row_before:
			_ok("bug1c : rangée %d non recréée (submitted)" % gi)
		else:
			_fail("bug1c : rangée %d non recréée (submitted)" % gi)

	# (b) focus_exited validation
	for gi in unique:
		var row_before: Node = _find_row(drawer, gi)
		var edit: LineEdit = _find_row_name_edit(drawer, gi)
		if edit == null:
			_fail("bug1b : NameEdit groupe %d" % gi)
			continue
		var new_name: String = "FocusExit_%d" % gi
		edit.grab_focus()
		await process_frame
		edit.text = new_name
		edit.release_focus()
		await process_frame
		await process_frame
		var got: String = str((_gs.get("player_groups") as Array)[gi].name)
		if got == new_name:
			_ok("bug1b : focus_exited groupe %d" % gi)
		else:
			_fail("bug1b : focus_exited groupe %d (got '%s')" % [gi, got])
		var row_after: Node = _find_row(drawer, gi)
		if row_after == row_before:
			_ok("bug1c : rangée %d non recréée (focus)" % gi)
		else:
			_fail("bug1c : rangée %d non recréée (focus)" % gi)

	# (d) empty / identical
	var gi0: int = unique[0]
	var edit0: LineEdit = _find_row_name_edit(drawer, gi0)
	var current: String = str((_gs.get("player_groups") as Array)[gi0].name)
	edit0.grab_focus()
	edit0.text = ""
	edit0.text_submitted.emit("")
	await process_frame
	await process_frame
	edit0 = _find_row_name_edit(drawer, gi0)
	if str((_gs.get("player_groups") as Array)[gi0].name) == current and edit0 != null and edit0.text == current:
		_ok("bug1d : texte vide restaure le nom")
	else:
		_fail("bug1d : texte vide restaure le nom")
	edit0.grab_focus()
	edit0.text = current
	edit0.text_submitted.emit(current)
	await process_frame
	await process_frame
	if str((_gs.get("player_groups") as Array)[gi0].name) == current:
		_ok("bug1d : nom identique sans changement")
	else:
		_fail("bug1d : nom identique sans changement")

	# (e) chain renames
	var names: Array[String] = ["ChainA", "ChainB", "ChainC"]
	var chain_gis: Array[int] = []
	for gi in unique:
		chain_gis.append(gi)
	if chain_gis.size() == 1:
		chain_gis.append(chain_gis[0])
	chain_gis.append(chain_gis[0])
	for i in range(mini(3, chain_gis.size())):
		var gi: int = chain_gis[i]
		var edit: LineEdit = _find_row_name_edit(drawer, gi)
		edit.grab_focus()
		edit.text = names[i]
		edit.text_submitted.emit(names[i])
		await process_frame
		await process_frame
	var chain_ok := true
	for i in range(mini(3, chain_gis.size())):
		var gi: int = chain_gis[i]
		# last write for same gi wins
		var last_name: String = names[i]
		for j in range(i + 1, mini(3, chain_gis.size())):
			if chain_gis[j] == gi:
				last_name = names[j]
		if str((_gs.get("player_groups") as Array)[gi].name) != last_name and i == chain_gis.rfind(gi):
			chain_ok = false
	# Verify final names for each unique gi
	for gi in unique:
		var last_name: String = ""
		for i in range(mini(3, chain_gis.size())):
			if chain_gis[i] == gi:
				last_name = names[i]
		if str((_gs.get("player_groups") as Array)[gi].name) != last_name:
			chain_ok = false
	if chain_ok:
		_ok("bug1e : renommages enchaînés sans erreur")
	else:
		_fail("bug1e : renommages enchaînés sans erreur")

	# (f) real mouse click on non-active NameEdit : drawer stays open, active unchanged
	_ensure_two_colocated_groups()
	drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	var active_before: int = int(_gs.get("active_group_index"))
	var inactive: int = 0 if active_before != 0 else 1
	var inactive_edit: LineEdit = _find_row_name_edit(drawer, inactive)
	if inactive_edit == null:
		_fail("bug1f : NameEdit non actif")
	else:
		await _mouse_click(inactive_edit)
		if bool(drawer.call("is_open")) and int(_gs.get("active_group_index")) == active_before:
			_ok("bug1f : clic NameEdit non actif garde tiroir + actif")
		else:
			_fail("bug1f : clic NameEdit non actif garde tiroir + actif")

	drawer.call("close_drawer", false)
	await process_frame


func _check_bug4_click_no_select(main: Control, drawer: Control) -> void:
	_ensure_two_colocated_groups()
	drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	var active_before: int = int(_gs.get("active_group_index"))
	var inactive: int = 0 if active_before != 0 else 1
	_active_changed_count = 0
	if not _gs.active_group_changed.is_connected(_on_active_changed):
		_gs.active_group_changed.connect(_on_active_changed)

	var header: Control = null
	var row: Node = _find_row(drawer, inactive)
	if row != null:
		header = row.get_node_or_null("Header") as Control
		if header == null and row.get_child_count() > 0:
			header = row.get_child(0) as Control
	var edit: LineEdit = _find_row_name_edit(drawer, inactive)
	var slot: PanelContainer = _find_drawer_slot(drawer, inactive, 0)

	if header != null:
		await _mouse_click(header)
	if edit != null:
		await _mouse_click(edit)
	if slot != null:
		await _mouse_click(slot)

	if int(_gs.get("active_group_index")) == active_before and _active_changed_count == 0:
		_ok("bug4 : clic rangée non active ne change pas l'actif")
	else:
		_fail(
			"bug4 : clic rangée non active (active=%d count=%d)"
			% [int(_gs.get("active_group_index")), _active_changed_count]
		)

	if _gs.active_group_changed.is_connected(_on_active_changed):
		_gs.active_group_changed.disconnect(_on_active_changed)
	drawer.call("close_drawer", false)
	await process_frame


func _check_bug2_refresh_after_drop(main: Control, drawer: Control) -> void:
	# (a) create via dépôt sur CreateRow (demi-ligne)
	_ensure_two_colocated_groups()
	_gs.set("allow_new_group_from_leader", true)
	var active_before: int = int(_gs.get("active_group_index"))
	var src_gi: int = 0 if active_before != 0 else 1
	# Nouveau groupe non actif n'a souvent qu'1 héros : en ajouter un pour créer sans dissolution.
	if (_gs.get("player_groups") as Array)[src_gi].heroes.size() < 2:
		_gs.call("add_hero_to_group", src_gi, GS_SCRIPT.Hero.new("bug2a_mate", "Bug2a Mate"))
	drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	var groups_before: int = (_gs.get("player_groups") as Array).size()
	var rows_before: int = _drawer_rows(drawer).size()
	var create_row: Control = _find_create_row(drawer)
	active_before = int(_gs.get("active_group_index"))
	src_gi = 0 if active_before != 0 else 1
	var src: PanelContainer = _find_drawer_slot(drawer, src_gi, 0)
	if src == null or _slot_hero_id(src).is_empty():
		src = _find_drawer_slot(drawer, src_gi, 1)
	if src == null or create_row == null:
		_fail("bug2a : slots pour création (drawer→CreateRow)")
	else:
		var hero_id: String = _slot_hero_id(src)
		var dragged := await _mouse_drag(src, create_row)
		await process_frame
		await process_frame
		if not dragged:
			_fail("bug2a : drag non démarré")
		else:
			var rows: Array[Node] = _drawer_rows(drawer)
			var groups: Array = _gs.get("player_groups") as Array
			var col_count: int = _group_column_texts(main).size()
			var create_still: Control = _find_create_row(drawer)
			var active_after: int = int(_gs.get("active_group_index"))
			var bottom: Array[PanelContainer] = _portrait_slots(main)
			# Création ne bascule plus : le bas montre toujours l'actif d'origine.
			var portrait_keeps_origin := false
			if not bottom.is_empty():
				portrait_keeps_origin = _slot_hero_id(bottom[0]) != hero_id and not _slot_hero_id(bottom[0]).is_empty()
			var new_group_in_drawer := false
			for gi in range(groups.size()):
				if gi == active_after:
					continue
				var slot0: PanelContainer = _find_drawer_slot(drawer, gi, 0)
				if slot0 != null and _slot_hero_id(slot0) == hero_id:
					new_group_in_drawer = true
					break
			# Anciens groupes non actifs → rangées tiroir (source peut être dissoute).
			var former_as_rows := true
			for gi in range(groups_before):
				if gi == active_after:
					continue
				if _find_row(drawer, gi) == null:
					var still_exists := gi < groups.size()
					if still_exists:
						former_as_rows = false
			var expected_rows: int = 0
			for gi in range(groups.size()):
				if gi != active_after:
					expected_rows += 1
			if (
				groups.size() == groups_before + 1
				and col_count == groups.size()
				and create_still != null
				and portrait_keeps_origin
				and active_after == active_before
				and new_group_in_drawer
				and rows.size() == expected_rows
				and former_as_rows
				and rows.size() >= rows_before
			):
				_ok("bug2a : UI après création via CreateRow")
			else:
				_fail(
					"bug2a : UI création (rows=%d/%d groups=%d col=%d portrait_origin=%s create=%s active=%d/%d drawer_new=%s)"
					% [
						rows.size(),
						expected_rows,
						groups.size(),
						col_count,
						str(portrait_keeps_origin),
						str(create_still != null),
						active_after,
						active_before,
						str(new_group_in_drawer),
					]
				)

	# (b) transfer PortraitRow (actif) ↔ rangée tiroir non active
	_ensure_two_colocated_groups()
	drawer.call("open_drawer", false)
	await process_frame
	await process_frame
	var active: int = int(_gs.get("active_group_index"))
	var other: int = 0 if active != 0 else 1
	var bottom_b: Array[PanelContainer] = _portrait_slots(main)
	var src_b: PanelContainer = null
	if not bottom_b.is_empty() and not _slot_hero_id(bottom_b[0]).is_empty():
		src_b = bottom_b[0]
	var dst_b: PanelContainer = _find_drawer_slot(drawer, other, 1)
	if src_b == null or dst_b == null or _slot_hero_id(src_b).is_empty():
		# Sens inverse : tiroir non actif → PortraitRow vide / échange
		src_b = _find_drawer_slot(drawer, other, 0)
		dst_b = bottom_b[3] if bottom_b.size() > 3 else null
	if src_b == null or dst_b == null:
		_fail("bug2b : slots transfert")
	else:
		var moved_id: String = _slot_hero_id(src_b)
		var src_gi_b: int = active
		if src_b.get("group_index") != null and int(src_b.get("group_index")) >= 0:
			src_gi_b = int(src_b.get("group_index"))
		elif src_b.get("hero") != null:
			src_gi_b = active
		var dragged_b := await _mouse_drag(src_b, dst_b)
		await process_frame
		await process_frame
		if not dragged_b:
			_fail("bug2b : drag transfert")
		else:
			var groups_b: Array = _gs.get("player_groups") as Array
			var found_in_dst := false
			var still_in_src := false
			# UI tiroir
			for row in _drawer_rows(drawer):
				var gi: int = int(row.get_meta("drawer_group_row"))
				for si in range(5):
					var s: PanelContainer = _find_drawer_slot(drawer, gi, si)
					if s == null:
						continue
					if _slot_hero_id(s) == moved_id:
						if gi != src_gi_b:
							found_in_dst = true
						else:
							still_in_src = true
			# UI PortraitRow (groupe actif)
			var active_now: int = int(_gs.get("active_group_index"))
			for slot in _portrait_slots(main):
				if _slot_hero_id(slot) == moved_id:
					if active_now != src_gi_b:
						found_in_dst = true
					else:
						still_in_src = true
			var src_row_exists: bool = _find_row(drawer, src_gi_b) != null
			var ui_ok: bool = found_in_dst and not still_in_src
			if not src_row_exists and groups_b.size() == 1:
				ui_ok = found_in_dst or _drawer_rows(drawer).size() <= 1
			if ui_ok and bool(drawer.call("is_open")):
				_ok("bug2b : UI après transfert/échange")
			else:
				_fail(
					"bug2b : UI transfert (dst=%s src=%s rows=%d)"
					% [str(found_in_dst), str(still_in_src), _drawer_rows(drawer).size()]
				)

	# (c) closed drawer reorder updates slot hero ids (plus de NameLabel)
	_gs.call("start_new_campaign")
	_add_start_companions()
	drawer.call("close_drawer", false)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var slots: Array[PanelContainer] = _portrait_slots(main)
	if slots.size() < 3:
		_fail("bug2c : slots bas")
	else:
		var before_slot_ids: Array[String] = _portrait_hero_ids(main)
		var before_ids: Array = []
		for h in (_gs.get("player_groups") as Array)[0].heroes:
			before_ids.append(str(h.id))
		var dragged_c := await _mouse_drag(slots[1], slots[2])
		await process_frame
		await process_frame
		var after_slot_ids: Array[String] = _portrait_hero_ids(main)
		var after_ids: Array = []
		for h in (_gs.get("player_groups") as Array)[0].heroes:
			after_ids.append(str(h.id))
		var order_changed: bool = str(after_ids) != str(before_ids)
		var slot_ids_changed: bool = str(after_slot_ids) != str(before_slot_ids)
		var slot_ids_ok := true
		for i in range(mini(3, after_ids.size())):
			var slot_hero = slots[i].get("hero")
			if slot_hero != null and str(slot_hero.id) != str(after_ids[i]):
				slot_ids_ok = false
		if dragged_c and order_changed and slot_ids_ok:
			_ok("bug2c : rangée bas à jour après réordonnancement")
		elif dragged_c and order_changed and slot_ids_changed:
			_ok("bug2c : rangée bas à jour après réordonnancement")
		else:
			_fail(
				"bug2c : rangée bas (drag=%s order=%s slot_ids_changed=%s slot_ids=%s)"
				% [str(dragged_c), str(order_changed), str(slot_ids_changed), str(slot_ids_ok)]
			)

	drawer.call("close_drawer", false)
	await process_frame
