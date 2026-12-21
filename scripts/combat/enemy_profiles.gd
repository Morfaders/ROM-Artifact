class_name EnemyProfiles
extends RefCounted

## Profils d'ennemis de départ — ajustables par Anthony (RM-137).
## PV max = 3 × vitalité (HeroStats.hp_max_from_vitalite), comme les héros.
## Initiative / aggro dérivées comme HeroStats :
##   initiative = floor(vitalite + dexterite)
##   aggro = somme(6 primaires) × AGGRO_CLASS_MULTIPLIER[classe]

const _CombatantScript := preload("res://scripts/combat/combatant.gd")
const _HeroStatsScript := preload("res://scripts/stats/hero_stats.gd")
const _GuardianCardsScript := preload("res://scripts/cards/guardian_cards.gd")

## Profils de départ (ajustables par Anthony).
const PROFILES: Dictionary = {
	"hibou": {
		"name": "Owl",
		"classe": "assassin",
		"vitalite": 20.0,
		"force": 10.0,
		"dexterite": 40.0,
		"intelligence": 20.0,
		"magie": 10.0,
		"charisme": 20.0,
		"armure": 0.0,
		"bouclier": 0.0,
		## Texture provisoire (carte combat) — recadrage haut/centre côté UI.
		"portrait_path": "res://assets/cards/combat_fee_hibou.png",
	},
	"caillou": {
		"name": "Magic Stone",
		"classe": "tank",
		"vitalite": 30.0,
		"force": 0.0,
		"dexterite": 0.0,
		"intelligence": 0.0,
		"magie": 60.0,
		"charisme": 0.0,
		"armure": 0.0,
		"bouclier": 0.0,
		## Désarmé permanent : aggro tank intacte, pas d'attaque.
		## Statique : ne peut pas fuir.
		"effects": ["desarme", "statique"],
		## Texture combat (carte 2:3) — recadrage haut/centre côté UI.
		"portrait_path": "res://assets/cards/combat_caillou.png",
	},
	## Fée ennemi : PV = 3 × 10 = 30 (fragile), dégâts = magie 10 (sous les 30 PV
	## de la Doublure : pas de one-shot), dextérité 51 → initiative 61 et esquive,
	## force 5 / intelligence 10 / charisme 40 = somme primaires 126 (non utilisés
	## au combat), armure/bouclier 0. Équilibrage délégué par Anthony, ajustable.
	"fee": {
		"name": "Fairy",
		"classe": "mage",
		"vitalite": 10.0,
		"force": 5.0,
		"dexterite": 51.0,
		"intelligence": 10.0,
		"magie": 10.0,
		"charisme": 40.0,
		"armure": 0.0,
		"bouclier": 0.0,
		"portrait_path": "res://assets/cards/combat_fee.png",
	},
	## Squelette de l'Escalier (C00020) — profil cohérent proposé (ajustable par Anthony) :
	## combattant mêlée (mdps) solo début de parcours, os fragiles mais frappe physique franche,
	## PV = 3 × 54 = 162 (3× l'ancienne vitalité 18 / 54 PV), initiative = 74,
	## armure légère 5 (cotte rouillée / cage thoracique), bouclier 0.
	## Portrait dédié 768×1152 (distinct de l'illustration de carte C00020).
	"squelette": {
		"name": "Skeleton",
		"classe": "mdps",
		"vitalite": 54.0,
		"force": 22.0,
		"dexterite": 20.0,
		"intelligence": 5.0,
		"magie": 5.0,
		"charisme": 0.0,
		"armure": 5.0,
		"bouclier": 0.0,
		## Statique : ne peut pas fuir.
		"effects": ["statique"],
		"portrait_path": "res://assets/portraits/squelette.png",
	},
}


static func profile(id: String) -> Dictionary:
	var key: String = str(id).strip_edges().to_lower()
	if not PROFILES.has(key):
		return {}
	return (PROFILES[key] as Dictionary).duplicate(true)


static func _derived_initiative(p: Dictionary) -> float:
	return float(floor(float(p.get("vitalite", 0.0)) + float(p.get("dexterite", 0.0))))


static func _derived_aggro(p: Dictionary, classe: String) -> float:
	var sum_primary: float = 0.0
	for key in _HeroStatsScript.PRIMARY_KEYS:
		sum_primary += float(p.get(key, 0.0))
	var mult: float = float(_HeroStatsScript.AGGRO_CLASS_MULTIPLIER.get(classe, 1.0))
	return sum_primary * mult


static func make_combatant(id: String, instance_id: String = "") -> Combatant:
	var p: Dictionary = profile(id)
	if p.is_empty():
		return null
	var classe: String = _CombatantScript.normalize_class(str(p.get("classe", "")))
	var max_hp: int = _HeroStatsScript.hp_max_from_vitalite(float(p.get("vitalite", 0.0)))
	var cid: String = instance_id.strip_edges()
	if cid == "":
		cid = "enemy_%s" % str(id).strip_edges().to_lower()
	var c: Combatant = _CombatantScript.create(
		cid,
		str(p.get("name", id)),
		_CombatantScript.TEAM_ENEMY,
		classe,
		max_hp,
		max_hp,
		_derived_initiative(p),
		_derived_aggro(p, classe)
	)
	c.set_combat_stats(
		float(p.get("force", 0.0)),
		float(p.get("magie", 0.0)),
		float(p.get("dexterite", 0.0)),
		float(p.get("armure", 0.0)),
		float(p.get("bouclier", 0.0))
	)
	c.portrait_path = str(p.get("portrait_path", ""))
	var raw_effects: Variant = p.get("effects", [])
	if raw_effects is Array:
		for effect_id in raw_effects as Array:
			c.add_effect(str(effect_id))
	return c


## Ennemis selon la carte combat (gardiens, ou squelette Escalier C00020).
static func enemies_for_combat_card(card_id: String) -> Array:
	match str(card_id):
		_GuardianCardsScript.COMBAT_CARD_ID_FEE:
			return [
				make_combatant("hibou", "enemy_hibou"),
				make_combatant("caillou", "enemy_caillou"),
			]
		_GuardianCardsScript.COMBAT_CARD_ID_CAILLOU:
			return [
				make_combatant("hibou", "enemy_hibou"),
				make_combatant("fee", "enemy_fee"),
			]
		_GuardianCardsScript.COMBAT_CARD_ID_CHOUETTE:
			return [
				make_combatant("caillou", "enemy_caillou"),
				make_combatant("fee", "enemy_fee"),
			]
		"C00020":
			return [
				make_combatant("squelette", "enemy_squelette"),
			]
		_:
			return []


## Ennemis du combat « L'Ombre du ciel » (carte Fée) — enveloppe historique.
static func ombre_du_ciel_enemies() -> Array:
	return enemies_for_combat_card(_GuardianCardsScript.COMBAT_CARD_ID_FEE)
