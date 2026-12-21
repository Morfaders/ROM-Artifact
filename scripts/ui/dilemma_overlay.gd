class_name DilemmaOverlay
extends Control

## Overlay plein écran de dilemme obligatoire en cartes.
## Choix strict : pas de fermeture, Escape consommé, fond bloquant.
## Clic carte → fiche détail (pas d'exécution) ; « Choisir » confirme.
## La fiche en avant-plan réutilise CardDetailPanel (même layout que les cartes normales).

signal dilemma_card_chosen(card: CardData)
signal dilemma_card_inspected(card: CardData)
signal closed

const DilemmaUiBuilder := preload("res://scripts/ui/dilemma/dilemma_ui_builder.gd")
const DilemmaLayout := preload("res://scripts/ui/dilemma/dilemma_layout.gd")
const DilemmaDetailHandScript := preload("res://scripts/ui/dilemma/dilemma_detail_hand.gd")

const Z_OVERLAY := 90
const VEIL_ALPHA := 0.62
const BASE_CARD_W := 260.0
const MIN_CARD_W_HD := 260.0
const MIN_CARD_W_720 := 248.0
const HOVER_LIFT := 22.0
const HOVER_SEC := 0.15
const FAN_ROT_MIN := -10.0
const FAN_ROT_MAX := 10.0
const ARC_LIFT := 16.0
const OVERLAP_RATIO := 0.38
const SMALL_FAN_MAX := 3
const SMALL_FAN_GAP := 16.0
const TITLE_TOP_HD := 100.0
const TITLE_TOP_720 := 80.0
const PORTRAIT_RESERVE_HD := 132.0
const PORTRAIT_RESERVE_720 := 120.0
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1)
const COLOR_GOLD_BRIGHT := Color(0.973, 0.847, 0.471, 1)
const COLOR_MUTED := Color(0.72, 0.70, 0.64, 0.92)
const COLOR_TEXT := Color(0.945, 0.910, 0.835, 1)
const COLOR_BG := Color(0.055, 0.045, 0.035, 0.78)
const COLOR_OK := Color(0.361, 0.729, 0.494, 1)
const CINZEL_PATHS: Array[String] = [
	"res://assets/fonts/cinzel-latin-700-normal.woff2",
	"res://assets/fonts/Cinzel.ttf",
]

var _veil: ColorRect = null
var _fan_root: Control = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _fan_host: Control = null
var _card_detail: Control = null
var _detail_hand: Node = null
var _displayed_cards: Array = []
var _card_slots: Array[Control] = []
var _on_choice: Callable = Callable()
var _open: bool = false
var _choosing: bool = false
var _built: bool = false
var _inspecting: bool = false
var _inspected_card: CardData = null
var _inspected_index: int = -1
var _hovered_index: int = -1
var _card_w: float = BASE_CARD_W
var _card_h: float = BASE_CARD_W * 1.5
var _source_rect: Rect2 = Rect2()
var _source_rotation: float = 0.0


func _ready() -> void:
	_ensure_built()
	set_process_input(true)
	resized.connect(_layout_all)
	var vp := get_viewport()
	if vp != null:
		vp.size_changed.connect(_layout_all)


func show_dilemma(
	title: String,
	cards: Array,
	on_choice: Callable = Callable(),
	subtitle: String = "Mandatory choice"
) -> void:
	_ensure_built()
	_close_detail_immediate()
	_on_choice = on_choice
	_choosing = false
	_inspecting = false
	_inspected_card = null
	_inspected_index = -1
	_hovered_index = -1
	_title_label.text = title
	_subtitle_label.text = subtitle if subtitle.strip_edges() != "" else "Mandatory choice"
	_rebuild_cards(cards)
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	move_to_front()
	_show_fan_mode()
	call_deferred("_layout_all")


func hide_dilemma() -> void:
	if not _open:
		return
	_close_detail_immediate()
	_open = false
	_choosing = false
	_inspecting = false
	_inspected_card = null
	_inspected_index = -1
	_restore_fan_visuals()
	visible = false
	_on_choice = Callable()
	closed.emit()


func is_dilemma_open() -> bool:
	return _open and visible


func get_displayed_cards() -> Array:
	return _displayed_cards.duplicate()


func get_inspected_card() -> CardData:
	return _inspected_card


func is_inspecting_card() -> bool:
	return _inspecting and _inspected_card != null


func is_animating() -> bool:
	return _card_detail != null and _card_detail.has_method("is_animating") and bool(_card_detail.call("is_animating"))


