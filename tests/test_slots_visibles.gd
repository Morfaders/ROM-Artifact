extends SceneTree

const EXPECTED_PORTRAIT := "res://assets/portraits/pretre_vampire.png"
const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
const TEST_SAVE := "user://test_slots_visibles_save.json"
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

	_check_startup(main)
	_check_empty_group(main)
	_check_return_to_start_group(main)
	_check_four_then_five_heroes(main)
	await _check_after_restart(main)
	await _check_empty_slot_opacity(main)

	main.queue_free()
	_finish()


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _texture_source_path(texture: Texture2D) -> String:
	if texture == null:
		return ""
	if texture is AtlasTexture:
		var atlas: Texture2D = (texture as AtlasTexture).atlas
		if atlas != null:
			return atlas.resource_path
	return texture.resource_path


func _portrait_row(main: Control) -> HBoxContainer:
	return main.get_node("%PortraitRow") as HBoxContainer


func _refresh_portraits(main: Control) -> void:
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")


func _assert_all_slots_visible(main: Control, label: String) -> void:
	var row: HBoxContainer = _portrait_row(main)
	if row == null or row.get_child_count() < 5:
		_fail("%s PortraitRow has 5 slots" % label)
		return
	var all_ok := true
	for i in range(5):
		var got: bool = (row.get_child(i) as CanvasItem).visible
		if not got:
			all_ok = false
			_fail("%s slot%d visible==true (got false)" % [label, i])
	if all_ok:
		_ok("%s all 5 slots visible" % label)


func _assert_slot_texture(main: Control, index: int, expected: String, label: String) -> void:
	var row: HBoxContainer = _portrait_row(main)
	if row == null or row.get_child_count() <= index:
		_fail("%s PortraitRow slot %d" % [label, index])
		return
	var slot: Node = row.get_child(index)
	if not (slot as CanvasItem).visible:
		_fail("%s slot%d visible" % [label, index])
	else:
		_ok("%s slot%d visible" % [label, index])
	var img: TextureRect = slot.get_node("%PortraitImage") as TextureRect
	if img == null:
		_fail("%s slot%d %%PortraitImage exists" % [label, index])
		return
	var path: String = _texture_source_path(img.texture)
	if path == expected and img.visible:
		_ok("%s slot%d texture == %s" % [label, index, expected.get_file()])
	else:
		_fail(
			"%s slot%d texture == %s (got '%s' visible=%s)"
			% [label, index, expected.get_file(), path, img.visible]
		)


func _assert_empty_slot_display(slot: Node, index: int, label: String) -> bool:
	if not (slot as CanvasItem).visible:
		_fail("%s slot%d visible" % [label, index])
		return false
	if slot.get("hero") != null:
		_fail("%s slot%d hero == null (got hero)" % [label, index])
		return false
	var img: TextureRect = slot.get_node("%PortraitImage") as TextureRect
	if img == null:
		_fail("%s slot%d %%PortraitImage exists" % [label, index])
		return false
	if img.visible or img.texture != null:
		_fail(
			"%s slot%d PortraitImage hidden (visible=%s texture=%s)"
			% [label, index, img.visible, img.texture != null]
		)
		return false
	return true


func _assert_slots_empty_display(main: Control, from_index: int, label: String) -> void:
	var row: HBoxContainer = _portrait_row(main)
	if row == null or row.get_child_count() < 5:
		_fail("%s PortraitRow has 5 slots" % label)
		return
	var all_ok := true
	for i in range(from_index, 5):
		if not _assert_empty_slot_display(row.get_child(i), i, label):
			all_ok = false
	if all_ok:
		_ok("%s slots %d-4 empty display (no hero / no image)" % [label, from_index])


func _assert_start_roster(main: Control, label: String) -> void:
	_assert_slot_texture(main, 0, EXPECTED_PORTRAIT, label)
	_assert_slots_empty_display(main, 1, label)


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _check_startup(main: Control) -> void:
	_assert_all_slots_visible(main, "startup")
	_assert_start_roster(main, "startup")


func _check_empty_group(main: Control) -> void:
	_gs.call("add_group")
	var groups: Array = _gs.get("player_groups") as Array
	var empty_index: int = groups.size() - 1
	_gs.call("select_group", empty_index)
	_refresh_portraits(main)
	_assert_all_slots_visible(main, "empty group")
	_assert_slots_empty_display(main, 0, "empty group")


func _check_return_to_start_group(main: Control) -> void:
	_gs.call("select_group", 0)
	_refresh_portraits(main)
	_assert_all_slots_visible(main, "back to start group")
	_assert_start_roster(main, "back to start group")


