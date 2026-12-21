extends RefCounted

## Construction de l'arbre UI + styles de la fiche héros.
## Aucune référence à character_detail_panel.gd : les Callables (onglets, sync slots)
## sont injectés par l'hôte.

const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const HeroSheetContent := preload("res://scripts/ui/hero_sheet_content.gd")
const HeroSheetTabs := preload("res://scripts/ui/hero_sheet_tabs.gd")
const AxisSliderScript := preload("res://scripts/ui/axis_slider.gd")

## Constantes visuelles (dupliquées ; character_detail_panel.gd conserve les siennes).
const CARD_W := 240.0
const CARD_H := 360.0 ## ratio 2:3 vertical
const SIDE_W := 260.0
## Largeur fixe libellés Croyance / Relations (tient « TEST_Gobelins » / « TEST_Humains » @ 13).
const GAUGE_TIER_LABEL_W := 108.0

## Monnaies (web ~0,85 rem / 0,3 rem / 1,35 rem à 16 px).
const CURRENCY_ICON_PX := 40.0
const CURRENCY_GROUP_GAP := 14
const CURRENCY_ICON_GAP := 5
const CURRENCY_FONT_SIZE := 22

const COLOR_BG := Color(0.086, 0.086, 0.102, 1) ## #16161a
const COLOR_BORDER := Color(0.29, 0.29, 0.314, 1) ## ~#4a4a50
const COLOR_TEXT := Color(0.925, 0.91, 0.875, 1) ## #ece8df
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1) ## #9a958c
const COLOR_ITEM_BG := Color(0.106, 0.106, 0.122, 1) ## #1b1b1f

const COLOR_CURRENCY_GOLD := Color("#e8b931") ## doré lumineux
const COLOR_CURRENCY_GEMS := Color("#36b5ff") ## bleu gemme / saphir-cyan
const COLOR_CURRENCY_ARTIFACTS := Color("#e83b1e") ## rouge magma

## Grille 2 colonnes, remplissage ligne par ligne (gauche | droite).
const STAT_ORDER: Array[Dictionary] = [
	{"key": "vitalite", "label": "Vitality"},
	{"key": "dexterite", "label": "Dexterity"},
	{"key": "force", "label": "Strength"},
	{"key": "magie", "label": "Magic"},
	{"key": "intelligence", "label": "Intelligence"},
	{"key": "charisme", "label": "Charisma"},
	{"key": "armure", "label": "Armor"},
	{"key": "bouclier", "label": "Shield"},
	{"key": "aggro", "label": "Aggro"},
	{"key": "initiative", "label": "Initiative"},
	{"key": "nourriture", "label": "Food"},
	{"key": "cargo", "label": "Cargo"},
]

const STAT_ICON_FILES: Dictionary = {
	"vitalite": "vit.png",
	"force": "for.png",
	"dexterite": "dex.png",
	"intelligence": "int.png",
	"magie": "mag.png",
	"charisme": "cha.png",
	"armure": "armure.png",
	"bouclier": "bouclier.png",
	"initiative": "initiative.png",
	"aggro": "aggro.png",
	"nourriture": "nourriture.png",
	"cargo": "cargo.png",
}

## Chemins complets qui remplacent STAT_ICON_FILES (ex. même texture qu'une catégorie de carte).
const STAT_ICON_PATH_OVERRIDES: Dictionary = {
	"nourriture": "res://assets/cards/icon_food_white.png",
}


static func build_currency_row() -> Control:
	var row := HBoxContainer.new()
	row.name = "CurrencyRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", CURRENCY_GROUP_GAP)

	var gold_wrap := make_currency_item(
		"CurrencyGold", "res://assets/icons/currencies/or.png", COLOR_CURRENCY_GOLD
	)
	row.add_child(gold_wrap)

	var gems_wrap := make_currency_item(
		"CurrencyGems", "res://assets/icons/currencies/gemmes.png", COLOR_CURRENCY_GEMS
	)
	row.add_child(gems_wrap)

	var art_wrap := make_currency_item(
		"CurrencyArtifacts",
		"res://assets/icons/currencies/artefacts.png",
		COLOR_CURRENCY_ARTIFACTS
	)
	row.add_child(art_wrap)
	return row