func is_returning() -> bool:
	return _card_detail != null and _card_detail.has_method("is_returning") and bool(_card_detail.call("is_returning"))


func is_card_in_place() -> bool:
	return (
		_card_detail != null
		and _card_detail.has_method("is_card_in_place")
		and bool(_card_detail.call("is_card_in_place"))
	)


func is_description_visible() -> bool:
	return (
		_card_detail != null
		and _card_detail.has_method("is_description_visible")
		and bool(_card_detail.call("is_description_visible"))
	)


func get_card_display_size() -> Vector2:
	return Vector2(_card_w, _card_h)


func rest_global_rect_for_card(card: CardData) -> Rect2:
	var idx: int = _index_of_card(card)
	var pose: Dictionary = _rest_pose_for_index(idx)
	var rect: Rect2 = pose.get("rect", Rect2()) as Rect2
	return Rect2(global_position + rect.position, rect.size)


func rest_rotation_for_card(card: CardData) -> float:
	var idx: int = _index_of_card(card)
	var pose: Dictionary = _rest_pose_for_index(idx)
	return float(pose.get("rot", 0.0))


func inspect_card(card: Variant) -> void:
	if not is_dilemma_open() or _choosing or is_returning() or card == null:
		return
	var idx: int = _index_of_card(card)
	if idx < 0:
		return
	## Navigation ←/→ pendant la fiche déjà ouverte : pas de nouveau vol.
	if _inspecting and is_description_visible() and not is_animating():
		_inspected_index = idx
		_inspected_card = _displayed_cards[idx] as CardData
		if _card_detail != null and _card_detail.has_method("switch_open_card"):
			_card_detail.call("switch_open_card", _inspected_card)
		else:
			dilemma_card_inspected.emit(_inspected_card)
		return
	if _inspecting and is_animating():
		return
	_capture_source_pose(idx)
	_inspected_index = idx
	_inspected_card = _displayed_cards[idx] as CardData
	_inspecting = true
	_hovered_index = -1
	_hide_source_slot()
	if _fan_root != null:
		_fan_root.visible = false
	if _card_detail != null and _card_detail.has_method("open_card"):
		var global_src := Rect2(global_position + _source_rect.position, _source_rect.size)
		_card_detail.call("open_card", _inspected_card, global_src, _source_rotation)
	dilemma_card_inspected.emit(_inspected_card)


func back_to_fan() -> void:
	if not is_dilemma_open() or not _inspecting:
		return
	if is_returning():
		return
	_prepare_fan_for_return()
	if _card_detail != null and _card_detail.has_method("close_with_return"):
		_card_detail.call("close_with_return")


func finish_animation_for_test() -> void:
	if not is_dilemma_open() or _card_detail == null:
		return
	if is_returning() and _card_detail.has_method("finish_return_animation_for_test"):
		_card_detail.call("finish_return_animation_for_test")
	elif _inspecting and _card_detail.has_method("finish_open_animation_for_test"):
		_card_detail.call("finish_open_animation_for_test")


func confirm_inspected_card() -> void:
	if not is_inspecting_card():
		return
	choose_card(_inspected_card)


func choose_card(card: Variant) -> void:
	if not is_dilemma_open() or _choosing or card == null:
		return
	var chosen: CardData = card as CardData
	if chosen == null:
		return
	var found := false
	for entry in _displayed_cards:
		if entry != null and str(entry.id) == str(chosen.id):
			found = true
			chosen = entry as CardData
			break
	if not found:
		return
	_choosing = true
	dilemma_card_chosen.emit(chosen)
	if _on_choice.is_valid():
		_on_choice.call(chosen)
	hide_dilemma()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var built: Dictionary = DilemmaUiBuilder.build(self, {
		"veil_gui_input": _on_veil_gui_input,
	})
	_veil = built["veil"] as ColorRect
	_fan_root = built["fan_root"] as Control
	_title_label = built["title_label"] as Label
	_subtitle_label = built["subtitle_label"] as Label
	_fan_host = built["fan_host"] as Control
	_ensure_detail_panel()