func _check_four_then_five_heroes(main: Control) -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		_fail("active group for multi-hero")
		return
	_add_start_companions()
	var h4: Variant = GS_SCRIPT.Hero.new("hero_4", "Héros 4")
	var h5: Variant = GS_SCRIPT.Hero.new("hero_5", "Héros 5")
	group.heroes.append(h4)
	_refresh_portraits(main)
	_assert_all_slots_visible(main, "4 heroes")
	group.heroes.append(h5)
	_refresh_portraits(main)
	_assert_all_slots_visible(main, "5 heroes")


func _check_after_restart(main: Control) -> void:
	_gs.call("restart_campaign")
	await process_frame
	_refresh_portraits(main)
	await process_frame
	_assert_all_slots_visible(main, "restart")
	_assert_start_roster(main, "restart")


func _effective_alpha(node: CanvasItem) -> float:
	var a: float = node.modulate.a
	var p: Node = node.get_parent()
	while p != null:
		if p is CanvasItem:
			a *= (p as CanvasItem).modulate.a
		p = p.get_parent()
	return a


func _assert_slot_alpha(slot: CanvasItem, want: float, label: String, tol: float = 0.02) -> void:
	var got: float = _effective_alpha(slot)
	if absf(got - want) <= tol:
		_ok("%s alpha≈%.1f (got %.3f)" % [label, want, got])
	else:
		_fail("%s alpha≈%.1f (got %.3f)" % [label, want, got])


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
		if box == null or box.get_child_count() <= slot_index:
			return null
		return box.get_child(slot_index) as PanelContainer
	return null


func _find_create_row(drawer: Control) -> Control:
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return null
	for child in hero_list.get_children():
		if child.has_meta("drawer_create_row") or child.name == "CreateRow":
			return child as Control
	return null


func _slot_fill_rect(slot: Node) -> ColorRect:
	if slot == null:
		return null
	var by_unique: ColorRect = slot.get_node_or_null("%FillRect") as ColorRect
	if by_unique != null:
		return by_unique
	return slot.find_child("FillRect", true, false) as ColorRect


func _slot_case_frame(slot: Node) -> PanelContainer:
	if slot == null:
		return null
	var by_unique: PanelContainer = slot.get_node_or_null("%CaseFrame") as PanelContainer
	if by_unique != null:
		return by_unique
	return slot.find_child("CaseFrame", true, false) as PanelContainer


func _assert_color_near(got: Color, want: Color, label: String, tol: float = 0.02) -> void:
	if (
		absf(got.r - want.r) <= tol
		and absf(got.g - want.g) <= tol
		and absf(got.b - want.b) <= tol
		and absf(got.a - want.a) <= tol
	):
		_ok(label)
	else:
		_fail("%s (got %s want %s)" % [label, got, want])


func _assert_empty_slot_black(slot: Node, label: String) -> void:
	var fill: ColorRect = _slot_fill_rect(slot)
	if fill == null:
		_fail("%s FillRect exists" % label)
		return
	_assert_color_near(fill.color, Color(0.0, 0.0, 0.0, 1.0), "%s FillRect noir" % label)
	var frame: PanelContainer = _slot_case_frame(slot)
	if frame == null:
		_fail("%s CaseFrame exists" % label)
		return
	var style: StyleBoxFlat = frame.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		_fail("%s CaseFrame StyleBoxFlat" % label)
		return
	_assert_color_near(style.bg_color, Color(0.0, 0.0, 0.0, 1.0), "%s CaseFrame bg noir" % label)


func _assert_occupied_slot_not_forced_black(slot: Node, label: String) -> void:
	var frame: PanelContainer = _slot_case_frame(slot)
	if frame == null:
		_fail("%s CaseFrame exists" % label)
		return
	var style: StyleBoxFlat = frame.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		_fail("%s CaseFrame StyleBoxFlat" % label)
		return
	## Occupée : fond CaseFrame d'origine (gris), pas le noir forcé des vides.
	_assert_color_near(
		style.bg_color, Color(0.1, 0.11, 0.13, 1.0), "%s CaseFrame bg d'origine" % label
	)


