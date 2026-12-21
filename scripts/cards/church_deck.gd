class_name ChurchDeck
extends RefCounted

const CardDataScript := preload("res://scripts/cards/card_data.gd")

## Textes descriptifs panneau (source unique pour tous les lieux).
const REPAS_DETAILED := "a hot meal to recover strength"
const GOURDE_DETAILED := "a flask lying around in the church"
## Gardiens (Anthony [t1983u] ; orthographe corrigée, ton et humour gardés).
const FEE_DETAILED := (
	"Elegant, magical, and smart. The perfect guardian.\n"
	+ "Forget that bloodthirsty stuffed monster."
)
const CAILLOU_DETAILED := (
	"O seems like a rock, magical?\n"
	+ "I may lose brain cell by thinking it is."
)
const CHOUETTE_DETAILED := (
	"Hoot Hoot! (Wisdom, concise)\n"
	+ "[tap, tap] (and food!)"
)


static func build_example_hand() -> Array:
	var cards: Array = []
	var priere = CardDataScript.new(
		"priere_collective",
		"Collective Prayer",
		CardDataScript.CardType.GROUP_ACTION,
		"The group prays together.",
		"Heals +15 HP to each hero in the active group (capped at maximum).",
		0,
		"heal_group_15",
		"Use",
		CardDataScript.Category.UPGRADE
	)
	priere.portrait_path = "res://assets/cards/logo_assistant_fee.png"
	priere.show_plus_badge = true
	priere.guardian_name = "Fairy"
	priere.detailed_description = FEE_DETAILED
	priere.set_action_kind(CardDataScript.ActionKind.GARDIEN)
	cards.append(priere)
	var marche = CardDataScript.new(
		"marche_forcee",
		"Forced March",
		CardDataScript.CardType.GROUP_ACTION,
		"A steady pace to recover strength.",
		"Restores +20 Stamina to each hero in the active group (capped).",
		0,
		"stamina_group_20",
		"Use",
		CardDataScript.Category.TRAVEL
	)
	marche.portrait_path = "res://assets/cards/logo_assistant_caillou.png"
	marche.show_plus_badge = true
	marche.guardian_name = "Magic Stone"
	marche.detailed_description = CAILLOU_DETAILED
	marche.set_action_kind(CardDataScript.ActionKind.GARDIEN)
	cards.append(marche)
	var veillee = CardDataScript.new(
		"veillee",
		"Vigil",
		CardDataScript.CardType.GROUP_ACTION,
		"A vigil to strengthen the leader's faith.",
		"+10 Faith to the leader of the active group (capped at 100).",
		0,
		"croyance_leader_10",
		"Use",
		CardDataScript.Category.MYSTERE
	)
	veillee.portrait_path = "res://assets/cards/logo_assistant_peluche.png"
	veillee.show_plus_badge = true
	veillee.guardian_name = "Owl"
	veillee.detailed_description = CHOUETTE_DETAILED
	veillee.set_action_kind(CardDataScript.ActionKind.GARDIEN)
	cards.append(veillee)
	cards.append(make_repas())
	cards.append(make_gourde())
	return cards


## Repas / Gourde : une seule fabrique pour Église et autres lieux.
static func make_repas() -> CardData:
	var repas: CardData = CardDataScript.new(
		"repas",
		"Meal",
		CardDataScript.CardType.BONUS,
		"a hot meal to recover strength",
		"",
		0,
		"repas_heal_stamina_10pct",
		"Activate",
		CardDataScript.Category.UPGRADE
	)
	repas.portrait_path = "res://assets/cards/bonus_repas.png"
	repas.show_plus_badge = false
	repas.detailed_description = REPAS_DETAILED
	repas.needs_target = true
	repas.max_targets = 1
	var repas_chips: Array[String] = ["100% ♥ HP", "100% Stamina"]
	repas.effect_chips = repas_chips
	## Consommable : effet immédiat, pas d'item sur le héros (Category.UPGRADE conservée).
	repas.grants_item = false
	repas.is_consumable = true
	repas.item_stat_bonuses = {}
	return repas


static func make_gourde() -> CardData:
	var gourde: CardData = CardDataScript.new(
		"gourde",
		"Flask",
		CardDataScript.CardType.BONUS,
		"a flask lying around in the church",
		"",
		0,
		"gourde_cargo_10",
		"Activate",
		CardDataScript.Category.TRESOR
	)
	gourde.portrait_path = "res://assets/cards/bonus_gourde.png"
	gourde.show_plus_badge = false
	gourde.detailed_description = GOURDE_DETAILED
	gourde.needs_target = true
	gourde.max_targets = 1
	var gourde_chips: Array[String] = ["+10 Cargo"]
	gourde.effect_chips = gourde_chips
	gourde.grants_item = true
	gourde.item_lifetime = "persistent"
	gourde.item_stat_bonuses = {"cargo": 10}
	return gourde
