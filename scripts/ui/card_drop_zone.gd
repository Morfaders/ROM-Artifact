extends Control

## Zone visuelle portrait (format carte) : 4 coins blancs en L, sans fond ni bordure.
## Cible de dépôt pour les cartes GROUP_ACTION (relais vers l'écran de lieu courant).
## top_level : hors layout VBox TurnColumn (ne remonte pas BottomHBox / portraits).

const HandCardScript := preload("res://scripts/ui/hand_card.gd")

const CORNER_LEN := 12.0
const CORNER_WIDTH := 1.5
const CORNER_INSET := 2.0
const CORNER_COLOR := Color(1.0, 1.0, 1.0, 0.55)
const ZONE_SIZE := Vector2(120, 180)
## Même écart que TurnColumn.theme separation (au-dessus de TurnLabelBox).
const GAP_ABOVE_LABEL := 6.0

var _label_box: Control = null
var _turn_col: Control = null


func _ready() -> void:
	## STOP : recevoir les dépôts. Zone hors des boutons interactifs (au-dessus de TurnLabel).
	mouse_filter = Control.MOUSE_FILTER_STOP
	top_level = true
	## Au-dessus d'ExpandedActionDropZone (même région, cadre coins prioritaire).
	z_index = maxi(z_index, 1)
	custom_minimum_size = ZONE_SIZE
	size = ZONE_SIZE
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)
	queue_redraw()
	call_deferred("_bind_anchor_and_layout")


func _exit_tree() -> void:
	_unbind_anchor()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_visible_in_tree():
			_position_above_label()


func _bind_anchor_and_layout() -> void:
	_resolve_anchors()
	_unbind_anchor()
	if _label_box != null and is_instance_valid(_label_box):
		if not _label_box.item_rect_changed.is_connected(_position_above_label):
			_label_box.item_rect_changed.connect(_position_above_label)
		if not _label_box.resized.is_connected(_position_above_label):
			_label_box.resized.connect(_position_above_label)
	if _turn_col != null and is_instance_valid(_turn_col):
		if not _turn_col.item_rect_changed.is_connected(_position_above_label):
			_turn_col.item_rect_changed.connect(_position_above_label)
		if not _turn_col.resized.is_connected(_position_above_label):
			_turn_col.resized.connect(_position_above_label)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_position_above_label):
		vp.size_changed.connect(_position_above_label)
	_position_above_label()


func _unbind_anchor() -> void:
	if _label_box != null and is_instance_valid(_label_box):
		if _label_box.item_rect_changed.is_connected(_position_above_label):
			_label_box.item_rect_changed.disconnect(_position_above_label)
		if _label_box.resized.is_connected(_position_above_label):
			_label_box.resized.disconnect(_position_above_label)
	if _turn_col != null and is_instance_valid(_turn_col):
		if _turn_col.item_rect_changed.is_connected(_position_above_label):
			_turn_col.item_rect_changed.disconnect(_position_above_label)
		if _turn_col.resized.is_connected(_position_above_label):
			_turn_col.resized.disconnect(_position_above_label)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_position_above_label):
		vp.size_changed.disconnect(_position_above_label)


func _resolve_anchors() -> void:
	_turn_col = get_parent() as Control
	_label_box = null
	if _turn_col != null:
		_label_box = _turn_col.get_node_or_null("TurnLabelBox") as Control
	if _label_box == null:
		var turn_lbl: Node = get_node_or_null("%TurnLabel")
		if turn_lbl == null:
			turn_lbl = find_child("TurnLabel", true, false)
		if turn_lbl is Control:
			var p: Node = (turn_lbl as Control).get_parent()
			if p is PanelContainer:
				_label_box = p as Control
			else:
				_label_box = turn_lbl as Control


func _position_above_label() -> void:
	if not is_inside_tree():
		return
	if _label_box == null or not is_instance_valid(_label_box):
		_resolve_anchors()
	if _label_box == null or not is_instance_valid(_label_box):
		return
	var label_rect: Rect2 = _label_box.get_global_rect()
	if label_rect.size.x < 1.0 or label_rect.size.y < 1.0:
		call_deferred("_position_above_label")
		return
	size = ZONE_SIZE
	custom_minimum_size = ZONE_SIZE
	var x: float = label_rect.position.x
	if _turn_col != null and is_instance_valid(_turn_col):
		var col_rect: Rect2 = _turn_col.get_global_rect()
		if col_rect.size.x > 1.0:
			x = col_rect.position.x + (col_rect.size.x - ZONE_SIZE.x) * 0.5
	var y: float = label_rect.position.y - GAP_ABOVE_LABEL - ZONE_SIZE.y
	global_position = Vector2(x, y)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 4.0 or h < 4.0:
		return
	var i: float = CORNER_INSET
	var L: float = minf(CORNER_LEN, minf(w, h) * 0.35)
	var c: Color = CORNER_COLOR
	var t: float = CORNER_WIDTH

	## Haut-gauche
	draw_line(Vector2(i, i), Vector2(i + L, i), c, t)
	draw_line(Vector2(i, i), Vector2(i, i + L), c, t)
	## Haut-droit
	draw_line(Vector2(w - i, i), Vector2(w - i - L, i), c, t)
	draw_line(Vector2(w - i, i), Vector2(w - i, i + L), c, t)
	## Bas-gauche
	draw_line(Vector2(i, h - i), Vector2(i + L, h - i), c, t)
	draw_line(Vector2(i, h - i), Vector2(i, h - i - L), c, t)
	## Bas-droit
	draw_line(Vector2(w - i, h - i), Vector2(w - i - L, h - i), c, t)
	draw_line(Vector2(w - i, h - i), Vector2(w - i, h - i - L), c, t)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var loc: Node = _find_current_location()
	if loc != null and loc.has_method("can_drop_group_action_card"):
		return bool(loc.call("can_drop_group_action_card", data))
	return _payload_is_droppable_group_action(data)


func _drop_data(at_position: Vector2, data: Variant) -> void:
	var payload: Variant = HandCardScript.with_drop_release(data, _drop_release_center(at_position))
	var loc: Node = _find_current_location()
	if loc != null and loc.has_method("drop_group_action_card"):
		loc.call("drop_group_action_card", payload)
		return
	## Filet hors écran de lieu : appliquer l'état sans animation.
	if not _payload_is_droppable_group_action(payload):
		return
	var card: CardData = (payload as Dictionary).get("card") as CardData
	if card != null and GameState.has_method("select_pending_group_action"):
		GameState.select_pending_group_action(card)


## Centre du lâcher en coords globales (canvas) — cohérent avec stretch canvas_items.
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


static func _payload_is_droppable_group_action(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	if str(payload.get("kind", "")) != HandCardScript.DRAG_KIND:
		return false
	var card: CardData = payload.get("card") as CardData
	if card == null:
		return false
	if card.type != CardData.CardType.GROUP_ACTION:
		return false
	if GameState.has_method("has_guardian_chosen") and GameState.has_method("is_guardian_card"):
		if GameState.has_guardian_chosen() and GameState.is_guardian_card(card):
			return false
	if GameState.has_method("can_activate_card"):
		var gate: Dictionary = GameState.can_activate_card(card)
		return bool(gate.get("ok", false))
	return false
