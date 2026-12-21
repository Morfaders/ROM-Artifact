extends RefCounted
class_name StatDescriptions

## Descriptions courtes des stats pour la fenêtre de détail au survol.
## Descriptions des 6 stats primaires, de l'Armure, du Bouclier, de l'Aggro, de la Nourriture et du Cargo dictées par Anthony (12/12/2026).

const DESCRIPTIONS: Dictionary = {
	## Primaires : valeurs de base de classe/race, croissance niveau/étoiles (hero_stats.compute).
	"vitalite": "Determines the character's hit points.",
	"force": "Strength influences damage.",
	"dexterite": "Dexterity influences dodge.",
	"intelligence": "Intelligence influences the character's knowledge.",
	"magie": "Magic influences magical damage.",
	"charisme": "Charisma influences discussions.",
	## Secondaires dérivées dans hero_stats.compute.
	"armure": "Armor reduces incoming damage by a percentage.",
	"bouclier": "Shield reduces the first damage taken each turn by a flat value.",
	"aggro": "Aggro increases the chance of being targeted.",
	"initiative": "Action order: Vitality + Dexterity.",
	"nourriture": "Food balance per turn (4 hours).",
	"cargo": "The hero's food-carrying capacity.",
}


static func for_key(key: String) -> String:
	return str(DESCRIPTIONS.get(key, "Hero statistic."))
