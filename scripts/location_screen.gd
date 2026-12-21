class_name LocationScreen
extends Control

## Écran de lieu partagé : titre, main de cartes, fiche détail.
## PendingActionSlot (bas droit) : 1) une seule verte en attente, remplacement = ancienne
## revient en main ; 2) clic sur le slot = annulation (retour main, slot vidé).

const TITLE_TOP_MARGIN := 8.0
const SLOT_W := 110.0
const SLOT_H := 165.0
const SLOT_RIGHT_MARGIN := 12.0
const SLOT_COLUMN_GAP := 8.0
const SLOT_FLY_SEC := 0.35

const CardHandScript := preload("res://scripts/ui/card_hand.gd")
const CardDetailPanelScript := preload("res://scripts/ui/card_detail_panel.gd")
const CardFaceScript := preload("res://scripts/ui/card_face.gd")
const HandCardScript := preload("res://scripts/ui/hand_card.gd")
const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")
const DialogueLinesLib := preload("res://scripts/ui/dialogue_lines.gd")
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")

@onready var title_label: Label = $Title

var _layout_frames_left: int = 4
var _card_hand: Control = null
var _card_detail: Control = null
var _turn_col: Control = null
var _turn_label: Control = null
var _next_turn_btn: Control = null
var _card_drop_zone: Control = null
var _expanded_drop_zone: Control = null
var _pending_slot: Control = null
var _pending_face: Control = null
var _fly_card: Control = null
var _fly_tween: Tween = null
var _slot_card: CardData = null
## Carte actuellement sélectionnée (fiche ouverte). Null si aucune.
var selected_card: CardData = null
## Empêche l'auto-sélection de rouvrir la fiche dans la même mise à jour qu'une désélection manuelle.
var _autoselect_suppressed: bool = false
var _autoselect_running: bool = false


func _ready() -> void:
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_chrome)
	set_process(true)
	call_deferred("_layout_chrome")
	_setup_pending_slot()
	_setup_cards()
	_connect_turn_layout_signals()
	_connect_pending_signals()
	if GameState.has_signal("step_changed"):
		GameState.step_changed.connect(_on_step_changed)
	call_deferred("_try_autoselect_single_playable_green")


func _exit_tree() -> void:
	_kill_fly_tween()
	_disconnect_pending_signals()
	_disconnect_turn_layout_signals()
	## Panneau partagé sous main : le lieu suivant a pu déjà le reprendre.
	## Ne fermer que si cette main est encore celle liée.
	var detail_still_ours := true
	if _card_detail != null and is_instance_valid(_card_detail):
		var bound_hand: Variant = _card_detail.get("_hand")
		if bound_hand != null and bound_hand != _card_hand:
			detail_still_ours = false
	if detail_still_ours:
		_close_card_detail()
	_unbind_detail_signals()
	if GameState.has_signal("step_changed") and GameState.step_changed.is_connected(_on_step_changed):
		GameState.step_changed.disconnect(_on_step_changed)
	## Ne pas libérer le panneau s'il est sous main : le prochain lieu le réutilise
	## (queue_free différé de l'ancien écran sinon détruirait le panneau déjà repris).
	if _card_detail != null and is_instance_valid(_card_detail) and _card_detail.get_parent() == self:
		_card_detail.queue_free()
	_card_detail = null


func get_location_cards() -> Array:
	return LocationDecksScript.build_hand(GameState.current_step)


func get_pending_action_slot() -> Control:
	return _pending_slot


func finish_pending_fly_for_test() -> void:
	## Helper tests : termine le tween de vol vers le slot.
	if _fly_tween != null and is_instance_valid(_fly_tween):
		_fly_tween.custom_step(SLOT_FLY_SEC + 0.05)
	_kill_fly_tween()
	_clear_fly_card()
	_sync_pending_slot_display(false)


func is_pending_fly_active() -> bool:
	return _fly_card != null and is_instance_valid(_fly_card)


func _setup_pending_slot() -> void:
	_pending_slot = Control.new()
	_pending_slot.name = "PendingActionSlot"
	_pending_slot.visible = false
	_pending_slot.mouse_filter = Control.MOUSE_FILTER_STOP
	_pending_slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pending_slot.z_index = 15
	_pending_slot.custom_minimum_size = Vector2(SLOT_W, SLOT_H)
	_pending_slot.gui_input.connect(_on_pending_slot_gui_input)
	## Remplacement : le slot recouvre CardDropZone → doit aussi accepter le dépôt.
	_pending_slot.set_drag_forwarding(
		Callable(),
		func(_at: Vector2, data: Variant) -> bool: return can_drop_group_action_card(data),
		func(at: Vector2, data: Variant) -> void:
			drop_group_action_card(_payload_with_slot_release(at, data))
	)
	add_child(_pending_slot)

	_pending_face = CardFaceScript.new()
	_pending_face.name = "CardFace"
	_pending_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pending_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pending_slot.add_child(_pending_face)


