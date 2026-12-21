extends Node

const HeroStatsLib := preload("res://scripts/stats/hero_stats.gd")
const HeroPersonalitiesLib := preload("res://scripts/stats/hero_personalities.gd")
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")
const CardDataScript := preload("res://scripts/cards/card_data.gd")
const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")
const TurnActionCatalogScript := preload("res://scripts/cards/turn_action_catalog.gd")
const GuardianCardsScript := preload("res://scripts/cards/guardian_cards.gd")
const GroupFoodDisplayScript := preload("res://scripts/ui/group_food_display.gd")
const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const CombatantScript := preload("res://scripts/combat/combatant.gd")
const EnemyProfilesScript := preload("res://scripts/combat/enemy_profiles.gd")
const SaveSerializerLib := preload("res://scripts/autoload/game_state/save_serializer.gd")
const SaveParserLib := preload("res://scripts/autoload/game_state/save_parser.gd")

## DOCKS reste à 3 pour les sauvegardes existantes ; SOUTERRAINS = 4.
## Parcours réel : STEP_ORDER (Souterrains entre Salle d'eau et Docks).
enum Step { CHURCH, STAIRWAY, WATER_CHAMBER, DOCKS, SOUTERRAINS }

## Ordre de parcours des lieux (indépendant des valeurs entières de l'enum).
const STEP_ORDER: Array[int] = [
	int(Step.CHURCH),
	int(Step.STAIRWAY),
	int(Step.WATER_CHAMBER),
	int(Step.SOUTERRAINS),
	int(Step.DOCKS),
]

const SAVE_VERSION := 1
## Ids de cartes Escalier / questions (Page decks).
const CARD_ID_FOUILLE_NICHES := "fouille_niches"
const CARD_ID_QUESTION_MISSION := "B00010"
const CARD_ID_QUESTION_NAT := "B00011"
const CARD_ID_STAIRWAY_COMBAT := "C00020"
const CARD_ID_STAIRWAY_FLEE := "C00021"
const ITEM_ID_SKELETON_RING := "skeleton_ring"
const SKELETON_VICTORY_GOLD := 15
const STAIRWAY_SHINY_GOLD := 10
const CARD_ID_WATER_NAT_BASSIN := "B00012"
const CARD_ID_SOUTERRAINS_SNACK := "B00018"
const CARD_ID_TRAVEL_DOCKS := "C00027"
const CARD_ID_END_NIGHT := "C00030"
const CARD_ID_WATER_WAIT := "water_wait"
const NAT_RELATION_MIN := -100
const NAT_RELATION_MAX := 100
const TRAIT_ID_VAMPIRE_OBSERVED := "vampire_observed_prince_nat"
const TRAIT_ID_BLESSURE_GRAVE := "blessure_grave"
const BLESSURE_GRAVE_MALUS_PCT := 5
const MAX_HEROES_PER_GROUP := 5
const ITEM_SLOT_COUNT := 3
const NEW_GROUP_TARGET := -1
## Coût d'endurance à la résolution d'une verte en attente réussie (par membre, % de sa max).
## Gardiens (ActionKind.GARDIEN) : 0 %. Combat : 20 %.
## Voyage (Category.TRAVEL hors gardien, ou DEPLACEMENT) : 10 %. Autres vertes / bonus : 0 %.
const COMBAT_ACTION_STAMINA_COST_PERCENT := 20
const TRAVEL_ACTION_STAMINA_COST_PERCENT := 10
## Comportement web : le chef (slot 0) peut créer un groupe via la ligne vide.
## Anthony a aussi demandé le refus : basculer via allow_new_group_from_leader.
const NEW_GROUP_FROM_LEADER_ALLOWED := true

signal step_changed(step: Step)
signal campaign_restarted
signal groups_changed
signal active_group_changed(index: int)
signal turn_ended(turn: int)
signal card_used(card_id: String)
signal cards_state_changed
signal pending_group_action_changed
signal turn_resolution_step(step_name: String)
## TODO combat : à implémenter quand Anthony donnera les règles.
signal combat_started(info: Dictionary)
signal dilemma_requested(title: String, cards: Array)
signal night_watch_ui_requested
## Cinématique de fin d'Église : chemin vidéo à jouer par l'overlay (fallback si absent).
signal church_end_cinematic_requested(video_path: String)
## Après Wait en Salle d'eau : arrivée du sorcier, Prince à la place du Moine.
signal water_chamber_wizard_arrived
## B00010 / C00025 et B00011 / C00026 : file de dialogue Moine / Vampire.
signal stairway_monk_dialogue_requested(effect_id: String)

## Valeurs provisoires (affichage uniquement, à confirmer).
const TEMP_START_REGION_ID := "start"
const TEMP_START_REGION_NAME := "Starting area"
const TEMP_START_X := 0
const TEMP_START_Y := 0
const TEMP_DOCKS_REGION_ID := "docks"
const TEMP_DOCKS_REGION_NAME := "Docks"
const TEMP_DOCKS_X := 1
const TEMP_DOCKS_Y := 1
const TEMP_PLAYER_HERO_ID := "player_group"
const TEMP_PLAYER_HERO_NAME := "Player Group"
const START_HERO_PORTRAIT := "res://assets/portraits/pretre_vampire.png"
const PRINCE_HERO_ID := "prince"
const PRINCE_HERO_NAME := "The Prince"
const PRINCE_HERO_PORTRAIT := "res://assets/portraits/prince.png"
const DOUBLURE_HERO_ID := "doublure"
const DOUBLURE_HERO_NAME := "Nat"
const DOUBLURE_HERO_PORTRAIT := "res://assets/portraits/doublure.png"
const MONK_HERO_ID := "monk"
const MONK_HERO_NAME := "The Monk"
const MONK_HERO_PORTRAIT := "res://assets/portraits/pretre.png"

class Coordinate:
	var region_id: String
	var x: int
	var y: int

	func _init(p_region_id: String = "", p_x: int = 0, p_y: int = 0) -> void:
		region_id = p_region_id
		x = p_x
		y = p_y


class Region:
	var id: String
	var name: String

	func _init(p_id: String = "", p_name: String = "") -> void:
		id = p_id
		name = p_name


class Hero:
	var id: String
	var name: String
	var coordinate: Coordinate
	var portrait_path: String = ""
	var hp: int = 100
	var max_hp: int = 100
	var stamina: int = 100
	var max_stamina: int = 100
	## 3 emplacements d'items : "" vide, String legacy, ou Dictionary d'item.
	var item_slots: Array = []
	## Classe / race / progression (logique web HeroStats).
	var classe: String = ""
	var race: String = "humain"
	var niveau: int = 1
	var rarete: String = "gris"
	var etoiles: int = 0
	## Stats effectives d'affichage (clés web hors hp_max).
	var stats: Dictionary = {}
	## Primaires de base effective (avant croissance niveau/étoiles).
	var base_stats: Dictionary = {}
	## Loyauté / croyance (−100…100) ; null = absente (affichage Neutre / —).
	var croyance: Variant = null
	## Relations de faction : [{ "nom": String, "value": int|null }, ...]
	var relations: Array = []
	## Stocks personnels (or / gemmes / artefacts) — affichage fiche.
	var gold: int = 0
	var gems: int = 0
	var artifacts: int = 0
	## Traits passifs (affichage fiche) : [{ "id", "name", "icon_path", "description" }, ...]
	var permanent_traits: Array = []
	var temporary_traits: Array = []
	## Bonus de cargo cumulés (ex. carte Gourde) ; remis à 0 au restart de campagne.
	var cargo_bonus: int = 0
	## Stacks de Famine (0…FAMINE_MAX_STACKS) ; malus −5 %/stack sur les 6 primaires.
	## Pas stocké dans temporary_traits — dérivé de ce champ.
	var famine_stacks: int = 0
	## Personnalité (catalogue HeroPersonalities) ; défaut pacifiste.
	var personnalite: String = "pacifiste"
	## 1 action bonus (Repas, Gourde, …) consommée ce tour pour ce héros.
	var bonus_action_used_this_turn: bool = false
	## Affilié temporaire (bord mauve) : présent dans le groupe, hors contrôle joueur.
	var affilie: bool = false

	func _init(
		p_id: String = "",
		p_name: String = "",
		p_coordinate: Coordinate = null,
		p_portrait_path: String = "",
		p_hp: int = 100,
		p_max_hp: int = 100,
		p_stamina: int = 100,
		p_max_stamina: int = 100,
		p_item_slots: Array = []
	) -> void:
		id = p_id
		name = p_name
		coordinate = p_coordinate if p_coordinate != null else Coordinate.new()
		portrait_path = p_portrait_path
		hp = p_hp
		max_hp = p_max_hp
		stamina = p_stamina
		max_stamina = p_max_stamina
		item_slots = _normalize_item_slots(p_item_slots)
		classe = ""
		race = "humain"
		niveau = 1
		rarete = "gris"
		etoiles = 0
		stats = {}
		base_stats = {}
		croyance = null
		relations = []
		gold = 0
		gems = 0
		artifacts = 0
		permanent_traits = []
		temporary_traits = []
		cargo_bonus = 0
		famine_stacks = 0
		personnalite = HeroPersonalitiesLib.DEFAULT_ID
		bonus_action_used_this_turn = false
		affilie = false

	func get_permanent_traits() -> Array:
		return permanent_traits if permanent_traits != null else []

	func get_temporary_traits() -> Array:
		return temporary_traits if temporary_traits != null else []

	## Compat sauvegarde : tableaux absents / null → [].
	func apply_traits_from_save(data: Dictionary) -> void:
		permanent_traits = _normalize_traits_array(data.get("permanent_traits", []))
		temporary_traits = _normalize_traits_array(data.get("temporary_traits", []))

	static func _normalize_traits_array(source: Variant) -> Array:
		var out: Array = []
		if typeof(source) != TYPE_ARRAY:
			return out
		for entry in source as Array:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			## Copie les clés extra (ex. stat_malus_pct) pour que les malus persistent.
			var d: Dictionary = (entry as Dictionary).duplicate(true)
			d["id"] = str(d.get("id", ""))
			d["name"] = str(d.get("name", ""))
			d["icon_path"] = str(d.get("icon_path", ""))
			d["description"] = str(d.get("description", ""))
			out.append(d)
		return out

	func _permanent_stat_malus_pct() -> float:
		var total: float = 0.0
		for entry in get_permanent_traits():
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = entry as Dictionary
			if d.has("stat_malus_pct"):
				total += float(d.get("stat_malus_pct", 0))
			elif str(d.get("id", "")) == TRAIT_ID_BLESSURE_GRAVE:
				total += float(BLESSURE_GRAVE_MALUS_PCT)
		return total

	func _apply_permanent_stat_malus_pct(malus_pct: float, food_bonus: int) -> void:
		if malus_pct <= 0.0 or stats.is_empty():
			return
		var mult: float = maxf(0.0, 1.0 - malus_pct / 100.0)
		for key in HeroStatsLib.PRIMARY_KEYS:
			stats[key] = float(stats.get(key, 0.0)) * mult
		var vitalite_eff: float = float(stats.get("vitalite", 0.0))
		var dexterite_eff: float = float(stats.get("dexterite", 0.0))
		var armure: float = float(stats.get("armure", 0.0))
		var bouclier: float = float(stats.get("bouclier", 0.0))
		var sum_primary: float = 0.0
		for key2 in HeroStatsLib.PRIMARY_KEYS:
			sum_primary += float(stats.get(key2, 0.0))
		var consommation: int = HeroStatsLib.food_consumption_per_hour(
			vitalite_eff, armure, bouclier
		)
		var cargo_base: int = HeroStatsLib.cargo_base_from_stats(vitalite_eff, armure, bouclier)
		stats["initiative"] = float(floor(vitalite_eff + dexterite_eff))
		stats["nourriture"] = (
			float(HeroStatsLib.TEMP_FOOD_PROD_PER_HOUR_BASE - consommation) + float(food_bonus)
		)
		stats["cargo"] = float(cargo_base + cargo_bonus)
		var aggro_mult: float = float(HeroStatsLib.AGGRO_CLASS_MULTIPLIER.get(classe, 1.0))
		stats["aggro"] = sum_primary * aggro_mult

	func set_famine_stacks(value: int) -> void:
		famine_stacks = HeroStatsLib.clamp_famine_stacks(value)

	func recompute_stats() -> void:
		if classe == "":
			stats = {}
			base_stats = {}
			return
		famine_stacks = HeroStatsLib.clamp_famine_stacks(famine_stacks)
		## Bonus plats après Famine : gardien (item guardian_<gid>) + items non-gardiens.
		var primary_bonuses: Dictionary = _primary_bonuses_from_items()
		var food_b: int = GuardianBonusesLib.food_bonus(carried_guardian_id())
		var result: Dictionary = HeroStatsLib.compute(
			classe, race, niveau, rarete, etoiles, cargo_bonus, famine_stacks, primary_bonuses, food_b
		)
		base_stats = (result.get("base", {}) as Dictionary).duplicate()
		var effective: Dictionary = result.get("effective", {}) as Dictionary
		var out := {}
		for key in effective.keys():
			if str(key) == "hp_max":
				continue
			out[key] = effective[key]
		stats = out
		## Malus permanent (blessure grave, −5 % / occurrence) après Famine + gardien.
		_apply_permanent_stat_malus_pct(_permanent_stat_malus_pct(), food_b)
		var new_max: int = int(effective.get("hp_max", 0))
		if new_max > 0 and new_max != max_hp:
			var was_full: bool = hp >= max_hp
			max_hp = new_max
			hp = new_max if was_full else mini(hp, new_max)

	func has_item_in_slot(index: int) -> bool:
		if index < 0 or index >= item_slots.size():
			return false
		var value: Variant = item_slots[index]
		if value == null:
			return false
		if typeof(value) == TYPE_DICTIONARY:
			return not (value as Dictionary).is_empty()
		return str(value) != ""

	## Id gardien porté dans item_slots ("" si aucun) ; source = id d'item guardian_<gid>.
	func carried_guardian_id() -> String:
		for i in range(item_slots.size()):
			var value: Variant = item_slots[i]
			if typeof(value) != TYPE_DICTIONARY:
				continue
			var gid: String = GuardianBonusesLib.gid_from_item_id(
				str((value as Dictionary).get("id", ""))
			)
			if gid != "":
				return gid
		return ""

	func _guardian_primary_bonuses_from_items() -> Dictionary:
		var gid: String = carried_guardian_id()
		if gid == "":
			return {}
		## Valeurs catalogue uniquement (pas de double comptage avec stat_bonuses de l'item).
		return GuardianBonusesLib.primary_bonuses(gid)

	## Bonus de stats primaires des items non-gardiens (ex. Ring +3 magie). Porteur uniquement.
	func _item_primary_bonuses_from_items() -> Dictionary:
		var out: Dictionary = {}
		for i in range(item_slots.size()):
			var value: Variant = item_slots[i]
			if typeof(value) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = value as Dictionary
			var item_id: String = str(d.get("id", ""))
			## Items gardiens : déjà couverts par GuardianBonusesLib.primary_bonuses.
			if GuardianBonusesLib.gid_from_item_id(item_id) != "":
				continue
			var bonuses: Variant = d.get("stat_bonuses", {})
			if typeof(bonuses) != TYPE_DICTIONARY:
				continue
			for key in HeroStatsLib.PRIMARY_KEYS:
				if not (bonuses as Dictionary).has(key):
					continue
				var amount: int = int((bonuses as Dictionary)[key])
				if amount == 0:
					continue
				out[key] = int(out.get(key, 0)) + amount
		return out

	func _primary_bonuses_from_items() -> Dictionary:
		var out: Dictionary = _guardian_primary_bonuses_from_items().duplicate()
		var item_bonuses: Dictionary = _item_primary_bonuses_from_items()
		for key in item_bonuses.keys():
			out[key] = int(out.get(key, 0)) + int(item_bonuses[key])
		return out

	static func _normalize_item_slots(source: Array) -> Array:
		var out: Array = []
		out.resize(ITEM_SLOT_COUNT)
		for i in range(ITEM_SLOT_COUNT):
			if i >= source.size() or source[i] == null:
				out[i] = ""
				continue
			var value: Variant = source[i]
			if typeof(value) == TYPE_DICTIONARY:
				var d: Dictionary = value as Dictionary
				out[i] = d.duplicate(true) if not d.is_empty() else ""
			elif typeof(value) == TYPE_STRING:
				out[i] = value if str(value) != "" else ""
			elif str(value) != "":
				out[i] = value
			else:
				out[i] = ""
		return out


