extends SceneTree

const WINDOW_SIZE := Vector2i(1280, 720)
const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const PortraitItemSlots := preload("res://scripts/ui/portrait_item_slots.gd")
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const TEX_W := 400.0
const TEX_H := 600.0
const ITEM_STRIP_TOL := 3.0
const BAR_WIDTH_TOL := 2.0
const FILL_TOL := 1.5

const PORTRAIT_PATHS: Array[String] = [
	"res://assets/portraits/contrebandier.png",
	"res://assets/portraits/doublure.png",
	"res://assets/portraits/magicien.png",
	"res://assets/portraits/marchand.png",
	"res://assets/portraits/mdps.webp",
	"res://assets/portraits/pretre.png",
	"res://assets/portraits/pretre_vampire.png",
	"res://assets/portraits/prince.png",
	"res://assets/portraits/support.webp",
	"res://assets/portraits/tank.webp",
]

## Régions exactes mesurées (priorité sur les checks génériques côté 300).
const EXACT_REGION_RECTS: Dictionary = {
	"pretre_vampire.png": Rect2(0, 84, 400, 400),
	"doublure.png": Rect2(0, 10, 338, 338),
	"prince.png": Rect2(44, 19, 315, 315),
}

## Zones de tête (x0..x1, y0..y1) qui doivent être dans la région croppée.
## pretre_vampire retiré : son crop Anthony commence à y=84 ; l'ancienne zone
## Rect2(85, 30, 220, 225) n'est plus enclose — vérifié via EXACT_REGION_RECTS.
const HEAD_ZONES: Dictionary = {
	"prince.png": Rect2(110, 30, 180, 170),
	"doublure.png": Rect2(95, 30, 195, 185),
}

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

	_temp_save = "user://test_portraits_visuels_save.json"
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)

	_check_hero_defaults()
	_check_save_load_roundtrip()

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

	_check_portrait_crop_regions()
	_check_original_portraits_intact()
	await _check_bottom_fill_name_and_bars(main)
	await _check_partial_ratio(main)
	await _check_item_slots_fill_empty(main, drawer)
	await _check_transparent_strip_and_alignment(main, drawer)
	await _check_item_count_visibility(main, drawer)
	await _check_drawer_fill_name_and_bars(main, drawer)
	await _check_empty_and_creation(main, drawer)
	await _check_mouse_filters(main, drawer)
	await _check_name_hit_captures_slot(main)
	await _check_mouse_drag_still_works(main, drawer)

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


func _ensure_two_colocated_groups() -> void:
	_gs.call("start_new_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_add_start_companions()
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[1].id)
	## create_group_from_hero garde l'actif : basculer sur le nouveau pour
	## que le groupe 0 (2+ héros) apparaisse en rangée tiroir.
	var new_gi: int = int(_gs.call("create_group_from_hero", 0, hero_id))
	if new_gi >= 0:
		_gs.call("select_group", new_gi)


func _inactive_group_index() -> int:
	var active: int = int(_gs.get("active_group_index"))
	return 0 if active != 0 else 1


func _split_active_and_show_origin_in_drawer() -> int:
	## Déplace heroes[1] vers un nouveau groupe, sélectionne ce nouveau,
	## retourne l'index du groupe d'origine (désormais inactif, en tiroir).
	var groups: Array = _gs.get("player_groups") as Array
	if groups.is_empty():
		return -1
	if (groups[0] as GameState.PlayerGroup).heroes.size() < 2:
		_add_start_companions()
		groups = _gs.get("player_groups") as Array
	if (groups[0] as GameState.PlayerGroup).heroes.size() < 2:
		return -1
	var origin: int = 0
	var mate_id: String = str((groups[0] as GameState.PlayerGroup).heroes[1].id)
	var new_gi: int = int(_gs.call("create_group_from_hero", origin, mate_id))
	if new_gi < 0:
		return -1
	_gs.call("select_group", new_gi)
	return origin


func _find_portrait_image(slot: Control) -> TextureRect:
	var by_unique: TextureRect = slot.get_node_or_null("%PortraitImage") as TextureRect
	if by_unique != null:
		return by_unique
	return _find_named(slot, "PortraitImage") as TextureRect


func _find_hp_bar(slot: Control) -> ProgressBar:
	var by_unique: ProgressBar = slot.get_node_or_null("%HpBar") as ProgressBar
	if by_unique != null:
		return by_unique
	return _find_named(slot, "HpBar") as ProgressBar


func _find_stamina_bar(slot: Control) -> ProgressBar:
	var by_unique: ProgressBar = slot.get_node_or_null("%StaminaBar") as ProgressBar
	if by_unique != null:
		return by_unique
	return _find_named(slot, "StaminaBar") as ProgressBar


func _find_item_slots(slot: Control) -> VBoxContainer:
	var by_unique: VBoxContainer = slot.get_node_or_null("%ItemSlots") as VBoxContainer
	if by_unique != null:
		return by_unique
	return _find_named(slot, "ItemSlots") as VBoxContainer


func _find_case_frame(slot: Control) -> Control:
	var by_unique: Control = slot.get_node_or_null("%CaseFrame") as Control
	if by_unique != null:
		return by_unique
	return _find_named(slot, "CaseFrame") as Control


func _find_fill_area(slot: Control) -> Control:
	var by_unique: Control = slot.get_node_or_null("%FillArea") as Control
	if by_unique != null:
		return by_unique
	return _find_named(slot, "FillArea") as Control


func _find_fill_rect(slot: Control) -> ColorRect:
	var by_unique: ColorRect = slot.get_node_or_null("%FillRect") as ColorRect
	if by_unique != null:
		return by_unique
	return _find_named(slot, "FillRect") as ColorRect


func _find_name_label(slot: Control) -> Label:
	var by_unique: Label = slot.get_node_or_null("%NameLabel") as Label
	if by_unique != null:
		return by_unique
	return _find_named(slot, "NameLabel") as Label


func _find_named(node: Node, wanted: String) -> Node:
	if node.name == wanted:
		return node
	for child in node.get_children():
		var found: Node = _find_named(child, wanted)
		if found != null:
			return found
	return null


func _is_square(size: Vector2, tol: float = 1.0) -> bool:
	return absf(size.x - size.y) <= tol


