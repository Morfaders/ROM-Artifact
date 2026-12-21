extends Control

## Main de 5 cartes recto (4 couches) en éventail léger (écran Église).

const ChurchDeckScript := preload("res://scripts/cards/church_deck.gd")
const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")
const CardFaceScript := preload("res://scripts/ui/card_face.gd")
const HandCardScript := preload("res://scripts/ui/hand_card.gd")

const COLOR_BORDER := Color(0.788, 0.635, 0.153, 0.45) ## #c9a227 soft
const COLOR_BORDER_HOVER := Color(0.910, 0.725, 0.192, 1) ## #e8b931

const BASE_CARD_W := 165.0 ## +50 % vs 110 (ratio 2:3 → 165×247.5)
const HOVER_LIFT := 21.0 ## proportionnel à BASE_CARD_W (14 × 1.5)
const HOVER_SEC := 0.15
const DRAG_RETURN_SEC := 0.20
const DRAG_RETURN_Z := 25
const SPREAD_RATIO := 0.16 ## ≈ 26 px à taille pleine
const SPREAD_GROW := 0.5 ## +50 % par carte d'éloignement supplémentaire
const FAN_ROT_MIN := -10.0
const FAN_ROT_MAX := 10.0
const ARC_LIFT := 15.0 ## proportionnel à BASE_CARD_W (10 × 1.5)
const OVERLAP_RATIO := 0.40 ## léger écart pour lisibilité à grande taille
const REF_CARD_W := 110.0 ## référence visuelle bordure / coins
const CLICK_DRAG_THRESHOLD := 8.0

signal card_clicked(card: CardData, source_rect: Rect2)

var _deck_cards: Array = []
var _cards: Array = []
var _cards_provided: bool = false
var _card_nodes: Array[Control] = []
var _layout_frames_left: int = 6
var _hovered_index: int = -1
var _detail_focus_index: int = -1
## Id de la carte GROUP_ACTION masquée pendant un drag (survit au rebuild de la main).
var _drag_hidden_card_id: String = ""
## Surveille gui_is_dragging pour restaurer si le nœud source a été reconstruit.
var _drag_hide_watch_end: bool = false
const DETAIL_OTHER_ALPHA := 0.42


func _ready() -> void:
	name = "CardHand"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 5
	if not _cards_provided:
		_deck_cards = ChurchDeckScript.build_example_hand()
	_append_missing_granted_action_cards()
	_refresh_visible_cards()
	_rebuild_cards()
	resized.connect(_layout_hand)
	get_viewport().size_changed.connect(_layout_hand)
	_connect_state_signals()
	set_process(true)
	call_deferred("_layout_hand")


func _exit_tree() -> void:
	_disconnect_state_signals()


func _connect_state_signals() -> void:
	if GameState.has_signal("cards_state_changed") and not GameState.cards_state_changed.is_connected(_on_cards_state_changed):
		GameState.cards_state_changed.connect(_on_cards_state_changed)
	if GameState.has_signal("pending_group_action_changed") and not GameState.pending_group_action_changed.is_connected(_on_cards_state_changed):
		GameState.pending_group_action_changed.connect(_on_cards_state_changed)
	if GameState.has_signal("groups_changed") and not GameState.groups_changed.is_connected(_on_cards_state_changed):
		GameState.groups_changed.connect(_on_cards_state_changed)
	if GameState.has_signal("active_group_changed") and not GameState.active_group_changed.is_connected(_on_active_group_changed):
		GameState.active_group_changed.connect(_on_active_group_changed)
	if GameState.has_signal("turn_ended") and not GameState.turn_ended.is_connected(_on_cards_state_changed):
		GameState.turn_ended.connect(_on_cards_state_changed)


func _disconnect_state_signals() -> void:
	if GameState.has_signal("cards_state_changed") and GameState.cards_state_changed.is_connected(_on_cards_state_changed):
		GameState.cards_state_changed.disconnect(_on_cards_state_changed)
	if GameState.has_signal("pending_group_action_changed") and GameState.pending_group_action_changed.is_connected(_on_cards_state_changed):
		GameState.pending_group_action_changed.disconnect(_on_cards_state_changed)
	if GameState.has_signal("groups_changed") and GameState.groups_changed.is_connected(_on_cards_state_changed):
		GameState.groups_changed.disconnect(_on_cards_state_changed)
	if GameState.has_signal("active_group_changed") and GameState.active_group_changed.is_connected(_on_active_group_changed):
		GameState.active_group_changed.disconnect(_on_active_group_changed)
	if GameState.has_signal("turn_ended") and GameState.turn_ended.is_connected(_on_cards_state_changed):
		GameState.turn_ended.disconnect(_on_cards_state_changed)