func _ensure_detail_panel() -> void:
	if _card_detail != null and is_instance_valid(_card_detail):
		return
	_detail_hand = DilemmaDetailHandScript.new()
	_detail_hand.call("setup", self)
	add_child(_detail_hand)
	var panel_script: Script = load("res://scripts/ui/card_detail_panel.gd") as Script
	_card_detail = panel_script.new() as Control
	_card_detail.name = "CardDetailPanel"
	add_child(_card_detail)
	if _card_detail.has_method("set_choice_mode"):
		_card_detail.call("set_choice_mode", true)
	if _card_detail.has_method("bind_hand"):
		_card_detail.call("bind_hand", _detail_hand)
	if _card_detail.has_signal("choice_confirmed"):
		_card_detail.connect("choice_confirmed", _on_detail_choice_confirmed)
	if _card_detail.has_signal("card_navigated"):
		_card_detail.connect("card_navigated", _on_detail_card_navigated)
	if _card_detail.has_signal("return_started"):
		_card_detail.connect("return_started", _on_detail_return_started)
	if _card_detail.has_signal("open_changed"):
		_card_detail.connect("open_changed", _on_detail_open_changed)


func _rebuild_cards(cards: Array) -> void:
	_displayed_cards.clear()
	_card_slots.clear()
	if _fan_host == null:
		return
	var rebuilt: Dictionary = DilemmaUiBuilder.rebuild_cards(
		_fan_host, cards, _on_slot_hover, _on_slot_gui_input
	)
	_displayed_cards = rebuilt["displayed_cards"] as Array
	var slots: Array = rebuilt["card_slots"] as Array
	for slot_v in slots:
		_card_slots.append(slot_v as Control)


func _layout_all() -> void:
	if not _built:
		return
	var vp: Vector2 = _viewport_size()
	_compute_card_size(vp)
	_layout_fan(vp)


func _viewport_size() -> Vector2:
	return DilemmaLayout.viewport_size(self)


func _min_card_w(vp: Vector2) -> float:
	return DilemmaLayout.min_card_w(vp)


func _title_top(vp: Vector2) -> float:
	return DilemmaLayout.title_top(vp)


func _portrait_reserve(vp: Vector2) -> float:
	return DilemmaLayout.portrait_reserve(vp)


func _aabb_size(card_w: float, card_h: float, rot_deg: float) -> Vector2:
	return DilemmaLayout.aabb_size(card_w, card_h, rot_deg)


func _fan_step(count: int) -> float:
	return DilemmaLayout.fan_step(count, _card_w, _card_h)


func _compute_card_size(vp: Vector2) -> void:
	var card_size: Vector2 = DilemmaLayout.compute_card_size(vp, _displayed_cards.size())
	_card_w = card_size.x
	_card_h = card_size.y


func _layout_fan(vp: Vector2) -> void:
	DilemmaLayout.layout_fan(
		vp,
		_title_label,
		_subtitle_label,
		_fan_host,
		_card_slots,
		_card_w,
		_card_h,
		_hovered_index,
		_inspecting
	)


func _show_fan_mode() -> void:
	if _fan_root != null:
		_fan_root.visible = true
		_fan_root.modulate = Color(1, 1, 1, 1)
	_restore_fan_visuals()
	_layout_all()


func _prepare_fan_for_return() -> void:
	if _fan_root != null:
		_fan_root.visible = true
		_fan_root.modulate = Color(1, 1, 1, 1)
	_restore_fan_visuals()
	_hide_source_slot()
	_layout_fan(_viewport_size())
	if _inspected_card != null:
		_source_rect = rest_global_rect_for_card(_inspected_card)
		_source_rect.position -= global_position
		_source_rotation = rest_rotation_for_card(_inspected_card)
		if _card_detail != null and _card_detail.has_method("set_source"):
			_card_detail.call(
				"set_source",
				Rect2(global_position + _source_rect.position, _source_rect.size),
				_source_rotation
			)


func _hide_source_slot() -> void:
	if _inspected_index < 0 or _inspected_index >= _card_slots.size():
		return
	var slot: Control = _card_slots[_inspected_index]
	if slot != null and is_instance_valid(slot):
		slot.visible = false


func _restore_fan_visuals() -> void:
	if _fan_root != null:
		_fan_root.modulate = Color(1, 1, 1, 1)
	for slot in _card_slots:
		if slot != null and is_instance_valid(slot):
			slot.visible = true
			slot.modulate = Color(1, 1, 1, 1)
			slot.mouse_filter = Control.MOUSE_FILTER_STOP


func _capture_source_pose(idx: int) -> void:
	_source_rect = Rect2()
	_source_rotation = 0.0
	if idx < 0 or idx >= _card_slots.size():
		return
	var slot: Control = _card_slots[idx]
	if slot == null or not is_instance_valid(slot):
		return
	var local_pos: Vector2 = _fan_host.position + slot.position
	_source_rect = Rect2(local_pos, slot.size)
	_source_rotation = slot.rotation_degrees