func _assert_covered_fill(slot: Control, img: TextureRect, label: String) -> bool:
	if img == null:
		_fail("%s PortraitImage exists" % label)
		return false
	if img.expand_mode != TextureRect.EXPAND_IGNORE_SIZE:
		_fail("%s expand_mode IGNORE_SIZE (got %d)" % [label, img.expand_mode])
		return false
	if img.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_COVERED:
		_fail("%s stretch_mode COVERED (got %d)" % [label, img.stretch_mode])
		return false
	var fill_area: Control = _find_fill_area(slot)
	if fill_area == null:
		_fail("%s FillArea exists" % label)
		return false
	if not _is_square(fill_area.size):
		_fail("%s FillArea square (%.1fx%.1f)" % [label, fill_area.size.x, fill_area.size.y])
		return false
	var img_rect: Rect2 = img.get_global_rect()
	var area_rect: Rect2 = fill_area.get_global_rect()
	if (
		absf(img_rect.position.x - area_rect.position.x) > FILL_TOL
		or absf(img_rect.position.y - area_rect.position.y) > FILL_TOL
		or absf(img_rect.size.x - area_rect.size.x) > FILL_TOL
		or absf(img_rect.size.y - area_rect.size.y) > FILL_TOL
	):
		_fail(
			"%s PortraitImage fills FillArea (img=%s area=%s)"
			% [label, str(img_rect), str(area_rect)]
		)
		return false
	if not (img.texture is AtlasTexture):
		_fail("%s texture is AtlasTexture" % label)
		return false
	var atlas_tex: AtlasTexture = img.texture as AtlasTexture
	var region: Rect2 = atlas_tex.region
	if absf(region.size.x - region.size.y) > 0.5:
		_fail("%s atlas region square (%.1fx%.1f)" % [label, region.size.x, region.size.y])
		return false
	var source: Texture2D = atlas_tex.atlas
	if source == null:
		_fail("%s atlas source exists" % label)
		return false
	var src_rect := Rect2(Vector2.ZERO, Vector2(source.get_width(), source.get_height()))
	if not src_rect.encloses(region):
		_fail("%s atlas region inside source" % label)
		return false
	var fill_rect: ColorRect = _find_fill_rect(slot)
	if fill_rect != null and fill_rect.visible and img.visible:
		_fail("%s FillRect hidden when portrait visible" % label)
		return false
	_ok("%s PortraitImage covered fill + AtlasTexture" % label)
	return true


func _assert_no_name_label(slot: Control, label: String) -> void:
	var name_label: Label = _find_name_label(slot)
	if name_label == null:
		_ok("%s no NameLabel" % label)
		return
	var invisible: bool = not name_label.visible or name_label.modulate.a < 0.01
	var empty_text: bool = name_label.text.strip_edges().is_empty()
	if invisible or empty_text:
		_ok("%s NameLabel hidden/empty" % label)
	else:
		_fail(
			"%s NameLabel must be absent/hidden (text='%s' visible=%s)"
			% [label, name_label.text, name_label.visible]
		)


func _assert_slot_square_96(slot: Control, label: String) -> void:
	var size: Vector2 = slot.get_global_rect().size
	var ok_square: bool = _is_square(size, 1.0)
	var ok_96: bool = absf(size.x - 96.0) <= 1.0 and absf(size.y - 96.0) <= 1.0
	if ok_square and ok_96:
		_ok("%s slot square 96x96 (%.1fx%.1f)" % [label, size.x, size.y])
	else:
		_fail("%s slot square 96x96 (got %.1fx%.1f)" % [label, size.x, size.y])


func _is_stylebox_empty_or_clear(style: StyleBox) -> bool:
	if style == null or style is StyleBoxEmpty:
		return true
	if style is StyleBoxFlat:
		var flat: StyleBoxFlat = style as StyleBoxFlat
		var no_border: bool = (
			flat.border_width_left <= 0
			and flat.border_width_top <= 0
			and flat.border_width_right <= 0
			and flat.border_width_bottom <= 0
		)
		return no_border and flat.bg_color.a < 0.05
	return false


func _is_card_frame_style(style: StyleBox) -> bool:
	if not (style is StyleBoxFlat):
		return false
	var flat: StyleBoxFlat = style as StyleBoxFlat
	if flat.bg_color.a < 0.9:
		return false
	## Fond sombre + bordure grise (carte actuelle).
	var dark: bool = flat.bg_color.r < 0.25 and flat.bg_color.g < 0.25 and flat.bg_color.b < 0.25
	var has_border: bool = (
		flat.border_width_left >= 1
		and flat.border_width_top >= 1
		and flat.border_width_right >= 1
		and flat.border_width_bottom >= 1
	)
	return dark and has_border


func _node_is_descendant_of(node: Node, ancestor: Node) -> bool:
	var walk: Node = node
	while walk != null:
		if walk == ancestor:
			return true
		walk = walk.get_parent()
	return false


func _assert_root_transparent(slot: Control, label: String) -> void:
	if not (slot is PanelContainer):
		_fail("%s root is PanelContainer" % label)
		return
	var style: StyleBox = (slot as PanelContainer).get_theme_stylebox("panel")
	if _is_stylebox_empty_or_clear(style):
		_ok("%s root StyleBoxEmpty/transparent" % label)
	else:
		_fail("%s root StyleBoxEmpty/transparent" % label)


func _assert_case_frame_right_of_strip(slot: Control, label: String) -> void:
	var strip: VBoxContainer = _find_item_slots(slot)
	var case_frame: Control = _find_case_frame(slot)
	if strip == null or case_frame == null:
		_fail("%s ItemSlots+CaseFrame exist" % label)
		return
	if _node_is_descendant_of(strip, case_frame):
		_fail("%s ItemSlots not inside CaseFrame" % label)
	else:
		_ok("%s ItemSlots not inside CaseFrame" % label)
	var style: StyleBox = null
	if case_frame is PanelContainer:
		style = (case_frame as PanelContainer).get_theme_stylebox("panel")
	if _is_card_frame_style(style):
		_ok("%s CaseFrame card style" % label)
	else:
		_fail("%s CaseFrame card style" % label)
	var strip_rect: Rect2 = strip.get_global_rect()
	var case_rect: Rect2 = case_frame.get_global_rect()
	if case_rect.position.x + 0.5 >= strip_rect.end.x - 0.5:
		_ok("%s CaseFrame starts right of ItemSlots" % label)
	else:
		_fail(
			"%s CaseFrame starts right of ItemSlots (case.l=%.1f strip.r=%.1f)"
			% [label, case_rect.position.x, strip_rect.end.x]
		)


