extends Control

const ANIM_DURATION := 0.22
const ROW_PATH := "res://scripts/ui/drawer_group_row.gd"
const CREATE_ROW_PATH := "res://scripts/ui/drawer_create_row.gd"
const Layout := preload("res://scripts/ui/group_drawer_layout.gd")

signal open_changed(is_open: bool)
signal hero_clicked(hero)

@onready var overlay: ColorRect = %DrawerOverlay
@onready var panel: Control = %DrawerPanel
@onready var rail: ColorRect = %DrawerRail
@onready var hero_list: VBoxContainer = %DrawerHeroList
@onready var drawer_scroll: ScrollContainer = %DrawerScroll
@onready var close_button: Button = %DrawerCloseButton

var _open: bool = false
var _outside_armed: bool = false
var _tween: Tween = null
var _row_script: GDScript = null
var _create_row_script: GDScript = null
var _layout_progress: float = 0.0
var _full_panel_rect: Rect2 = Rect2()
var _layout_scroll_pos: Vector2 = Vector2.ZERO
var _layout_scroll_size: Vector2 = Vector2.ZERO
var _layout_close_pos: Vector2 = Vector2.ZERO
var _layout_rail_rect: Rect2 = Rect2()
var _pending_open_from: float = 0.0
var _refreshing: bool = false
var _refresh_queued: bool = false
var _waiting_drag_end: bool = false
var _structure_signature: String = ""


func _ready() -> void:
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.gui_input.connect(_on_overlay_gui_input)
	close_button.pressed.connect(_on_close_pressed)
	GameState.groups_changed.connect(_refresh)
	GameState.active_group_changed.connect(_on_active_group_changed)
	GameState.campaign_restarted.connect(_on_campaign_restarted)
	GameState.step_changed.connect(_on_step_changed)
	get_viewport().size_changed.connect(_on_anchor_context_changed)
	_apply_closed_layout()
	_refresh()


func _process(_delta: float) -> void:
	if not _waiting_drag_end:
		return
	if get_viewport() != null and get_viewport().gui_is_dragging():
		return
	_waiting_drag_end = false
	set_process(false)
	if _refresh_queued:
		_refresh_queued = false
		_do_refresh()


func _input(event: InputEvent) -> void:
	if not _open or not _outside_armed or get_viewport().gui_is_dragging():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_outside_press(mb.global_position)


func open_drawer(animate: bool = true) -> void:
	_open = true
	_outside_armed = false
	overlay.visible = true
	panel.visible = true
	panel.clip_contents = false
	_refresh_content()
	_apply_open_layout()
	var continue_from: float = _layout_progress
	_kill_tween()
	_set_panel_progress(1.0)
	if animate:
		_pending_open_from = 0.0 if continue_from >= 0.999 else continue_from
		_set_panel_progress(_pending_open_from)
		call_deferred("_start_open_tween")
	else:
		_set_panel_progress(1.0)
	call_deferred("_scroll_list_to_bottom")
	open_changed.emit(true)
	call_deferred("_arm_outside_close")


func close_drawer(animate: bool = true) -> void:
	_open = false
	_outside_armed = false
	_commit_focused_name_edits()
	_kill_tween()
	if animate and panel.visible:
		_tween = create_tween()
		_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_tween.tween_method(_set_panel_progress, _layout_progress, 0.0, ANIM_DURATION)
		_tween.tween_callback(_finish_close)
	else:
		_finish_close()


func is_open() -> bool:
	return _open


func is_covering_portraits() -> bool:
	return false


func _finish_close() -> void:
	_apply_closed_layout()
	open_changed.emit(false)


func _arm_outside_close() -> void:
	if _open:
		_outside_armed = true


func _start_open_tween() -> void:
	if not _open:
		return
	var from_progress: float = _pending_open_from
	_set_panel_progress(from_progress)
	_kill_tween()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_panel_progress, from_progress, 1.0, ANIM_DURATION)
	_tween.tween_callback(_on_open_tween_finished)


func _on_open_tween_finished() -> void:
	panel.clip_contents = false
	_scroll_list_to_bottom()


func _on_campaign_restarted() -> void:
	close_drawer(false)
	_refresh()


func _on_active_group_changed(_index: int) -> void:
	_refresh()


func _on_step_changed(_step: GameState.Step) -> void:
	_refresh()
	if _open or panel.visible:
		_reposition_open_panel()


func _on_anchor_context_changed() -> void:
	if _open or panel.visible:
		_apply_open_layout()
		_set_panel_progress(_layout_progress)


func _reposition_open_panel() -> void:
	_apply_open_layout()
	_set_panel_progress(1.0 if _open and not _is_tweening() else _layout_progress)


func _is_tweening() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


