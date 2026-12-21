extends Control

const SLOT_COUNT := 5
## Minimum duration (short texts, including "yo to you"): compatible with the 3 s test.
const AUTO_HIDE_SEC := 3.0
const AUTO_HIDE_MAX_SEC := 10.0
## ~14 caractères / s : au-delà d'environ 42 caractères, la durée s'allonge jusqu'au plafond.
const AUTO_HIDE_READ_CHARS_PER_SEC := 14.0
const SKIP_LABEL := "Skip ▸"

const ZONE_LEFT_FRAC := 0.16
const ZONE_RIGHT_FRAC := 0.87
const ZONE_TOP_FRAC := 0.72
const ZONE_BOTTOM_FRAC := 0.85
const ZONE_GAP_PX := 10.0
const BODY_FONT_SIZE := 26
const SPEAKER_FONT_SIZE := 21
const SKIP_FONT_SIZE := 17
const BODY_LINE_SPACING := 2
const COLOR_BUBBLE_BG := Color(0.05, 0.04, 0.035, 0.90)
const COLOR_BUBBLE_BORDER := Color(0.75, 0.62, 0.34, 0.75)
const COLOR_SPEAKER := Color(0.86, 0.74, 0.46, 1.0)
const COLOR_BODY := Color(0.945, 0.910, 0.835, 1.0)
const COLOR_SKIP := Color(0.86, 0.80, 0.64, 0.95)
const COLOR_SKIP_HOVER := Color(0.96, 0.88, 0.62, 1.0)
const CORNER_RADIUS := 6.0
const POINTER_EDGE_WIDTH := 2.0
const POINTER_OVERLAP_PX := 3.0
const POINTER_SLOT_HEIGHT := 16.0
const POINTER_SLOT_BASE := 21.0
const POINTER_GUARDIAN_LEFT := 18.0
const POINTER_GUARDIAN_DOWN := 8.0
const POINTER_GUARDIAN_BASE := 20.0
const POINTER_GUARDIAN_Y_FRAC := 0.62
const POINTER_CLAMP_PAD := 4.0

@onready var speaker_label: Label = %SpeakerLabel
@onready var body_label: Label = %BodyLabel
@onready var tip: ColorRect = %BubbleTip

var _active: bool = false
var _pending_slot: int = 0
var _portrait_row: Control = null
var _hide_timer: Timer = null
var _skip_button: Button = null
var _current_text: String = ""
## > 0 : durée unique pour la prochaine présentation (voix + pause) ; sinon texte.
var _hide_duration_override: float = -1.0
var _layouting: bool = false
var _pointer: Control = null
var _pointer_mode: String = "none"
var _pointer_slot_index: int = -1
var _pointer_tip_local: Vector2 = Vector2.ZERO
var _pointer_polygon: PackedVector2Array = PackedVector2Array()
var _pointer_edge_a0: Vector2 = Vector2.ZERO
var _pointer_edge_a1: Vector2 = Vector2.ZERO
var _pointer_edge_b0: Vector2 = Vector2.ZERO
var _pointer_edge_b1: Vector2 = Vector2.ZERO


class BubblePointer extends Control:
	var bubble: Control = null

	func _draw() -> void:
		if bubble != null and bubble.has_method("paint_pointer"):
			bubble.call("paint_pointer", self)


func _ready() -> void:
	visible = false
	_active = false
	## Overlay hors du VBox HUD : le conteneur ne doit pas recaler la position à (0, 0).
	top_level = false
	z_index = 40
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_ensure_skip_button()
	_apply_visual_style()
	_hide_speaker_name()
	_hide_tip_permanently()
	_ensure_pointer()
	_ensure_hide_timer()
	resized.connect(_on_resized)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	call_deferred("_reparent_as_overlay")


func _notification(what: int) -> void:
	if what == Container.NOTIFICATION_SORT_CHILDREN or what == NOTIFICATION_RESIZED:
		_sync_pointer_rect()


