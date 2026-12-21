extends RefCounted

## Mesure / autowrap de hauteur de fiche + chips, badges, endurance et cibles.
## Aucune référence à card_detail_panel.gd.

const UiBuilder := preload("res://scripts/ui/card_detail/card_detail_ui_builder.gd")
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")

## Constantes visuelles (dupliquées ; card_detail_panel.gd conserve les siennes).
const COLOR_TEXT := Color(0.945, 0.910, 0.835, 1) ## ivoire chaud
const COLOR_OK := Color(0.361, 0.729, 0.494, 1)
const COLOR_GUARDIAN_PENALTY := Color(0.941176, 0.376471, 0.376471, 1) ## #F06060
const STAMINA_ICON_PATH := "res://assets/icons/stats/endurance.png"


static func sheet_inner_width(sheet_w: float, sheet_style: StyleBoxFlat) -> float:
	var inner_w: float = sheet_w
	if sheet_style != null:
		inner_w = sheet_w - sheet_style.content_margin_left - sheet_style.content_margin_right
	return maxf(40.0, inner_w)


static func label_wrapped_height(lab: Label, wrap_w: float) -> float:
	if lab == null:
		return 0.0
	var font: Font = lab.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var font_size: int = lab.get_theme_font_size("font_size")
	if font == null:
		return maxf(float(font_size), 16.0)
	var text: String = lab.text
	if text.strip_edges() == "":
		return 0.0
	var width: float = maxf(40.0, wrap_w)
	var line_spacing: float = float(lab.get_theme_constant("line_spacing"))
	if lab.autowrap_mode == TextServer.AUTOWRAP_OFF:
		return maxf(font.get_height(font_size), font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).y)
	## Mesure déterministe via la police réelle — jamais via une largeur 8 px.
	var paragraph := TextParagraph.new()
	paragraph.alignment = lab.horizontal_alignment
	paragraph.break_flags = TextServer.BREAK_MANDATORY
	if lab.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART:
		paragraph.break_flags = (
			TextServer.BREAK_MANDATORY
			| TextServer.BREAK_WORD_BOUND
			| TextServer.BREAK_ADAPTIVE
		)
	elif lab.autowrap_mode == TextServer.AUTOWRAP_WORD:
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
	elif lab.autowrap_mode == TextServer.AUTOWRAP_ARBITRARY:
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND
	paragraph.width = width
	paragraph.add_string(text, font, font_size)
	var lines: int = paragraph.get_line_count()
	var height: float = paragraph.get_size().y
	if lines > 1:
		height += line_spacing * float(lines - 1)
	return maxf(height, font.get_height(font_size))


static func stylebox_margins(style: StyleBox) -> Vector4:
	if style == null:
		return Vector4.ZERO
	return Vector4(
		style.content_margin_left,
		style.content_margin_top,
		style.content_margin_right,
		style.content_margin_bottom
	)


static func measure_visible_height(node: Node, width: float) -> float:
	if node == null:
		return 0.0
	if node is Control and not (node as Control).visible:
		return 0.0
	var wrap_w: float = maxf(40.0, width)
	if node is Label:
		return label_wrapped_height(node as Label, wrap_w)
	if node is VBoxContainer:
		var vbox: VBoxContainer = node as VBoxContainer
		var sep: float = float(vbox.get_theme_constant("separation"))
		var total: float = 0.0
		var shown: int = 0
		for child in vbox.get_children():
			if child is Control and not (child as Control).visible:
				continue
			var child_h: float = measure_visible_height(child, wrap_w)
			total += child_h
			shown += 1
		if shown > 1:
			total += sep * float(shown - 1)
		return total
	if node is HBoxContainer:
		var hbox: HBoxContainer = node as HBoxContainer
		var max_h: float = 0.0
		for child in hbox.get_children():
			if child is Control and not (child as Control).visible:
				continue
			max_h = maxf(max_h, measure_visible_height(child, wrap_w))
		return max_h
	if node is PanelContainer:
		var panel: PanelContainer = node as PanelContainer
		var margins: Vector4 = stylebox_margins(panel.get_theme_stylebox("panel"))
		var inner_w: float = maxf(40.0, wrap_w - margins.x - margins.z)
		var child_h: float = 0.0
		for child in panel.get_children():
			child_h = maxf(child_h, measure_visible_height(child, inner_w))
		return child_h + margins.y + margins.w
	if node is Control:
		var ctrl: Control = node as Control
		var child_h: float = 0.0
		for child in ctrl.get_children():
			child_h = maxf(child_h, measure_visible_height(child, wrap_w))
		var min_h: float = ctrl.custom_minimum_size.y
		if ctrl is Button:
			min_h = maxf(min_h, ctrl.get_combined_minimum_size().y)
		return maxf(min_h, child_h)
	return 0.0


