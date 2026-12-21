extends Control

## Fiche détail héros (adaptation sobre de la HeroSheet web).
## Construit en code ; données uniquement depuis GameState.Hero + placeholders.

const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const HeroStatsLib := preload("res://scripts/stats/hero_stats.gd")
const HeroPersonalitiesLib := preload("res://scripts/stats/hero_personalities.gd")
const HeroSheetContent := preload("res://scripts/ui/hero_sheet_content.gd")
const HeroSheetTabs := preload("res://scripts/ui/hero_sheet_tabs.gd")
const HeroPassiveTraits := preload("res://scripts/ui/hero_passive_traits.gd")
const HoverDetailPopupScript := preload("res://scripts/ui/hover_detail_popup.gd")
const CharacterDetailUiBuilder := preload("res://scripts/ui/character_detail/character_detail_ui_builder.gd")
const CharacterDetailHelpers := preload("res://scripts/ui/character_detail/character_detail_helpers.gd")

const CARD_W := 240.0
const CARD_H := 360.0 ## ratio 2:3 vertical
const PANEL_MAX_W := 928.0
const PANEL_MAX_H := 620.0
const SIDE_W := 260.0
## Largeur fixe libellés Croyance / Relations (tient « TEST_Gobelins » / « TEST_Humains » @ 13).
const GAUGE_TIER_LABEL_W := 108.0
const CLICK_SLACK := 8.0
## Marge sous le cadre : au-dessus de PortraitLine / logos BonusReadyTriangle.
const SHEET_BOTTOM_CLEARANCE := 10.0
const SHEET_TOP_MIN := 8.0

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
const COLOR_DIM := Color(0, 0, 0, 0.55)

const COLOR_MENACE_FILL := Color(0.047, 0.055, 0.071, 1) ## #0c0e12 pastille Menace
const COLOR_MENACE_LABEL := Color(0.784, 0.784, 0.816, 1) ## #c8c8d0 lisible sur fond sombre
const COLOR_CURRENCY_GOLD := Color("#e8b931") ## doré lumineux
const COLOR_CURRENCY_GEMS := Color("#36b5ff") ## bleu gemme / saphir-cyan
const COLOR_CURRENCY_ARTIFACTS := Color("#e83b1e") ## rouge magma

const PRIMARY_STAT_KEYS: Array[String] = [
	"vitalite",
	"force",
	"dexterite",
	"intelligence",
	"magie",
	"charisme",
]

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

## Seuils croyance (valeur ≥) → tier id
const CROYANCE_THRESHOLDS: Array[Dictionary] = [
	{"min": 80, "tier": "haut", "label": "High", "color": Color(0.788, 0.635, 0.153, 1)}, ## #c9a227
	{"min": 40, "tier": "amical", "label": "Friendly", "color": Color(0.361, 0.729, 0.494, 1)}, ## #5cba7e
	{"min": 0, "tier": "neutre", "label": "Neutral", "color": Color(0.29, 0.557, 0.769, 1)}, ## #4a8ec4
	{"min": -40, "tier": "bas", "label": "Low", "color": Color(0.878, 0.478, 0.165, 1)}, ## #e07a2a
	{"min": -80, "tier": "tres_bas", "label": "Very low", "color": Color(0.816, 0.314, 0.235, 1)}, ## #d0503c
]

signal open_changed(is_open: bool)

var _open: bool = false
var _hero: GameState.Hero = null
var _built: bool = false
var _active_tab: String = HeroSheetTabs.TAB_PRINCIPAL

var _dim: ColorRect
var _center: CenterContainer
var _sheet: PanelContainer
var _close_btn: Button
var _portrait: TextureRect
var _name_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _stamina_bar: ProgressBar
var _stamina_label: Label
var _item_cells: Array[PanelContainer] = []
var _stat_value_labels: Dictionary = {} ## key -> Label
var _personality_icon: TextureRect
var _personality_label: Label
var _tab_class_icon: TextureRect
var _stats_grid: GridContainer
var _croyance_section: VBoxContainer
var _croyance_gauge: Control
var _relations_section: VBoxContainer
var _relations_list: VBoxContainer
var _relations_empty: Label
var _currency_gold_value: Label
var _currency_gems_value: Label
var _currency_artifacts_value: Label
var _tab_buttons: Dictionary = {} ## tab_id -> Button
var _tab_pages: Dictionary = {} ## tab_id -> Control
var _tab_group_tax_btn: Button
var _class_portrait: TextureRect
var _class_nom: Label
var _class_label: Label
var _class_title: Label
var _class_description: Label
var _race_icon: TextureRect
var _race_nom: Label
var _race_title: Label
var _race_description: Label
var _passive_traits_section: Control
var _hover_popup: PanelContainer = null