func _on_active_group_changed(_index: int = 0) -> void:
	_on_cards_state_changed()


func _on_cards_state_changed(_a: Variant = null) -> void:
	_rebuild_provided_location_deck()
	_append_missing_granted_action_cards()
	_refresh_visible_cards()
	_rebuild_cards()
	_layout_hand()


## Lieux à set défini : reconstruire depuis LocationDecks (Escalier, nuit Souterrains, decks conditionnels).
## Main fournie vide / lieu sans set : rester vide (pas de Voyage ni cartes accordées).
func _rebuild_provided_location_deck() -> void:
	if not _cards_provided:
		return
	if not LocationDecksScript.has_defined_hand(GameState.current_step):
		_deck_cards = []
		return
	_deck_cards = LocationDecksScript.build_hand(GameState.current_step)


## RM134/RM135 : cartes accordées (ex. combat_gardien_fee) ajoutées à la main en cours sans recharger l'écran.
## setup_cards([]) (lieu sans set) : ne rien injecter — la main fournie vide reste vide.
func _append_missing_granted_action_cards() -> void:
	if _cards_provided and _deck_cards.is_empty():
		return
	if not GameState.has_method("get_granted_action_cards"):
		return
	var existing: Dictionary = {}
	for entry in _deck_cards:
		if entry == null:
			continue
		existing[str(entry.id)] = true
	for granted in GameState.get_granted_action_cards():
		if granted == null:
			continue
		var gid: String = str(granted.id)
		if existing.has(gid):
			continue
		_deck_cards.append(granted)
		existing[gid] = true


func _refresh_visible_cards() -> void:
	## Masque : verte en attente / verte consommée ce tour / bonus déjà utilisés (bonus_used_this_turn).
	## Repas / Voyage : absents de la main tant que le combat du lieu n'est pas terminé.
	_cards = []
	for entry in _deck_cards:
		var card: CardData = entry as CardData
		if card == null:
			continue
		if GameState.has_method("is_card_held_out_of_hand") and GameState.is_card_held_out_of_hand(card):
			continue
		if (
			GameState.has_method("is_card_locked_until_combat_ended")
			and GameState.is_card_locked_until_combat_ended(card)
		):
			continue
		_cards.append(card)


func _process(_delta: float) -> void:
	## Layout initial seulement : un relayout chaque frame pendant le drag
	## snapait `_apply_hover_state(false)` et cassait les tweens de retour.
	if _layout_frames_left > 0:
		_layout_hand()
	if _drag_hide_watch_end:
		var vp := get_viewport()
		if vp == null or not vp.gui_is_dragging():
			end_drag_hide_card()
	_layout_frames_left -= 1
	if _layout_frames_left <= 0 and not _drag_hide_watch_end:
		set_process(false)


func get_cards() -> Array:
	return _cards


func get_deck_cards() -> Array:
	return _deck_cards


func get_card_controls() -> Array[Control]:
	return _card_nodes


func setup_cards(cards: Array) -> void:
	_deck_cards = cards
	_cards_provided = true
	_refresh_visible_cards()
	if is_node_ready():
		_rebuild_cards()
		_layout_hand()


func refresh_deck() -> void:
	if not _cards_provided:
		_deck_cards = ChurchDeckScript.build_example_hand()
	else:
		_rebuild_provided_location_deck()
	_append_missing_granted_action_cards()
	_refresh_visible_cards()
	_rebuild_cards()
	_layout_hand()


func get_source_rotation_for(card: CardData) -> float:
	var idx: int = _index_of_card(card)
	if idx < 0 or idx >= _card_nodes.size():
		return 0.0
	var node: Control = _card_nodes[idx]
	if not is_instance_valid(node):
		return 0.0
	return node.rotation_degrees