## Validation dépôt (sans modifier l'état) — mêmes règles que select_pending_group_action.
func can_drop_group_action_card(data: Variant) -> bool:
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
	if not GameState.has_method("can_activate_card"):
		return false
	var gate: Dictionary = GameState.can_activate_card(card)
	return bool(gate.get("ok", false))


## Dépôt valide → même effet que fiche détail → Choisir (état + vol vers le slot).
## Vol drag : depuis release_rect / drop_center (aperçu au lâcher). Sinon source_rect (main).
func drop_group_action_card(data: Variant) -> void:
	if not can_drop_group_action_card(data):
		return
	var payload: Dictionary = data
	var card: CardData = payload.get("card") as CardData
	if card == null or not GameState.has_method("select_pending_group_action"):
		return
	var gate: Dictionary = GameState.select_pending_group_action(card)
	if not bool(gate.get("ok", false)):
		return
	_play_fly_to_slot(card, _fly_start_rect_from_drop_payload(payload, card))


func _payload_with_slot_release(at_position: Vector2, data: Variant) -> Variant:
	var center: Vector2 = _pending_slot.get_global_mouse_position() if _pending_slot != null else get_global_mouse_position()
	if at_position != Vector2.ZERO and _pending_slot != null:
		center = _pending_slot.get_global_transform() * at_position
	return HandCardScript.with_drop_release(data, center)


## Départ du vol après drag : rectangle = aperçu au lâcher (centré curseur, taille main).
## Sans drop_center/release_rect (API directe / tests) : source_rect main comme avant.
func _fly_start_rect_from_drop_payload(payload: Dictionary, card: CardData) -> Rect2:
	if payload.has("release_rect") and payload["release_rect"] is Rect2:
		var release_rect: Rect2 = payload["release_rect"] as Rect2
		if release_rect.size.x >= 1.0 and release_rect.size.y >= 1.0:
			return release_rect
	var preview_size := Vector2(SLOT_W, SLOT_H)
	if payload.has("preview_size") and payload["preview_size"] is Vector2:
		var ps: Vector2 = payload["preview_size"] as Vector2
		if ps.x >= 1.0 and ps.y >= 1.0:
			preview_size = ps
	elif payload.has("source_rect") and payload["source_rect"] is Rect2:
		var sr0: Rect2 = payload["source_rect"] as Rect2
		if sr0.size.x >= 1.0 and sr0.size.y >= 1.0:
			preview_size = sr0.size
	if payload.has("drop_center") and payload["drop_center"] is Vector2:
		var center: Vector2 = payload["drop_center"] as Vector2
		return Rect2(center - preview_size * 0.5, preview_size)
	var source_rect := Rect2()
	if payload.has("source_rect") and payload["source_rect"] is Rect2:
		source_rect = payload["source_rect"] as Rect2
	if source_rect.size.x < 1.0 and _card_hand != null and _card_hand.has_method("get_source_rect_for") and card != null:
		source_rect = _card_hand.call("get_source_rect_for", card) as Rect2
	return source_rect


func _connect_pending_signals() -> void:
	if GameState.has_signal("pending_group_action_changed"):
		if not GameState.pending_group_action_changed.is_connected(_on_pending_changed):
			GameState.pending_group_action_changed.connect(_on_pending_changed)
	if GameState.has_signal("cards_state_changed"):
		if not GameState.cards_state_changed.is_connected(_on_pending_changed):
			GameState.cards_state_changed.connect(_on_pending_changed)
	if GameState.has_signal("turn_ended"):
		if not GameState.turn_ended.is_connected(_on_hand_refresh_autoselect):
			GameState.turn_ended.connect(_on_hand_refresh_autoselect)
	if GameState.has_signal("groups_changed"):
		if not GameState.groups_changed.is_connected(_on_hand_refresh_autoselect):
			GameState.groups_changed.connect(_on_hand_refresh_autoselect)
	if GameState.has_signal("active_group_changed"):
		if not GameState.active_group_changed.is_connected(_on_hand_refresh_autoselect):
			GameState.active_group_changed.connect(_on_hand_refresh_autoselect)


func _disconnect_pending_signals() -> void:
	if GameState.has_signal("pending_group_action_changed"):
		if GameState.pending_group_action_changed.is_connected(_on_pending_changed):
			GameState.pending_group_action_changed.disconnect(_on_pending_changed)
	if GameState.has_signal("cards_state_changed"):
		if GameState.cards_state_changed.is_connected(_on_pending_changed):
			GameState.cards_state_changed.disconnect(_on_pending_changed)
	if GameState.has_signal("turn_ended"):
		if GameState.turn_ended.is_connected(_on_hand_refresh_autoselect):
			GameState.turn_ended.disconnect(_on_hand_refresh_autoselect)
	if GameState.has_signal("groups_changed"):
		if GameState.groups_changed.is_connected(_on_hand_refresh_autoselect):
			GameState.groups_changed.disconnect(_on_hand_refresh_autoselect)
	if GameState.has_signal("active_group_changed"):
		if GameState.active_group_changed.is_connected(_on_hand_refresh_autoselect):
			GameState.active_group_changed.disconnect(_on_hand_refresh_autoselect)