static func croyance_tier(value: Variant) -> String:
	return CharacterDetailHelpers.croyance_tier(value)


static func croyance_tier_label(tier: String) -> String:
	return CharacterDetailHelpers.croyance_tier_label(tier)


static func croyance_tier_color(tier: String) -> Color:
	return CharacterDetailHelpers.croyance_tier_color(tier)


static func croyance_fill_ratio(value: int) -> float:
	return CharacterDetailHelpers.croyance_fill_ratio(value)


static func format_nourriture_display(effective: Variant) -> String:
	return CharacterDetailHelpers.format_nourriture_display(effective)


static func format_stat_display(_base: Variant, effective: Variant, _is_primary: bool) -> String:
	return CharacterDetailHelpers.format_stat_display(_base, effective, _is_primary)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 25
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_ui()
	GameState.groups_changed.connect(_on_groups_changed)
	GameState.cards_state_changed.connect(_on_groups_changed)
	GameState.active_group_changed.connect(_on_active_group_changed)
	GameState.campaign_restarted.connect(_on_campaign_restarted)
	get_viewport().size_changed.connect(_relayout)


func open_hero(hero: GameState.Hero) -> void:
	if hero == null:
		return
	_ensure_ui()
	var was_open: bool = _open
	_hero = hero
	_open = true
	visible = true
	var is_chef: bool = GameState.is_group_leader(_hero)
	_active_tab = HeroSheetTabs.resolve_tab(true, was_open, _active_tab, is_chef)
	_refresh_all()
	_relayout()
	open_changed.emit(true)


func close_panel() -> void:
	_hide_hover_popup()
	if not _open and not visible:
		_hero = null
		_refresh_tab_class_icon()
		_refresh_personality()
		_refresh_passive_traits()
		return
	_open = false
	_hero = null
	_refresh_tab_class_icon()
	_refresh_personality()
	_refresh_passive_traits()
	visible = false
	open_changed.emit(false)


func toggle_hero(hero: GameState.Hero) -> void:
	if hero == null:
		return
	if _open and _hero != null and _hero.id == hero.id:
		close_panel()
		return
	open_hero(hero)


func is_open() -> bool:
	return _open


func current_hero() -> GameState.Hero:
	return _hero


func _on_campaign_restarted() -> void:
	close_panel()


func _on_groups_changed() -> void:
	if not _open:
		return
	if _hero == null or not _hero_still_in_any_group(_hero):
		close_panel()
		return
	var is_chef: bool = GameState.is_group_leader(_hero)
	_active_tab = HeroSheetTabs.tab_when_character_changes(_active_tab, is_chef)
	_refresh_all()


func _on_active_group_changed(_index: int) -> void:
	if not _open:
		return
	# Pas de bande vignettes : le contenu héros courant suffit.
	pass


func _hero_still_in_any_group(hero: GameState.Hero) -> bool:
	if hero == null:
		return false
	for entry in GameState.player_groups:
		var group: GameState.PlayerGroup = entry as GameState.PlayerGroup
		for h in group.heroes:
			if (h as GameState.Hero).id == hero.id:
				return true
	return false


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close_panel()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if not _is_click_in_protected_ui(mb.global_position):
				close_panel()
				get_viewport().set_input_as_handled()


func _is_click_in_protected_ui(global_pos: Vector2) -> bool:
	if _sheet != null and _sheet.is_visible_in_tree() and _sheet.get_global_rect().has_point(global_pos):
		return true
	var portrait_line: Control = _find_unique("%PortraitLine") as Control
	if portrait_line != null and portrait_line.get_global_rect().has_point(global_pos):
		return true
	var drawer: Control = _find_unique("%GroupDrawer") as Control
	if drawer != null and drawer.has_method("is_open") and bool(drawer.call("is_open")):
		var drawer_panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
		if drawer_panel == null:
			drawer_panel = drawer.find_child("DrawerPanel", true, false) as Control
		if (
			drawer_panel != null
			and drawer_panel.visible
			and drawer_panel.get_global_rect().has_point(global_pos)
		):
			return true
	return false


func _find_unique(unique_path: String) -> Node:
	var main := get_parent()
	if main == null:
		return null
	return main.get_node_or_null(unique_path)


