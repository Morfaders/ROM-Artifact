class_name Combatant
extends RefCounted

## Combattant autonome pour le moteur de combat.
## Ne modifie jamais le Hero source.
## Agilité = dexterite ; Énergie = magie (correspondances retenues RM-137).

const TEAM_ALLY := "ally"
const TEAM_ENEMY := "enemy"
## Effet permanent / temporaire : l'unité ne peut pas attaquer.
const EFFECT_DISARMED := "desarme"
## Effet permanent / temporaire : l'unité ne peut pas fuir.
const EFFECT_STATIC := "statique"

var id: String = ""
var display_name: String = ""
var team: String = TEAM_ALLY
var classe: String = ""
var hp: int = 0
var max_hp: int = 0
var initiative: float = 0.0
var aggro: float = 0.0
var force: float = 0.0
var magie: float = 0.0
var dexterite: float = 0.0
var armure: float = 0.0
var bouclier: float = 0.0
## Chemin texture portrait (héros ou profil ennemi) — pour l'UI de combat.
var portrait_path: String = ""
## Bouclier flat : une seule consommation par round (reset par CombatEngine).
var shield_used_this_round: bool = false
var stunned: bool = false
var fled: bool = false
var source: Variant = null
## Identifiants d'effets spéciaux de combat (sans doublon).
var effects: Array[String] = []
## Affilié temporaire (bord mauve) recopié depuis le Hero source.
var affilie: bool = false


## Agilité (esquive) — alias de dexterite.
func agilite() -> float:
	return dexterite


## Énergie (dégâts magicien) — alias de magie.
func energie() -> float:
	return magie


static func normalize_class(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower()
	match key:
		"fighter":
			return "mdps"
		"mage":
			return "magicien"
		"r dps", "r_dps":
			return "rdps"
		_:
			return key


static func create(
	p_id: String,
	p_name: String,
	p_team: String,
	p_classe: String,
	p_hp: int,
	p_max_hp: int,
	p_initiative: float,
	p_aggro: float
) -> Combatant:
	var c := Combatant.new()
	c.id = p_id
	c.display_name = p_name
	c.team = p_team
	c.classe = normalize_class(p_classe)
	c.hp = p_hp
	c.max_hp = p_max_hp
	c.initiative = p_initiative
	c.aggro = p_aggro
	return c


## Chaînable : affecte les stats de combat et renvoie self.
func set_combat_stats(
	p_force: float,
	p_magie: float,
	p_dexterite: float,
	p_armure: float,
	p_bouclier: float
) -> Combatant:
	force = p_force
	magie = p_magie
	dexterite = p_dexterite
	armure = p_armure
	bouclier = p_bouclier
	return self


static func from_hero(hero: Variant, p_team: String) -> Combatant:
	var c := Combatant.new()
	c.team = p_team
	if hero == null:
		return c
	c.id = str(hero.id)
	c.display_name = str(hero.name)
	c.classe = normalize_class(str(hero.classe))
	c.hp = int(hero.hp)
	c.max_hp = int(hero.max_hp)
	var stats: Dictionary = hero.stats as Dictionary if hero.stats is Dictionary else {}
	c.initiative = float(stats.get("initiative", 0.0))
	c.aggro = float(stats.get("aggro", 0.0))
	c.force = float(stats.get("force", 0.0))
	c.magie = float(stats.get("magie", 0.0))
	c.dexterite = float(stats.get("dexterite", 0.0))
	c.armure = float(stats.get("armure", 0.0))
	c.bouclier = float(stats.get("bouclier", 0.0))
	c.portrait_path = str(hero.portrait_path)
	c.source = hero
	var aff_raw: Variant = hero.get("affilie")
	if aff_raw != null:
		c.affilie = bool(aff_raw)
	return c


func is_alive() -> bool:
	return hp > 0


func is_active() -> bool:
	return is_alive() and not fled


func can_act() -> bool:
	return is_active() and not stunned


func has_effect(effect_id: String) -> bool:
	return effects.has(effect_id)


func add_effect(effect_id: String) -> void:
	var eid: String = str(effect_id).strip_edges()
	if eid == "" or effects.has(eid):
		return
	effects.append(eid)


func remove_effect(effect_id: String) -> void:
	var eid: String = str(effect_id).strip_edges()
	var idx: int = effects.find(eid)
	if idx >= 0:
		effects.remove_at(idx)


## Faux si l'unité a l'effet « desarme » (ne bloque pas la fuite ni can_act).
func can_attack() -> bool:
	return not has_effect(EFFECT_DISARMED)


static func flee_threshold_percent(classe: String) -> int:
	var key: String = normalize_class(classe)
	match key:
		"tank":
			return 20
		"mdps":
			return 30
		_:
			return 40


func flee_threshold_hp() -> float:
	return float(max_hp) * float(flee_threshold_percent(classe)) / 100.0


func is_below_flee_threshold() -> bool:
	## Strict en arithmétique entière : hp * 100 < max_hp * pct
	## (équivalent à hp < max_hp * pct/100). Ex. max_hp 100 tank : fuit à 19, pas 20.
	var pct: int = flee_threshold_percent(classe)
	return hp * 100 < max_hp * pct


func can_flee() -> bool:
	## Un combattant étourdi ou sous effet « statique » ne peut jamais fuir.
	return (
		is_active()
		and not stunned
		and not has_effect(EFFECT_STATIC)
		and is_below_flee_threshold()
	)