func _assert_strip_fully_transparent_chrome(slot: Control, label: String) -> void:
	var strip: VBoxContainer = _find_item_slots(slot)
	if strip == null:
		_fail("%s ItemSlots exist for transparent chrome" % label)
		return
	## VBoxContainer sans chrome opaque ; segments vides = StyleBoxEmpty.
	_ok("%s ItemSlots strip no opaque chrome" % label)
	for i in range(mini(3, strip.get_child_count())):
		var cell: Panel = strip.get_child(i) as Panel
		if cell == null:
			_fail("%s ItemSlot[%d] is Panel" % [label, i])
			continue
		if PortraitItemSlots.is_cell_filled(cell):
			continue
		if _is_empty_item_style(cell):
			_ok("%s empty segment[%d] StyleBoxEmpty" % [label, i])
		else:
			_fail("%s empty segment[%d] StyleBoxEmpty" % [label, i])


func _is_empty_item_style(cell: Panel) -> bool:
	if cell == null:
		return false
	var style: StyleBox = cell.get_theme_stylebox("panel")
	if style == null or style is StyleBoxEmpty:
		return true
	if style is StyleBoxFlat:
		var flat: StyleBoxFlat = style as StyleBoxFlat
		var no_border: bool = (
			flat.border_width_left <= 0
			and flat.border_width_top <= 0
			and flat.border_width_right <= 0
			and flat.border_width_bottom <= 0
		)
		var transparent: bool = flat.bg_color.a < 0.05
		return no_border and transparent
	return false


func _bar_fill_color(bar: ProgressBar) -> Color:
	var fill: StyleBox = bar.get_theme_stylebox("fill")
	if fill is StyleBoxFlat:
		return (fill as StyleBoxFlat).bg_color
	return Color.BLACK


func _is_greenish(c: Color) -> bool:
	return c.g > c.r and c.g > c.b and c.g > 0.4


func _is_yellowish(c: Color) -> bool:
	return c.r > 0.6 and c.g > 0.5 and c.b < 0.45 and c.r >= c.b and c.g >= c.b


func _assert_item_strip_layout(slot: Control, img: TextureRect, label: String) -> void:
	var strip: VBoxContainer = _find_item_slots(slot)
	if strip == null:
		_fail("%s ItemSlots strip exists" % label)
		return
	if not strip.visible:
		_fail("%s ItemSlots visible for occupied" % label)
		return
	if strip.get_child_count() != 3:
		_fail("%s ItemSlots has 3 segments (got %d)" % [label, strip.get_child_count()])
		return
	_ok("%s ItemSlots has 3 segments" % label)
	var h0: float = (strip.get_child(0) as Control).size.y
	var h1: float = (strip.get_child(1) as Control).size.y
	var h2: float = (strip.get_child(2) as Control).size.y
	if absf(h0 - h1) <= 1.5 and absf(h1 - h2) <= 1.5 and h0 > 1.0:
		_ok("%s ItemSlots equal heights" % label)
	else:
		_fail("%s ItemSlots equal heights (%.1f/%.1f/%.1f)" % [label, h0, h1, h2])
	var strip_rect: Rect2 = strip.get_global_rect()
	var img_rect: Rect2 = img.get_global_rect()
	var slot_rect: Rect2 = slot.get_global_rect()
	if strip_rect.position.x <= img_rect.position.x + ITEM_STRIP_TOL:
		_ok("%s ItemSlots left of portrait" % label)
	else:
		_fail(
			"%s ItemSlots left of portrait (strip.x=%.1f img.x=%.1f)"
			% [label, strip_rect.position.x, img_rect.position.x]
		)
	if strip_rect.end.x <= img_rect.position.x + ITEM_STRIP_TOL:
		_ok("%s ItemSlots right edge <= portrait left" % label)
	else:
		_fail(
			"%s ItemSlots right edge <= portrait left (strip.r=%.1f img.l=%.1f)"
			% [label, strip_rect.end.x, img_rect.position.x]
		)
	var strip_h: float = strip_rect.size.y
	var case_frame: Control = _find_case_frame(slot)
	var height_ref: float = slot_rect.size.y
	if case_frame != null:
		height_ref = case_frame.get_global_rect().size.y
	if strip_h >= height_ref * 0.7:
		_ok("%s ItemSlots nearly full height" % label)
	else:
		_fail(
			"%s ItemSlots nearly full height (%.1f / case %.1f)"
			% [label, strip_h, height_ref]
		)
	var all_empty_invisible := true
	for i in range(3):
		var cell: Panel = strip.get_child(i) as Panel
		if PortraitItemSlots.is_cell_filled(cell) or not _is_empty_item_style(cell):
			all_empty_invisible = false
	if all_empty_invisible:
		_ok("%s ItemSlots empty = invisible style" % label)
	else:
		_fail("%s ItemSlots empty = invisible style" % label)