func _reparent_as_overlay() -> void:
	var host: Node = owner
	if host == null:
		host = _find_main()
	if host == null or get_parent() == host:
		return
	var parent_now: Node = get_parent()
	if parent_now != null:
		parent_now.remove_child(self)
	host.add_child(self)
	## Enfant direct de Main (pas un Container) : position libre, sans top_level.
	top_level = false
	z_index = 40
	layout_mode = 0
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	anchor_right = 0.0
	anchor_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_END
	visible = _active
	clip_contents = false
	if _active:
		_fit_and_place()


func set_portrait_row(row: Control) -> void:
	_portrait_row = row
	if _active:
		_refresh_pointer()


func show_dialogue(
	speaker_slot_index: int, speaker_name: String, text: String, duration_sec: float = -1.0
) -> void:
	_hide_duration_override = duration_sec
	if speaker_slot_index < 0:
		_pending_slot = -1
		set_pointer_target("none")
	else:
		_pending_slot = clampi(speaker_slot_index, 0, SLOT_COUNT - 1)
		set_pointer_target("slot", _pending_slot)
	_present(speaker_name, text)


func show_guardian_dialogue(speaker_name: String, text: String) -> void:
	_hide_duration_override = -1.0
	_pending_slot = -1
	set_pointer_target("guardian")
	_present(speaker_name, text)


func show_neutral_dialogue(text: String) -> void:
	show_dialogue(-1, "", text)


func hide_dialogue() -> void:
	if _hide_timer != null:
		_hide_timer.stop()
	visible = false
	_active = false
	_current_text = ""
	_refresh_pointer()


func is_active() -> bool:
	return _active and visible


func set_pointer_target(mode: String, slot_index: int = -1) -> void:
	var next_mode: String = mode.strip_edges().to_lower()
	if next_mode != "guardian" and next_mode != "slot" and next_mode != "none":
		next_mode = "none"
	_pointer_mode = next_mode
	if _pointer_mode == "slot":
		_pointer_slot_index = clampi(slot_index, 0, SLOT_COUNT - 1)
		_pending_slot = _pointer_slot_index
	else:
		_pointer_slot_index = -1
	_refresh_pointer()


func get_pointer_mode() -> String:
	return _pointer_mode


func get_pointer_slot_index() -> int:
	return _pointer_slot_index


func get_pointer_tip_local() -> Vector2:
	return _pointer_tip_local


func get_pointer_polygon() -> PackedVector2Array:
	return _pointer_polygon


func is_pointer_visible() -> bool:
	return _active and visible and _pointer_mode != "none" and _pointer_polygon.size() >= 3


func get_pointer_fill_color() -> Color:
	return COLOR_BUBBLE_BG


func get_pointer_edge_color() -> Color:
	return COLOR_BUBBLE_BORDER


func paint_pointer(canvas: CanvasItem) -> void:
	if canvas == null or not is_pointer_visible():
		return
	canvas.draw_colored_polygon(_pointer_polygon, COLOR_BUBBLE_BG)
	canvas.draw_line(_pointer_edge_a0, _pointer_edge_a1, COLOR_BUBBLE_BORDER, POINTER_EDGE_WIDTH, true)
	canvas.draw_line(_pointer_edge_b0, _pointer_edge_b1, COLOR_BUBBLE_BORDER, POINTER_EDGE_WIDTH, true)


## Durée d'affichage selon la longueur du texte (min 3 s, plafond 10 s).
func auto_hide_seconds_for(text: String) -> float:
	var n: int = text.strip_edges().length()
	var raw: float = float(n) / AUTO_HIDE_READ_CHARS_PER_SEC
	return clampf(raw, AUTO_HIDE_SEC, AUTO_HIDE_MAX_SEC)