func _assert_empty_and_occupied_colors(row: HBoxContainer, drawer: Control, inactive: int) -> void:
	var empty_bottom: Node = null
	var occ_bottom: Node = null
	for i in range(row.get_child_count()):
		var s: Node = row.get_child(i)
		if s.get("hero") == null:
			if empty_bottom == null:
				empty_bottom = s
		elif occ_bottom == null:
			occ_bottom = s
	if empty_bottom != null:
		_assert_empty_slot_black(empty_bottom, "open bottom empty")
	else:
		_fail("open bottom empty for color check")
	if occ_bottom != null:
		_assert_occupied_slot_not_forced_black(occ_bottom, "open bottom occupied")
	else:
		_fail("open bottom occupied for color check")

	if inactive >= 0:
		var empty_drawer: Node = null
		var occ_drawer: Node = null
		for i in range(5):
			var dslot: PanelContainer = _find_drawer_slot(drawer, inactive, i)
			if dslot == null:
				continue
			if dslot.get("hero") == null:
				if empty_drawer == null:
					empty_drawer = dslot
			elif occ_drawer == null:
				occ_drawer = dslot
		if empty_drawer != null:
			_assert_empty_slot_black(empty_drawer, "open drawer empty")
		else:
			_fail("open drawer empty for color check")
		if occ_drawer != null:
			_assert_occupied_slot_not_forced_black(occ_drawer, "open drawer occupied")
		else:
			_fail("open drawer occupied for color check")

	var create_row: Control = _find_create_row(drawer)
	if create_row == null:
		_fail("CreateRow présent pour couleurs")
		return
	var cr_style: StyleBoxFlat = create_row.get_theme_stylebox("panel") as StyleBoxFlat
	if cr_style == null:
		_fail("CreateRow StyleBoxFlat")
		return
	_assert_color_near(
		cr_style.bg_color, Color(0.0, 0.0, 0.0, 0.2), "CreateRow bg noir alpha≈0.2"
	)
	if absf(cr_style.border_color.a - 0.2) <= 0.02:
		_ok("CreateRow bordure alpha≈0.2")
	else:
		_fail("CreateRow bordure alpha≈0.2 (got %.3f)" % cr_style.border_color.a)
	var plus: Label = create_row.get_node_or_null("PlusLabel") as Label
	if plus == null:
		_fail("CreateRow PlusLabel exists")
		return
	if plus.visible and absf(plus.modulate.a - 1.0) <= 0.02 and absf(create_row.modulate.a - 1.0) <= 0.02:
		_ok("CreateRow PlusLabel lisible (visible, modulate.a≈1)")
	else:
		_fail(
			"CreateRow PlusLabel lisible (visible=%s plus.a=%.3f row.a=%.3f)"
			% [plus.visible, plus.modulate.a, create_row.modulate.a]
		)


