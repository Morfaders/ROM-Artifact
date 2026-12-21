class_name HeroStats
extends RefCounted

## Logique des stats reprise du web (characterStats / characterStatsCompute / combatStats).
## Fonctions static uniquement — pas d'autoload.

const TEMP_BASE_ARMOR := 0
const TEMP_BASE_SHIELD := 0
const STAR_STAT_MULTIPLIER := 1.2
const TEMP_RELATION_MIN := -100
const TEMP_RELATION_MAX := 100
const TEMP_RELATION_OWN_RACE := 50
const VALIDATED_DEMON_ELFES_RELATION := -100

## Factions web ids 1..4 (hors TEST_Bandits).
const TEST_FACTION_NOMS: Array[String] = [
	"TEST_Elves",
	"TEST_Goblins",
	"TEST_Demons",
	"TEST_Humans",
]

const PRIMARY_KEYS: Array[String] = [
	"vitalite",
	"force",
	"dexterite",
	"intelligence",
	"magie",
	"charisme",
]

const CLASS_BASE_STATS: Dictionary = {
	"tank": {
		"vitalite": 40,
		"force": 20,
		"dexterite": 20,
		"intelligence": 20,
		"magie": 0,
		"charisme": 30,
	},
	"mdps": {
		"vitalite": 30,
		"force": 30,
		"dexterite": 30,
		"intelligence": 20,
		"magie": 0,
		"charisme": 10,
	},
	"rdps": {
		"vitalite": 10,
		"force": 40,
		"dexterite": 40,
		"intelligence": 20,
		"magie": 0,
		"charisme": 10,
	},
	"assassin": {
		"vitalite": 10,
		"force": 20,
		"dexterite": 40,
		"intelligence": 20,
		"magie": 10,
		"charisme": 10,
	},
	"magicien": {
		"vitalite": 10,
		"force": 10,
		"dexterite": 10,
		"intelligence": 30,
		"magie": 50,
		"charisme": 10,
	},
	"support": {
		"vitalite": 10,
		"force": 10,
		"dexterite": 10,
		"intelligence": 40,
		"magie": 10,
		"charisme": 50,
	},
}

const RARITY_LEVEL_MULTIPLIER: Dictionary = {
	"gris": 1.07,
	"vert": 1.08,
	"bleu": 1.09,
	"mauve": 1.10,
	"or": 1.11,
	"blanc": 1.12,
}

const AGGRO_CLASS_MULTIPLIER: Dictionary = {
	"tank": 5.0,
	"mdps": 2.0,
	"rdps": 1.0,
	"assassin": 0.5,
	"magicien": 1.0,
	"support": 1.0,
}

## Production de base (TEMP_ car dépend des futurs traits) ; web TEMP_FOOD_PROD_PER_HOUR.
const TEMP_FOOD_PROD_PER_HOUR_BASE := 0
## Consommation = ceil((Vitalité + Armure + Bouclier) / 10) (arrondi au chiffre supérieur) ;
## cargo de base = floor(somme × 1,2) (Proposition 2 validée Anthony 12/12/2026).

## Famine (malus temporaire) : -5 % par stack sur les 6 primaires, max 10 (−50 %).
## Initiative, aggro, nourriture et cargo sont recalculés sur les primaires EFFECTIVES
## (après Famine et après bonus gardien). Armure, bouclier et hp_max restent indépendants
## (hp_max = 3 × vitalité de croissance, avant Famine/gardien).
const FAMINE_MAX_STACKS := 10
const FAMINE_PENALTY_PER_STACK := 0.05

## Plats de race TEMP (web config/characters.ts).
const TEMP_RACE_PLATS: Dictionary = {
	"humain": {
		"vitalite": 0,
		"force": 0,
		"dexterite": 0,
		"intelligence": 0,
		"magie": 0,
		"charisme": 0,
	},
	"nain": {
		"vitalite": 2,
		"force": 2,
		"dexterite": 0,
		"intelligence": 0,
		"magie": 0,
		"charisme": 0,
	},
	"démon": {
		"vitalite": 0,
		"force": 1,
		"dexterite": 0,
		"intelligence": 0,
		"magie": 2,
		"charisme": 0,
	},
	"elfe": {
		"vitalite": 0,
		"force": 0,
		"dexterite": 2,
		"intelligence": 1,
		"magie": 0,
		"charisme": 0,
	},
	"gobelin": {
		"vitalite": 0,
		"force": 1,
		"dexterite": 1,
		"intelligence": 0,
		"magie": 0,
		"charisme": 0,
	},
}