static func force_autowrap_measure_width(node: Node, width: float) -> void:
	if node == null:
		return
	var wrap_w: float = maxf(40.0, width)
	if node is Label:
		var lab: Label = node as Label
		if lab.autowrap_mode != TextServer.AUTOWRAP_OFF:
			lab.size.x = wrap_w
	if node is Control:
		(node as Control).update_minimum_size()
	for child in node.get_children():
		var child_w: float = wrap_w
		if child is PanelContainer:
			var margins: Vector4 = stylebox_margins((child as PanelContainer).get_theme_stylebox("panel"))
			child_w = maxf(40.0, wrap_w - margins.x - margins.z)
		force_autowrap_measure_width(child, child_w)


static func fitted_sheet_height(
	sheet: Control,
	sheet_style: StyleBoxFlat,
	sheet_w: float,
	max_h: float,
	sync_ephemeral: Callable
) -> float:
	## Hauteur serrée selon le contenu visible, sans plancher artificiel.
	if sheet == null:
		return max_h
	if sync_ephemeral.is_valid():
		sync_ephemeral.call()
	var vbox: Control = sheet.find_child("SheetVBox", true, false) as Control
	if vbox == null:
		return max_h
	var inner_w: float = sheet_inner_width(sheet_w, sheet_style)
	force_autowrap_measure_width(vbox, inner_w)
	var needed: float = measure_visible_height(vbox, inner_w)
	if sheet_style != null:
		needed += sheet_style.content_margin_top + sheet_style.content_margin_bottom
	## Coussin : cadre doré, ×, coût endurance et ActionButton jamais coupés.
	needed += 12.0
	return minf(maxf(needed, 120.0), max_h)


static func is_guardian_card(card: CardData) -> bool:
	return card != null and card.show_plus_badge and card.guardian_name.strip_edges() != ""


static func load_stamina_icon_texture() -> Texture2D:
	if ResourceLoader.exists(STAMINA_ICON_PATH):
		var imported: Texture2D = load(STAMINA_ICON_PATH) as Texture2D
		if imported != null:
			return imported
	## PNG copié sans .import encore : charger l'image source.
	var img := Image.new()
	if img.load(STAMINA_ICON_PATH) != OK:
		return null
	return ImageTexture.create_from_image(img)


static func stamina_cost_percent(card: CardData) -> int:
	if card == null or not card.has_method("panel_group_action_stamina_cost_percent"):
		return 0
	return int(card.panel_group_action_stamina_cost_percent())


static func panel_description_without_stamina_cost(card: CardData) -> String:
	if card == null:
		return ""
	var full: String = card.panel_description()
	if not card.has_method("panel_stamina_cost_line"):
		return full
	var cost_line: String = str(card.panel_stamina_cost_line())
	if cost_line == "":
		return full
	if full == cost_line:
		return ""
	var suffix: String = "\n" + cost_line
	if full.ends_with(suffix):
		return full.substr(0, full.length() - suffix.length())
	return full


static func refresh_type_badge_row(badge_row: HBoxContainer, type_badge: Label, type_badge_icon: TextureRect) -> void:
	var has_badge: bool = type_badge != null and type_badge.text.strip_edges() != ""
	if badge_row != null:
		badge_row.visible = has_badge
	if type_badge != null:
		type_badge.visible = has_badge
	if type_badge_icon != null:
		type_badge_icon.visible = has_badge and type_badge_icon.texture != null