static func make_currency_item(node_name: String, icon_path: String, tint: Color) -> Control:
	var wrap := HBoxContainer.new()
	wrap.name = node_name
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_constant_override("separation", CURRENCY_ICON_GAP)

	var icon := TextureRect.new()
	icon.name = "%sIcon" % node_name
	icon.custom_minimum_size = Vector2(CURRENCY_ICON_PX, CURRENCY_ICON_PX)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.self_modulate = tint
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	wrap.add_child(icon)

	var value := Label.new()
	value.name = "%sValue" % node_name
	value.text = "0"
	value.add_theme_color_override("font_color", COLOR_TEXT)
	value.add_theme_font_size_override("font_size", CURRENCY_FONT_SIZE)
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wrap.add_child(value)
	return wrap


## `tab_pressed` : Callable(tab_id: String) — équivalent `_on_tab_pressed`.
static func build_tab_bar(tab_pressed: Callable) -> Dictionary:
	var bar := HBoxContainer.new()
	bar.name = "TabBar"
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_constant_override("separation", 6)

	## Ligne de bordure bas (web border-bottom).
	var wrap := VBoxContainer.new()
	wrap.name = "TabBarWrap"
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 6)
	wrap.add_child(bar)

	var border := ColorRect.new()
	border.name = "TabBarBorder"
	border.color = COLOR_BORDER
	border.custom_minimum_size = Vector2(0, 1)
	border.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(border)

	var tab_buttons: Dictionary = {}
	var tab_class_icon: TextureRect = null
	for tab_id in HeroSheetTabs.BASE_TAB_IDS:
		var btn := make_tab_button(str(tab_id), str(HeroSheetTabs.TAB_LABELS[tab_id]), tab_pressed)
		bar.add_child(btn)
		tab_buttons[tab_id] = btn
		if str(tab_id) == HeroSheetTabs.TAB_CLASSE:
			tab_class_icon = btn.get_node_or_null("TabClassIcon") as TextureRect

	var tab_group_tax_btn := make_tab_button(
		HeroSheetTabs.TAB_GROUP_TAX, str(HeroSheetTabs.TAB_LABELS[HeroSheetTabs.TAB_GROUP_TAX]), tab_pressed
	)
	tab_group_tax_btn.visible = false
	bar.add_child(tab_group_tax_btn)
	tab_buttons[HeroSheetTabs.TAB_GROUP_TAX] = tab_group_tax_btn
	return {
		"wrap": wrap,
		"tab_buttons": tab_buttons,
		"tab_group_tax_btn": tab_group_tax_btn,
		"tab_class_icon": tab_class_icon,
	}