func _ensure_ui() -> void:
	if _built:
		return
	_built = true

	_dim = ColorRect.new()
	_dim.name = "DimBackdrop"
	_dim.color = COLOR_DIM
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)

	_center = CenterContainer.new()
	_center.name = "SheetCenter"
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_center)

	_sheet = PanelContainer.new()
	_sheet.name = "SheetPanel"
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.custom_minimum_size = Vector2(640, 420)
	var sheet_style := StyleBoxFlat.new()
	sheet_style.bg_color = COLOR_BG
	sheet_style.set_border_width_all(1)
	sheet_style.border_color = COLOR_BORDER
	sheet_style.set_corner_radius_all(2)
	sheet_style.content_margin_left = 16
	sheet_style.content_margin_top = 14
	sheet_style.content_margin_right = 16
	sheet_style.content_margin_bottom = 16
	_sheet.add_theme_stylebox_override("panel", sheet_style)
	_center.add_child(_sheet)

	## Host unique sous PanelContainer : permet un CloseButton en overlay hors flux.
	var host := Control.new()
	host.name = "SheetHost"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(host)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "SheetVBox"
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 0)
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(root_vbox)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "×"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_btn.custom_minimum_size = Vector2(28, 28)
	_close_btn.pressed.connect(close_panel)
	_close_btn.anchor_left = 1.0
	_close_btn.anchor_top = 0.0
	_close_btn.anchor_right = 1.0
	_close_btn.anchor_bottom = 0.0
	_close_btn.offset_left = -28.0
	_close_btn.offset_top = 0.0
	_close_btn.offset_right = 0.0
	_close_btn.offset_bottom = 28.0
	host.add_child(_close_btn)

	## 2 colonnes dès le haut : carte fixe à gauche ; ressources + onglets + pages à droite.
	var columns := HBoxContainer.new()
	columns.name = "SheetColumns"
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(columns)

	columns.add_child(_build_card_column())

	## Marge droite pour le × overlay (ne pas chevaucher CurrencyRow / TabBar).
	var right_wrap := MarginContainer.new()
	right_wrap.name = "RightColumnWrap"
	right_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_wrap.add_theme_constant_override("margin_right", 32)
	columns.add_child(right_wrap)

	var right_col := VBoxContainer.new()
	right_col.name = "RightColumn"
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	right_wrap.add_child(right_col)

	right_col.add_child(_build_currency_row())
	right_col.add_child(_build_tab_bar())

	var pages := VBoxContainer.new()
	pages.name = "TabPages"
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_theme_constant_override("separation", 0)
	right_col.add_child(pages)

	var page_principal := VBoxContainer.new()
	page_principal.name = "Page_principal"
	page_principal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_principal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_principal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_principal.add_theme_constant_override("separation", 10)

	var body := HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_build_stats_column())
	body.add_child(_build_loyalty_column())
	page_principal.add_child(body)

	_passive_traits_section = HeroPassiveTraits.build_section()
	page_principal.add_child(_passive_traits_section)
	pages.add_child(page_principal)
	_tab_pages[HeroSheetTabs.TAB_PRINCIPAL] = page_principal

	var page_classe := _build_class_page()
	pages.add_child(page_classe)
	_tab_pages[HeroSheetTabs.TAB_CLASSE] = page_classe

	var page_race := _build_race_page()
	pages.add_child(page_race)
	_tab_pages[HeroSheetTabs.TAB_RACE] = page_race

	var page_skin := _build_placeholder_page("Page_skin", "SkinPlaceholder", HeroSheetContent.SKIN_PLACEHOLDER)
	pages.add_child(page_skin)
	_tab_pages[HeroSheetTabs.TAB_SKIN] = page_skin

	var page_tax := _build_placeholder_page(
		"Page_group_tax", "GroupTaxPlaceholder", HeroSheetContent.GROUP_TAX_PLACEHOLDER
	)
	pages.add_child(page_tax)
	_tab_pages[HeroSheetTabs.TAB_GROUP_TAX] = page_tax

	_hover_popup = HoverDetailPopupScript.new() as PanelContainer
	_hover_popup.name = "HoverDetailPopup"
	add_child(_hover_popup)
	_wire_hover_details()


func _hide_hover_popup() -> void:
	if _hover_popup != null and is_instance_valid(_hover_popup):
		_hover_popup.hide_popup()