func _present(speaker_name: String, text: String) -> void:
	## Une seule bulle / voix : remplace la précédente et masque le conseil gardien.
	_hide_guardian_advice_bubble()
	_hide_tip_permanently()
	_apply_visual_style()
	_hide_speaker_name()
	_current_text = text
	if speaker_label != null:
		speaker_label.text = speaker_name
	if body_label != null:
		body_label.text = text
	visible = true
	_active = true
	_restart_hide_timer()
	_fit_and_place()
	call_deferred("_fit_and_place")


func _restart_hide_timer() -> void:
	_ensure_hide_timer()
	if _hide_timer == null:
		return
	var shown: String = _current_text
	if shown == "" and body_label != null:
		shown = str(body_label.text)
	var wait_sec: float = auto_hide_seconds_for(shown)
	if _hide_duration_override > 0.0:
		wait_sec = _hide_duration_override
	_hide_duration_override = -1.0
	_hide_timer.stop()
	_hide_timer.start(wait_sec)


func _ensure_hide_timer() -> void:
	if _hide_timer != null and is_instance_valid(_hide_timer):
		return
	_hide_timer = Timer.new()
	_hide_timer.name = "AutoHideTimer"
	_hide_timer.one_shot = true
	_hide_timer.wait_time = AUTO_HIDE_SEC
	_hide_timer.timeout.connect(hide_dialogue)
	add_child(_hide_timer)


func _ensure_skip_button() -> void:
	_skip_button = find_child("SkipButton", true, false) as Button
	var content: VBoxContainer = get_node_or_null("BubbleContent") as VBoxContainer
	if content == null:
		return
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	var body_row: HBoxContainer = content.get_node_or_null("BodyRow") as HBoxContainer
	if body_row == null:
		body_row = HBoxContainer.new()
		body_row.name = "BodyRow"
		body_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_row.add_theme_constant_override("separation", 10)
		content.add_child(body_row)
		var speaker_idx: int = 0
		if speaker_label != null and speaker_label.get_parent() == content:
			speaker_idx = speaker_label.get_index()
		content.move_child(body_row, mini(speaker_idx + 1, content.get_child_count() - 1))
	else:
		body_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if body_label != null and body_label.get_parent() != body_row:
		var old_parent: Node = body_label.get_parent()
		if old_parent != null:
			old_parent.remove_child(body_label)
		body_row.add_child(body_label)
		body_row.move_child(body_label, 0)
	_restore_unique_owner(body_label)
	if body_label != null:
		body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var old_skip_row: Node = content.get_node_or_null("SkipRow")
	if old_skip_row != null:
		if _skip_button != null and _skip_button.get_parent() == old_skip_row:
			old_skip_row.remove_child(_skip_button)
		old_skip_row.queue_free()
	if _skip_button == null:
		_skip_button = Button.new()
		_skip_button.name = "SkipButton"
		_skip_button.text = SKIP_LABEL
		_skip_button.focus_mode = Control.FOCUS_NONE
		_skip_button.flat = true
	if _skip_button.get_parent() != body_row:
		var skip_parent: Node = _skip_button.get_parent()
		if skip_parent != null:
			skip_parent.remove_child(_skip_button)
		body_row.add_child(_skip_button)
	_skip_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_skip_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_style_skip_button()
	if not _skip_button.pressed.is_connected(hide_dialogue):
		_skip_button.pressed.connect(hide_dialogue)
	_skip_button.visible = true


func _style_skip_button() -> void:
	if _skip_button == null:
		return
	var empty := StyleBoxEmpty.new()
	_skip_button.add_theme_stylebox_override("normal", empty)
	_skip_button.add_theme_stylebox_override("hover", empty)
	_skip_button.add_theme_stylebox_override("pressed", empty)
	_skip_button.add_theme_stylebox_override("focus", empty)
	_skip_button.custom_minimum_size = Vector2(64.0, 22.0)
	_skip_button.add_theme_font_size_override("font_size", SKIP_FONT_SIZE)
	_skip_button.add_theme_color_override("font_color", COLOR_SKIP)
	_skip_button.add_theme_color_override("font_hover_color", COLOR_SKIP_HOVER)
	_skip_button.add_theme_color_override("font_pressed_color", COLOR_SKIP_HOVER)