static func make_tab_button(tab_id: String, label: String, tab_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.name = "Tab_%s" % tab_id
	btn.text = label
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.flat = true
	btn.add_theme_font_size_override("font_size", 14)
	## padding ~0,35 / 0,65 rem ; CLASSE réserve la marge droite pour TabClassIcon.
	var right_margin: float = 32.0 if tab_id == HeroSheetTabs.TAB_CLASSE else 10.0
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 10
	empty.content_margin_right = right_margin
	empty.content_margin_top = 6
	empty.content_margin_bottom = 6
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	if tab_pressed.is_valid():
		btn.pressed.connect(tab_pressed.bind(tab_id))
	if tab_id == HeroSheetTabs.TAB_CLASSE:
		var icon := TextureRect.new()
		icon.name = "TabClassIcon"
		icon.custom_minimum_size = Vector2(18, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		icon.offset_left = -22.0
		icon.offset_right = -4.0
		icon.offset_top = -9.0
		icon.offset_bottom = 9.0
		icon.visible = false
		btn.add_child(icon)
	return btn


static func style_tab_button(btn: Button, active: bool, tab_class_icon: TextureRect) -> void:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(2)
	var right_margin: float = 10.0
	if btn.name == "Tab_classe":
		right_margin = 32.0
	style.content_margin_left = 10
	style.content_margin_right = right_margin
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	if active:
		style.bg_color = COLOR_ITEM_BG
		btn.add_theme_color_override("font_color", COLOR_TEXT)
		btn.add_theme_color_override("font_hover_color", COLOR_TEXT)
		btn.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	else:
		style.bg_color = Color(0, 0, 0, 0)
		btn.add_theme_color_override("font_color", COLOR_MUTED)
		btn.add_theme_color_override("font_hover_color", COLOR_TEXT)
		btn.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("focus", style)
	if btn.name == "Tab_classe" and tab_class_icon != null:
		tab_class_icon.modulate = COLOR_TEXT if active else COLOR_MUTED


static func build_class_page() -> Dictionary:
	var page := VBoxContainer.new()
	page.name = "Page_classe"
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)

	var header := HBoxContainer.new()
	header.name = "ClassHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 12)
	page.add_child(header)

	var class_portrait := TextureRect.new()
	class_portrait.name = "ClassPortrait"
	class_portrait.custom_minimum_size = Vector2(64, 64)
	class_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	class_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	class_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(class_portrait)

	var texts := VBoxContainer.new()
	texts.name = "ClassTexts"
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	header.add_child(texts)

	var class_nom := Label.new()
	class_nom.name = "ClassNom"
	class_nom.add_theme_color_override("font_color", COLOR_TEXT)
	class_nom.add_theme_font_size_override("font_size", 16)
	texts.add_child(class_nom)

	var class_label := Label.new()
	class_label.name = "ClassLabel"
	class_label.add_theme_color_override("font_color", COLOR_MUTED)
	class_label.add_theme_font_size_override("font_size", 13)
	texts.add_child(class_label)

	var class_title := Label.new()
	class_title.name = "ClassTitle"
	class_title.add_theme_color_override("font_color", COLOR_GOLD)
	class_title.add_theme_font_size_override("font_size", 18)
	texts.add_child(class_title)

	var class_description := Label.new()
	class_description.name = "ClassDescription"
	class_description.add_theme_color_override("font_color", COLOR_TEXT)
	class_description.add_theme_font_size_override("font_size", 13)
	class_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	class_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(class_description)

	var skills := Label.new()
	skills.name = "ClassSkillsPlaceholder"
	skills.text = HeroSheetContent.CLASS_SKILLS_PLACEHOLDER
	skills.add_theme_color_override("font_color", COLOR_MUTED)
	skills.add_theme_font_size_override("font_size", 13)
	page.add_child(skills)
	return {
		"page": page,
		"class_portrait": class_portrait,
		"class_nom": class_nom,
		"class_label": class_label,
		"class_title": class_title,
		"class_description": class_description,
	}


static func build_race_page() -> Dictionary:
	var page := VBoxContainer.new()
	page.name = "Page_race"
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)

	var header := HBoxContainer.new()
	header.name = "RaceHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 12)
	page.add_child(header)

	var race_icon := TextureRect.new()
	race_icon.name = "RaceIcon"
	race_icon.custom_minimum_size = Vector2(40, 40)
	race_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	race_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	race_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(race_icon)

	var texts := VBoxContainer.new()
	texts.name = "RaceTexts"
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	header.add_child(texts)

	var race_nom := Label.new()
	race_nom.name = "RaceNom"
	race_nom.add_theme_color_override("font_color", COLOR_TEXT)
	race_nom.add_theme_font_size_override("font_size", 16)
	texts.add_child(race_nom)

	var race_title := Label.new()
	race_title.name = "RaceTitle"
	race_title.add_theme_color_override("font_color", COLOR_GOLD)
	race_title.add_theme_font_size_override("font_size", 18)
	texts.add_child(race_title)

	var race_description := Label.new()
	race_description.name = "RaceDescription"
	race_description.add_theme_color_override("font_color", COLOR_TEXT)
	race_description.add_theme_font_size_override("font_size", 13)
	race_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	race_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(race_description)

	var traits := Label.new()
	traits.name = "RacialTraitsPlaceholder"
	traits.text = HeroSheetContent.RACIAL_TRAITS_PLACEHOLDER
	traits.add_theme_color_override("font_color", COLOR_MUTED)
	traits.add_theme_font_size_override("font_size", 13)
	page.add_child(traits)
	return {
		"page": page,
		"race_icon": race_icon,
		"race_nom": race_nom,
		"race_title": race_title,
		"race_description": race_description,
	}


