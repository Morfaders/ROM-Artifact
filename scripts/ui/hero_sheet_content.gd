extends RefCounted
class_name HeroSheetContent

## Textes fiche classe / race (miroir web heroSheetContent.ts). Pas de règles inventées.

const _CombatantScript := preload("res://scripts/combat/combatant.gd")

const CLASS_SKILLS_PLACEHOLDER := "Class skills: Coming soon"
const RACIAL_TRAITS_PLACEHOLDER := "Racial traits: Coming soon"
const SKIN_PLACEHOLDER := "Skin: Coming soon"
const GROUP_TAX_PLACEHOLDER := "Group Tax: Coming soon"

## Libellés classe (web CLASSE_LABEL).
const CLASSE_LABEL: Dictionary = {
	"tank": "Tank",
	"mdps": "Melee DPS",
	"rdps": "Ranged DPS",
	"assassin": "Assassin",
	"magicien": "Mage",
	"support": "Support",
}

## Fiches classe : { nom, title, description }
const CLASS_SHEETS: Dictionary = {
	"tank": {
		"nom": "Tank",
		"title": "Bulwark of the line",
		"description":
		"The tank holds the front rank and draws enemy attention. They protect their companions by absorbing blows. Detailed skills will arrive later.",
	},
	"mdps": {
		"nom": "Melee DPS",
		"title": "Blade in close combat",
		"description":
		"Melee DPS strike up close, where the fight is densest. They look for openings to wound quickly. Detailed skills will arrive later.",
	},
	"rdps": {
		"nom": "Ranged DPS",
		"title": "Fire from the rear",
		"description":
		"Ranged DPS harass the enemy from a safer position. They support the line without exposing themselves at the front. Detailed skills will arrive later.",
	},
	"assassin": {
		"nom": "Assassin",
		"title": "Strike from the shadows",
		"description":
		"The assassin targets isolated foes and weak points. They favor surprise and precision. Detailed skills will arrive later.",
	},
	"magicien": {
		"nom": "Mage",
		"title": "Master of the arcane arts",
		"description":
		"The mage channels magic to strike or support from a distance. Their place is behind the line, away from close combat. Detailed skills will arrive later.",
	},
	"support": {
		"nom": "Support",
		"title": "Support of the cohort",
		"description":
		"Support heals, strengthens, and coordinates allies. They keep the company standing over time. Detailed skills will arrive later.",
	},
}

## Fiches race : { nom, title, description }
const RACE_SHEETS: Dictionary = {
	"humain": {
		"nom": "Human",
		"title": "Child of Rome",
		"description":
		"Humans adapt to almost any situation. Versatile, they form the heart of the cohorts. Detailed racial traits will arrive later.",
	},
	"nain": {
		"nom": "Dwarf",
		"title": "Child of the mountain",
		"description":
		"Dwarves are sturdy and enduring. They excel at holding the line and working metal. Detailed racial traits will arrive later.",
	},
	"démon": {
		"nom": "Demon",
		"title": "Blood of the abyss",
		"description":
		"Demons carry a dark and fearsome nature. Their presence unsettles as much as it impresses. Detailed racial traits will arrive later.",
	},
	"elfe": {
		"nom": "Elf",
		"title": "Heir of the ancient woods",
		"description":
		"Elves combine grace with keen perception. They favor precision and distance. Detailed racial traits will arrive later.",
	},
	"gobelin": {
		"nom": "Goblin",
		"title": "Cunning of the undercity",
		"description":
		"Goblins are small, clever, and opportunistic. They make up for their stature with ingenuity. Detailed racial traits will arrive later.",
	},
}

## Fichier icône race sous assets/icons/races/ (web : démon → demon.png).
const RACE_ICON_FILES: Dictionary = {
	"humain": "humain.png",
	"nain": "nain.png",
	"démon": "demon.png",
	"elfe": "elfe.png",
	"gobelin": "gobelin.png",
}

## Fichier icône classe sous assets/icons/classes/ (magicien → mage.png).
const CLASS_ICON_FILES: Dictionary = {
	"tank": "tank.png",
	"mdps": "mdps.png",
	"rdps": "rdps.png",
	"assassin": "assassin.png",
	"magicien": "mage.png",
	"support": "support.png",
}

## Couleurs de départ créées par RM-140 (aucune n'existait), ajustables par Anthony.
const CLASS_COLORS: Dictionary = {
	"tank": Color(0.30, 0.55, 0.85, 1.0), ## bleu acier
	"mdps": Color(0.88, 0.47, 0.20, 1.0), ## orange (Fighter)
	"rdps": Color(0.92, 0.77, 0.25, 1.0), ## jaune
	"assassin": Color(0.65, 0.38, 0.85, 1.0), ## violet / mauve
	"magicien": Color(0.25, 0.75, 0.85, 1.0), ## cyan
	"support": Color(0.45, 0.82, 0.55, 1.0), ## vert clair
}


static func class_color(classe: String) -> Color:
	var key: String = _CombatantScript.normalize_class(classe)
	if CLASS_COLORS.has(key):
		return CLASS_COLORS[key] as Color
	return Color(0.6, 0.6, 0.62, 1.0)


static func class_sheet(classe: String) -> Dictionary:
	if classe == "" or not CLASS_SHEETS.has(classe):
		return {}
	return CLASS_SHEETS[classe] as Dictionary


static func race_sheet(race: String) -> Dictionary:
	if race == "" or not RACE_SHEETS.has(race):
		return {}
	return RACE_SHEETS[race] as Dictionary


static func classe_label(classe: String) -> String:
	if classe == "":
		return ""
	return str(CLASSE_LABEL.get(classe, classe))


static func race_icon_path(race: String) -> String:
	var file: String = str(RACE_ICON_FILES.get(race, ""))
	if file == "":
		return ""
	return "res://assets/icons/races/%s" % file


static func class_icon_path(classe: String) -> String:
	var file: String = str(CLASS_ICON_FILES.get(classe, ""))
	if file == "":
		return ""
	return "res://assets/icons/classes/%s" % file
