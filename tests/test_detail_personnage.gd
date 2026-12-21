extends SceneTree

const WINDOW_SIZE := Vector2i(1280, 720)
const StatDescriptions := preload("res://scripts/ui/stat_descriptions.gd")
const ChurchDeckScript := preload("res://scripts/cards/church_deck.gd")

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _temp_save: String = ""
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _detail_script: GDScript = null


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

	_temp_save = "user://test_detail_personnage_save.json"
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

	var detail: Control = main.get_node_or_null("%CharacterDetailPanel") as Control
	if detail == null:
		_fail("%CharacterDetailPanel exists")
		main.queue_free()
		_finish()
		return
	_ok("%CharacterDetailPanel exists")

	var drawer: Control = main.get_node_or_null("%GroupDrawer") as Control
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if portrait_row == null or portrait_row.get_child_count() < 5:
		_fail("%PortraitRow has 5 slots")
		main.queue_free()
		_finish()
		return
	_ok("%PortraitRow has 5 slots")

	_detail_script = detail.get_script() as GDScript
	_check_croyance_tier_function()
	_check_shared_six_tier_palette()

	await _check_hidden_at_start(detail)
	await _check_open_on_click(main, detail, portrait_row)
	await _check_vertical_portrait_card(detail)
	await _check_rm133_sheet_fit(main, detail)
	await _check_stat_icons(detail)
	await _check_no_roster_toolbar(detail)
	await _check_loyalty_default(detail)
	await _check_rm129_axis_sliders(detail)
	await _check_rm139_energy_slider(detail)
	await _check_relation_label_colors(detail, portrait_row)
	await _check_derived_stats_refresh(detail, portrait_row)
	_add_start_companions()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await _check_switch_hero(main, detail, portrait_row)
	await _check_close_paths(main, detail, portrait_row)
	await _check_empty_slot_no_open(main, detail, portrait_row)
	await _check_drag_does_not_open(main, detail, portrait_row)
	await _check_drag_reorder_closed_and_open(main, detail, portrait_row)
	await _check_drawer_click(main, detail, drawer)
	await _check_stat_value_display(main, detail, portrait_row)
	await _check_croyance_and_relations_values(main, detail, portrait_row)
	await _check_relations_sorted_by_value(detail, portrait_row)
	await _check_currencies_and_tabs(detail)
	await _check_personality_and_class_tab_icon(detail, portrait_row)
	await _check_passive_traits_zones(detail)
	await _check_hover_detail_popup(detail)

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


func _color_channels_approx(got: Color, want: Color, eps: float = 0.01) -> bool:
	## Tolérance large : Color("#rrggbb") ≠ littéraux float arrondis du panneau.
	return (
		absf(got.r - want.r) <= eps
		and absf(got.g - want.g) <= eps
		and absf(got.b - want.b) <= eps
		and absf(got.a - want.a) <= eps
	)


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


func _is_detail_open(detail: Control) -> bool:
	if detail.has_method("is_open"):
		return bool(detail.call("is_open"))
	return detail.visible


func _current_hero(detail: Control) -> GameState.Hero:
	if detail.has_method("current_hero"):
		return detail.call("current_hero") as GameState.Hero
	return null


func _find_label(root_node: Node, name: String) -> Label:
	return root_node.find_child(name, true, false) as Label


func _find_texture(root_node: Node, name: String) -> TextureRect:
	return root_node.find_child(name, true, false) as TextureRect