func _rest_pose_for_index(idx: int) -> Dictionary:
	return DilemmaLayout.rest_pose_for_index(
		idx, _card_slots, _fan_host, _source_rect, _source_rotation
	)


func _close_detail_immediate() -> void:
	if _card_detail != null and is_instance_valid(_card_detail) and _card_detail.has_method("close_panel"):
		_card_detail.call("close_panel")


func _on_detail_choice_confirmed(card: CardData) -> void:
	choose_card(card)


func _on_detail_card_navigated(card: CardData) -> void:
	if card == null:
		return
	_inspected_card = card
	_inspected_index = _index_of_card(card)
	dilemma_card_inspected.emit(card)


func _on_detail_return_started() -> void:
	_prepare_fan_for_return()


func _on_detail_open_changed(is_open: bool) -> void:
	if is_open:
		return
	_inspecting = false
	_inspected_card = null
	_inspected_index = -1
	if _open:
		_show_fan_mode()


func _index_of_card(card: Variant) -> int:
	if card == null:
		return -1
	var cid: String = str(card.id) if card is Object else str(card)
	for i in range(_displayed_cards.size()):
		var entry: Variant = _displayed_cards[i]
		if entry != null and str(entry.id) == cid:
			return i
	return -1


func _on_slot_hover(slot: Control, hovered: bool) -> void:
	if slot == null or not is_instance_valid(slot) or _inspecting or is_returning():
		return
	var idx: int = int(slot.get_meta("index", -1))
	if hovered:
		_hovered_index = idx
		_apply_hover_state()
	elif _hovered_index == idx:
		call_deferred("_clear_hover_if_still", idx)


func _clear_hover_if_still(idx: int) -> void:
	if _hovered_index == idx:
		_hovered_index = -1
		_apply_hover_state()


func _apply_hover_state() -> void:
	for i in range(_card_slots.size()):
		var node: Control = _card_slots[i]
		if not is_instance_valid(node):
			continue
		var base_local: Vector2 = node.get_meta("base_local", node.position) as Vector2
		var rest_rot: float = float(node.get_meta("rest_rot", node.rotation_degrees))
		var rest_z: int = int(node.get_meta("rest_z", i))
		var is_hovered: bool = i == _hovered_index
		var target_pos: Vector2 = base_local + Vector2(0.0, -HOVER_LIFT if is_hovered else 0.0)
		var target_rot: float = 0.0 if is_hovered else rest_rot
		if is_hovered:
			node.z_index = 20
			_fan_host.move_child(node, _fan_host.get_child_count() - 1)
		else:
			node.z_index = rest_z
		if node.has_meta("hover_tween"):
			var old: Variant = node.get_meta("hover_tween")
			if old is Tween and is_instance_valid(old):
				(old as Tween).kill()
			node.remove_meta("hover_tween")
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "position", target_pos, HOVER_SEC)
		tw.tween_property(node, "rotation_degrees", target_rot, HOVER_SEC)
		node.set_meta("hover_tween", tw)


func _on_slot_gui_input(event: InputEvent, card: CardData) -> void:
	if _inspecting or is_returning() or is_animating():
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		inspect_card(card)
		accept_event()


func _on_veil_gui_input(event: InputEvent) -> void:
	if not is_dilemma_open():
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _inspecting and not is_returning():
		back_to_fan()
		_veil.accept_event()


func _input(event: InputEvent) -> void:
	if not is_dilemma_open():
		return
	var is_cancel := false
	if event.is_action_pressed("ui_cancel"):
		is_cancel = true
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			is_cancel = true
	if is_cancel:
		if _inspecting and not is_returning():
			back_to_fan()
		get_viewport().set_input_as_handled()
		return
	if not _inspecting or is_returning() or not is_description_visible():
		return
	if event is InputEventKey:
		var nav := event as InputEventKey
		if nav.pressed and not nav.echo and (nav.keycode == KEY_LEFT or nav.keycode == KEY_RIGHT):
			var step: int = -1 if nav.keycode == KEY_LEFT else 1
			var idx: int = _inspected_index + step
			if idx < 0:
				idx = _displayed_cards.size() - 1
			elif idx >= _displayed_cards.size():
				idx = 0
			inspect_card(_displayed_cards[idx])
			get_viewport().set_input_as_handled()


func _load_cinzel() -> Font:
	return DilemmaUiBuilder.load_cinzel()