func get_source_rect_for(card: CardData) -> Rect2:
	var idx: int = _index_of_card(card)
	if idx < 0 or idx >= _card_nodes.size():
		return Rect2()
	var node: Control = _card_nodes[idx]
	if not is_instance_valid(node):
		return Rect2()
	return node.get_global_rect()


## Rect global de la main (union des cartes au repos, sinon zone libre).
func get_action_zone_rect() -> Rect2:
	var union := Rect2()
	var any := false
	for node in _card_nodes:
		if node == null or not is_instance_valid(node):
			continue
		var card_size: Vector2 = node.size
		if card_size.x <= 1.0 or card_size.y <= 1.0:
			card_size = Vector2(BASE_CARD_W, BASE_CARD_W * 1.5)
		var base_local: Vector2 = node.get_meta("base_local", node.position) as Vector2
		var rect := Rect2(global_position + base_local, card_size)
		if rect.size.x <= 1.0 or rect.size.y <= 1.0:
			continue
		if not any:
			union = rect
			any = true
		else:
			union = union.merge(rect)
	if any and union.size.x > 8.0 and union.size.y > 8.0:
		return union
	return _compute_free_zone()


func get_rest_rect_for(card: CardData) -> Rect2:
	var idx: int = _index_of_card(card)
	if idx < 0 or idx >= _card_nodes.size():
		return Rect2()
	var node: Control = _card_nodes[idx]
	if not is_instance_valid(node):
		return Rect2()
	var base_local: Vector2 = node.get_meta("base_local", node.position) as Vector2
	var card_size: Vector2 = node.size
	if card_size.x <= 1.0 or card_size.y <= 1.0:
		card_size = Vector2(BASE_CARD_W, BASE_CARD_W * 1.5)
	return Rect2(global_position + base_local, card_size)


func get_rest_rotation_for(card: CardData) -> float:
	var idx: int = _index_of_card(card)
	if idx < 0 or idx >= _card_nodes.size():
		return 0.0
	var node: Control = _card_nodes[idx]
	if not is_instance_valid(node):
		return 0.0
	return float(node.get_meta("rest_rot", 0.0))


func begin_detail_focus(card: CardData) -> void:
	_detail_focus_index = _index_of_card(card)
	for i in range(_card_nodes.size()):
		var node: Control = _card_nodes[i]
		if not is_instance_valid(node):
			continue
		if i == _detail_focus_index:
			node.modulate = Color(1, 1, 1, 0)
		else:
			node.modulate = Color(1, 1, 1, DETAIL_OTHER_ALPHA)
	## Un drag en cours garde la carte source invisible dans la rangée.
	_apply_drag_hide_visual()


func end_detail_focus() -> void:
	var focus_idx: int = _detail_focus_index
	_detail_focus_index = -1
	## La carte focus était masquée en pose de survol : la reposer au slot
	## oblique avant de la révéler, pour coller au retour de la fiche.
	_hovered_index = -1
	if focus_idx >= 0 and focus_idx < _card_nodes.size():
		_snap_card_to_rest(_card_nodes[focus_idx])
	for i in range(_card_nodes.size()):
		_restore_modulate_for_index(i)
	_apply_drag_hide_visual()
	_animate_cards_to_rest(focus_idx)


## Masque la carte d'origine pendant le drag (alpha 0, place conservée).
func begin_drag_hide_card(card: CardData, watch_drag_end: bool = false) -> void:
	if card == null:
		return
	_drag_hidden_card_id = str(card.id)
	_apply_drag_hide_visual()
	## Watch uniquement pendant un vrai drag moteur (évite restore immédiat hors gui_is_dragging).
	if watch_drag_end or true:
		var vp := get_viewport()
		if vp != null and vp.gui_is_dragging():
			_drag_hide_watch_end = true
			set_process(true)


## Fin de drag : restaure la visibilité si la carte est encore dans la main.
func end_drag_hide_card(_card: CardData = null) -> void:
	var hidden_id: String = _drag_hidden_card_id
	var was_real_drag: bool = _drag_hide_watch_end
	_drag_hidden_card_id = ""
	_drag_hide_watch_end = false
	if hidden_id == "":
		return
	## Dépôt réussi → carte retirée (is_card_held_out_of_hand) : rien à restaurer.
	var idx: int = _index_of_card_id(hidden_id)
	if idx < 0:
		return
	var node: Control = _card_nodes[idx]
	if not is_instance_valid(node):
		return
	## Cible = slot de repos (plus l'état survolé droit / soulevé).
	_hovered_index = -1
	_set_card_unhovered_visual(node)
	node.position = _drag_release_local_pos(node, was_real_drag)
	node.rotation_degrees = 0.0
	node.scale = Vector2.ONE
	node.z_index = DRAG_RETURN_Z
	_restore_modulate_for_index(idx)
	_start_drag_return_tween(node)
	_animate_cards_to_rest(idx)