func _wire_hover_details() -> void:
	if _hover_popup == null:
		return
	for i in range(_item_cells.size()):
		var slot_index: int = i
		HoverDetailPopupScript.attach(
			_item_cells[i],
			_hover_popup,
			func() -> Dictionary:
				return _item_hover_payload(slot_index)
		)
	for entry in STAT_ORDER:
		var key: String = str(entry["key"])
		var label_text: String = str(entry["label"])
		var row: Control = _stats_grid.get_node_or_null("Stat_%s" % key) as Control
		if row == null:
			continue
		var stat_key: String = key
		var stat_label: String = label_text
		HoverDetailPopupScript.attach(
			row,
			_hover_popup,
			func() -> Dictionary:
				return _stat_hover_payload(stat_key, stat_label)
		)
	## Croyance créée avant le popup : rattacher ici ; Relations via _make_gauge_row.
	if _croyance_gauge != null:
		_attach_axis_hover(_axis_of_gauge(_croyance_gauge))


func _axis_of_gauge(row: Control) -> Control:
	return CharacterDetailHelpers.axis_of_gauge(row)


func _attach_axis_hover(axis: Control) -> void:
	if axis == null or _hover_popup == null:
		return
	var axis_ref: Control = axis
	HoverDetailPopupScript.attach(
		axis_ref,
		_hover_popup,
		func() -> Dictionary:
			return _axis_hover_payload(axis_ref)
	)


func _axis_hover_payload(axis: Control) -> Dictionary:
	return CharacterDetailHelpers.axis_hover_payload(axis)


func _item_hover_payload(slot_index: int) -> Dictionary:
	return CharacterDetailHelpers.item_hover_payload(_hero, slot_index)


func _stat_hover_payload(key: String, label_text: String) -> Dictionary:
	return CharacterDetailHelpers.stat_hover_payload(_hero, key, label_text)


func _build_currency_row() -> Control:
	var row := CharacterDetailUiBuilder.build_currency_row()
	_currency_gold_value = row.get_node("CurrencyGold/CurrencyGoldValue") as Label
	_currency_gems_value = row.get_node("CurrencyGems/CurrencyGemsValue") as Label
	_currency_artifacts_value = row.get_node("CurrencyArtifacts/CurrencyArtifactsValue") as Label
	return row


func _make_currency_item(node_name: String, icon_path: String, tint: Color) -> Control:
	return CharacterDetailUiBuilder.make_currency_item(node_name, icon_path, tint)


func _build_tab_bar() -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_tab_bar(_on_tab_pressed)
	_tab_buttons.clear()
	var buttons: Dictionary = built["tab_buttons"] as Dictionary
	for tab_id in buttons.keys():
		_tab_buttons[tab_id] = buttons[tab_id]
	_tab_group_tax_btn = built["tab_group_tax_btn"] as Button
	_tab_class_icon = built["tab_class_icon"] as TextureRect
	return built["wrap"] as Control


func _make_tab_button(tab_id: String, label: String) -> Button:
	var btn := CharacterDetailUiBuilder.make_tab_button(tab_id, label, _on_tab_pressed)
	if tab_id == HeroSheetTabs.TAB_CLASSE:
		_tab_class_icon = btn.get_node_or_null("TabClassIcon") as TextureRect
	return btn


func _on_tab_pressed(tab_id: String) -> void:
	if tab_id == _active_tab:
		return
	if tab_id == HeroSheetTabs.TAB_GROUP_TAX and not GameState.is_group_leader(_hero):
		return
	_hide_hover_popup()
	_active_tab = tab_id
	_apply_active_tab()


func _build_class_page() -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_class_page()
	_class_portrait = built["class_portrait"] as TextureRect
	_class_nom = built["class_nom"] as Label
	_class_label = built["class_label"] as Label
	_class_title = built["class_title"] as Label
	_class_description = built["class_description"] as Label
	return built["page"] as Control


func _build_race_page() -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_race_page()
	_race_icon = built["race_icon"] as TextureRect
	_race_nom = built["race_nom"] as Label
	_race_title = built["race_title"] as Label
	_race_description = built["race_description"] as Label
	return built["page"] as Control


func _build_placeholder_page(page_name: String, label_name: String, text: String) -> Control:
	return CharacterDetailUiBuilder.build_placeholder_page(page_name, label_name, text)