func _refresh() -> void:
	if _refreshing:
		_refresh_queued = true
		return
	if get_viewport() != null and get_viewport().gui_is_dragging():
		_refresh_queued = true
		_waiting_drag_end = true
		set_process(true)
		return
	_refresh_queued = true
	call_deferred("_flush_refresh")


func _flush_refresh() -> void:
	if not _refresh_queued:
		return
	if get_viewport() != null and get_viewport().gui_is_dragging():
		_waiting_drag_end = true
		set_process(true)
		return
	_refresh_queued = false
	_do_refresh()


func _do_refresh() -> void:
	if _refreshing:
		_refresh_queued = true
		return
	_refreshing = true
	_refresh_content()
	if _open or panel.visible:
		_apply_open_layout()
		var keep_progress: float = _layout_progress
		# Keep current rise progress ; do not replay open animation.
		if _open and not _is_tweening():
			_set_panel_progress(1.0)
			call_deferred("_scroll_list_to_bottom")
		else:
			_set_panel_progress(keep_progress)
	_refreshing = false
	if _refresh_queued:
		_refresh_queued = false
		call_deferred("_flush_refresh")


func _refresh_content() -> void:
	var signature: String = _compute_structure_signature()
	if signature == _structure_signature and not _structure_signature.is_empty():
		_update_row_names_in_place()
		return
	_refresh_group_rows()
	_structure_signature = signature


func _compute_structure_signature() -> String:
	var parts: PackedStringArray = []
	parts.append("a=%d" % GameState.active_group_index)
	var indices: Array = _ordered_location_indices()
	for entry in indices:
		var gi: int = int(entry)
		parts.append("g%d" % gi)
		if gi < 0 or gi >= GameState.player_groups.size():
			continue
		var group: GameState.PlayerGroup = GameState.player_groups[gi] as GameState.PlayerGroup
		for hero in group.heroes:
			parts.append((hero as GameState.Hero).id)
		parts.append("|")
	var colocated: Array = GameState.get_groups_at_current_location()
	parts.append("else=%d" % (GameState.player_groups.size() - colocated.size()))
	return "|".join(parts)


func _update_row_names_in_place() -> void:
	for child in hero_list.get_children():
		var gi: int = -1
		if child.has_meta("drawer_group_row"):
			gi = int(child.get_meta("drawer_group_row"))
		elif child.has_meta("drawer_active_banner"):
			gi = int(child.get_meta("drawer_active_banner"))
		else:
			continue
		if gi < 0 or gi >= GameState.player_groups.size():
			continue
		var group: GameState.PlayerGroup = GameState.player_groups[gi] as GameState.PlayerGroup
		if child.has_method("update_name_text"):
			child.call("update_name_text", group.name)
		if child.has_method("refresh_slot_visuals"):
			child.call("refresh_slot_visuals")


func _ordered_location_indices() -> Array:
	var indices: Array = GameState.get_groups_at_current_location()
	var ordered: Array = []
	var active: int = GameState.active_group_index
	for entry in indices:
		var gi: int = int(entry)
		if gi == active:
			continue
		ordered.append(gi)
	return ordered


func _refresh_group_rows() -> void:
	var previous: Array[Node] = []
	for child in hero_list.get_children():
		previous.append(child)
	for child in previous:
		hero_list.remove_child(child)
		child.queue_free()
	var metrics: Dictionary = Layout.portrait_metrics(self)
	var slot_size: Vector2 = metrics.get("slot_size", Vector2(96, 96))
	var separation: int = int(metrics.get("separation", 8))
	var slot_rects: Array = metrics.get("slot_rects", [])
	var row_width: float = slot_size.x * float(GameState.MAX_HEROES_PER_GROUP)
	if slot_rects.size() >= GameState.MAX_HEROES_PER_GROUP:
		var first: Rect2 = slot_rects[0]
		var last: Rect2 = slot_rects[slot_rects.size() - 1]
		row_width = last.position.x + last.size.x - first.position.x
	if _create_row_script == null:
		_create_row_script = load(CREATE_ROW_PATH) as GDScript
	var create_row: PanelContainer = _create_row_script.new() as PanelContainer
	create_row.call("setup", slot_size, row_width)
	hero_list.add_child(create_row)
	var indices: Array = _ordered_location_indices()
	if _row_script == null:
		_row_script = load(ROW_PATH) as GDScript
	for entry in indices:
		var gi: int = int(entry)
		var row: VBoxContainer = _row_script.new() as VBoxContainer
		row.call("setup", gi, slot_size, separation)
		hero_list.add_child(row)
	var colocated: Array = GameState.get_groups_at_current_location()
	var elsewhere: int = GameState.player_groups.size() - colocated.size()
	if elsewhere > 0:
		var note := Label.new()
		note.text = "%d group(s) elsewhere" % elsewhere
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero_list.add_child(note)
	# Bannière du groupe actif tout en bas (sans slots — ils sont dans %PortraitRow).
	var active: int = GameState.active_group_index
	if active >= 0 and active < GameState.player_groups.size():
		var banner: VBoxContainer = _row_script.new() as VBoxContainer
		banner.call("setup", active, slot_size, separation, true)
		hero_list.add_child(banner)
	_wire_hero_slot_clicks(hero_list)