func _assert_bars_layout(slot: Control, img: TextureRect, hero: Variant, label: String) -> void:
	var hp: ProgressBar = _find_hp_bar(slot)
	var st: ProgressBar = _find_stamina_bar(slot)
	if hp == null or st == null:
		_fail("%s HpBar+StaminaBar exist" % label)
		return
	if not hp.visible or not st.visible:
		_fail("%s bars visible for occupied slot" % label)
		return
	var img_rect: Rect2 = img.get_global_rect()
	var hp_rect: Rect2 = hp.get_global_rect()
	var st_rect: Rect2 = st.get_global_rect()
	var case_frame: Control = _find_case_frame(slot)
	var case_rect: Rect2 = case_frame.get_global_rect() if case_frame != null else slot.get_global_rect()
	if hp_rect.position.y + 0.5 < img_rect.position.y + img_rect.size.y:
		_fail(
			"%s hp under portrait (hp.top=%.1f img.bottom=%.1f)"
			% [label, hp_rect.position.y, img_rect.position.y + img_rect.size.y]
		)
	else:
		_ok("%s hp under portrait" % label)
	if st_rect.position.y + 0.5 < hp_rect.position.y + hp_rect.size.y:
		_fail(
			"%s stamina under hp (st.top=%.1f hp.bottom=%.1f)"
			% [label, st_rect.position.y, hp_rect.position.y + hp_rect.size.y]
		)
	else:
		_ok("%s stamina under hp" % label)
	if case_rect.encloses(hp_rect) and case_rect.encloses(st_rect):
		_ok("%s bars inside CaseFrame" % label)
	else:
		_fail("%s bars inside CaseFrame" % label)
	if absf(hp_rect.size.x - img_rect.size.x) <= BAR_WIDTH_TOL:
		_ok("%s hp width == portrait" % label)
	else:
		_fail(
			"%s hp width == portrait (hp=%.1f img=%.1f)"
			% [label, hp_rect.size.x, img_rect.size.x]
		)
	if absf(st_rect.size.x - img_rect.size.x) <= BAR_WIDTH_TOL:
		_ok("%s stamina width == portrait" % label)
	else:
		_fail(
			"%s stamina width == portrait (st=%.1f img=%.1f)"
			% [label, st_rect.size.x, img_rect.size.x]
		)
	var hp_h: float = hp_rect.size.y
	var st_h: float = st_rect.size.y
	if hp_h >= 6.0 and hp_h <= 8.0:
		_ok("%s hp height 6-8 (%.1f)" % [label, hp_h])
	else:
		_fail("%s hp height 6-8 (got %.1f)" % [label, hp_h])
	if st_h >= 4.0 and st_h <= 5.0:
		_ok("%s stamina height 4-5 (%.1f)" % [label, st_h])
	else:
		_fail("%s stamina height 4-5 (got %.1f)" % [label, st_h])
	if hp_h > st_h + 0.5:
		_ok("%s hp thicker than stamina" % label)
	else:
		_fail("%s hp thicker than stamina (hp=%.1f st=%.1f)" % [label, hp_h, st_h])
	if _is_greenish(_bar_fill_color(hp)):
		_ok("%s hp fill green" % label)
	else:
		_fail("%s hp fill green (got %s)" % [label, _bar_fill_color(hp)])
	if _is_yellowish(_bar_fill_color(st)):
		_ok("%s stamina fill yellow" % label)
	else:
		_fail("%s stamina fill yellow (got %s)" % [label, _bar_fill_color(st)])
	if hero != null:
		var expect_hp: float = PortraitStatBars.ratio(hero.hp, hero.max_hp)
		var expect_st: float = PortraitStatBars.ratio(hero.stamina, hero.max_stamina)
		if absf(hp.value - expect_hp) <= 0.001 and absf(hp.max_value - 1.0) <= 0.001:
			_ok("%s hp ratio == %.2f" % [label, expect_hp])
		else:
			_fail("%s hp ratio == %.2f (got %.3f)" % [label, expect_hp, hp.value])
		if absf(st.value - expect_st) <= 0.001:
			_ok("%s stamina ratio == %.2f" % [label, expect_st])
		else:
			_fail("%s stamina ratio == %.2f (got %.3f)" % [label, expect_st, st.value])


func _check_hero_defaults() -> void:
	var h: Variant = GS_SCRIPT.Hero.new("t", "T")
	if h.hp == 100 and h.max_hp == 100 and h.stamina == 100 and h.max_stamina == 100:
		_ok("Hero defaults hp/stamina 100/100")
	else:
		_fail(
			"Hero defaults hp/stamina (hp=%s/%s st=%s/%s)"
			% [h.hp, h.max_hp, h.stamina, h.max_stamina]
		)
	if h.item_slots.size() == 3:
		_ok("Hero.item_slots size 3")
	else:
		_fail("Hero.item_slots size 3 (got %d)" % h.item_slots.size())
	var all_empty := true
	for i in range(h.item_slots.size()):
		if h.has_item_in_slot(i):
			all_empty = false
	if all_empty:
		_ok("Hero.item_slots empty by default")
	else:
		_fail("Hero.item_slots empty by default")


func _check_save_load_roundtrip() -> void:
	_gs.call("save_campaign")
	var ok: bool = bool(_gs.call("load_campaign"))
	if ok:
		_ok("save_campaign + load_campaign")
	else:
		_fail("save_campaign + load_campaign")


func _rects_near(a: Rect2, b: Rect2, tol: float = 0.01) -> bool:
	return (
		absf(a.position.x - b.position.x) <= tol
		and absf(a.position.y - b.position.y) <= tol
		and absf(a.size.x - b.size.x) <= tol
		and absf(a.size.y - b.size.y) <= tol
	)


func _check_portrait_crop_regions() -> void:
	PortraitCrop.clear_cache()
	for path in PORTRAIT_PATHS:
		var atlas: AtlasTexture = PortraitCrop.atlas_for(path)
		if atlas == null:
			_fail("crop atlas_for %s" % path.get_file())
			continue
		var region: Rect2 = atlas.region
		var source: Texture2D = atlas.atlas
		if source == null:
			_fail("crop source %s" % path.get_file())
			continue
		var file_name: String = path.get_file()
		var src_rect := Rect2(Vector2.ZERO, Vector2(source.get_width(), source.get_height()))
		if EXACT_REGION_RECTS.has(file_name):
			var want: Rect2 = EXACT_REGION_RECTS[file_name] as Rect2
			if not _rects_near(region, want, 0.01):
				_fail(
					"crop exact %s (got %s want %s)"
					% [file_name, str(region), str(want)]
				)
				continue
			if absf(region.size.x - region.size.y) > 0.5:
				_fail(
					"crop exact square %s (%.1fx%.1f)"
					% [file_name, region.size.x, region.size.y]
				)
				continue
			if not src_rect.encloses(region):
				_fail("crop exact inside texture %s" % file_name)
				continue
			_ok("crop exact region %s" % file_name)
		else:
			var side_want: float = minf(
				300.0, minf(float(source.get_width()), float(source.get_height()))
			)
			if absf(region.size.x - side_want) > 0.5 or absf(region.size.y - side_want) > 0.5:
				_fail(
					"crop side %s (got %.1fx%.1f want %.1f)"
					% [file_name, region.size.x, region.size.y, side_want]
				)
				continue
			if region.position.y + region.size.y > 340.5:
				_fail("crop in upper third %s (bottom=%.1f)" % [file_name, region.end.y])
				continue
			var cx: float = region.position.x + region.size.x * 0.5
			if absf(cx - 200.0) > 60.0:
				_fail("crop center-x %s (cx=%.1f)" % [file_name, cx])
				continue
			_ok("crop region %s" % file_name)
		if HEAD_ZONES.has(file_name):
			var zone: Rect2 = HEAD_ZONES[file_name] as Rect2
			if region.encloses(zone):
				_ok("crop contains head zone %s" % file_name)
			else:
				_fail(
					"crop contains head zone %s (region=%s zone=%s)"
					% [file_name, str(region), str(zone)]
				)