func _collect_labels(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append(node)
	for child in node.get_children():
		out.append_array(_collect_labels(child))
	return out


func _count_named(node: Node, node_name: String) -> int:
	var n := 0
	if node.name == node_name:
		n += 1
	for child in node.get_children():
		n += _count_named(child, node_name)
	return n


func _popup_nodes(detail: Control) -> Dictionary:
	var popup: Control = detail.find_child("HoverDetailPopup", true, false) as Control
	var title: Label = null
	var body: Label = null
	var total: Label = null
	var final_total: Control = null
	var desc: Label = null
	var stat_block: Control = null
	if popup != null:
		title = popup.find_child("HoverDetailTitle", true, false) as Label
		body = popup.find_child("HoverDetailBody", true, false) as Label
		total = popup.find_child("StatTotal", true, false) as Label
		final_total = popup.find_child("StatFinalTotal", true, false) as Control
		desc = popup.find_child("StatDescription", true, false) as Label
		stat_block = popup.find_child("StatBlock", true, false) as Control
	return {
		"popup": popup,
		"title": title,
		"body": body,
		"total": total,
		"final_total": final_total,
		"desc": desc,
		"stat_block": stat_block,
	}


func _active_heroes() -> Array:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return []
	return (group as GameState.PlayerGroup).heroes


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _tier(value: Variant) -> String:
	if _detail_script == null:
		return ""
	return str(_detail_script.call("croyance_tier", value))


func _tier_label(tier: String) -> String:
	if _detail_script == null:
		return ""
	return str(_detail_script.call("croyance_tier_label", tier))


func _tier_color(tier: String) -> Color:
	if _detail_script == null:
		return Color()
	return _detail_script.call("croyance_tier_color", tier) as Color


func _hover_value_text(row: Control) -> String:
	## RM-133d : valeur uniquement via survol du slider (plus de SideValue).
	var axis: Control = _axis_of(row)
	if axis == null or not axis.has_method("hover_value_text"):
		return ""
	return str(axis.call("hover_value_text"))


func _axis_of(row: Control) -> Control:
	if row == null:
		return null
	return row.get_node_or_null("AxisSlider") as Control


func _pill_has_no_value_label(row: Control) -> bool:
	var axis: Control = _axis_of(row)
	if axis == null:
		return false
	var pill: Control = axis.get_node_or_null("Pill") as Control
	if pill == null:
		return false
	return pill.find_child("PillValue", true, false) == null and pill.find_child("Label", true, false) == null


func _pill_center_ratio(row: Control) -> float:
	var axis: Control = _axis_of(row)
	if axis == null or not axis.has_method("useful_range") or not axis.has_method("pill_center_x"):
		return -1.0
	var rng: Vector2 = axis.call("useful_range") as Vector2
	var span: float = rng.y - rng.x
	if span <= 0.001:
		return -1.0
	var cx: float = float(axis.call("pill_center_x"))
	return clampf((cx - rng.x) / span, 0.0, 1.0)


func _check_croyance_tier_function() -> void:
	if _tier(null) == "neutre":
		_ok("croyance_tier(null) = neutre")
	else:
		_fail("croyance_tier(null) = neutre")
	## Bornes inclusives + libellés / couleurs (RM-129).
	var cases: Array[Dictionary] = [
		{"v": 80, "tier": "haut", "label": "High", "color": Color("#c9a227")},
		{"v": 79, "tier": "amical", "label": "Friendly", "color": Color("#5cba7e")},
		{"v": 40, "tier": "amical", "label": "Friendly", "color": Color("#5cba7e")},
		{"v": 39, "tier": "neutre", "label": "Neutral", "color": Color("#4a8ec4")},
		{"v": 0, "tier": "neutre", "label": "Neutral", "color": Color("#4a8ec4")},
		{"v": -1, "tier": "bas", "label": "Low", "color": Color("#e07a2a")},
		{"v": -40, "tier": "bas", "label": "Low", "color": Color("#e07a2a")},
		{"v": -41, "tier": "tres_bas", "label": "Very low", "color": Color("#d0503c")},
		{"v": -80, "tier": "tres_bas", "label": "Very low", "color": Color("#d0503c")},
		{"v": -81, "tier": "menace", "label": "Threat", "color": Color("#0c0e12")},
		{"v": 85, "tier": "haut", "label": "High", "color": Color("#c9a227")},
		{"v": 50, "tier": "amical", "label": "Friendly", "color": Color("#5cba7e")},
		{"v": 45, "tier": "amical", "label": "Friendly", "color": Color("#5cba7e")},
		{"v": -20, "tier": "bas", "label": "Low", "color": Color("#e07a2a")},
		{"v": -50, "tier": "tres_bas", "label": "Very low", "color": Color("#d0503c")},
		{"v": -60, "tier": "tres_bas", "label": "Very low", "color": Color("#d0503c")},
		{"v": -90, "tier": "menace", "label": "Threat", "color": Color("#0c0e12")},
		{"v": -85, "tier": "menace", "label": "Threat", "color": Color("#0c0e12")},
	]
	for case in cases:
		var v: int = int(case["v"])
		var want_tier: String = str(case["tier"])
		var want_label: String = str(case["label"])
		var want_color: Color = case["color"] as Color
		var got_tier: String = _tier(v)
		var got_label: String = _tier_label(got_tier)
		var got_color: Color = _tier_color(got_tier)
		if got_tier == want_tier and got_label == want_label and _color_channels_approx(got_color, want_color):
			_ok("croyance borne %s → %s / %s" % [v, want_tier, want_label])
		else:
			_fail(
				"croyance borne %s → %s / %s (got %s / %s / %s)"
				% [v, want_tier, want_label, got_tier, got_label, got_color]
			)
	## Libellé Menace lisible (#c8c8d0).
	var menace_lbl: Color = Color("#c8c8d0")
	var const_menace: Variant = _detail_script.get_script_constant_map().get("COLOR_MENACE_LABEL", null)
	if const_menace is Color and _color_channels_approx(const_menace as Color, menace_lbl):
		_ok("COLOR_MENACE_LABEL = #c8c8d0")
	else:
		_fail("COLOR_MENACE_LABEL = #c8c8d0 (got %s)" % str(const_menace))


func _check_shared_six_tier_palette() -> void:
	## Même échelle Croyance / Relations (exemples + bornes).
	var cases: Array[Dictionary] = [
		{"v": 0, "tier": "neutre", "color": Color("#4a8ec4")},
		{"v": 50, "tier": "amical", "color": Color("#5cba7e")},
		{"v": 85, "tier": "haut", "color": Color("#c9a227")},
		{"v": -20, "tier": "bas", "color": Color("#e07a2a")},
		{"v": -60, "tier": "tres_bas", "color": Color("#d0503c")},
		{"v": -90, "tier": "menace", "color": Color("#0c0e12")},
		{"v": 80, "tier": "haut", "color": Color("#c9a227")},
		{"v": 40, "tier": "amical", "color": Color("#5cba7e")},
		{"v": 39, "tier": "neutre", "color": Color("#4a8ec4")},
		{"v": -1, "tier": "bas", "color": Color("#e07a2a")},
		{"v": -40, "tier": "bas", "color": Color("#e07a2a")},
		{"v": -41, "tier": "tres_bas", "color": Color("#d0503c")},
		{"v": -80, "tier": "tres_bas", "color": Color("#d0503c")},
		{"v": -81, "tier": "menace", "color": Color("#0c0e12")},
	]
	for case in cases:
		var v: int = int(case["v"])
		var want_tier: String = str(case["tier"])
		var want: Color = case["color"] as Color
		var got_tier: String = _tier(v)
		var got: Color = _tier_color(got_tier)
		if got_tier == want_tier and _color_channels_approx(got, want):
			_ok("palette 6 paliers %s → %s" % [v, want_tier])
		else:
			_fail(
				"palette 6 paliers %s → %s (got %s / %s want %s)"
				% [v, want_tier, got_tier, got, want]
			)
	## relation_status_color retiré : plus de 4-statuts Hostile/En garde.
	if _detail_script != null and not _detail_script.has_method("relation_status_color"):
		_ok("relation_status_color retiré (échelle Croyance)")
	else:
		_fail("relation_status_color retiré (échelle Croyance)")


func _check_hidden_at_start(detail: Control) -> void:
	if not detail.visible and not _is_detail_open(detail):
		_ok("fiche cachée au départ")
	else:
		_fail("fiche cachée au départ")


func _check_open_on_click(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	var slot0: Control = portrait_row.get_child(0) as Control
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("groupe actif a des héros")
		return
	var hero0: GameState.Hero = heroes[0] as GameState.Hero
	await _mouse_click(slot0)
	if not _is_detail_open(detail):
		_fail("clic portrait 0 ouvre la fiche")
		return
	_ok("clic portrait 0 ouvre la fiche")

	var cur: GameState.Hero = _current_hero(detail)
	if cur != null and cur.id == hero0.id:
		_ok("fiche ouverte sur héros 0")
	else:
		_fail("fiche ouverte sur héros 0")

	var name_lbl: Label = _find_label(detail, "HeroNameLabel")
	if name_lbl != null and name_lbl.text == hero0.name:
		_ok("nom affiché (%s)" % hero0.name)
	else:
		_fail("nom affiché")

	var portrait: TextureRect = _find_texture(detail, "PortraitImage")
	if portrait != null and portrait.texture != null:
		_ok("portrait texture non nulle")
	else:
		_fail("portrait texture non nulle")

	var hp_lbl: Label = detail.find_child("HpRow", true, false).find_child("ValueLabel", true, false) as Label
	var want_hp: String = "%d / %d" % [int(hero0.hp), int(hero0.max_hp)]
	if hp_lbl != null and hp_lbl.text == want_hp and want_hp == "90 / 90":
		_ok("PV 90 / 90 (mdps)")
	else:
		_fail("PV 90 / 90 (got %s want %s)" % [hp_lbl.text if hp_lbl else "null", want_hp])

	var st_lbl: Label = detail.find_child("StaminaRow", true, false).find_child("ValueLabel", true, false) as Label
	if st_lbl != null and st_lbl.text.find("/") >= 0:
		_ok("Endurance affichée")
	else:
		_fail("Endurance affichée")

	var hp_bar: ProgressBar = detail.find_child("HpRow", true, false).find_child("Bar", true, false) as ProgressBar
	var st_bar: ProgressBar = detail.find_child("StaminaRow", true, false).find_child("Bar", true, false) as ProgressBar
	if hp_bar != null and st_bar != null:
		_ok("barres PV/endurance présentes")
	else:
		_fail("barres PV/endurance présentes")

	## Ordre exact grille 2 colonnes (ligne par ligne) : Vitalité|Dextérité, …
	var expected_labels: Array[String] = [
		"Vitality", "Dexterity", "Strength", "Magic", "Intelligence", "Charisma",
		"Armor", "Shield", "Aggro", "Initiative", "Food", "Cargo"
	]
	## Héros de départ mdps niv1 : V=30 → nourriture −3, cargo 36 (Prop. 2).
	var expected_values: Dictionary = {
		"Vitality": "30",
		"Dexterity": "30",
		"Strength": "30",
		"Magic": "0",
		"Intelligence": "20",
		"Charisma": "10",
		"Armor": "0",
		"Shield": "0",
		"Aggro": "240",
		"Initiative": "60",
		"Food": "-3",
		"Cargo": "36",
	}
	var grid: Node = detail.find_child("StatsGrid", true, false)
	var stats_ok := true
	var order_ok := true
	if grid == null or grid.get_child_count() != expected_labels.size():
		stats_ok = false
		order_ok = false
	else:
		for i in range(expected_labels.size()):
			var child: Node = grid.get_child(i)
			var sl: Label = child.find_child("StatLabel", true, false) as Label
			var sv: Label = child.find_child("StatValue", true, false) as Label
			var label_text: String = expected_labels[i]
			if sl == null or sl.text != label_text:
				order_ok = false
				stats_ok = false
				continue
			var want: String = str(expected_values.get(label_text, ""))
			if sv == null or sv.text != want:
				stats_ok = false
	if order_ok:
		_ok("ordre exact 12 stats (6×2)")
	else:
		_fail("ordre exact 12 stats (6×2)")
	if stats_ok:
		_ok("12 stats mdps départ affichées")
	else:
		_fail("12 stats mdps départ affichées")

	var items_ok := true
	for i in range(3):
		var cell: Node = detail.find_child("ItemSlot%d" % i, true, false)
		if cell == null:
			items_ok = false
			break
		if cell.find_child("ItemLabel", true, false) != null:
			items_ok = false
			break
		if cell.find_child("ItemEffectLabel", true, false) != null:
			items_ok = false
			break
		var any_label := false
		for child in _collect_labels(cell):
			if (child as CanvasItem).visible:
				any_label = true
				break
		var icon: TextureRect = cell.find_child("ItemIcon", true, false) as TextureRect
		if any_label or icon == null or icon.visible:
			items_ok = false
	if items_ok:
		_ok("3 cases items vides (image seule, sans label)")
	else:
		_fail("3 cases items vides (image seule, sans label)")

	var pers: Label = _find_label(detail, "PersonalityLabel")
	var pers_icon: TextureRect = detail.find_child("PersonalityIcon", true, false) as TextureRect
	var pacifiste_path := "res://assets/icons/personalities/pacifiste.png"
	var pacifiste_tex: Texture2D = load(pacifiste_path) as Texture2D if ResourceLoader.exists(pacifiste_path) else null
	if (
		pers != null
		and pers.text == "Pacifist"
		and pers_icon != null
		and pers_icon.visible
		and pers_icon.texture != null
		and pacifiste_tex != null
		and pers_icon.texture == pacifiste_tex
	):
		_ok("personnalité Pacifiste + icône")
	else:
		_fail("personnalité Pacifiste + icône")


func _check_vertical_portrait_card(detail: Control) -> void:
	var portrait: TextureRect = _find_texture(detail, "PortraitImage")
	if portrait == null or portrait.texture == null:
		_fail("carte portrait texture")
		return
	if portrait.texture is AtlasTexture:
		_fail("carte n'utilise pas AtlasTexture")
		return
	_ok("carte n'utilise pas AtlasTexture")
	var tex: Texture2D = portrait.texture
	var sz: Vector2 = tex.get_size()
	if sz.x == 400.0 and sz.y == 600.0:
		_ok("carte texture 400×600")
	else:
		_fail("carte texture 400×600 (got %sx%s)" % [sz.x, sz.y])
	if sz.y > sz.x:
		_ok("carte ratio vertical (h > w)")
	else:
		_fail("carte ratio vertical (h > w)")


func _check_rm133_sheet_fit(main: Control, detail: Control) -> void:
	## RM133 : plus de bande vide sous les cases ; cadre un peu plus bas, sans chevauchement HUD.
	if not _is_detail_open(detail):
		var hero: Variant = _gs.get("player_hero")
		detail.call("open_hero", hero)
	for _i in range(8):
		await process_frame

	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var items: Control = detail.find_child("ItemSlotsRow", true, false) as Control
	var hero_card: Control = detail.find_child("HeroCard", true, false) as Control
	var passives: Control = detail.find_child("PassiveTraitsSection", true, false) as Control
	var portrait_line: Control = main.get_node_or_null("%PortraitLine") as Control
	if sheet == null or items == null:
		_fail("RM133 : SheetPanel / ItemSlotsRow")
		return

	var sr: Rect2 = sheet.get_global_rect()
	var style: StyleBox = sheet.get_theme_stylebox("panel")
	var margin_bottom := 16.0
	if style is StyleBoxFlat:
		margin_bottom = (style as StyleBoxFlat).content_margin_bottom
	var inner_bottom: float = sr.position.y + sr.size.y - margin_bottom

	var items_bottom: float = items.get_global_rect().position.y + items.get_global_rect().size.y
	var content_bottom: float = items_bottom
	if passives != null and passives.visible:
		var pb: float = passives.get_global_rect().position.y + passives.get_global_rect().size.y
		content_bottom = maxf(content_bottom, pb)
	var bottom_gap: float = inner_bottom - content_bottom
	if bottom_gap >= -1.0 and bottom_gap <= 24.0:
		_ok("RM133 : marge bas contenu→cadre ≤24 px (%.1f)" % bottom_gap)
	else:
		_fail("RM133 : marge bas contenu→cadre ≤24 px (%.1f)" % bottom_gap)

	## Cases toujours carrées ; portrait 240×360 inchangé.
	var square_ok := true
	for i in range(3):
		var cell: Control = detail.find_child("ItemSlot%d" % i, true, false) as Control
		if cell == null or absf(cell.size.x - cell.size.y) > 1.0:
			square_ok = false
			break
	if square_ok:
		_ok("RM133 : ItemSlot0..2 carrés")
	else:
		_fail("RM133 : ItemSlot0..2 carrés")

	if (
		hero_card != null
		and absf(hero_card.custom_minimum_size.x - 240.0) < 0.5
		and absf(hero_card.custom_minimum_size.y - 360.0) < 0.5
	):
		_ok("RM133 : HeroCard 240×360 inchangé")
	else:
		_fail("RM133 : HeroCard 240×360 inchangé")

	var sheet_bottom: float = sr.position.y + sr.size.y
	var clear_ok := true
	var min_clear: float = 9999.0
	if portrait_line != null:
		var gap_pl: float = portrait_line.get_global_rect().position.y - sheet_bottom
		min_clear = minf(min_clear, gap_pl)
		if gap_pl < 6.0:
			clear_ok = false
	var portrait_row: Node = main.get_node_or_null("%PortraitRow")
	if portrait_row != null:
		for slot in portrait_row.get_children():
			if not (slot is Node):
				continue
			var tri: Control = (slot as Node).get_node_or_null("BonusReadyTriangle") as Control
			if tri == null or not tri.visible:
				continue
			var gap_b: float = tri.get_global_rect().position.y - sheet_bottom
			min_clear = minf(min_clear, gap_b)
			if gap_b < 6.0:
				clear_ok = false
	## Panneau redescendu : top > marge minimale seule (plus collé en haut qu'avant RM133).
	var lowered: bool = sr.position.y >= 16.0
	if clear_ok and lowered:
		_ok("RM133 : cadre bas sans chevauchement HUD (clear=%.1f top=%.1f)" % [min_clear, sr.position.y])
	else:
		_fail(
			"RM133 : cadre bas sans chevauchement (clear=%.1f top=%.1f ok=%s)"
			% [min_clear, sr.position.y, clear_ok]
		)


func _check_stat_icons(detail: Control) -> void:
	var keys: Array[String] = [
		"vitalite", "dexterite", "force", "magie", "intelligence", "charisme",
		"armure", "bouclier", "aggro", "initiative", "nourriture", "cargo"
	]
	var ok := true
	for key in keys:
		var icon: TextureRect = detail.find_child("StatIcon_%s" % key, true, false) as TextureRect
		if icon == null or icon.texture == null or not icon.visible:
			ok = false
			break
	if ok:
		_ok("12 StatIcon_* visibles texture non nulle")
	else:
		_fail("12 StatIcon_* visibles texture non nulle")

	var nourriture_icon: TextureRect = detail.find_child("StatIcon_nourriture", true, false) as TextureRect
	var expected_path := "res://assets/cards/icon_food_white.png"
	if (
		nourriture_icon != null
		and nourriture_icon.texture != null
		and nourriture_icon.texture.resource_path == expected_path
	):
		_ok("StatIcon_nourriture = icon_food_white.png")
	else:
		_fail("StatIcon_nourriture = icon_food_white.png")


func _check_no_roster_toolbar(detail: Control) -> void:
	var thumbs: Node = detail.find_child("ThumbnailsRow", true, false)
	if thumbs == null:
		_ok("bande vignettes absente")
	else:
		_fail("bande vignettes absente")

	var toolbar: Node = detail.find_child("Toolbar", true, false)
	var spacer: Node = detail.find_child("ToolbarSpacer", true, false)
	if toolbar == null and spacer == null:
		_ok("Toolbar absente")
	else:
		_fail("Toolbar absente")

	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var sheet_vbox: Control = detail.find_child("SheetVBox", true, false) as Control
	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	if close_btn == null or close_btn.text != "×":
		_fail("bouton × présent")
		return
	_ok("bouton × présent")

	var under_vbox := false
	var walk: Node = close_btn.get_parent()
	while walk != null:
		if walk == sheet_vbox:
			under_vbox = true
			break
		if walk == detail:
			break
		walk = walk.get_parent()
	if not under_vbox:
		_ok("CloseButton hors SheetVBox (overlay)")
	else:
		_fail("CloseButton hors SheetVBox (overlay)")

	if sheet == null or sheet_vbox == null:
		_fail("SheetPanel / SheetVBox présents")
		return

	await process_frame
	await process_frame

	var sheet_rect: Rect2 = sheet.get_global_rect()
	var btn_rect: Rect2 = close_btn.get_global_rect()
	var sheet_right := sheet_rect.position.x + sheet_rect.size.x
	var dist_right: float = sheet_right - (btn_rect.position.x + btn_rect.size.x)
	var dist_top: float = btn_rect.position.y - sheet_rect.position.y
	## Coin supérieur droit : proche du bord haut et du bord droit (sous content_margin).
	if dist_right >= 0.0 and dist_right <= 24.0 and dist_top >= 0.0 and dist_top <= 24.0:
		_ok("CloseButton coin supérieur droit")
	else:
		_fail(
			"CloseButton coin supérieur droit (dist_right=%.1f dist_top=%.1f)"
			% [dist_right, dist_top]
		)

	var currency_row: Control = detail.find_child("CurrencyRow", true, false) as Control
	var card_col: Control = detail.find_child("CardColumn", true, false) as Control
	if currency_row == null or card_col == null:
		_fail("CurrencyRow / CardColumn présents (pas de bande vide)")
	else:
		var style: StyleBox = sheet.get_theme_stylebox("panel")
		var margin_top := 14.0
		if style is StyleBoxFlat:
			margin_top = (style as StyleBoxFlat).content_margin_top
		## Carte et monnaies démarrent en haut du panneau (colonne droite, pas au-dessus de la carte).
		var card_top_gap: float = card_col.get_global_rect().position.y - sheet_rect.position.y
		var cur_top_gap: float = currency_row.get_global_rect().position.y - sheet_rect.position.y
		if absf(card_top_gap - margin_top) <= 4.0 and absf(cur_top_gap - margin_top) <= 4.0:
			_ok("pas de bande vide sous le haut du panneau")
		else:
			_fail(
				"pas de bande vide sous le haut du panneau (card_gap=%.1f cur_gap=%.1f margin_top=%.1f)"
				% [card_top_gap, cur_top_gap, margin_top]
			)

	var croy_title: Label = detail.find_child("CroyanceTitle", true, false) as Label
	if croy_title == null:
		_fail("CloseButton ne chevauche pas Croyance")
	else:
		var title_rect: Rect2 = croy_title.get_global_rect()
		if not btn_rect.intersects(title_rect):
			_ok("CloseButton ne chevauche pas Croyance")
		else:
			_fail("CloseButton ne chevauche pas Croyance")


func _check_loyalty_default(detail: Control) -> void:
	for _i in range(4):
		await process_frame
	var grid: Control = detail.find_child("StatsGrid", true, false) as Control
	var croy: Control = detail.find_child("CroyanceSection", true, false) as Control
	if croy == null:
		_fail("CroyanceSection présent")
		return
	_ok("CroyanceSection présent")
	if grid != null and croy.get_global_rect().position.x > grid.get_global_rect().position.x:
		_ok("CroyanceSection à droite de StatsGrid")
	else:
		_fail("CroyanceSection à droite de StatsGrid")
	var title: Label = croy.find_child("CroyanceTitle", true, false) as Label
	if title != null and title.text == "Belief":
		_ok("titre Croyance")
	else:
		_fail("titre Croyance")

	var gauge: Control = detail.find_child("CroyanceGauge", true, false) as Control
	if gauge == null:
		_fail("CroyanceGauge présent")
		return
	var tier_lbl: Label = gauge.get_node_or_null("TierLabel") as Label
	var hover_v: String = _hover_value_text(gauge)
	var axis: Control = _axis_of(gauge)
	var ratio: float = _pill_center_ratio(gauge)
	## Départ web : croyance INTEGER DEFAULT 0 → Neutre / 0 / pastille au centre.
	if (
		tier_lbl != null
		and tier_lbl.text == "Neutral"
		and hover_v == "0"
		and axis != null
		and bool(axis.get("show_axis"))
		and is_equal_approx(ratio, 0.5)
		and gauge.get_node_or_null("ValueLabel") == null
		and gauge.get_node_or_null("SideValue") == null
	):
		_ok("croyance 0 → Neutre / 0 / pastille centre")
	else:
		_fail(
			"croyance 0 → Neutre / 0 / pastille centre (got %s / %s / ratio=%s)"
			% [
				tier_lbl.text if tier_lbl else "null",
				hover_v,
				ratio,
			]
		)

	var rel: Control = detail.find_child("RelationsSection", true, false) as Control
	if rel == null:
		_fail("RelationsSection présent")
		return
	_ok("RelationsSection présent")
	var empty: Label = rel.find_child("RelationsEmpty", true, false) as Label
	var rel_list: Node = rel.find_child("RelationsList", true, false)
	var found_humains := false
	if rel_list != null:
		for child in rel_list.get_children():
			var tl: Label = child.get_node_or_null("TierLabel") as Label
			if tl != null and tl.text == "TEST_Humans" and _hover_value_text(child as Control) == "50":
				found_humains = true
				break
	if found_humains and (empty == null or not empty.visible):
		_ok("relations départ TEST_Humains=50")
	else:
		_fail("relations départ TEST_Humains=50")


func _check_rm129_axis_sliders(detail: Control) -> void:
	## Alignement libellés / axes (sliders pleine largeur) + point énergie + hauteur/items.
	for _i in range(4):
		await process_frame
	var rows: Array[Control] = []
	var croy: Control = detail.find_child("CroyanceGauge", true, false) as Control
	if croy != null:
		rows.append(croy)
	var rel_list: Node = detail.find_child("RelationsList", true, false)
	if rel_list != null:
		for child in rel_list.get_children():
			if child is Control:
				rows.append(child as Control)
	if rows.is_empty():
		_fail("RM129 : lignes Croyance/Relations")
		return

	var tier_w := -1.0
	var axis_x := -1.0
	var axis_w := -1.0
	var axis_right := -1.0
	var align_ok := true
	var no_val_ok := true
	var width_ok := true
	var no_side_ok := true
	var no_digit_ok := true
	var mouse_ok := true
	for row in rows:
		var tl: Label = row.get_node_or_null("TierLabel") as Label
		var axis: Control = _axis_of(row)
		if tl == null or axis == null:
			align_ok = false
			break
		if row.get_node_or_null("SideValue") != null:
			no_side_ok = false
		if absf(tl.custom_minimum_size.x - 108.0) > 0.5:
			align_ok = false
		var sep: float = float(row.get_theme_constant("separation"))
		var expect_w: float = row.size.x - 108.0 - sep
		if absf(axis.size.x - expect_w) > 2.0 or axis.size.x < 40.0:
			width_ok = false
		if axis.mouse_filter != Control.MOUSE_FILTER_STOP:
			mouse_ok = false
		## Aucun Label visible dans la ligne sauf TierLabel.
		for child in row.get_children():
			if child is Label and child != tl and (child as Label).visible:
				no_digit_ok = false
		if tier_w < 0.0:
			tier_w = tl.size.x
			axis_x = axis.get_global_rect().position.x
			axis_w = axis.size.x
			axis_right = axis.get_global_rect().position.x + axis.get_global_rect().size.x
		else:
			if absf(tl.size.x - tier_w) > 1.0:
				align_ok = false
			if absf(axis.get_global_rect().position.x - axis_x) > 1.0:
				align_ok = false
			if absf(axis.size.x - axis_w) > 1.0:
				align_ok = false
			var rx: float = axis.get_global_rect().position.x + axis.get_global_rect().size.x
			if absf(rx - axis_right) > 1.0:
				align_ok = false
		if row.get_node_or_null("ValueLabel") != null:
			no_val_ok = false
	if align_ok and tier_w > 0.0:
		_ok("RM129 : TierLabel / axes alignés")
	else:
		_fail("RM129 : TierLabel / axes alignés")
	if no_side_ok:
		_ok("RM133d : SideValue absent")
	else:
		_fail("RM133d : SideValue absent")
	if width_ok:
		_ok("RM133d : sliders pleine largeur restante")
	else:
		_fail("RM133d : sliders pleine largeur restante")
	if mouse_ok:
		_ok("RM133d : AxisSlider mouse_filter STOP")
	else:
		_fail("RM133d : AxisSlider mouse_filter STOP")
	if no_digit_ok:
		_ok("RM133d : aucun chiffre visible par défaut")
	else:
		_fail("RM133d : aucun chiffre visible par défaut")
	if no_val_ok:
		_ok("RM129 : pas de ValueLabel séparé Croyance/Relations")
	else:
		_fail("RM129 : pas de ValueLabel séparé Croyance/Relations")

	## PV / endurance gardent ValueLabel.
	var hp_vl: Label = detail.find_child("HpRow", true, false).find_child("ValueLabel", true, false) as Label
	var st_vl: Label = (
		detail.find_child("StaminaRow", true, false).find_child("ValueLabel", true, false) as Label
	)
	if hp_vl != null and st_vl != null:
		_ok("RM129 : ValueLabel PV/Endurance conservés")
	else:
		_fail("RM129 : ValueLabel PV/Endurance conservés")

	## RM-139b : AxisSlider ≤ 30, Pill ≥ 26, pas de chiffre sur le point.
	var height_ok := true
	for row in rows:
		var axis2: Control = _axis_of(row)
		if axis2 == null or axis2.size.y > 30.0:
			height_ok = false
			break
		var pill: Control = axis2.get_node_or_null("Pill") as Control
		if pill == null or pill.size.y < 26.0:
			height_ok = false
			break
		if not _pill_has_no_value_label(row):
			height_ok = false
			break
	if height_ok:
		_ok("RM129 : pastilles énergie (Pill ≥26, slider ≤30)")
	else:
		_fail("RM129 : pastilles énergie (Pill ≥26, slider ≤30)")

	## Pas de chevauchement vertical entre lignes Relations.
	var rel_overlap_ok := true
	var rel_rows: Array[Control] = []
	if rel_list != null:
		for child in rel_list.get_children():
			if child is Control:
				rel_rows.append(child as Control)
	for ri in range(rel_rows.size() - 1):
		var a: Rect2 = rel_rows[ri].get_global_rect()
		var b: Rect2 = rel_rows[ri + 1].get_global_rect()
		if a.position.y + a.size.y > b.position.y + 0.5:
			rel_overlap_ok = false
			break
	if rel_overlap_ok:
		_ok("RM129 : Relations sans chevauchement vertical")
	else:
		_fail("RM129 : Relations sans chevauchement vertical")

	## Hauteur compacte RM-128 / cases carrées RM-126.
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var items: Control = detail.find_child("ItemSlotsRow", true, false) as Control
	if sheet != null and items != null:
		var sr: Rect2 = sheet.get_global_rect()
		var style: StyleBox = sheet.get_theme_stylebox("panel")
		var margin_bottom := 16.0
		if style is StyleBoxFlat:
			margin_bottom = (style as StyleBoxFlat).content_margin_bottom
		var inner_bottom: float = sr.position.y + sr.size.y - margin_bottom
		var items_bottom: float = items.get_global_rect().position.y + items.get_global_rect().size.y
		var bottom_gap: float = inner_bottom - items_bottom
		if bottom_gap >= -1.0 and bottom_gap <= 24.0:
			_ok("RM129 : hauteur compacte RM-128 conservée (%.1f)" % bottom_gap)
		else:
			_fail("RM129 : hauteur compacte RM-128 conservée (%.1f)" % bottom_gap)
	else:
		_fail("RM129 : hauteur compacte RM-128 conservée")
	var square_ok := true
	for i in range(3):
		var cell: Control = detail.find_child("ItemSlot%d" % i, true, false) as Control
		if cell == null or absf(cell.size.x - cell.size.y) > 1.0:
			square_ok = false
			break
	if square_ok:
		_ok("RM129 : cases items carrées conservées")
	else:
		_fail("RM129 : cases items carrées conservées")

	## SIDE_W 260 suffisant : LoyaltyColumn largeur.
	var loyalty: Control = detail.find_child("LoyaltyColumn", true, false) as Control
	if loyalty != null and loyalty.size.x <= 262.0 and loyalty.size.x >= 250.0:
		_ok("RM129 : LoyaltyColumn ~260 px")
	else:
		_fail(
			"RM129 : LoyaltyColumn ~260 px (got %s)"
			% (loyalty.size.x if loyalty else "null")
		)


func _check_rm139_energy_slider(detail: Control) -> void:
	## RM-139b : 4 couches SystemFrame-like + textures beam/node + teintes paliers.
	var croy: Control = detail.find_child("CroyanceGauge", true, false) as Control
	var axis: Control = _axis_of(croy) if croy != null else null
	if axis == null:
		_fail("RM139 : AxisSlider présent")
		return
	if axis.has_method("uses_textures"):
		_fail("RM139 : plus de mode uses_textures / crystal PNG")
		return

	var beam_path := "res://assets/ui/energy_slider_beam.png"
	var node_path := "res://assets/ui/energy_slider_node.png"
	var beam_tex: Texture2D = null
	var node_tex: Texture2D = null
	if ResourceLoader.exists(beam_path):
		beam_tex = load(beam_path) as Texture2D
	if ResourceLoader.exists(node_path):
		node_tex = load(node_path) as Texture2D
	if beam_tex == null or node_tex == null:
		_fail("RM139 : textures beam/node chargées")
		return
	_ok("RM139 : textures beam/node chargées")

	if (
		not ResourceLoader.exists("res://shaders/energy_slider.gdshader")
		or not ResourceLoader.exists("res://shaders/energy_slider_branches.gdshader")
	):
		_fail("RM139 : shaders energy_slider / branches")
		return

	var beam: TextureRect = axis.get_node_or_null("BeamTex") as TextureRect
	var glow: ColorRect = axis.get_node_or_null("BeamGlow") as ColorRect
	var branches: ColorRect = axis.get_node_or_null("BeamBranches") as ColorRect
	var sparks: CPUParticles2D = axis.get_node_or_null("BarSparks") as CPUParticles2D
	var pill: Control = axis.get_node_or_null("Pill") as Control
	var layers_ok: bool = (
		beam != null
		and beam.texture != null
		and glow != null
		and glow.material is ShaderMaterial
		and branches != null
		and branches.material is ShaderMaterial
		and sparks != null
		and pill != null
		and _pill_has_no_value_label(croy)
		and pill.find_child("PillValue", true, false) == null
		and pill.find_child("Label", true, false) == null
		and croy.get_node_or_null("SideValue") == null
	)
	if layers_ok:
		_ok("RM139 : 4 couches + Pill sans label (SideValue retiré)")
	else:
		_fail("RM139 : 4 couches + Pill sans label (SideValue retiré)")
		return

	## Position proportionnelle −100 / 0 / +100.
	var pos_ok := true
	if axis.has_method("configure") and axis.has_method("pill_center_x") and axis.has_method("useful_range"):
		var cases: Array[Dictionary] = [
			{"v": -100, "want": 0.0},
			{"v": 0, "want": 0.5},
			{"v": 100, "want": 1.0},
		]
		var blue := Color(0.29, 0.557, 0.769, 1)
		for c in cases:
			axis.call("configure", int(c["v"]), blue, true)
			var rng: Vector2 = axis.call("useful_range") as Vector2
			var cx: float = float(axis.call("pill_center_x"))
			var span: float = maxf(rng.y - rng.x, 0.001)
			var got: float = (cx - rng.x) / span
			if absf(got - float(c["want"])) > 0.02:
				pos_ok = false
				break
		## Centre exact à 0.
		axis.call("configure", 0, blue, true)
		var rng0: Vector2 = axis.call("useful_range") as Vector2
		var cx0: float = float(axis.call("pill_center_x"))
		if absf(cx0 - (rng0.x + rng0.y) * 0.5) > 0.75:
			pos_ok = false
	else:
		pos_ok = false
	if pos_ok:
		_ok("RM139 : position pastille −100/0/+100")
	else:
		_fail("RM139 : position pastille −100/0/+100")

	## Teinte exacte des 6 paliers (Menace → #c8c8d0).
	var silver := Color("#c8c8d0")
	var tiers: Array[Dictionary] = [
		{"v": 90, "color": Color("#c9a227")},
		{"v": 50, "color": Color("#5cba7e")},
		{"v": 0, "color": Color("#4a8ec4")},
		{"v": -20, "color": Color("#e07a2a")},
		{"v": -60, "color": Color("#d0503c")},
		{"v": -90, "color": Color("#0c0e12"), "tint": silver},
	]
	var tint_ok := true
	for t in tiers:
		var fill: Color = t["color"] as Color
		var want: Color = fill
		if t.has("tint"):
			want = t["tint"] as Color
		axis.call("configure", int(t["v"]), fill, true)
		var bt: TextureRect = axis.get_node_or_null("BeamTex") as TextureRect
		var st: TextureRect = pill.get_node_or_null("StarTex") as TextureRect
		var sp: CPUParticles2D = axis.get_node_or_null("BarSparks") as CPUParticles2D
		if bt == null or st == null or sp == null:
			tint_ok = false
			break
		## BeamTex = soft*0.55 ; étoile et sparks = tint exact.
		if not _color_rgb_approx(st.modulate, want, 0.02):
			tint_ok = false
			break
		if not _color_rgb_approx(sp.color, want, 0.02):
			tint_ok = false
			break
		var soft := want.lerp(Color.WHITE, 0.15)
		var dim := Color(soft.r * 0.55, soft.g * 0.55, soft.b * 0.55, 1.0)
		if not _color_rgb_approx(bt.modulate, dim, 0.03):
			tint_ok = false
			break
	if tint_ok:
		_ok("RM139 : teintes 6 paliers (Menace argent)")
	else:
		_fail("RM139 : teintes 6 paliers (Menace argent)")

	## Sliders alignés (même x de droite) sur Croyance + Relations.
	var rows: Array[Control] = []
	if croy != null:
		rows.append(croy)
	var rel_list: Node = detail.find_child("RelationsList", true, false)
	if rel_list != null:
		for child in rel_list.get_children():
			if child is Control:
				rows.append(child as Control)
	var slider_align := true
	var right_x := -1.0
	for row in rows:
		var ax: Control = _axis_of(row)
		if ax == null:
			slider_align = false
			break
		var rx: float = ax.get_global_rect().position.x + ax.get_global_rect().size.x
		if right_x < 0.0:
			right_x = rx
		elif absf(rx - right_x) > 1.0:
			slider_align = false
			break
	if slider_align and right_x > 0.0:
		_ok("RM139 : sliders alignés (même x de droite)")
	else:
		_fail("RM139 : sliders alignés (même x de droite)")

	## RM-133d : valeur uniquement au survol via HoverDetailPopup.
	await _check_rm133d_hover_values(detail, croy)

	## Pas de chevauchement vertical Relations (étoiles ~28).
	var rel_ok := true
	var rel_rows: Array[Control] = []
	if rel_list != null:
		for child in rel_list.get_children():
			if child is Control:
				rel_rows.append(child as Control)
	for ri in range(rel_rows.size() - 1):
		var a: Rect2 = rel_rows[ri].get_global_rect()
		var b: Rect2 = rel_rows[ri + 1].get_global_rect()
		if a.position.y + a.size.y > b.position.y + 0.5:
			rel_ok = false
			break
	if rel_ok:
		_ok("RM139 : Relations sans chevauchement vertical")
	else:
		_fail("RM139 : Relations sans chevauchement vertical")

	## RM-133g : matériaux distincts + phase_offset / freq_mult désynchronisés.
	_check_rm133g_slider_desync(rows)

	## Restaurer jauges après configure de test.
	if detail.has_method("_refresh_croyance"):
		detail.call("_refresh_croyance")
	if detail.has_method("_refresh_relations"):
		detail.call("_refresh_relations")


func _check_rm133g_slider_desync(rows: Array[Control]) -> void:
	## Plusieurs AxisSlider : matériaux distincts, uniforms phase/freq présents et variés.
	var mats: Array[ShaderMaterial] = []
	var phases: Array[float] = []
	var freqs: Array[float] = []
	for row in rows:
		var ax: Control = _axis_of(row)
		if ax == null:
			continue
		var glow: ColorRect = ax.get_node_or_null("BeamGlow") as ColorRect
		var branches: ColorRect = ax.get_node_or_null("BeamBranches") as ColorRect
		if glow == null or branches == null:
			continue
		if not (glow.material is ShaderMaterial) or not (branches.material is ShaderMaterial):
			continue
		var gm: ShaderMaterial = glow.material as ShaderMaterial
		var bm: ShaderMaterial = branches.material as ShaderMaterial
		mats.append(gm)
		mats.append(bm)
		var phase_g: Variant = gm.get_shader_parameter("phase_offset")
		var freq_g: Variant = gm.get_shader_parameter("freq_mult")
		var phase_b: Variant = bm.get_shader_parameter("phase_offset")
		var freq_b: Variant = bm.get_shader_parameter("freq_mult")
		if phase_g == null or freq_g == null or phase_b == null or freq_b == null:
			_fail("RM133g : uniforms phase_offset / freq_mult présents")
			return
		var fg: float = float(freq_g)
		var fb: float = float(freq_b)
		if fg < 0.7 or fg > 1.3 or fb < 0.7 or fb > 1.3:
			_fail("RM133g : freq_mult dans [0.7, 1.3] (got %s / %s)" % [fg, fb])
			return
		phases.append(float(phase_g))
		freqs.append(fg)

	if mats.size() < 4:
		_fail("RM133g : assez de ShaderMaterial AxisSlider")
		return
	## Références de matériaux toutes distinctes.
	var unique_mats := true
	for i in range(mats.size()):
		for j in range(i + 1, mats.size()):
			if mats[i] == mats[j]:
				unique_mats = false
				break
		if not unique_mats:
			break
	if not unique_mats:
		_fail("RM133g : matériaux AxisSlider distincts")
		return

	## Au moins une variation de phase ou de freq entre barres (pas toutes sync).
	var varied := false
	if phases.size() >= 2:
		for i in range(1, phases.size()):
			if absf(phases[i] - phases[0]) > 0.001 or absf(freqs[i] - freqs[0]) > 0.001:
				varied = true
				break
	else:
		varied = true
	if unique_mats and varied:
		_ok("RM133g : matériaux distincts + phase/freq désync")
	else:
		_fail("RM133g : phase/freq désync entre barres")


func _check_rm133d_hover_values(detail: Control, croy: Control) -> void:
	## Survol AxisSlider → HoverDetailPopup avec la valeur ; sortie → masqué ; null → rien.
	var popup: Control = detail.find_child("HoverDetailPopup", true, false) as Control
	if popup == null or croy == null:
		_fail("RM133d : hover popup / CroyanceGauge")
		return
	if popup.has_method("hide_popup"):
		popup.call("hide_popup")

	var axis: Control = _axis_of(croy)
	if axis == null or not axis.has_method("configure"):
		_fail("RM133d : AxisSlider configure")
		return
	var attached: bool = bool(axis.get_meta("hover_detail_attached", false))
	if not attached:
		_fail("RM133d : AxisSlider non attaché au HoverDetailPopup")
		return

	var blue := Color(0.29, 0.557, 0.769, 1)
	var cases: Array[Dictionary] = [
		{"v": 0, "text": "0"},
		{"v": 50, "text": "50"},
		{"v": -20, "text": "-20"},
	]
	var hover_ok := true
	var fail_detail := ""
	var compact_ok := true
	var compact_detail := ""
	var last_mouse := Vector2.ZERO
	for c in cases:
		if popup.has_method("hide_popup"):
			popup.call("hide_popup")
		axis.call("configure", int(c["v"]), blue, true)
		axis.set_meta("hover_title_color", blue)
		var hv: String = _hover_value_text(croy)
		if hv != str(c["text"]):
			hover_ok = false
			fail_detail = "hv=%s want=%s" % [hv, c["text"]]
			break
		## Souris sur le slider pour que le popup reste visible après reposition différé.
		last_mouse = axis.get_global_rect().get_center()
		_push_motion(last_mouse, 0)
		await process_frame
		axis.mouse_entered.emit()
		await process_frame
		await process_frame
		await process_frame
		var title: Label = popup.find_child("HoverDetailTitle", true, false) as Label
		if not popup.visible or title == null or title.text != str(c["text"]):
			hover_ok = false
			fail_detail = "enter v=%s visible=%s title=%s" % [
				c["text"],
				popup.visible,
				title.text if title else "null",
			]
			break
		## RM-133e : popup compact étroit, au-dessus de la souris/cible.
		var pr: Rect2 = popup.get_global_rect()
		var ar: Rect2 = axis.get_global_rect()
		var vp: Rect2 = popup.get_viewport().get_visible_rect()
		var above_ok: bool = pr.position.y + pr.size.y <= ar.position.y + 1.0 or pr.position.y + pr.size.y <= last_mouse.y + 1.0
		var center_dx: float = absf((pr.position.x + pr.size.x * 0.5) - last_mouse.x)
		var in_vp: bool = (
			pr.position.x >= vp.position.x - 0.5
			and pr.position.y >= vp.position.y - 0.5
			and pr.position.x + pr.size.x <= vp.position.x + vp.size.x + 0.5
			and pr.position.y + pr.size.y <= vp.position.y + vp.size.y + 0.5
		)
		if pr.size.x >= 120.0 or not above_ok or center_dx > 8.0 or not in_vp:
			compact_ok = false
			compact_detail = "w=%.1f above=%s dx=%.1f vp=%s" % [pr.size.x, above_ok, center_dx, in_vp]
			break
		_push_motion(Vector2(16, 16), 0)
		axis.mouse_exited.emit()
		await process_frame
		await process_frame
		if popup.visible:
			hover_ok = false
			fail_detail = "exit v=%s still visible" % c["text"]
			break
	if hover_ok:
		_ok("RM133d : hover affiche la valeur puis se masque")
	else:
		_fail("RM133d : hover affiche la valeur puis se masque (%s)" % fail_detail)
	if compact_ok and hover_ok:
		_ok("RM133e : popup slider compact au-dessus de la souris")
	elif hover_ok:
		_fail("RM133e : popup slider compact au-dessus de la souris (%s)" % compact_detail)

	## RM-133e : après compact, un popup normal (stat) garde largeur ≥ 260 et placement standard.
	axis.call("configure", 50, blue, true)
	axis.set_meta("hover_title_color", blue)
	_push_motion(axis.get_global_rect().get_center(), 0)
	await process_frame
	axis.mouse_entered.emit()
	await process_frame
	await process_frame
	axis.mouse_exited.emit()
	await process_frame
	if popup.has_method("hide_popup"):
		popup.call("hide_popup")
	await process_frame
	var force_row: Control = detail.find_child("Stat_force", true, false) as Control
	var restore_ok := false
	var restore_detail := ""
	if force_row != null:
		force_row.mouse_entered.emit()
		await process_frame
		await process_frame
		await process_frame
		var npr: Rect2 = popup.get_global_rect()
		var fr: Rect2 = force_row.get_global_rect()
		## Placement standard : à droite (ou à gauche si clamp), pas centré-souris compact.
		var side_ok: bool = (
			npr.position.x >= fr.position.x + fr.size.x - 1.0
			or npr.position.x + npr.size.x <= fr.position.x + 1.0
		)
		restore_ok = popup.visible and npr.size.x >= 259.0 and side_ok
		restore_detail = "vis=%s w=%.1f side=%s" % [popup.visible, npr.size.x, side_ok]
		force_row.mouse_exited.emit()
		await process_frame
	else:
		restore_detail = "Stat_force absent"
	if restore_ok:
		_ok("RM133e : popup normal restaure largeur 260 / placement")
	else:
		_fail("RM133e : popup normal restaure largeur 260 / placement (%s)" % restore_detail)

	## Cas null : pas de popup, mouse_filter IGNORE.
	axis.call("configure", null, blue, false)
	var null_text_ok: bool = _hover_value_text(croy) == ""
	var null_filter_ok: bool = axis.mouse_filter == Control.MOUSE_FILTER_IGNORE
	if popup.has_method("hide_popup"):
		popup.call("hide_popup")
	axis.mouse_entered.emit()
	await process_frame
	await process_frame
	var null_popup_ok: bool = not popup.visible
	if null_text_ok and null_filter_ok and null_popup_ok:
		_ok("RM133d : null → pas de hover / IGNORE")
	else:
		_fail("RM133d : null → pas de hover / IGNORE")


func _color_rgb_approx(a: Color, b: Color, tol: float = 0.02) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


func _stat_value_text(detail: Control, key: String) -> String:
	var row: Control = detail.find_child("Stat_%s" % key, true, false) as Control
	if row == null:
		return ""
	var val: Label = row.get_node_or_null("StatValue") as Label
	return val.text if val != null else ""


func _check_relation_label_colors(detail: Control, _portrait_row: HBoxContainer) -> void:
	## Libellé faction = couleur du palier (jamais noir) ; Menace → #c8c8d0.
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("relations label colors : héros")
		return
	var hero0: GameState.Hero = heroes[0] as GameState.Hero
	var cases: Array[Dictionary] = [
		{"v": 0, "want": Color("#4a8ec4")},
		{"v": 50, "want": Color("#5cba7e")},
		{"v": 85, "want": Color("#c9a227")},
		{"v": -20, "want": Color("#e07a2a")},
		{"v": -60, "want": Color("#d0503c")},
		{"v": -90, "want": Color("#c8c8d0")},
	]
	for case in cases:
		var v: int = int(case["v"])
		var want: Color = case["want"] as Color
		hero0.relations = [{"nom": "TEST_Elves", "value": v}]
		detail.call("open_hero", hero0)
		for _i in range(4):
			await process_frame
		var rel_list: Node = detail.find_child("RelationsList", true, false)
		var got_color: Color = Color(-1, -1, -1, -1)
		var found := false
		if rel_list != null:
			for child in rel_list.get_children():
				var tl: Label = child.get_node_or_null("TierLabel") as Label
				if tl == null or tl.text != "TEST_Elves":
					continue
				got_color = tl.get_theme_color("font_color")
				found = true
				break
		## Jamais le noir opaque du bug Color() sentinelle.
		var not_pitch_black: bool = not (
			is_equal_approx(got_color.r, 0.0)
			and is_equal_approx(got_color.g, 0.0)
			and is_equal_approx(got_color.b, 0.0)
			and is_equal_approx(got_color.a, 1.0)
		)
		if found and _color_channels_approx(got_color, want) and not_pitch_black:
			_ok("TierLabel Relations %s couleur palier" % v)
		else:
			_fail(
				"TierLabel Relations %s couleur palier (found=%s got %s want %s)"
				% [v, found, got_color, want]
			)
	## Cas value null : libellé muted, pas de valeur au survol.
	hero0.relations = [{"nom": "NullRel", "value": null}]
	detail.call("_refresh_loyalty")
	for _i2 in range(3):
		await process_frame
	var null_ok := false
	var rel_list2: Node = detail.find_child("RelationsList", true, false)
	if rel_list2 != null:
		for child2 in rel_list2.get_children():
			var tl2: Label = child2.get_node_or_null("TierLabel") as Label
			if tl2 != null and tl2.text == "NullRel" and _hover_value_text(child2 as Control) == "":
				var muted: Color = Color(0.604, 0.584, 0.549, 1)
				null_ok = _color_channels_approx(tl2.get_theme_color("font_color"), muted)
				break
	if null_ok:
		_ok("TierLabel Relations null → muted + hover vide")
	else:
		_fail("TierLabel Relations null → muted + hover vide")
	detail.call("close_panel")
	await process_frame


func _check_derived_stats_refresh(detail: Control, _portrait_row: HBoxContainer) -> void:
	## Fiche ouverte : Aggro/Nourriture/Initiative/Cargo se mettent à jour (Famine, Gourde, gardien).
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("refresh dérivées : héros")
		return
	var hero0: GameState.Hero = heroes[0] as GameState.Hero
	hero0.recompute_stats()
	detail.call("open_hero", hero0)
	for _i in range(4):
		await process_frame

	var cargo0: String = _stat_value_text(detail, "cargo")

	## Gourde → cargo +10 affiché sans rouvrir.
	var gourde: Dictionary = {
		"id": "gourde",
		"name": "Gourde",
		"icon_path": "res://assets/cards/bonus_gourde.png",
		"effect_text": "+10 Cargo",
		"lifetime": "persistent",
		"stat_bonuses": {"cargo": 10},
	}
	var cargo_bonus_before: int = int(hero0.cargo_bonus)
	_gs.call("attach_item_to_hero", hero0, gourde)
	for _j in range(6):
		await process_frame
	var cargo1: String = _stat_value_text(detail, "cargo")
	var want_cargo: int = int(hero0.stats.get("cargo", -1))
	if cargo1 == str(want_cargo) and cargo1 != cargo0 and int(hero0.cargo_bonus) == cargo_bonus_before + 10:
		_ok("fiche ouverte : Cargo MAJ après Gourde")
	else:
		_fail(
			"fiche ouverte : Cargo MAJ après Gourde (ui %s→%s want %s bonus=%d)"
			% [cargo0, cargo1, want_cargo, int(hero0.cargo_bonus)]
		)

	## Retrait Gourde → cargo redescend (bonus retiré).
	var gourde_slot: int = -1
	for si in range(hero0.item_slots.size()):
		var iv: Variant = hero0.item_slots[si]
		if typeof(iv) == TYPE_DICTIONARY and str((iv as Dictionary).get("id", "")) == "gourde":
			gourde_slot = si
			break
	if gourde_slot >= 0:
		_gs.call("detach_hero_item", hero0, gourde_slot)
		for _k in range(6):
			await process_frame
		var cargo2: String = _stat_value_text(detail, "cargo")
		if cargo2 == cargo0 and int(hero0.cargo_bonus) == cargo_bonus_before:
			_ok("fiche ouverte : Cargo MAJ après retrait Gourde")
		else:
			_fail(
				"fiche ouverte : Cargo MAJ après retrait Gourde (ui=%s want=%s bonus=%d)"
				% [cargo2, cargo0, int(hero0.cargo_bonus)]
			)
	else:
		_fail("fiche ouverte : Cargo MAJ après retrait Gourde (slot introuvable)")

	## Famine : resolve_turn à sec → dérivées affichées.
	hero0.set_famine_stacks(0)
	hero0.recompute_stats()
	detail.call("_refresh_all")
	for _f0 in range(3):
		await process_frame
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		group.food_stock = 0
	var aggro0: String = _stat_value_text(detail, "aggro")
	var init0: String = _stat_value_text(detail, "initiative")
	var food0: String = _stat_value_text(detail, "nourriture")
	cargo0 = _stat_value_text(detail, "cargo")
	_gs.call("resolve_turn")
	for _f1 in range(6):
		await process_frame
	var famine_ok: bool = (
		int(hero0.famine_stacks) >= 1
		and _stat_value_text(detail, "aggro") != ""
		and (
			_stat_value_text(detail, "aggro") != aggro0
			or _stat_value_text(detail, "initiative") != init0
			or _stat_value_text(detail, "nourriture") != food0
			or _stat_value_text(detail, "cargo") != cargo0
		)
	)
	if famine_ok:
		_ok("fiche ouverte : dérivées MAJ après Famine/tour")
	else:
		_fail(
			"fiche ouverte : dérivées MAJ après Famine/tour (stacks=%d aggro %s→%s)"
			% [int(hero0.famine_stacks), aggro0, _stat_value_text(detail, "aggro")]
		)

	## Gardien Chouette sur hero0 : aggro/dérivées bougent + Nourriture −1.
	_gs.set("guardian_id", "")
	for si2 in range(hero0.item_slots.size()):
		hero0.item_slots[si2] = ""
	hero0.cargo_bonus = 0
	hero0.set_famine_stacks(0)
	hero0.recompute_stats()
	detail.call("open_hero", hero0)
	for _g0 in range(3):
		await process_frame
	var aggro_before_g: String = _stat_value_text(detail, "aggro")
	var food_before_g: String = _stat_value_text(detail, "nourriture")
	var hand: Array = ChurchDeckScript.build_example_hand()
	var veillee: Variant = null
	for c in hand:
		if c != null and str(c.id) == "veillee":
			veillee = c
			break
	if veillee != null:
		if group != null:
			group.group_action_used_this_turn = false
			group.consumed_group_action_id = ""
		_gs.call("activate_card", veillee, -1, [])
		for _g1 in range(8):
			await process_frame
		var carrier: Variant = _gs.call("find_guardian_item_carrier")
		var aggro_after_g: String = _stat_value_text(detail, "aggro")
		var food_after_g: String = _stat_value_text(detail, "nourriture")
		if carrier == hero0 and aggro_after_g != aggro_before_g and food_after_g != food_before_g:
			_ok("fiche ouverte : dérivées MAJ après gardien (aggro + nourriture)")
		elif carrier != null and carrier != hero0:
			_ok("fiche ouverte : dérivées MAJ après gardien (porteur autre)")
		else:
			_fail(
				"fiche ouverte : dérivées MAJ après gardien (carrier=%s aggro %s→%s food %s→%s)"
				% [carrier, aggro_before_g, aggro_after_g, food_before_g, food_after_g]
			)
	else:
		_fail("fiche ouverte : dérivées MAJ après gardien (carte veillee)")

	detail.call("close_panel")
	await process_frame


func _check_switch_hero(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	var heroes: Array = _active_heroes()
	if heroes.size() < 2:
		_fail("au moins 2 héros pour bascule")
		return
	var slot1: Control = portrait_row.get_child(1) as Control
	await _mouse_click(slot1)
	var cur: GameState.Hero = _current_hero(detail)
	var hero1: GameState.Hero = heroes[1] as GameState.Hero
	if _is_detail_open(detail) and cur != null and cur.id == hero1.id:
		_ok("clic portrait 1 bascule sur héros 1")
	else:
		_fail("clic portrait 1 bascule sur héros 1")


func _check_close_paths(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	var heroes: Array = _active_heroes()
	var hero1: GameState.Hero = heroes[1] as GameState.Hero
	var slot1: Control = portrait_row.get_child(1) as Control

	# Re-clic même portrait → ferme
	await _mouse_click(slot1)
	if not _is_detail_open(detail):
		_ok("re-clic même portrait ferme")
	else:
		_fail("re-clic même portrait ferme")

	# Rouvrir puis ×
	await _mouse_click(slot1)
	if not _is_detail_open(detail):
		_fail("rouvrir avant ×")
		return
	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	if close_btn == null:
		_fail("CloseButton existe")
		return
	close_btn.pressed.emit()
	await process_frame
	if not _is_detail_open(detail):
		_ok("bouton × ferme")
	else:
		_fail("bouton × ferme")

	# Rouvrir puis Échap
	await _mouse_click(slot1)
	if not _is_detail_open(detail):
		_fail("rouvrir avant Échap")
		return
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	root.push_input(esc)
	await process_frame
	await process_frame
	if not _is_detail_open(detail):
		_ok("Échap ferme")
	else:
		_fail("Échap ferme")

	# Rouvrir puis clic fond
	await _mouse_click(slot1)
	if not _is_detail_open(detail):
		_fail("rouvrir avant clic fond")
		return
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var dim_pos := Vector2(24, 24)
	if sheet != null and sheet.get_global_rect().has_point(dim_pos):
		dim_pos = Vector2(main.size.x - 40, 40)
	_push_motion(dim_pos, 0)
	await process_frame
	_push_button(dim_pos, true)
	await process_frame
	_push_button(dim_pos, false)
	await process_frame
	await process_frame
	if not _is_detail_open(detail):
		_ok("clic fond ferme")
	else:
		_fail("clic fond ferme")


func _check_empty_slot_no_open(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	if _is_detail_open(detail):
		detail.call("close_panel")
		await process_frame
	var slot3: Control = portrait_row.get_child(3) as Control
	await _mouse_click(slot3)
	if not _is_detail_open(detail):
		_ok("clic case vide n'ouvre pas")
	else:
		_fail("clic case vide n'ouvre pas")


func _check_drag_does_not_open(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	if _is_detail_open(detail):
		detail.call("close_panel")
		await process_frame
	var slot0: Control = portrait_row.get_child(0) as Control
	var from: Vector2 = _center_of(slot0)
	_push_motion(from, 0)
	await process_frame
	_push_button(from, true)
	await process_frame
	for i in range(6):
		var p: Vector2 = from + Vector2(12.0 + float(i) * 4.0, 0)
		_push_motion(p, MOUSE_BUTTON_MASK_LEFT)
		await process_frame
	_push_button(_last_mouse_pos, false)
	await process_frame
	await process_frame
	if root.gui_is_dragging():
		pass
	await process_frame
	if not _is_detail_open(detail):
		_ok("press+move>seuil n'ouvre pas la fiche")
	else:
		_fail("press+move>seuil n'ouvre pas la fiche")
		detail.call("close_panel")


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
	_push_button(to, false)
	await process_frame
	await process_frame
	await process_frame
	return dragging_seen


func _check_drag_reorder_closed_and_open(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	if _is_detail_open(detail):
		detail.call("close_panel")
		await process_frame

	var heroes_before: Array = _active_heroes()
	if heroes_before.size() < 2:
		_fail("reorder besoin 2 héros")
		return
	var id0: String = (heroes_before[0] as GameState.Hero).id
	var id1: String = (heroes_before[1] as GameState.Hero).id
	var slot0: Control = portrait_row.get_child(0) as Control
	var slot1: Control = portrait_row.get_child(1) as Control

	var dragged: bool = await _mouse_drag(slot0, slot1)
	var heroes_mid: Array = _active_heroes()
	var mid0: String = (heroes_mid[0] as GameState.Hero).id if heroes_mid.size() > 0 else ""
	var mid1: String = (heroes_mid[1] as GameState.Hero).id if heroes_mid.size() > 1 else ""
	if dragged and mid0 == id1 and mid1 == id0:
		_ok("drag reorder fiche fermée")
	else:
		_fail("drag reorder fiche fermée (drag=%s order=%s,%s)" % [dragged, mid0, mid1])

	await _mouse_drag(portrait_row.get_child(0) as Control, portrait_row.get_child(1) as Control)
	await process_frame

	await _mouse_click(portrait_row.get_child(0) as Control)
	if not _is_detail_open(detail):
		_fail("ouvrir fiche avant reorder ouvert")
		return
	var before_open: Array = _active_heroes()
	var b0: String = (before_open[0] as GameState.Hero).id
	var b1: String = (before_open[1] as GameState.Hero).id
	dragged = await _mouse_drag(portrait_row.get_child(0) as Control, portrait_row.get_child(1) as Control)
	var after: Array = _active_heroes()
	var a0: String = (after[0] as GameState.Hero).id if after.size() > 0 else ""
	var a1: String = (after[1] as GameState.Hero).id if after.size() > 1 else ""
	if dragged and a0 == b1 and a1 == b0:
		_ok("drag reorder fiche ouverte")
	else:
		_fail("drag reorder fiche ouverte (drag=%s order=%s,%s)" % [dragged, a0, a1])

	await _mouse_drag(portrait_row.get_child(0) as Control, portrait_row.get_child(1) as Control)
	if _is_detail_open(detail):
		detail.call("close_panel")
	await process_frame


func _check_drawer_click(main: Control, detail: Control, drawer: Control) -> void:
	if drawer == null:
		_fail("GroupDrawer pour clic tiroir")
		return
	if _active_heroes().size() < 2:
		_add_start_companions()
		if main.has_method("_refresh_portraits"):
			main.call("_refresh_portraits")
		await process_frame
	var groups: Array = _gs.get("player_groups") as Array
	if groups.is_empty():
		_fail("player_groups non vide")
		return
	var g0: GameState.PlayerGroup = groups[0] as GameState.PlayerGroup
	if g0.heroes.size() < 2:
		_fail("assez de héros pour créer un groupe")
		return
	var move_id: String = (g0.heroes[g0.heroes.size() - 1] as GameState.Hero).id
	_gs.call("create_group_from_hero", 0, move_id)
	await process_frame
	await process_frame

	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await process_frame
	await process_frame

	var drawer_slot: Control = _find_occupied_drawer_slot(drawer)
	if drawer_slot == null:
		_fail("slot tiroir occupé trouvé")
		if drawer.has_method("close_drawer"):
			drawer.call("close_drawer", false)
		return
	_ok("slot tiroir occupé trouvé")

	if _is_detail_open(detail):
		detail.call("close_panel")
		await process_frame

	var expected_hero: GameState.Hero = drawer_slot.get("hero") as GameState.Hero
	await _mouse_click(drawer_slot)
	var cur: GameState.Hero = _current_hero(detail)
	if (
		_is_detail_open(detail)
		and expected_hero != null
		and cur != null
		and cur.id == expected_hero.id
	):
		_ok("clic héros tiroir ouvre la fiche")
	else:
		_fail(
			"clic héros tiroir ouvre la fiche (open=%s cur=%s expect=%s)"
			% [
				_is_detail_open(detail),
				cur.id if cur else "null",
				expected_hero.id if expected_hero else "null",
			]
		)

	if drawer.has_method("close_drawer"):
		drawer.call("close_drawer", false)
	if _is_detail_open(detail):
		detail.call("close_panel")
	await process_frame


func _find_occupied_drawer_slot(drawer: Control) -> Control:
	var list: Node = drawer.find_child("DrawerHeroList", true, false)
	if list == null:
		return null
	return _find_occupied_slot_recursive(list)


func _find_occupied_slot_recursive(node: Node) -> Control:
	if node.has_method("setup") and node.get("hero") != null:
		if node.has_signal("hero_clicked"):
			return node as Control
	for child in node.get_children():
		var found: Control = _find_occupied_slot_recursive(child)
		if found != null:
			return found
	return null


func _check_stat_value_display(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	_gs.call("start_new_campaign")
	_add_start_companions()
	await process_frame
	await process_frame
	main.call("_refresh_portraits")
	await process_frame

	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("héros après restart pour stats")
		return

	## Prince (tank) : initiative 60 affichée.
	var prince: GameState.Hero = null
	for h in heroes:
		if (h as GameState.Hero).id == "prince":
			prince = h as GameState.Hero
			break
	if prince == null:
		_fail("Prince présent pour stats")
		return
	await _mouse_click(portrait_row.get_child(1) as Control)
	if not _is_detail_open(detail):
		_fail("ouvrir fiche Prince pour stats")
		return
	var init_row: Node = detail.find_child("Stat_initiative", true, false)
	var init_val: Label = null
	if init_row != null:
		init_val = init_row.find_child("StatValue", true, false) as Label
	if init_val != null and init_val.text == "60":
		_ok("Prince initiative 60 affichée")
	else:
		_fail("Prince initiative 60 affichée (got %s)" % [init_val.text if init_val else "null"])
	detail.call("close_panel")
	await process_frame

	## Fiche : uniquement la valeur réelle (plus de « 45 (40) »).
	var hero0: GameState.Hero = heroes[0] as GameState.Hero
	hero0.base_stats["force"] = 40
	hero0.stats["force"] = 45
	await _mouse_click(portrait_row.get_child(0) as Control)
	if not _is_detail_open(detail):
		_fail("ouvrir fiche pour format base/effective")
		return
	var force_row: Node = detail.find_child("Stat_force", true, false)
	var force_val: Label = null
	if force_row != null:
		force_val = force_row.find_child("StatValue", true, false) as Label
	if force_val != null and force_val.text == "45":
		_ok("format fiche « 45 » sans parenthèses de base")
	else:
		_fail("format fiche « 45 » (got %s)" % [force_val.text if force_val else "null"])

	## Survol : détail conserve la base (40) + total 45.
	var popup: Control = detail.find_child("HoverDetailPopup", true, false) as Control
	if force_row is Control:
		(force_row as Control).mouse_entered.emit()
		await process_frame
		await process_frame
	var hover_ok := false
	if popup != null and popup.visible:
		var grid: Control = popup.find_child("StatBreakdownGrid", true, false) as Control
		var texts: PackedStringArray = PackedStringArray()
		if grid != null:
			for child in grid.get_children():
				for lbl in child.find_children("*", "Label", true, false):
					texts.append((lbl as Label).text)
		var joined := " | ".join(texts)
		hover_ok = joined.find("40") >= 0 and joined.find("45") >= 0 and joined.find("(base)") >= 0
	if hover_ok:
		_ok("survol Force : détail avec base 40 et total 45")
	else:
		_fail("survol Force : détail avec base 40 et total 45")
	if force_row is Control:
		(force_row as Control).mouse_exited.emit()
		await process_frame

	## Valeur seule si base == effective
	hero0.base_stats["force"] = 12
	hero0.stats["force"] = 12
	detail.call("_refresh_stats")
	await process_frame
	if force_val != null and force_val.text == "12":
		_ok("stats.force=12 affichée (base=effective)")
	else:
		_fail("stats.force=12 affichée (got %s)" % [force_val.text if force_val else "null"])

	detail.call("close_panel")
	await process_frame


func _check_croyance_and_relations_values(main: Control, detail: Control, portrait_row: HBoxContainer) -> void:
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("héros pour croyance/relations")
		return
	var hero0: GameState.Hero = heroes[0] as GameState.Hero

	## Position pastille (−100 gauche, 0 centre, +50 ¾, +100 droite ; clamp 150→100).
	var fill_cases: Array[Dictionary] = [
		{"v": -100, "ratio": 0.0, "text": "-100"},
		{"v": 0, "ratio": 0.5, "text": "0"},
		{"v": 50, "ratio": 0.75, "text": "50"},
		{"v": 100, "ratio": 1.0, "text": "100"},
		{"v": 150, "ratio": 1.0, "text": "100"},
	]
	for case in fill_cases:
		var want_r: float = float(case["ratio"])
		var got_c: float = float(_detail_script.call("croyance_fill_ratio", int(case["v"])))
		if is_equal_approx(got_c, want_r):
			_ok("croyance_fill_ratio(%s) = %s" % [case["v"], want_r])
		else:
			_fail("croyance_fill_ratio(%s) = %s (got %s)" % [case["v"], want_r, got_c])

		hero0.croyance = case["v"]
		hero0.relations = [{"nom": "FillRel", "value": case["v"]}]
		await _mouse_click(portrait_row.get_child(0) as Control)
		if not _is_detail_open(detail):
			_fail("ouvrir pour fill %s" % case["v"])
			return
		for _i in range(4):
			await process_frame
		var c_gauge: Control = detail.find_child("CroyanceGauge", true, false) as Control
		var c_ratio: float = _pill_center_ratio(c_gauge)
		var c_hover: String = _hover_value_text(c_gauge)
		var c_axis: Control = _axis_of(c_gauge)
		var tip_ok := false
		if c_axis != null and c_axis.has_method("useful_range") and c_axis.has_method("pill_center_x"):
			var rng: Vector2 = c_axis.call("useful_range") as Vector2
			var cx: float = float(c_axis.call("pill_center_x"))
			tip_ok = cx >= rng.x - 0.5 and cx <= rng.y + 0.5
		if (
			c_hover == str(case["text"])
			and is_equal_approx(c_ratio, want_r)
			and tip_ok
		):
			_ok("Croyance pastille %s → ratio %s / texte" % [case["v"], want_r])
		else:
			_fail(
				"Croyance pastille %s → ratio %s (got ratio=%s text=%s tip=%s)"
				% [
					case["v"],
					want_r,
					c_ratio,
					c_hover,
					tip_ok,
				]
			)
		var rel_list_fill: Node = detail.find_child("RelationsList", true, false)
		var r_ok := false
		if rel_list_fill != null:
			for child in rel_list_fill.get_children():
				var tl: Label = child.get_node_or_null("TierLabel") as Label
				if tl != null and tl.text == "FillRel":
					var rr: float = _pill_center_ratio(child as Control)
					if _hover_value_text(child as Control) == str(case["text"]) and is_equal_approx(rr, want_r):
						r_ok = true
					break
		if r_ok:
			_ok("Relations pastille %s → ratio %s" % [case["v"], want_r])
		else:
			_fail("Relations pastille %s → ratio %s" % [case["v"], want_r])
		detail.call("close_panel")
		await process_frame

	var cases: Array[Dictionary] = [
		{"v": 85, "label": "High"},
		{"v": 45, "label": "Friendly"},
		{"v": 0, "label": "Neutral"},
		{"v": -50, "label": "Very low"},
		{"v": -85, "label": "Threat"},
	]
	for case in cases:
		hero0.croyance = case["v"]
		await _mouse_click(portrait_row.get_child(0) as Control)
		if not _is_detail_open(detail):
			_fail("ouvrir pour croyance %s" % case["v"])
			return
		var gauge: Control = detail.find_child("CroyanceGauge", true, false) as Control
		var tier_lbl: Label = gauge.get_node_or_null("TierLabel") as Label if gauge else null
		var hover_v: String = _hover_value_text(gauge)
		var want: String = str(case["label"])
		var display_v: String = str(case["v"])
		if (
			tier_lbl != null
			and tier_lbl.text == want
			and hover_v == display_v
			and gauge.get_node_or_null("ValueLabel") == null
			and gauge.get_node_or_null("SideValue") == null
		):
			_ok("croyance %s → %s" % [case["v"], want])
		else:
			_fail(
				"croyance %s → %s (got %s / %s)"
				% [
					case["v"],
					want,
					tier_lbl.text if tier_lbl else "null",
					hover_v,
				]
			)
		detail.call("close_panel")
		await process_frame

	## Cas null → Neutre / hover vide (axe masqué), gardé.
	hero0.croyance = null
	hero0.relations = [{"nom": "Test", "value": 30}]
	await _mouse_click(portrait_row.get_child(0) as Control)
	if not _is_detail_open(detail):
		_fail("ouvrir pour croyance null / relations")
		return
	var null_gauge: Control = detail.find_child("CroyanceGauge", true, false) as Control
	var null_tier: Label = null_gauge.get_node_or_null("TierLabel") as Label if null_gauge else null
	var null_hover: String = _hover_value_text(null_gauge)
	var null_axis: Control = _axis_of(null_gauge)
	var axis_hidden := null_axis != null and not bool(null_axis.get("show_axis"))
	if (
		null_tier != null
		and null_tier.text == "Neutral"
		and null_hover == ""
		and axis_hidden
	):
		_ok("croyance null → Neutre / hover vide")
	else:
		_fail(
			"croyance null → Neutre / hover vide (got %s / %s / axis=%s)"
			% [
				null_tier.text if null_tier else "null",
				null_hover,
				axis_hidden,
			]
		)

	var rel_list: Node = detail.find_child("RelationsList", true, false)
	var empty: Label = detail.find_child("RelationsEmpty", true, false) as Label
	var found_row := false
	if rel_list != null:
		for child in rel_list.get_children():
			var tl: Label = child.get_node_or_null("TierLabel") as Label
			if tl != null and tl.text == "Test" and _hover_value_text(child as Control) == "30":
				found_row = true
				break
	if found_row and (empty == null or not empty.visible):
		_ok("relation Test = 30")
	else:
		_fail("relation Test = 30")

	## Relation value null → hover vide sans jauge
	hero0.relations = [{"nom": "NullRel", "value": null}]
	detail.call("_refresh_loyalty")
	await process_frame
	await process_frame
	var null_rel_ok := false
	rel_list = detail.find_child("RelationsList", true, false)
	if rel_list != null:
		for child in rel_list.get_children():
			var tl2: Label = child.get_node_or_null("TierLabel") as Label
			var ax2: Control = _axis_of(child as Control)
			if tl2 != null and tl2.text == "NullRel" and _hover_value_text(child as Control) == "":
				if ax2 != null and not bool(ax2.get("show_axis")):
					null_rel_ok = true
				break
	if null_rel_ok:
		_ok("relation null → hover vide sans jauge")
	else:
		_fail("relation null → hover vide sans jauge")

	# PV inchangés après refresh loyauté
	var hp_lbl: Label = detail.find_child("HpRow", true, false).find_child("ValueLabel", true, false) as Label
	if hp_lbl != null and hp_lbl.text == "90 / 90":
		_ok("PV toujours 90 / 90")
	else:
		_fail("PV toujours 90 / 90 (got %s)" % [hp_lbl.text if hp_lbl else "null"])

	detail.call("close_panel")
	await process_frame


func _check_relations_sorted_by_value(detail: Control, _portrait_row: HBoxContainer) -> void:
	## RM-133f : Relations affichées valeur décroissante ; égalité = ordre d'origine ; null en dernier.
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("RM133f tri relations : héros")
		return
	var hero0: GameState.Hero = heroes[0] as GameState.Hero
	var source: Array = [
		{"nom": "EqualA", "value": 10},
		{"nom": "High", "value": 50},
		{"nom": "EqualB", "value": 10},
		{"nom": "Low", "value": 0},
		{"nom": "NullOne", "value": null},
	]
	hero0.relations = source.duplicate(true)
	detail.call("open_hero", hero0)
	for _i in range(4):
		await process_frame

	var want_names: Array[String] = ["High", "EqualA", "EqualB", "Low", "NullOne"]
	var want_hovers: Array[String] = ["50", "10", "10", "0", ""]
	var rel_list: Node = detail.find_child("RelationsList", true, false)
	var got_names: Array[String] = []
	var got_hovers: Array[String] = []
	if rel_list != null:
		for child in rel_list.get_children():
			var tl: Label = child.get_node_or_null("TierLabel") as Label
			if tl == null:
				continue
			got_names.append(tl.text)
			got_hovers.append(_hover_value_text(child as Control))

	var order_ok: bool = got_names == want_names and got_hovers == want_hovers
	## L'array héros ne doit pas avoir été muté par le tri d'affichage.
	var source_intact: bool = true
	if hero0.relations.size() == source.size():
		for si in range(source.size()):
			var a: Dictionary = hero0.relations[si] as Dictionary
			var b: Dictionary = source[si] as Dictionary
			if str(a.get("nom", "")) != str(b.get("nom", "")):
				source_intact = false
				break
			var av: Variant = a.get("value", null)
			var bv: Variant = b.get("value", null)
			if av == null and bv == null:
				continue
			if av == null or bv == null or int(av) != int(bv):
				source_intact = false
				break
	else:
		source_intact = false

	if order_ok and source_intact:
		_ok("RM133f Relations tri décroissant + égalité stable + null dernier")
	else:
		_fail(
			"RM133f Relations tri (got names=%s hovers=%s intact=%s)"
			% [str(got_names), str(got_hovers), source_intact]
		)

	detail.call("close_panel")
	await process_frame


func _check_currencies_and_tabs(detail: Control) -> void:
	var heroes: Array = _active_heroes()
	if heroes.size() < 3:
		_fail("currencies/tabs : ≥3 héros")
		return
	var chef: GameState.Hero = heroes[0] as GameState.Hero
	var non_chef: GameState.Hero = heroes[1] as GameState.Hero
	var other: GameState.Hero = heroes[2] as GameState.Hero

	detail.call("open_hero", chef)
	await process_frame
	await process_frame

	var gold_icon: TextureRect = detail.find_child("CurrencyGoldIcon", true, false) as TextureRect
	var gems_icon: TextureRect = detail.find_child("CurrencyGemsIcon", true, false) as TextureRect
	var art_icon: TextureRect = detail.find_child("CurrencyArtifactsIcon", true, false) as TextureRect
	var gold_val: Label = detail.find_child("CurrencyGoldValue", true, false) as Label
	var gems_val: Label = detail.find_child("CurrencyGemsValue", true, false) as Label
	var art_val: Label = detail.find_child("CurrencyArtifactsValue", true, false) as Label
	if (
		gold_icon != null
		and gold_icon.texture != null
		and gems_icon != null
		and gems_icon.texture != null
		and art_icon != null
		and art_icon.texture != null
		and gold_val != null
		and gems_val != null
		and art_val != null
		and gold_val.text == "30"
		and gems_val.text == "0"
		and art_val.text == "0"
	):
		_ok("3 monnaies présentes (or 30 / gemmes 0 / artefacts 0) par défaut")
	else:
		_fail(
			"3 monnaies présentes (or 30 / gemmes 0 / artefacts 0) par défaut (got %s/%s/%s)"
			% [
				gold_val.text if gold_val else "?",
				gems_val.text if gems_val else "?",
				art_val.text if art_val else "?",
			]
		)

	var const_map: Dictionary = (
		_detail_script.get_script_constant_map() if _detail_script != null else {}
	)
	var want_gold: Color = const_map.get("COLOR_CURRENCY_GOLD", Color("#e8b931")) as Color
	var want_gems: Color = const_map.get("COLOR_CURRENCY_GEMS", Color("#36b5ff")) as Color
	var want_art: Color = const_map.get("COLOR_CURRENCY_ARTIFACTS", Color("#e83b1e")) as Color
	var want_text: Color = const_map.get("COLOR_TEXT", Color("#ece8df")) as Color
	if (
		gold_icon != null
		and gems_icon != null
		and art_icon != null
		and _color_channels_approx(gold_icon.self_modulate, want_gold)
		and _color_channels_approx(gems_icon.self_modulate, want_gems)
		and _color_channels_approx(art_icon.self_modulate, want_art)
	):
		_ok("icônes monnaies teintées (or / gemmes / artefacts)")
	else:
		_fail("icônes monnaies teintées (or / gemmes / artefacts)")
	if (
		gold_val != null
		and gems_val != null
		and art_val != null
		and _color_channels_approx(
			gold_val.get_theme_color("font_color"), want_text
		)
		and _color_channels_approx(
			gems_val.get_theme_color("font_color"), want_text
		)
		and _color_channels_approx(
			art_val.get_theme_color("font_color"), want_text
		)
	):
		_ok("compteurs monnaies en COLOR_TEXT")
	else:
		_fail("compteurs monnaies en COLOR_TEXT")

	chef.gold = 12
	chef.gems = 3
	chef.artifacts = 7
	_gs.emit_signal("groups_changed")
	await process_frame
	await process_frame
	if gold_val.text == "12" and gems_val.text == "3" and art_val.text == "7":
		_ok("monnaies mises à jour via groups_changed")
	else:
		_fail(
			"monnaies mises à jour via groups_changed (got %s/%s/%s)"
			% [gold_val.text, gems_val.text, art_val.text]
		)
	chef.gold = 0
	chef.gems = 0
	chef.artifacts = 0

	var tab_principal: Button = detail.find_child("Tab_principal", true, false) as Button
	var tab_classe: Button = detail.find_child("Tab_classe", true, false) as Button
	var tab_race: Button = detail.find_child("Tab_race", true, false) as Button
	var tab_skin: Button = detail.find_child("Tab_skin", true, false) as Button
	var tab_tax: Button = detail.find_child("Tab_group_tax", true, false) as Button
	var page_principal: Control = detail.find_child("Page_principal", true, false) as Control
	var page_classe: Control = detail.find_child("Page_classe", true, false) as Control
	var page_race: Control = detail.find_child("Page_race", true, false) as Control
	var page_skin: Control = detail.find_child("Page_skin", true, false) as Control
	var page_tax: Control = detail.find_child("Page_group_tax", true, false) as Control

	if (
		tab_principal != null
		and tab_principal.text == "MAIN"
		and tab_classe != null
		and tab_classe.text == "CLASS"
		and tab_race != null
		and tab_race.text == "RACE"
		and tab_skin != null
		and tab_skin.text == "SKIN"
	):
		_ok("4 onglets de base présents (libellés MAJUSCULES)")
	else:
		_fail("4 onglets de base présents (libellés MAJUSCULES)")

	if page_principal != null and page_principal.visible and page_classe != null and not page_classe.visible:
		_ok("PRINCIPAL actif à l'ouverture")
	else:
		_fail("PRINCIPAL actif à l'ouverture")

	if tab_tax != null and tab_tax.visible and tab_tax.text == "GROUP TAX":
		_ok("GROUP TAX visible pour le chef")
	else:
		_fail("GROUP TAX visible pour le chef")

	await _mouse_click(tab_classe)
	await process_frame
	if page_classe != null and page_classe.visible and not page_principal.visible:
		_ok("bascule onglet CLASSE")
	else:
		_fail("bascule onglet CLASSE")
	var class_nom: Label = detail.find_child("ClassNom", true, false) as Label
	if class_nom != null and class_nom.text != "":
		_ok("contenu CLASSE affiché")
	else:
		_fail("contenu CLASSE affiché")

	await _mouse_click(tab_race)
	await process_frame
	if page_race != null and page_race.visible and not page_classe.visible:
		_ok("bascule onglet RACE")
	else:
		_fail("bascule onglet RACE")

	await _mouse_click(tab_skin)
	await process_frame
	var skin_lbl: Label = detail.find_child("SkinPlaceholder", true, false) as Label
	if page_skin != null and page_skin.visible and skin_lbl != null and skin_lbl.text == "Skin: Coming soon":
		_ok("bascule onglet SKIN")
	else:
		_fail("bascule onglet SKIN")

	await _mouse_click(tab_tax)
	await process_frame
	var tax_lbl: Label = detail.find_child("GroupTaxPlaceholder", true, false) as Label
	if (
		page_tax != null
		and page_tax.visible
		and tax_lbl != null
		and tax_lbl.text == "Group Tax: Coming soon"
	):
		_ok("bascule onglet GROUP TAX")
	else:
		_fail("bascule onglet GROUP TAX")

	## Changer de héros fiche ouverte : conserve l'onglet sauf Group Tax → non-chef.
	detail.call("open_hero", non_chef)
	await process_frame
	await process_frame
	if page_principal != null and page_principal.visible and (tab_tax == null or not tab_tax.visible):
		_ok("Group Tax → non-chef revient PRINCIPAL + onglet masqué")
	else:
		_fail("Group Tax → non-chef revient PRINCIPAL + onglet masqué")

	detail.call("open_hero", other)
	await process_frame
	if tab_tax == null or not tab_tax.visible:
		_ok("GROUP TAX masqué pour non-chef (La Doublure)")
	else:
		_fail("GROUP TAX masqué pour non-chef (La Doublure)")

	## Fermer puis rouvrir → PRINCIPAL
	await _mouse_click(tab_classe)
	await process_frame
	detail.call("close_panel")
	await process_frame
	detail.call("open_hero", chef)
	await process_frame
	await process_frame
	if page_principal != null and page_principal.visible and not page_classe.visible:
		_ok("fermer puis rouvrir → PRINCIPAL")
	else:
		_fail("fermer puis rouvrir → PRINCIPAL")

	## Colonne gauche (CardColumn) toujours visible sur tous les onglets.
	detail.call("open_hero", chef)
	await process_frame
	await process_frame
	var card_col: Control = detail.find_child("CardColumn", true, false) as Control
	var portrait: TextureRect = detail.find_child("PortraitImage", true, false) as TextureRect
	var hp_row: Control = detail.find_child("HpRow", true, false) as Control
	var stam_row: Control = detail.find_child("StaminaRow", true, false) as Control
	var item0: Control = detail.find_child("ItemSlot0", true, false) as Control
	var tabs_to_check: Array[Button] = [tab_principal, tab_classe, tab_race, tab_skin, tab_tax]
	var card_all_tabs_ok := true
	for tab_btn in tabs_to_check:
		if tab_btn == null:
			card_all_tabs_ok = false
			break
		await _mouse_click(tab_btn)
		await process_frame
		await process_frame
		if (
			card_col == null
			or not card_col.is_visible_in_tree()
			or portrait == null
			or not portrait.is_visible_in_tree()
			or hp_row == null
			or not hp_row.is_visible_in_tree()
			or stam_row == null
			or not stam_row.is_visible_in_tree()
			or item0 == null
			or not item0.is_visible_in_tree()
		):
			card_all_tabs_ok = false
			break
	if card_all_tabs_ok:
		_ok("CardColumn visible sur tous les onglets")
	else:
		_fail("CardColumn visible sur tous les onglets")

	## CurrencyRow / TabBar dans la colonne droite (à droite de la carte, Currency au-dessus des onglets).
	await _mouse_click(tab_principal)
	await process_frame
	await process_frame
	var currency_row: Control = detail.find_child("CurrencyRow", true, false) as Control
	var tab_bar: Control = detail.find_child("TabBar", true, false) as Control
	var right_col: Control = detail.find_child("RightColumn", true, false) as Control
	var hero_card: Control = detail.find_child("HeroCard", true, false) as Control
	if currency_row == null or tab_bar == null or card_col == null or hero_card == null or right_col == null:
		_fail("CurrencyRow/TabBar dans colonne droite")
	else:
		var card_rect: Rect2 = hero_card.get_global_rect()
		var cur_rect: Rect2 = currency_row.get_global_rect()
		var tab_rect: Rect2 = tab_bar.get_global_rect()
		var card_right: float = card_rect.position.x + card_rect.size.x
		var cur_left: float = cur_rect.position.x
		var tab_left: float = tab_rect.position.x
		var y_near_card: bool = absf(cur_rect.position.y - card_rect.position.y) <= 8.0
		var cur_above_tabs: bool = cur_rect.position.y + cur_rect.size.y <= tab_rect.position.y + 2.0
		if cur_left >= card_right - 1.0 and tab_left >= card_right - 1.0 and y_near_card and cur_above_tabs:
			_ok("CurrencyRow/TabBar dans colonne droite")
		else:
			_fail(
				"CurrencyRow/TabBar dans colonne droite (cur_x=%.1f tab_x=%.1f card_r=%.1f dy=%.1f)"
				% [cur_left, tab_left, card_right, cur_rect.position.y - card_rect.position.y]
			)

		## CurrencyRow centrée horizontalement dans RightColumn.
		var right_rect: Rect2 = right_col.get_global_rect()
		var cur_center_x: float = cur_rect.position.x + cur_rect.size.x * 0.5
		var right_center_x: float = right_rect.position.x + right_rect.size.x * 0.5
		## Les enfants monnaies sont centrés ; CurrencyRow elle-même remplit la largeur.
		var gold_wrap: Control = detail.find_child("CurrencyGold", true, false) as Control
		var art_wrap: Control = detail.find_child("CurrencyArtifacts", true, false) as Control
		if gold_wrap != null and art_wrap != null:
			var group_left: float = gold_wrap.get_global_rect().position.x
			var art_r: Rect2 = art_wrap.get_global_rect()
			var group_right: float = art_r.position.x + art_r.size.x
			var group_center: float = (group_left + group_right) * 0.5
			if absf(group_center - right_center_x) <= 12.0:
				_ok("CurrencyRow centrée dans colonne droite")
			else:
				_fail(
					"CurrencyRow centrée dans colonne droite (group_cx=%.1f right_cx=%.1f)"
					% [group_center, right_center_x]
				)
		else:
			if absf(cur_center_x - right_center_x) <= 12.0:
				_ok("CurrencyRow centrée dans colonne droite")
			else:
				_fail("CurrencyRow centrée dans colonne droite")

	## CloseButton toujours cliquable
	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	if close_btn == null:
		_fail("× ferme la fiche (currencies/tabs)")
	else:
		await _mouse_click(close_btn)
		await process_frame
		if not _is_detail_open(detail):
			_ok("× ferme la fiche (currencies/tabs)")
		else:
			_fail("× ferme la fiche (currencies/tabs)")

	## PV / endurance inchangés
	detail.call("open_hero", chef)
	await process_frame
	var hp: Label = detail.find_child("HpRow", true, false).find_child("ValueLabel", true, false) as Label
	var stam: Label = (
		detail.find_child("StaminaRow", true, false).find_child("ValueLabel", true, false) as Label
	)
	if hp != null and hp.text == "90 / 90" and stam != null and stam.text == "100 / 100":
		_ok("PV/endurance toujours 90/100 après monnaies/onglets")
	else:
		_fail("PV/endurance toujours 90/100 après monnaies/onglets (hp=%s stam=%s)" % [hp.text if hp else "null", stam.text if stam else "null"])

	## is_group_leader
	if bool(_gs.call("is_group_leader", chef)) and not bool(_gs.call("is_group_leader", non_chef)):
		_ok("GameState.is_group_leader chef / non-chef")
	else:
		_fail("GameState.is_group_leader chef / non-chef")

	detail.call("close_panel")
	await process_frame


func _check_personality_and_class_tab_icon(detail: Control, portrait_row: HBoxContainer) -> void:
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("héros pour TabClassIcon")
		return
	var hero0: GameState.Hero = heroes[0] as GameState.Hero
	detail.call("open_hero", hero0)
	await process_frame
	await process_frame

	var tab_classe: Button = detail.find_child("Tab_classe", true, false) as Button
	var tab_race: Button = detail.find_child("Tab_race", true, false) as Button
	var tab_icon: TextureRect = detail.find_child("TabClassIcon", true, false) as TextureRect
	if tab_classe == null or tab_race == null or tab_icon == null:
		_fail("Tab_classe / Tab_race / TabClassIcon présents")
		return
	_ok("Tab_classe / Tab_race / TabClassIcon présents")

	## Classes connues + mapping magicien → mage.png.
	var class_cases: Array[Dictionary] = [
		{"classe": "tank", "file": "tank.png"},
		{"classe": "mdps", "file": "mdps.png"},
		{"classe": "rdps", "file": "rdps.png"},
		{"classe": "assassin", "file": "assassin.png"},
		{"classe": "magicien", "file": "mage.png"},
		{"classe": "support", "file": "support.png"},
	]
	var textures_ok := true
	for case in class_cases:
		hero0.classe = str(case["classe"])
		hero0.recompute_stats()
		detail.call("open_hero", hero0)
		await process_frame
		await process_frame
		var want_path: String = "res://assets/icons/classes/%s" % str(case["file"])
		var want_tex: Texture2D = load(want_path) as Texture2D if ResourceLoader.exists(want_path) else null
		if (
			tab_icon.texture == null
			or want_tex == null
			or tab_icon.texture != want_tex
			or not tab_icon.visible
		):
			textures_ok = false
			_fail("TabClassIcon texture %s" % case["classe"])
	if textures_ok:
		_ok("TabClassIcon textures pour 6 classes")

	## Position : à droite du texte CLASSE, à gauche de RACE, centré verticalement.
	hero0.classe = "mdps"
	hero0.recompute_stats()
	detail.call("open_hero", hero0)
	await process_frame
	await process_frame
	await process_frame

	var btn_r: Rect2 = tab_classe.get_global_rect()
	var icon_r: Rect2 = tab_icon.get_global_rect()
	var race_r: Rect2 = tab_race.get_global_rect()
	var font: Font = tab_classe.get_theme_font("font")
	var font_size: int = tab_classe.get_theme_font_size("font_size")
	var text_w: float = font.get_string_size(tab_classe.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var text_start_x: float = btn_r.position.x + 10.0
	var text_end_x: float = text_start_x + text_w
	var icon_end_x: float = icon_r.position.x + icon_r.size.x
	var btn_cy: float = btn_r.position.y + btn_r.size.y * 0.5
	var icon_cy: float = icon_r.position.y + icon_r.size.y * 0.5
	var pos_ok: bool = (
		icon_r.position.x >= text_end_x - 2.0
		and icon_end_x <= race_r.position.x + 1.0
		and absf(icon_cy - btn_cy) <= 2.0
	)
	if pos_ok:
		_ok("TabClassIcon à droite du texte, avant RACE, centré verticalement")
	else:
		_fail(
			"TabClassIcon position (icon_x=%.1f text_end=%.1f icon_end=%.1f race_x=%.1f dy=%.2f)"
			% [icon_r.position.x, text_end_x, icon_end_x, race_r.position.x, absf(icon_cy - btn_cy)]
		)

	## Autres onglets toujours après CLASSE sans chevauchement anormal.
	var tab_principal: Button = detail.find_child("Tab_principal", true, false) as Button
	var tab_skin: Button = detail.find_child("Tab_skin", true, false) as Button
	if (
		tab_principal != null
		and tab_skin != null
		and tab_principal.get_global_rect().position.x < btn_r.position.x
		and race_r.position.x >= btn_r.position.x + btn_r.size.x - 2.0
		and tab_skin.get_global_rect().position.x >= race_r.position.x + race_r.size.x - 2.0
	):
		_ok("ordre onglets PRINCIPAL|CLASSE|RACE|SKIN intact")
	else:
		_fail("ordre onglets PRINCIPAL|CLASSE|RACE|SKIN intact")

	## Change avec un autre héros (tank = prince).
	if heroes.size() >= 2:
		var hero1: GameState.Hero = heroes[1] as GameState.Hero
		detail.call("open_hero", hero1)
		await process_frame
		await process_frame
		var tank_path := "res://assets/icons/classes/tank.png"
		var tank_tex: Texture2D = load(tank_path) as Texture2D if ResourceLoader.exists(tank_path) else null
		if tab_icon.texture != null and tank_tex != null and tab_icon.texture == tank_tex:
			_ok("TabClassIcon change avec héros (tank)")
		else:
			_fail("TabClassIcon change avec héros (tank)")

	## Classe inconnue → pas d'icône ; fermeture → pas d'icône.
	hero0.classe = "inconnue"
	hero0.recompute_stats()
	detail.call("open_hero", hero0)
	await process_frame
	await process_frame
	if tab_icon.texture == null or not tab_icon.visible:
		_ok("TabClassIcon vide pour classe inconnue")
	else:
		_fail("TabClassIcon vide pour classe inconnue")
	hero0.classe = "mdps"
	hero0.recompute_stats()

	detail.call("close_panel")
	await process_frame
	await process_frame
	if tab_icon.texture == null or not tab_icon.visible:
		_ok("TabClassIcon vide sans héros")
	else:
		_fail("TabClassIcon vide sans héros")


func _check_passive_traits_zones(detail: Control) -> void:
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("traits passifs : héros disponibles")
		return
	var hero: GameState.Hero = heroes[0] as GameState.Hero

	## Héros par défaut : tableaux vides.
	if hero.permanent_traits.is_empty() and hero.temporary_traits.is_empty():
		_ok("héros défaut permanent_traits/temporary_traits vides")
	else:
		_fail("héros défaut permanent_traits/temporary_traits vides")

	detail.call("open_hero", hero)
	await process_frame
	await process_frame

	var perm_zone: Control = detail.find_child("PermanentTraitsZone", true, false) as Control
	var temp_zone: Control = detail.find_child("TemporaryTraitsZone", true, false) as Control
	var sep: Control = detail.find_child("TraitsSeparator", true, false) as Control
	var section: Control = detail.find_child("PassiveTraitsSection", true, false) as Control
	var page_principal: Control = detail.find_child("Page_principal", true, false) as Control
	var body: Control = detail.find_child("Body", true, false) as Control
	var hero_card: Control = detail.find_child("HeroCard", true, false) as Control
	var stats_title: Control = detail.find_child("StatsTitle", true, false) as Control
	var personality: Control = detail.find_child("PersonalityTitle", true, false) as Control

	if perm_zone != null and temp_zone != null and sep != null and section != null:
		_ok("PermanentTraitsZone / TemporaryTraitsZone / TraitsSeparator présents")
	else:
		_fail("PermanentTraitsZone / TemporaryTraitsZone / TraitsSeparator présents")

	if (
		section != null
		and section.is_visible_in_tree()
		and perm_zone != null
		and perm_zone.is_visible_in_tree()
		and temp_zone != null
		and temp_zone.is_visible_in_tree()
	):
		_ok("zones traits visibles sur PRINCIPAL")
	else:
		_fail("zones traits visibles sur PRINCIPAL")

	## Sous Statistiques/Personnalité, à droite de la carte portrait.
	if section != null and body != null and hero_card != null and stats_title != null and personality != null:
		var sec_r: Rect2 = section.get_global_rect()
		var body_r: Rect2 = body.get_global_rect()
		var card_r: Rect2 = hero_card.get_global_rect()
		var stats_r: Rect2 = stats_title.get_global_rect()
		var pers_r: Rect2 = personality.get_global_rect()
		var under_body: bool = sec_r.position.y >= body_r.position.y + body_r.size.y - 4.0
		var under_titles: bool = (
			sec_r.position.y >= stats_r.position.y + 8.0 and sec_r.position.y >= pers_r.position.y + 8.0
		)
		var right_of_card: bool = sec_r.position.x >= card_r.position.x + card_r.size.x - 2.0
		if under_body and under_titles and right_of_card:
			_ok("traits sous Body/titres et à droite de la carte")
		else:
			_fail(
				"traits sous Body/titres et à droite de la carte (under_body=%s under_titles=%s right=%s)"
				% [under_body, under_titles, right_of_card]
			)
	else:
		_fail("traits sous Body/titres et à droite de la carte")

	## Permanents à gauche des temporaires, côte à côte.
	if perm_zone != null and temp_zone != null and sep != null:
		var p_r: Rect2 = perm_zone.get_global_rect()
		var t_r: Rect2 = temp_zone.get_global_rect()
		var s_r: Rect2 = sep.get_global_rect()
		var side_by_side: bool = absf(p_r.position.y - t_r.position.y) <= 8.0
		var order_ok: bool = (
			p_r.position.x + p_r.size.x <= s_r.position.x + 2.0
			and s_r.position.x + s_r.size.x <= t_r.position.x + 2.0
		)
		if side_by_side and order_ok:
			_ok("permanents | séparateur | temporaires côte à côte")
		else:
			_fail(
				"permanents | séparateur | temporaires côte à côte (side=%s order=%s)"
				% [side_by_side, order_ok]
			)
	else:
		_fail("permanents | séparateur | temporaires côte à côte")

	## Masquage hors PRINCIPAL.
	var tab_classe: Button = detail.find_child("Tab_classe", true, false) as Button
	var tab_principal: Button = detail.find_child("Tab_principal", true, false) as Button
	if tab_classe != null:
		await _mouse_click(tab_classe)
		await process_frame
		await process_frame
		var hidden_ok: bool = (
			section == null
			or not section.is_visible_in_tree()
			or (page_principal != null and not page_principal.visible)
		)
		if hidden_ok:
			_ok("zones traits masquées hors PRINCIPAL")
		else:
			_fail("zones traits masquées hors PRINCIPAL")
	else:
		_fail("zones traits masquées hors PRINCIPAL")

	if tab_principal != null:
		await _mouse_click(tab_principal)
		await process_frame
		await process_frame
		if section != null and section.is_visible_in_tree() and page_principal != null and page_principal.visible:
			_ok("zones traits visibles au retour PRINCIPAL")
		else:
			_fail("zones traits visibles au retour PRINCIPAL")
	else:
		_fail("zones traits visibles au retour PRINCIPAL")

	## Ajouter un trait permanent + temporaire, rafraîchir, vérifier icônes/tooltips.
	hero.permanent_traits = [
		{
			"id": "test_perm",
			"name": "Gardien",
			"icon_path": "",
			"description": "Trait permanent de test",
		}
	]
	hero.temporary_traits = [
		{
			"id": "test_temp",
			"name": "Bénédiction",
			"icon_path": "",
			"description": "Trait temporaire de test",
		}
	]
	detail.call("_refresh_all")
	await process_frame
	await process_frame

	var perm_icons: Control = detail.find_child("PermanentTraitsIcons", true, false) as Control
	var temp_icons: Control = detail.find_child("TemporaryTraitsIcons", true, false) as Control
	var perm_icon: Control = null
	var temp_icon: Control = null
	if perm_icons != null:
		perm_icon = perm_icons.find_child("TraitIcon0", true, false) as Control
	if temp_icons != null:
		temp_icon = temp_icons.find_child("TraitIcon0", true, false) as Control

	var perm_tip_ok := false
	var temp_tip_ok := false
	var nodes: Dictionary = _popup_nodes(detail)
	var popup: Control = nodes.get("popup") as Control
	var title_lbl: Label = nodes.get("title") as Label
	var body_lbl: Label = nodes.get("body") as Label
	if perm_icon != null:
		perm_tip_ok = str(perm_icon.tooltip_text).strip_edges() == ""
		perm_icon.mouse_entered.emit()
		await process_frame
		await process_frame
		perm_tip_ok = (
			perm_tip_ok
			and popup != null
			and popup.visible
			and title_lbl != null
			and title_lbl.text.contains("Gardien")
			and body_lbl != null
			and body_lbl.text.contains("Trait permanent de test")
		)
		perm_icon.mouse_exited.emit()
		await process_frame
	if temp_icon != null:
		temp_tip_ok = str(temp_icon.tooltip_text).strip_edges() == ""
		temp_icon.mouse_entered.emit()
		await process_frame
		await process_frame
		temp_tip_ok = (
			temp_tip_ok
			and popup != null
			and popup.visible
			and title_lbl != null
			and title_lbl.text.contains("Bénédiction")
			and body_lbl != null
			and body_lbl.text.contains("Trait temporaire de test")
		)
		temp_icon.mouse_exited.emit()
		await process_frame

	if perm_icon != null and temp_icon != null and perm_tip_ok and temp_tip_ok:
		_ok("icônes traits dans les bonnes zones + hover détail")
	else:
		_fail(
			"icônes traits dans les bonnes zones + hover détail (perm=%s temp=%s tip_p=%s tip_t=%s)"
			% [perm_icon != null, temp_icon != null, perm_tip_ok, temp_tip_ok]
		)

	## Remettre à vide pour ne pas polluer les autres tests.
	hero.permanent_traits = []
	hero.temporary_traits = []
	detail.call("_refresh_all")
	await process_frame

	## PV / Endurance + × toujours cliquable.
	var hp: Label = detail.find_child("HpRow", true, false).find_child("ValueLabel", true, false) as Label
	var stam: Label = (
		detail.find_child("StaminaRow", true, false).find_child("ValueLabel", true, false) as Label
	)
	if hp != null and hp.text == "90 / 90" and stam != null and stam.text == "100 / 100":
		_ok("PV/endurance toujours 90/100 après traits passifs")
	else:
		_fail("PV/endurance toujours 90/100 après traits passifs (hp=%s stam=%s)" % [hp.text if hp else "null", stam.text if stam else "null"])

	var close_btn: Button = detail.find_child("CloseButton", true, false) as Button
	if close_btn == null:
		_fail("× ferme la fiche (traits passifs)")
	else:
		await _mouse_click(close_btn)
		await process_frame
		if not _is_detail_open(detail):
			_ok("× ferme la fiche (traits passifs)")
		else:
			_fail("× ferme la fiche (traits passifs)")


func _check_hover_detail_popup(detail: Control) -> void:
	var heroes: Array = _active_heroes()
	if heroes.is_empty():
		_fail("hover détail : héros actif")
		return
	var hero: GameState.Hero = heroes[0] as GameState.Hero
	detail.call("open_hero", hero)
	await process_frame
	await process_frame

	if _count_named(detail, "HoverDetailPopup") != 1:
		_fail("un seul HoverDetailPopup dans l'arbre")
		return
	_ok("un seul HoverDetailPopup dans l'arbre")

	var nodes: Dictionary = _popup_nodes(detail)
	var popup: Control = nodes.get("popup") as Control
	var title_lbl: Label = nodes.get("title") as Label
	var body_lbl: Label = nodes.get("body") as Label
	if popup == null or title_lbl == null or body_lbl == null:
		_fail("HoverDetailPopup titre/corps présents")
		return
	_ok("HoverDetailPopup titre/corps présents")

	var ignore_ok := popup.mouse_filter == Control.MOUSE_FILTER_IGNORE
	for child in _collect_all_controls(popup):
		if (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			ignore_ok = false
			break
	if ignore_ok:
		_ok("HoverDetailPopup mouse_filter IGNORE")
	else:
		_fail("HoverDetailPopup mouse_filter IGNORE")

	## Item occupé : Gourde.
	hero.item_slots[0] = {
		"id": "gourde",
		"name": "Gourde",
		"icon_path": "res://assets/cards/bonus_gourde.png",
		"effect_text": "+10 Cargo",
		"lifetime": -1,
		"stat_bonuses": {"cargo": 10},
	}
	detail.call("_refresh_all")
	await process_frame
	await process_frame

	var slot0: Control = detail.find_child("ItemSlot0", true, false) as Control
	var icon0: TextureRect = slot0.find_child("ItemIcon", true, false) as TextureRect if slot0 else null
	var no_labels := true
	if slot0 != null:
		for lbl in _collect_labels(slot0):
			if (lbl as CanvasItem).visible:
				no_labels = false
	var icon_ok := (
		icon0 != null
		and icon0.visible
		and icon0.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED
	)
	if no_labels and icon_ok:
		_ok("case item : image seule sans label")
	else:
		_fail("case item : image seule sans label")

	slot0.mouse_entered.emit()
	await process_frame
	await process_frame
	var item_stat_block: Control = popup.find_child("StatBlock", true, false) as Control
	var item_hover_ok := (
		popup.visible
		and title_lbl.text == "Gourde"
		and body_lbl.text == "+10 Cargo"
		and body_lbl.text.find("[Objet]") < 0
		and body_lbl.visible
		and (item_stat_block == null or not item_stat_block.visible)
	)
	if item_hover_ok:
		_ok("survol item : popup Gourde / +10 Cargo")
	else:
		_fail("survol item : popup Gourde / +10 Cargo")

	var vp: Rect2 = detail.get_viewport().get_visible_rect()
	var pr: Rect2 = popup.get_global_rect()
	var in_vp := vp.encloses(pr) or (vp.position <= pr.position and pr.end <= vp.end)
	## Clamp strict : coins du popup dans le viewport.
	var clamp_ok := (
		pr.position.x >= vp.position.x - 0.5
		and pr.position.y >= vp.position.y - 0.5
		and pr.end.x <= vp.end.x + 0.5
		and pr.end.y <= vp.end.y + 0.5
	)
	if clamp_ok:
		_ok("popup dans le viewport")
	else:
		_fail("popup dans le viewport (pr=%s vp=%s in=%s)" % [pr, vp, in_vp])

	slot0.mouse_exited.emit()
	await process_frame
	if not popup.visible:
		_ok("mouse_exited masque le popup")
	else:
		_fail("mouse_exited masque le popup")

	## Case vide : pas de popup.
	var slot1: Control = detail.find_child("ItemSlot1", true, false) as Control
	if slot1 != null:
		slot1.mouse_entered.emit()
		await process_frame
		await process_frame
		if not popup.visible:
			_ok("case vide : pas de popup")
		else:
			_fail("case vide : pas de popup")
			popup.visible = false

	## Fantôme trait : pas de popup.
	hero.permanent_traits = []
	hero.temporary_traits = []
	detail.call("_refresh_all")
	await process_frame
	var ghost: Control = detail.find_child("TraitGhost0", true, false) as Control
	if ghost != null:
		ghost.mouse_entered.emit()
		await process_frame
		if not popup.visible:
			_ok("fantôme trait : pas de popup")
		else:
			_fail("fantôme trait : pas de popup")
			popup.visible = false
	else:
		_fail("fantôme trait : pas de popup")

	## Stats (layout structuré : total en bas + séparateur + description, pas HoverDetailBody).
	var force_row: Control = detail.find_child("Stat_force", true, false) as Control
	var cargo_row: Control = detail.find_child("Stat_cargo", true, false) as Control
	var force_ok := false
	var cargo_ok := false
	var desc_lbl: Label = nodes.get("desc") as Label
	var total_top: Label = nodes.get("total") as Label
	var stat_block: Control = nodes.get("stat_block") as Control
	var sep_top: Control = popup.find_child("StatSepTop", true, false) as Control if popup else null
	var sep_bottom: Control = popup.find_child("StatSepBottom", true, false) as Control if popup else null
	if force_row != null:
		force_row.mouse_entered.emit()
		await process_frame
		await process_frame
		desc_lbl = popup.find_child("StatDescription", true, false) as Label
		total_top = popup.find_child("StatTotal", true, false) as Label
		var final_row: Control = popup.find_child("StatFinalTotal", true, false) as Control
		var final_amount: Label = (
			final_row.find_child("StatAmount", true, false) as Label if final_row else null
		)
		stat_block = popup.find_child("StatBlock", true, false) as Control
		sep_top = popup.find_child("StatSepTop", true, false) as Control
		sep_bottom = popup.find_child("StatSepBottom", true, false) as Control
		var grid: Control = popup.find_child("StatBreakdownGrid", true, false) as Control
		var last_is_total := false
		var rule_before_total := false
		if grid != null and grid.get_child_count() >= 2:
			last_is_total = str(grid.get_child(grid.get_child_count() - 1).name) == "StatFinalTotal"
			rule_before_total = str(grid.get_child(grid.get_child_count() - 2).name).begins_with(
				"StatRule_"
			)
		force_ok = (
			popup.visible
			and title_lbl.text == "Strength"
			and desc_lbl != null
			and desc_lbl.text.contains(StatDescriptions.for_key("force").substr(0, 12))
			and final_amount != null
			and final_amount.text.strip_edges() != ""
			and final_amount.text.find("Total :") < 0
			and (total_top == null or not total_top.visible)
			and (sep_top == null or not sep_top.visible)
			and body_lbl != null
			and not body_lbl.visible
			and stat_block != null
			and stat_block.visible
			and sep_bottom != null
			and sep_bottom.visible
			and last_is_total
			and rule_before_total
		)
		force_row.mouse_exited.emit()
		await process_frame
	if cargo_row != null:
		cargo_row.mouse_entered.emit()
		await process_frame
		await process_frame
		desc_lbl = popup.find_child("StatDescription", true, false) as Label
		cargo_ok = (
			popup.visible
			and title_lbl.text == "Cargo"
			and desc_lbl != null
			and desc_lbl.text.contains("food-carrying")
		)
		## Élément proche du bord : forcer une position et revérifier le clamp.
		cargo_row.global_position = Vector2(vp.end.x - 20.0, vp.end.y - 20.0)
		cargo_row.mouse_entered.emit()
		await process_frame
		await process_frame
		pr = popup.get_global_rect()
		var edge_ok := (
			pr.position.x >= vp.position.x - 0.5
			and pr.position.y >= vp.position.y - 0.5
			and pr.end.x <= vp.end.x + 0.5
			and pr.end.y <= vp.end.y + 0.5
		)
		if edge_ok:
			_ok("popup clampé près du bord")
		else:
			_fail("popup clampé près du bord")
		cargo_row.mouse_exited.emit()
		await process_frame
	if force_ok and cargo_ok:
		_ok("survol stats Force/Cargo : même popup")
	else:
		_fail("survol stats Force/Cargo : même popup (f=%s c=%s)" % [force_ok, cargo_ok])

	## Fermeture fiche masque le popup.
	if force_row != null:
		force_row.mouse_entered.emit()
		await process_frame
		await process_frame
	detail.call("close_panel")
	await process_frame
	if popup == null or not popup.visible:
		_ok("close_panel masque le popup")
	else:
		_fail("close_panel masque le popup")

	## Nettoyage item de test.
	hero.item_slots[0] = ""


func _collect_all_controls(node: Node) -> Array:
	var out: Array = []
	if node is Control:
		out.append(node)
	for child in node.get_children():
		out.append_array(_collect_all_controls(child))
	return out
