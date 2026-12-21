extends RefCounted
class_name DialogueLines

## English gameplay lines for DialogueBubble. Speaker tone follows the active guardian.

const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")

const KEY_CARD_IDS: Dictionary = {
	"C00021": true,
	"voyage": true,
	"C00015": true,
	"C00027": true,
	"C00028": true,
	"C00029": true,
	"B00019": true,
}


static func location_name(step: int) -> String:
	match step:
		int(GameState.Step.CHURCH):
			return "Church"
		int(GameState.Step.STAIRWAY):
			return "Stairway"
		int(GameState.Step.WATER_CHAMBER):
			return "Water Chamber"
		int(GameState.Step.SOUTERRAINS):
			return "Underground"
		int(GameState.Step.DOCKS):
			return "Docks"
		_:
			return "this place"


static func location_line(step: int, guardian_id: String) -> String:
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	match step:
		int(GameState.Step.CHURCH):
			return _church_line(gid)
		int(GameState.Step.STAIRWAY):
			return _stairway_line(gid)
		int(GameState.Step.WATER_CHAMBER):
			return _water_chamber_line(gid)
		int(GameState.Step.SOUTERRAINS):
			return _underground_line(gid)
		int(GameState.Step.DOCKS):
			return _docks_line(gid)
		_:
			return _leader_or_guardian(
				gid,
				"We have arrived. Stay together.",
				"Hoot. We have arrived.",
				"We have arrived. Stay alert.",
				"Arrived. Stone notices the ground."
			)


const VOICE_DIR := "res://assets/audio/voices/"
const VOICE_C00020_CHOUETTE := VOICE_DIR + "C00020_combat_chouette_Altair.mp3"
const VOICE_C00020_CAILLOU := VOICE_DIR + "C00020_combat_caillou_Helios.mp3"
const VOICE_C00020_FEE := VOICE_DIR + "C00020_combat_fee_Eve.mp3"
const VOICE_C00021_CHOUETTE := VOICE_DIR + "C00021_flee_chouette_Altair.mp3"
const VOICE_C00021_CAILLOU := VOICE_DIR + "C00021_flee_caillou_Helios.mp3"
const VOICE_C00021_FEE := VOICE_DIR + "C00021_flee_fee_Eve.mp3"
const VOICE_FEE_INTRO := VOICE_DIR + "card_fee_intro_Eve.mp3"
const VOICE_CAILLOU_INTRO := VOICE_DIR + "card_caillou_intro_Helios.mp3"
const VOICE_CHOUETTE_INTRO := VOICE_DIR + "card_chouette_intro_Altair.mp3"
const VOICE_WELCOME_CHOUETTE := VOICE_DIR + "welcome_chouette_Altair.mp3"
const VOICE_FEE_COMBAT := VOICE_DIR + "card_fee_combat_Eve.mp3"
const VOICE_CHOUETTE_COMBAT := VOICE_DIR + "card_chouette_combat_Altair.mp3"
const VOICE_CAILLOU_COMBAT := VOICE_DIR + "card_caillou_combat_Helios.mp3"
const VOICE_REPAS_FEE := VOICE_DIR + "card_repas_Eve.mp3"
const VOICE_REPAS_CHOUETTE := VOICE_DIR + "card_repas_Altair.mp3"
const VOICE_REPAS_CAILLOU := VOICE_DIR + "card_repas_Helios.mp3"
const VOICE_GOURDE_FEE := VOICE_DIR + "card_gourde_fee_Eve.mp3"
const VOICE_GOURDE_CHOUETTE := VOICE_DIR + "card_gourde_chouette_Altair.mp3"
const VOICE_GOURDE_CAILLOU := VOICE_DIR + "card_gourde_caillou_Helios.mp3"
const VOICE_VOYAGE_EGLISE_CHOUETTE := VOICE_DIR + "voyage_eglise_chouette_Altair.mp3"
const VOICE_VOYAGE_EGLISE_FEE := VOICE_DIR + "voyage_eglise_fee_Eve.mp3"
const VOICE_SKELETON_WALL_CHOUETTE := VOICE_DIR + "skeleton_wall_chouette_Altair.mp3"
const VOICE_SKELETON_WALL_CAILLOU := VOICE_DIR + "skeleton_wall_caillou_Helios.mp3"
const VOICE_SKELETON_WALL_FEE := VOICE_DIR + "skeleton_wall_fee_Eve.mp3"
const VOICE_B00009_CHOUETTE := VOICE_DIR + "B00009_chouette_Altair.mp3"
const VOICE_B00009_CAILLOU := VOICE_DIR + "B00009_caillou_Helios.mp3"
const VOICE_B00009_FEE := VOICE_DIR + "B00009_fee_Eve.mp3"
const VOICE_B00010_CHOUETTE := VOICE_DIR + "B00010_chouette_Altair.mp3"
const VOICE_B00010_CAILLOU := VOICE_DIR + "B00010_caillou_Helios.mp3"
const VOICE_B00010_FEE := VOICE_DIR + "B00010_fee_Eve.mp3"
const VOICE_B00011_CHOUETTE := VOICE_DIR + "B00011_chouette_Altair.mp3"
const VOICE_B00011_CAILLOU := VOICE_DIR + "B00011_caillou_Helios.mp3"
const VOICE_B00011_FEE := VOICE_DIR + "B00011_fee_Eve.mp3"
const COMBAT_CARD_ID_FEE := "combat_gardien_fee"
const COMBAT_CARD_ID_CHOUETTE := "combat_gardien_chouette"
const COMBAT_CARD_ID_CAILLOU := "combat_gardien_caillou"
const REPAS_CARD_ID := "repas"
const GOURDE_CARD_ID := "gourde"
## Voyage Église : carte Fin du tour (pas d'id « voyage » à l'Église).
const VOYAGE_EGLISE_CARD_ID := "fin_du_tour"
const B00009_CARD_ID := "fouille_niches"
const B00009_ALIAS_ID := "B00009"
const B00010_CARD_ID := "B00010"
const B00011_CARD_ID := "B00011"


