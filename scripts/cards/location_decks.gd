class_name LocationDecks
extends RefCounted

## Cartes affichées par lieu (étape GameState.Step).
## Un lieu sans entrée dans HAND_SET_STEPS → main vide (pas de Voyage / bonus / accordées).

const CardDataScript := preload("res://scripts/cards/card_data.gd")

const TRAVEL_ART_GENERIC := "res://assets/cards/icon_travel_white.png"
const TRAVEL_ART_BY_DESTINATION := {
	"church": "res://assets/cards/travel_church.png",
	"stairway": "res://assets/cards/travel_stairway.png",
	"water_chamber": "res://assets/cards/travel_water_chamber.png",
	"souterrains": "res://assets/cards/travel_souterrains.png",
	"docks": "res://assets/cards/travel_docks.png",
}

const ART_B00009 := "res://assets/cards/card_b00009.png"
const ART_B00010 := "res://assets/cards/card_b00010.png"
const ART_B00011 := "res://assets/cards/card_b00011.png"
const ART_B00012 := "res://assets/cards/card_b00012.png"
const ART_B00018 := "res://assets/cards/card_b00018.png"
const ART_C00020 := "res://assets/cards/card_c00020.png"
const ART_C00021 := "res://assets/cards/card_c00021.png"
const ART_C00025 := "res://assets/cards/card_c00025.png"
const ART_C00026 := "res://assets/cards/card_c00026.png"
const ART_C00029 := "res://assets/cards/card_c00029.png"
const ART_C00030 := "res://assets/cards/card_c00030.png"
const ART_FIN_DU_TOUR := "res://assets/cards/card_fin_du_tour.png"
const CARD_ID_WATER_WAIT := "water_wait"
const ART_REPERER_QUAIS := "res://assets/cards/card_reperer_quais.png"
const ART_NEGOCIER_PASSAGE := "res://assets/cards/card_negocier_passage.png"
const ART_CHARGER_PROVISIONS := "res://assets/cards/card_charger_provisions.png"

## Lieux avec un set défini (Église, Escalier, Salle d'eau, Souterrains, Docks).
static func has_defined_hand(step: Variant) -> bool:
	match int(step):
		int(GameState.Step.CHURCH), int(GameState.Step.STAIRWAY), int(GameState.Step.WATER_CHAMBER), int(GameState.Step.SOUTERRAINS), int(GameState.Step.DOCKS):
			return true
		_:
			return false


static func build_hand(step: Variant) -> Array:
	var step_i: int = int(step)
	if not has_defined_hand(step_i):
		return []
	var cards: Array = _cards_for_defined_step(step_i)
	_append_voyage_card(cards, step_i)
	_append_granted_action_cards(cards)
	return cards


static func _cards_for_defined_step(step_i: int) -> Array:
	match step_i:
		int(GameState.Step.CHURCH):
			## Ne pas modifier ChurchDeck.build_example_hand (utilisé tel quel par des tests).
			return ChurchDeck.build_example_hand()
		int(GameState.Step.STAIRWAY):
			return _build_stairway_hand()
		int(GameState.Step.WATER_CHAMBER):
			return _build_water_chamber_hand()
		int(GameState.Step.SOUTERRAINS):
			return _build_souterrains_hand()
		int(GameState.Step.DOCKS):
			return _build_docks_hand()
		_:
			return []


## Image de voyage selon la destination suivante ; repli générique si inconnue / sans art.
static func travel_art_path_for_destination(destination_id: String) -> String:
	var key: String = destination_id.strip_edges().to_lower()
	if TRAVEL_ART_BY_DESTINATION.has(key):
		var path: String = str(TRAVEL_ART_BY_DESTINATION[key])
		if path != "" and ResourceLoader.exists(path):
			return path
	return TRAVEL_ART_GENERIC


## Id de destination pour une étape ("" si hors parcours).
static func destination_id_for_step(step: Variant) -> String:
	match int(step):
		int(GameState.Step.CHURCH):
			return "church"
		int(GameState.Step.STAIRWAY):
			return "stairway"
		int(GameState.Step.WATER_CHAMBER):
			return "water_chamber"
		int(GameState.Step.SOUTERRAINS):
			return "souterrains"
		int(GameState.Step.DOCKS):
			return "docks"
		_:
			return ""