static func build_placeholder_page(page_name: String, label_name: String, text: String) -> Control:
	var page := VBoxContainer.new()
	page.name = page_name
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lbl := Label.new()
	lbl.name = label_name
	lbl.text = text
	lbl.add_theme_color_override("font_color", COLOR_MUTED)
	lbl.add_theme_font_size_override("font_size", 14)
	page.add_child(lbl)
	return page


## Construit CardColumn (portrait, barres, cases). L'hôte connecte resized + deferred sync.
static func build_card_column() -> Dictionary:
	var col := VBoxContainer.new()
	col.name = "CardColumn"
	col.custom_minimum_size = Vector2(CARD_W, 0)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.clip_contents = false
	col.add_theme_constant_override("separation", 8)

	var card := PanelContainer.new()
	card.name = "HeroCard"
	card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = COLOR_ITEM_BG
	card_style.set_border_width_all(1)
	card_style.border_color = COLOR_BORDER
	card_style.set_corner_radius_all(2)
	card_style.set_content_margin_all(0)
	card.add_theme_stylebox_override("panel", card_style)
	col.add_child(card)

	var card_stack := Control.new()
	card_stack.name = "CardStack"
	card_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_stack.clip_contents = true
	card_stack.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.add_child(card_stack)

	var portrait := TextureRect.new()
	portrait.name = "PortraitImage"
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_stack.add_child(portrait)

	var name_bar := ColorRect.new()
	name_bar.name = "NameBar"
	name_bar.color = Color(0, 0, 0, 0.55)
	name_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_bar.anchor_left = 0.0
	name_bar.anchor_right = 1.0
	name_bar.anchor_top = 1.0
	name_bar.anchor_bottom = 1.0
	name_bar.offset_top = -36.0
	name_bar.offset_bottom = 0.0
	card_stack.add_child(name_bar)

	var name_label := Label.new()
	name_label.name = "HeroNameLabel"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", COLOR_GOLD)
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_bar.add_child(name_label)

	var hp_built: Dictionary = build_resource_row("HpRow", "HP", true)
	col.add_child(hp_built["row"] as Control)
	var stamina_built: Dictionary = build_resource_row("StaminaRow", "Stamina", false)
	col.add_child(stamina_built["row"] as Control)

	var items := HBoxContainer.new()
	items.name = "ItemSlotsRow"
	items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	items.add_theme_constant_override("separation", 5)
	col.add_child(items)

	## Cases carrées 1:1 : côté = (largeur rangée − séparations) / 3.
	var slot_sep: float = 5.0
	var slot_side: float = (
		(CARD_W - slot_sep * float(GameState.ITEM_SLOT_COUNT - 1))
		/ float(GameState.ITEM_SLOT_COUNT)
	)

	var item_cells: Array[PanelContainer] = []
	for i in range(GameState.ITEM_SLOT_COUNT):
		var cell := PanelContainer.new()
		cell.name = "ItemSlot%d" % i
		cell.custom_minimum_size = Vector2(slot_side, slot_side)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.clip_contents = true
		var cell_style := StyleBoxFlat.new()
		cell_style.bg_color = COLOR_ITEM_BG
		cell_style.set_border_width_all(1)
		cell_style.border_color = COLOR_BORDER
		cell_style.set_corner_radius_all(2)
		cell_style.set_content_margin_all(6)
		cell.add_theme_stylebox_override("panel", cell_style)
		var host := Control.new()
		host.name = "ItemSlotHost"
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.clip_contents = true
		host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.add_child(host)
		var icon := TextureRect.new()
		icon.name = "ItemIcon"
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.visible = false
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.add_child(icon)
		var fallback := ColorRect.new()
		fallback.name = "ItemFallbackMark"
		fallback.color = COLOR_GOLD
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fallback.visible = false
		fallback.anchor_left = 0.5
		fallback.anchor_top = 0.5
		fallback.anchor_right = 0.5
		fallback.anchor_bottom = 0.5
		fallback.offset_left = -6.0
		fallback.offset_top = -6.0
		fallback.offset_right = 6.0
		fallback.offset_bottom = 6.0
		host.add_child(fallback)
		items.add_child(cell)
		item_cells.append(cell)

	return {
		"col": col,
		"portrait": portrait,
		"name_label": name_label,
		"hp_bar": hp_built["bar"],
		"hp_label": hp_built["value"],
		"stamina_bar": stamina_built["bar"],
		"stamina_label": stamina_built["value"],
		"items_row": items,
		"item_cells": item_cells,
	}


