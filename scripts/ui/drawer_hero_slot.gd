extends PanelContainer

const DragPreviewHelper := preload("res://scripts/ui/drag_preview.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const PortraitItemSlots := preload("res://scripts/ui/portrait_item_slots.gd")
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")

const CLICK_DRAG_THRESHOLD := 8.0

signal hero_clicked(hero)

var group_index: int = -1
var slot_index: int = 0
var hero_id: String = ""
var hero: GameState.Hero = null
var _slot_size: Vector2 = PortraitCrop.slot_size()
## Drag héros en cours → vides à 0.3 ; survol droppable → 0.4.
var _hero_drag_active: bool = false
var _drop_hover: bool = false
var _click_press_pos: Vector2 = Vector2.ZERO
var _click_drag_started: bool = false

var _case_frame: PanelContainer
var _content_hbox: HBoxContainer
var _item_slots: VBoxContainer
var _main_column: VBoxContainer
var _portrait_frame: AspectRatioContainer
var _fill_area: Control
var _fill: ColorRect
var _image: TextureRect
var _bars_box: VBoxContainer
var _hp_bar: ProgressBar
var _stamina_bar: ProgressBar

const EMPTY_FILL := Color(0.0, 0.0, 0.0, 1.0)
const CASE_FRAME_BG_OCCUPIED := Color(0.1, 0.11, 0.13, 1)
const CASE_FRAME_BORDER_OCCUPIED := Color(0.5, 0.52, 0.55, 1)
const CASE_FRAME_BORDER_AFFILIATE := Color(0.65, 0.38, 0.85, 1.0)
const CASE_FRAME_BG_EMPTY := Color(0.0, 0.0, 0.0, 1.0)
const CASE_FRAME_BORDER_EMPTY := Color(0.0, 0.0, 0.0, 1.0)
const EMPTY_ALPHA_REST := 0.2
const EMPTY_ALPHA_DRAG := 0.3
const EMPTY_ALPHA_HOVER := 0.4


func _ready() -> void:
	custom_minimum_size = _slot_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_visuals()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_DRAG_BEGIN:
			_click_drag_started = true
			_on_hero_drag_begin()
		NOTIFICATION_DRAG_END:
			_on_hero_drag_end()
		NOTIFICATION_MOUSE_EXIT:
			_clear_drop_hover()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_click_press_pos = mb.global_position
		_click_drag_started = false
	else:
		_try_emit_hero_click(mb.global_position)


func _try_emit_hero_click(release_pos: Vector2) -> void:
	if hero == null:
		return
	if _click_drag_started:
		return
	var vp := get_viewport()
	if vp != null and vp.gui_is_dragging():
		return
	if _click_press_pos.distance_to(release_pos) >= CLICK_DRAG_THRESHOLD:
		return
	hero_clicked.emit(hero)


func _is_hero_drag_payload(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	return payload.has("group_index") and payload.has("hero_id")


func _on_hero_drag_begin() -> void:
	var vp := get_viewport()
	if vp == null or not _is_hero_drag_payload(vp.gui_get_drag_data()):
		return
	_hero_drag_active = true
	_drop_hover = false
	_apply_empty_modulate()


func _on_hero_drag_end() -> void:
	if not _hero_drag_active and not _drop_hover:
		return
	_hero_drag_active = false
	_drop_hover = false
	_apply_empty_modulate()


func _clear_drop_hover() -> void:
	if not _drop_hover:
		return
	_drop_hover = false
	_apply_empty_modulate()


func _try_set_drop_hover() -> void:
	var vp := get_viewport()
	if vp == null or not vp.gui_is_dragging() or not _hero_drag_active:
		return
	if hero != null:
		return
	if _drop_hover:
		return
	_drop_hover = true
	_apply_empty_modulate()


func _apply_empty_modulate() -> void:
	## Occupées : 1.0. Vides : 0.2 au repos, 0.3 en drag, 0.4 au survol droppable.
	if hero != null:
		modulate.a = 1.0
		return
	if _drop_hover:
		modulate.a = EMPTY_ALPHA_HOVER
	elif _hero_drag_active:
		modulate.a = EMPTY_ALPHA_DRAG
	else:
		modulate.a = EMPTY_ALPHA_REST


func setup(
	p_group_index: int,
	p_slot_index: int,
	p_hero: GameState.Hero = null,
	p_slot_size: Vector2 = Vector2.ZERO
) -> void:
	group_index = p_group_index
	slot_index = p_slot_index
	hero = p_hero
	hero_id = p_hero.id if p_hero != null else ""
	if p_slot_size.x >= 1.0 and p_slot_size.y >= 1.0:
		_slot_size = p_slot_size
	else:
		_slot_size = PortraitCrop.slot_size()
	custom_minimum_size = _slot_size
	_ensure_visuals()
	_apply_hero_visual()


func _ensure_visuals() -> void:
	custom_minimum_size = _slot_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _case_frame != null:
		return

	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	## Racine StyleBoxEmpty > HBox > [ItemSlots | CaseFrame(MainColumn)] — bande hors carte.
	_content_hbox = HBoxContainer.new()
	_content_hbox.name = "ContentHBox"
	_content_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_hbox.add_theme_constant_override("separation", 2)
	_content_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_content_hbox)

	_item_slots = PortraitItemSlots.make_strip()
	_content_hbox.add_child(_item_slots)

	_case_frame = PanelContainer.new()
	_case_frame.name = "CaseFrame"
	_case_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_case_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.1, 0.11, 0.13, 1)
	frame_style.set_border_width_all(1)
	frame_style.border_color = Color(0.5, 0.52, 0.55, 1)
	frame_style.set_content_margin_all(2)
	_case_frame.add_theme_stylebox_override("panel", frame_style)
	_content_hbox.add_child(_case_frame)

	_main_column = VBoxContainer.new()
	_main_column.name = "MainColumn"
	_main_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Séparation 0 : avec bande 8 px, le CaseFrame est plus large — il faut assez de
	## hauteur pour que le portrait carré atteigne la largeur des barres.
	_main_column.add_theme_constant_override("separation", 0)
	_main_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_case_frame.add_child(_main_column)

	_portrait_frame = AspectRatioContainer.new()
	_portrait_frame.name = "PortraitFrame"
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.ratio = 1.0
	_portrait_frame.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_portrait_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_column.add_child(_portrait_frame)

	_fill_area = Control.new()
	_fill_area.name = "FillArea"
	_fill_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_area.clip_contents = true
	_portrait_frame.add_child(_fill_area)

	_fill = ColorRect.new()
	_fill.name = "FillRect"
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_area.add_child(_fill)

	_image = TextureRect.new()
	_image.name = "PortraitImage"
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_image.visible = false
	_fill_area.add_child(_image)

	_bars_box = VBoxContainer.new()
	_bars_box.name = "BarsBox"
	_bars_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars_box.add_theme_constant_override("separation", PortraitStatBars.BAR_SEP)
	_main_column.add_child(_bars_box)

	_hp_bar = PortraitStatBars.make_hp_bar()
	_hp_bar.name = "HpBar"
	_bars_box.add_child(_hp_bar)

	_stamina_bar = PortraitStatBars.make_stamina_bar()
	_stamina_bar.name = "StaminaBar"
	_bars_box.add_child(_stamina_bar)

	_force_descendants_ignore_mouse(self)