func _wire_hero_slot_clicks(node: Node) -> void:
	for child in node.get_children():
		if child.has_signal("hero_clicked"):
			var cb := Callable(self, "_on_drawer_slot_hero_clicked")
			if not child.is_connected("hero_clicked", cb):
				child.connect("hero_clicked", cb)
		_wire_hero_slot_clicks(child)


func _on_drawer_slot_hero_clicked(hero: GameState.Hero) -> void:
	hero_clicked.emit(hero)


func _apply_open_layout() -> void:
	var metrics: Dictionary = Layout.portrait_metrics(self)
	var packed: Dictionary = Layout.compute_panel_rect(self, hero_list, close_button, metrics)
	if packed.is_empty():
		return
	_full_panel_rect = packed["panel_rect"]
	_layout_scroll_pos = packed["scroll_pos"]
	_layout_scroll_size = packed["scroll_size"]
	_layout_close_pos = packed["close_pos"]
	_layout_rail_rect = packed["rail_rect"]
	hero_list.custom_minimum_size = Vector2(_layout_scroll_size.x, 0.0)
	close_button.size = close_button.custom_minimum_size
	panel.clip_contents = false


func _scroll_list_to_bottom() -> void:
	if drawer_scroll == null:
		return
	var bar: ScrollBar = drawer_scroll.get_v_scroll_bar()
	if bar != null:
		drawer_scroll.scroll_vertical = int(bar.max_value)


## Conservé pour compatibilité tests / appels différés ; plus de « montée » de rangée active.
func _recompute_rise_delta() -> void:
	pass


func _set_panel_progress(progress: float) -> void:
	_layout_progress = clampf(progress, 0.0, 1.0)
	if _full_panel_rect.size == Vector2.ZERO:
		_apply_open_layout()
	var full: Rect2 = _full_panel_rect
	var h: float = full.size.y * _layout_progress
	var bottom: float = full.position.y + full.size.y
	panel.position = Vector2(full.position.x, bottom - h)
	panel.size = Vector2(full.size.x, h)
	var offset: float = full.size.y - h
	close_button.position = Vector2(_layout_close_pos.x, _layout_close_pos.y + offset)
	close_button.size = close_button.custom_minimum_size
	drawer_scroll.position = Vector2(_layout_scroll_pos.x, _layout_scroll_pos.y + offset)
	drawer_scroll.size = _layout_scroll_size
	rail.position = Vector2(_layout_rail_rect.position.x, _layout_rail_rect.position.y + offset)
	rail.size = _layout_rail_rect.size
	# clip pendant l'anim uniquement ; désactivé au repos (0 ou 1).
	panel.clip_contents = _layout_progress > 0.001 and _layout_progress < 0.999
	panel.modulate.a = 1.0 if _layout_progress > 0.0 else 0.0


func _apply_closed_layout() -> void:
	_layout_progress = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	panel.visible = false
	panel.modulate.a = 0.0
	panel.clip_contents = false
	panel.size = Vector2.ZERO


func _commit_focused_name_edits() -> void:
	for child in hero_list.get_children():
		var gi: int = -1
		if child.has_meta("drawer_group_row"):
			gi = int(child.get_meta("drawer_group_row"))
		elif child.has_meta("drawer_active_banner"):
			gi = int(child.get_meta("drawer_active_banner"))
		else:
			continue
		var edit: LineEdit = child.get_node_or_null("Header/NameEdit") as LineEdit
		if edit == null or not edit.has_focus():
			continue
		if child.has_method("_validate_rename"):
			child.call("_validate_rename", gi, edit, edit.text)
		edit.release_focus()


func _handle_outside_press(global_pos: Vector2) -> void:
	var manage: Control = get_node_or_null("%GroupManageButton") as Control
	if manage != null and manage.get_global_rect().has_point(global_pos):
		close_drawer()
		get_viewport().set_input_as_handled()
		return
	if panel.visible and panel.get_global_rect().has_point(global_pos):
		return
	var row: Control = get_node_or_null("%PortraitRow") as Control
	if row != null and row.get_global_rect().has_point(global_pos):
		return
	close_drawer()
	get_viewport().set_input_as_handled()


func _on_close_pressed() -> void:
	close_drawer()


func _on_overlay_gui_input(event: InputEvent) -> void:
	if not _open or not _outside_armed:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_outside_press(mb.global_position)
			accept_event()


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
