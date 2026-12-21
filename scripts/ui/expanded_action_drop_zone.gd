extends Control

## Cible de dépôt invisible : région bas-droite (proportions 765/1280 × 210/720).
## Même effet que CardDropZone. Ne dessine rien. Hors layout (top_level).
## IGNORE hors drag (clics portraits / Next Turn / fiche) ; STOP seulement pendant un drag.
## Next Turn / Tour N : set_drag_forwarding + _has_point pour ne pas les avaler.

const CardDropZoneScript := preload("res://scripts/ui/card_drop_zone.gd")
const HandCardScript := preload("res://scripts/ui/hand_card.gd")

## Capture Anthony 1280×720 : x ≈ 765→1280, y ≈ 210→720.
const LEFT_FRAC := 765.0 / 1280.0
const TOP_FRAC := 210.0 / 720.0

var _exclude: Array[Control] = []
var _forward_wired: bool = false
## Toujours true en jeu : hits seulement pendant un drag (_sync_mouse_filter).
## Ne pas couper pour PendingActionSlot — le remplacement doit rester sur la région élargie.
var _allow_drop_hits: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	z_index = 0
	set_process(true)
	call_deferred("_bind_and_layout")


func _exit_tree() -> void:
	_unbind_viewport()


func _process(_delta: float) -> void:
	_sync_mouse_filter()


func set_drop_hits_enabled(enabled: bool) -> void:
	_allow_drop_hits = enabled
	_sync_mouse_filter()


func is_drop_hits_enabled() -> bool:
	return _allow_drop_hits


func _sync_mouse_filter() -> void:
	var dragging := false
	var vp := get_viewport()
	if vp != null:
		dragging = vp.gui_is_dragging()
	var want: Control.MouseFilter = Control.MOUSE_FILTER_IGNORE
	if _allow_drop_hits and dragging:
		want = Control.MOUSE_FILTER_STOP
	if mouse_filter != want:
		mouse_filter = want


func _bind_and_layout() -> void:
	_unbind_viewport()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_layout_to_viewport):
		vp.size_changed.connect(_layout_to_viewport)
	_wire_drag_forwarding()
	_refresh_exclude_list()
	_layout_to_viewport()
	_sync_mouse_filter()


func _unbind_viewport() -> void:
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_layout_to_viewport):
		vp.size_changed.disconnect(_layout_to_viewport)


func _layout_to_viewport() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vs: Vector2 = Vector2(vp.get_visible_rect().size)
	if vs.x < 1.0 or vs.y < 1.0:
		call_deferred("_layout_to_viewport")
		return
	var left: float = vs.x * LEFT_FRAC
	var top: float = vs.y * TOP_FRAC
	global_position = Vector2(left, top)
	size = Vector2(vs.x - left, vs.y - top)
	custom_minimum_size = size
	_refresh_exclude_list()


func _find_main() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	for child in tree.root.get_children():
		if child.get_node_or_null("%StepHost") != null:
			return child
	if tree.current_scene != null and tree.current_scene.get_node_or_null("%StepHost") != null:
		return tree.current_scene
	var p: Node = get_parent()
	while p != null:
		if p.get_node_or_null("%StepHost") != null:
			return p
		p = p.get_parent()
	return null


func _refresh_exclude_list() -> void:
	_exclude.clear()
	var main: Node = _find_main()
	if main == null:
		return
	var names: Array[String] = [
		"%NextTurnButton",
		"%TurnLabel",
		"%CardDropZone",
		"%PortraitRow",
		"%GroupControls",
		"%GroupManageButton",
		"%DialogueBubble",
		"%TopRightButtons",
		"%CharacterDetailPanel",
	]
	for n in names:
		var node: Node = main.get_node_or_null(n)
		if node is Control:
			_exclude.append(node as Control)
	var turn_lbl: Control = main.get_node_or_null("%TurnLabel") as Control
	if turn_lbl != null:
		var box: Node = turn_lbl.get_parent()
		if box is Control and not _exclude.has(box):
			_exclude.append(box as Control)
	## Fiche carte (nav / Choisir) si présente sous main.
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	if detail != null and not _exclude.has(detail):
		_exclude.append(detail)
	var step_host: Node = main.get_node_or_null("%StepHost")
	if step_host != null and step_host.get_child_count() > 0:
		var loc: Node = step_host.get_child(0)
		var slot: Control = loc.get_node_or_null("PendingActionSlot") as Control
		if slot != null:
			_exclude.append(slot)