func _index_of_card(card: CardData) -> int:
	if card == null:
		return -1
	return _index_of_card_id(str(card.id))


func _index_of_card_id(card_id: String) -> int:
	if card_id == "":
		return -1
	for i in range(_card_nodes.size()):
		var node: Control = _card_nodes[i]
		if not is_instance_valid(node):
			continue
		var data: CardData = node.get_meta("card") as CardData
		if data == null:
			continue
		if str(data.id) == card_id:
			return i
	return -1


func _apply_drag_hide_visual() -> void:
	if _drag_hidden_card_id == "":
		return
	var idx: int = _index_of_card_id(_drag_hidden_card_id)
	if idx < 0:
		## Carte plus dans la main (dépôt réussi / rebuild) : arrêter le suivi.
		_drag_hidden_card_id = ""
		_drag_hide_watch_end = false
		return
	var node: Control = _card_nodes[idx]
	if is_instance_valid(node):
		_kill_card_tween(node)
		node.modulate = Color(1, 1, 1, 0)


func _restore_modulate_for_index(idx: int) -> void:
	if idx < 0 or idx >= _card_nodes.size():
		return
	var node: Control = _card_nodes[idx]
	if not is_instance_valid(node):
		return
	node.visible = true
	node.self_modulate = Color(1, 1, 1, 1)
	if _detail_focus_index >= 0:
		if idx == _detail_focus_index:
			node.modulate = Color(1, 1, 1, 0)
		else:
			node.modulate = Color(1, 1, 1, DETAIL_OTHER_ALPHA)
	else:
		node.modulate = Color(1, 1, 1, 1)


func _rebuild_cards() -> void:
	_hovered_index = -1
	for node in _card_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_card_nodes.clear()
	for i in range(_cards.size()):
		var card: CardData = _cards[i] as CardData
		var node: Control = _make_card_node(card, i)
		add_child(node)
		_card_nodes.append(node)
	## Drag en cours : re-masquer la carte sur le nouveau nœud (place inchangée).
	_apply_drag_hide_visual()


func _make_card_node(card: CardData, index: int) -> Control:
	var card_ctrl: Control = HandCardScript.new()
	card_ctrl.name = "Card_%d" % index
	card_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	card_ctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card_ctrl.focus_mode = Control.FOCUS_NONE
	card_ctrl.set_meta("card", card)
	card_ctrl.set_meta("index", index)
	card_ctrl.set_meta("base_local", Vector2.ZERO)
	card_ctrl.set_meta("hovered", false)
	card_ctrl.set_meta("press_pos", Vector2.ZERO)

	var face: Control = CardFaceScript.new()
	face.name = "CardFace"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if face.has_method("setup"):
		face.call("setup", card)
	card_ctrl.add_child(face)

	## Bordure de survol (transparent, ne masque pas le recto).
	var hover_border := Panel.new()
	hover_border.name = "HoverBorder"
	hover_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hover_border.add_theme_stylebox_override("panel", _make_hover_border_style(false))
	card_ctrl.add_child(hover_border)

	card_ctrl.modulate = Color(1, 1, 1, 1)
	card_ctrl.mouse_entered.connect(_on_card_hover.bind(card_ctrl, true))
	card_ctrl.mouse_exited.connect(_on_card_hover.bind(card_ctrl, false))
	card_ctrl.gui_input.connect(_on_card_gui_input.bind(card_ctrl))
	return card_ctrl


func _make_hover_border_style(hovered: bool, card_w: float = BASE_CARD_W) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	var s: float = maxf(card_w, 1.0) / REF_CARD_W
	style.bg_color = Color(0, 0, 0, 0)
	style.set_border_width_all(maxi(1, int(round(2.0 * s))) if hovered else 0)
	style.border_color = COLOR_BORDER_HOVER if hovered else COLOR_BORDER
	style.set_corner_radius_all(maxi(2, int(round(6.0 * s))))
	style.set_content_margin_all(0)
	return style