class TroopGroup:
	var id: String
	var name: String
	var coordinate: Coordinate
	var quantity: int

	func _init(
		p_id: String = "", p_name: String = "", p_coordinate: Coordinate = null, p_quantity: int = 0
	) -> void:
		id = p_id
		name = p_name
		coordinate = p_coordinate if p_coordinate != null else Coordinate.new()
		quantity = p_quantity


class PlayerGroup:
	const STATUS_IDLE := "idle"
	const STATUS_MOVING := "moving"
	const STATUS_COMBAT := "combat"

	var id: String
	var name: String
	var coordinate: Coordinate
	var heroes: Array[Hero]
	## Affichage UI uniquement ; priorité combat > déplacement > inactif via get_status().
	var is_moving: bool = false
	var in_combat: bool = false
	## Cartes Église : 1 action de groupe / tour ; bonus suivis par id.
	var group_action_used_this_turn: bool = false
	var bonus_used_this_turn: Dictionary = {}
	## Id de la carte GROUP_ACTION consommée via Lancer ce tour (retirée de la main jusqu'à end_turn).
	var consumed_group_action_id: String = ""
	## Cartes réellement utilisées (résolues / activées) par ce groupe : absentes définitivement
	## jusqu'à restart_campaign. Ne pas vider dans reset_card_turn_flags.
	var used_card_ids: Dictionary = {}
	## Stock de nourriture du groupe (0…cargo max) ; consommé à chaque end_turn.
	var food_stock: int = 0

	func _init(p_id: String = "", p_name: String = "", p_coordinate: Coordinate = null) -> void:
		id = p_id
		name = p_name
		coordinate = p_coordinate if p_coordinate != null else Coordinate.new()
		heroes = []
		is_moving = false
		in_combat = false
		group_action_used_this_turn = false
		bonus_used_this_turn = {}
		consumed_group_action_id = ""
		used_card_ids = {}
		food_stock = 0

	func get_status() -> String:
		if in_combat:
			return STATUS_COMBAT
		if is_moving:
			return STATUS_MOVING
		return STATUS_IDLE

	func reset_card_turn_flags() -> void:
		## Remet les flags de tour seulement ; used_card_ids persiste.
		group_action_used_this_turn = false
		bonus_used_this_turn = {}
		consumed_group_action_id = ""
		for hero_entry in heroes:
			(hero_entry as Hero).bonus_action_used_this_turn = false


var save_path: String = "user://save.json"
## Runtime only (not saved). Set by the start menu on New Game; consumed by main.
var pending_intro_cinematic: bool = false
var current_step: Step = Step.CHURCH
var docks_theme: int = 0
var regions: Dictionary = {}
var player_hero: Hero
var player_groups: Array = []
var active_group_index: int = 0
var turn: int = 1
var _group_seq: int = 1
## Surcharge testable ; défaut = NEW_GROUP_FROM_LEADER_ALLOWED.
var allow_new_group_from_leader: bool = NEW_GROUP_FROM_LEADER_ALLOWED
## Action de groupe verte en attente (non sauvegardée) : carte + index groupe au choix.
## Remplacement propre si une autre est choisie ; clic slot = annulation (retour main).
var pending_group_action: Variant = null
var pending_group_action_group_index: int = -1
## Gardien actif (fee / chouette / caillou) : choix unique en début de partie (définitif).
## Vide = aucun. Persiste entre tours / sauvegarde ; remis à vide en nouvelle campagne.
var guardian_id: String = ""
## Combat programmé : { card_id, group_id, scheduled_turn }. Vide = aucun.
var scheduled_combat: Dictionary = {}
## Dernier résultat moteur de combat (non sauvegardé). Remis à {} au restart.
var last_combat_result: Dictionary = {}
## Endurance réellement prélevée à la dernière action de groupe (id héros → montant).
## Remplie par _apply_pending_group_action_stamina_cost ; consommée par _run_card_combat.
var _last_action_stamina_spent: Dictionary = {}
## RNG de combat injectable par les tests ; si null → randomize au moment du combat.
var combat_rng: RandomNumberGenerator = null
## Cartes action accordées (global joueur, tous les lieux) — combat par gardien (RM135).
var granted_action_card_ids: Array[String] = []
## Ordre des étapes du dernier resolve_turn() (tests) : ex. ["food", "action"] ou ["food", "combat", "action"].
var last_turn_resolution_steps: Array[String] = []
## Repas / Voyage jouables seulement après un vrai combat terminé dans le lieu courant.
## Remis à false au changement de lieu et au restart de campagne.
var combat_ended_at_current_location: bool = false
## Fuite du combat Escalier (C00021) — débloque B00012 en Salle d'eau.
var stairway_combat_fled: bool = false
## Next Turn terminé alors que le groupe était déjà dans l'Escalier.
## Remis à false à l'entrée dans l'Escalier et au restart.
var stairway_turn_passed: bool = false
## Dilemme d'effondrement du mur (Escalier) en attente de choix obligatoire.
var pending_dilemma: Dictionary = {}
var stairway_wall_dilemma_pending: bool = false
var stairway_wall_dilemma_resolved: bool = false
## +10 or Escalier (mur intact, Nat non bloqué) déjà réclamé.
var stairway_shiny_gold_claimed: bool = false
## Tests : -1 = RNG 50 %, 0 = échec forcé, 1 = succès forcé. Non sauvegardé.
var stairway_wall_break_force: int = -1
## Nuit dans Les Souterrains (après C00029 Camper).
var souterrains_night_active: bool = false
## Veilleur choisi : "prince" | "player_group" (vampire) | "doublure" (Nat) | "".
var night_watch_hero_id: String = ""
## Choix vampire pour B00019 : "chasser" | "prier" | "observer" | "".
var vampire_watch_choice: String = ""
## UI obligatoire veilleur : "" | "watch" | "vampire".
var pending_night_watch_ui: String = ""
## Après les choix UI, réactiver B00019.
var pending_veilleur_action: bool = false
## Événements Souterrains (montants À définir → flags seulement).
var event_souterrains_theft: bool = false
var event_prince_dreamed: bool = false
var event_nat_search: String = "" ## "chouette" | "fee" | "caillou" | ""
## Moine + Nat recrutés à la descente Église → Escalier. Défaut false (anciennes sauvegardes).
var church_allies_recruited: bool = false
## Cinématique church_end déjà demandée. Défaut false ; save déjà hors Église → true.
var church_end_cinematic_played: bool = false
## Loyauté / relation avec Nat (−100…100). Défaut 0 ; anciennes sauvegardes → 0.
var nat_relation: int = 0
## Wait Salle d'eau déjà joué : sorcier présent, gardien masqué, Prince à la place du Moine.
var water_chamber_wizard_arrived_flag: bool = false


func _ready() -> void:
	_reset_world_state()
	if not groups_changed.is_connected(_on_groups_changed_ensure_guardian_item):
		groups_changed.connect(_on_groups_changed_ensure_guardian_item)


func _on_groups_changed_ensure_guardian_item() -> void:
	## Réessai si le gardien est choisi mais aucun héros n'a encore l'item (slots pleins au choix).
	if not has_guardian_chosen():
		return
	if find_guardian_item_carrier() != null:
		return
	_ensure_guardian_item()


## Priorité de résolution étape 2 : COMBAT < DEPLACEMENT < STATS (voir TurnActionCatalog).
func action_priority(kind: Variant) -> int:
	return TurnActionCatalogScript.action_priority(kind)


func set_step(step: Step) -> void:
	## Changement d'étape : annule toute action verte en attente (slot vide sur le nouvel écran).
	cancel_pending_group_action()
	var previous_step: Step = current_step
	var step_changed_now: bool = previous_step != step
	current_step = step
	if step_changed_now:
		combat_ended_at_current_location = false
		## Arrivée dans l'Escalier : pas encore de Next Turn passé sur place.
		if current_step == Step.STAIRWAY:
			stairway_turn_passed = false
			stairway_wall_dilemma_pending = false
			stairway_wall_dilemma_resolved = false
			stairway_shiny_gold_claimed = false
			pending_dilemma = {}
			## Descente Église → Escalier : le moine et Nat rejoignent le groupe.
			if previous_step == Step.CHURCH:
				recruit_church_allies()
		else:
			_clear_pending_dilemma()
		## Quitter les Souterrains coupe la nuit en cours.
		if current_step != Step.SOUTERRAINS:
			souterrains_night_active = false
			night_watch_hero_id = ""
			vampire_watch_choice = ""
			_clear_night_watch_ui()
	if current_step == Step.DOCKS:
		_place_player_at_docks()
	step_changed.emit(current_step)
	if step_changed_now:
		cards_state_changed.emit()
	save_campaign()


## Index dans STEP_ORDER (−1 si étape hors parcours).
func step_order_index(step: Variant) -> int:
	return STEP_ORDER.find(int(step))


## Étape suivante selon STEP_ORDER ; même étape si déjà en fin de parcours (Docks).
func next_step_in_order(step: Variant) -> Step:
	var idx: int = step_order_index(step)
	if idx < 0 or idx >= STEP_ORDER.size() - 1:
		return step as Step
	return STEP_ORDER[idx + 1] as Step


func advance() -> void:
	var idx: int = step_order_index(current_step)
	if idx < 0 or idx >= STEP_ORDER.size() - 1:
		return
	set_step(STEP_ORDER[idx + 1] as Step)


func restart_campaign() -> void:
	_clear_pending_group_action_state()
	_reset_world_state()
	save_campaign()
	campaign_restarted.emit()
	step_changed.emit(current_step)
	groups_changed.emit()
	active_group_changed.emit(active_group_index)
	pending_group_action_changed.emit()
	cards_state_changed.emit()


func start_new_campaign() -> void:
	restart_campaign()


func has_save() -> bool:
	return _read_save_data() != null


func save_campaign() -> void:
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"step": int(current_step),
		"docks_theme": docks_theme,
		"turn": turn,
		"cargo_bonus": _serialize_cargo_bonus(),
		"food_stock": _serialize_food_stock(),
		"item_slots": _serialize_item_slots(),
		"personnalites": _serialize_personnalites(),
		"famine_stacks": _serialize_famine_stacks(),
		"hero_hp": _serialize_hero_hp(),
		"hero_traits": _serialize_hero_traits(),
		"bonus_action_used_this_turn": _serialize_bonus_action_used(),
		"guardian_id": GuardianBonusesLib.normalize(guardian_id),
		"used_card_ids": _serialize_used_card_ids(),
		"granted_action_card_ids": granted_action_card_ids.duplicate(),
		"combat_ended_at_current_location": combat_ended_at_current_location,
		"stairway_combat_fled": stairway_combat_fled,
		"stairway_turn_passed": stairway_turn_passed,
		"stairway_wall_dilemma_pending": stairway_wall_dilemma_pending,
		"stairway_wall_dilemma_resolved": stairway_wall_dilemma_resolved,
		"stairway_shiny_gold_claimed": stairway_shiny_gold_claimed,
		"souterrains_night_active": souterrains_night_active,
		"night_watch_hero_id": night_watch_hero_id,
		"vampire_watch_choice": vampire_watch_choice,
		"event_souterrains_theft": event_souterrains_theft,
		"event_prince_dreamed": event_prince_dreamed,
		"event_nat_search": event_nat_search,
		"church_allies_recruited": church_allies_recruited,
		"church_end_cinematic_played": church_end_cinematic_played,
		"nat_relation": nat_relation,
		"water_chamber_wizard_arrived": water_chamber_wizard_arrived_flag,
		"player_groups": _serialize_player_groups(),
		"active_group_index": active_group_index,
	}
	if not scheduled_combat.is_empty():
		data["scheduled_combat"] = scheduled_combat.duplicate(true)
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))


func load_campaign() -> bool:
	pending_intro_cinematic = false
	var data: Variant = _read_save_data()
	if data == null:
		return false
	var save_data: Dictionary = data as Dictionary
	_reset_world_state()
	current_step = int(save_data["step"]) as Step
	docks_theme = int(save_data["docks_theme"])
	var restored_groups: bool = _try_restore_player_groups(save_data)
	if restored_groups:
		_apply_guardian_id(save_data.get("guardian_id", ""))
		_apply_granted_action_card_ids(save_data.get("granted_action_card_ids", []))
		_ensure_guardian_item()
		_recompute_all_heroes_stats()
		## Recompute peut modifier max_hp / cargo : réapplique les valeurs courantes sauvegardées.
		_reapply_saved_group_runtime(save_data.get("player_groups", null))
	else:
		## Ancienne sauvegarde : reconstruit le monde de départ puis applique les clés legacy.
		if current_step == Step.DOCKS:
			_place_player_at_docks()
		else:
			_place_player_at_start()
		_apply_cargo_bonus(save_data.get("cargo_bonus", []))
		_apply_item_slots(save_data.get("item_slots", []))
		_apply_personnalites(save_data.get("personnalites", []))
		_apply_food_stock(save_data.get("food_stock", null))
		_apply_famine_stacks(save_data.get("famine_stacks", []))
		_apply_bonus_action_used(save_data.get("bonus_action_used_this_turn", []))
		_apply_guardian_id(save_data.get("guardian_id", ""))
		_apply_used_card_ids(save_data.get("used_card_ids", null))
		_apply_granted_action_card_ids(save_data.get("granted_action_card_ids", []))
		_ensure_guardian_item()
		_recompute_all_heroes_stats()
		## Après tous les recompute : restaure les PV (absents/invalides → inchangés).
		_apply_hero_hp(save_data.get("hero_hp", null))
		_apply_hero_traits(save_data.get("hero_traits", null))
	_apply_scheduled_combat(save_data.get("scheduled_combat", {}))
	combat_ended_at_current_location = bool(
		save_data.get("combat_ended_at_current_location", false)
	)
	stairway_combat_fled = bool(save_data.get("stairway_combat_fled", false))
	stairway_turn_passed = bool(save_data.get("stairway_turn_passed", false))
	stairway_wall_dilemma_pending = bool(save_data.get("stairway_wall_dilemma_pending", false))
	stairway_wall_dilemma_resolved = bool(save_data.get("stairway_wall_dilemma_resolved", false))
	stairway_shiny_gold_claimed = bool(save_data.get("stairway_shiny_gold_claimed", false))
	_restore_pending_dilemma_from_flags()
	souterrains_night_active = bool(save_data.get("souterrains_night_active", false))
	night_watch_hero_id = str(save_data.get("night_watch_hero_id", ""))
	vampire_watch_choice = str(save_data.get("vampire_watch_choice", ""))
	event_souterrains_theft = bool(save_data.get("event_souterrains_theft", false))
	event_prince_dreamed = bool(save_data.get("event_prince_dreamed", false))
	event_nat_search = str(save_data.get("event_nat_search", ""))
	church_allies_recruited = bool(save_data.get("church_allies_recruited", false))
	church_end_cinematic_played = bool(save_data.get("church_end_cinematic_played", false))
	nat_relation = _clamp_nat_relation(save_data.get("nat_relation", 0))
	water_chamber_wizard_arrived_flag = bool(save_data.get("water_chamber_wizard_arrived", false))
	if water_chamber_wizard_arrived_flag:
		_replace_monk_with_prince()
	turn = maxi(1, int(save_data.get("turn", 1)))
	step_changed.emit(current_step)
	groups_changed.emit()
	active_group_changed.emit(active_group_index)
	cards_state_changed.emit()
	if has_pending_dilemma():
		dilemma_requested.emit(
			str(pending_dilemma.get("title", "")),
			pending_dilemma.get("cards", []) as Array
		)
	return true


func get_region_name(region_id: String) -> String:
	if not regions.has(region_id):
		return region_id
	return (regions[region_id] as Region).name


func select_group(index: int) -> void:
	if index < 0 or index >= player_groups.size():
		return
	active_group_index = index
	active_group_changed.emit(active_group_index)