static func build_resource_row(row_name: String, caption: String, is_hp: bool) -> Dictionary:
	var row := VBoxContainer.new()
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.clip_contents = false
	row.add_theme_constant_override("separation", 2)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(top)

	var cap := Label.new()
	cap.name = "Caption"
	cap.text = caption
	cap.add_theme_color_override("font_color", COLOR_TEXT)
	cap.add_theme_font_size_override("font_size", 12)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(cap)

	var value := Label.new()
	value.name = "ValueLabel"
	value.add_theme_color_override("font_color", COLOR_TEXT)
	value.add_theme_font_size_override("font_size", 12)
	top.add_child(value)

	var bar: ProgressBar
	if is_hp:
		bar = PortraitStatBars.make_bar(
			PortraitStatBars.HP_FILL, PortraitStatBars.HP_BG, 14
		)
	else:
		bar = PortraitStatBars.make_bar(
			PortraitStatBars.STAMINA_FILL, PortraitStatBars.STAMINA_BG, 10
		)
	bar.name = "Bar"
	row.add_child(bar)
	return {"row": row, "bar": bar, "value": value}


static func build_stats_column() -> Dictionary:
	var col := VBoxContainer.new()
	col.name = "StatsColumn"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 14)

	var stats_title := Label.new()
	stats_title.name = "StatsTitle"
	stats_title.text = "Statistics"
	stats_title.add_theme_color_override("font_color", COLOR_GOLD)
	stats_title.add_theme_font_size_override("font_size", 16)
	col.add_child(stats_title)

	var stats_grid := GridContainer.new()
	stats_grid.name = "StatsGrid"
	stats_grid.columns = 2
	stats_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_grid.add_theme_constant_override("h_separation", 24)
	stats_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(stats_grid)

	var stat_value_labels: Dictionary = {}
	for entry in STAT_ORDER:
		var key: String = str(entry["key"])
		var label_text: String = str(entry["label"])
		var row := HBoxContainer.new()
		row.name = "Stat_%s" % key
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var icon := TextureRect.new()
		icon.name = "StatIcon_%s" % key
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_path: String = str(STAT_ICON_PATH_OVERRIDES.get(key, ""))
		if icon_path == "":
			var icon_file: String = str(STAT_ICON_FILES.get(key, ""))
			if icon_file != "":
				icon_path = "res://assets/icons/stats/%s" % icon_file
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon.texture = load(icon_path) as Texture2D
		row.add_child(icon)

		var lbl := Label.new()
		lbl.name = "StatLabel"
		lbl.text = label_text
		lbl.add_theme_color_override("font_color", COLOR_TEXT)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var val := Label.new()
		val.name = "StatValue"
		val.text = "—"
		val.add_theme_color_override("font_color", COLOR_MUTED)
		val.add_theme_font_size_override("font_size", 18)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val)
		stat_value_labels[key] = val
		stats_grid.add_child(row)

	var pers_title := Label.new()
	pers_title.name = "PersonalityTitle"
	pers_title.text = "Personality"
	pers_title.add_theme_color_override("font_color", COLOR_GOLD)
	pers_title.add_theme_font_size_override("font_size", 16)
	col.add_child(pers_title)

	var pers_row := HBoxContainer.new()
	pers_row.name = "PersonalityRow"
	pers_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pers_row.add_theme_constant_override("separation", 8)
	col.add_child(pers_row)

	var personality_icon := TextureRect.new()
	personality_icon.name = "PersonalityIcon"
	personality_icon.custom_minimum_size = Vector2(28, 28)
	personality_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	personality_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	personality_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	personality_icon.visible = false
	pers_row.add_child(personality_icon)

	var personality_label := Label.new()
	personality_label.name = "PersonalityLabel"
	personality_label.text = ""
	personality_label.add_theme_color_override("font_color", COLOR_MUTED)
	personality_label.add_theme_font_size_override("font_size", 13)
	personality_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	personality_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	personality_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pers_row.add_child(personality_label)

	return {
		"col": col,
		"stats_grid": stats_grid,
		"stat_value_labels": stat_value_labels,
		"personality_icon": personality_icon,
		"personality_label": personality_label,
	}


