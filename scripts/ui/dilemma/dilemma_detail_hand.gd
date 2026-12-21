extends Node

## Adaptateur main → CardDetailPanel pour les cartes d'un dilemme / surprise.
## Fournit get_cards / repos éventail comme CardHand.

var _overlay: Control = null


func setup(overlay: Control) -> void:
	_overlay = overlay
	name = "DilemmaDetailHand"


func get_cards() -> Array:
	if _overlay == null or not is_instance_valid(_overlay):
		return []
	if _overlay.has_method("get_displayed_cards"):
		return _overlay.call("get_displayed_cards") as Array
	return []


func get_rest_rect_for(card: CardData) -> Rect2:
	if _overlay == null or not is_instance_valid(_overlay) or card == null:
		return Rect2()
	if not _overlay.has_method("rest_global_rect_for_card"):
		return Rect2()
	return _overlay.call("rest_global_rect_for_card", card) as Rect2


func get_rest_rotation_for(card: CardData) -> float:
	if _overlay == null or not is_instance_valid(_overlay) or card == null:
		return 0.0
	if not _overlay.has_method("rest_rotation_for_card"):
		return 0.0
	return float(_overlay.call("rest_rotation_for_card", card))