## Lieu suivant selon STEP_ORDER ("" aux Docks : pas d'avance).
static func next_destination_id(step: Variant) -> String:
	var gs: Node = _game_state()
	if gs != null and gs.has_method("next_step_in_order"):
		var next_step: Variant = gs.call("next_step_in_order", step)
		if int(next_step) == int(step):
			return ""
		return destination_id_for_step(next_step)
	## Repli sans autoload : miroir de GameState.STEP_ORDER.
	var order: Array[int] = [
		int(GameState.Step.CHURCH),
		int(GameState.Step.STAIRWAY),
		int(GameState.Step.WATER_CHAMBER),
		int(GameState.Step.SOUTERRAINS),
		int(GameState.Step.DOCKS),
	]
	var idx: int = order.find(int(step))
	if idx < 0 or idx >= order.size() - 1:
		return ""
	return destination_id_for_step(order[idx + 1])


## Carte verte générique « Voyage » (DEPLACEMENT via Category.TRAVEL).
static func make_voyage(destination_id: String = "") -> CardData:
	var card: CardData = _make_green(
		"voyage",
		"Travel",
		"The group sets out toward the next location.",
		"",
		"",
		CardDataScript.Category.TRAVEL,
		[]
	)
	card.art_path = travel_art_path_for_destination(destination_id)
	return card


## Église : carte MYSTERE « Fin du tour » (DEPLACEMENT explicite, sans mention Voyage).
static func make_fin_du_tour() -> CardData:
	var card: CardData = _make_green(
		"fin_du_tour",
		"End of Turn",
		"",
		"",
		"",
		CardDataScript.Category.MYSTERE,
		[]
	)
	card.art_path = ART_FIN_DU_TOUR
	card.set_action_kind(CardDataScript.ActionKind.DEPLACEMENT)
	return card


static func _append_voyage_card(cards: Array, step_i: int) -> void:
	if step_i == int(GameState.Step.CHURCH):
		_append_fin_du_tour_card(cards)
		return
	for entry in cards:
		if entry != null and str(entry.id) == "voyage":
			return
	## Escalier / Salle d'eau / Souterrains ajoutent déjà leur Voyage dans le build dédié.
	if (
		step_i == int(GameState.Step.STAIRWAY)
		or step_i == int(GameState.Step.WATER_CHAMBER)
		or step_i == int(GameState.Step.SOUTERRAINS)
	):
		return
	## Docks (fin de parcours) : next_destination_id == "" → pas de carte Voyage morte.
	var dest: String = next_destination_id(step_i)
	if dest == "":
		return
	cards.append(make_voyage(dest))


static func _append_fin_du_tour_card(cards: Array) -> void:
	for entry in cards:
		if entry != null and str(entry.id) == "fin_du_tour":
			return
	cards.append(make_fin_du_tour())


## Cartes accordées (ex. combat_gardien_fee) en fin de main, sans doublon d'id.
static func _append_granted_action_cards(cards: Array) -> void:
	## Accès via arbre : évite les soucis de compile (--script / preload) sur l'autoload.
	var gs: Node = _game_state()
	if gs == null or not gs.has_method("get_granted_action_cards"):
		return
	var existing: Dictionary = {}
	for entry in cards:
		if entry == null:
			continue
		existing[str(entry.id)] = true
	for granted in gs.call("get_granted_action_cards") as Array:
		if granted == null:
			continue
		var gid: String = str(granted.id)
		if existing.has(gid):
			continue
		cards.append(granted)
		existing[gid] = true


static func _game_state() -> Node:
	var tree: MainLoop = Engine.get_main_loop()
	if tree == null or not (tree is SceneTree):
		return null
	return (tree as SceneTree).root.get_node_or_null("/root/GameState")


static func _was_card_used(card_id: String) -> bool:
	var gs: Node = _game_state()
	if gs != null and gs.has_method("was_card_used"):
		return bool(gs.call("was_card_used", card_id))
	return false


static func _flag_bool(prop: String) -> bool:
	var gs: Node = _game_state()
	if gs == null:
		return false
	return bool(gs.get(prop))