func _apply_visual_style() -> void:
	var style: StyleBoxFlat = get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		style = StyleBoxFlat.new()
	else:
		style = style.duplicate() as StyleBoxFlat
	style.bg_color = COLOR_BUBBLE_BG
	style.border_color = COLOR_BUBBLE_BORDER
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	style.content_margin_left = 18.0
	style.content_margin_top = 8.0
	style.content_margin_right = 18.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)
	clip_contents = false
	if speaker_label != null:
		speaker_label.add_theme_font_size_override("font_size", SPEAKER_FONT_SIZE)
		speaker_label.add_theme_color_override("font_color", COLOR_SPEAKER)
	if body_label != null:
		body_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
		body_label.add_theme_color_override("font_color", COLOR_BODY)
		body_label.add_theme_constant_override("line_spacing", BODY_LINE_SPACING)
		body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		body_label.clip_text = false
	var content: VBoxContainer = get_node_or_null("BubbleContent") as VBoxContainer
	if content != null:
		content.add_theme_constant_override("separation", 3)
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.alignment = BoxContainer.ALIGNMENT_CENTER
	if tip == null:
		tip = get_node_or_null("BubbleTip") as ColorRect
	if tip != null:
		tip.color = COLOR_BUBBLE_BG
	_hide_speaker_name()
	_style_skip_button()


func _restore_unique_owner(node: Node) -> void:
	if node == null:
		return
	var own: Node = owner
	if own == null:
		own = _find_main()
	if own == null:
		return
	if node.owner != own:
		node.owner = own
	node.unique_name_in_owner = true


func _hide_speaker_name() -> void:
	if speaker_label == null:
		speaker_label = get_node_or_null("%SpeakerLabel") as Label
	if speaker_label == null:
		speaker_label = find_child("SpeakerLabel", true, false) as Label
	if speaker_label == null:
		return
	speaker_label.visible = false


func _hide_tip_permanently() -> void:
	if tip == null:
		tip = get_node_or_null("BubbleTip") as ColorRect
	if tip == null:
		return
	tip.visible = false
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.color = COLOR_BUBBLE_BG


func _ensure_pointer() -> void:
	_pointer = get_node_or_null("BubblePointer") as Control
	if _pointer == null:
		var pointer := BubblePointer.new()
		pointer.name = "BubblePointer"
		pointer.bubble = self
		add_child(pointer)
		_pointer = pointer
	elif _pointer is BubblePointer:
		(_pointer as BubblePointer).bubble = self
	_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pointer.top_level = false
	_pointer.clip_contents = false
	_pointer.z_index = 2
	_sync_pointer_rect()
	_refresh_pointer()


func _sync_pointer_rect() -> void:
	if _pointer == null or not is_instance_valid(_pointer):
		return
	_pointer.layout_mode = 0
	_pointer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_pointer.anchor_right = 0.0
	_pointer.anchor_bottom = 0.0
	_pointer.position = Vector2.ZERO
	_pointer.size = size
	_pointer.clip_contents = false


func _refresh_pointer() -> void:
	_rebuild_pointer_geometry()
	if _pointer != null and is_instance_valid(_pointer):
		_sync_pointer_rect()
		_pointer.visible = is_pointer_visible()
		_pointer.queue_redraw()


func _rebuild_pointer_geometry() -> void:
	_pointer_polygon = PackedVector2Array()
	_pointer_tip_local = Vector2.ZERO
	_pointer_edge_a0 = Vector2.ZERO
	_pointer_edge_a1 = Vector2.ZERO
	_pointer_edge_b0 = Vector2.ZERO
	_pointer_edge_b1 = Vector2.ZERO
	if not _active or _pointer_mode == "none":
		return
	if size.x < 24.0 or size.y < 16.0:
		return
	if _pointer_mode == "guardian":
		_build_guardian_pointer()
	elif _pointer_mode == "slot":
		_build_slot_pointer()


