extends Control

## Carte dans la main : drag natif Control pour les GROUP_ACTION uniquement.

const CardFaceScript := preload("res://scripts/ui/card_face.gd")

const DRAG_KIND := "group_action_card"
## Filet si la carte n'a pas encore de taille layout (ratio 2:3 = CardHand.BASE_CARD_W).
const FALLBACK_CARD_SIZE := Vector2(165.0, 247.5)
## Au-dessus de HoverDetailPopup (100), CardDetailPanel (30), cartes survolées (~25).
const DRAG_PREVIEW_Z_INDEX := 200

## Mis à true quand un glissement démarre (NOTIFICATION_DRAG_BEGIN / _get_drag_data).
var drag_started: bool = false
## Évite de re-masquer / restaurer plusieurs fois pour le même geste.
var _origin_hidden_for_drag: bool = false


func _notification(what: int) -> void:
	## Godot envoie DRAG_BEGIN / DRAG_END à tous les nœuds : n'agir que si c'est notre drag.
	if what == NOTIFICATION_DRAG_BEGIN:
		if not _is_this_card_being_dragged():
			return
		drag_started = true
		## watch_end : si la main reconstruit le nœud source, CardHand poll la fin du drag.
		_hide_origin_in_hand(true)
	elif what == NOTIFICATION_DRAG_END:
		if not _origin_hidden_for_drag and not drag_started:
			return
		_restore_origin_in_hand()


func reset_press_state() -> void:
	drag_started = false


## True si ce nœud est la source du drag GROUP_ACTION en cours (pas les autres HandCard).
func _is_this_card_being_dragged() -> bool:
	## _get_drag_data a déjà tourné sur cette instance.
	if _origin_hidden_for_drag or drag_started:
		return true
	var vp := get_viewport()
	if vp == null:
		return false
	var data: Variant = vp.gui_get_drag_data()
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = data
	if str(d.get("kind", "")) != DRAG_KIND:
		return false
	var drag_card: CardData = d.get("card") as CardData
	var my_card: CardData = get_meta("card") as CardData
	if drag_card == null or my_card == null:
		return false
	return str(drag_card.id) == str(my_card.id)


func _get_drag_data(_at_position: Vector2) -> Variant:
	var card: CardData = get_meta("card") as CardData
	if card == null:
		return null
	if card.type != CardData.CardType.GROUP_ACTION:
		return null
	## Repas / Voyage : pas de drag tant qu'aucun combat n'a été terminé ici.
	var gs: Node = _game_state()
	if (
		gs != null
		and gs.has_method("is_card_locked_until_combat_ended")
		and bool(gs.call("is_card_locked_until_combat_ended", card))
	):
		return null
	drag_started = true
	## Masquer dès le début (aperçu drag) ; place conservée via modulate alpha 0.
	_hide_origin_in_hand(false)
	var card_size: Vector2 = _displayed_card_size()
	var preview: Control = make_centered_drag_preview(card, card_size)
	var vp := get_viewport()
	if vp != null and vp.gui_is_dragging():
		set_drag_preview(preview)
	else:
		preview.queue_free()
	return {
		"kind": DRAG_KIND,
		"card": card,
		"source_rect": get_global_rect(),
		"preview_size": card_size,
	}


## Taille affichée dans la main (BASE_CARD_W × scale_f), sans AABB de rotation.
func _displayed_card_size() -> Vector2:
	if size.x >= 1.0 and size.y >= 1.0:
		return size
	return FALLBACK_CARD_SIZE


## Aperçu drag : racine taille nulle (origine = curseur) + face décalée de -size/2.
## z absolu élevé : l'aperçu natif set_drag_preview ne doit pas passer derrière main / panneaux.
static func make_centered_drag_preview(card: CardData, card_size: Vector2) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = Vector2.ZERO
	root.custom_minimum_size = Vector2.ZERO
	root.z_as_relative = false
	root.z_index = DRAG_PREVIEW_Z_INDEX
	var face: Control = CardFaceScript.new()
	face.name = "CardFace"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.position = -card_size * 0.5
	face.size = card_size
	face.custom_minimum_size = card_size
	face.z_as_relative = false
	face.z_index = DRAG_PREVIEW_Z_INDEX
	if face.has_method("setup"):
		face.call("setup", card)
	root.add_child(face)
	return root


## Enrichit le payload au dépôt : centre de lâcher → release_rect (aperçu centré).
static func with_drop_release(data: Variant, drop_center_global: Vector2) -> Variant:
	if typeof(data) != TYPE_DICTIONARY:
		return data
	var payload: Dictionary = (data as Dictionary).duplicate()
	payload["drop_center"] = drop_center_global
	var preview_size := Vector2.ZERO
	if payload.has("preview_size") and payload["preview_size"] is Vector2:
		preview_size = payload["preview_size"] as Vector2
	elif payload.has("source_rect") and payload["source_rect"] is Rect2:
		preview_size = (payload["source_rect"] as Rect2).size
	if preview_size.x >= 1.0 and preview_size.y >= 1.0:
		payload["release_rect"] = Rect2(drop_center_global - preview_size * 0.5, preview_size)
	return payload


func _hide_origin_in_hand(watch_drag_end: bool) -> void:
	var card: CardData = get_meta("card") as CardData
	if card == null:
		return
	## Déjà masqué (ex. _get_drag_data avant DRAG_BEGIN) : on peut encore activer le watch.
	if _origin_hidden_for_drag:
		if watch_drag_end:
			var hand_watch: Control = _find_card_hand()
			if hand_watch != null and hand_watch.has_method("begin_drag_hide_card"):
				hand_watch.call("begin_drag_hide_card", card, true)
		return
	_origin_hidden_for_drag = true
	var hand: Control = _find_card_hand()
	if hand != null and hand.has_method("begin_drag_hide_card"):
		hand.call("begin_drag_hide_card", card, watch_drag_end)
	else:
		modulate = Color(1, 1, 1, 0)


func _restore_origin_in_hand() -> void:
	if not _origin_hidden_for_drag:
		return
	_origin_hidden_for_drag = false
	var card: CardData = get_meta("card") as CardData
	var hand: Control = _find_card_hand()
	if hand != null and hand.has_method("end_drag_hide_card"):
		hand.call("end_drag_hide_card", card)
	elif is_instance_valid(self):
		visible = true
		modulate = Color(1, 1, 1, 1)
		self_modulate = Color(1, 1, 1, 1)


func _find_card_hand() -> Control:
	var p: Node = get_parent()
	while p != null:
		if p is Control and (p as Control).has_method("begin_drag_hide_card"):
			return p as Control
		p = p.get_parent()
	return null


func _game_state() -> Node:
	## Accès via arbre : évite les soucis de compile (--script / preload) sur l'autoload.
	var tree: MainLoop = Engine.get_main_loop()
	if tree == null or not (tree is SceneTree):
		return null
	return (tree as SceneTree).root.get_node_or_null("/root/GameState")