func _on_card_hover(card_ctrl: Control, hovered: bool) -> void:
	if not is_instance_valid(card_ctrl):
		return
	var idx: int = int(card_ctrl.get_meta("index", -1))
	if hovered:
		_hovered_index = idx
		_apply_hover_state(true)
	elif _hovered_index == idx:
		## Différé : mouse_exited d'une carte ne doit pas annuler le survol
		## d'une voisine déjà entrée (ordre des événements souris).
		call_deferred("_clear_hover_if_still", idx)


func _clear_hover_if_still(idx: int) -> void:
	if _hovered_index == idx:
		_hovered_index = -1
		_apply_hover_state(true)


func _spread_offset_x(index: int, base_spread: float) -> float:
	if _hovered_index < 0:
		return 0.0
	var dist: int = index - _hovered_index
	if dist == 0:
		return 0.0
	var steps: int = absi(dist)
	var magnitude: float = base_spread * (1.0 + SPREAD_GROW * float(steps - 1))
	return signf(float(dist)) * magnitude


func _estimate_card_aabb_global(node: Control, local_pos: Vector2, rot_deg: float) -> Rect2:
	var card_size: Vector2 = node.size
	if card_size.x <= 1.0 or card_size.y <= 1.0:
		card_size = Vector2(BASE_CARD_W, BASE_CARD_W * 1.5)
	var pivot: Vector2 = node.pivot_offset
	if pivot == Vector2.ZERO:
		pivot = card_size * 0.5
	var origin: Vector2 = global_position + local_pos
	var rad: float = deg_to_rad(rot_deg)
	var cos_r: float = cos(rad)
	var sin_r: float = sin(rad)
	var locals: Array[Vector2] = [
		Vector2(0, 0),
		Vector2(card_size.x, 0),
		Vector2(card_size.x, card_size.y),
		Vector2(0, card_size.y),
	]
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	for corner in locals:
		var d: Vector2 = corner - pivot
		var rotated := Vector2(d.x * cos_r - d.y * sin_r, d.x * sin_r + d.y * cos_r)
		var g: Vector2 = origin + pivot + rotated
		min_x = minf(min_x, g.x)
		max_x = maxf(max_x, g.x)
		min_y = minf(min_y, g.y)
		max_y = maxf(max_y, g.y)
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


func _clamp_spread_offsets(raw_offsets: Array[float]) -> Array[float]:
	var count: int = raw_offsets.size()
	var out: Array[float] = raw_offsets.duplicate()
	if count == 0 or _hovered_index < 0:
		return out
	var zone: Rect2 = _compute_free_zone()
	if zone.size.x <= 0.0:
		return out
	var factor: float = 1.0
	for _attempt in range(10):
		var ok := true
		for i in range(count):
			var node: Control = _card_nodes[i]
			if not is_instance_valid(node):
				continue
			var base_local: Vector2 = node.get_meta("base_local", node.position) as Vector2
			var rest_rot: float = float(node.get_meta("rest_rot", 0.0))
			var is_hovered: bool = i == _hovered_index
			var local_pos: Vector2 = base_local + Vector2(
				out[i] * factor, -HOVER_LIFT if is_hovered else 0.0
			)
			var rot: float = 0.0 if is_hovered else rest_rot
			var aabb: Rect2 = _estimate_card_aabb_global(node, local_pos, rot)
			if aabb.position.x < zone.position.x - 0.5:
				ok = false
				break
			if aabb.position.x + aabb.size.x > zone.position.x + zone.size.x + 0.5:
				ok = false
				break
			if aabb.position.y < zone.position.y - 0.5:
				ok = false
				break
			if aabb.position.y + aabb.size.y > zone.position.y + zone.size.y + 0.5:
				ok = false
				break
		if ok:
			break
		factor *= 0.75
	if factor < 1.0:
		for i in range(count):
			out[i] *= factor
	return out


func _kill_card_tween(card_ctrl: Control) -> void:
	if card_ctrl.has_meta("hover_tween"):
		var old: Variant = card_ctrl.get_meta("hover_tween")
		if old is Tween and is_instance_valid(old):
			(old as Tween).kill()
		card_ctrl.remove_meta("hover_tween")


