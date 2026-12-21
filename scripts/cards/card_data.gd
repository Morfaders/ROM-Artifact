class_name CardData
extends RefCounted

enum CardType { GROUP_ACTION, BONUS }
enum Category { MARCHAND, TRAVEL, COMBAT, UPGRADE, TRESOR, MYSTERE, INTERDICTION }
## Kind d'action de groupe (GROUP_ACTION) ; ignoré pour les BONUS.
enum ActionKind { COMBAT, DEPLACEMENT, STATS, GARDIEN }

var id: String = ""
var name: String = ""
var type: CardType = CardType.GROUP_ACTION
var description: String = ""
var detail: String = ""
## Texte d'ambiance / descriptif du panneau détail (prioritaire sur full_description).
var detailed_description: String = ""
var gold_cost: int = 0
var effect_id: String = ""
var button_label: String = "Use"
var bonus_used: bool = false
var category: Category = Category.MYSTERE
var art_path: String = ""
var portrait_path: String = ""
var show_plus_badge: bool = false
## Encadrés d'effet courts sous l'en-tête (ex. "100% ♥ PV").
var effect_chips: Array[String] = []
## Ciblage héros (Repas / Gourde) : indices dans le groupe actif.
var needs_target: bool = false
var max_targets: int = 1
## Assistants Église (show_plus_badge) : nom affiché sous « Choisir un gardien ».
var guardian_name: String = ""
## Item rattaché au héros ciblé (needs_target + grants_item).
var grants_item: bool = false
## Vrai consommable (ex. Repas) : effet immédiat, pas un item de slot.
var is_consumable: bool = false
## "persistent" = reste sur le héros ; "turn" = retiré à la fin du tour.
var item_lifetime: String = "persistent"
## Bonus de stats appliqués une fois à l'attachement (ex. {"cargo": 10}).
var item_stat_bonuses: Dictionary = {}
## Type d'action (GROUP_ACTION). Si non renseigné explicitement, déduit via get_action_kind().
var action_kind: ActionKind = ActionKind.STATS
var action_kind_explicit: bool = false


func _init(
	p_id: String = "",
	p_name: String = "",
	p_type: CardType = CardType.GROUP_ACTION,
	p_description: String = "",
	p_detail: String = "",
	p_gold_cost: int = 0,
	p_effect_id: String = "",
	p_button_label: String = "Use",
	p_category: Category = Category.MYSTERE
) -> void:
	id = p_id
	name = p_name
	type = p_type
	description = p_description
	detail = p_detail
	detailed_description = ""
	gold_cost = p_gold_cost
	effect_id = p_effect_id
	button_label = p_button_label
	bonus_used = false
	category = p_category
	art_path = ""
	portrait_path = ""
	show_plus_badge = false
	effect_chips = []
	needs_target = false
	max_targets = 1
	guardian_name = ""
	grants_item = false
	is_consumable = false
	item_lifetime = "persistent"
	item_stat_bonuses = {}
	action_kind = ActionKind.STATS
	action_kind_explicit = false


func set_action_kind(kind: ActionKind) -> void:
	action_kind = kind
	action_kind_explicit = true


## Kind effectif : explicite si posé, sinon déduit (gardien → combat → déplacement → stats).
func get_action_kind() -> ActionKind:
	if action_kind_explicit:
		return action_kind
	return deduce_action_kind()


func deduce_action_kind() -> ActionKind:
	if show_plus_badge and guardian_name.strip_edges() != "":
		return ActionKind.GARDIEN
	if category == Category.COMBAT:
		return ActionKind.COMBAT
	if category == Category.TRAVEL:
		return ActionKind.DEPLACEMENT
	return ActionKind.STATS


func type_label() -> String:
	match type:
		CardType.GROUP_ACTION:
			return "Action"
		CardType.BONUS:
			return "Bonus action"
		_:
			return ""


func full_description() -> String:
	var parts: PackedStringArray = []
	if description != "":
		parts.append(description)
	if detail != "":
		parts.append(detail)
	return "\n".join(parts)


const PREFIX_CONSOMMABLE := "[Consumable]"
const PREFIX_OBJET := "[Item]"
## Réservé : aucune carte/item actuelle n'est à la fois objet et consommable.
const PREFIX_OBJET_CONSOMMABLE := "[Consumable item]"