## Escalier (Page) : B00009/10/11, Voyage. C00020/C00021 : overlay de dilemme, pas la main.
static func _build_stairway_hand() -> Array:
	var cards: Array = []
	## Mur déjà cassé après le combat du Squelette : la carte n'a plus d'objet.
	if not _was_card_used("C00020"):
		cards.append(_make_stairway_fouille_niches())
	cards.append(_make_stairway_question_mission())
	cards.append(_make_stairway_question_nat())
	cards.append(make_voyage(next_destination_id(GameState.Step.STAIRWAY)))
	return cards


## Cartes du dilemme d'effondrement du mur (Combat / Fuite), format existant.
static func make_stairway_dilemma_cards() -> Array:
	return [_make_stairway_combat(), _make_stairway_flee()]


## Cartes de choix du veilleur (héros autorisés par set_night_watch).
static func make_night_watch_choice_cards() -> Array:
	var cards: Array = []
	cards.append(
		_make_night_choice_card(
			GameState.PRINCE_HERO_ID,
			GameState.PRINCE_HERO_NAME,
			GameState.PRINCE_HERO_PORTRAIT
		)
	)
	cards.append(
		_make_night_choice_card(
			GameState.TEMP_PLAYER_HERO_ID,
			GameState.TEMP_PLAYER_HERO_NAME,
			GameState.START_HERO_PORTRAIT
		)
	)
	cards.append(
		_make_night_choice_card(
			GameState.DOUBLURE_HERO_ID,
			GameState.DOUBLURE_HERO_NAME,
			GameState.DOUBLURE_HERO_PORTRAIT
		)
	)
	return cards


## Cartes de choix vampire B00019 : Chasser / Prier / Observer.
static func make_vampire_watch_choice_cards() -> Array:
	var cards: Array = []
	cards.append(_make_night_choice_card("chasser", "Hunt", ""))
	cards.append(_make_night_choice_card("prier", "Pray", ""))
	cards.append(_make_night_choice_card("observer", "Observe", ""))
	return cards


static func _make_night_choice_card(p_id: String, p_name: String, p_portrait: String) -> CardData:
	var card: CardData = _make_green(
		p_id,
		p_name,
		"",
		"",
		"",
		CardDataScript.Category.MYSTERE,
		[]
	)
	if p_portrait != "":
		card.portrait_path = p_portrait
		card.art_path = p_portrait
	return card


static func _make_stairway_fouille_niches() -> CardData:
	## B00009 — id conservé fouille_niches ; bonus Trésor ; effet neutre (pas +10 or).
	var card: CardData = _make_bonus(
		"fouille_niches",
		"Stop Nat from searching the niches",
		"a shiny object catches Nat's attention, but the wall doesn't look very solid",
		"",
		"stairway_prevent_nat",
		CardDataScript.Category.INTERDICTION,
		[]
	)
	card.art_path = ART_B00009
	return card


static func _make_stairway_question_mission() -> CardData:
	var card: CardData = _make_bonus(
		"B00010",
		"Ask about the mission",
		"Ask about the mission.",
		"",
		"stairway_ask_mission",
		CardDataScript.Category.MYSTERE,
		[]
	)
	card.art_path = ART_B00010
	return card


static func _make_stairway_question_nat() -> CardData:
	var card: CardData = _make_bonus(
		"B00011",
		"Ask who the little one is",
		"Ask who the little one is.",
		"",
		"stairway_ask_nat",
		CardDataScript.Category.MYSTERE,
		[]
	)
	card.art_path = ART_B00011
	return card


static func _make_stairway_combat() -> CardData:
	## C00020 — combat squelette : déclenchement minimal (pas de profil ennemi).
	var card: CardData = _make_green(
		"C00020",
		"Combat",
		"Combat against a skeleton.",
		"",
		"stairway_combat",
		CardDataScript.Category.COMBAT,
		[]
	)
	card.art_path = ART_C00020
	return card


static func _make_stairway_flee() -> CardData:
	## C00021 Fuite : Travel → lieu suivant + flag fuite Escalier.
	var card: CardData = _make_green(
		"C00021",
		"Flee",
		"if the wall collapses and Nat was not stopped, an alternative to combat",
		"",
		"stairway_flee",
		CardDataScript.Category.TRAVEL,
		[]
	)
	card.art_path = ART_C00021
	return card