func _build_guardian_pointer() -> void:
	var half_base: float = POINTER_GUARDIAN_BASE * 0.5
	var cy: float = clampf(
		size.y * POINTER_GUARDIAN_Y_FRAC,
		CORNER_RADIUS + half_base + POINTER_CLAMP_PAD,
		size.y - CORNER_RADIUS - half_base - POINTER_CLAMP_PAD
	)
	var overlap: float = POINTER_OVERLAP_PX
	var base_top := Vector2(0.0, cy - half_base)
	var base_bottom := Vector2(0.0, cy + half_base)
	var tip := Vector2(-POINTER_GUARDIAN_LEFT, cy + POINTER_GUARDIAN_DOWN)
	_pointer_tip_local = tip
	_pointer_polygon = PackedVector2Array([
		Vector2(overlap, cy - half_base),
		Vector2(overlap, cy + half_base),
		tip,
	])
	_pointer_edge_a0 = base_top
	_pointer_edge_a1 = tip
	_pointer_edge_b0 = base_bottom
	_pointer_edge_b1 = tip


func _build_slot_pointer() -> void:
	var half_base: float = POINTER_SLOT_BASE * 0.5
	var min_x: float = CORNER_RADIUS + half_base + POINTER_CLAMP_PAD
	var max_x: float = size.x - CORNER_RADIUS - half_base - POINTER_CLAMP_PAD
	if max_x < min_x:
		min_x = size.x * 0.5
		max_x = min_x
	var cx: float = clampf(_slot_center_x_local(_pointer_slot_index), min_x, max_x)
	var overlap: float = POINTER_OVERLAP_PX
	var base_left := Vector2(cx - half_base, size.y)
	var base_right := Vector2(cx + half_base, size.y)
	var tip := Vector2(cx, size.y + POINTER_SLOT_HEIGHT)
	_pointer_tip_local = tip
	_pointer_polygon = PackedVector2Array([
		Vector2(cx - half_base, size.y - overlap),
		Vector2(cx + half_base, size.y - overlap),
		tip,
	])
	_pointer_edge_a0 = base_left
	_pointer_edge_a1 = tip
	_pointer_edge_b0 = base_right
	_pointer_edge_b1 = tip


func _slot_center_x_local(slot_index: int) -> float:
	var fallback: float = (float(slot_index) + 0.5) / float(SLOT_COUNT) * size.x
	if _portrait_row == null or not is_instance_valid(_portrait_row):
		return fallback
	if slot_index < 0 or slot_index >= _portrait_row.get_child_count():
		return fallback
	var slot: Control = _portrait_row.get_child(slot_index) as Control
	if slot == null or not is_instance_valid(slot):
		return fallback
	var rect: Rect2 = slot.get_global_rect()
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		return fallback
	var global_cx: float = rect.position.x + rect.size.x * 0.5
	return global_cx - global_position.x


func _hide_guardian_advice_bubble() -> void:
	var advisor: Node = _find_guardian_advisor()
	if advisor != null and advisor.has_method("clear_advice"):
		advisor.call("clear_advice")


func _find_main() -> Node:
	if owner != null:
		return owner
	var n: Node = get_parent()
	while n != null:
		if n.get_node_or_null("GuardianAdvisor") != null:
			return n
		n = n.get_parent()
	return get_parent()


func _find_guardian_advisor() -> Node:
	var n: Node = self
	while n != null:
		var advisor: Node = n.get_node_or_null("GuardianAdvisor")
		if advisor != null:
			return advisor
		n = n.get_parent()
	var main: Node = _find_main()
	if main != null:
		return main.find_child("GuardianAdvisor", true, false)
	return null


func _on_resized() -> void:
	if _active and not _layouting:
		_fit_and_place()
		_hide_tip_permanently()
	else:
		_refresh_pointer()