static func refresh_stamina_cost_row(
	stamina_cost_row: HBoxContainer,
	stamina_cost_label: Label,
	stamina_cost_icon: TextureRect,
	card: CardData
) -> void:
	if stamina_cost_row == null:
		return
	var pct: int = stamina_cost_percent(card)
	if pct <= 0:
		stamina_cost_row.visible = false
		if stamina_cost_label != null:
			stamina_cost_label.text = ""
		return
	stamina_cost_row.visible = true
	if stamina_cost_label != null:
		stamina_cost_label.text = "−%d %%" % pct
	if stamina_cost_icon != null:
		stamina_cost_icon.modulate = PortraitStatBars.STAMINA_FILL
		if stamina_cost_icon.texture == null:
			stamina_cost_icon.texture = load_stamina_icon_texture()


static func rebuild_effect_chips(
	effect_chips: HBoxContainer,
	chips_rule: Control,
	card: CardData,
	sheet: Control
) -> Dictionary:
	var guardian_name_label: Label = null
	var guardian_bonus_label: Control = null
	if effect_chips == null:
		return {
			"guardian_name_label": guardian_name_label,
			"guardian_bonus_label": guardian_bonus_label,
		}
	while effect_chips.get_child_count() > 0:
		var old: Node = effect_chips.get_child(0)
		effect_chips.remove_child(old)
		old.free()
	if card == null:
		effect_chips.visible = false
		if chips_rule != null:
			chips_rule.visible = false
			chips_rule.custom_minimum_size = Vector2(0, 12)
		return {
			"guardian_name_label": guardian_name_label,
			"guardian_bonus_label": guardian_bonus_label,
		}

	## Cartes gardien : encadré nom + bonus (VBox) ; ChipsRule réduit pour tenir dans la fiche.
	if is_guardian_card(card):
		effect_chips.visible = true
		if chips_rule != null:
			chips_rule.visible = true
			## Compense la 2ᵉ ligne de bonus (~16–18 px) pour ne pas faire déborder BottomBar.
			chips_rule.custom_minimum_size = Vector2(0, 2)
		var chip := PanelContainer.new()
		chip.name = "EffectChip_Guardian"
		chip.add_theme_stylebox_override("panel", UiBuilder.make_effect_chip_style())
		var chip_col := VBoxContainer.new()
		chip_col.name = "GuardianChipColumn"
		chip_col.alignment = BoxContainer.ALIGNMENT_CENTER
		chip_col.add_theme_constant_override("separation", 2)
		chip_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		guardian_name_label = Label.new()
		guardian_name_label.name = "GuardianNameLabel"
		guardian_name_label.text = card.guardian_name
		guardian_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		guardian_name_label.add_theme_font_size_override("font_size", 18)
		guardian_name_label.add_theme_color_override("font_color", COLOR_TEXT)
		chip_col.add_child(guardian_name_label)
		var gid: String = GuardianBonusesLib.guardian_id_for_card(str(card.id))
		var bonus_text: String = GuardianBonusesLib.bonus_label(gid)
		var max_bonus_w: float = 280.0
		if sheet != null and sheet.size.x > 80.0:
			max_bonus_w = maxf(160.0, sheet.size.x - 96.0)
		## HBox de Labels : couleur par élément (malus rouge / bonus vert).
		var bonus_row := HBoxContainer.new()
		bonus_row.name = "GuardianBonusLabel"
		bonus_row.alignment = BoxContainer.ALIGNMENT_CENTER
		bonus_row.add_theme_constant_override("separation", 0)
		bonus_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bonus_row.custom_minimum_size = Vector2(mini(max_bonus_w, 360.0), 0)
		var parts: Array = GuardianBonusesLib.bonus_parts(gid)
		if parts.is_empty() and bonus_text != "":
			parts = [{"text": bonus_text, "amount": -1 if GuardianBonusesLib.is_penalty(gid) else 1}]
		for i in range(parts.size()):
			if i > 0:
				var sep := Label.new()
				sep.name = "BonusSep%d" % i
				sep.text = " · "
				sep.add_theme_font_size_override("font_size", 15)
				sep.add_theme_color_override("font_color", COLOR_TEXT)
				bonus_row.add_child(sep)
			var part: Dictionary = parts[i] as Dictionary
			var part_lbl := Label.new()
			part_lbl.name = "BonusPart%d" % i
			part_lbl.text = str(part.get("text", ""))
			part_lbl.add_theme_font_size_override("font_size", 15)
			if int(part.get("amount", 0)) < 0:
				part_lbl.add_theme_color_override("font_color", COLOR_GUARDIAN_PENALTY)
			else:
				part_lbl.add_theme_color_override("font_color", COLOR_OK)
			bonus_row.add_child(part_lbl)
		bonus_row.visible = bonus_text != ""
		guardian_bonus_label = bonus_row
		chip_col.add_child(guardian_bonus_label)
		chip.add_child(chip_col)
		effect_chips.add_child(chip)
		if chips_rule != null:
			chips_rule.queue_redraw()
		return {
			"guardian_name_label": guardian_name_label,
			"guardian_bonus_label": guardian_bonus_label,
		}

	if chips_rule != null:
		chips_rule.custom_minimum_size = Vector2(0, 12)

	if card.effect_chips.is_empty():
		effect_chips.visible = false
		if chips_rule != null:
			chips_rule.visible = false
		return {
			"guardian_name_label": guardian_name_label,
			"guardian_bonus_label": guardian_bonus_label,
		}
	effect_chips.visible = true
	if chips_rule != null:
		chips_rule.visible = true
	for i in range(card.effect_chips.size()):
		var text: String = str(card.effect_chips[i])
		var chip := PanelContainer.new()
		chip.name = "EffectChip_%d" % i
		chip.add_theme_stylebox_override("panel", UiBuilder.make_effect_chip_style())
		var lbl := Label.new()
		lbl.name = "ChipLabel"
		lbl.text = text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", COLOR_TEXT)
		chip.add_child(lbl)
		effect_chips.add_child(chip)
	if chips_rule != null:
		chips_rule.queue_redraw()
	return {
		"guardian_name_label": guardian_name_label,
		"guardian_bonus_label": guardian_bonus_label,
	}