func _force_descendants_ignore_mouse(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_force_descendants_ignore_mouse(child)


func _apply_case_frame_vacancy(empty: bool) -> void:
	if _case_frame == null:
		return
	var base: StyleBox = _case_frame.get_theme_stylebox("panel")
	if base == null or not (base is StyleBoxFlat):
		return
	var style: StyleBoxFlat = (base as StyleBoxFlat).duplicate() as StyleBoxFlat
	if empty:
		style.bg_color = CASE_FRAME_BG_EMPTY
		style.border_color = CASE_FRAME_BORDER_EMPTY
	else:
		style.bg_color = CASE_FRAME_BG_OCCUPIED
		if hero != null and _is_hero_temporary_affiliate(hero):
			style.border_color = CASE_FRAME_BORDER_AFFILIATE
		else:
			style.border_color = CASE_FRAME_BORDER_OCCUPIED
	_case_frame.add_theme_stylebox_override("panel", style)


func _is_hero_temporary_affiliate(p_hero: Variant) -> bool:
	if p_hero == null:
		return false
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("is_hero_temporary_affiliate"):
		return bool(gs.call("is_hero_temporary_affiliate", p_hero))
	if typeof(p_hero) == TYPE_DICTIONARY:
		return bool((p_hero as Dictionary).get("affilie", false))
	var v: Variant = p_hero.get("affilie")
	return v != null and bool(v)


func _apply_hero_visual() -> void:
	_ensure_visuals()
	if hero == null:
		_fill.color = EMPTY_FILL
		_apply_case_frame_vacancy(true)
		_image.texture = null
		_image.visible = false
		_fill.visible = true
		## Cases vides du tiroir : 20 % au repos (drag/hover via _apply_empty_modulate).
		_apply_empty_modulate()
		refresh_bars()
		refresh_item_slots()
		return
	_apply_empty_modulate()
	_fill.color = Color(0.26, 0.3, 0.34, 1)
	_apply_case_frame_vacancy(false)
	if hero.portrait_path != "" and ResourceLoader.exists(hero.portrait_path):
		var atlas: AtlasTexture = PortraitCrop.atlas_for(hero.portrait_path)
		_image.texture = atlas
		_image.visible = atlas != null
		_fill.visible = atlas == null
	else:
		_image.texture = null
		_image.visible = false
		_fill.visible = true
	refresh_bars()
	refresh_item_slots()


func refresh_bars() -> void:
	_ensure_visuals()
	if hero == null:
		_bars_box.visible = false
		PortraitStatBars.apply_hero(_hp_bar, _stamina_bar, null)
		return
	_bars_box.visible = true
	PortraitStatBars.apply_hero(_hp_bar, _stamina_bar, hero)


func refresh_item_slots() -> void:
	_ensure_visuals()
	PortraitItemSlots.apply_hero(_item_slots, hero)


func _preview_size() -> Vector2:
	if _case_frame != null and _case_frame.size.x > 1.0:
		return _case_frame.size
	return Vector2(PortraitCrop.CASE_SIZE, PortraitCrop.CASE_SIZE)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if hero == null or hero_id.is_empty():
		return null
	var tex: Texture2D = null
	if _image.visible and _image.texture != null:
		tex = _image.texture
	var preview: PanelContainer = DragPreviewHelper.make(
		_preview_size(), Color(0.26, 0.3, 0.34, 0.9), tex, hero.name, 10
	)
	if get_viewport() != null and get_viewport().gui_is_dragging():
		set_drag_preview(preview)
	else:
		preview.free()
	return {"group_index": group_index, "hero_id": hero_id}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	if not payload.has("group_index") or not payload.has("hero_id"):
		return false
	var source_group: int = int(payload["group_index"])
	var source_hero_id: String = str(payload["hero_id"])
	var can := false
	if GameState.are_groups_colocated(source_group, group_index):
		var plan: String = GameState.plan_hero_drop(
			source_group, source_hero_id, group_index, hero_id
		)
		can = plan != "noop"
	if can:
		_try_set_drop_hover()
	return can


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var payload: Dictionary = data
	if not payload.has("group_index") or not payload.has("hero_id"):
		return
	var source_group: int = int(payload["group_index"])
	var source_hero_id: String = str(payload["hero_id"])
	var plan: String = GameState.plan_hero_drop(
		source_group, source_hero_id, group_index, hero_id
	)
	match plan:
		"reorder":
			GameState.move_hero_within_group(source_group, source_hero_id, slot_index)
		"transfer":
			GameState.transfer_hero(source_group, source_hero_id, group_index)
		"exchange":
			GameState.exchange_heroes(source_group, source_hero_id, group_index, hero_id)
		_:
			pass
