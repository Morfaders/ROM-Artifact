class_name GuardianBonuses
extends RefCounted

## Catalogue des gardiens d'Église (bonus/malus sur le héros qui porte l'item).
## Application : uniquement à la résolution de l'action verte (étape 2 du tour) ;
## choix unique et définitif en début de partie. Voir docs/REGLES_PROPOSITIONS.md § Gardiens.

const ID_CHOUETTE := "chouette"
const ID_FEE := "fee"
const ID_CAILLOU := "caillou"
const ITEM_ID_PREFIX := "guardian_"

## Carte d'action de groupe → id gardien.
const CARD_TO_GUARDIAN: Dictionary = {
	"veillee": ID_CHOUETTE,
	"priere_collective": ID_FEE,
	"marche_forcee": ID_CAILLOU,
}

const PORTRAIT_PATH_BY_ID: Dictionary = {
	ID_FEE: "res://assets/cards/logo_assistant_fee.png",
	ID_CAILLOU: "res://assets/cards/logo_assistant_caillou.png",
	ID_CHOUETTE: "res://assets/cards/logo_assistant_peluche.png",
}

## Nom d'item / affichage long (fiche, slots) — distinct du nom court breakdown.
const ITEM_NAME_BY_ID: Dictionary = {
	ID_FEE: "Fairy",
	ID_CAILLOU: "Magic Stone",
	ID_CHOUETTE: "Owl",
}

const _ENTRIES: Dictionary = {
	ID_CHOUETTE: {
		"name": "Owl",
		"bonuses": {"charisme": 10},
		"nourriture": -1,
		"label": "Charisma +10 · Food -1",
	},
	ID_FEE: {
		"name": "Fairy",
		"bonuses": {"intelligence": 10, "magie": 5},
		"label": "Intelligence +10 · Magic +5",
	},
	ID_CAILLOU: {
		"name": "Magic Stone",
		"bonuses": {"intelligence": -1},
		"croyance": 10,
		"label": "Intelligence -1 · Belief +10",
	},
}


static func is_valid(id: String) -> bool:
	return id != "" and _ENTRIES.has(id)


static func normalize(id: String) -> String:
	if is_valid(id):
		return id
	return ""


static func guardian_id_for_card(card_id: String) -> String:
	return str(CARD_TO_GUARDIAN.get(card_id, ""))


static func display_name(id: String) -> String:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return ""
	return str((entry as Dictionary).get("name", ""))


## Texte compact pour le panneau (GuardianBonusLabel).
static func bonus_label(id: String) -> String:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return ""
	return str((entry as Dictionary).get("label", ""))


## Segments du libellé pour couleur par élément : [{ "text", "amount" }, ...].
static func bonus_parts(id: String) -> Array:
	var parts: Array = []
	match id:
		ID_CHOUETTE:
			parts.append({"text": "Charisma +10", "amount": 10})
			parts.append({"text": "Food -1", "amount": -1})
		ID_FEE:
			parts.append({"text": "Intelligence +10", "amount": 10})
			parts.append({"text": "Magic +5", "amount": 5})
		ID_CAILLOU:
			parts.append({"text": "Intelligence -1", "amount": -1})
			parts.append({"text": "Belief +10", "amount": 10})
		_:
			pass
	return parts


## Bonus de Croyance lié au gardien (0 si aucun) ; dérivé, pas stocké sur le héros.
static func croyance_bonus(id: String) -> int:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return 0
	return int((entry as Dictionary).get("croyance", 0))


## Malus/bonus nourriture du gardien (0 si aucun) ; appliqué après la formule dérivée.
static func food_bonus(id: String) -> int:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return 0
	return int((entry as Dictionary).get("nourriture", 0))


## Bonus par clé de stat primaire (valeurs entières, peuvent être négatives).
static func primary_bonuses(id: String) -> Dictionary:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return {}
	var raw: Variant = (entry as Dictionary).get("bonuses", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return (raw as Dictionary).duplicate()


## True si au moins un malus de stat primaire (historique ; préférer bonus_parts pour la couleur).
static func is_penalty(id: String) -> bool:
	var bonuses: Dictionary = primary_bonuses(id)
	for key in bonuses.keys():
		if float(bonuses[key]) < 0.0:
			return true
	return false


static func item_id_for(gid: String) -> String:
	var id: String = normalize(gid)
	if id == "":
		return ""
	return ITEM_ID_PREFIX + id


static func gid_from_item_id(item_id: String) -> String:
	if not str(item_id).begins_with(ITEM_ID_PREFIX):
		return ""
	return normalize(str(item_id).substr(ITEM_ID_PREFIX.length()))


static func portrait_path(gid: String) -> String:
	return str(PORTRAIT_PATH_BY_ID.get(normalize(gid), ""))


static func item_display_name(gid: String) -> String:
	var id: String = normalize(gid)
	if id == "":
		return ""
	return str(ITEM_NAME_BY_ID.get(id, display_name(id)))


## Dict d'item persistant (schéma sauvegarde strict) pour le gardien choisi.
static func make_item_dict(gid: String) -> Dictionary:
	var id: String = normalize(gid)
	if id == "":
		return {}
	var bonuses: Dictionary = primary_bonuses(id)
	var croyance: int = croyance_bonus(id)
	if croyance != 0:
		bonuses["croyance"] = croyance
	return {
		"id": item_id_for(id),
		"name": item_display_name(id),
		"icon_path": portrait_path(id),
		"effect_text": bonus_label(id),
		"lifetime": "persistent",
		"stat_bonuses": bonuses,
	}