func _build_card_column() -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_card_column()
	_portrait = built["portrait"] as TextureRect
	_name_label = built["name_label"] as Label
	_hp_bar = built["hp_bar"] as ProgressBar
	_hp_label = built["hp_label"] as Label
	_stamina_bar = built["stamina_bar"] as ProgressBar
	_stamina_label = built["stamina_label"] as Label
	_item_cells.clear()
	var cells: Array = built["item_cells"] as Array
	for cell_v in cells:
		_item_cells.append(cell_v as PanelContainer)
	var items: HBoxContainer = built["items_row"] as HBoxContainer
	if not items.resized.is_connected(_on_item_slots_row_resized):
		items.resized.connect(_on_item_slots_row_resized)
	call_deferred("_sync_item_slot_squares", items)
	return built["col"] as Control


func _build_resource_row(row_name: String, caption: String, is_hp: bool) -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_resource_row(row_name, caption, is_hp)
	var bar: ProgressBar = built["bar"] as ProgressBar
	var value: Label = built["value"] as Label
	if is_hp:
		_hp_bar = bar
		_hp_label = value
	else:
		_stamina_bar = bar
		_stamina_label = value
	return built["row"] as Control


func _build_stats_column() -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_stats_column()
	_stats_grid = built["stats_grid"] as GridContainer
	_stat_value_labels.clear()
	var labels: Dictionary = built["stat_value_labels"] as Dictionary
	for key in labels.keys():
		_stat_value_labels[key] = labels[key]
	_personality_icon = built["personality_icon"] as TextureRect
	_personality_label = built["personality_label"] as Label
	return built["col"] as Control


func _build_loyalty_column() -> Control:
	var built: Dictionary = CharacterDetailUiBuilder.build_loyalty_column()
	_croyance_section = built["croyance_section"] as VBoxContainer
	_croyance_gauge = built["croyance_gauge"] as Control
	_relations_section = built["relations_section"] as VBoxContainer
	_relations_list = built["relations_list"] as VBoxContainer
	_relations_empty = built["relations_empty"] as Label
	_attach_axis_hover(_axis_of_gauge(_croyance_gauge))
	return built["wrap"] as Control


func _make_gauge_row(row_name: String) -> Control:
	var row := CharacterDetailUiBuilder.make_gauge_row(row_name)
	_attach_axis_hover(_axis_of_gauge(row))
	return row


func _set_gauge_row(
	row: Control,
	label_text: String,
	value: Variant,
	fill_color: Color,
	show_gauge: bool,
	label_color: Color = Color(0, 0, 0, 0)
) -> void:
	CharacterDetailHelpers.set_gauge_row(row, label_text, value, fill_color, show_gauge, label_color)


func _relayout() -> void:
	if not _built or not visible:
		return
	var self_top: float = get_global_rect().position.y
	## Zone dim : jusqu'à 8 px au-dessus de PortraitLine.
	var top_h: float = size.y
	var portrait_line: Control = _find_unique("%PortraitLine") as Control
	if portrait_line != null:
		var line_top: float = portrait_line.get_global_rect().position.y
		top_h = maxf(120.0, line_top - self_top - 8.0)
	_dim.offset_top = 0.0
	_dim.offset_bottom = -(size.y - top_h)
	_dim.anchor_bottom = 0.0
	_dim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_dim.anchor_bottom = 0.0
	_dim.offset_left = 0.0
	_dim.offset_right = 0.0
	_dim.offset_top = 0.0
	_dim.offset_bottom = top_h

	## Plafond du cadre : PortraitLine (via top_h) et logos d'action bonus.
	var sheet_ceiling: float = top_h
	var bonus_top: float = _bonus_logos_top_local(self_top)
	if bonus_top < INF:
		sheet_ceiling = minf(sheet_ceiling, bonus_top - SHEET_BOTTOM_CLEARANCE)
	sheet_ceiling = maxf(120.0, sheet_ceiling)

	var avail_w: float = minf(PANEL_MAX_W, size.x * 0.96)
	## CardColumn (portrait + barres + cases) : référence stable ; évite les HFlow
	## de la colonne droite qui gonflent le min avant le premier layout horizontal.
	var natural_h: float = _sheet_natural_height()
	var max_h: float = mini(PANEL_MAX_H, maxf(120.0, sheet_ceiling - SHEET_TOP_MIN))
	var sheet_h: float = clampf(natural_h, 120.0, max_h)
	_sheet.custom_minimum_size = Vector2(avail_w, sheet_h)

	## Aligner le bas vers le plafond (redescendre) ; CenterContainer centre en horizontal.
	var area_top: float = maxf(SHEET_TOP_MIN, sheet_ceiling - sheet_h)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.offset_top = area_top
	_center.offset_bottom = -(size.y - sheet_ceiling)