func _on_viewport_resized() -> void:
	if _active:
		call_deferred("_fit_and_place")


func _viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var vis: Rect2 = vp.get_visible_rect()
		if vis.size.x > 1.0 and vis.size.y > 1.0:
			return vis.size
	var parent_ctrl: Control = get_parent() as Control
	if parent_ctrl != null and parent_ctrl.size.x > 1.0:
		return parent_ctrl.size
	return Vector2(1280, 720)


func _usable_rect(ctrl: Control) -> Rect2:
	if ctrl == null or not is_instance_valid(ctrl):
		return Rect2()
	if not ctrl.is_visible_in_tree():
		return Rect2()
	var r: Rect2 = ctrl.get_global_rect()
	if r.size.x < 8.0 or r.size.y < 8.0:
		return Rect2()
	return r


func _find_named_control(node_name: String) -> Control:
	var main: Node = _find_main()
	if main == null:
		return null
	var n: Node = main.get_node_or_null(node_name)
	if n == null and node_name.begins_with("%"):
		n = main.get_node_or_null(node_name)
	if n == null:
		n = main.find_child(node_name.trim_prefix("%"), true, false)
	return n as Control


func _rect_bottom(rect: Rect2) -> float:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return -1.0
	return rect.position.y + rect.size.y


func _modal_host_visible(host: Control) -> bool:
	if host == null or not is_instance_valid(host):
		return false
	if host.has_method("is_open") and not bool(host.call("is_open")):
		return false
	if host.has_method("is_dilemma_open") and not bool(host.call("is_dilemma_open")):
		return false
	return host.is_visible_in_tree()


func _modal_vertical_bottom(host: Control) -> float:
	if not _modal_host_visible(host):
		return -1.0
	var modal_bottom: float = -1.0
	var card_names: PackedStringArray = PackedStringArray(["CardPreview", "InspectCardFace"])
	for card_name in card_names:
		var card_bottom: float = _rect_bottom(
			_usable_rect(host.find_child(card_name, true, false) as Control)
		)
		if card_bottom >= 0.0:
			modal_bottom = maxf(modal_bottom, card_bottom)
	var sheet_bottom: float = _rect_bottom(
		_usable_rect(host.find_child("SheetPanel", true, false) as Control)
	)
	if sheet_bottom >= 0.0:
		modal_bottom = maxf(modal_bottom, sheet_bottom)
	return modal_bottom


func _bonus_triangles_top() -> float:
	var main: Node = _find_main()
	if main == null:
		return -1.0
	var best: float = INF
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if str(node.name) == "BonusReadyTriangle":
			var tri: Control = node as Control
			var rect: Rect2 = _usable_rect(tri)
			if rect.size.y > 0.0:
				best = minf(best, rect.position.y)
		for child in node.get_children():
			stack.append(child)
	if best == INF:
		return -1.0
	return best