func _on_pending_changed(_a: Variant = null) -> void:
	if is_queued_for_deletion() or not is_inside_tree():
		return
	## Sync sans animation (annulation, fin de tour). Si une carte vient d'être choisie,
	## pending_action_selected démarre le vol : différer pour ne pas afficher le slot trop tôt.
	if is_pending_fly_active():
		_refresh_pending_fly_art()
		return
	var pending: Variant = null
	if GameState.has_method("get_pending_group_action"):
		pending = GameState.get_pending_group_action()
	if pending == null:
		_sync_pending_slot_display(false)
	else:
		call_deferred("_deferred_sync_if_no_fly")
	call_deferred("_try_autoselect_single_playable_green")


func _deferred_sync_if_no_fly() -> void:
	if is_pending_fly_active():
		return
	_sync_pending_slot_display(false)


func _sync_pending_slot_display(from_fly_end: bool = false) -> void:
	if _pending_slot == null or not is_instance_valid(_pending_slot):
		return
	var pending: Variant = null
	if GameState.has_method("get_pending_group_action"):
		pending = GameState.get_pending_group_action()
	if pending == null:
		_slot_card = null
		_pending_slot.visible = false
		## Face prête pour le prochain dépôt (évite alpha 0 résiduel après vol tué).
		if _pending_face != null:
			_pending_face.visible = true
			_pending_face.modulate = Color(1, 1, 1, 1)
			_pending_face.self_modulate = Color(1, 1, 1, 1)
		_set_drop_zone_mouse_filter(Control.MOUSE_FILTER_STOP)
		return
	_slot_card = _live_location_card(pending as CardData)
	_pending_slot.visible = true
	## Cadre coins IGNORE : le slot (dessus) garde clic d'annulation + dépôt remplacement.
	## ExpandedActionDropZone reste active (hits drag-gated) pour le remplacement sur la région élargie.
	_set_drop_zone_mouse_filter(Control.MOUSE_FILTER_IGNORE)
	_layout_pending_slot()
	if _pending_face != null and _pending_face.has_method("setup"):
		_pending_face.call("setup", _slot_card)
	## Toujours rétablir la face visible : le vol la masque (alpha 0) localement ;
	## sync(false) après interruption (finish_pending_fly_for_test, cancel, etc.)
	## ne doit jamais laisser le slot opaque-invisible.
	## from_fly_end : conservé pour compat API (fin de vol vs sync état).
	if _pending_face != null:
		_pending_face.visible = true
		_pending_face.modulate = Color(1, 1, 1, 1)
		_pending_face.self_modulate = Color(1, 1, 1, 1)
	if from_fly_end and _pending_slot != null:
		_pending_slot.visible = true


func _set_drop_zone_mouse_filter(filter: Control.MouseFilter) -> void:
	_resolve_turn_chrome()
	if _card_drop_zone != null and is_instance_valid(_card_drop_zone):
		_card_drop_zone.mouse_filter = filter
	if _expanded_drop_zone == null or not is_instance_valid(_expanded_drop_zone):
		var main: Node = _find_main_scene()
		if main != null:
			_expanded_drop_zone = main.get_node_or_null("%ExpandedActionDropZone") as Control
			if _expanded_drop_zone == null:
				_expanded_drop_zone = main.find_child("ExpandedActionDropZone", true, false) as Control
	if _expanded_drop_zone != null and is_instance_valid(_expanded_drop_zone):
		## Expanded : toujours autoriser les hits pendant un drag (IGNORE hors drag via son _sync).
		## Ne pas couper la région élargie quand le slot pending est visible — sinon remplacement
		## seulement sur le petit slot/cadre (~110×165 / 120×180) au lieu de RM-180 (~515×510).
		if _expanded_drop_zone.has_method("set_drop_hits_enabled"):
			_expanded_drop_zone.call("set_drop_hits_enabled", true)
		## Ne pas forcer mouse_filter : Expanded gère IGNORE/STOP elle-même.


func _setup_cards() -> void:
	var cards: Array = get_location_cards()
	_card_hand = CardHandScript.new()
	_card_hand.name = "CardHand"
	if _card_hand.has_method("setup_cards"):
		_card_hand.call("setup_cards", cards)
	add_child(_card_hand)
	if _card_hand.has_signal("card_clicked"):
		_card_hand.connect("card_clicked", _on_card_clicked)

	_card_detail = _ensure_detail_panel()
	_bind_detail_hand()
	_bind_detail_open_changed()
	_bind_detail_navigated()
	_bind_detail_pending_selected()


func _ensure_detail_panel() -> Control:
	var main: Node = _find_main_scene()
	if main != null:
		var existing: Node = main.get_node_or_null("CardDetailPanel")
		if existing is Control:
			_card_detail = existing as Control
			_bind_detail_hand()
			_bind_detail_open_changed()
			_bind_detail_navigated()
			_bind_detail_pending_selected()
			return _card_detail
	var panel: Control = CardDetailPanelScript.new()
	panel.name = "CardDetailPanel"
	if main != null:
		main.add_child(panel)
	else:
		add_child(panel)
	_card_detail = panel
	_bind_detail_hand()
	_bind_detail_open_changed()
	_bind_detail_navigated()
	_bind_detail_pending_selected()
	return panel