func _sheet_natural_height() -> float:
	## Hauteur du cadre = CardColumn + marges (supprime la bande vide sous les items).
	if _sheet == null:
		return PANEL_MAX_H
	var card_col: Control = _sheet.find_child("CardColumn", true, false) as Control
	var content_h: float = card_col.get_combined_minimum_size().y if card_col != null else 420.0
	var margins: float = 14.0 + 16.0
	var style: StyleBox = _sheet.get_theme_stylebox("panel")
	if style is StyleBoxFlat:
		var flat := style as StyleBoxFlat
		margins = flat.content_margin_top + flat.content_margin_bottom
	return content_h + margins


func _bonus_logos_top_local(self_top: float) -> float:
	## Plus haut (Y global min) des BonusReadyTriangle visibles ; INF si aucun.
	var best: float = INF
	var portrait_row: Node = _find_unique("%PortraitRow")
	if portrait_row == null:
		return best
	for slot in portrait_row.get_children():
		if not (slot is Node):
			continue
		var tri: Control = (slot as Node).get_node_or_null("BonusReadyTriangle") as Control
		if tri == null or not tri.visible:
			continue
		var top: float = tri.get_global_rect().position.y - self_top
		best = minf(best, top)
	return best


func _refresh_all() -> void:
	_hide_hover_popup()
	_refresh_currencies()
	_refresh_tab_visibility()
	_apply_active_tab()
	_refresh_portrait_and_name()
	_refresh_bars()
	_refresh_items()
	_refresh_stats()
	_refresh_personality()
	_refresh_loyalty()
	_refresh_passive_traits()
	_refresh_class_page()
	_refresh_tab_class_icon()
	_refresh_race_page()


func _refresh_passive_traits() -> void:
	if _passive_traits_section == null:
		return
	var permanent: Array = []
	var temporary: Array = []
	var famine_stacks: int = 0
	if _hero != null:
		permanent = _hero.get_permanent_traits()
		temporary = _hero.get_temporary_traits()
		famine_stacks = HeroStatsLib.clamp_famine_stacks(int(_hero.famine_stacks))
	HeroPassiveTraits.refresh(
		_passive_traits_section, permanent, temporary, _hover_popup, famine_stacks
	)


func _refresh_currencies() -> void:
	var gold_v: int = 0
	var gems_v: int = 0
	var art_v: int = 0
	if _hero != null:
		gold_v = _hero.gold
		gems_v = _hero.gems
		art_v = _hero.artifacts
	if _currency_gold_value != null:
		_currency_gold_value.text = str(gold_v)
	if _currency_gems_value != null:
		_currency_gems_value.text = str(gems_v)
	if _currency_artifacts_value != null:
		_currency_artifacts_value.text = str(art_v)


func _refresh_tab_visibility() -> void:
	var is_chef: bool = _hero != null and GameState.is_group_leader(_hero)
	if _tab_group_tax_btn != null:
		_tab_group_tax_btn.visible = is_chef


func _apply_active_tab() -> void:
	for tab_id in _tab_pages.keys():
		var page: Control = _tab_pages[tab_id] as Control
		if page != null:
			page.visible = str(tab_id) == _active_tab
	for tab_id in _tab_buttons.keys():
		var btn: Button = _tab_buttons[tab_id] as Button
		if btn == null:
			continue
		var active: bool = str(tab_id) == _active_tab
		_style_tab_button(btn, active)


func _style_tab_button(btn: Button, active: bool) -> void:
	CharacterDetailUiBuilder.style_tab_button(btn, active, _tab_class_icon)


func _refresh_class_page() -> void:
	if _class_nom == null:
		return
	var classe: String = ""
	if _hero != null:
		classe = _hero.classe
	var sheet: Dictionary = HeroSheetContent.class_sheet(classe)
	if sheet.is_empty():
		_class_nom.text = ""
		_class_label.text = ""
		_class_title.text = ""
		_class_description.text = ""
		_class_portrait.texture = null
		return
	_class_nom.text = str(sheet.get("nom", ""))
	_class_label.text = HeroSheetContent.classe_label(classe)
	_class_title.text = str(sheet.get("title", ""))
	_class_description.text = str(sheet.get("description", ""))
	var tex: Texture2D = null
	if _hero != null and _hero.portrait_path != "" and ResourceLoader.exists(_hero.portrait_path):
		tex = load(_hero.portrait_path) as Texture2D
	_class_portrait.texture = tex


