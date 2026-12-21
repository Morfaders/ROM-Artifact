extends RefCounted

## Bande verticale de 3 slots d'items (affichage seul, aucune règle de jeu).
## Slot vide : rien de visible. Slot équipé : rectangle plein gris clair.
const STRIP_WIDTH := 8
const SLOT_SEP := 1
const FILLED_COLOR := Color(0.82, 0.84, 0.86, 1)
const FILLED_BORDER := Color(0.55, 0.57, 0.6, 1)


static func make_strip() -> VBoxContainer:
	var strip := VBoxContainer.new()
	strip.name = "ItemSlots"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.custom_minimum_size = Vector2(STRIP_WIDTH, 0)
	strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	strip.add_theme_constant_override("separation", SLOT_SEP)
	## Ordre visuel haut → bas : ItemSlot2, ItemSlot1, ItemSlot0 (remplissage bas → haut).
	for i in range(GameState.ITEM_SLOT_COUNT - 1, -1, -1):
		var cell := _make_cell(i)
		strip.add_child(cell)
	return strip


static func _make_cell(index: int) -> Panel:
	var cell := Panel.new()
	cell.name = "ItemSlot%d" % index
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.custom_minimum_size = Vector2(STRIP_WIDTH, 0)
	cell.add_theme_stylebox_override("panel", _empty_style())
	return cell


static func _empty_style() -> StyleBox:
	## Transparent / vide : aucune bordure, aucun fond contrasté.
	return StyleBoxEmpty.new()


static func _filled_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = FILLED_COLOR
	style.border_color = FILLED_BORDER
	style.set_border_width_all(1)
	style.set_content_margin_all(0)
	return style


static func apply_hero(strip: VBoxContainer, hero: GameState.Hero) -> void:
	if strip == null:
		return
	## Toujours visible : réserve la largeur (~8 px) même sans héros / sans items.
	strip.visible = true
	if hero == null:
		_paint_all_empty(strip)
		return
	for i in range(GameState.ITEM_SLOT_COUNT):
		## Recherche par nom (ordre des enfants = visuel bas→haut, pas l'index de slot).
		var cell: Panel = strip.get_node_or_null("ItemSlot%d" % i) as Panel
		if cell == null:
			continue
		if hero.has_item_in_slot(i):
			cell.add_theme_stylebox_override("panel", _filled_style())
			var value: Variant = hero.item_slots[i]
			if typeof(value) == TYPE_DICTIONARY:
				var d: Dictionary = value as Dictionary
				var tip_name: String = str(d.get("name", ""))
				var tip_effect: String = str(d.get("effect_text", ""))
				## [Consommable] reste ; [Objet] n'est plus préfixé sur l'infobulle.
				if str(d.get("lifetime", "persistent")) == "turn":
					tip_effect = CardData.with_item_type_prefix(
						tip_effect,
						CardData.item_type_prefix_for_slot_item(d.get("lifetime", "persistent"))
					)
				if tip_effect != "":
					cell.tooltip_text = "%s\n%s" % [tip_name, tip_effect]
				else:
					cell.tooltip_text = tip_name
				cell.mouse_filter = Control.MOUSE_FILTER_STOP
			elif typeof(value) == TYPE_STRING:
				cell.tooltip_text = str(value)
				cell.mouse_filter = Control.MOUSE_FILTER_STOP
			else:
				cell.tooltip_text = ""
				cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			cell.add_theme_stylebox_override("panel", _empty_style())
			cell.tooltip_text = ""
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _paint_all_empty(strip: VBoxContainer) -> void:
	for child in strip.get_children():
		if child is Panel:
			var cell: Panel = child as Panel
			cell.add_theme_stylebox_override("panel", _empty_style())
			cell.tooltip_text = ""
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func is_cell_filled(cell: Panel) -> bool:
	if cell == null:
		return false
	var style: StyleBox = cell.get_theme_stylebox("panel")
	if style is StyleBoxFlat:
		var bg: Color = (style as StyleBoxFlat).bg_color
		return bg.r > 0.5 and bg.g > 0.5 and bg.b > 0.5
	return false