func _bind_detail_hand() -> void:
	if _card_detail == null or not is_instance_valid(_card_detail):
		return
	if _card_hand == null or not is_instance_valid(_card_hand):
		return
	if _card_detail.has_method("bind_hand"):
		_card_detail.call("bind_hand", _card_hand)


func _bind_detail_open_changed() -> void:
	if _card_detail == null or not is_instance_valid(_card_detail):
		return
	if not _card_detail.has_signal("open_changed"):
		return
	if _card_detail.is_connected("open_changed", _on_detail_open_changed):
		return
	_card_detail.connect("open_changed", _on_detail_open_changed)


func _bind_detail_navigated() -> void:
	if _card_detail == null or not is_instance_valid(_card_detail):
		return
	if not _card_detail.has_signal("card_navigated"):
		return
	if _card_detail.is_connected("card_navigated", _on_card_navigated):
		return
	_card_detail.connect("card_navigated", _on_card_navigated)


func _bind_detail_pending_selected() -> void:
	if _card_detail == null or not is_instance_valid(_card_detail):
		return
	if not _card_detail.has_signal("pending_action_selected"):
		return
	if _card_detail.is_connected("pending_action_selected", _on_pending_action_selected):
		return
	_card_detail.connect("pending_action_selected", _on_pending_action_selected)


func _unbind_detail_signals() -> void:
	if _card_detail == null or not is_instance_valid(_card_detail):
		return
	if _card_detail.has_signal("open_changed") and _card_detail.is_connected("open_changed", _on_detail_open_changed):
		_card_detail.disconnect("open_changed", _on_detail_open_changed)
	if _card_detail.has_signal("card_navigated") and _card_detail.is_connected("card_navigated", _on_card_navigated):
		_card_detail.disconnect("card_navigated", _on_card_navigated)
	if _card_detail.has_signal("pending_action_selected") and _card_detail.is_connected("pending_action_selected", _on_pending_action_selected):
		_card_detail.disconnect("pending_action_selected", _on_pending_action_selected)


func _on_detail_open_changed(is_open: bool) -> void:
	if is_open:
		return
	selected_card = null
	_stop_inspect_card_voice()
	if _card_hand != null and is_instance_valid(_card_hand) and _card_hand.has_method("end_detail_focus"):
		_card_hand.call("end_detail_focus")


func _on_card_navigated(card: CardData) -> void:
	if card == null:
		return
	selected_card = card
	if _card_hand != null and is_instance_valid(_card_hand) and _card_hand.has_method("begin_detail_focus"):
		_card_hand.call("begin_detail_focus", card)
	if _card_detail == null or not is_instance_valid(_card_detail):
		return
	if not _card_detail.has_method("set_source"):
		return
	var src := Rect2()
	var rot := 0.0
	if _card_hand != null and _card_hand.has_method("get_source_rect_for"):
		src = _card_hand.call("get_source_rect_for", card) as Rect2
	if _card_hand != null and _card_hand.has_method("get_source_rotation_for"):
		rot = float(_card_hand.call("get_source_rotation_for", card))
	_card_detail.call("set_source", src, rot)
	_play_inspect_card_voice(card)


func _on_pending_action_selected(card: CardData, source_rect: Rect2) -> void:
	if card == null:
		return
	_play_fly_to_slot(card, source_rect)


func _play_fly_to_slot(card: CardData, source_rect: Rect2) -> void:
	_kill_fly_tween()
	_clear_fly_card()
	_layout_pending_slot()
	## Slot visible mais face masquée pendant le vol (évite doublon).
	_pending_slot.visible = true
	_set_drop_zone_mouse_filter(Control.MOUSE_FILTER_IGNORE)
	if _pending_face != null:
		_pending_face.modulate = Color(1, 1, 1, 0)
		if _pending_face.has_method("setup"):
			_pending_face.call("setup", card)

	var from_rect: Rect2 = source_rect
	if from_rect.size.x < 1.0 or from_rect.size.y < 1.0:
		from_rect = Rect2(
			get_viewport_rect().size * 0.5 - Vector2(SLOT_W, SLOT_H) * 0.5,
			Vector2(SLOT_W, SLOT_H)
		)

	var host: Control = _find_fly_host()
	_fly_card = Control.new()
	_fly_card.name = "PendingFlyCard"
	_fly_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_card.z_as_relative = false
	_fly_card.z_index = HandCardScript.DRAG_PREVIEW_Z_INDEX
	var face: Control = CardFaceScript.new()
	face.name = "CardFace"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if face.has_method("setup"):
		face.call("setup", card)
	_fly_card.add_child(face)
	host.add_child(_fly_card)

	var host_origin: Vector2 = host.global_position
	_fly_card.global_position = from_rect.position
	_fly_card.size = from_rect.size
	if _fly_card.size.x < 1.0:
		_fly_card.size = Vector2(SLOT_W, SLOT_H)

	var target_rect: Rect2 = _pending_slot.get_global_rect()
	if target_rect.size.x < 1.0:
		target_rect = Rect2(_pending_slot.global_position, Vector2(SLOT_W, SLOT_H))

	_fly_card.position = from_rect.position - host_origin
	_fly_tween = host.create_tween()
	_fly_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fly_tween.set_parallel(true)
	_fly_tween.tween_property(_fly_card, "global_position", target_rect.position, SLOT_FLY_SEC)
	_fly_tween.tween_property(_fly_card, "size", target_rect.size, SLOT_FLY_SEC)
	_fly_tween.chain().tween_callback(_on_fly_finished)