## Miroir de GameState.COMBAT_ACTION_STAMINA_COST_PERCENT / TRAVEL_ACTION_STAMINA_COST_PERCENT.
## card_data est preloadé par GameState : pas de référence à l'autoload ici.
const COMBAT_ACTION_STAMINA_COST_PERCENT := 20
const TRAVEL_ACTION_STAMINA_COST_PERCENT := 10


## Préfixe d'affichage pour une carte BONUS.
## grants_item → objet ; is_consumable → consommable ; sinon aucun (cartes d'action bonus).
static func item_type_prefix_for_bonus_card(
	p_grants_item: bool, p_is_consumable: bool = false
) -> String:
	if p_grants_item:
		return PREFIX_OBJET
	if p_is_consumable:
		return PREFIX_CONSOMMABLE
	return ""


## Préfixe d'affichage pour un dict d'item de slot (lifetime "turn" → consommable).
static func item_type_prefix_for_slot_item(lifetime: Variant) -> String:
	if str(lifetime) == "turn":
		return PREFIX_CONSOMMABLE
	return PREFIX_OBJET


## Ajoute « [Type] » devant le texte d'affichage, sans toucher à la chaîne stockée.
## Ne double pas si le texte commence déjà par un préfixe connu.
static func with_item_type_prefix(text: String, prefix: String) -> String:
	var stripped: String = text.strip_edges()
	if stripped == "" or prefix.strip_edges() == "":
		return text
	for known in [PREFIX_CONSOMMABLE, PREFIX_OBJET_CONSOMMABLE, PREFIX_OBJET]:
		if stripped.begins_with(known):
			return text
	return "%s %s" % [prefix, text]


## Même reconnaissance que GameState._apply_pending_group_action_stamina_cost.
## Gardiens (ActionKind.GARDIEN) : 0 %. COMBAT : 20 %.
## Vraies cartes Voyage (Category.TRAVEL hors gardien) et DEPLACEMENT (ex. Fin du tour) : 10 %.
func panel_group_action_stamina_cost_percent() -> int:
	if get_action_kind() == ActionKind.GARDIEN:
		return 0
	if get_action_kind() == ActionKind.COMBAT:
		return COMBAT_ACTION_STAMINA_COST_PERCENT
	if category == Category.TRAVEL or get_action_kind() == ActionKind.DEPLACEMENT:
		return TRAVEL_ACTION_STAMINA_COST_PERCENT
	return 0


func panel_stamina_cost_line() -> String:
	var pct: int = panel_group_action_stamina_cost_percent()
	if pct <= 0:
		return ""
	return "Cost: −%d%% of max Stamina per member" % pct


func panel_description() -> String:
	var base: String = (
		detailed_description
		if detailed_description.strip_edges() != ""
		else full_description()
	)
	if type == CardType.BONUS:
		var prefix: String = item_type_prefix_for_bonus_card(grants_item, is_consumable)
		if prefix == "":
			return base
		return with_item_type_prefix(base, prefix)
	var cost_line: String = panel_stamina_cost_line()
	if cost_line == "":
		return base
	if base.strip_edges() == "":
		return cost_line
	return "%s\n%s" % [base, cost_line]


static func category_icon_path(cat: Category) -> String:
	match cat:
		Category.MARCHAND:
			return "res://assets/cards/icon_marchand_white.png"
		Category.TRAVEL:
			return "res://assets/cards/icon_travel_white.png"
		Category.COMBAT:
			return "res://assets/cards/icon_combat_white.png"
		Category.UPGRADE:
			return "res://assets/cards/icon_upgrade_white.png"
		Category.TRESOR:
			return "res://assets/cards/icon_tresor_white.png"
		Category.MYSTERE:
			return "res://assets/cards/icon_mystere_white.png"
		Category.INTERDICTION:
			return "res://assets/cards/icon_interdiction.png"
		_:
			return "res://assets/cards/icon_mystere_white.png"


func icon_path() -> String:
	return category_icon_path(category)


## Dictionnaire d'item rattachable à un héros (slots).
func to_item_dict() -> Dictionary:
	var effect_text: String = detail
	if not effect_chips.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for chip in effect_chips:
			parts.append(str(chip))
		effect_text = ", ".join(parts)
	return {
		"id": id,
		"name": name,
		"icon_path": portrait_path,
		"effect_text": effect_text,
		"lifetime": item_lifetime,
		"stat_bonuses": item_stat_bonuses.duplicate(true),
	}