## Réplique Squelette : déclenchée quand le mur de l'Escalier s'effondre.
static func skeleton_wall_line(guardian_id: String) -> String:
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	return _leader_or_guardian(
		gid,
		"A skeleton. This means combat.",
		"Magic bones, fight.",
		"A skeleton hidden inside a wall. Careful, prepare for combat.",
		"Should I break this skeleton up?"
	)


static func skeleton_wall_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_SKELETON_WALL_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_SKELETON_WALL_CAILLOU
		GuardianBonusesLib.ID_FEE:
			return VOICE_SKELETON_WALL_FEE
		_:
			return ""


## Textes validés C00020 / C00021 à l'inspection du dilemme Escalier.
static func stairway_dilemma_guardian_line(card_id: String, guardian_id: String) -> String:
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	if card_id == "C00020":
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return "Hoo! Hoo!"
			GuardianBonusesLib.ID_CAILLOU:
				return "What's the sound of breaking bones?"
			GuardianBonusesLib.ID_FEE:
				return "It's three versus one. The odds are in your favor."
			_:
				return ""
	if card_id == "C00021":
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return "Hoo! Hoo! Hoo!?"
			GuardianBonusesLib.ID_CAILLOU:
				return "We can just run? No?"
			GuardianBonusesLib.ID_FEE:
				return "Pretty sure you're running faster than that skeleton."
			_:
				return ""
	return ""


static func stairway_dilemma_voice_path(card_id: String, guardian_id: String) -> String:
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	if card_id == "C00020":
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return VOICE_C00020_CHOUETTE
			GuardianBonusesLib.ID_CAILLOU:
				return VOICE_C00020_CAILLOU
			GuardianBonusesLib.ID_FEE:
				return VOICE_C00020_FEE
			_:
				return ""
	if card_id == "C00021":
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return VOICE_C00021_CHOUETTE
			GuardianBonusesLib.ID_CAILLOU:
				return VOICE_C00021_CAILLOU
			GuardianBonusesLib.ID_FEE:
				return VOICE_C00021_FEE
			_:
				return ""
	return ""