func _on_fly_finished() -> void:
	_clear_fly_card()
	_fly_tween = null
	_sync_pending_slot_display(true)


## Carte du deck lieu à jour (art conditionnel) ; repli sur l'objet fourni.
func _live_location_card(card: CardData) -> CardData:
	if card == null:
		return null
	if not LocationDecksScript.has_defined_hand(GameState.current_step):
		return card
	var card_id: String = str(card.id)
	for entry in LocationDecksScript.build_hand(GameState.current_step):
		if entry != null and str(entry.id) == card_id:
			return entry as CardData
	return card


func _refresh_pending_fly_art() -> void:
	if _fly_card == null or not is_instance_valid(_fly_card):
		return
	var pending: Variant = null
	if GameState.has_method("get_pending_group_action"):
		pending = GameState.get_pending_group_action()
	var live: CardData = _live_location_card(pending as CardData)
	if live == null:
		return
	_slot_card = live
	var face: Control = _fly_card.get_node_or_null("CardFace") as Control
	if face != null and face.has_method("setup"):
		face.call("setup", live)
	if _pending_face != null and _pending_face.has_method("setup"):
		_pending_face.call("setup", live)


func _clear_fly_card() -> void:
	if _fly_card != null and is_instance_valid(_fly_card):
		_fly_card.queue_free()
	_fly_card = null


func _kill_fly_tween() -> void:
	if _fly_tween != null and is_instance_valid(_fly_tween):
		_fly_tween.kill()
	_fly_tween = null


func _find_fly_host() -> Control:
	var main: Node = _find_main_scene()
	if main is Control:
		return main as Control
	return self


func _on_pending_slot_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if GameState.has_method("has_pending_group_action") and GameState.has_pending_group_action():
				## Désélection manuelle du slot : pas d'auto-sélection dans cette mise à jour.
				_autoselect_suppressed = true
				GameState.cancel_pending_group_action()
				_kill_fly_tween()
				_clear_fly_card()
				_sync_pending_slot_display(false)
				call_deferred("_clear_autoselect_suppressed")
			_pending_slot.accept_event()


func _find_main_scene() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	## Racine main.tscn (pas un ancêtre intermédiaire type UpperHBox).
	for child in tree.root.get_children():
		if child.get_node_or_null("%StepHost") != null:
			return child
	if tree.current_scene != null and tree.current_scene.get_node_or_null("%StepHost") != null:
		return tree.current_scene
	var parent_n: Node = get_parent()
	var topmost: Node = null
	while parent_n != null:
		if parent_n.get_node_or_null("%StepHost") != null:
			topmost = parent_n
		parent_n = parent_n.get_parent()
	return topmost


func _connect_turn_layout_signals() -> void:
	var main: Node = _find_main_scene()
	if main != null:
		_turn_col = main.get_node_or_null("TurnColumn") as Control
		if _turn_col == null:
			_turn_col = main.find_child("TurnColumn", true, false) as Control
		_turn_label = main.get_node_or_null("%TurnLabel") as Control
		if _turn_label == null:
			_turn_label = main.find_child("TurnLabel", true, false) as Control
		_next_turn_btn = main.get_node_or_null("%NextTurnButton") as Control
		if _next_turn_btn == null:
			_next_turn_btn = main.find_child("NextTurnButton", true, false) as Control
		_card_drop_zone = main.get_node_or_null("%CardDropZone") as Control
		if _card_drop_zone == null:
			_card_drop_zone = main.find_child("CardDropZone", true, false) as Control
		_expanded_drop_zone = main.get_node_or_null("%ExpandedActionDropZone") as Control
		if _expanded_drop_zone == null:
			_expanded_drop_zone = main.find_child("ExpandedActionDropZone", true, false) as Control
	if _turn_col != null and is_instance_valid(_turn_col):
		if not _turn_col.resized.is_connected(_layout_chrome):
			_turn_col.resized.connect(_layout_chrome)
	if _turn_label != null and is_instance_valid(_turn_label):
		if not _turn_label.resized.is_connected(_layout_chrome):
			_turn_label.resized.connect(_layout_chrome)
	if _next_turn_btn != null and is_instance_valid(_next_turn_btn):
		if not _next_turn_btn.resized.is_connected(_layout_chrome):
			_next_turn_btn.resized.connect(_layout_chrome)
	## CardDropZone se place en différé (top_level) : recentrer le slot quand elle bouge.
	if _card_drop_zone != null and is_instance_valid(_card_drop_zone):
		if not _card_drop_zone.item_rect_changed.is_connected(_layout_chrome):
			_card_drop_zone.item_rect_changed.connect(_layout_chrome)
		if not _card_drop_zone.resized.is_connected(_layout_chrome):
			_card_drop_zone.resized.connect(_layout_chrome)
	if GameState.has_signal("turn_ended"):
		if not GameState.turn_ended.is_connected(_on_turn_ended_layout):
			GameState.turn_ended.connect(_on_turn_ended_layout)