static func refresh_target_row(
	target_row: HBoxContainer,
	bottom_bar: HBoxContainer,
	target_slots: Array[Control],
	card: CardData,
	selected_targets: Array[int]
) -> void:
	if target_row == null:
		return
	var needs: bool = card != null and bool(card.needs_target)
	target_row.visible = needs
	var bottom_spacer: Control = bottom_bar.get_node_or_null("BottomSpacer") as Control if bottom_bar else null
	if bottom_spacer != null:
		bottom_spacer.visible = needs
	if bottom_bar != null:
		bottom_bar.alignment = (
			BoxContainer.ALIGNMENT_BEGIN if needs else BoxContainer.ALIGNMENT_CENTER
		)
	if not needs:
		return
	var group: Variant = GameState.get_active_group()
	var heroes: Array = group.heroes if group != null else []
	for i in range(target_slots.size()):
		var slot: PanelContainer = target_slots[i] as PanelContainer
		var portrait: TextureRect = slot.get_node_or_null("Portrait") as TextureRect
		var has_hero: bool = i < heroes.size()
		var selected: bool = has_hero and selected_targets.has(i)
		slot.mouse_filter = (
			Control.MOUSE_FILTER_STOP if has_hero else Control.MOUSE_FILTER_IGNORE
		)
		slot.modulate = Color(1, 1, 1, 1) if has_hero else Color(1, 1, 1, 0.55)
		UiBuilder.style_target_slot(slot, has_hero, selected)
		if portrait != null:
			if has_hero:
				var hero: Variant = heroes[i]
				var atlas: AtlasTexture = PortraitCrop.atlas_for(str(hero.portrait_path))
				portrait.texture = atlas
				portrait.visible = atlas != null
			else:
				portrait.texture = null
				portrait.visible = false