## Voix à l'inspection. C00020/C00021 : vide hors dilemme. Caillou Voyage Église : vide.
static func inspect_card_voice_path(card: Variant, guardian_id: String) -> String:
	if card == null:
		return ""
	var card_id: String = str(card.get("id"))
	var choice_gid: String = GuardianBonusesLib.guardian_id_for_card(card_id)
	match choice_gid:
		GuardianBonusesLib.ID_FEE:
			return VOICE_FEE_INTRO
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_CAILLOU_INTRO
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_CHOUETTE_INTRO
		_:
			pass
	match card_id:
		COMBAT_CARD_ID_FEE:
			return VOICE_FEE_COMBAT
		COMBAT_CARD_ID_CHOUETTE:
			return VOICE_CHOUETTE_COMBAT
		COMBAT_CARD_ID_CAILLOU:
			return VOICE_CAILLOU_COMBAT
		REPAS_CARD_ID:
			return repas_voice_path(guardian_id)
		GOURDE_CARD_ID:
			return gourde_voice_path(guardian_id)
		VOYAGE_EGLISE_CARD_ID:
			return voyage_eglise_voice_path(guardian_id)
		B00009_CARD_ID, B00009_ALIAS_ID:
			return b00009_voice_path(guardian_id)
		B00010_CARD_ID:
			return b00010_voice_path(guardian_id)
		B00011_CARD_ID:
			return b00011_voice_path(guardian_id)
		_:
			return ""


static func gourde_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_FEE:
			return VOICE_GOURDE_FEE
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_GOURDE_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_GOURDE_CAILLOU
		_:
			return ""


static func voyage_eglise_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_VOYAGE_EGLISE_CHOUETTE
		GuardianBonusesLib.ID_FEE:
			return VOICE_VOYAGE_EGLISE_FEE
		_:
			return ""


static func b00009_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_B00009_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_B00009_CAILLOU
		GuardianBonusesLib.ID_FEE:
			return VOICE_B00009_FEE
		_:
			return ""


static func b00010_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_B00010_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_B00010_CAILLOU
		GuardianBonusesLib.ID_FEE:
			return VOICE_B00010_FEE
		_:
			return ""


static func b00011_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_B00011_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_B00011_CAILLOU
		GuardianBonusesLib.ID_FEE:
			return VOICE_B00011_FEE
		_:
			return ""