func _disconnect_turn_layout_signals() -> void:
	if _turn_col != null and is_instance_valid(_turn_col):
		if _turn_col.resized.is_connected(_layout_chrome):
			_turn_col.resized.disconnect(_layout_chrome)
	if _turn_label != null and is_instance_valid(_turn_label):
		if _turn_label.resized.is_connected(_layout_chrome):
			_turn_label.resized.disconnect(_layout_chrome)
	if _next_turn_btn != null and is_instance_valid(_next_turn_btn):
		if _next_turn_btn.resized.is_connected(_layout_chrome):
			_next_turn_btn.resized.disconnect(_layout_chrome)
	if _card_drop_zone != null and is_instance_valid(_card_drop_zone):
		if _card_drop_zone.item_rect_changed.is_connected(_layout_chrome):
			_card_drop_zone.item_rect_changed.disconnect(_layout_chrome)
		if _card_drop_zone.resized.is_connected(_layout_chrome):
			_card_drop_zone.resized.disconnect(_layout_chrome)
	_turn_col = null
	_turn_label = null
	_next_turn_btn = null
	_card_drop_zone = null
	_expanded_drop_zone = null
	if GameState.has_signal("turn_ended"):
		if GameState.turn_ended.is_connected(_on_turn_ended_layout):
			GameState.turn_ended.disconnect(_on_turn_ended_layout)


func _on_turn_ended_layout(_turn: int = 0) -> void:
	call_deferred("_layout_chrome")
	call_deferred("_try_autoselect_single_playable_green")


func _on_hand_refresh_autoselect(_a: Variant = null) -> void:
	if is_queued_for_deletion() or not is_inside_tree():
		return
	call_deferred("_try_autoselect_single_playable_green")


func _clear_autoselect_suppressed() -> void:
	_autoselect_suppressed = false


func _on_card_clicked(card: CardData, source_rect: Rect2) -> void:
	if (
		card != null
		and GameState.has_method("is_card_locked_until_combat_ended")
		and GameState.is_card_locked_until_combat_ended(card)
	):
		return
	if _card_detail == null:
		_card_detail = _ensure_detail_panel()
	selected_card = card
	var from_rot: float = 0.0
	if _card_hand != null and _card_hand.has_method("get_source_rotation_for"):
		from_rot = float(_card_hand.call("get_source_rotation_for", card))
	if _card_hand != null and _card_hand.has_method("begin_detail_focus"):
		_card_hand.call("begin_detail_focus", card)
	if _card_detail != null and _card_detail.has_method("open_card"):
		_card_detail.call("open_card", card, source_rect, from_rot)
	_play_inspect_card_voice(card)
	if not _autoselect_running:
		if not _is_guardian_inspect_card(card):
			_maybe_show_key_card_dialogue(card)


func _maybe_show_key_card_dialogue(card: CardData) -> void:
	if card == null:
		return
	var gid: String = GuardianBonusesLib.normalize(str(GameState.guardian_id))
	var line: String = DialogueLinesLib.inspect_card_line(card, gid)
	if line.strip_edges() == "":
		return
	var main: Node = _find_main_scene()
	if main == null:
		return
	if gid != "" and main.has_method("show_guardian_dialogue"):
		main.call("show_guardian_dialogue", line)
		return
	if not main.has_method("show_dialogue"):
		return
	var speaker_name: String = ""
	var group: Variant = GameState.get_active_group()
	if group != null and not group.heroes.is_empty():
		var hero: Variant = group.heroes[0]
		if hero != null:
			speaker_name = str(hero.name)
	main.call("show_dialogue", 0, speaker_name, line)


func _play_inspect_card_voice(card: CardData) -> void:
	var path: String = DialogueLinesLib.inspect_card_voice_path(card, str(GameState.guardian_id))
	if path.strip_edges() == "":
		_stop_inspect_card_voice()
		return
	if MusicManager.has_method("play_guardian_voice"):
		MusicManager.play_guardian_voice(path)


func _stop_inspect_card_voice() -> void:
	if MusicManager.has_method("stop_guardian_voice"):
		MusicManager.stop_guardian_voice()


