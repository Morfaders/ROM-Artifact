extends RefCounted
## Encart nourriture groupe (tiroir + rangée active).
## Ligne 1 = stock actuel du groupe (`PlayerGroup.food_stock`, 0…cargo max).
## Ligne 2 = somme des stats["nourriture"] (bilan /t), format fiche.

const FOOD_ICON_PATH := "res://assets/cards/icon_food_white.png"
const ICON_SIZE := 17.0
const VALUE_FONT_SIZE := 14
const BOX_MIN_WIDTH := 56.0
const BOX_SEP := 2
const ROW_SEP := 4
## Largeur réservée à droite des portraits (encart + petite marge).
const PANEL_EXTRA_WIDTH := 72.0
const TEXT_COLOR := Color(0.92, 0.9, 0.84, 1.0)
const SUFFIX_COLOR := Color(0.72, 0.7, 0.64, 1.0)
const OUT_OF_FOOD_COLOR := Color(0.85, 0.35, 0.32, 1.0)


static func sum_group_cargo(group: Variant) -> int:
	if group == null:
		return 0
	var total: int = 0
	for hero_entry in group.heroes:
		var hero: Variant = hero_entry
		if hero == null:
			continue
		if hero.stats.is_empty() and hero.has_method("recompute_stats"):
			hero.recompute_stats()
		total += int(hero.stats.get("cargo", 0))
	return total


static func sum_group_nourriture(group: Variant) -> int:
	if group == null:
		return 0
	var total: int = 0
	for hero_entry in group.heroes:
		var hero: Variant = hero_entry
		if hero == null:
			continue
		if hero.stats.is_empty() and hero.has_method("recompute_stats"):
			hero.recompute_stats()
		total += int(round(float(hero.stats.get("nourriture", 0))))
	return total


static func format_nourriture_rate(value: int) -> String:
	if value > 0:
		return "+%d" % value
	return str(value)


static func ensure_food_box(parent: Control, root_name: String = "GroupFoodBox") -> VBoxContainer:
	var existing: VBoxContainer = parent.get_node_or_null(root_name) as VBoxContainer
	if existing != null:
		return existing
	var box := _build_food_box(root_name)
	parent.add_child(box)
	return box


static func update_food_box(box: Control, group: Variant) -> void:
	if box == null:
		return
	if group != null and Engine.get_main_loop() != null:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		if tree != null:
			var gs: Node = tree.root.get_node_or_null("/root/GameState")
			if gs != null and gs.has_method("clamp_group_food"):
				gs.call("clamp_group_food", group)
	var cargo_max: int = sum_group_cargo(group)
	var rate: int = sum_group_nourriture(group)
	var stock: int = 0
	if group != null:
		stock = clampi(int(group.food_stock), 0, cargo_max)
	var stock_value: Label = box.get_node_or_null("GroupFoodStockValue") as Label
	if stock_value == null:
		stock_value = box.find_child("GroupFoodStockValue", true, false) as Label
	var rate_value: Label = box.get_node_or_null("GroupFoodRateValue") as Label
	if rate_value == null:
		rate_value = box.find_child("GroupFoodRateValue", true, false) as Label
	if stock_value != null:
		stock_value.text = str(stock)
		var out_of_food: bool = stock <= 0 and rate < 0
		stock_value.add_theme_color_override(
			"font_color", OUT_OF_FOOD_COLOR if out_of_food else TEXT_COLOR
		)
	if rate_value != null:
		rate_value.text = format_nourriture_rate(rate)


static func _build_food_box(root_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = root_name
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.custom_minimum_size = Vector2(BOX_MIN_WIDTH, 0.0)
	box.add_theme_constant_override("separation", BOX_SEP)

	var stock_row := _make_icon_row("GroupFoodStockRow", "GroupFoodStockValue", "GroupFoodStockIcon", false)
	var rate_row := _make_icon_row("GroupFoodRateRow", "GroupFoodRateValue", "GroupFoodRateIcon", true)
	box.add_child(stock_row)
	box.add_child(rate_row)
	return box


static func _make_icon_row(
	row_name: String, value_name: String, icon_name: String, with_suffix: bool
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", ROW_SEP)

	var value := Label.new()
	value.name = value_name
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.add_theme_font_size_override("font_size", VALUE_FONT_SIZE)
	value.add_theme_color_override("font_color", TEXT_COLOR)
	value.text = "0"
	row.add_child(value)

	var icon := TextureRect.new()
	icon.name = icon_name
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(FOOD_ICON_PATH):
		icon.texture = load(FOOD_ICON_PATH) as Texture2D
	row.add_child(icon)

	if with_suffix:
		var suffix := Label.new()
		suffix.name = "GroupFoodRateSuffix"
		suffix.mouse_filter = Control.MOUSE_FILTER_IGNORE
		suffix.text = "/t"
		suffix.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		suffix.add_theme_font_size_override("font_size", VALUE_FONT_SIZE)
		suffix.add_theme_color_override("font_color", SUFFIX_COLOR)
		row.add_child(suffix)

	return row