func _set_card_unhovered_visual(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.set_meta("hovered", false)
	var hover_border: Panel = node.get_node_or_null("HoverBorder") as Panel
	if hover_border != null:
		var style_w: float = node.size.x if node.size.x > 1.0 else BASE_CARD_W
		hover_border.add_theme_stylebox_override(
			"panel", _make_hover_border_style(false, style_w)
		)


func _card_rest_pose(node: Control) -> Dictionary:
	var base_local: Vector2 = node.get_meta("base_local", node.position) as Vector2
	var rest_rot: float = float(node.get_meta("rest_rot", node.rotation_degrees))
	var rest_z: int = int(node.get_meta("rest_z", 0))
	return {"base_local": base_local, "rest_rot": rest_rot, "rest_z": rest_z}


func _snap_card_to_rest(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	_kill_card_tween(node)
	var pose: Dictionary = _card_rest_pose(node)
	node.position = pose["base_local"] as Vector2
	node.rotation_degrees = float(pose["rest_rot"])
	node.scale = Vector2.ONE
	node.z_index = int(pose["rest_z"])
	_set_card_unhovered_visual(node)


func _drag_release_local_pos(node: Control, was_real_drag: bool) -> Vector2:
	if not was_real_drag:
		return node.position
	var vp := get_viewport()
	if vp == null:
		return node.position
	var mouse_vp: Vector2 = vp.get_mouse_position()
	if not vp.get_visible_rect().has_point(mouse_vp):
		return node.position
	var card_size: Vector2 = node.size
	if card_size.x <= 1.0 or card_size.y <= 1.0:
		card_size = Vector2(BASE_CARD_W, BASE_CARD_W * 1.5)
	return get_global_mouse_position() - card_size * 0.5 - global_position


func _start_drag_return_tween(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	_kill_card_tween(node)
	var pose: Dictionary = _card_rest_pose(node)
	var rest_z: int = int(pose["rest_z"])
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position", pose["base_local"] as Vector2, DRAG_RETURN_SEC)
	tw.tween_property(node, "rotation_degrees", float(pose["rest_rot"]), DRAG_RETURN_SEC)
	tw.tween_property(node, "scale", Vector2.ONE, DRAG_RETURN_SEC)
	tw.chain().tween_callback(_on_drag_return_finished.bind(node, tw, rest_z))
	node.set_meta("hover_tween", tw)


func _on_drag_return_finished(node: Control, tw: Tween, rest_z: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not node.has_meta("hover_tween"):
		return
	var current: Variant = node.get_meta("hover_tween")
	if current != tw:
		return
	node.z_index = rest_z
	node.remove_meta("hover_tween")


func _animate_cards_to_rest(skip_idx: int) -> void:
	for i in range(_card_nodes.size()):
		if i == skip_idx:
			continue
		var node: Control = _card_nodes[i]
		if not is_instance_valid(node):
			continue
		var pose: Dictionary = _card_rest_pose(node)
		_set_card_unhovered_visual(node)
		node.z_index = int(pose["rest_z"])
		_kill_card_tween(node)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "position", pose["base_local"] as Vector2, DRAG_RETURN_SEC)
		tw.tween_property(node, "rotation_degrees", float(pose["rest_rot"]), DRAG_RETURN_SEC)
		tw.tween_property(node, "scale", Vector2.ONE, DRAG_RETURN_SEC)
		node.set_meta("hover_tween", tw)


func _apply_hover_state(animate: bool = true) -> void:
	if _card_nodes.is_empty():
		return
	var card_w: float = BASE_CARD_W
	var sample: Control = _card_nodes[0]
	if is_instance_valid(sample) and sample.size.x > 1.0:
		card_w = sample.size.x
	var base_spread: float = card_w * SPREAD_RATIO
	var raw_offsets: Array[float] = []
	for i in range(_card_nodes.size()):
		raw_offsets.append(_spread_offset_x(i, base_spread))
	var offsets: Array[float] = _clamp_spread_offsets(raw_offsets)

	for i in range(_card_nodes.size()):
		var node: Control = _card_nodes[i]
		if not is_instance_valid(node):
			continue
		var is_hovered: bool = i == _hovered_index
		var base_local: Vector2 = node.get_meta("base_local", node.position) as Vector2
		var rest_rot: float = float(node.get_meta("rest_rot", node.rotation_degrees))
		var rest_z: int = int(node.get_meta("rest_z", i))
		var target_pos: Vector2 = base_local + Vector2(
			offsets[i], -HOVER_LIFT if is_hovered else 0.0
		)
		var target_rot: float = 0.0 if is_hovered else rest_rot

		node.set_meta("hovered", is_hovered)
		var hover_border: Panel = node.get_node_or_null("HoverBorder") as Panel
		if hover_border != null:
			var style_w: float = node.size.x if node.size.x > 1.0 else BASE_CARD_W
			hover_border.add_theme_stylebox_override(
				"panel", _make_hover_border_style(is_hovered, style_w)
			)
		## Accès legacy null-safe (Back remplacé par CardFace).
		var _legacy_back: Panel = node.get_node_or_null("Back") as Panel
		if _legacy_back != null:
			var style_w2: float = node.size.x if node.size.x > 1.0 else BASE_CARD_W
			_legacy_back.add_theme_stylebox_override(
				"panel", _make_hover_border_style(is_hovered, style_w2)
			)

		if is_hovered:
			node.z_index = 20
			move_child(node, get_child_count() - 1)
		else:
			node.z_index = rest_z

		_kill_card_tween(node)
		if animate:
			var tw: Tween = create_tween()
			tw.set_parallel(true)
			tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(node, "position", target_pos, HOVER_SEC)
			tw.tween_property(node, "rotation_degrees", target_rot, HOVER_SEC)
			node.set_meta("hover_tween", tw)
		else:
			node.position = target_pos
			node.rotation_degrees = target_rot


func _on_card_gui_input(event: InputEvent, card_ctrl: Control) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var card: CardData = card_ctrl.get_meta("card") as CardData
	if card == null:
		return
	## Repas / Voyage verrouillés : ni fiche ni sélection.
	if (
		GameState.has_method("is_card_locked_until_combat_ended")
		and GameState.is_card_locked_until_combat_ended(card)
	):
		card_ctrl.accept_event()
		return
	## GROUP_ACTION : clic au RELÂCHÉ seulement si aucun drag (sinon le pressé bloque le drag Godot).
	## BONUS : comportement inchangé (clic au pressé).
	if card.type == CardData.CardType.GROUP_ACTION:
		if mb.pressed:
			card_ctrl.set_meta("press_pos", mb.global_position)
			if card_ctrl.has_method("reset_press_state"):
				card_ctrl.call("reset_press_state")
			card_ctrl.accept_event()
		else:
			_try_emit_action_card_click(card_ctrl, card, mb.global_position)
			card_ctrl.accept_event()
	elif mb.pressed:
		card_clicked.emit(card, card_ctrl.get_global_rect())
		card_ctrl.accept_event()


func _try_emit_action_card_click(card_ctrl: Control, card: CardData, release_pos: Vector2) -> void:
	if card_ctrl.get("drag_started") == true:
		return
	var vp := get_viewport()
	if vp != null and vp.gui_is_dragging():
		return
	var press_pos: Vector2 = card_ctrl.get_meta("press_pos", release_pos) as Vector2
	if press_pos.distance_to(release_pos) >= CLICK_DRAG_THRESHOLD:
		return
	if (
		GameState.has_method("is_card_locked_until_combat_ended")
		and GameState.is_card_locked_until_combat_ended(card)
	):
		return
	card_clicked.emit(card, card_ctrl.get_global_rect())


func _find_hud_rect(unique_or_name: String) -> Rect2:
	var tree := get_tree()
	if tree == null:
		return Rect2()
	var main: Node = tree.current_scene
	if main == null:
		for child in tree.root.get_children():
			if child is Control and child.name != "GameState" and child.get_node_or_null("%StepHost") != null:
				main = child
				break
	if main == null:
		return Rect2()
	var node: Node = main.get_node_or_null(unique_or_name)
	if node == null:
		var plain: String = unique_or_name.trim_prefix("%")
		node = main.find_child(plain, true, false)
	if node is Control and (node as Control).is_visible_in_tree():
		return (node as Control).get_global_rect()
	return Rect2()


func _find_title_rect() -> Rect2:
	var parent_loc: Node = get_parent()
	if parent_loc == null:
		return Rect2()
	var title: Label = parent_loc.get_node_or_null("Title") as Label
	if title == null or not title.visible:
		return Rect2()
	var rect: Rect2 = title.get_global_rect()
	## Inclure le chrome discret sous le titre (ex. Docks : InfoLabel / thème).
	for child_name in ["InfoLabel", "ThemeLabel", "ThemeOption"]:
		var chrome: Control = parent_loc.get_node_or_null(child_name) as Control
		if chrome == null or not chrome.visible:
			continue
		rect = rect.merge(chrome.get_global_rect())
	return rect


func _compute_free_zone() -> Rect2:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280, 720)

	var left: float = 220.0
	var right: float = vp.x - 200.0
	var top: float = 56.0
	var bottom: float = vp.y - 130.0

	var group_col: Rect2 = _find_hud_rect("%GroupColumn")
	if group_col.size.x > 0.0:
		left = maxf(left, group_col.position.x + group_col.size.x + 12.0)

	var top_right: Rect2 = _find_hud_rect("TopRightButtons")
	if top_right.size.x > 0.0:
		right = minf(right, top_right.position.x - 8.0)

	var title: Rect2 = _find_title_rect()
	if title.size.y > 0.0:
		top = maxf(top, title.position.y + title.size.y + 10.0)

	var portraits: Rect2 = _find_hud_rect("%PortraitLine")
	if portraits.size.x <= 0.0:
		portraits = _find_hud_rect("%PortraitRow")
	if portraits.size.y > 0.0:
		bottom = minf(bottom, portraits.position.y - 12.0)

	var turn_col: Rect2 = _find_hud_rect("TurnColumn")
	if turn_col.size.y > 0.0:
		bottom = minf(bottom, turn_col.position.y - 12.0)
	var next_turn: Rect2 = _find_hud_rect("%NextTurnButton")
	if next_turn.size.y > 0.0:
		bottom = minf(bottom, next_turn.position.y - 12.0)

	if right - left < 280.0:
		left = maxf(180.0, vp.x * 0.18)
		right = minf(vp.x - 180.0, vp.x * 0.82)
	if bottom - top < 180.0:
		top = vp.y * 0.18
		bottom = vp.y * 0.72

	return Rect2(left, top, maxf(100.0, right - left), maxf(100.0, bottom - top))


func _layout_hand() -> void:
	if _card_nodes.is_empty():
		return
	var zone: Rect2 = _compute_free_zone()
	var count: int = _card_nodes.size()
	var card_w: float = BASE_CARD_W
	var card_h: float = card_w * 1.5

	var step: float = card_w * (1.0 - OVERLAP_RATIO)
	var span: float = card_w + step * float(maxi(0, count - 1))
	var max_w: float = zone.size.x * 0.92
	var max_h: float = zone.size.y * 0.78
	var scale_f: float = minf(
		1.0, minf(max_w / maxf(span, 1.0), max_h / (card_h + ARC_LIFT + HOVER_LIFT + 8.0))
	)
	card_w *= scale_f
	card_h = card_w * 1.5
	step = card_w * (1.0 - OVERLAP_RATIO)
	span = card_w + step * float(maxi(0, count - 1))

	var center_x: float = zone.position.x + zone.size.x * 0.5
	var center_y: float = zone.position.y + zone.size.y * 0.42
	var start_x: float = center_x - span * 0.5
	var local_origin: Vector2 = global_position

	for i in range(count):
		var node: Control = _card_nodes[i]
		if not is_instance_valid(node):
			continue
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1)
		var rot: float = lerpf(FAN_ROT_MIN, FAN_ROT_MAX, t)
		var arc: float = -ARC_LIFT * (1.0 - absf(t - 0.5) * 2.0)
		var x: float = start_x + step * float(i)
		var y: float = center_y - card_h * 0.5 + arc
		var base_local := Vector2(x - local_origin.x, y - local_origin.y)

		node.size = Vector2(card_w, card_h)
		node.pivot_offset = Vector2(card_w * 0.5, card_h * 0.5)
		node.set_meta("rest_z", i)
		node.set_meta("rest_rot", rot)
		node.set_meta("base_local", base_local)
		## Accès legacy null-safe (Emblem remplacé par CardFace).
		var emblem: Control = node.get_node_or_null("Emblem") as Control
		if emblem != null:
			emblem.queue_redraw()

	_apply_hover_state(false)
