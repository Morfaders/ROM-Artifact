class_name GuardianCards
extends RefCounted

## Cartes d'action accordées par le gardien (RM134 / RM135).

const CardDataScript := preload("res://scripts/cards/card_data.gd")
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")

const COMBAT_CARD_ID_FEE := "combat_gardien_fee"
const COMBAT_CARD_ID_CHOUETTE := "combat_gardien_chouette"
const COMBAT_CARD_ID_CAILLOU := "combat_gardien_caillou"
## Ancien id RM134 — migration seulement ; make_card renvoie null.
const LEGACY_COMBAT_CARD_ID := "combat_gardien"

const FEE_COMBAT_ART := "res://assets/cards/combat_il_nen_aura_quun.png"

const FEE_NAME := "The Shadow of the Sky"
const FEE_DESCRIPTION := "The Fairy wants her revenge: the owl and the stone."
const FEE_DETAIL := "Combat against the owl and the stone."
## Description affichée fiche combat Fée (distincte de ChurchDeck.FEE_DETAILED / prière).
const FEE_COMBAT_DETAILED := (
	"Go deal with this stuffed predator in combat; it'll serve as training."
)
const CHOUETTE_COMBAT_DETAILED := (
	"[Hoot hoot] A Fairy as a snack to discover the subtleties of combat."
)
const CAILLOU_COMBAT_DETAILED := "There can be only one."


static func combat_card_id_for_guardian(gid: String) -> String:
	var id: String = GuardianBonusesLib.normalize(gid)
	match id:
		GuardianBonusesLib.ID_FEE:
			return COMBAT_CARD_ID_FEE
		GuardianBonusesLib.ID_CHOUETTE:
			return COMBAT_CARD_ID_CHOUETTE
		GuardianBonusesLib.ID_CAILLOU:
			return COMBAT_CARD_ID_CAILLOU
		_:
			return ""


static func guardian_id_for_card_id(card_id: String) -> String:
	match str(card_id):
		COMBAT_CARD_ID_FEE:
			return GuardianBonusesLib.ID_FEE
		COMBAT_CARD_ID_CHOUETTE:
			return GuardianBonusesLib.ID_CHOUETTE
		COMBAT_CARD_ID_CAILLOU:
			return GuardianBonusesLib.ID_CAILLOU
		_:
			return ""


static func make_combat_card_for_guardian(gid: String) -> CardData:
	var id: String = GuardianBonusesLib.normalize(gid)
	match id:
		GuardianBonusesLib.ID_FEE:
			return _make_fee_combat_card()
		GuardianBonusesLib.ID_CHOUETTE:
			return _make_placeholder_combat_card(COMBAT_CARD_ID_CHOUETTE)
		GuardianBonusesLib.ID_CAILLOU:
			return _make_placeholder_combat_card(COMBAT_CARD_ID_CAILLOU)
		_:
			return null


static func _make_fee_combat_card() -> CardData:
	var card: CardData = CardDataScript.new(
		COMBAT_CARD_ID_FEE,
		FEE_NAME,
		CardDataScript.CardType.GROUP_ACTION,
		FEE_DESCRIPTION,
		FEE_DETAIL,
		0,
		"",
		"Use",
		CardDataScript.Category.COMBAT
	)
	card.art_path = FEE_COMBAT_ART
	card.portrait_path = ""
	card.show_plus_badge = false
	card.guardian_name = ""
	card.effect_chips = []
	card.detailed_description = FEE_COMBAT_DETAILED
	card.set_action_kind(CardDataScript.ActionKind.COMBAT)
	return card


static func _make_placeholder_combat_card(card_id: String) -> CardData:
	## Textes provisoires — carte à définir par Anthony (combat déjà branché).
	var detailed: String = CHOUETTE_COMBAT_DETAILED
	if card_id == COMBAT_CARD_ID_CAILLOU:
		detailed = CAILLOU_COMBAT_DETAILED
	var card: CardData = CardDataScript.new(
		card_id,
		"Combat",
		CardDataScript.CardType.GROUP_ACTION,
		detailed,
		"",
		0,
		"",
		"Use",
		CardDataScript.Category.COMBAT
	)
	card.art_path = FEE_COMBAT_ART
	card.portrait_path = ""
	card.show_plus_badge = false
	card.guardian_name = ""
	card.effect_chips = []
	card.detailed_description = detailed
	card.set_action_kind(CardDataScript.ActionKind.COMBAT)
	return card


static func make_card(card_id: String) -> CardData:
	var gid: String = guardian_id_for_card_id(card_id)
	if gid != "":
		return make_combat_card_for_guardian(gid)
	## LEGACY_COMBAT_CARD_ID et ids inconnus : null (migration dans game_state).
	return null


static func is_known_id(card_id: String) -> bool:
	if card_id == LEGACY_COMBAT_CARD_ID:
		return true
	return guardian_id_for_card_id(card_id) != ""
