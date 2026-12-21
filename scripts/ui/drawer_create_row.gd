extends PanelContainer

## Demi-ligne de création en haut du tiroir (dépôt → nouveau groupe).
## Hauteur = moitié d'une rangée normale (en-tête 31 + sep 4 + case).

const HEADER_ESTIMATE := 31.0
const ROW_INNER_SEP := 4.0
const PLUS_FONT_SIZE := 22
const PANEL_ALPHA_REST := 0.2
const PANEL_ALPHA_DRAG := 0.3
const PANEL_ALPHA_HOVER := 0.4
const PANEL_BG := Color(0.0, 0.0, 0.0, 1.0)
const PANEL_BORDER := Color(0.45, 0.47, 0.5, 1.0)

var _plus_label: Label = null
## Drag héros en cours → fond/bordure 0.3 ; survol droppable → 0.4. Pas de modulate sur CreateRow.
var _hero_drag_active: bool = false
var _drop_hover: bool = false


func setup(slot_size: Vector2, row_width: float) -> void:
	name = "CreateRow"
	set_meta("drawer_create_row", true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var full_row_h: float = HEADER_ESTIMATE + ROW_INNER_SEP + slot_size.y
	var half_h: float = full_row_h * 0.5
	custom_minimum_size = Vector2(row_width, half_h)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	_apply_panel_alpha(_current_panel_alpha())

	if _plus_label == null:
		_plus_label = Label.new()
		_plus_label.name = "PlusLabel"
		_plus_label.text = "+"
		_plus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_plus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_plus_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_plus_label.add_theme_font_size_override("font_size", PLUS_FONT_SIZE)
		add_child(_plus_label)
	_force_descendants_ignore_mouse(self)


func expected_height(slot_size: Vector2) -> float:
	return (HEADER_ESTIMATE + ROW_INNER_SEP + slot_size.y) * 0.5


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_DRAG_BEGIN:
			_on_hero_drag_begin()
		NOTIFICATION_DRAG_END:
			_on_hero_drag_end()
		NOTIFICATION_MOUSE_EXIT:
			_clear_drop_hover()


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
	_apply_panel_alpha(_current_panel_alpha())


func _on_hero_drag_end() -> void:
	if not _hero_drag_active and not _drop_hover:
		return
	_hero_drag_active = false
	_drop_hover = false
	_apply_panel_alpha(PANEL_ALPHA_REST)


func _clear_drop_hover() -> void:
	if not _drop_hover:
		return
	_drop_hover = false
	_apply_panel_alpha(_current_panel_alpha())


func _try_set_drop_hover() -> void:
	var vp := get_viewport()
	if vp == null or not vp.gui_is_dragging() or not _hero_drag_active:
		return
	if _drop_hover:
		return
	_drop_hover = true
	_apply_panel_alpha(PANEL_ALPHA_HOVER)


func _current_panel_alpha() -> float:
	if _drop_hover:
		return PANEL_ALPHA_HOVER
	if _hero_drag_active:
		return PANEL_ALPHA_DRAG
	return PANEL_ALPHA_REST


func _apply_panel_alpha(alpha: float) -> void:
	## Alpha sur StyleBoxFlat seulement (fond + bordure) : le « + » reste lisible.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, alpha)
	style.set_border_width_all(1)
	style.border_color = Color(PANEL_BORDER.r, PANEL_BORDER.g, PANEL_BORDER.b, alpha)
	style.set_corner_radius_all(2)
	add_theme_stylebox_override("panel", style)


func _force_descendants_ignore_mouse(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_force_descendants_ignore_mouse(child)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	if not payload.has("group_index") or not payload.has("hero_id"):
		return false
	var source_group: int = int(payload["group_index"])
	var source_hero_id: String = str(payload["hero_id"])
	var plan: String = GameState.plan_hero_drop(
		source_group, source_hero_id, GameState.NEW_GROUP_TARGET, ""
	)
	var can: bool = plan == "create"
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
		source_group, source_hero_id, GameState.NEW_GROUP_TARGET, ""
	)
	if plan == "create":
		GameState.create_group_from_hero(source_group, source_hero_id)