static func zero_primary() -> Dictionary:
	return {
		"vitalite": 0.0,
		"force": 0.0,
		"dexterite": 0.0,
		"intelligence": 0.0,
		"magie": 0.0,
		"charisme": 0.0,
	}


static func race_plat_for(race: String) -> Dictionary:
	if TEMP_RACE_PLATS.has(race):
		return (TEMP_RACE_PLATS[race] as Dictionary).duplicate()
	return (TEMP_RACE_PLATS["humain"] as Dictionary).duplicate()


static func add_primary(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for key in PRIMARY_KEYS:
		out[key] = float(a.get(key, 0)) + float(b.get(key, 0))
	return out


static func scale_primary(s: Dictionary, factor: float) -> Dictionary:
	var out := {}
	for key in PRIMARY_KEYS:
		out[key] = float(s.get(key, 0)) * factor
	return out


static func compute_base_effective(classe: String, race: String) -> Dictionary:
	var class_base: Dictionary = CLASS_BASE_STATS.get(classe, CLASS_BASE_STATS["mdps"]) as Dictionary
	## Plats rareté / héros = 0.
	return add_primary(class_base, race_plat_for(race))


## PV max = 3 × vitalité (croissance : base + race, niveau/rareté, étoiles).
static func hp_max_from_vitalite(vitalite: float) -> int:
	return maxi(1, floor_mul_safe(vitalite, 3.0))


static func clamp_relation_value(value: Variant) -> int:
	## trunc vers 0 comme Math.trunc JS, puis borne −100..100.
	var n: int = 0
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		n = int(float(value))
	return clampi(n, TEMP_RELATION_MIN, TEMP_RELATION_MAX)


static func own_faction_nom_for_race(race: String) -> String:
	match race:
		"humain":
			return "TEST_Humans"
		"elfe":
			return "TEST_Elves"
		"gobelin":
			return "TEST_Goblins"
		"démon":
			return "TEST_Demons"
		_:
			return ""


static func base_relation_for_race_faction(race: String, faction_nom: String) -> int:
	if race == "démon" and faction_nom == "TEST_Elves":
		return VALIDATED_DEMON_ELFES_RELATION
	var own: String = own_faction_nom_for_race(race)
	if own != "" and own == faction_nom:
		return TEMP_RELATION_OWN_RACE
	return 0


static func starting_relations_for_race(race: String) -> Array:
	var out: Array = []
	for nom in TEST_FACTION_NOMS:
		out.append({
			"nom": nom,
			"value": clamp_relation_value(base_relation_for_race_faction(race, nom)),
		})
	return out


## Facteur de croissance par niveau (rareté ^ (niveau−1)). Identique à compute().
static func rarity_level_factor(rarete: String, niveau: int) -> float:
	var niv: int = maxi(1, niveau)
	var rarity_mult: float = float(RARITY_LEVEL_MULTIPLIER.get(rarete, 1.07))
	return pow(rarity_mult, niv - 1)


## Facteur d'étoiles (STAR_STAT_MULTIPLIER ^ étoiles). Identique à compute().
static func star_growth_factor(etoiles: int) -> float:
	return pow(STAR_STAT_MULTIPLIER, maxi(0, etoiles))


## floor(value × factor) robuste aux erreurs de flottant (ex. 35×1,2 → 42, pas 41).
static func floor_mul_safe(value: float, factor: float) -> int:
	return int(floor(snapped(value * factor, 0.000001)))


## Consommation horaire : ceil((Vitalité + Armure + Bouclier) / 10) (arrondi au chiffre supérieur).
## snapped évite qu’un multiple exact de 10 remonte d’un cran (ex. 30 → 3, pas 4).
static func food_consumption_per_hour(vitalite: float, armure: float, bouclier: float) -> int:
	return int(ceil(snapped((vitalite + armure + bouclier) / 10.0, 0.000001)))


## Cargo de base : floor((Vitalité + Armure + Bouclier) × 1,2).
static func cargo_base_from_stats(vitalite: float, armure: float, bouclier: float) -> int:
	return floor_mul_safe(vitalite + armure + bouclier, 1.2)


## Multiplicateur Famine : 0 → 1.0, 10 → 0.5 ; stacks hors bornes clampés.
static func famine_multiplier(stacks: int) -> float:
	var n: int = clampi(stacks, 0, FAMINE_MAX_STACKS)
	## Soustraction en dixièmes pour éviter 0.8500001 (ex. 3 stacks → 0.85 exact).
	return 1.0 - float(n) * FAMINE_PENALTY_PER_STACK


static func clamp_famine_stacks(stacks: int) -> int:
	return clampi(stacks, 0, FAMINE_MAX_STACKS)


## Retourne { "base": primaires, "effective": primaires+secondaires+hp_max }.
## famine_stacks optionnel : malus −5 %/stack sur les 6 primaires effectives uniquement.
## guardian_bonuses optionnel : bonus plats (ex. gardien) ajoutés APRÈS la Famine.
## food_bonus optionnel : ajustement plat de nourriture APRÈS la formule dérivée.
## Ordre : grown → Famine multiplie les primaires sans gardien → bonus gardien plat
## → maxf(0, …) si une primaire devient négative → dérivées (initiative, aggro,
## nourriture, cargo) depuis ces primaires effectives finales → food_bonus.
## Armure, bouclier, hp_max inchangés par Famine/gardien
## (hp_max dérivé de la vitalité de croissance, avant Famine/gardien).
static func compute(
	classe: String,
	race: String,
	niveau: int,
	rarete: String,
	etoiles: int,
	cargo_bonus: int = 0,
	famine_stacks: int = 0,
	guardian_bonuses: Dictionary = {},
	food_bonus: int = 0
) -> Dictionary:
	var base_effective: Dictionary = compute_base_effective(classe, race)
	var niv: int = maxi(1, niveau)
	var level_factor: float = rarity_level_factor(rarete, niv)
	var stars_factor: float = star_growth_factor(etoiles)
	var grown: Dictionary = scale_primary(
		scale_primary(base_effective, level_factor),
		stars_factor
	)

	var aggro_mult: float = float(AGGRO_CLASS_MULTIPLIER.get(classe, 1.0))
	var armure: int = maxi(0, TEMP_BASE_ARMOR)
	var bouclier: int = maxi(0, TEMP_BASE_SHIELD)
	## Armée → 0 ; kind héros ici.
	var famine_mult: float = famine_multiplier(famine_stacks)
	var effective := {
		"vitalite": float(grown["vitalite"]) * famine_mult,
		"force": float(grown["force"]) * famine_mult,
		"dexterite": float(grown["dexterite"]) * famine_mult,
		"intelligence": float(grown["intelligence"]) * famine_mult,
		"magie": float(grown["magie"]) * famine_mult,
		"charisme": float(grown["charisme"]) * famine_mult,
		"armure": float(armure),
		"bouclier": float(bouclier),
		"hp_max": float(hp_max_from_vitalite(float(grown["vitalite"]))),
	}

	## Bonus gardien : plat, après Famine ; borne à 0 si négatif.
	if not guardian_bonuses.is_empty():
		for key in PRIMARY_KEYS:
			if not guardian_bonuses.has(key):
				continue
			effective[key] = maxf(0.0, float(effective[key]) + float(guardian_bonuses[key]))

	## Dérivées depuis les primaires effectives finales (après Famine + gardien).
	var vitalite_eff: float = float(effective["vitalite"])
	var dexterite_eff: float = float(effective["dexterite"])
	var sum_primary: float = 0.0
	for key in PRIMARY_KEYS:
		sum_primary += float(effective[key])
	var consommation: int = food_consumption_per_hour(vitalite_eff, float(armure), float(bouclier))
	var cargo_base: int = cargo_base_from_stats(vitalite_eff, float(armure), float(bouclier))
	effective["initiative"] = float(floor(vitalite_eff + dexterite_eff))
	## Négatif = consommation nette (production de base − consommation).
	effective["nourriture"] = float(TEMP_FOOD_PROD_PER_HOUR_BASE - consommation)
	## Malus/bonus nourriture gardien (ex. Chouette −1) après la formule dérivée.
	if food_bonus != 0:
		effective["nourriture"] = float(effective["nourriture"]) + float(food_bonus)
	effective["cargo"] = float(cargo_base + cargo_bonus)
	effective["aggro"] = sum_primary * aggro_mult

	return {
		"base": base_effective.duplicate(),
		"effective": effective,
	}