## Carte Wait : attendre un tour (style Fin du tour — seul visuel « passer le tour » du projet).
static func make_water_wait() -> CardData:
	var card: CardData = _make_green(
		CARD_ID_WATER_WAIT,
		"Wait",
		"Wait one turn in the Water Chamber.",
		"",
		"water_wait",
		CardDataScript.Category.MYSTERE,
		[]
	)
	card.art_path = ART_FIN_DU_TOUR
	card.set_action_kind(CardDataScript.ActionKind.STATS)
	return card


## Salle d'eau (Page) : Wait, B00012 si fuite, C00025/26 si questions non posées, Voyage.
static func _build_water_chamber_hand() -> Array:
	var cards: Array = []
	cards.append(make_water_wait())
	if _flag_bool("stairway_combat_fled"):
		var b00012: CardData = _make_bonus(
			"B00012",
			"Throw Nat into the pool",
			"Nat is thrown into the pool and retrieves something from the bottom.",
			"Loyalty with Nat −5. She brings back +1 gem or +15 gold.",
			"water_nat_pool",
			CardDataScript.Category.MYSTERE,
			["−5 Nat loyalty", "+1 Gem or +15 Gold"]
		)
		b00012.art_path = ART_B00012
		cards.append(b00012)
	if not _was_card_used("B00010"):
		var c00025: CardData = _make_green(
			"C00025",
			"Ask about the mission",
			"Available only if the question about the mission has not already been asked before arriving at the Water Chamber.",
			"",
			"stairway_ask_mission",
			CardDataScript.Category.MYSTERE,
			[]
		)
		c00025.art_path = ART_C00025
		cards.append(c00025)
	if not _was_card_used("B00011"):
		cards.append(_make_water_question_nat())
	## C00015 Voyage : Tour 4 (verrou géré dans GameState), pas « après combat ».
	cards.append(make_voyage(next_destination_id(GameState.Step.WATER_CHAMBER)))
	return cards


## C00026 : art C00026 si B00012 déjà jouée, sinon repli B00011.
static func _make_water_question_nat() -> CardData:
	var card: CardData = _make_green(
		"C00026",
		"Ask who Nat is",
		"Available only if the question about who Nat is has not already been asked before arriving at the Water Chamber.",
		"",
		"stairway_ask_nat",
		CardDataScript.Category.MYSTERE,
		[]
	)
	if _was_card_used("B00012"):
		card.art_path = ART_C00026
	else:
		card.art_path = ART_B00011
	return card


## Les Souterrains : entrée ou nuit (après Camper).
static func _build_souterrains_hand() -> Array:
	var cards: Array = []
	if _flag_bool("souterrains_night_active"):
		cards.append(
			_make_bonus(
				"B00019",
				"Watcher's action",
				"Whoever is on watch chooses a bonus action.",
				"",
				"veilleur_action",
				CardDataScript.Category.MYSTERE,
				[]
			)
		)
		var c00030: CardData = _make_green(
			"C00030",
			"End the night",
			"Ends the night in the Underground so the journey can resume at dawn.",
			"",
			"souterrains_end_night",
			CardDataScript.Category.UPGRADE,
			[]
		)
		c00030.art_path = ART_C00030
		cards.append(c00030)
		return cards

	cards.append(
		_make_green(
			"C00028",
			"Continue to the Docks",
			"It's late; traveling at night will be tiring and riskier.",
			"",
			"",
			CardDataScript.Category.TRAVEL,
			[]
		)
	)
	var continuer: CardData = cards[cards.size() - 1] as CardData
	continuer.art_path = travel_art_path_for_destination("docks")

	var c00029: CardData = _make_green(
		"C00029",
		"Camp and sleep in the Underground",
		"Rest here for the night. Choose who stays on watch.",
		"",
		"souterrains_camp",
		CardDataScript.Category.UPGRADE,
		[]
	)
	c00029.art_path = ART_C00029
	cards.append(c00029)
	var b00018: CardData = _make_bonus(
		"B00018",
		"Eat a little something",
		"A small snack for one hero.",
		"Uses 1 ration if the group has food; otherwise a free nibble. Restores 15% HP and +10 Stamina to that hero.",
		"souterrains_snack",
		CardDataScript.Category.UPGRADE,
		["+15% HP", "+10 Stamina"]
	)
	b00018.art_path = ART_B00018
	b00018.needs_target = true
	b00018.max_targets = 1
	b00018.is_consumable = true
	cards.append(b00018)
	## C00027 Voyage vers les Docks : seulement après C00030, nuit terminée.
	if _c00027_unlocked():
		cards.append(_make_c00027_travel_docks())
	return cards