## Verte = GROUP_ACTION (pastille verte). Jouable = visible, non verrouillée, can_activate_card.
func _is_playable_green_card(card: CardData) -> bool:
	if card == null:
		return false
	if int(card.type) != int(CardData.CardType.GROUP_ACTION):
		return false
	if (
		GameState.has_method("is_card_locked_until_combat_ended")
		and GameState.is_card_locked_until_combat_ended(card)
	):
		return false
	if (
		GameState.has_method("is_card_held_out_of_hand")
		and GameState.is_card_held_out_of_hand(card)
	):
		return false
	if not GameState.has_method("can_activate_card"):
		return false
	var gate: Dictionary = GameState.can_activate_card(card)
	if bool(gate.get("ok", false)):
		return true
	if not bool(card.needs_target):
		return false
	var group: Variant = GameState.get_active_group() if GameState.has_method("get_active_group") else null
	if group == null:
		return false
	var heroes: Array = group.heroes
	var max_t: int = maxi(1, int(card.max_targets))
	if max_t != 1:
		return false
	for i in range(heroes.size()):
		var targeted: Dictionary = GameState.can_activate_card(card, -1, [i])
		if bool(targeted.get("ok", false)):
			return true
	return false


func get_card_hand() -> Control:
	if _card_hand != null and is_instance_valid(_card_hand):
		return _card_hand
	return null


func _visible_hand_cards() -> Array:
	if _card_hand == null or not is_instance_valid(_card_hand):
		return []
	if _card_hand.has_method("get_cards"):
		return _card_hand.call("get_cards") as Array
	return []


func _try_autoselect_single_playable_green() -> void:
	if _autoselect_running or _autoselect_suppressed:
		return
	if is_queued_for_deletion() or not is_inside_tree():
		return
	if not is_visible_in_tree():
		return
	if GameState.has_method("has_pending_dilemma") and bool(GameState.has_pending_dilemma()):
		return
	if GameState.has_method("has_pending_night_watch_ui") and bool(GameState.has_pending_night_watch_ui()):
		return
	if _card_hand == null or not is_instance_valid(_card_hand):
		return
	if not _card_hand.is_visible_in_tree():
		return
	## Une verte déjà choisie (slot d'attente) compte comme sélectionnée.
	if GameState.has_method("has_pending_group_action") and GameState.has_pending_group_action():
		return
	## Clic manuel en cours (verte ou orange) : ne pas écraser.
	if selected_card != null:
		return
	if _card_detail != null and is_instance_valid(_card_detail):
		if _card_detail.has_method("is_open") and bool(_card_detail.call("is_open")):
			return
		if _card_detail.has_method("is_returning") and bool(_card_detail.call("is_returning")):
			return

	var playable: Array[CardData] = []
	for entry in _visible_hand_cards():
		var card: CardData = entry as CardData
		if card == null:
			continue
		if int(card.type) != int(CardData.CardType.GROUP_ACTION):
			continue
		if _is_playable_green_card(card):
			playable.append(card)
	## Escalier : présélectionner Voyage (« continuer à marcher ») en bas à droite,
	## même si d'autres cartes restent en main. Ne pas laisser le combat gardien le remplacer.
	if int(GameState.current_step) == int(GameState.Step.STAIRWAY):
		var keep_walking: CardData = _find_playable_green_by_id("voyage")
		if keep_walking != null:
			_autoselect_running = true
			_queue_card_to_pending_slot(keep_walking)
			_autoselect_running = false
			return

	if playable.size() != 1:
		return

	var chosen: CardData = playable[0]
	## Fin du tour seul choix : carte en bas à droite, pas la grande fiche.
	if str(chosen.id) == "fin_du_tour":
		_autoselect_running = true
		_queue_card_to_pending_slot(chosen)
		_autoselect_running = false
		return
	## Combat gardien : ne pas ouvrir la grande fiche quasi vide.
	if int(chosen.category) == int(CardData.Category.COMBAT):
		return

	var source_rect := Rect2()
	if _card_hand.has_method("get_source_rect_for"):
		source_rect = _card_hand.call("get_source_rect_for", chosen) as Rect2
	_autoselect_running = true
	_on_card_clicked(chosen, source_rect)
	_autoselect_running = false


func _is_guardian_inspect_card(card: CardData) -> bool:
	if card == null:
		return false
	return bool(card.show_plus_badge) and str(card.guardian_name).strip_edges() != ""


func _find_playable_green_by_id(card_id: String) -> CardData:
	for entry in _visible_hand_cards():
		var card: CardData = entry as CardData
		if card == null:
			continue
		if str(card.id) != card_id:
			continue
		if _is_playable_green_card(card):
			return card
	return null


func _queue_card_to_pending_slot(card: CardData) -> void:
	if card == null or not GameState.has_method("select_pending_group_action"):
		return
	var gate: Dictionary = GameState.select_pending_group_action(card)
	if not bool(gate.get("ok", false)):
		return
	selected_card = null
	_close_card_detail()
	var source_rect := Rect2()
	if _card_hand != null and _card_hand.has_method("get_source_rect_for"):
		source_rect = _card_hand.call("get_source_rect_for", card) as Rect2
	_play_fly_to_slot(card, source_rect)


func _close_card_detail() -> void:
	if _card_detail != null and is_instance_valid(_card_detail) and _card_detail.has_method("close_panel"):
		_card_detail.call("close_panel")