func _check_empty_slot_opacity(main: Control) -> void:
	_gs.call("restart_campaign")
	await process_frame
	_refresh_portraits(main)
	await process_frame

	var row: HBoxContainer = _portrait_row(main)
	var drawer: Control = main.get_node_or_null("%GroupDrawer") as Control
	if row == null or row.get_child_count() < 5 or drawer == null:
		_fail("opacity setup: PortraitRow + GroupDrawer")
		return
	_ok("opacity setup: PortraitRow + GroupDrawer")

	## 1) Tiroir fermé au démarrage : 1 occupée alpha 1, vides alpha 0.
	if drawer.has_method("is_open") and bool(drawer.call("is_open")):
		drawer.call("close_drawer", false)
		await process_frame
		_refresh_portraits(main)
	_assert_slot_alpha(row.get_child(0) as CanvasItem, 1.0, "closed occupied[0]")
	for i in range(1, 5):
		_assert_slot_alpha(row.get_child(i) as CanvasItem, 0.0, "closed empty[%d]" % i)
		## Nœud toujours visible (emplacement / drop) ; seule l'alpha change.
		if (row.get_child(i) as CanvasItem).visible:
			_ok("closed empty[%d] node.visible==true" % i)
		else:
			_fail("closed empty[%d] node.visible==true" % i)

	## Tailles / positions conservées (emplacement 96x96).
	var sizes_ok := true
	for i in range(5):
		var slot: Control = row.get_child(i) as Control
		if slot.size.x < 90.0 or slot.size.y < 90.0:
			sizes_ok = false
	if sizes_ok:
		_ok("closed: all slots keep size (>=90)")
	else:
		_fail("closed: all slots keep size (>=90)")

	## Préparer un 2e groupe colocated pour avoir des cases vides dans le tiroir.
	_add_start_companions()
	_refresh_portraits(main)
	await process_frame
	_gs.set("allow_new_group_from_leader", true)
	var groups_before: Array = _gs.get("player_groups") as Array
	var g0: Variant = groups_before[0]
	if g0.heroes.size() >= 2:
		var moved: Variant = g0.heroes[1]
		_gs.call("create_group_from_hero", 0, moved.id)
	await process_frame
	_gs.call("select_group", 0)
	_refresh_portraits(main)
	await process_frame

	## 2) Tiroir ouvert : vides bas + tiroir à 0.2 ; occupées à 1.0.
	drawer.call("open_drawer", false)
	await process_frame
	if drawer.has_method("_refresh"):
		drawer.call("_refresh")
	await process_frame
	_refresh_portraits(main)
	await process_frame

	for i in range(5):
		var slot_b: CanvasItem = row.get_child(i) as CanvasItem
		if slot_b.get("hero") != null:
			_assert_slot_alpha(slot_b, 1.0, "open bottom occupied[%d]" % i)
		else:
			_assert_slot_alpha(slot_b, 0.2, "open bottom empty[%d]" % i)

	var groups_now: Array = _gs.get("player_groups") as Array
	var inactive: int = 1 if groups_now.size() > 1 else -1
	if inactive >= 0:
		var any_drawer_empty := false
		var any_drawer_occ := false
		for i in range(5):
			var dslot: PanelContainer = _find_drawer_slot(drawer, inactive, i)
			if dslot == null:
				continue
			if dslot.get("hero") == null:
				any_drawer_empty = true
				_assert_slot_alpha(dslot, 0.2, "open drawer empty[%d]" % i)
			else:
				any_drawer_occ = true
				_assert_slot_alpha(dslot, 1.0, "open drawer occupied[%d]" % i)
		if any_drawer_empty:
			_ok("drawer had empty slots to check")
		else:
			_fail("drawer had empty slots to check")
		if any_drawer_occ:
			_ok("drawer had occupied slots to check")
		else:
			_fail("drawer had occupied slots to check")

	## Couleurs : cases vides noires ; occupées gardent le fond d'origine ; CreateRow noir 20 %.
	_assert_empty_and_occupied_colors(row, drawer, inactive)

	## 4) Case vide du bas reste droppable (transfert valide) + taille conservée.
	var empty_bottom: Control = null
	for i in range(5):
		var s: Control = row.get_child(i) as Control
		if s.get("hero") == null:
			empty_bottom = s
			break
	if empty_bottom != null and empty_bottom.has_method("_can_drop_data") and inactive >= 0:
		var src_groups: Array = _gs.get("player_groups") as Array
		var src_group: Variant = src_groups[inactive]
		if src_group.heroes.size() > 0:
			var src_hero: Variant = src_group.heroes[0]
			var drag: Dictionary = {"group_index": inactive, "hero_id": src_hero.id}
			var can: bool = bool(empty_bottom.call("_can_drop_data", Vector2.ZERO, drag))
			if can:
				_ok("open empty bottom still droppable")
			else:
				_fail("open empty bottom still droppable")
		var size_ok: bool = empty_bottom.size.x >= 90.0 and empty_bottom.size.y >= 90.0
		if size_ok:
			_ok("open empty bottom keeps size")
		else:
			_fail("open empty bottom keeps size")
	else:
		_fail("open empty bottom droppable setup")

	## 3) Refermeture : cases vides du bas → alpha 0.
	drawer.call("close_drawer", false)
	await process_frame
	_refresh_portraits(main)
	await process_frame
	for i in range(5):
		var slot_c: CanvasItem = row.get_child(i) as CanvasItem
		if slot_c.get("hero") == null:
			_assert_slot_alpha(slot_c, 0.0, "reclosed empty[%d]" % i)
		else:
			_assert_slot_alpha(slot_c, 1.0, "reclosed occupied[%d]" % i)

	## 5) Groupe vide (toutes cases vides) : alpha cohérent avec l'état du tiroir.
	_gs.call("add_group")
	var all_groups: Array = _gs.get("player_groups") as Array
	var empty_gi: int = all_groups.size() - 1
	_gs.call("select_group", empty_gi)
	_refresh_portraits(main)
	await process_frame
	for i in range(5):
		_assert_slot_alpha(row.get_child(i) as CanvasItem, 0.0, "empty-group closed[%d]" % i)
	drawer.call("open_drawer", false)
	await process_frame
	_refresh_portraits(main)
	await process_frame
	for i in range(5):
		_assert_slot_alpha(row.get_child(i) as CanvasItem, 0.2, "empty-group open[%d]" % i)
	drawer.call("close_drawer", false)
	await process_frame
	_refresh_portraits(main)