func _refresh_race_page() -> void:
	if _race_nom == null:
		return
	var race: String = ""
	if _hero != null:
		race = _hero.race
	var sheet: Dictionary = HeroSheetContent.race_sheet(race)
	if sheet.is_empty():
		_race_nom.text = ""
		_race_title.text = ""
		_race_description.text = ""
		_race_icon.texture = null
		_race_icon.visible = false
		return
	_race_nom.text = str(sheet.get("nom", ""))
	_race_title.text = str(sheet.get("title", ""))
	_race_description.text = str(sheet.get("description", ""))
	var icon_path: String = HeroSheetContent.race_icon_path(race)
	if icon_path != "" and ResourceLoader.exists(icon_path):
		_race_icon.texture = load(icon_path) as Texture2D
		_race_icon.visible = true
	else:
		_race_icon.texture = null
		_race_icon.visible = false


func _refresh_portrait_and_name() -> void:
	if _hero == null:
		_name_label.text = ""
		_portrait.texture = null
		return
	_name_label.text = _hero.name
	if _hero.portrait_path != "" and ResourceLoader.exists(_hero.portrait_path):
		_portrait.texture = load(_hero.portrait_path) as Texture2D
	else:
		_portrait.texture = null


func _refresh_bars() -> void:
	if _hero == null:
		PortraitStatBars.apply_hero(_hp_bar, _stamina_bar, null)
		_hp_label.text = ""
		_stamina_label.text = ""
		return
	PortraitStatBars.apply_hero(_hp_bar, _stamina_bar, _hero)
	_hp_label.text = "%d / %d" % [_hero.hp, _hero.max_hp]
	_stamina_label.text = "%d / %d" % [_hero.stamina, _hero.max_stamina]


func _on_item_slots_row_resized() -> void:
	var row: HBoxContainer = null
	if not _item_cells.is_empty() and is_instance_valid(_item_cells[0]):
		row = _item_cells[0].get_parent() as HBoxContainer
	_sync_item_slot_squares(row)


func _sync_item_slot_squares(row: HBoxContainer = null) -> void:
	if row == null:
		if _item_cells.is_empty() or not is_instance_valid(_item_cells[0]):
			return
		row = _item_cells[0].get_parent() as HBoxContainer
	if row == null:
		return
	var n: int = _item_cells.size()
	if n <= 0:
		return
	var sep: float = float(row.get_theme_constant("separation"))
	var avail: float = row.size.x
	if avail <= 1.0:
		avail = CARD_W
	var side: float = (avail - sep * float(n - 1)) / float(n)
	side = maxf(side, 1.0)
	for cell in _item_cells:
		if cell == null or not is_instance_valid(cell):
			continue
		cell.custom_minimum_size = Vector2(side, side)


func _refresh_items() -> void:
	for i in range(_item_cells.size()):
		var cell: PanelContainer = _item_cells[i]
		var icon: TextureRect = cell.find_child("ItemIcon", true, false) as TextureRect
		var fallback: Control = cell.find_child("ItemFallbackMark", true, false) as Control
		if icon == null:
			continue
		icon.texture = null
		icon.visible = false
		if fallback != null:
			fallback.visible = false
		if _hero == null or not _hero.has_item_in_slot(i):
			continue
		var value: Variant = _hero.item_slots[i]
		if typeof(value) == TYPE_DICTIONARY:
			var d: Dictionary = value as Dictionary
			var icon_path: String = str(d.get("icon_path", ""))
			if icon_path != "" and ResourceLoader.exists(icon_path):
				icon.texture = load(icon_path) as Texture2D
				icon.visible = true
			elif fallback != null:
				fallback.visible = true
		elif fallback != null:
			## Ancienne chaîne héritée : case occupée sans icône.
			fallback.visible = true


func _refresh_stats() -> void:
	## Recalcul à la source (attach/detach/Famine) + groups_changed ; ici on affiche.
	if _hero != null and _hero.stats.is_empty() and _hero.classe != "":
		_hero.recompute_stats()
	for entry in STAT_ORDER:
		var key: String = str(entry["key"])
		var val_lbl: Label = _stat_value_labels.get(key) as Label
		if val_lbl == null:
			continue
		if _hero != null and _hero.stats.has(key):
			var text: String
			if key == "nourriture":
				text = format_nourriture_display(_hero.stats[key])
			else:
				var is_primary: bool = PRIMARY_STAT_KEYS.has(key)
				var base_v: Variant = _hero.base_stats.get(key, null) if is_primary else null
				text = format_stat_display(base_v, _hero.stats[key], is_primary)
			val_lbl.text = text
			val_lbl.add_theme_color_override("font_color", COLOR_GOLD)
		else:
			val_lbl.text = "—"
			val_lbl.add_theme_color_override("font_color", COLOR_MUTED)