static func repas_voice_path(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_FEE:
			return VOICE_REPAS_FEE
		GuardianBonusesLib.ID_CHOUETTE:
			return VOICE_REPAS_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return VOICE_REPAS_CAILLOU
		_:
			return ""


## Bienvenue : Chouette seulement. Fée et Caillou restent en silence.
static func guardian_welcome_voice_path(guardian_id: String) -> String:
	if GuardianBonusesLib.normalize(guardian_id) == GuardianBonusesLib.ID_CHOUETTE:
		return VOICE_WELCOME_CHOUETTE
	return ""


static func guardian_welcome(guardian_id: String) -> String:
	match GuardianBonusesLib.normalize(guardian_id):
		GuardianBonusesLib.ID_CHOUETTE:
			return "Hoot. I will keep watch with you."
		GuardianBonusesLib.ID_FEE:
			return ""
		GuardianBonusesLib.ID_CAILLOU:
			return ""
		_:
			return ""


static func is_key_card(card: Variant) -> bool:
	if card == null:
		return false
	## Cartes gardien : la fiche suffit, pas de bulle doublon à la sélection.
	if bool(card.get("show_plus_badge")) and str(card.get("guardian_name")).strip_edges() != "":
		return false
	var card_id: String = str(card.get("id"))
	if KEY_CARD_IDS.has(card_id):
		return true
	var category: int = int(card.get("category"))
	if category == int(CardData.Category.TRAVEL):
		return true
	return false


static func inspect_card_line(card: Variant, guardian_id: String) -> String:
	if card == null:
		return ""
	var gid: String = GuardianBonusesLib.normalize(guardian_id)
	var card_id: String = str(card.get("id"))
	var vague1_line: String = _vague1_inspect_line(card_id, gid)
	if vague1_line != "":
		return vague1_line
	if _is_vague1_inspect_card(card_id):
		return ""
	if not is_key_card(card):
		return ""
	if bool(card.get("show_plus_badge")) and str(card.get("guardian_name")).strip_edges() != "":
		return _leader_or_guardian(
			gid,
			"A guardian card. Read it, then choose one.",
			"Hoot. A guardian. Choose with care.",
			"A guardian. Read the card, then decide.",
			"A guardian card. Choose one."
		)
	if card_id == "C00021":
		return _leader_or_guardian(
			gid,
			"Fleeing is an option if the wall gives way.",
			"Hoot. Fleeing may be wiser.",
			"If the wall collapses, flee if needed.",
			"The wall may fall. Fleeing is an option."
		)
	if card_id == "B00019" or card_id == "C00029":
		return _leader_or_guardian(
			gid,
			"Night watch. Someone must stay awake.",
			"Hoot. Someone must keep watch.",
			"Choose who stays on watch tonight.",
			"Watch. Someone stays awake."
		)
	return _leader_or_guardian(
		gid,
		"Travel. This takes the group to the next location.",
		"Hoot. Travel to the next location.",
		"Travel. We move to the next location.",
		"Travel. Next location."
	)


static func _is_vague1_inspect_card(card_id: String) -> bool:
	return (
		card_id == GOURDE_CARD_ID
		or card_id == VOYAGE_EGLISE_CARD_ID
		or card_id == B00009_CARD_ID
		or card_id == B00009_ALIAS_ID
		or card_id == B00010_CARD_ID
		or card_id == B00011_CARD_ID
	)


## Textes validés Vague 1 à l'inspection. Caillou Voyage Église : texte Voyage existant.
static func _vague1_inspect_line(card_id: String, gid: String) -> String:
	if card_id == GOURDE_CARD_ID:
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return "Food stock."
			GuardianBonusesLib.ID_CAILLOU:
				return "I can store extra food in this."
			GuardianBonusesLib.ID_FEE:
				return "You can expand your food reserves with this."
			_:
				return ""
	if card_id == VOYAGE_EGLISE_CARD_ID:
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return "Flap."
			GuardianBonusesLib.ID_FEE:
				return "You should keep walking."
			GuardianBonusesLib.ID_CAILLOU:
				return "Travel. Next location."
			_:
				return ""
	if card_id == B00009_CARD_ID or card_id == B00009_ALIAS_ID:
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return "Small human seeking shiny trinket in frail stone wall. Might fall."
			GuardianBonusesLib.ID_CAILLOU:
				return "This small girl following the father priest is trying to find something in the wall. Maybe I should stop her."
			GuardianBonusesLib.ID_FEE:
				return "The small girl climbing the wall for shiny thing might fall. But be careful, maybe do something. Maybe stop her."
			_:
				return ""
	if card_id == B00010_CARD_ID:
		match gid:
			GuardianBonusesLib.ID_CHOUETTE:
				return "Where do we go ?"
			GuardianBonusesLib.ID_CAILLOU:
				return "Maybe I should know why, where we're going."
			GuardianBonusesLib.ID_FEE:
				return "You should ask where we're going. Aren't you curious where we're going? Because I am."
			_:
				return ""
	if card_id == B00011_CARD_ID:
		match gid:
			GuardianBonusesLib.ID_CAILLOU:
				return "Who is that little girl following us? Maybe I should ask."
			GuardianBonusesLib.ID_CHOUETTE:
				return "Hoot. Small human follows the priest. Who is she?"
			GuardianBonusesLib.ID_FEE:
				return "You should ask who the little one is. It helps to know who travels with you."
			_:
				return ""
	return ""


static func _church_line(gid: String) -> String:
	return _leader_or_guardian(
		gid,
		"The Church is quiet. We should choose a guardian before leaving.",
		"Hoot. The Church. A good place to begin.",
		"The Church. Choose a guardian, then we leave.",
		"Church. Quiet. Choose, then go."
	)


static func _stairway_line(gid: String) -> String:
	return _leader_or_guardian(
		gid,
		"The Stairway. Stay together and watch the wall.",
		"Hoot. These stairs. Keep close.",
		"The Stairway. Mind the wall, and keep moving.",
		"Stairs and a thin wall. I notice stone."
	)


static func _water_chamber_line(gid: String) -> String:
	return _leader_or_guardian(
		gid,
		"The Water Chamber. Keep the group together.",
		"Hoot. The Water Chamber. Stay alert.",
		"The Water Chamber. Stay close and keep moving.",
		"Water and stone. Stay together."
	)


static func _underground_line(gid: String) -> String:
	return _leader_or_guardian(
		gid,
		"The Underground. Keep watch, and choose our path.",
		"Hoot. The Underground. Stay close.",
		"The Underground. Watch the dark and keep moving.",
		"Dark stone. Stay together."
	)


static func _docks_line(gid: String) -> String:
	return _leader_or_guardian(
		gid,
		"The Docks. Look around before we commit.",
		"Hoot. The Docks. Stay alert.",
		"The Docks. Scout first, then decide.",
		"Docks. Open ground. Stay together."
	)


const WIZARD_SPEAKER := "Wizard"
const WIZARD_PORTRAIT := "res://assets/portraits/magicien.png"
const WATER_CHAMBER_WAIT_CARD_ID := "water_wait"

## Discussion Salle d'eau (magicien / groupe) — textes déjà établis pour ce lieu.
const WATER_CHAMBER_WIZARD_LINES: Array[Dictionary] = [
	{"speaker": WIZARD_SPEAKER, "text": "Hide them in the lower city."},
	{"speaker": WIZARD_SPEAKER, "text": "Keep his identity hidden and blend in the lower city until I contact you."},
	{"speaker": "vampire", "text": "How will you know where I am at?"},
	{"speaker": "doublure", "text": "... Man, you're a tall piece of shit!!"},
	{"speaker": WIZARD_SPEAKER, "text": "Pray that not too many knows.."},
	{"speaker": "vampire", "text": "What should I do with her?"},
	{"speaker": "doublure", "text": "Oops... I thought you were another magician."},
	{"speaker": WIZARD_SPEAKER, "text": "Do your best."},
	{"speaker": "monk", "text": "I leave them under your care."},
]


static func water_chamber_wizard_lines() -> Array:
	return WATER_CHAMBER_WIZARD_LINES.duplicate(true)


## Escalier / Salle d'eau : B00010 / C00025 (question sur la mission).
const STAIRWAY_ASK_MISSION_LINES: Array[Dictionary] = [
	{"speaker": "monk", "text": "You must take them to the dock.", "voice": "res://assets/audio/voices/escalier_P1.mp3", "pause_ms": 1200},
	{"speaker": "vampire", "text": "Who is supposed to bring the prince?", "voice": "res://assets/audio/voices/escalier_P7.mp3", "pause_ms": 1400},
	{"speaker": "monk", "text": "Don't, don't pry on that.", "voice": "res://assets/audio/voices/escalier_P12_pry.mp3", "pause_ms": 0},
]


static func stairway_ask_mission_lines() -> Array:
	return STAIRWAY_ASK_MISSION_LINES.duplicate(true)


## Escalier / Salle d'eau : B00011 / C00026 (question sur Nat).
const STAIRWAY_ASK_NAT_LINES: Array[Dictionary] = [
	{"speaker": "monk", "text": "The young prince must hide.", "voice": "res://assets/audio/voices/escalier_E1_hide.mp3", "pause_ms": 1300},
	{"speaker": "monk", "text": "He will have a double. I found her myself, in the lower city.", "voice": "res://assets/audio/voices/escalier_E2.mp3", "pause_ms": 1000},
	{"speaker": "monk", "text": "She is a believer, and she'll follow the lord's voice through you.", "voice": "res://assets/audio/voices/escalier_E3.mp3", "pause_ms": 1500},
	{"speaker": "vampire", "text": "Them? Isn't the double supposed to replace him?", "voice": "res://assets/audio/voices/escalier_P2.mp3", "pause_ms": 1400},
	{"speaker": "monk", "text": "I only found her yesterday.", "voice": "res://assets/audio/voices/escalier_P3.mp3", "pause_ms": 900},
	{"speaker": "monk", "text": "She needs to learn more about the prince, and she needs to learn the basics.", "voice": "res://assets/audio/voices/escalier_P4.mp3", "pause_ms": 1000},
	{"speaker": "monk", "text": "I'm counting on you for that.", "voice": "res://assets/audio/voices/escalier_P5_counting.mp3", "pause_ms": 900},
]


static func stairway_ask_nat_lines() -> Array:
	return STAIRWAY_ASK_NAT_LINES.duplicate(true)


static func stairway_monk_dialogue_lines(effect_id: String) -> Array:
	match effect_id:
		"stairway_ask_mission":
			return stairway_ask_mission_lines()
		"stairway_ask_nat":
			return stairway_ask_nat_lines()
		_:
			return []


static func _leader_or_guardian(
	gid: String,
	leader_line: String,
	owl_line: String,
	fairy_line: String,
	stone_line: String
) -> String:
	match gid:
		GuardianBonusesLib.ID_CHOUETTE:
			return owl_line
		GuardianBonusesLib.ID_FEE:
			return fairy_line
		GuardianBonusesLib.ID_CAILLOU:
			return stone_line
		_:
			return leader_line