func _wire_drag_forwarding() -> void:
	if _forward_wired:
		return
	var main: Node = _find_main()
	if main == null:
		return
	var next_btn: Control = main.get_node_or_null("%NextTurnButton") as Control
	var turn_lbl: Control = main.get_node_or_null("%TurnLabel") as Control
	var turn_box: Control = null
	if turn_lbl != null:
		turn_box = turn_lbl.get_parent() as Control
	var can_cb := func(_at: Vector2, data: Variant) -> bool: return _can_drop_data(Vector2.ZERO, data)
	## Vector2.ZERO → _drop_release_center utilise get_global_mouse_position() (là où est l'aperçu).
	var drop_cb := func(_at: Vector2, data: Variant) -> void: _drop_data(Vector2.ZERO, data)
	if next_btn != null:
		next_btn.set_drag_forwarding(Callable(), can_cb, drop_cb)
	if turn_box != null:
		turn_box.set_drag_forwarding(Callable(), can_cb, drop_cb)
	elif turn_lbl != null:
		turn_lbl.set_drag_forwarding(Callable(), can_cb, drop_cb)
	_forward_wired = next_btn != null or turn_box != null or turn_lbl != null


## Pendant un drag STOP : laisser Next Turn / slot / cadre coins recevoir l'événement.
func _has_point(point: Vector2) -> bool:
	if point.x < 0.0 or point.y < 0.0 or point.x > size.x or point.y > size.y:
		return false
	var global_pt: Vector2 = global_position + point
	_refresh_exclude_list()
	for ctrl in _exclude:
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		if not ctrl.is_visible_in_tree():
			continue
		if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if ctrl.get_global_rect().has_point(global_pt):
			return false
	return true


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var loc: Node = _find_current_location()
	if loc != null and loc.has_method("can_drop_group_action_card"):
		return bool(loc.call("can_drop_group_action_card", data))
	return CardDropZoneScript._payload_is_droppable_group_action(data)


func _drop_data(at_position: Vector2, data: Variant) -> void:
	var payload: Variant = _with_release(at_position, data)
	var loc: Node = _find_current_location()
	if loc != null and loc.has_method("drop_group_action_card"):
		loc.call("drop_group_action_card", payload)
		return
	if not CardDropZoneScript._payload_is_droppable_group_action(payload):
		return
	var card: CardData = (payload as Dictionary).get("card") as CardData
	if card != null and GameState.has_method("select_pending_group_action"):
		GameState.select_pending_group_action(card)


func _with_release(at_position: Vector2, data: Variant) -> Variant:
	return HandCardScript.with_drop_release(data, _drop_release_center(at_position))


func _drop_release_center(at_position: Vector2) -> Vector2:
	if at_position != Vector2.ZERO:
		return get_global_transform() * at_position
	return get_global_mouse_position()


func _find_current_location() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	var main: Node = null
	for child in tree.root.get_children():
		if child.get_node_or_null("%StepHost") != null:
			main = child
			break
	if main == null and tree.current_scene != null and tree.current_scene.get_node_or_null("%StepHost") != null:
		main = tree.current_scene
	if main == null:
		return null
	var step_host: Node = main.get_node_or_null("%StepHost")
	if step_host == null or step_host.get_child_count() == 0:
		return null
	return step_host.get_child(0)