static func build_loyalty_column() -> Dictionary:
	## Marge × gérée par RightColumnWrap ; wrap conservé pour le nom de nœud.
	var wrap := MarginContainer.new()
	wrap.name = "LoyaltyColumnWrap"
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.size_flags_horizontal = Control.SIZE_SHRINK_END
	wrap.add_theme_constant_override("margin_right", 0)

	var col := VBoxContainer.new()
	col.name = "LoyaltyColumn"
	col.custom_minimum_size = Vector2(SIDE_W, 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 18)
	wrap.add_child(col)

	var croyance_section := VBoxContainer.new()
	croyance_section.name = "CroyanceSection"
	croyance_section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	croyance_section.add_theme_constant_override("separation", 8)
	col.add_child(croyance_section)

	var croy_title := Label.new()
	croy_title.name = "CroyanceTitle"
	croy_title.text = "Belief"
	croy_title.add_theme_color_override("font_color", COLOR_GOLD)
	croy_title.add_theme_font_size_override("font_size", 16)
	croyance_section.add_child(croy_title)

	var croyance_gauge := make_gauge_row("CroyanceGauge")
	croyance_section.add_child(croyance_gauge)

	var relations_section := VBoxContainer.new()
	relations_section.name = "RelationsSection"
	relations_section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	relations_section.add_theme_constant_override("separation", 8)
	col.add_child(relations_section)

	var rel_title := Label.new()
	rel_title.name = "RelationsTitle"
	rel_title.text = "Relations"
	rel_title.add_theme_color_override("font_color", COLOR_GOLD)
	rel_title.add_theme_font_size_override("font_size", 16)
	relations_section.add_child(rel_title)

	var relations_list := VBoxContainer.new()
	relations_list.name = "RelationsList"
	relations_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Séparation verticale : étoiles ~28 px sans chevauchement entre lignes.
	relations_list.add_theme_constant_override("separation", 8)
	relations_section.add_child(relations_list)

	var relations_empty := Label.new()
	relations_empty.name = "RelationsEmpty"
	relations_empty.text = "No faction relations"
	relations_empty.add_theme_color_override("font_color", COLOR_MUTED)
	relations_empty.add_theme_font_size_override("font_size", 13)
	relations_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relations_section.add_child(relations_empty)

	return {
		"wrap": wrap,
		"croyance_section": croyance_section,
		"croyance_gauge": croyance_gauge,
		"relations_section": relations_section,
		"relations_list": relations_list,
		"relations_empty": relations_empty,
	}


static func make_gauge_row(row_name: String) -> Control:
	var row := HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)

	var tier_lbl := Label.new()
	tier_lbl.name = "TierLabel"
	tier_lbl.custom_minimum_size = Vector2(GAUGE_TIER_LABEL_W, 0)
	tier_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tier_lbl.clip_text = true
	tier_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tier_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	tier_lbl.add_theme_font_size_override("font_size", 13)
	row.add_child(tier_lbl)

	var axis: Control = AxisSliderScript.new() as Control
	axis.name = "AxisSlider"
	axis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	axis.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(axis)

	return row