func set_group_moving(index: int, moving: bool) -> void:
	if index < 0 or index >= player_groups.size():
		return
	var group: PlayerGroup = player_groups[index] as PlayerGroup
	if group.is_moving == moving:
		return
	group.is_moving = moving
	groups_changed.emit()


func set_group_in_combat(index: int, combat: bool) -> void:
	if index < 0 or index >= player_groups.size():
		return
	var group: PlayerGroup = player_groups[index] as PlayerGroup
	if group.in_combat == combat:
		return
	group.in_combat = combat
	groups_changed.emit()


func add_group() -> void:
	_group_seq += 1
	var coord := _copy_coordinate(_active_group_coordinate())
	var group := PlayerGroup.new("group_%d" % _group_seq, "Group %d" % _group_seq, coord)
	init_group_food_stock(group)
	player_groups.append(group)
	groups_changed.emit()


func remove_active_group() -> void:
	if player_groups.size() <= 1:
		return
	player_groups.remove_at(active_group_index)
	if active_group_index >= player_groups.size():
		active_group_index = player_groups.size() - 1
	groups_changed.emit()
	active_group_changed.emit(active_group_index)


func rename_group(index: int, new_name: String) -> void:
	var cleaned: String = new_name.strip_edges()
	if cleaned.is_empty():
		return
	if index < 0 or index >= player_groups.size():
		return
	var group: PlayerGroup = player_groups[index] as PlayerGroup
	if group.name == cleaned:
		return
	group.name = cleaned
	groups_changed.emit()


func end_turn() -> void:
	## Compatibilité : délègue au pipeline unique (nourriture puis carte en attente).
	resolve_turn()


## Pipeline unique de résolution de tour : 1) nourriture (+ Famine), 2) carte action.
## Une verte en attente est résolue (plus annulée). Bonus (Repas, Gourde) hors pipeline.
func resolve_turn() -> Dictionary:
	if has_pending_dilemma():
		return {
			"food_done": false,
			"action": "",
			"turn": turn,
			"location_advanced": false,
			"steps": [],
			"guardian_card_created": false,
			"combat_result": {},
			"dilemma_pending": true,
			"ok": false,
		}
	last_turn_resolution_steps = []
	var action_message: String = ""
	var location_advanced: bool = false
	var combat_result: Dictionary = {}
	## Mémoriser avant l'action : le Next Turn qui FAIT ARRIVER dans l'Escalier ne compte pas.
	var started_in_stairway: bool = current_step == Step.STAIRWAY
	## Cinématique de fin d'Église : le tour a démarré dans l'Église.
	var started_in_church: bool = current_step == Step.CHURCH

	## Étape 1 — Nourriture (bilan d'AVANT l'action du tour).
	_record_resolution_step("food")
	for entry in player_groups:
		_consume_group_food(entry as PlayerGroup)

	## Combat programmé (anciennes sauvegardes) : après nourriture, avant l'action.
	if _should_run_scheduled_combat():
		_record_resolution_step("combat")
		var info: Dictionary = scheduled_combat.duplicate(true)
		scheduled_combat = {}
		var step_before_scheduled: int = int(current_step)
		combat_result = _execute_card_combat(info)
		if int(current_step) != step_before_scheduled:
			location_advanced = true

	## Escalier + Voyage en attente : évaluer le mur AVANT tout DEPLACEMENT.
	var wall_evaluated: bool = false
	var wall_break: bool = false
	if (
		started_in_stairway
		and not stairway_wall_dilemma_resolved
		and not was_card_used(CARD_ID_FOUILLE_NICHES)
		and _pending_is_departure()
	):
		wall_evaluated = true
		wall_break = _roll_stairway_wall_break()
		if wall_break:
			## Interrompre le départ : Voyage annulé, on reste dans l'Escalier.
			cancel_pending_group_action()

	## Étape 2 — Carte action (une verte en attente max ; tri priorité prêt pour plus tard).
	_record_resolution_step("action")
	var action_result: Dictionary = _resolve_pending_actions_by_priority()
	action_message = str(action_result.get("message", ""))
	location_advanced = location_advanced or bool(action_result.get("location_advanced", false))

	## Carte Combat : déclenchement immédiat dans CE resolve_turn (après l'action).
	## Ordre des étapes : food → action → combat. Pas de programmation au tour suivant.
	var pending_combat: Dictionary = action_result.get("pending_combat", {}) as Dictionary
	if not pending_combat.is_empty():
		_record_resolution_step("combat")
		## Remplace un éventuel résultat d'un combat programmé du même tour (cas rare).
		var step_before_combat: int = int(current_step)
		combat_result = _execute_card_combat(pending_combat)
		if int(current_step) != step_before_combat:
			location_advanced = true

	## Escalier : « The wall is collapsing! » avant l'incrément de tour (Next Turn).
	if started_in_stairway and current_step == Step.STAIRWAY:
		stairway_turn_passed = true
		if wall_evaluated:
			if wall_break:
				_request_stairway_wall_dilemma()
		else:
			_maybe_request_stairway_wall_dilemma()
		if has_pending_dilemma():
			_record_resolution_step("wall")

	## Escalier : mur intact + Nat non bloqué + départ effectif → +10 or une fois.
	if (
		started_in_stairway
		and wall_evaluated
		and not wall_break
		and not was_card_used(CARD_ID_FOUILLE_NICHES)
		and not stairway_wall_dilemma_resolved
		and current_step != Step.STAIRWAY
		and not stairway_shiny_gold_claimed
	):
		var shiny_group: PlayerGroup = get_active_group()
		if shiny_group != null:
			_add_leader_gold(shiny_group, STAIRWAY_SHINY_GOLD)
		stairway_shiny_gold_claimed = true

	## Clôture : flags de tour remis (une autre carte action peut être jouée) ; used_card_ids persiste.
	turn += 1
	## RM134 : début du tour suivant — le gardien crée une carte de combat (une seule fois).
	var guardian_card_created: bool = _maybe_grant_guardian_combat_card()
	for entry2 in player_groups:
		(entry2 as PlayerGroup).reset_card_turn_flags()
	_remove_turn_lifetime_items()
	cards_state_changed.emit()
	groups_changed.emit()
	pending_group_action_changed.emit()
	turn_ended.emit(turn)
	## Fin de l'Église : fin_du_tour a fait passer CHURCH → STAIRWAY.
	if started_in_church and current_step == Step.STAIRWAY:
		_try_request_church_end_cinematic()
	save_campaign()
	return {
		"food_done": true,
		"action": action_message,
		"turn": turn,
		"location_advanced": location_advanced,
		"steps": last_turn_resolution_steps.duplicate(),
		"guardian_card_created": guardian_card_created,
		"combat_result": combat_result,
		"dilemma_pending": has_pending_dilemma(),
		"dilemma_title": str(pending_dilemma.get("title", "")),
		"dilemma_cards": pending_dilemma.get("cards", []) as Array,
	}


func _record_resolution_step(step_name: String) -> void:
	last_turn_resolution_steps.append(step_name)
	turn_resolution_step.emit(step_name)


func _should_run_scheduled_combat() -> bool:
	if scheduled_combat.is_empty():
		return false
	return int(scheduled_combat.get("scheduled_turn", -1)) == turn


## Résout les actions en attente triées par priorité COMBAT → DEPLACEMENT → STATS (GARDIEN inclus).
func _resolve_pending_actions_by_priority() -> Dictionary:
	if pending_group_action == null:
		return {"message": "", "location_advanced": false, "ok": false}
	## Aujourd'hui une seule verte ; structure prête pour un tri multi-actions.
	var queue: Array = [
		{"card": pending_group_action, "group_index": pending_group_action_group_index}
	]
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka: int = _card_action_kind(a.get("card"))
		var kb: int = _card_action_kind(b.get("card"))
		return action_priority(ka) < action_priority(kb)
	)
	var message: String = ""
	var location_advanced: bool = false
	var any_ok: bool = false
	var pending_combat: Dictionary = {}
	for entry in queue:
		var card: Variant = entry.get("card")
		var idx: int = int(entry.get("group_index", -1))
		var kind: int = _card_action_kind(card)
		## Consomme / applique l'effet existant (gardien compris).
		pending_group_action = card
		pending_group_action_group_index = idx
		var result: Dictionary = consume_pending_group_action()
		if bool(result.get("ok", false)):
			any_ok = true
			message = str(result.get("message", ""))
			match kind:
				int(CardDataScript.ActionKind.COMBAT):
					## Combat immédiat (pas de scheduled_turn = turn + 1).
					pending_combat = _combat_info_from_card(card, idx)
					scheduled_combat = {}
				int(CardDataScript.ActionKind.DEPLACEMENT):
					## Un seul changement de lieu : Lancer ne rappelle pas advance().
					advance()
					location_advanced = true
				_:
					pass
	return {
		"message": message,
		"location_advanced": location_advanced,
		"ok": any_ok,
		"pending_combat": pending_combat,
	}


func _card_action_kind(card: Variant) -> int:
	if card == null:
		return int(CardDataScript.ActionKind.STATS)
	if card.has_method("get_action_kind"):
		return int(card.get_action_kind())
	if bool(card.show_plus_badge) and str(card.guardian_name).strip_edges() != "":
		return int(CardDataScript.ActionKind.GARDIEN)
	var cat: int = int(card.category)
	if cat == int(CardDataScript.Category.COMBAT):
		return int(CardDataScript.ActionKind.COMBAT)
	if cat == int(CardDataScript.Category.TRAVEL):
		return int(CardDataScript.ActionKind.DEPLACEMENT)
	return int(CardDataScript.ActionKind.STATS)


## Info combat pour déclenchement immédiat (même tour que la résolution de la carte).
func _combat_info_from_card(card: Variant, group_index: int) -> Dictionary:
	var gid: String = ""
	var resolved: int = _resolve_group_index(group_index)
	if resolved >= 0 and resolved < player_groups.size():
		gid = str((player_groups[resolved] as PlayerGroup).id)
	return {
		"card_id": str(card.id) if card != null else "",
		"group_id": gid,
	}


## Émet combat_started ; moteur pour les cartes combat gardien (fee / chouette / caillou)
## et le combat Escalier C00020 (squelette). Id inconnu : signal seulement, combat_result vide.
func _execute_card_combat(info: Dictionary) -> Dictionary:
	combat_started.emit(info)
	var card_id: String = str(info.get("card_id", ""))
	if (
		card_id == GuardianCardsScript.COMBAT_CARD_ID_FEE
		or card_id == GuardianCardsScript.COMBAT_CARD_ID_CHOUETTE
		or card_id == GuardianCardsScript.COMBAT_CARD_ID_CAILLOU
		or card_id == CARD_ID_STAIRWAY_COMBAT
	):
		var result: Dictionary = _run_card_combat(info)
		## Octroi avant last_combat_result / retour : l'overlay reçoit les rewards.
		_maybe_grant_stairway_skeleton_victory_rewards(result)
		last_combat_result = result
		_maybe_leave_stairway_after_combat(result)
		return result
	return {}


func make_skeleton_ring_item() -> Dictionary:
	return {
		"id": ITEM_ID_SKELETON_RING,
		"name": "Ring",
		"icon_path": "res://assets/cards/item_skeleton_ring.png",
		"effect_text": "Magic +3",
		"lifetime": "persistent",
		"stat_bonuses": {"magie": 3},
	}


func _reward_item_icon_fallback(item_id: String) -> String:
	if item_id == ITEM_ID_SKELETON_RING:
		return "res://assets/cards/item_skeleton_ring.png"
	return "res://assets/icons/currencies/artefacts.png"


func _combat_group_from_result(result: Dictionary) -> PlayerGroup:
	var group_id: String = str(result.get("group_id", "")).strip_edges()
	if group_id == "":
		return get_active_group()
	var gidx: int = _find_group_index_by_id(group_id)
	if gidx >= 0 and gidx < player_groups.size():
		var group: PlayerGroup = player_groups[gidx] as PlayerGroup
		if str(group.id) == group_id:
			return group
	return get_active_group()


func _group_has_item_id(group: PlayerGroup, item_id: String) -> bool:
	if group == null or item_id == "":
		return false
	for hero_entry in group.heroes:
		var hero: Hero = hero_entry as Hero
		if hero == null:
			continue
		for i in range(ITEM_SLOT_COUNT):
			if not hero.has_item_in_slot(i):
				continue
			var value: Variant = hero.item_slots[i]
			if typeof(value) != TYPE_DICTIONARY:
				continue
			if str((value as Dictionary).get("id", "")) == item_id:
				return true
	return false


## Victoire C00020 uniquement : +15 or + Ring aux héros encore présents.
## Enregistre dans result["rewards"] uniquement ce qui a réellement été accordé.
func _maybe_grant_stairway_skeleton_victory_rewards(result: Dictionary) -> void:
	if str(result.get("card_id", "")) != CARD_ID_STAIRWAY_COMBAT:
		if result.has("rewards"):
			result.erase("rewards")
		return
	var item: Dictionary = make_skeleton_ring_item()
	_grant_combat_rewards(result, [
		{
			"type": "gold",
			"amount": SKELETON_VICTORY_GOLD,
			"name": "Gold",
			"detail": "",
			"icon_path": "res://assets/icons/currencies/or.png",
		},
		{
			"type": "item",
			"id": str(item.get("id", ITEM_ID_SKELETON_RING)),
			"name": str(item.get("name", "Ring")),
			"detail": str(item.get("effect_text", "Magic +3")),
			"icon_path": str(item.get("icon_path", _reward_item_icon_fallback(str(item.get("id", ITEM_ID_SKELETON_RING))))),
			"item": item,
		},
	])


## Accorde les récompenses d'une victoire aux héros encore présents (vivants, non enfuis).
## Or (stock par héros) : chaque présent. Item : premier présent dans l'ordre du groupe.
## Jamais un héros enfui ou mort. Écrit result["rewards"] avec recipient_ids.
func _grant_combat_rewards(result: Dictionary, rewards: Array) -> void:
	if result.has("rewards"):
		result.erase("rewards")
	var reason: String = str(result.get("end_reason", ""))
	if reason != "allies_won" and reason != "heroes_won":
		return
	var combat_group: PlayerGroup = _combat_group_from_result(result)
	if combat_group == null:
		return
	var present: Array[Hero] = _present_heroes_for_combat_rewards(result, combat_group)
	if present.is_empty():
		return
	var present_ids: Array = []
	for hero_present in present:
		present_ids.append(str(hero_present.id))
	var granted: Array = []
	for spec_v in rewards:
		if typeof(spec_v) != TYPE_DICTIONARY:
			continue
		var spec: Dictionary = spec_v as Dictionary
		var kind: String = str(spec.get("type", ""))
		if kind == "gold":
			var amount: int = int(spec.get("amount", 0))
			if amount == 0:
				continue
			for hero_gold in present:
				hero_gold.gold = maxi(0, hero_gold.gold + amount)
			granted.append({
				"type": "gold",
				"amount": amount,
				"name": str(spec.get("name", "Gold")),
				"detail": str(spec.get("detail", "")),
				"icon_path": str(spec.get("icon_path", "res://assets/icons/currencies/or.png")),
				"recipient_ids": present_ids.duplicate(),
			})
		elif kind == "item":
			var item_id: String = str(spec.get("id", "")).strip_edges()
			if item_id == "":
				continue
			if _group_has_item_id(combat_group, item_id):
				continue
			var item: Dictionary = {}
			if typeof(spec.get("item", null)) == TYPE_DICTIONARY:
				item = (spec.get("item") as Dictionary).duplicate(true)
			else:
				item = {
					"id": item_id,
					"name": str(spec.get("name", item_id)),
					"icon_path": str(spec.get("icon_path", "")),
					"effect_text": str(spec.get("detail", "")),
					"lifetime": str(spec.get("lifetime", "persistent")),
					"stat_bonuses": spec.get("stat_bonuses", {}),
				}
			var carrier: Hero = null
			for hero_item in present:
				if attach_item_to_hero(hero_item, item):
					carrier = hero_item
					break
			if carrier == null:
				continue
			granted.append({
				"type": "item",
				"id": item_id,
				"name": str(spec.get("name", item.get("name", item_id))),
				"detail": str(spec.get("detail", item.get("effect_text", ""))),
				"icon_path": str(spec.get("icon_path", item.get("icon_path", ""))),
				"recipient_ids": [str(carrier.id)],
			})
	if not granted.is_empty():
		result["rewards"] = granted