func _dialogue_zone() -> Rect2:
	var vp: Vector2 = _viewport_size()
	var left: float = vp.x * ZONE_LEFT_FRAC
	var right: float = vp.x * ZONE_RIGHT_FRAC
	var top: float = vp.y * ZONE_TOP_FRAC
	var bottom: float = vp.y * ZONE_BOTTOM_FRAC

	## Horizontal : inchangé (carte/fiche seulement une fois en place).
	var card_rect: Rect2 = Rect2()
	var sheet_rect: Rect2 = Rect2()
	var panel: Control = _find_named_control("CardDetailPanel")
	if panel != null:
		var card_ready: bool = true
		if panel.has_method("is_card_in_place"):
			card_ready = bool(panel.call("is_card_in_place"))
		var sheet_ready: bool = true
		if panel.has_method("is_description_visible"):
			sheet_ready = bool(panel.call("is_description_visible"))
		if card_ready:
			card_rect = _usable_rect(panel.find_child("CardPreview", true, false) as Control)
		if sheet_ready:
			sheet_rect = _usable_rect(panel.find_child("SheetPanel", true, false) as Control)
	if card_rect.size.x > 0.0:
		left = card_rect.position.x
	if sheet_rect.size.x > 0.0:
		right = sheet_rect.position.x + sheet_rect.size.x

	## Vertical : bas réel de la carte/fiche dès que les rects sont valides,
	## y compris pendant l'animation d'ouverture. Jamais le repli CardHand.
	var modal_bottom: float = _modal_vertical_bottom(panel)
	var dilemma: Control = _find_named_control("DilemmaOverlay")
	modal_bottom = maxf(modal_bottom, _modal_vertical_bottom(dilemma))
	if modal_bottom >= 0.0:
		top = maxf(top, modal_bottom + ZONE_GAP_PX)
	top = maxf(top, vp.y * ZONE_TOP_FRAC)

	var portrait_line: Control = _find_named_control("%PortraitLine")
	if portrait_line == null:
		portrait_line = _portrait_row
	if portrait_line == null:
		portrait_line = _find_named_control("%PortraitRow")
	var portraits: Rect2 = _usable_rect(portrait_line)
	if portraits.size.y > 0.0:
		bottom = minf(bottom, portraits.position.y - ZONE_GAP_PX)
	var tri_top: float = _bonus_triangles_top()
	if tri_top >= 0.0:
		bottom = minf(bottom, tri_top - ZONE_GAP_PX)
	var food: Control = _find_named_control("ActiveGroupFoodBox")
	var food_rect: Rect2 = _usable_rect(food)
	if food_rect.size.y > 0.0:
		bottom = minf(bottom, food_rect.position.y - ZONE_GAP_PX)

	if right - left < 240.0:
		left = vp.x * ZONE_LEFT_FRAC
		right = vp.x * ZONE_RIGHT_FRAC
	if bottom - top < 48.0:
		top = vp.y * ZONE_TOP_FRAC
		bottom = vp.y * ZONE_BOTTOM_FRAC
	return Rect2(left, top, maxf(240.0, right - left), maxf(48.0, bottom - top))


func _fit_and_place() -> void:
	if not _active or _layouting:
		return
	_layouting = true
	_hide_tip_permanently()
	_hide_speaker_name()
	var zone: Rect2 = _dialogue_zone()
	custom_minimum_size = Vector2(zone.size.x, 0.0)
	if body_label != null:
		var skip_w: float = 74.0
		if _skip_button != null:
			skip_w = maxf(skip_w, _skip_button.get_combined_minimum_size().x + 10.0)
		var inner_w: float = maxf(64.0, zone.size.x - 40.0 - skip_w)
		body_label.custom_minimum_size = Vector2(inner_w, 0.0)
	size = Vector2(zone.size.x, maxf(size.y, 1.0))
	var min_size: Vector2 = get_combined_minimum_size()
	var height: float = maxf(min_size.y, 1.0)
	size = Vector2(zone.size.x, height)
	_place_in_zone(zone, height)
	_refresh_pointer()
	_layouting = false


func _place_in_zone(zone: Rect2, height: float) -> void:
	var band_top: float = zone.position.y
	var band_bottom: float = zone.position.y + zone.size.y
	var y: float = band_top
	var slack: float = zone.size.y - height
	if slack >= 16.0:
		## La bulle tient largement : centrage vertical dans la bande libre.
		y = band_top + slack * 0.5
	elif height <= zone.size.y and y + height > band_bottom:
		## Coller le bas au-dessus des portraits, sans remonter au-dessus du modal.
		y = band_bottom - height
	if height > zone.size.y:
		## Overflow vraiment nécessaire : coller le bas à la bande, jamais sur le modal.
		y = maxf(band_bottom - height, band_top)
	y = maxf(y, band_top)
	var target := Vector2(zone.position.x, y)
	var parent_ctrl: Control = get_parent() as Control
	if parent_ctrl != null:
		position = target - parent_ctrl.global_position
	else:
		global_position = target