func _check_original_portraits_intact() -> void:
	var dir := DirAccess.open("res://assets/portraits")
	if dir == null:
		_fail("assets/portraits open")
		return
	var files: PackedStringArray = []
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and (entry.ends_with(".png") or entry.ends_with(".webp")):
			files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	## 10 portraits héros 400×600 + portrait combat Squelette 768×1152.
	if files.size() == 11 and ("squelette.png" in files):
		_ok("assets/portraits 11 files intact")
	else:
		_fail("assets/portraits 11 files intact (got %d)" % files.size())
	var sizes_ok := true
	for path in PORTRAIT_PATHS:
		var tex: Texture2D = load(path) as Texture2D
		if tex == null or tex.get_width() != 400 or tex.get_height() != 600:
			sizes_ok = false
			_fail("original size 400x600 %s" % path.get_file())
	if sizes_ok:
		_ok("original portraits 400x600")


func _check_bottom_fill_name_and_bars(main: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var slots: Array[PanelContainer] = _portrait_slots(main)
	if slots.size() < 5:
		_fail("PortraitRow has 5 slots")
		return
	var group: Variant = _gs.call("get_active_group")
	for i in range(mini(3, group.heroes.size())):
		var slot: PanelContainer = slots[i]
		var img: TextureRect = _find_portrait_image(slot)
		var hero: Variant = group.heroes[i]
		_assert_covered_fill(slot, img, "bottom[%d]" % i)
		_assert_no_name_label(slot, "bottom[%d]" % i)
		_assert_slot_square_96(slot, "bottom[%d]" % i)
		_assert_item_strip_layout(slot, img, "bottom[%d]" % i)
		_assert_bars_layout(slot, img, hero, "bottom[%d]" % i)
	# Slots 96x96 ; CaseFrame = panneau de droite (plus forcément carré 96).
	for i in range(5):
		_assert_slot_square_96(slots[i], "bottom-all[%d]" % i)
		_assert_root_transparent(slots[i], "bottom-all[%d]" % i)
		_assert_case_frame_right_of_strip(slots[i], "bottom-all[%d]" % i)
		_assert_strip_fully_transparent_chrome(slots[i], "bottom-all[%d]" % i)


func _check_partial_ratio(main: Control) -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		_fail("partial ratio: active heroes")
		return
	var hero: Variant = group.heroes[0]
	hero.hp = 50
	hero.max_hp = 100
	hero.stamina = 25
	hero.max_stamina = 100
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var slot: PanelContainer = _portrait_slots(main)[0]
	var hp: ProgressBar = _find_hp_bar(slot)
	var st: ProgressBar = _find_stamina_bar(slot)
	if hp != null and absf(hp.value - 0.5) <= 0.001:
		_ok("partial hp ratio 0.5")
	else:
		_fail("partial hp ratio 0.5 (got %s)" % [hp.value if hp else "null"])
	if st != null and absf(st.value - 0.25) <= 0.001:
		_ok("partial stamina ratio 0.25")
	else:
		_fail("partial stamina ratio 0.25 (got %s)" % [st.value if st else "null"])
	# Restore full for later checks.
	hero.hp = 100
	hero.stamina = 100
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame


func _check_drawer_fill_name_and_bars(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	await process_frame
	# Actif reste sur PortraitRow quand le tiroir est ouvert.
	var group: Variant = _gs.call("get_active_group")
	var bottom: Array[PanelContainer] = _portrait_slots(main)
	for i in range(mini(3, group.heroes.size())):
		var slot: PanelContainer = bottom[i]
		var img: TextureRect = _find_portrait_image(slot)
		var hero: Variant = group.heroes[i]
		_assert_covered_fill(slot, img, "active-open[%d]" % i)
		_assert_no_name_label(slot, "active-open[%d]" % i)
		_assert_slot_square_96(slot, "active-open[%d]" % i)
		_assert_item_strip_layout(slot, img, "active-open[%d]" % i)
		_assert_bars_layout(slot, img, hero, "active-open[%d]" % i)
	# Deuxième groupe colocalisé → rangée tiroir pour le groupe d'origine non actif.
	var origin_gi: int = _split_active_and_show_origin_in_drawer()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	await process_frame
	var g_origin: Variant = (_gs.get("player_groups") as Array)[origin_gi]
	for i in range(mini(2, g_origin.heroes.size())):
		var dslot: PanelContainer = _find_drawer_slot(drawer, origin_gi, i)
		if dslot == null:
			_fail("drawer slot[%d] exists" % i)
			continue
		var img2: TextureRect = _find_portrait_image(dslot)
		var dhero: Variant = g_origin.heroes[i]
		_assert_covered_fill(dslot, img2, "drawer[%d]" % i)
		_assert_no_name_label(dslot, "drawer[%d]" % i)
		_assert_slot_square_96(dslot, "drawer[%d]" % i)
		_assert_item_strip_layout(dslot, img2, "drawer[%d]" % i)
		_assert_bars_layout(dslot, img2, dhero, "drawer[%d]" % i)
		_assert_root_transparent(dslot, "drawer[%d]" % i)
		_assert_case_frame_right_of_strip(dslot, "drawer[%d]" % i)
		_assert_strip_fully_transparent_chrome(dslot, "drawer[%d]" % i)
	drawer.call("close_drawer", false)
	await process_frame


func _check_name_hit_captures_slot(main: Control) -> void:
	## Sans NameLabel : un clic au centre de la case doit toujours viser la racine STOP.
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var slots: Array[PanelContainer] = _portrait_slots(main)
	if slots.is_empty():
		_fail("slot hit: slots")
		return
	var slot: PanelContainer = slots[0]
	_assert_no_name_label(slot, "slot hit")
	var slot_center: Vector2 = slot.get_global_rect().get_center()
	_push_motion(slot_center, 0)
	await process_frame
	var hit: Control = root.gui_get_hovered_control()
	var ok := false
	var walk: Node = hit
	while walk != null:
		if walk == slot:
			ok = true
			break
		walk = walk.get_parent()
	if ok:
		_ok("slot center hit captures slot root")
	else:
		_fail("slot center hit captures slot root (hit=%s)" % [hit.name if hit else "null"])


func _check_item_slots_fill_empty(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		_fail("item fill: active heroes")
		return
	var hero: Variant = group.heroes[0]
	hero.item_slots[0] = "test_item_a"
	hero.item_slots[1] = "test_item_b"
	hero.item_slots[2] = ""
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var bottom: PanelContainer = _portrait_slots(main)[0]
	_assert_item_fill_state(bottom, [true, true, false], "bottom fill")
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	await process_frame
	# Actif toujours sur PortraitRow à l'ouverture.
	_assert_item_fill_state(_portrait_slots(main)[0], [true, true, false], "active-open fill")
	# Groupe d'origine non actif dans le tiroir après split + sélection du nouveau.
	var origin_gi: int = _split_active_and_show_origin_in_drawer()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	await process_frame
	var dslot: PanelContainer = _find_drawer_slot(drawer, origin_gi, 0)
	if dslot == null:
		_fail("drawer fill slot exists")
	else:
		_assert_item_fill_state(dslot, [true, true, false], "drawer fill")
	hero.item_slots[0] = ""
	hero.item_slots[1] = ""
	hero.item_slots[2] = ""
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	await process_frame
	dslot = _find_drawer_slot(drawer, origin_gi, 0)
	if dslot != null:
		_assert_item_fill_state(dslot, [false, false, false], "drawer empty again")
	drawer.call("close_drawer", false)
	await process_frame


func _assert_case_frames_aligned(slots: Array, label: String) -> void:
	## Même x local (relativement au slot) et mêmes tailles : héros et vides alignés.
	if slots.is_empty():
		_fail("%s CaseFrame align: no slots" % label)
		return
	var ref_slot: Control = slots[0] as Control
	var ref: Control = _find_case_frame(ref_slot)
	if ref == null:
		_fail("%s CaseFrame align: ref missing" % label)
		return
	var ref_rect: Rect2 = ref.get_global_rect()
	var ref_local_x: float = ref_rect.position.x - ref_slot.get_global_rect().position.x
	var ok := true
	for i in range(slots.size()):
		var slot: Control = slots[i] as Control
		var cf: Control = _find_case_frame(slot)
		if cf == null:
			ok = false
			_fail("%s CaseFrame[%d] missing" % [label, i])
			continue
		var r: Rect2 = cf.get_global_rect()
		var local_x: float = r.position.x - slot.get_global_rect().position.x
		if absf(local_x - ref_local_x) > 0.75:
			ok = false
			_fail(
				"%s CaseFrame[%d] same local x (got %.1f want %.1f)"
				% [label, i, local_x, ref_local_x]
			)
		if absf(r.size.x - ref_rect.size.x) > 0.75 or absf(r.size.y - ref_rect.size.y) > 0.75:
			ok = false
			_fail(
				"%s CaseFrame[%d] same size (got %.1fx%.1f want %.1fx%.1f)"
				% [label, i, r.size.x, r.size.y, ref_rect.size.x, ref_rect.size.y]
			)
		var strip: VBoxContainer = _find_item_slots(slot)
		if strip == null or not strip.visible or strip.size.x < 6.0:
			ok = false
			_fail("%s ItemSlots[%d] reserved width (~8, visible)" % [label, i])
	if ok:
		_ok("%s CaseFrames same local x+size ; strip width reserved" % label)


func _check_transparent_strip_and_alignment(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var bottom: Array[PanelContainer] = _portrait_slots(main)
	if bottom.size() < 5:
		_fail("transparent: 5 bottom slots")
		return
	for i in range(5):
		_assert_root_transparent(bottom[i], "align-bottom[%d]" % i)
		_assert_case_frame_right_of_strip(bottom[i], "align-bottom[%d]" % i)
		_assert_strip_fully_transparent_chrome(bottom[i], "align-bottom[%d]" % i)
		_assert_slot_square_96(bottom[i], "align-bottom[%d]" % i)
	_assert_case_frames_aligned(bottom, "bottom row")
	_assert_strip_width_approx_8(bottom[0], "bottom strip width")

	drawer.call("open_drawer", false)
	await process_frame
	var origin_gi: int = _split_active_and_show_origin_in_drawer()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	await process_frame
	var drawer_slots: Array = []
	for i in range(5):
		var dslot: PanelContainer = _find_drawer_slot(drawer, origin_gi, i)
		if dslot == null:
			_fail("transparent: drawer slot[%d]" % i)
			continue
		drawer_slots.append(dslot)
		_assert_root_transparent(dslot, "align-drawer[%d]" % i)
		_assert_case_frame_right_of_strip(dslot, "align-drawer[%d]" % i)
		_assert_strip_fully_transparent_chrome(dslot, "align-drawer[%d]" % i)
		_assert_slot_square_96(dslot, "align-drawer[%d]" % i)
	if not drawer_slots.is_empty():
		_assert_strip_width_approx_8(drawer_slots[0] as Control, "drawer strip width")
	if drawer_slots.size() == 5:
		_assert_case_frames_aligned(drawer_slots, "drawer row")
		## Alignement horizontal bas ↔ tiroir (même x relatif de CaseFrame dans le slot).
		var b0: Control = _find_case_frame(bottom[0])
		var d0: Control = _find_case_frame(drawer_slots[0] as Control)
		if b0 != null and d0 != null:
			var bx: float = b0.get_global_rect().position.x - bottom[0].get_global_rect().position.x
			var dx: float = d0.get_global_rect().position.x - (drawer_slots[0] as Control).get_global_rect().position.x
			if absf(bx - dx) <= 1.0:
				_ok("bottom/drawer CaseFrame same local x (%.1f)" % bx)
			else:
				_fail("bottom/drawer CaseFrame same local x (bottom=%.1f drawer=%.1f)" % [bx, dx])
	drawer.call("close_drawer", false)
	await process_frame


func _clear_hero_items(hero: Variant) -> void:
	for i in range(hero.item_slots.size()):
		hero.item_slots[i] = ""


func _set_hero_items(hero: Variant, filled_count: int) -> void:
	_clear_hero_items(hero)
	for i in range(filled_count):
		hero.item_slots[i] = "test_item_%d" % i


func _check_item_count_visibility(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		_fail("item count: active heroes")
		return
	var hero: Variant = group.heroes[0]
	_clear_hero_items(hero)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame
	var bottom: PanelContainer = _portrait_slots(main)[0]
	_assert_item_fill_state(bottom, [false, false, false], "bottom 0 items")

	for n in range(1, 4):
		_set_hero_items(hero, n)
		if main.has_method("_refresh_portraits"):
			main.call("_refresh_portraits")
		await process_frame
		var expect: Array = [n >= 1, n >= 2, n >= 3]
		_assert_item_fill_state(bottom, expect, "bottom %d items" % n)

	_clear_hero_items(hero)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	_assert_item_fill_state(bottom, [false, false, false], "bottom back to 0")

	drawer.call("open_drawer", false)
	await process_frame
	var origin_gi: int = _split_active_and_show_origin_in_drawer()
	## Héros testé reste dans le groupe d'origine (non actif) après split + select.
	var g_origin: Variant = (_gs.get("player_groups") as Array)[origin_gi]
	var dhero: Variant = null
	for h in g_origin.heroes:
		if str(h.id) == str(hero.id):
			dhero = h
			break
	if dhero == null and not g_origin.heroes.is_empty():
		dhero = g_origin.heroes[0]
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("_refresh")
	await process_frame
	await process_frame
	var dslot: PanelContainer = _find_drawer_slot(drawer, origin_gi, 0)
	if dslot == null or dhero == null:
		_fail("item count: drawer slot/hero")
		drawer.call("close_drawer", false)
		return

	_clear_hero_items(dhero)
	drawer.call("_refresh")
	await process_frame
	_assert_item_fill_state(dslot, [false, false, false], "drawer 0 items")

	for n in range(1, 4):
		_set_hero_items(dhero, n)
		drawer.call("_refresh")
		await process_frame
		dslot = _find_drawer_slot(drawer, origin_gi, 0)
		var expect_d: Array = [n >= 1, n >= 2, n >= 3]
		_assert_item_fill_state(dslot, expect_d, "drawer %d items" % n)

	_clear_hero_items(dhero)
	drawer.call("_refresh")
	await process_frame
	dslot = _find_drawer_slot(drawer, origin_gi, 0)
	_assert_item_fill_state(dslot, [false, false, false], "drawer back to 0")
	drawer.call("close_drawer", false)
	await process_frame


func _assert_strip_width_approx_8(slot: Control, label: String) -> void:
	var strip: VBoxContainer = _find_item_slots(slot)
	if strip == null:
		_fail("%s ItemSlots exist" % label)
		return
	if absf(strip.size.x - 8.0) <= 1.0:
		_ok("%s ≈ 8 px (got %.1f)" % [label, strip.size.x])
	else:
		_fail("%s ≈ 8 px (got %.1f)" % [label, strip.size.x])


func _assert_item_fill_state(slot: Control, expect_filled: Array, label: String) -> void:
	var strip: VBoxContainer = _find_item_slots(slot)
	if strip == null or strip.get_child_count() < 3:
		_fail("%s ItemSlots for fill state" % label)
		return
	var ok := true
	var cells: Array[Panel] = []
	for i in range(3):
		var cell: Panel = strip.get_node_or_null("ItemSlot%d" % i) as Panel
		if cell == null:
			ok = false
			_fail("%s ItemSlot%d missing" % [label, i])
			continue
		cells.append(cell)
		var filled: bool = PortraitItemSlots.is_cell_filled(cell)
		if filled != bool(expect_filled[i]):
			ok = false
			_fail(
				"%s slot[%d] filled=%s expect=%s"
				% [label, i, filled, expect_filled[i]]
			)
			continue
		if bool(expect_filled[i]):
			if not (cell.get_theme_stylebox("panel") is StyleBoxFlat):
				ok = false
				_fail("%s slot[%d] filled must be StyleBoxFlat" % [label, i])
		elif not _is_empty_item_style(cell):
			ok = false
			_fail("%s slot[%d] empty must be invisible style" % [label, i])
	## Remplissage bas → haut : slot 0 plus bas (Y plus grand) que slot 1, slot 1 plus bas que slot 2.
	if cells.size() == 3:
		var y0: float = cells[0].get_global_rect().position.y
		var y1: float = cells[1].get_global_rect().position.y
		var y2: float = cells[2].get_global_rect().position.y
		if y0 > y1 and y1 > y2:
			_ok("%s bottom-up order (Y0=%.1f > Y1=%.1f > Y2=%.1f)" % [label, y0, y1, y2])
		else:
			ok = false
			_fail(
				"%s bottom-up order (Y0=%.1f Y1=%.1f Y2=%.1f)"
				% [label, y0, y1, y2]
			)
	if ok:
		_ok("%s fill pattern %s" % [label, str(expect_filled)])


func _assert_bars_hidden_or_empty(slot: Control, label: String) -> void:
	var hp: ProgressBar = _find_hp_bar(slot)
	var st: ProgressBar = _find_stamina_bar(slot)
	if hp == null or st == null:
		_fail("%s bars exist" % label)
		return
	var hidden: bool = (not hp.visible) or (not st.visible)
	var empty: bool = hp.value <= 0.001 and st.value <= 0.001
	var box: Node = _find_named(slot, "BarsBox")
	if box is CanvasItem and not (box as CanvasItem).visible:
		hidden = true
	if hidden or empty:
		_ok("%s bars hidden/empty" % label)
	else:
		_fail("%s bars hidden/empty (hp.vis=%s val=%.2f)" % [label, hp.visible, hp.value])
	var strip: VBoxContainer = _find_item_slots(slot)
	if strip == null:
		_fail("%s ItemSlots exist" % label)
		return
	var strip_hidden: bool = not strip.visible
	var strip_empty := true
	for child in strip.get_children():
		if child is Panel and PortraitItemSlots.is_cell_filled(child as Panel):
			strip_empty = false
	if strip_hidden or strip_empty:
		_ok("%s ItemSlots hidden/empty" % label)
	else:
		_fail("%s ItemSlots hidden/empty" % label)


func _check_empty_and_creation(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var slots: Array[PanelContainer] = _portrait_slots(main)
	for i in range(3, 5):
		_assert_bars_hidden_or_empty(slots[i], "empty bottom[%d]" % i)
	var all_vis := true
	for i in range(5):
		if not slots[i].visible:
			all_vis = false
	if all_vis:
		_ok("5 bottom slots visible (closed)")
	else:
		_fail("5 bottom slots visible (closed)")

	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	# Tiroir ouvert : bas = groupe actif (héros + barres), pas mode création.
	var group: Variant = _gs.call("get_active_group")
	var active_ok := true
	for i in range(mini(3, group.heroes.size())):
		if slots[i].has_method("is_creation_mode") and bool(slots[i].call("is_creation_mode")):
			active_ok = false
		var hp: ProgressBar = _find_hp_bar(slots[i])
		var st: ProgressBar = _find_stamina_bar(slots[i])
		if hp == null or st == null or not hp.visible or not st.visible:
			active_ok = false
	if active_ok:
		_ok("bottom actif (tiroir ouvert) : héros + barres, pas creation_mode")
	else:
		_fail("bottom actif (tiroir ouvert) : héros + barres, pas creation_mode")
	for i in range(3, 5):
		_assert_bars_hidden_or_empty(slots[i], "empty bottom open[%d]" % i)
	var create_row: Control = _find_create_row(drawer)
	if create_row != null:
		_ok("CreateRow présent (tiroir ouvert)")
	else:
		_fail("CreateRow présent (tiroir ouvert)")
	drawer.call("close_drawer", false)
	await process_frame


func _descendants_all_ignore(node: Node) -> bool:
	for child in node.get_children():
		if child is Control:
			if (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
				return false
		if not _descendants_all_ignore(child):
			return false
	return true


func _only_root_is_stop(slot: Control) -> bool:
	if slot.mouse_filter != Control.MOUSE_FILTER_STOP:
		return false
	return _descendants_all_ignore(slot)


func _check_mouse_filters(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var bottom_ok := true
	for slot in _portrait_slots(main):
		if not _only_root_is_stop(slot):
			bottom_ok = false
	if bottom_ok:
		_ok("mouse: bottom slots only STOP at root")
	else:
		_fail("mouse: bottom slots only STOP at root")
	_ensure_two_colocated_groups()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var inactive: int = _inactive_group_index()
	var drawer_ok := true
	var any_slot := false
	for i in range(5):
		var slot: PanelContainer = _find_drawer_slot(drawer, inactive, i)
		if slot == null:
			continue
		any_slot = true
		if not _only_root_is_stop(slot):
			drawer_ok = false
	if drawer_ok and any_slot:
		_ok("mouse: drawer slots only STOP at root")
	else:
		_fail("mouse: drawer slots only STOP at root")
	drawer.call("close_drawer", false)
	await process_frame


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


func _check_mouse_drag_still_works(main: Control, drawer: Control) -> void:
	_gs.call("start_new_campaign")
	_add_start_companions()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	var slots: Array[PanelContainer] = _portrait_slots(main)
	if slots.size() < 3:
		_fail("drag: enough bottom slots")
		return
	var group: Variant = _gs.call("get_active_group")
	var before_id: String = str(group.heroes[0].id)
	var dragged: bool = await _mouse_drag(slots[0], slots[2])
	if not dragged:
		_fail("drag: bottom reorder starts drag")
		return
	_ok("drag: bottom reorder starts drag")
	group = _gs.call("get_active_group")
	var after_first: String = str(group.heroes[0].id)
	if after_first != before_id:
		_ok("drag: bottom reorder applied")
	else:
		# Slot 2 may be empty → move to end; still a reorder if order changed.
		var ids: PackedStringArray = PackedStringArray()
		for h in group.heroes:
			ids.append(str(h.id))
		if ids.size() >= 3 and ids[2] == before_id:
			_ok("drag: bottom reorder applied")
		else:
			_fail("drag: bottom reorder applied (ids=%s)" % ",".join(ids))

	_ensure_two_colocated_groups()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	drawer.call("open_drawer", false)
	await process_frame
	drawer.call("_refresh")
	await process_frame
	var inactive: int = _inactive_group_index()
	var d0: PanelContainer = _find_drawer_slot(drawer, inactive, 0)
	var d1: PanelContainer = _find_drawer_slot(drawer, inactive, 1)
	## Groupe inactif doit avoir ≥2 héros (garanti par _ensure_two_colocated_groups).
	if d0 == null or d1 == null:
		_fail("drag: drawer slots for reorder")
		drawer.call("close_drawer", false)
		return
	var before_ids: Array = []
	for h in (_gs.get("player_groups") as Array)[inactive].heroes:
		before_ids.append(str(h.id))
	if before_ids.size() < 2:
		_fail("drag: drawer group has 2+ heroes")
		drawer.call("close_drawer", false)
		return
	var dragged_d: bool = await _mouse_drag(d0, d1)
	if dragged_d:
		_ok("drag: drawer reorder starts drag")
	else:
		_fail("drag: drawer reorder starts drag")
	var after_ids: Array = []
	for h in (_gs.get("player_groups") as Array)[inactive].heroes:
		after_ids.append(str(h.id))
	if str(after_ids) != str(before_ids):
		_ok("drag: drawer reorder applied")
	else:
		_fail("drag: drawer reorder applied")
	drawer.call("close_drawer", false)
	await process_frame