## Héros du groupe encore présents à la victoire : vivants (y compris relevés à 1 PV)
## et non enfuis, dans l'ordre du groupe.
func _present_heroes_for_combat_rewards(result: Dictionary, group: PlayerGroup) -> Array[Hero]:
	var present: Array[Hero] = []
	if group == null:
		return present
	var snap_by_id: Dictionary = {}
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("team", "")) != CombatantScript.TEAM_ALLY:
			continue
		var sid: String = str(snap.get("id", ""))
		if sid != "":
			snap_by_id[sid] = snap
	for hero_entry in group.heroes:
		var hero: Hero = hero_entry as Hero
		if hero == null:
			continue
		var hid: String = str(hero.id)
		if not snap_by_id.has(hid):
			continue
		var snap_h: Dictionary = snap_by_id[hid] as Dictionary
		if bool(snap_h.get("fled", false)):
			continue
		var snap_hp: int = int(snap_h.get("hp", 0))
		var snap_alive: bool = bool(snap_h.get("alive", snap_hp > 0))
		if (not snap_alive or snap_hp <= 0) and hero.hp <= 0:
			continue
		if hero.hp <= 0:
			continue
		present.append(hero)
	return present


## Escalier : victoire ou fuite du groupe → Salle d'eau. Défaite : rester sur place.
func _maybe_leave_stairway_after_combat(result: Dictionary) -> bool:
	if current_step != Step.STAIRWAY:
		return false
	if str(result.get("card_id", "")) != CARD_ID_STAIRWAY_COMBAT:
		return false
	var reason: String = str(result.get("end_reason", ""))
	var victory: bool = reason == "allies_won" or reason == "heroes_won"
	var party_fled: bool = _stairway_combat_party_fled(result)
	if not victory and not party_fled:
		return false
	advance()
	return true


## Fuite du groupe : au moins un allié a fui, plus aucun allié actif.
func _stairway_combat_party_fled(result: Dictionary) -> bool:
	var any_ally_fled := false
	var any_ally_active := false
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("team", "")) != CombatantScript.TEAM_ALLY:
			continue
		if bool(snap.get("fled", false)):
			any_ally_fled = true
			continue
		var hp: int = int(snap.get("hp", 0))
		var alive: bool = bool(snap.get("alive", hp > 0))
		if alive and hp > 0:
			any_ally_active = true
	return any_ally_fled and not any_ally_active


## Lance le moteur pour une carte combat (gardiens, ou squelette Escalier).
## Si le groupe est introuvable ou sans héros : on lance quand même avec 0 allié
## → le moteur termine en « enemies_won » sans crash.
## PV alliés : répercutés sur les Hero après le combat.
## 0 PV + au moins un allié vivant → survit à 1 PV + blessure grave (−5 %).
## 0 PV et aucun allié vivant → mort définitive, retiré du groupe.
## Défaite (enemies_won) : le groupe reste sur place avec ses pertes.
## Escalier C00020 : victoire ou fuite du groupe → WATER_CHAMBER (voir _maybe_leave_stairway_after_combat).
func _run_card_combat(info: Dictionary) -> Dictionary:
	var combatants: Array = []
	var group_id: String = str(info.get("group_id", "")).strip_edges()
	var gidx: int = _find_group_index_by_id(group_id)
	var combat_group: PlayerGroup = null
	## _find_group_index_by_id retombe sur active_group si id inconnu : n'accepter
	## que si l'id correspond vraiment au groupe trouvé.
	if gidx >= 0 and gidx < player_groups.size():
		var group: PlayerGroup = player_groups[gidx] as PlayerGroup
		if str(group.id) == group_id:
			combat_group = group
			## Combat du groupe ; au départ le groupe = le prêtre vampire seul.
			for hero_entry in group.heroes:
				var hero: Hero = hero_entry as Hero
				if hero == null:
					continue
				combatants.append(CombatantScript.from_hero(hero, CombatantScript.TEAM_ALLY))
	for enemy in EnemyProfilesScript.enemies_for_combat_card(str(info.get("card_id", ""))):
		combatants.append(enemy)

	var rng: RandomNumberGenerator = combat_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var result: Dictionary = CombatEngineScript.run_combat(combatants, rng)
	result["card_id"] = str(info.get("card_id", ""))
	result["group_id"] = group_id
	## Endurance (hors moteur) : stamina / max_stamina / stamina_spent si prélevée pour l'action.
	var spent_map: Dictionary = _last_action_stamina_spent.duplicate()
	_last_action_stamina_spent.clear()
	if combat_group != null:
		for snap_v in result.get("combatants", []) as Array:
			if typeof(snap_v) != TYPE_DICTIONARY:
				continue
			var snap: Dictionary = snap_v as Dictionary
			if str(snap.get("team", "")) != CombatantScript.TEAM_ALLY:
				continue
			var cid: String = str(snap.get("id", ""))
			for hero_entry in combat_group.heroes:
				var hero: Hero = hero_entry as Hero
				if hero == null or str(hero.id) != cid:
					continue
				hero.hp = clampi(int(snap.get("hp", hero.hp)), 0, hero.max_hp)
				snap["stamina"] = hero.stamina
				snap["max_stamina"] = hero.max_stamina
				if spent_map.has(cid):
					snap["stamina_spent"] = int(spent_map[cid])
				break
		var casualties: Dictionary = _apply_combat_hero_casualties(combat_group)
		result["deaths"] = casualties.get("deaths", [])
		result["wounded"] = casualties.get("wounded", [])
	else:
		result["deaths"] = []
		result["wounded"] = []
	return result


func _hero_blessure_grave_trait() -> Dictionary:
	return {
		"id": TRAIT_ID_BLESSURE_GRAVE,
		"name": "Grave Wound (-5%)",
		"icon_path": "",
		"description": "Permanent -5% malus from a grave wound.",
		"stat_malus_pct": BLESSURE_GRAVE_MALUS_PCT,
	}


## Après répercussion des PV : 0 PV avec allié vivant → 1 PV + malus ; sinon mort.
func _apply_combat_hero_casualties(group: PlayerGroup) -> Dictionary:
	var deaths: Array = []
	var wounded: Array = []
	if group == null:
		return {"deaths": deaths, "wounded": wounded}
	var any_alive := false
	for hero_entry in group.heroes:
		var hero_alive: Hero = hero_entry as Hero
		if hero_alive != null and hero_alive.hp > 0:
			any_alive = true
			break
	var remaining: Array[Hero] = []
	for hero_entry2 in group.heroes:
		var hero: Hero = hero_entry2 as Hero
		if hero == null:
			continue
		if hero.hp > 0:
			remaining.append(hero)
			continue
		if any_alive:
			hero.hp = 1
			if hero.permanent_traits == null:
				hero.permanent_traits = []
			hero.permanent_traits.append(_hero_blessure_grave_trait())
			hero.recompute_stats()
			hero.hp = maxi(1, hero.hp)
			wounded.append(str(hero.id))
			remaining.append(hero)
		else:
			deaths.append(str(hero.id))
	group.heroes = remaining
	_sync_groups_after_hero_losses()
	return {"deaths": deaths, "wounded": wounded}


func _sync_groups_after_hero_losses() -> void:
	if player_groups.is_empty():
		active_group_index = 0
	else:
		active_group_index = clampi(active_group_index, 0, player_groups.size() - 1)
	_sync_player_hero_from_groups()


func _apply_scheduled_combat(raw: Variant) -> void:
	scheduled_combat = _parse_scheduled_combat(raw)