static func _c00027_unlocked() -> bool:
	var gs: Node = _game_state()
	if gs == null:
		return false
	if int(gs.get("current_step")) != int(GameState.Step.SOUTERRAINS):
		return false
	if bool(gs.get("souterrains_night_active")):
		return false
	if gs.has_method("was_card_used"):
		return bool(gs.call("was_card_used", "C00030"))
	return false


static func _make_c00027_travel_docks() -> CardData:
	var card: CardData = _make_green(
		"C00027",
		"Travel to the Docks",
		"After the night, the group sets out toward the Docks.",
		"",
		"",
		CardDataScript.Category.TRAVEL,
		[]
	)
	card.art_path = travel_art_path_for_destination("docks")
	return card


## valeurs provisoires (équilibrage à confirmer par Anthony)
static func _build_docks_hand() -> Array:
	var cards: Array = []
	var reperer: CardData = _make_green(
		"reperer_quais",
		"Scout the piers",
		"Scout the piers to be better prepared.",
		"Restores +10 Stamina to each hero in the active group (capped).",
		"stamina_group_10",
		CardDataScript.Category.TRAVEL,
		["+10 Stamina"]
	)
	reperer.art_path = ART_REPERER_QUAIS
	cards.append(reperer)
	var nego: CardData = _make_green(
		"negocier_passage",
		"Negotiate passage",
		"A quick negotiation on the pier.",
		"+15 gold to the leader of the active group.",
		"gold_leader_15",
		CardDataScript.Category.MARCHAND,
		["+15 Gold"]
	)
	nego.art_path = ART_NEGOCIER_PASSAGE
	cards.append(nego)
	var charger: CardData = _make_green(
		"charger_provisions",
		"Load the supplies",
		"We load what we need for the journey ahead.",
		"+5 Cargo to each hero in the active group.",
		"cargo_group_5",
		CardDataScript.Category.MARCHAND,
		["+5 Cargo"]
	)
	charger.art_path = ART_CHARGER_PROVISIONS
	cards.append(charger)
	_append_common_bonuses(cards)
	return cards


static func _make_green(
	p_id: String,
	p_name: String,
	p_description: String,
	p_detail: String,
	p_effect_id: String,
	p_category: int,
	p_chips: Array = []
) -> CardData:
	var card: CardData = CardDataScript.new(
		p_id,
		p_name,
		CardDataScript.CardType.GROUP_ACTION,
		p_description,
		p_detail,
		0,
		p_effect_id,
		"Use",
		p_category
	)
	card.portrait_path = ""
	card.show_plus_badge = false
	var chips: Array[String] = []
	for entry in p_chips:
		chips.append(str(entry))
	card.effect_chips = chips
	return card


static func _make_bonus(
	p_id: String,
	p_name: String,
	p_description: String,
	p_detail: String,
	p_effect_id: String,
	p_category: int,
	p_chips: Array = []
) -> CardData:
	var card: CardData = CardDataScript.new(
		p_id,
		p_name,
		CardDataScript.CardType.BONUS,
		p_description,
		p_detail,
		0,
		p_effect_id,
		"Activate",
		p_category
	)
	card.portrait_path = ""
	card.show_plus_badge = false
	var chips: Array[String] = []
	for entry in p_chips:
		chips.append(str(entry))
	card.effect_chips = chips
	return card


## Repas / Gourde : même source que l'Église (ChurchDeck.make_*).
static func _append_common_bonuses(cards: Array) -> void:
	cards.append(ChurchDeck.make_repas())
	cards.append(ChurchDeck.make_gourde())
