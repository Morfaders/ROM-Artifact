class_name CardFace
extends Control

## Recto carte : fond événement, portrait, cadre, pastille type, logo catégorie.

const FRAME_PATH := "res://assets/cards/card_frame.png"
const COMBAT_RED_BORDER_PATH := "res://assets/cards/card_combat_red_border.png"
const BADGE_GROUP_PATH := "res://assets/cards/badge_action_green.png"
const BADGE_BONUS_PATH := "res://assets/cards/badge_bonus_orange.png"
const PLUS_ICON_PATH := "res://assets/cards/icon_plus_white.png"

## Positions proportionnelles sur cadre 660×990.
const BADGE_CX := 330.0 / 660.0
const BADGE_CY := 46.0 / 990.0
const BADGE_HALF_W := 38.0 / 660.0
const BADGE_HALF_H := 38.0 / 990.0
const CAT_CX := 330.0 / 660.0
const CAT_CY := 914.0 / 990.0
const CAT_HALF_W := 52.0 / 660.0
const CAT_HALF_H := 52.0 / 990.0

var _card: CardData = null
var _event_bg: ColorRect = null
var _event_art: TextureRect = null
var _portrait_art: TextureRect = null
var _combat_red_border: TextureRect = null
var _card_frame: TextureRect = null
var _type_badge: TextureRect = null
var _category_icon: TextureRect = null
var _built: bool = false


func _ready() -> void:
	_ensure_layers()
	if _card != null:
		_apply_card()


func setup(card: CardData) -> void:
	_card = card
	_ensure_layers()
	_apply_card()


func set_card(card: CardData) -> void:
	setup(card)


func get_card() -> CardData:
	return _card


func _ensure_layers() -> void:
	if _built:
		return
	_built = true
	name = "CardFace"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

	## 1) Fond événement (noir pur par défaut).
	_event_bg = ColorRect.new()
	_event_bg.name = "EventBg"
	_event_bg.color = Color(0, 0, 0, 1)
	_event_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_event_bg)

	_event_art = TextureRect.new()
	_event_art.name = "EventArt"
	_event_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_event_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_event_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_event_art.visible = false
	add_child(_event_art)

	## 2) Portrait grand format (au-dessus du fond, sous le cadre).
	_portrait_art = TextureRect.new()
	_portrait_art.name = "PortraitArt"
	_portrait_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_art.visible = false
	add_child(_portrait_art)

	## 2b) Liseré rouge Combat (sous le cadre doré ; visible seulement si Combat).
	_combat_red_border = TextureRect.new()
	_combat_red_border.name = "CombatRedBorder"
	_combat_red_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_red_border.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_combat_red_border.stretch_mode = TextureRect.STRETCH_SCALE
	_combat_red_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat_red_border.modulate = Color(1, 1, 1, 1)
	_combat_red_border.self_modulate = Color(1, 1, 1, 1)
	_combat_red_border.visible = false
	if ResourceLoader.exists(COMBAT_RED_BORDER_PATH):
		_combat_red_border.texture = load(COMBAT_RED_BORDER_PATH) as Texture2D
	add_child(_combat_red_border)

	## 3) Cadre commun.
	_card_frame = TextureRect.new()
	_card_frame.name = "CardFrame"
	_card_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_frame.stretch_mode = TextureRect.STRETCH_SCALE
	_card_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(FRAME_PATH):
		_card_frame.texture = load(FRAME_PATH) as Texture2D
	add_child(_card_frame)
	## CombatRedBorder déjà ajouté juste avant CardFrame (sous le cadre doré).

	## 4) Pastille type (haut centré).
	_type_badge = TextureRect.new()
	_type_badge.name = "TypeBadgeIcon"
	_type_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_type_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_type_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_type_badge.anchor_left = BADGE_CX - BADGE_HALF_W
	_type_badge.anchor_right = BADGE_CX + BADGE_HALF_W
	_type_badge.anchor_top = BADGE_CY - BADGE_HALF_H
	_type_badge.anchor_bottom = BADGE_CY + BADGE_HALF_H
	_type_badge.offset_left = 0.0
	_type_badge.offset_right = 0.0
	_type_badge.offset_top = 0.0
	_type_badge.offset_bottom = 0.0
	add_child(_type_badge)

	## 5) Logo catégorie (bas centré) — « + » blanc si show_plus_badge.
	_category_icon = TextureRect.new()
	_category_icon.name = "CategoryIcon"
	_category_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_category_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_category_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_category_icon.anchor_left = CAT_CX - CAT_HALF_W
	_category_icon.anchor_right = CAT_CX + CAT_HALF_W
	_category_icon.anchor_top = CAT_CY - CAT_HALF_H
	_category_icon.anchor_bottom = CAT_CY + CAT_HALF_H
	_category_icon.offset_left = 0.0
	_category_icon.offset_right = 0.0
	_category_icon.offset_top = 0.0
	_category_icon.offset_bottom = 0.0
	add_child(_category_icon)


func _apply_card() -> void:
	if not _built:
		return

	## Couche 1 : art_path ou fond noir.
	var show_art := false
	if _card != null and _card.art_path != "" and ResourceLoader.exists(_card.art_path):
		var tex: Texture2D = load(_card.art_path) as Texture2D
		if tex != null:
			_event_art.texture = tex
			show_art = true
	_event_art.visible = show_art
	_event_bg.visible = not show_art
	if not show_art:
		_event_bg.color = Color(0, 0, 0, 1)

	## Couche 2 : portrait grand format.
	var show_portrait := false
	if _card != null and _card.portrait_path != "" and ResourceLoader.exists(_card.portrait_path):
		var portrait_tex: Texture2D = load(_card.portrait_path) as Texture2D
		if portrait_tex != null:
			_portrait_art.texture = portrait_tex
			show_portrait = true
	if show_portrait:
		_portrait_art.visible = true
	else:
		_portrait_art.visible = false
		_portrait_art.texture = null

	## Liseré rouge : cartes Combat uniquement (opacité déjà dans le PNG).
	if _combat_red_border != null:
		_combat_red_border.visible = _is_combat_card()

	## Couche 4 : pastille selon type.
	var badge_path: String = BADGE_GROUP_PATH
	if _card != null and _card.type == CardData.CardType.BONUS:
		badge_path = BADGE_BONUS_PATH
	if ResourceLoader.exists(badge_path):
		_type_badge.texture = load(badge_path) as Texture2D
	else:
		_type_badge.texture = null

	## Couche 5 : logo catégorie (ou « + » blanc pour actions assistant).
	var icon_path: String = CardData.category_icon_path(CardData.Category.MYSTERE)
	if _card != null and _card.show_plus_badge:
		icon_path = PLUS_ICON_PATH
	elif _card != null:
		icon_path = _card.icon_path()
	if ResourceLoader.exists(icon_path):
		_category_icon.texture = load(icon_path) as Texture2D
	else:
		_category_icon.texture = null


func _is_combat_card() -> bool:
	if _card == null:
		return false
	return (
		_card.category == CardData.Category.COMBAT
		or _card.get_action_kind() == CardData.ActionKind.COMBAT
	)