func _parse_scheduled_combat(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw as Dictionary
	if d.is_empty():
		return {}
	var card_id: String = str(d.get("card_id", "")).strip_edges()
	var group_id: String = str(d.get("group_id", "")).strip_edges()
	if not _is_int_like(d.get("scheduled_turn", null)):
		return {}
	var scheduled_turn: int = int(d.get("scheduled_turn"))
	if card_id == "" or scheduled_turn < 1:
		return {}
	return {
		"card_id": card_id,
		"group_id": group_id,
		"scheduled_turn": scheduled_turn,
	}


func is_guardian_card(card: Variant) -> bool:
	if card == null:
		return false
	if not bool(card.show_plus_badge):
		return false
	if str(card.guardian_name).strip_edges() == "":
		return false
	return true


func has_guardian_chosen() -> bool:
	return GuardianBonusesLib.normalize(guardian_id) != ""


## Cartes action accordées (RM134) : construites via GuardianCards ; ids inconnus ignorés.
func get_granted_action_cards() -> Array:
	var out: Array = []
	for card_id in granted_action_card_ids:
		var card: Variant = GuardianCardsScript.make_card(str(card_id))
		if card != null:
			out.append(card)
	return out


## Début du tour suivant : une seule carte combat selon le gardien (RM135).
func _maybe_grant_guardian_combat_card() -> bool:
	if not has_guardian_chosen():
		return false
	var combat_id: String = GuardianCardsScript.combat_card_id_for_guardian(guardian_id)
	if combat_id == "":
		return false
	if combat_id in granted_action_card_ids:
		return false
	granted_action_card_ids.append(combat_id)
	return true


func _parse_granted_action_card_ids(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var seen: Dictionary = {}
	for entry in raw as Array:
		if typeof(entry) != TYPE_STRING:
			continue
		var cid: String = str(entry).strip_edges()
		if cid == "" or seen.has(cid):
			continue
		if not GuardianCardsScript.is_known_id(cid):
			continue
		seen[cid] = true
		out.append(cid)
	return out


func _apply_granted_action_card_ids(raw: Variant) -> void:
	## Seulement si un gardien valide est déjà posé ; sinon liste vide.
	## Migration RM134 : "combat_gardien" → id du gardien courant ; ignore les autres gardiens.
	if not has_guardian_chosen():
		granted_action_card_ids = []
		return
	var expected: String = GuardianCardsScript.combat_card_id_for_guardian(guardian_id)
	if expected == "":
		granted_action_card_ids = []
		return
	var out: Array[String] = []
	for cid in _parse_granted_action_card_ids(raw):
		var resolved: String = cid
		if cid == GuardianCardsScript.LEGACY_COMBAT_CARD_ID:
			resolved = expected
		if resolved != expected:
			continue
		if resolved in out:
			continue
		out.append(resolved)
	granted_action_card_ids = out


func get_pending_group_action() -> Variant:
	return pending_group_action


func has_pending_group_action() -> bool:
	return pending_group_action != null


func select_pending_group_action(card: Variant) -> Dictionary:
	## Règles : 1 seule verte en attente (remplacement propre) ; validation = can_activate_card.
	## Ne modifie ni PV/endurance/or/cargo/croyance ni group_action_used_this_turn.
	if card == null:
		return {"ok": false, "reason": "Invalid card"}
	if has_pending_dilemma():
		return {"ok": false, "reason": "A mandatory choice is in progress"}
	var card_type: int = int(card.type)
	if card_type != int(CardDataScript.CardType.GROUP_ACTION):
		return {"ok": false, "reason": "Only group actions can be queued"}
	if has_guardian_chosen() and is_guardian_card(card):
		return {"ok": false, "reason": "Guardian already chosen"}
	var gate: Dictionary = can_activate_card(card)
	if not bool(gate.get("ok", false)):
		return {"ok": false, "reason": str(gate.get("reason", "Impossible"))}
	pending_group_action = card
	pending_group_action_group_index = active_group_index
	pending_group_action_changed.emit()
	cards_state_changed.emit()
	return {"ok": true, "reason": ""}


func cancel_pending_group_action() -> void:
	## Annulation : la carte revient en main (filtre main) ; slot vidé côté UI.
	if pending_group_action == null and pending_group_action_group_index < 0:
		return
	_clear_pending_group_action_state()
	pending_group_action_changed.emit()
	cards_state_changed.emit()


func consume_pending_group_action() -> Dictionary:
	## Applique l'effet via activate_card au groupe mémorisé au choix, puis vide l'attente.
	## Échec d'activation : attente vidée sans effet (Lancer avance quand même côté UI).
	## Coût endurance chaque membre : après l'effet, seulement si ok (pas dans activate_card).
	if pending_group_action == null:
		return {"ok": false, "message": "No pending action"}
	var card: Variant = pending_group_action
	var idx: int = pending_group_action_group_index
	_clear_pending_group_action_state()
	var result: Dictionary = activate_card(card, idx)
	if bool(result.get("ok", false)):
		var resolved: int = _resolve_group_index(idx)
		if resolved >= 0 and resolved < player_groups.size():
			var group: PlayerGroup = player_groups[resolved] as PlayerGroup
			group.consumed_group_action_id = str(card.id)
			_apply_pending_group_action_stamina_cost(group, card)
	pending_group_action_changed.emit()
	cards_state_changed.emit()
	return result


func _apply_pending_group_action_stamina_cost(group: PlayerGroup, card: Variant = null) -> void:
	## Après l'effet : gardiens 0 %, combat 20 %, voyage (TRAVEL hors gardien ou DEPLACEMENT) 10 %, sinon 0 %.
	## Chaque héros paie % de SA propre max_stamina. Arrondi ; clamp 0..max.
	_last_action_stamina_spent.clear()
	if group == null or group.heroes.is_empty():
		return
	var pct: int = 0
	if _card_action_kind(card) == int(CardDataScript.ActionKind.GARDIEN):
		pct = 0
	elif _card_action_kind(card) == int(CardDataScript.ActionKind.COMBAT):
		pct = COMBAT_ACTION_STAMINA_COST_PERCENT
	elif card != null and (
		int(card.category) == int(CardDataScript.Category.TRAVEL)
		or _card_action_kind(card) == int(CardDataScript.ActionKind.DEPLACEMENT)
	):
		pct = TRAVEL_ACTION_STAMINA_COST_PERCENT
	if pct <= 0:
		return
	for hero_entry in group.heroes:
		var hero: Hero = hero_entry as Hero
		if hero == null:
			continue
		var before: int = hero.stamina
		var cost: int = int(round(float(hero.max_stamina) * float(pct) / 100.0))
		hero.stamina = clampi(hero.stamina - cost, 0, hero.max_stamina)
		var spent: int = before - hero.stamina
		if spent > 0:
			_last_action_stamina_spent[str(hero.id)] = spent


func is_card_held_out_of_hand(card: Variant) -> bool:
	## Main : masque la verte en attente, les cartes déjà utilisées (persistantes),
	## la verte consommée ce tour, et les bonus déjà utilisés ce tour.
	## Gardiens : une fois choisi, les 3 cartes gardiennes restent hors main en permanence.
	if card == null:
		return false
	var card_id: String = str(card.id)
	if pending_group_action != null and str(pending_group_action.id) == card_id:
		return true
	if has_guardian_chosen() and is_guardian_card(card):
		return true
	var group: PlayerGroup = get_active_group()
	if group == null:
		return false
	if card_id != CARD_ID_WATER_WAIT and bool(group.used_card_ids.get(card_id, false)):
		return true
	var card_type: int = int(card.type)
	if card_type == int(CardDataScript.CardType.GROUP_ACTION):
		return group.consumed_group_action_id == card_id
	if card_type == int(CardDataScript.CardType.BONUS):
		return bool(group.bonus_used_this_turn.get(card_id, false))
	return false


func _clear_pending_group_action_state() -> void:
	pending_group_action = null
	pending_group_action_group_index = -1


func _resolve_group_index(group_index: int) -> int:
	if group_index < 0:
		return active_group_index
	return group_index


func get_group_gold(group_index: int = -1) -> int:
	var idx: int = _resolve_group_index(group_index)
	if idx < 0 or idx >= player_groups.size():
		return 0
	var group: PlayerGroup = player_groups[idx] as PlayerGroup
	var total: int = 0
	for hero_entry in group.heroes:
		total += (hero_entry as Hero).gold
	return total


func can_use_group_action(group_index: int = -1) -> bool:
	var idx: int = _resolve_group_index(group_index)
	if idx < 0 or idx >= player_groups.size():
		return false
	var group: PlayerGroup = player_groups[idx] as PlayerGroup
	return not group.group_action_used_this_turn


func can_activate_card(
	card: Variant, group_index: int = -1, target_indices: Array = []
) -> Dictionary:
	if card == null:
		return {"ok": false, "reason": "Invalid card"}
	var idx: int = _resolve_group_index(group_index)
	if idx < 0 or idx >= player_groups.size():
		return {"ok": false, "reason": "Invalid group"}
	var group: PlayerGroup = player_groups[idx] as PlayerGroup
	var card_type: int = int(card.type)
	var card_id: String = str(card.id)
	var gold_cost: int = int(card.gold_cost)

	## Gardiens : message RM127 prioritaire (même si la carte est aussi dans used_card_ids).
	if (
		card_type == int(CardDataScript.CardType.GROUP_ACTION)
		and has_guardian_chosen()
		and is_guardian_card(card)
	):
		return {"ok": false, "reason": "Guardian already chosen"}

	if card_id != CARD_ID_WATER_WAIT and bool(group.used_card_ids.get(card_id, false)):
		return {"ok": false, "reason": "Card already used"}

	if card_id == CARD_ID_WATER_NAT_BASSIN:
		var nat_gate: Dictionary = _nat_pool_gate(group)
		if not bool(nat_gate.get("ok", false)):
			return nat_gate
	if card_id == CARD_ID_SOUTERRAINS_SNACK:
		if current_step != Step.SOUTERRAINS or souterrains_night_active:
			return {"ok": false, "reason": "Available during the day in the Underground"}
	if card_id == CARD_ID_TRAVEL_DOCKS and not _c00027_unlocked():
		return {"ok": false, "reason": "Available after ending the night"}

	## Repas / Voyage : après « déjà utilisée », pour garder le message exact en save/load.
	if card_id == "voyage" and current_step == Step.WATER_CHAMBER and turn < 4:
		return {"ok": false, "reason": "Available on turn 4"}
	if is_card_locked_until_combat_ended(card):
		if card_id == "voyage" and current_step == Step.WATER_CHAMBER:
			return {"ok": false, "reason": "Available on turn 4"}
		return {"ok": false, "reason": "Available after a combat"}

	if card_type == int(CardDataScript.CardType.GROUP_ACTION):
		if group.group_action_used_this_turn:
			return {"ok": false, "reason": "Group action already used this turn"}
	else:
		## BONUS — coût or rachetable ; 1 action bonus / héros / tour.
		if gold_cost > 0 and get_group_gold(idx) < gold_cost:
			return {"ok": false, "reason": "Not enough gold (%d required)" % gold_cost}

	if bool(card.needs_target):
		var max_t: int = maxi(1, int(card.max_targets))
		if target_indices.is_empty() or target_indices.size() > max_t:
			return {"ok": false, "reason": "Choose a character"}
		for entry in target_indices:
			var tidx: int = int(entry)
			if tidx < 0 or tidx >= group.heroes.size():
				return {"ok": false, "reason": "Choose a character"}
		if card_type == int(CardDataScript.CardType.BONUS):
			for entry_bonus in target_indices:
				var tb: int = int(entry_bonus)
				if tb < 0 or tb >= group.heroes.size():
					continue
				if not is_hero_player_controlled(group.heroes[tb] as Hero):
					return {"ok": false, "reason": "Member is not controlled by the player"}
				if (group.heroes[tb] as Hero).bonus_action_used_this_turn:
					return {"ok": false, "reason": "Bonus action already used this turn"}
		if bool(card.grants_item):
			for entry2 in target_indices:
				var tidx2: int = int(entry2)
				if tidx2 < 0 or tidx2 >= group.heroes.size():
					continue
				var hero: Hero = group.heroes[tidx2] as Hero
				if not has_free_item_slot(hero):
					return {"ok": false, "reason": "No free slot on %s" % hero.name}
	elif card_type == int(CardDataScript.CardType.BONUS):
		## Sans cible : premier héros dont l'action bonus du tour est encore dispo.
		if _first_eligible_bonus_hero_index(group) < 0:
			return {"ok": false, "reason": "Bonus action already used this turn"}

	return {"ok": true, "reason": ""}


func has_free_item_slot(hero: Hero) -> bool:
	if hero == null:
		return false
	for i in range(ITEM_SLOT_COUNT):
		if not hero.has_item_in_slot(i):
			return true
	return false


func attach_item_to_hero(hero: Hero, item: Dictionary) -> bool:
	if hero == null or item.is_empty():
		return false
	for i in range(ITEM_SLOT_COUNT):
		if hero.has_item_in_slot(i):
			continue
		hero.item_slots[i] = item.duplicate(true)
		_apply_item_stat_bonuses(hero, item)
		## Toujours recalculer (gardien / dérivées) puis signaler la fiche ouverte.
		hero.recompute_stats()
		_notify_hero_items_changed()
		return true
	return false


func detach_hero_item(hero: Hero, slot_index: int) -> void:
	if hero == null or slot_index < 0 or slot_index >= hero.item_slots.size():
		return
	if not hero.has_item_in_slot(slot_index):
		return
	var value: Variant = hero.item_slots[slot_index]
	var removed: Dictionary = {}
	if typeof(value) == TYPE_DICTIONARY:
		removed = value as Dictionary
	hero.item_slots[slot_index] = ""
	if not removed.is_empty():
		## Inverse logique de _apply_item_stat_bonuses (ex. Gourde cargo_bonus).
		_remove_item_stat_bonuses(hero, removed)
	hero.recompute_stats()
	_notify_hero_items_changed()


func _notify_hero_items_changed() -> void:
	## Différé : évite la réentrance avec _on_groups_changed_ensure_guardian_item
	## (ex. detach gardien puis remplissage des slots dans le même appelant).
	call_deferred("_emit_groups_changed")


func _emit_groups_changed() -> void:
	groups_changed.emit()


func activate_card(
	card: Variant, group_index: int = -1, target_indices: Array = []
) -> Dictionary:
	var gate: Dictionary = can_activate_card(card, group_index, target_indices)
	if not bool(gate.get("ok", false)):
		return {"ok": false, "message": str(gate.get("reason", "Impossible"))}

	var idx: int = _resolve_group_index(group_index)
	var group: PlayerGroup = player_groups[idx] as PlayerGroup
	var card_type: int = int(card.type)
	var card_id: String = str(card.id)
	var gold_cost: int = int(card.gold_cost)
	var effect_id: String = str(card.effect_id)
	var card_name: String = str(card.name)

	## B00019 : choix UI obligatoire avant résolution (veilleur, puis vampire si besoin).
	if effect_id == "veilleur_action" and night_watch_ui_needed():
		request_night_watch_ui(true)
		if night_watch_hero_id.strip_edges() == "":
			return {
				"ok": false,
				"message": "Watcher's action: no watcher chosen (set_night_watch)",
			}
		return {
			"ok": false,
			"message": "Watcher's action (Vampire): no choice (call veilleur_vampire_choice)",
		}

	## BONUS sans cible explicite → premier héros éligible.
	var resolved_targets: Array = target_indices.duplicate()
	if card_id == CARD_ID_WATER_NAT_BASSIN:
		var nat_idx: int = _hero_index_in_group(group, DOUBLURE_HERO_ID)
		if nat_idx < 0:
			return {"ok": false, "message": "Nat must be alive in the active group"}
		resolved_targets = [nat_idx]
	elif card_type == int(CardDataScript.CardType.BONUS) and not bool(card.needs_target):
		var eligible: int = _first_eligible_bonus_hero_index(group)
		if eligible < 0:
			return {"ok": false, "message": "Bonus action already used this turn"}
		resolved_targets = [eligible]

	if gold_cost > 0:
		if not _spend_group_gold(group, gold_cost):
			return {"ok": false, "message": "Not enough gold (%d required)" % gold_cost}

	var message: String = _apply_card_effect(group, effect_id, card_name, resolved_targets)

	if bool(card.grants_item) and (bool(card.needs_target) or not resolved_targets.is_empty()):
		_attach_grants_item_to_targets(group, card, resolved_targets)
		clamp_group_food(group)
		save_campaign()

	if card_type == int(CardDataScript.CardType.GROUP_ACTION):
		group.group_action_used_this_turn = true
		## Wait Salle d'eau : réutilisable chaque tour jusqu'au Voyage.
		if card_id != CARD_ID_WATER_WAIT:
			group.used_card_ids[card_id] = true
		## Gardien : uniquement après activation réelle (Lancer / activate_card), pas en attente.
		_apply_guardian_from_card(card)
	elif card_type == int(CardDataScript.CardType.BONUS):
		group.used_card_ids[card_id] = true
		if gold_cost <= 0:
			group.bonus_used_this_turn[card_id] = true
		_mark_bonus_action_used_on_targets(group, resolved_targets)
	elif gold_cost <= 0:
		group.bonus_used_this_turn[card_id] = true

	clamp_group_food(group)
	card_used.emit(card_id)
	cards_state_changed.emit()
	groups_changed.emit()
	return {"ok": true, "message": message}


func _first_eligible_bonus_hero_index(group: PlayerGroup) -> int:
	if group == null:
		return -1
	for i in range(group.heroes.size()):
		if is_hero_bonus_ready(group.heroes[i] as Hero):
			return i
	return -1


func _mark_bonus_action_used_on_targets(group: PlayerGroup, target_indices: Array) -> void:
	if group == null:
		return
	for entry in target_indices:
		var tidx: int = int(entry)
		if tidx < 0 or tidx >= group.heroes.size():
			continue
		var hero: Hero = group.heroes[tidx] as Hero
		if not is_hero_player_controlled(hero):
			continue
		hero.bonus_action_used_this_turn = true


## True si l'une des clés d'affiliation temporaire vaut true sur le héros / dict.
func is_hero_temporary_affiliate(hero: Variant) -> bool:
	if hero == null:
		return false
	for key in ["affilie", "affiliate", "temporary_affiliate", "affilie_temporaire"]:
		var value: Variant = null
		if typeof(hero) == TYPE_DICTIONARY:
			value = (hero as Dictionary).get(key, null)
		else:
			value = hero.get(key)
		if value != null and bool(value):
			return true
	return false


func is_hero_player_controlled(hero: Variant) -> bool:
	return hero != null and not is_hero_temporary_affiliate(hero)


func is_hero_bonus_ready(hero: Hero) -> bool:
	return hero != null and is_hero_player_controlled(hero) and not hero.bonus_action_used_this_turn


func _spend_group_gold(group: PlayerGroup, amount: int) -> bool:
	if group == null or amount <= 0:
		return amount <= 0
	var total: int = 0
	for hero_entry in group.heroes:
		total += (hero_entry as Hero).gold
	if total < amount:
		return false
	var remaining: int = amount
	for hero_entry2 in group.heroes:
		if remaining <= 0:
			break
		var hero: Hero = hero_entry2 as Hero
		var take: int = mini(hero.gold, remaining)
		hero.gold -= take
		remaining -= take
	return remaining <= 0


func _apply_card_effect(
	group: PlayerGroup, effect_id: String, card_name: String, target_indices: Array = []
) -> String:
	match effect_id:
		"heal_group_15":
			_heal_group_hp(group, 15)
			return "%s used: +15 HP to the group" % card_name
		"heal_group_10":
			## valeurs provisoires
			_heal_group_hp(group, 10)
			return "%s used: +10 HP to the group" % card_name
		"stamina_group_20":
			_restore_group_stamina(group, 20)
			return "%s used: +20 Stamina to the group" % card_name
		"stamina_group_15":
			## valeurs provisoires
			_restore_group_stamina(group, 15)
			return "%s used: +15 Stamina to the group" % card_name
		"stamina_group_25":
			## valeurs provisoires
			_restore_group_stamina(group, 25)
			return "%s used: +25 Stamina to the group" % card_name
		"stamina_group_10":
			## valeurs provisoires
			_restore_group_stamina(group, 10)
			return "%s used: +10 Stamina to the group" % card_name
		"croyance_leader_10":
			_add_leader_croyance(group, 10)
			return "%s used: +10 Belief to the leader" % card_name
		"croyance_leader_5":
			## valeurs provisoires
			_add_leader_croyance(group, 5)
			return "%s used: +5 Belief to the leader" % card_name
		"gold_leader_10":
			## valeurs provisoires
			_add_leader_gold(group, 10)
			return "%s used: +10 gold to the leader" % card_name
		"gold_leader_15":
			## valeurs provisoires
			_add_leader_gold(group, 15)
			return "%s used: +15 gold to the leader" % card_name
		"cargo_group_5":
			## valeurs provisoires
			_add_group_cargo_bonus(group, 5)
			return "%s used: +5 Cargo to the group" % card_name
		"repas_heal_stamina_10pct":
			return _apply_repas_heal_stamina_10pct(group, target_indices)
		"gourde_cargo_10":
			## Cargo via grants_item / item_stat_bonuses (un seul chemin).
			return _gourde_activation_message(group, target_indices)
		"stairway_prevent_nat":
			## B00009 : effet neutre ; used_card_ids empêche Combat/Fuite.
			return "%s: Nat did not search the niches" % card_name
		"stairway_ask_mission":
			stairway_monk_dialogue_requested.emit("stairway_ask_mission")
			return "%s: question asked" % card_name
		"stairway_ask_nat":
			stairway_monk_dialogue_requested.emit("stairway_ask_nat")
			return "%s: question asked" % card_name
		"stairway_flee":
			stairway_combat_fled = true
			save_campaign()
			return "%s: fled the Stairway combat" % card_name
		"stairway_combat":
			return "%s: combat started" % card_name
		"water_wait":
			_apply_water_chamber_wizard_arrival()
			return "%s: the group waits" % card_name
		"souterrains_camp":
			start_souterrains_night()
			request_night_watch_ui(false)
			return "%s: night started (choose the watcher via set_night_watch)" % card_name
		"souterrains_end_night":
			end_souterrains_night()
			return "%s: night ended" % card_name
		"veilleur_action":
			var msg: String = _apply_veilleur_action(group)
			save_campaign()
			return msg
		"water_nat_pool":
			return _apply_water_nat_pool(group, card_name)
		"souterrains_snack":
			return _apply_souterrains_snack(group, card_name, target_indices)
		"neutral_undefined":
			return "%s (effect TBD)" % card_name
		_:
			return "%s activated" % card_name


func _clamp_nat_relation(raw: Variant) -> int:
	return clampi(_parse_int_field(raw, 0), NAT_RELATION_MIN, NAT_RELATION_MAX)


func _c00027_unlocked() -> bool:
	return (
		current_step == Step.SOUTERRAINS
		and not souterrains_night_active
		and was_card_used(CARD_ID_END_NIGHT)
	)


func _hero_index_in_group(group: PlayerGroup, hero_id: String) -> int:
	if group == null:
		return -1
	var hid: String = hero_id.strip_edges()
	if hid == "":
		return -1
	for i in range(group.heroes.size()):
		var hero: Hero = group.heroes[i] as Hero
		if hero != null and str(hero.id) == hid:
			return i
	return -1


func _nat_pool_gate(group: PlayerGroup) -> Dictionary:
	var nat_idx: int = _hero_index_in_group(group, DOUBLURE_HERO_ID)
	if nat_idx < 0:
		return {"ok": false, "reason": "Nat must be alive in the active group"}
	var nat: Hero = group.heroes[nat_idx] as Hero
	if nat == null or nat.hp <= 0:
		return {"ok": false, "reason": "Nat must be alive in the active group"}
	if not is_hero_player_controlled(nat):
		return {"ok": false, "reason": "Member is not controlled by the player"}
	if nat.bonus_action_used_this_turn:
		return {"ok": false, "reason": "Bonus action already used this turn"}
	return {"ok": true, "reason": ""}


func _card_effect_rng() -> RandomNumberGenerator:
	if combat_rng != null:
		return combat_rng
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng


func _apply_water_nat_pool(group: PlayerGroup, card_name: String) -> String:
	nat_relation = _clamp_nat_relation(nat_relation - 5)
	var nat_idx: int = _hero_index_in_group(group, DOUBLURE_HERO_ID)
	var nat: Hero = null
	if nat_idx >= 0:
		nat = group.heroes[nat_idx] as Hero
	var found_gem: bool = (_card_effect_rng().randi() % 2) == 0
	var loot_msg: String = ""
	if nat != null:
		if found_gem:
			nat.gems = maxi(0, nat.gems + 1)
			loot_msg = "Nat found 1 gem"
		else:
			nat.gold = maxi(0, nat.gold + 15)
			loot_msg = "Nat found 15 gold"
	else:
		loot_msg = "nothing was retrieved"
	save_campaign()
	return "%s: Nat loyalty −5. %s" % [card_name, loot_msg]


func _apply_souterrains_snack(
	group: PlayerGroup, card_name: String, target_indices: Array
) -> String:
	if group == null or target_indices.is_empty():
		return "%s: no hero chosen" % card_name
	var tidx: int = int(target_indices[0])
	if tidx < 0 or tidx >= group.heroes.size():
		return "%s: no hero chosen" % card_name
	var hero: Hero = group.heroes[tidx] as Hero
	if hero == null:
		return "%s: no hero chosen" % card_name
	var used_ration: bool = int(group.food_stock) >= 1
	if used_ration:
		group.food_stock = int(group.food_stock) - 1
	var heal: int = int(round(float(hero.max_hp) * 0.15))
	hero.hp = mini(hero.max_hp, hero.hp + heal)
	hero.stamina = mini(hero.max_stamina, hero.stamina + 10)
	save_campaign()
	if used_ration:
		return "%s: 1 ration used. %s restored %d HP and 10 Stamina" % [
			card_name, hero.name, heal
		]
	return "%s: free nibble. %s restored %d HP and 10 Stamina" % [
		card_name, hero.name, heal
	]


func _apply_repas_heal_stamina_10pct(group: PlayerGroup, target_indices: Array) -> String:
	## effect_id conservé (sauvegardes) ; effet = restauration 100 % PV + endurance.
	var names: PackedStringArray = []
	for entry in target_indices:
		var tidx: int = int(entry)
		if tidx < 0 or tidx >= group.heroes.size():
			continue
		var hero: Hero = group.heroes[tidx] as Hero
		hero.hp = hero.max_hp
		hero.stamina = hero.max_stamina
		names.append(hero.name)
	var who: String = ", ".join(names) if not names.is_empty() else "?"
	return "Meal activated: HP and Stamina restored for %s" % who


func _gourde_activation_message(group: PlayerGroup, target_indices: Array) -> String:
	var names: PackedStringArray = []
	for entry in target_indices:
		var tidx: int = int(entry)
		if tidx < 0 or tidx >= group.heroes.size():
			continue
		names.append((group.heroes[tidx] as Hero).name)
	var who: String = ", ".join(names) if not names.is_empty() else "?"
	return "Flask activated: +10 Cargo to %s" % who


func _attach_grants_item_to_targets(group: PlayerGroup, card: Variant, target_indices: Array) -> void:
	if group == null or card == null or not card.has_method("to_item_dict"):
		return
	var item: Dictionary = card.to_item_dict() as Dictionary
	for entry in target_indices:
		var tidx: int = int(entry)
		if tidx < 0 or tidx >= group.heroes.size():
			continue
		attach_item_to_hero(group.heroes[tidx] as Hero, item)


func _apply_item_stat_bonuses(hero: Hero, item: Dictionary) -> void:
	if hero == null or item.is_empty():
		return
	var bonuses: Variant = item.get("stat_bonuses", {})
	if typeof(bonuses) != TYPE_DICTIONARY:
		return
	for key in (bonuses as Dictionary).keys():
		var amount: int = int((bonuses as Dictionary)[key])
		match str(key):
			"cargo":
				hero.cargo_bonus += amount
			_:
				pass


func _remove_item_stat_bonuses(hero: Hero, item: Dictionary) -> void:
	## Retrait symétrique des bonus appliqués à l'ajout (cargo_bonus Gourde, etc.).
	if hero == null or item.is_empty():
		return
	var bonuses: Variant = item.get("stat_bonuses", {})
	if typeof(bonuses) != TYPE_DICTIONARY:
		return
	for key in (bonuses as Dictionary).keys():
		var amount: int = int((bonuses as Dictionary)[key])
		match str(key):
			"cargo":
				hero.cargo_bonus -= amount
			_:
				pass


func _remove_turn_lifetime_items() -> void:
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			var removed_any := false
			for i in range(ITEM_SLOT_COUNT):
				if i >= hero.item_slots.size():
					continue
				var value: Variant = hero.item_slots[i]
				if typeof(value) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = value as Dictionary
				if str(d.get("lifetime", "")) == "turn":
					_remove_item_stat_bonuses(hero, d)
					hero.item_slots[i] = ""
					removed_any = true
			if removed_any:
				hero.recompute_stats()


## Active le gardien de la carte résolue (show_plus_badge + guardian_name).
## Choix unique et définitif ; crée l'item persistant sur un héros avec slot libre.
func _apply_guardian_from_card(card: Variant) -> void:
	if card == null:
		return
	if not is_guardian_card(card):
		return
	## Déjà choisi : ignore toute autre carte gardienne (les cartes sont aussi bloquées en amont).
	if has_guardian_chosen():
		return
	var gid: String = GuardianBonusesLib.guardian_id_for_card(str(card.id))
	gid = GuardianBonusesLib.normalize(gid)
	if gid == "":
		return
	guardian_id = gid
	_ensure_guardian_item()
	save_campaign()


func _parse_guardian_id(raw: Variant) -> String:
	if typeof(raw) != TYPE_STRING:
		return ""
	return GuardianBonusesLib.normalize(str(raw))


func _apply_guardian_id(raw: Variant) -> void:
	guardian_id = _parse_guardian_id(raw)


func _is_guardian_item(item: Dictionary) -> bool:
	return GuardianBonusesLib.gid_from_item_id(str(item.get("id", ""))) != ""


func find_guardian_item_carrier() -> Hero:
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	if gid == "":
		return null
	var want: String = GuardianBonusesLib.item_id_for(gid)
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			if hero == null:
				continue
			for i in range(ITEM_SLOT_COUNT):
				if not hero.has_item_in_slot(i):
					continue
				var value: Variant = hero.item_slots[i]
				if typeof(value) != TYPE_DICTIONARY:
					continue
				if str((value as Dictionary).get("id", "")) == want:
					return hero
	return null


## Place l'item gardien s'il manque (pas de doublon). Groupe actif d'abord, puis les autres.
func _ensure_guardian_item() -> void:
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	if gid == "":
		return
	if find_guardian_item_carrier() != null:
		return
	var item: Dictionary = GuardianBonusesLib.make_item_dict(gid)
	if item.is_empty():
		return
	var active: PlayerGroup = get_active_group() as PlayerGroup
	if active != null:
		for hero_entry in active.heroes:
			if attach_item_to_hero(hero_entry as Hero, item):
				return
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if group == active:
			continue
		for hero_entry2 in group.heroes:
			if attach_item_to_hero(hero_entry2 as Hero, item):
				return


func _recompute_all_heroes_stats() -> void:
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			if hero != null:
				hero.recompute_stats()


## Croyance affichée : brute + bonus du gardien si ce héros porte l'item (Caillou +10).
## Ne modifie pas hero.croyance ; null reste null ; bornée −100…100.
func effective_croyance(hero: Hero) -> Variant:
	if hero == null:
		return null
	if hero.croyance == null:
		return null
	var base: int = int(hero.croyance)
	var gid: String = hero.carried_guardian_id()
	var bonus: int = GuardianBonusesLib.croyance_bonus(gid)
	if bonus == 0:
		return base
	return clampi(base + bonus, -100, 100)


func _heal_group_hp(group: PlayerGroup, amount: int) -> void:
	for hero_entry in group.heroes:
		var hero: Hero = hero_entry as Hero
		hero.hp = mini(hero.max_hp, hero.hp + amount)


func _restore_group_stamina(group: PlayerGroup, amount: int) -> void:
	for hero_entry in group.heroes:
		var hero: Hero = hero_entry as Hero
		hero.stamina = mini(hero.max_stamina, hero.stamina + amount)


func _add_leader_croyance(group: PlayerGroup, amount: int) -> void:
	if group.heroes.is_empty():
		return
	var leader: Hero = group.heroes[0] as Hero
	var current: int = 0
	if leader.croyance != null:
		current = int(leader.croyance)
	leader.croyance = clampi(current + amount, -100, 100)


func _add_leader_gold(group: PlayerGroup, amount: int) -> void:
	if group.heroes.is_empty() or amount == 0:
		return
	var leader: Hero = group.heroes[0] as Hero
	leader.gold = maxi(0, leader.gold + amount)


func _add_group_cargo_bonus(group: PlayerGroup, amount: int) -> void:
	for hero_entry in group.heroes:
		var hero: Hero = hero_entry as Hero
		hero.cargo_bonus += amount
		hero.recompute_stats()
	clamp_group_food(group)
	save_campaign()


func get_active_group() -> PlayerGroup:
	if player_groups.is_empty():
		return null
	if active_group_index < 0 or active_group_index >= player_groups.size():
		active_group_index = clampi(active_group_index, 0, player_groups.size() - 1)
	return player_groups[active_group_index] as PlayerGroup


## Chef = membre en position 1 (index 0) du groupe du héros.
func is_group_leader(hero: Hero) -> bool:
	if hero == null:
		return false
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if group.heroes.is_empty():
			continue
		for h in group.heroes:
			if (h as Hero).id == hero.id:
				return (group.heroes[0] as Hero).id == hero.id
	return false


func get_groups_at_current_location() -> Array:
	var result: Array = []
	if player_groups.is_empty():
		return result
	var active_coord: Coordinate = _active_group_coordinate()
	for i in range(player_groups.size()):
		var group: PlayerGroup = player_groups[i] as PlayerGroup
		if _coords_equal(group.coordinate, active_coord):
			result.append(i)
	return result


func are_groups_colocated(index_a: int, index_b: int) -> bool:
	if index_a < 0 or index_b < 0:
		return false
	if index_a >= player_groups.size() or index_b >= player_groups.size():
		return false
	var a: PlayerGroup = player_groups[index_a] as PlayerGroup
	var b: PlayerGroup = player_groups[index_b] as PlayerGroup
	return _coords_equal(a.coordinate, b.coordinate)


func add_hero_to_group(group_index: int, hero: Hero) -> bool:
	if hero == null:
		return false
	if group_index < 0 or group_index >= player_groups.size():
		return false
	var group: PlayerGroup = player_groups[group_index] as PlayerGroup
	if group.heroes.size() >= MAX_HEROES_PER_GROUP:
		return false
	group.heroes.append(hero)
	clamp_group_food(group)
	groups_changed.emit()
	if group_index == active_group_index:
		active_group_changed.emit(active_group_index)
	return true


func transfer_hero(from_group: int, hero_id: String, to_group: int) -> bool:
	if from_group == to_group:
		return false
	if not are_groups_colocated(from_group, to_group):
		return false
	var to_pg: PlayerGroup = player_groups[to_group] as PlayerGroup
	if to_pg.heroes.size() >= MAX_HEROES_PER_GROUP:
		return false
	var from_idx: int = _find_hero_index(from_group, hero_id)
	if from_idx < 0:
		return false
	var from_pg: PlayerGroup = player_groups[from_group] as PlayerGroup
	var hero: Hero = from_pg.heroes[from_idx]
	var to_id: String = to_pg.id
	var source_was_active: bool = from_group == active_group_index
	from_pg.heroes.remove_at(from_idx)
	to_pg.heroes.append(hero)
	clamp_group_food(from_pg)
	clamp_group_food(to_pg)
	if from_pg.heroes.is_empty():
		dissolve_if_empty(from_group)
		if source_was_active:
			active_group_index = _find_group_index_by_id(to_id)
	groups_changed.emit()
	active_group_changed.emit(active_group_index)
	return true


func exchange_heroes(group_a: int, hero_id_a: String, group_b: int, hero_id_b: String) -> bool:
	if group_a == group_b:
		return false
	if not are_groups_colocated(group_a, group_b):
		return false
	var idx_a: int = _find_hero_index(group_a, hero_id_a)
	var idx_b: int = _find_hero_index(group_b, hero_id_b)
	if idx_a < 0 or idx_b < 0:
		return false
	var pg_a: PlayerGroup = player_groups[group_a] as PlayerGroup
	var pg_b: PlayerGroup = player_groups[group_b] as PlayerGroup
	var hero_a: Hero = pg_a.heroes[idx_a]
	var hero_b: Hero = pg_b.heroes[idx_b]
	pg_a.heroes[idx_a] = hero_b
	pg_b.heroes[idx_b] = hero_a
	clamp_group_food(pg_a)
	clamp_group_food(pg_b)
	groups_changed.emit()
	if group_a == active_group_index or group_b == active_group_index:
		active_group_changed.emit(active_group_index)
	return true


func move_hero_within_group(group_index: int, hero_id: String, to_slot: int) -> bool:
	if group_index < 0 or group_index >= player_groups.size():
		return false
	var group: PlayerGroup = player_groups[group_index] as PlayerGroup
	var from_idx: int = _find_hero_index(group_index, hero_id)
	if from_idx < 0 or group.heroes.is_empty():
		return false
	var hero: Hero = group.heroes[from_idx]
	group.heroes.remove_at(from_idx)
	var insert_at: int = clampi(to_slot, 0, group.heroes.size())
	group.heroes.insert(insert_at, hero)
	groups_changed.emit()
	if group_index == active_group_index:
		active_group_changed.emit(active_group_index)
	return true


func plan_hero_drop(
	source_group: int, hero_id: String, target_group: int, target_hero_id: String
) -> String:
	if source_group < 0 or source_group >= player_groups.size():
		return "noop"
	var from_idx: int = _find_hero_index(source_group, hero_id)
	if from_idx < 0:
		return "noop"
	if target_group == NEW_GROUP_TARGET:
		if not allow_new_group_from_leader and from_idx == 0:
			return "noop"
		return "create"
	if target_group < 0 or target_group >= player_groups.size():
		return "noop"
	if not are_groups_colocated(source_group, target_group):
		return "noop"
	if source_group == target_group:
		if target_hero_id == hero_id:
			return "noop"
		return "reorder"
	if target_hero_id.is_empty():
		var target: PlayerGroup = player_groups[target_group] as PlayerGroup
		if target.heroes.size() >= MAX_HEROES_PER_GROUP:
			return "noop"
		return "transfer"
	if _find_hero_index(target_group, target_hero_id) < 0:
		return "noop"
	return "exchange"


func create_group_from_hero(from_group: int, hero_id: String) -> int:
	if plan_hero_drop(from_group, hero_id, NEW_GROUP_TARGET, "") != "create":
		return -1
	var from_idx: int = _find_hero_index(from_group, hero_id)
	if from_idx < 0:
		return -1
	var from_pg: PlayerGroup = player_groups[from_group] as PlayerGroup
	var hero: Hero = from_pg.heroes[from_idx]
	var coord := _copy_coordinate(from_pg.coordinate)
	from_pg.heroes.remove_at(from_idx)
	_group_seq += 1
	var new_group := PlayerGroup.new(
		"group_%d" % _group_seq, "Group %d" % _group_seq, coord
	)
	new_group.heroes.append(hero)
	## Scission : stock du nouveau groupe = son cargo max ; l'ancien est borné.
	init_group_food_stock(new_group)
	clamp_group_food(from_pg)
	var new_id: String = new_group.id
	player_groups.append(new_group)
	if from_pg.heroes.is_empty():
		dissolve_if_empty(from_group)
	# Ne bascule pas l'actif sur le nouveau groupe : l'actif reste le même
	# (par id). dissolve_if_empty a déjà corrigé l'index si la source
	# active a été dissoute.
	groups_changed.emit()
	active_group_changed.emit(active_group_index)
	return _find_group_index_by_id(new_id)


func dissolve_if_empty(group_index: int) -> bool:
	if group_index < 0 or group_index >= player_groups.size():
		return false
	var group: PlayerGroup = player_groups[group_index] as PlayerGroup
	if not group.heroes.is_empty():
		return false
	if player_groups.size() <= 1:
		return false
	var kept_id: String = ""
	if active_group_index != group_index and active_group_index >= 0 and active_group_index < player_groups.size():
		kept_id = (player_groups[active_group_index] as PlayerGroup).id
	player_groups.remove_at(group_index)
	if kept_id != "":
		active_group_index = _find_group_index_by_id(kept_id)
	else:
		active_group_index = clampi(mini(group_index, player_groups.size() - 1), 0, player_groups.size() - 1)
	return true


func delete_empty_group(index: int) -> bool:
	if index < 0 or index >= player_groups.size():
		return false
	var group: PlayerGroup = player_groups[index] as PlayerGroup
	if not group.heroes.is_empty():
		return false
	if player_groups.size() <= 1:
		return false
	var ok: bool = dissolve_if_empty(index)
	if ok:
		groups_changed.emit()
		active_group_changed.emit(active_group_index)
	return ok


func _find_group_index_by_id(group_id: String) -> int:
	for i in range(player_groups.size()):
		if (player_groups[i] as PlayerGroup).id == group_id:
			return i
	return clampi(active_group_index, 0, maxi(0, player_groups.size() - 1))


func _configure_start_hero(hero: Hero, p_classe: String) -> void:
	hero.classe = p_classe
	hero.race = "humain"
	hero.niveau = 1
	hero.rarete = "gris"
	hero.etoiles = 0
	hero.croyance = 0
	hero.relations = HeroStatsLib.starting_relations_for_race("humain")
	hero.recompute_stats()


## Le Prince arrive plus tard dans le jeu — recrutement non implémenté ici.
func make_prince_hero() -> Hero:
	var coord := Coordinate.new(TEMP_START_REGION_ID, TEMP_START_X, TEMP_START_Y)
	var prince := Hero.new(
		PRINCE_HERO_ID,
		PRINCE_HERO_NAME,
		_copy_coordinate(coord),
		PRINCE_HERO_PORTRAIT
	)
	_configure_start_hero(prince, "tank")
	return prince


## Nat — alliée recrutée à la descente Église → Escalier.
func make_doublure_hero() -> Hero:
	var coord := Coordinate.new(TEMP_START_REGION_ID, TEMP_START_X, TEMP_START_Y)
	var doublure := Hero.new(
		DOUBLURE_HERO_ID,
		DOUBLURE_HERO_NAME,
		_copy_coordinate(coord),
		DOUBLURE_HERO_PORTRAIT
	)
	_configure_start_hero(doublure, "assassin")
	return doublure


## Le moine — allié recruté à la descente Église → Escalier.
func make_monk_hero() -> Hero:
	var coord := Coordinate.new(TEMP_START_REGION_ID, TEMP_START_X, TEMP_START_Y)
	var monk := Hero.new(
		MONK_HERO_ID,
		MONK_HERO_NAME,
		_copy_coordinate(coord),
		MONK_HERO_PORTRAIT
	)
	_configure_start_hero(monk, "support")
	return monk


## Demande church_end.ogv une seule fois, à la sortie de l'Église vers l'Escalier.
func _try_request_church_end_cinematic() -> void:
	if church_end_cinematic_played:
		return
	church_end_cinematic_played = true
	church_end_cinematic_requested.emit("res://assets/cinematics/church_end.ogv")


func has_water_chamber_wizard_arrived() -> bool:
	return water_chamber_wizard_arrived_flag


## Après le tour Wait : sorcier, gardien masqué, Prince remplace le Moine.
func _apply_water_chamber_wizard_arrival() -> void:
	if current_step != Step.WATER_CHAMBER:
		return
	if water_chamber_wizard_arrived_flag:
		return
	water_chamber_wizard_arrived_flag = true
	_replace_monk_with_prince()
	groups_changed.emit()
	water_chamber_wizard_arrived.emit()
	save_campaign()


func _replace_monk_with_prince() -> void:
	var group_index: int = _player_owned_group_index()
	if group_index < 0:
		return
	var group: PlayerGroup = player_groups[group_index] as PlayerGroup
	if group == null:
		return
	var monk_idx: int = -1
	var has_prince: bool = false
	for i in range(group.heroes.size()):
		var hero: Hero = group.heroes[i] as Hero
		if hero == null:
			continue
		if str(hero.id) == MONK_HERO_ID:
			monk_idx = i
		if str(hero.id) == PRINCE_HERO_ID:
			has_prince = true
	if monk_idx >= 0:
		group.heroes.remove_at(monk_idx)
	if not has_prince:
		_recruit_hero_if_absent(group_index, make_prince_hero())


## Recrute le moine et Nat dans le groupe du joueur. Idempotent (flag + IDs déjà présents).
## Ne recrute pas le Prince. Ne fait rien si le chargement a déjà restauré les alliés.
func recruit_church_allies() -> bool:
	if church_allies_recruited:
		return false
	var group_index: int = _player_owned_group_index()
	if group_index < 0:
		return false
	var added := false
	var monk: Hero = make_monk_hero()
	monk.affilie = true
	var doublure: Hero = make_doublure_hero()
	doublure.affilie = true
	added = _recruit_hero_if_absent(group_index, monk) or added
	added = _recruit_hero_if_absent(group_index, doublure) or added
	church_allies_recruited = true
	return added


func _recruit_hero_if_absent(group_index: int, hero: Hero) -> bool:
	if hero == null:
		return false
	if _find_hero_by_id(str(hero.id)) != null:
		return false
	var group: PlayerGroup = player_groups[group_index] as PlayerGroup
	if group == null:
		return false
	hero.coordinate = _copy_coordinate(group.coordinate)
	return add_hero_to_group(group_index, hero)


func _player_owned_group_index() -> int:
	for i in range(player_groups.size()):
		var group: PlayerGroup = player_groups[i] as PlayerGroup
		if group == null:
			continue
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			if hero != null and (hero == player_hero or str(hero.id) == TEMP_PLAYER_HERO_ID):
				return i
	if player_groups.is_empty():
		return -1
	return clampi(active_group_index, 0, player_groups.size() - 1)


## Marque qu'un vrai combat (overlay) s'est terminé dans le lieu courant.
## Idempotent ; rafraîchit la main (Repas / Voyage dégrisés).
func mark_combat_ended_at_current_location() -> void:
	if combat_ended_at_current_location:
		return
	combat_ended_at_current_location = true
	cards_state_changed.emit()
	save_campaign()


## Repas, Voyage et Fin du tour (Église) : indisponibles tant qu'aucun combat n'a été terminé ici.
## Exceptions : Voyage Salle d'eau (tour 4), C00027 / Voyage Souterrains (après la nuit).
func card_requires_prior_combat(card: Variant) -> bool:
	if card == null:
		return false
	var card_id: String = str(card.id)
	if card_id == "repas":
		return true
	if card_id == "fin_du_tour":
		return true
	if card_id == CARD_ID_TRAVEL_DOCKS:
		return false
	if card_id == "voyage":
		if current_step == Step.WATER_CHAMBER or current_step == Step.SOUTERRAINS:
			return false
		return true
	return false


func is_card_locked_until_combat_ended(card: Variant) -> bool:
	if card == null:
		return false
	var card_id: String = str(card.id)
	## C00015 : disponible au Tour 4 (pas le verrou « après combat »).
	if card_id == "voyage" and current_step == Step.WATER_CHAMBER:
		return turn < 4
	return card_requires_prior_combat(card) and not combat_ended_at_current_location


## True si la carte a déjà été jouée (used_card_ids d'un groupe).
func was_card_used(card_id: String) -> bool:
	var cid: String = card_id.strip_edges()
	if cid == "":
		return false
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if group != null and bool(group.used_card_ids.get(cid, false)):
			return true
	return false


## Veilleur de nuit (Souterrains) : "prince" | id vampire de départ | "doublure".
func set_night_watch(hero_id: String) -> Dictionary:
	var hid: String = hero_id.strip_edges()
	var allowed: Array[String] = [PRINCE_HERO_ID, TEMP_PLAYER_HERO_ID, DOUBLURE_HERO_ID]
	if not allowed.has(hid):
		return {"ok": false, "reason": "Invalid watcher"}
	night_watch_hero_id = hid
	cards_state_changed.emit()
	save_campaign()
	return {"ok": true, "reason": ""}


## Choix vampire pour B00019 : "chasser" | "prier" | "observer".
func veilleur_vampire_choice(choice: String) -> Dictionary:
	var c: String = choice.strip_edges().to_lower()
	if c != "chasser" and c != "prier" and c != "observer":
		return {"ok": false, "reason": "Invalid vampire choice"}
	vampire_watch_choice = c
	cards_state_changed.emit()
	save_campaign()
	return {"ok": true, "reason": ""}


func start_souterrains_night() -> void:
	souterrains_night_active = true
	cards_state_changed.emit()
	save_campaign()


func end_souterrains_night() -> void:
	souterrains_night_active = false
	night_watch_hero_id = ""
	vampire_watch_choice = ""
	_clear_night_watch_ui()
	cards_state_changed.emit()
	save_campaign()


func night_watch_ui_needed() -> bool:
	if not souterrains_night_active:
		return false
	if night_watch_hero_id.strip_edges() == "":
		return true
	if (
		night_watch_hero_id == TEMP_PLAYER_HERO_ID
		and vampire_watch_choice.strip_edges() == ""
	):
		return true
	return false


func has_pending_night_watch_ui() -> bool:
	return pending_night_watch_ui != ""


func get_night_watch_ui() -> Dictionary:
	if pending_night_watch_ui == "vampire":
		return {
			"kind": "vampire",
			"title": "Watcher's action",
			"subtitle": "Mandatory choice",
			"cards": LocationDecksScript.make_vampire_watch_choice_cards(),
		}
	if pending_night_watch_ui == "watch":
		return {
			"kind": "watch",
			"title": "Choose who stays on watch.",
			"subtitle": "Mandatory choice",
			"cards": LocationDecksScript.make_night_watch_choice_cards(),
		}
	return {}


func request_night_watch_ui(activate_b00019_after: bool = false) -> bool:
	if not night_watch_ui_needed():
		_clear_night_watch_ui()
		return false
	if activate_b00019_after:
		pending_veilleur_action = true
	if night_watch_hero_id.strip_edges() == "":
		pending_night_watch_ui = "watch"
	else:
		pending_night_watch_ui = "vampire"
	night_watch_ui_requested.emit()
	return true


func resolve_night_watch_ui_choice(card: Variant) -> Dictionary:
	if not has_pending_night_watch_ui():
		return {"ok": false, "message": "", "followup": false}
	if card == null:
		return {"ok": false, "message": "", "followup": true}
	var chosen_id: String = str(card.id).strip_edges()
	var allowed := false
	for entry in get_night_watch_ui().get("cards", []) as Array:
		if entry != null and str(entry.id) == chosen_id:
			allowed = true
			break
	if not allowed:
		return {"ok": false, "message": "", "followup": true}
	if pending_night_watch_ui == "watch":
		var sw: Dictionary = set_night_watch(chosen_id)
		if not bool(sw.get("ok", false)):
			return {"ok": false, "message": str(sw.get("reason", "")), "followup": true}
	elif pending_night_watch_ui == "vampire":
		var vc: Dictionary = veilleur_vampire_choice(chosen_id)
		if not bool(vc.get("ok", false)):
			return {"ok": false, "message": str(vc.get("reason", "")), "followup": true}
	pending_night_watch_ui = ""
	if night_watch_ui_needed():
		pending_night_watch_ui = "vampire"
		return {"ok": true, "message": "", "followup": true}
	var result_message: String = ""
	if pending_veilleur_action:
		pending_veilleur_action = false
		var action_card: Variant = _find_souterrains_hand_card("B00019")
		if action_card != null:
			var activated: Dictionary = activate_card(action_card)
			result_message = str(activated.get("message", ""))
	return {"ok": true, "message": result_message, "followup": false}


func _clear_night_watch_ui() -> void:
	pending_night_watch_ui = ""
	pending_veilleur_action = false


func _find_souterrains_hand_card(card_id: String) -> Variant:
	for entry in LocationDecksScript.build_hand(Step.SOUTERRAINS):
		if entry != null and str(entry.id) == card_id:
			return entry
	return null


func _roll_theft_chance() -> bool:
	var rng: RandomNumberGenerator = combat_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	return rng.randf() < 0.5


func _roll_stairway_wall_break() -> bool:
	if stairway_wall_break_force >= 0:
		return stairway_wall_break_force == 1
	var rng: RandomNumberGenerator = combat_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	return rng.randf() < 0.5


func has_pending_dilemma() -> bool:
	return stairway_wall_dilemma_pending and not pending_dilemma.is_empty()


func get_pending_dilemma() -> Dictionary:
	return pending_dilemma.duplicate(true)


func _clear_pending_dilemma() -> void:
	pending_dilemma = {}
	stairway_wall_dilemma_pending = false


func _restore_pending_dilemma_from_flags() -> void:
	pending_dilemma = {}
	if not stairway_wall_dilemma_pending:
		return
	if current_step != Step.STAIRWAY or stairway_wall_dilemma_resolved:
		stairway_wall_dilemma_pending = false
		return
	pending_dilemma = {
		"title": "The wall is collapsing!",
		"subtitle": "Mandatory choice",
		"cards": LocationDecksScript.make_stairway_dilemma_cards(),
		"kind": "stairway_wall",
	}


func _pending_is_departure() -> bool:
	if pending_group_action == null:
		return false
	return _card_action_kind(pending_group_action) == int(CardDataScript.ActionKind.DEPLACEMENT)


func _maybe_request_stairway_wall_dilemma() -> void:
	if stairway_wall_dilemma_resolved or has_pending_dilemma():
		return
	if was_card_used(CARD_ID_FOUILLE_NICHES):
		return
	if not _roll_stairway_wall_break():
		return
	_request_stairway_wall_dilemma()


func _request_stairway_wall_dilemma() -> void:
	if stairway_wall_dilemma_resolved or has_pending_dilemma():
		return
	if was_card_used(CARD_ID_FOUILLE_NICHES):
		return
	var cards: Array = LocationDecksScript.make_stairway_dilemma_cards()
	pending_dilemma = {
		"title": "The wall is collapsing!",
		"subtitle": "Mandatory choice",
		"cards": cards,
		"kind": "stairway_wall",
	}
	stairway_wall_dilemma_pending = true
	dilemma_requested.emit("The wall is collapsing!", cards)


func resolve_dilemma_choice(card: Variant) -> Dictionary:
	if not has_pending_dilemma():
		return {"ok": false, "message": "No pending dilemma", "combat_result": {}}
	if card == null:
		return {"ok": false, "message": "Invalid card", "combat_result": {}}
	var chosen: Variant = null
	for entry in pending_dilemma.get("cards", []) as Array:
		if entry != null and str(entry.id) == str(card.id):
			chosen = entry
			break
	if chosen == null:
		return {"ok": false, "message": "Card is not part of the dilemma", "combat_result": {}}
	var saved_pending: Dictionary = pending_dilemma.duplicate(true)
	_clear_pending_dilemma()
	var result: Dictionary = activate_card(chosen)
	if not bool(result.get("ok", false)):
		pending_dilemma = saved_pending
		stairway_wall_dilemma_pending = true
		return {
			"ok": false,
			"message": str(result.get("message", "Impossible")),
			"combat_result": {},
		}
	var group: PlayerGroup = get_active_group()
	if group != null:
		group.consumed_group_action_id = str(chosen.id)
		_apply_pending_group_action_stamina_cost(group, chosen)
	var location_advanced: bool = false
	var combat_result: Dictionary = {}
	var kind: int = _card_action_kind(chosen)
	var step_before_choice: int = int(current_step)
	if kind == int(CardDataScript.ActionKind.COMBAT):
		combat_result = _execute_card_combat(_combat_info_from_card(chosen, active_group_index))
		if int(current_step) != step_before_choice:
			location_advanced = true
	elif kind == int(CardDataScript.ActionKind.DEPLACEMENT):
		advance()
		location_advanced = true
	stairway_wall_dilemma_resolved = true
	for entry2 in player_groups:
		(entry2 as PlayerGroup).reset_card_turn_flags()
	cards_state_changed.emit()
	groups_changed.emit()
	save_campaign()
	return {
		"ok": true,
		"message": str(result.get("message", "")),
		"combat_result": combat_result,
		"location_advanced": location_advanced,
	}


func _find_hero_by_id(hero_id: String) -> Hero:
	var hid: String = hero_id.strip_edges()
	if hid == "":
		return null
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if group == null:
			continue
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			if hero != null and str(hero.id) == hid:
				return hero
	if player_hero != null and str(player_hero.id) == hid:
		return player_hero
	return null


func _hero_has_permanent_trait(hero: Hero, trait_id: String) -> bool:
	if hero == null:
		return false
	for entry in hero.get_permanent_traits():
		if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("id", "")) == trait_id:
			return true
	return false


func _add_permanent_trait_to_hero(hero: Hero, trait_data: Dictionary) -> void:
	if hero == null or trait_data.is_empty():
		return
	var tid: String = str(trait_data.get("id", ""))
	if tid != "" and _hero_has_permanent_trait(hero, tid):
		return
	hero.permanent_traits.append(trait_data.duplicate(true))


func _apply_veilleur_action(group: PlayerGroup) -> String:
	var watch: String = night_watch_hero_id.strip_edges()
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	if watch == PRINCE_HERO_ID:
		## Fée : discussion, pas de rêve. Chouette / Caillou : rêve (influencer = non défini).
		if gid == GuardianBonusesLib.ID_FEE:
			return "Watcher's action (Prince): conversation with the Fairy, no dream"
		if gid == GuardianBonusesLib.ID_CHOUETTE or gid == GuardianBonusesLib.ID_CAILLOU:
			event_prince_dreamed = true
			if gid == GuardianBonusesLib.ID_CAILLOU and _roll_theft_chance():
				event_souterrains_theft = true
				return (
					"Watcher's action (Prince): dream; theft reported "
					+ "(amount TBD, gold not removed)"
				)
			return "Watcher's action (Prince): dream of his past"
		return "Watcher's action (Prince): no guardian — no dream defined"
	if watch == TEMP_PLAYER_HERO_ID:
		var choice: String = vampire_watch_choice.strip_edges().to_lower()
		if choice == "":
			return "Watcher's action (Vampire): no choice (call veilleur_vampire_choice)"
		if choice == "chasser":
			if _roll_theft_chance():
				event_souterrains_theft = true
				return (
					"Watcher's action (Vampire): hunt; theft reported "
					+ "(amount TBD, gold not removed)"
				)
			return "Watcher's action (Vampire): hunt with no incident"
		if choice == "prier":
			return "Watcher's action (Vampire): prayer (effect TBD)"
		if choice == "observer":
			var vamp: Hero = _find_hero_by_id(TEMP_PLAYER_HERO_ID)
			if vamp == null and group != null and not group.heroes.is_empty():
				vamp = group.heroes[0] as Hero
			_add_permanent_trait_to_hero(
				vamp,
				{
					"id": TRAIT_ID_VAMPIRE_OBSERVED,
					"name": "Interest in the Prince and Nat",
					"icon_path": "",
					"description": (
						"The vampire watched the Prince and Nat during the watch "
						+ "and now takes a particular interest in them."
					),
				}
			)
			return "Watcher's action (Vampire): observation — permanent passive added"
		return "Watcher's action (Vampire): unknown choice"
	if watch == DOUBLURE_HERO_ID:
		## Montants croyance À définir → flags seulement.
		if gid == GuardianBonusesLib.ID_CHOUETTE:
			event_nat_search = "chouette"
			return "Watcher's action (Nat): seen by the Owl (Belief TBD)"
		if gid == GuardianBonusesLib.ID_FEE:
			event_nat_search = "fee"
			return "Watcher's action (Nat): annoys the Fairy (Belief TBD)"
		if gid == GuardianBonusesLib.ID_CAILLOU:
			event_nat_search = "caillou"
			return "Watcher's action (Nat): the Magic Stone does not really see her"
		event_nat_search = "none"
		return "Watcher's action (Nat): searching (no guardian)"
	return "Watcher's action: no watcher chosen (set_night_watch)"


func _reset_world_state() -> void:
	current_step = Step.CHURCH
	docks_theme = 0
	guardian_id = ""
	scheduled_combat = {}
	last_combat_result = {}
	_last_action_stamina_spent.clear()
	granted_action_card_ids = []
	last_turn_resolution_steps = []
	combat_ended_at_current_location = false
	stairway_combat_fled = false
	stairway_turn_passed = false
	pending_dilemma = {}
	stairway_wall_dilemma_pending = false
	stairway_wall_dilemma_resolved = false
	stairway_shiny_gold_claimed = false
	souterrains_night_active = false
	night_watch_hero_id = ""
	vampire_watch_choice = ""
	pending_night_watch_ui = ""
	pending_veilleur_action = false
	event_souterrains_theft = false
	event_prince_dreamed = false
	event_nat_search = ""
	church_allies_recruited = false
	church_end_cinematic_played = false
	nat_relation = 0
	water_chamber_wizard_arrived_flag = false
	regions = {
		TEMP_START_REGION_ID: Region.new(TEMP_START_REGION_ID, TEMP_START_REGION_NAME),
		TEMP_DOCKS_REGION_ID: Region.new(TEMP_DOCKS_REGION_ID, TEMP_DOCKS_REGION_NAME),
	}
	var start_coord := Coordinate.new(TEMP_START_REGION_ID, TEMP_START_X, TEMP_START_Y)
	player_hero = Hero.new(
		TEMP_PLAYER_HERO_ID,
		TEMP_PLAYER_HERO_NAME,
		_copy_coordinate(start_coord),
		START_HERO_PORTRAIT
	)
	_configure_start_hero(player_hero, "mdps")
	player_hero.gold = 30
	_group_seq = 1
	var group := PlayerGroup.new("group_1", "Group 1", _copy_coordinate(start_coord))
	group.heroes.append(player_hero)
	init_group_food_stock(group)
	player_groups = [group]
	active_group_index = 0
	turn = 1


func _place_player_at_start() -> void:
	if player_hero == null:
		return
	player_hero.coordinate = Coordinate.new(TEMP_START_REGION_ID, TEMP_START_X, TEMP_START_Y)


func _place_player_at_docks() -> void:
	var origin: Coordinate = _player_group_coordinate()
	var docks := Coordinate.new(TEMP_DOCKS_REGION_ID, TEMP_DOCKS_X, TEMP_DOCKS_Y)
	if player_hero != null:
		player_hero.coordinate = _copy_coordinate(docks)
	if origin == null:
		return
	var origin_id: String = origin.region_id
	var origin_x: int = origin.x
	var origin_y: int = origin.y
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if (
			group.coordinate.region_id == origin_id
			and group.coordinate.x == origin_x
			and group.coordinate.y == origin_y
		):
			group.coordinate = _copy_coordinate(docks)


func _active_group_coordinate() -> Coordinate:
	var group: PlayerGroup = get_active_group()
	if group != null:
		return group.coordinate
	return Coordinate.new(TEMP_START_REGION_ID, TEMP_START_X, TEMP_START_Y)


func _player_group_coordinate() -> Coordinate:
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			if hero == player_hero or hero.id == TEMP_PLAYER_HERO_ID:
				return group.coordinate
	return _active_group_coordinate()


func _coords_equal(a: Coordinate, b: Coordinate) -> bool:
	if a == null or b == null:
		return false
	return a.region_id == b.region_id and a.x == b.x and a.y == b.y


func _copy_coordinate(source: Coordinate) -> Coordinate:
	if source == null:
		return Coordinate.new()
	return Coordinate.new(source.region_id, source.x, source.y)


func _find_hero_index(group_index: int, hero_id: String) -> int:
	if group_index < 0 or group_index >= player_groups.size():
		return -1
	var group: PlayerGroup = player_groups[group_index] as PlayerGroup
	for i in range(group.heroes.size()):
		if (group.heroes[i] as Hero).id == hero_id:
			return i
	return -1


func _is_int_like(value: Variant) -> bool:
	return SaveSerializerLib.is_int_like(value)


func group_food_cargo_max(group: PlayerGroup) -> int:
	return GroupFoodDisplayScript.sum_group_cargo(group)


func clamp_group_food(group: PlayerGroup) -> void:
	if group == null:
		return
	var cargo_max: int = group_food_cargo_max(group)
	group.food_stock = clampi(int(group.food_stock), 0, cargo_max)


func init_group_food_stock(group: PlayerGroup) -> void:
	if group == null:
		return
	group.food_stock = group_food_cargo_max(group)


## À sec : plus de stock et bilan de consommation négatif (déclenche Famine au prochain end_turn).
func is_group_out_of_food(group: PlayerGroup) -> bool:
	if group == null:
		return false
	clamp_group_food(group)
	var rate: int = GroupFoodDisplayScript.sum_group_nourriture(group)
	return group.food_stock <= 0 and rate < 0


func _consume_group_food(group: PlayerGroup) -> void:
	if group == null:
		return
	## Un seul passage par end_turn : manque → +1 Famine / membre ; sinon manger → −1 stack.
	var balance: int = GroupFoodDisplayScript.sum_group_nourriture(group)
	var cargo_max: int = group_food_cargo_max(group)
	var stock: int = int(group.food_stock)
	var starving: bool = balance < 0 and stock + balance < 0
	if starving:
		group.food_stock = 0
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			hero.set_famine_stacks(hero.famine_stacks + 1)
			hero.recompute_stats()
	else:
		group.food_stock = clampi(stock + balance, 0, cargo_max)
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			hero.set_famine_stacks(hero.famine_stacks - 1)
			hero.recompute_stats()


func _serialize_used_card_ids() -> Array:
	return SaveSerializerLib.serialize_used_card_ids(self)


func _parse_used_card_ids(raw: Variant) -> Variant:
	return SaveParserLib.parse_used_card_ids(raw)


func _apply_used_card_ids(raw: Variant) -> void:
	SaveParserLib.apply_used_card_ids(self, raw)


func _serialize_food_stock() -> Array:
	return SaveSerializerLib.serialize_food_stock(self)


func _parse_food_stock(raw: Variant) -> Variant:
	return SaveParserLib.parse_food_stock(raw)


func _apply_food_stock(raw: Variant) -> void:
	SaveParserLib.apply_food_stock(self, raw)


func _serialize_bonus_action_used() -> Array:
	return SaveSerializerLib.serialize_bonus_action_used(self)


func _parse_bonus_action_used(raw: Variant) -> Array:
	return SaveParserLib.parse_bonus_action_used(raw)


func _apply_bonus_action_used(raw: Variant) -> void:
	SaveParserLib.apply_bonus_action_used(self, raw)


func _serialize_famine_stacks() -> Array:
	return SaveSerializerLib.serialize_famine_stacks(self)


func _serialize_hero_traits() -> Array:
	return SaveSerializerLib.serialize_hero_traits(self)


func _apply_hero_traits(raw: Variant) -> void:
	SaveParserLib.apply_hero_traits(self, raw)


func _serialize_hero_hp() -> Array:
	return SaveSerializerLib.serialize_hero_hp(self)


func _apply_hero_hp(raw: Variant) -> void:
	SaveParserLib.apply_hero_hp(self, raw)


func _parse_famine_stacks(raw: Variant) -> Array:
	return SaveParserLib.parse_famine_stacks(raw)


func _apply_famine_stacks(bonuses: Variant) -> void:
	SaveParserLib.apply_famine_stacks(self, bonuses)


func _serialize_cargo_bonus() -> Array:
	return SaveSerializerLib.serialize_cargo_bonus(self)


func _parse_cargo_bonus(raw: Variant) -> Array:
	return SaveParserLib.parse_cargo_bonus(raw)


func _apply_cargo_bonus(bonuses: Variant) -> void:
	SaveParserLib.apply_cargo_bonus(self, bonuses)


func _serialize_personnalites() -> Array:
	return SaveSerializerLib.serialize_personnalites(self)


func _parse_personnalites(raw: Variant) -> Array:
	return SaveParserLib.parse_personnalites(raw)


func _apply_personnalites(values: Variant) -> void:
	SaveParserLib.apply_personnalites(self, values)


func _serialize_item_slots() -> Array:
	return SaveSerializerLib.serialize_item_slots(self)


func _sanitize_item_dict(d: Dictionary) -> Dictionary:
	return SaveSerializerLib.sanitize_item_dict(d)


func _parse_item_slots(raw: Variant) -> Array:
	return SaveParserLib.parse_item_slots(self, raw)


func _parse_item_slot_value(value: Variant) -> Variant:
	return SaveParserLib.parse_item_slot_value(value)


func _apply_item_slots(slots_data: Variant) -> void:
	SaveParserLib.apply_item_slots(self, slots_data)


func _serialize_coordinate(coord: Coordinate) -> Dictionary:
	return SaveSerializerLib.serialize_coordinate(coord)


func _parse_coordinate(raw: Variant) -> Coordinate:
	return SaveParserLib.parse_coordinate(self, raw)


func _parse_bool_field(raw: Variant, default_value: bool = false) -> bool:
	return SaveSerializerLib.parse_bool_field(raw, default_value)


func _parse_int_field(raw: Variant, default_value: int) -> int:
	return SaveSerializerLib.parse_int_field(raw, default_value)


func _serialize_relations(relations: Array) -> Array:
	return SaveSerializerLib.serialize_relations(relations)


func _parse_relations(raw: Variant) -> Array:
	return SaveParserLib.parse_relations(raw)


func _parse_croyance(raw: Variant) -> Variant:
	return SaveParserLib.parse_croyance(raw)


func _serialize_stats_dict(source: Dictionary) -> Dictionary:
	return SaveSerializerLib.serialize_stats_dict(source)


func _parse_stats_dict(raw: Variant) -> Dictionary:
	return SaveParserLib.parse_stats_dict(raw)


func _serialize_hero_item_slots(hero: Hero) -> Array:
	return SaveSerializerLib.serialize_hero_item_slots(self, hero)


func _parse_hero_item_slots(raw: Variant) -> Array:
	return SaveParserLib.parse_hero_item_slots(self, raw)


func _serialize_bool_dict(source: Dictionary) -> Dictionary:
	return SaveSerializerLib.serialize_bool_dict(source)


func _parse_bool_dict(raw: Variant) -> Dictionary:
	return SaveParserLib.parse_bool_dict(raw)


func _serialize_hero(hero: Hero) -> Dictionary:
	return SaveSerializerLib.serialize_hero(self, hero)


func _serialize_player_group(group: PlayerGroup) -> Dictionary:
	return SaveSerializerLib.serialize_player_group(self, group)


func _serialize_player_groups() -> Array:
	return SaveSerializerLib.serialize_player_groups(self)


func _parse_hero(raw: Variant) -> Variant:
	return SaveParserLib.parse_hero(self, raw)


func _parse_player_group(raw: Variant) -> Variant:
	return SaveParserLib.parse_player_group(self, raw)


func _parse_player_groups(raw: Variant) -> Variant:
	return SaveParserLib.parse_player_groups(self, raw)


func _parse_active_group_index(raw: Variant) -> int:
	return SaveParserLib.parse_active_group_index(raw)


func _group_seq_from_id(group_id: String) -> int:
	if not group_id.begins_with("group_"):
		return 0
	var suffix: String = group_id.substr(6)
	if suffix.is_valid_int():
		return int(suffix)
	return 0


func _sync_player_hero_from_groups() -> void:
	player_hero = null
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if group == null:
			continue
		for hero_entry in group.heroes:
			var hero: Hero = hero_entry as Hero
			if hero != null and hero.id == TEMP_PLAYER_HERO_ID:
				player_hero = hero
				return
	for entry2 in player_groups:
		var group2: PlayerGroup = entry2 as PlayerGroup
		if group2 == null or group2.heroes.is_empty():
			continue
		player_hero = group2.heroes[0] as Hero
		if player_hero != null:
			return


func _sync_group_seq_from_groups() -> void:
	var max_n: int = 1
	for entry in player_groups:
		var group: PlayerGroup = entry as PlayerGroup
		if group == null:
			continue
		max_n = maxi(max_n, _group_seq_from_id(str(group.id)))
	_group_seq = maxi(_group_seq, max_n)


func _try_restore_player_groups(save_data: Dictionary) -> bool:
	return SaveParserLib.try_restore_player_groups(self, save_data)


func _reapply_saved_group_runtime(raw_groups: Variant) -> void:
	SaveParserLib.reapply_saved_group_runtime(self, raw_groups)


func _read_save_data() -> Variant:
	return SaveParserLib.read_save_data(self)