func _on_step_changed(_step: Variant) -> void:
	_close_card_detail()
	_stop_inspect_card_voice()
	_kill_fly_tween()
	_clear_fly_card()


func _process(_delta: float) -> void:
	_layout_chrome()
	_layout_frames_left -= 1
	if _layout_frames_left <= 0:
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_chrome()


func _layout_chrome() -> void:
	if title_label == null:
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_layout_title()
	_layout_pending_slot()


func _layout_title() -> void:
	var title_w: float = 400.0
	var min_line_w: float = title_label.get_combined_minimum_size().x
	if min_line_w > title_w:
		title_w = minf(min_line_w + 16.0, get_viewport_rect().size.x * 0.7)
	title_label.custom_minimum_size = Vector2(title_w, 0.0)
	var title_h: float = title_label.get_combined_minimum_size().y
	if title_h <= 0.0:
		title_h = 36.0
	var screen_cx: float = get_viewport_rect().size.x * 0.5
	var parent_cx: float = global_position.x + size.x * 0.5
	var delta_x: float = screen_cx - parent_cx
	title_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title_label.offset_left = -title_w * 0.5 + delta_x
	title_label.offset_right = title_w * 0.5 + delta_x
	title_label.offset_top = TITLE_TOP_MARGIN
	title_label.offset_bottom = TITLE_TOP_MARGIN + title_h


func _resolve_turn_chrome() -> void:
	if (
		_turn_col != null and is_instance_valid(_turn_col)
		and _turn_label != null and is_instance_valid(_turn_label)
		and _next_turn_btn != null and is_instance_valid(_next_turn_btn)
	):
		return
	var main: Node = _find_main_scene()
	if main == null:
		return
	if _turn_col == null or not is_instance_valid(_turn_col):
		_turn_col = main.get_node_or_null("TurnColumn") as Control
		if _turn_col == null:
			_turn_col = main.find_child("TurnColumn", true, false) as Control
	if _turn_label == null or not is_instance_valid(_turn_label):
		_turn_label = main.get_node_or_null("%TurnLabel") as Control
		if _turn_label == null:
			_turn_label = main.find_child("TurnLabel", true, false) as Control
	if _next_turn_btn == null or not is_instance_valid(_next_turn_btn):
		_next_turn_btn = main.get_node_or_null("%NextTurnButton") as Control
		if _next_turn_btn == null:
			_next_turn_btn = main.find_child("NextTurnButton", true, false) as Control


func _layout_pending_slot() -> void:
	if _pending_slot == null or not is_instance_valid(_pending_slot):
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	## Centré dans CardDropZone (coins en L) ; repli à droite si zone absente.
	_resolve_turn_chrome()
	var slot_left_global: float = 0.0
	var slot_top_global: float = 0.0
	var placed_in_zone := false

	var drop_zone: Control = _card_drop_zone
	if drop_zone == null or not is_instance_valid(drop_zone):
		var main_for_drop: Node = _find_main_scene()
		if main_for_drop != null:
			drop_zone = main_for_drop.get_node_or_null("%CardDropZone") as Control
			_card_drop_zone = drop_zone
	if drop_zone != null and is_instance_valid(drop_zone) and drop_zone.is_visible_in_tree():
		var drop_rect: Rect2 = drop_zone.get_global_rect()
		if drop_rect.size.x >= SLOT_W and drop_rect.size.y >= SLOT_H:
			slot_left_global = drop_rect.position.x + (drop_rect.size.x - SLOT_W) * 0.5
			slot_top_global = drop_rect.position.y + (drop_rect.size.y - SLOT_H) * 0.5
			placed_in_zone = true

	if not placed_in_zone:
		var vp: Rect2 = get_viewport_rect()
		slot_top_global = vp.position.y + vp.size.y * 0.55 - SLOT_H * 0.5
		if slot_top_global < 8.0:
			slot_top_global = 8.0
		var slot_right_global: float = vp.position.x + vp.size.x - SLOT_RIGHT_MARGIN
		slot_left_global = slot_right_global - SLOT_W
		if _turn_col != null and is_instance_valid(_turn_col) and _turn_col.is_visible_in_tree():
			var col_rect: Rect2 = _turn_col.get_global_rect()
			var slot_vs_col := Rect2(Vector2(slot_left_global, slot_top_global), Vector2(SLOT_W, SLOT_H))
			if slot_vs_col.intersects(col_rect):
				slot_right_global = col_rect.position.x - SLOT_COLUMN_GAP
				slot_left_global = slot_right_global - SLOT_W

	var left_local: float = slot_left_global - global_position.x
	var top_local: float = slot_top_global - global_position.y

	_pending_slot.anchor_left = 0.0
	_pending_slot.anchor_top = 0.0
	_pending_slot.anchor_right = 0.0
	_pending_slot.anchor_bottom = 0.0
	_pending_slot.offset_left = left_local
	_pending_slot.offset_top = top_local
	_pending_slot.offset_right = left_local + SLOT_W
	_pending_slot.offset_bottom = top_local + SLOT_H
	_pending_slot.size = Vector2(SLOT_W, SLOT_H)