func _refresh_personality() -> void:
	if _personality_label == null:
		return
	if _hero == null:
		if _personality_icon != null:
			_personality_icon.texture = null
			_personality_icon.visible = false
		_personality_label.text = ""
		return
	var pid: String = HeroPersonalitiesLib.normalize(str(_hero.personnalite))
	_personality_label.text = HeroPersonalitiesLib.label(pid)
	if _personality_icon == null:
		return
	var path: String = HeroPersonalitiesLib.icon_path(pid)
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_personality_icon.texture = tex
	_personality_icon.visible = tex != null


func _refresh_tab_class_icon() -> void:
	if _tab_class_icon == null:
		return
	var classe: String = ""
	if _hero != null:
		classe = str(_hero.classe)
	var path: String = HeroSheetContent.class_icon_path(classe)
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tab_class_icon.texture = tex
	_tab_class_icon.visible = tex != null


func _refresh_loyalty() -> void:
	_refresh_croyance()
	_refresh_relations()


func _refresh_croyance() -> void:
	if _croyance_gauge == null:
		return
	var value: Variant = null
	if _hero != null:
		## Affiche la Croyance effective (bonus gardien Caillou inclus) ; brute inchangée.
		value = GameState.effective_croyance(_hero)
	if value == null:
		_set_gauge_row(_croyance_gauge, "Neutral", null, COLOR_MUTED, false)
		return
	var clamped: int = HeroStatsLib.clamp_relation_value(value)
	var tier: String = croyance_tier(clamped)
	var label: String = croyance_tier_label(tier)
	var color: Color = croyance_tier_color(tier)
	var pill: Color = COLOR_MENACE_FILL if tier == "menace" else color
	var lbl_color: Color = COLOR_MENACE_LABEL if tier == "menace" else color
	_set_gauge_row(_croyance_gauge, label, clamped, pill, true, lbl_color)


func _refresh_relations() -> void:
	if _relations_list == null:
		return
	for child in _relations_list.get_children():
		_relations_list.remove_child(child)
		child.queue_free()

	var relations: Array = []
	if _hero != null:
		## Copie seule : ne pas muter l'ordre stocké sur le héros.
		relations = _hero.relations.duplicate()

	if relations.is_empty():
		_relations_empty.visible = true
		_relations_list.visible = false
		return

	## Tri affichage : valeur décroissante, null en dernier, égalité = ordre d'origine.
	var sortable: Array = []
	for orig_i in range(relations.size()):
		var raw: Variant = relations[orig_i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		sortable.append({"entry": raw, "orig_i": orig_i})
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: Variant = (a["entry"] as Dictionary).get("value", null)
		var vb: Variant = (b["entry"] as Dictionary).get("value", null)
		var a_null: bool = va == null
		var b_null: bool = vb == null
		if a_null and b_null:
			return int(a["orig_i"]) < int(b["orig_i"])
		if a_null:
			return false
		if b_null:
			return true
		var ca: int = HeroStatsLib.clamp_relation_value(va)
		var cb: int = HeroStatsLib.clamp_relation_value(vb)
		if ca != cb:
			return ca > cb
		return int(a["orig_i"]) < int(b["orig_i"])
	)

	_relations_empty.visible = false
	_relations_list.visible = true
	for i in range(sortable.size()):
		var d: Dictionary = sortable[i]["entry"] as Dictionary
		var nom: String = str(d.get("nom", ""))
		var value: Variant = d.get("value", null)
		var row := _make_gauge_row("Relation_%d" % i)
		var show_gauge: bool = value != null
		if not show_gauge:
			_set_gauge_row(row, nom, null, COLOR_MUTED, false)
			_relations_list.add_child(row)
			continue
		var display_value: int = HeroStatsLib.clamp_relation_value(value)
		var tier: String = croyance_tier(display_value)
		var color: Color = croyance_tier_color(tier)
		var pill: Color = COLOR_MENACE_FILL if tier == "menace" else color
		var lbl_color: Color = COLOR_MENACE_LABEL if tier == "menace" else color
		_set_gauge_row(row, nom, display_value, pill, true, lbl_color)
		_relations_list.add_child(row)
