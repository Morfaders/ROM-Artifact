extends RefCounted

## Construction de l'arbre UI + styles / filets dorés de la fiche carte.
## Aucune référence à card_detail_panel.gd : l'hôte et les Callables sont injectés.

const SystemFrameScript := preload("res://scripts/ui/system_frame.gd")
const CardFaceScript := preload("res://scripts/ui/card_face.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")

## Constantes visuelles (dupliquées ; card_detail_panel.gd conserve les siennes).
const COLOR_BG := Color(0.055, 0.045, 0.035, 0.72) ## fumé translucide
const COLOR_TEXT := Color(0.945, 0.910, 0.835, 1) ## ivoire chaud
const COLOR_GOLD := Color(0.973, 0.847, 0.471, 1) ## #f8d878
const COLOR_GOLD_DIM := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1)
const COLOR_OK := Color(0.361, 0.729, 0.494, 1)
const STAMINA_ICON_PATH := "res://assets/icons/stats/endurance.png"
const STAMINA_ICON_SIZE := 18.0
const TARGET_SLOT_SIZE := 56.0 ## cible ~60 ; 56 pour tenir avec × + ActionButton
const TARGET_SLOT_COUNT := 5
const ACTION_BTN_SIZE := Vector2(190.0, 48.0) ## cible ~200×50 ; légèrement réduit anti-débord
const CLOSE_BTN_SIZE := 30.0
const NAV_BTN_SIZE := 44.0


static func resolve_nav_glyphs() -> PackedStringArray:
	var prev_glyph: String = "←"
	var next_glyph: String = "→"
	var font: Font = ThemeDB.fallback_font
	if font != null:
		if not font.has_char("←".unicode_at(0)) or not font.has_char("→".unicode_at(0)):
			if font.has_char("‹".unicode_at(0)) and font.has_char("›".unicode_at(0)):
				prev_glyph = "‹"
				next_glyph = "›"
			else:
				prev_glyph = "<"
				next_glyph = ">"
	return PackedStringArray([prev_glyph, next_glyph])


static func style_close_button(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.06, 0.04, 0.55)
	normal.set_border_width_all(1)
	normal.border_color = COLOR_GOLD
	normal.set_corner_radius_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.18, 0.14, 0.06, 0.75)
	hover.border_color = Color(1.0, 0.945, 0.722, 1)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.12, 0.09, 0.04, 0.85)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_color_override("font_color", COLOR_GOLD)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.945, 0.722, 1))
	btn.add_theme_font_size_override("font_size", 20)


static func style_nav_button(btn: Button) -> void:
	style_close_button(btn)
	var radius: int = int(round(NAV_BTN_SIZE * 0.5))
	for style_name in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBox = btn.get_theme_stylebox(style_name)
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).set_corner_radius_all(radius)
	btn.add_theme_font_size_override("font_size", 22)


static func style_action_button(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.08, 0.05, 0.82)
	normal.set_border_width_all(2)
	normal.border_color = COLOR_GOLD
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 20
	normal.content_margin_right = 20
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.18, 0.14, 0.06, 0.9)
	hover.border_color = Color(1.0, 0.945, 0.722, 1)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.14, 0.11, 0.05, 0.95)
	pressed.border_color = COLOR_GOLD_DIM
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.08, 0.08, 0.09, 0.55)
	disabled.border_color = Color(0.45, 0.42, 0.35, 0.55)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_color_override("font_color", COLOR_GOLD)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.945, 0.722, 1))
	btn.add_theme_color_override("font_pressed_color", COLOR_GOLD_DIM)
	btn.add_theme_color_override("font_disabled_color", COLOR_MUTED)
	btn.add_theme_font_size_override("font_size", 20)


static func style_target_slot(slot: PanelContainer, has_hero: bool, selected: bool) -> void:
	var style := StyleBoxFlat.new()
	if selected:
		style.bg_color = Color(0.16, 0.12, 0.05, 0.95)
		style.border_color = Color(1.0, 0.945, 0.722, 1)
		style.set_border_width_all(2)
	elif has_hero:
		style.bg_color = Color(0.08, 0.06, 0.04, 0.9)
		style.border_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.55)
		style.set_border_width_all(1)
	else:
		style.bg_color = Color(0.04, 0.035, 0.03, 0.75)
		style.border_color = Color(0.35, 0.32, 0.28, 0.45)
		style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(2)
	slot.add_theme_stylebox_override("panel", style)


static func make_effect_chip_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.04, 0.85)
	style.border_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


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


static func draw_gold_rule(rule: Control, with_diamond: bool) -> void:
	if rule == null:
		return
	var w: float = rule.size.x
	var h: float = rule.size.y
	if w < 8.0:
		return
	var y: float = h * 0.5
	var gold := Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.85)
	if with_diamond:
		rule.draw_line(Vector2(w * 0.12, y), Vector2(w * 0.44, y), gold, 1.0, true)
		rule.draw_line(Vector2(w * 0.56, y), Vector2(w * 0.88, y), gold, 1.0, true)
		var cx: float = w * 0.5
		var d: float = 3.5
		rule.draw_colored_polygon(
			PackedVector2Array(
				[Vector2(cx, y - d), Vector2(cx + d, y), Vector2(cx, y + d), Vector2(cx - d, y)]
			),
			gold
		)
	else:
		rule.draw_line(Vector2(w * 0.10, y), Vector2(w * 0.90, y), gold, 1.0, true)


static func place_close_button(close_btn: Button, sheet: Control) -> void:
	if close_btn == null or sheet == null:
		return
	## Coin supérieur droit intérieur : près du haut, à gauche de l'ornement HD.
	var sheet_w: float = maxf(sheet.size.x, 40.0)
	var line_pad: float = maxf(sheet_w * SystemFrameScript.LINE_THICKNESS_X_FRAC, 6.0)
	var top_off: float = maxf(line_pad, 6.0)
	var right_off: float = (
		sheet_w * SystemFrameScript.ORNAMENT_INNER_WIDTH_FRAC * 0.45 + line_pad
	)
	close_btn.anchor_left = 1.0
	close_btn.anchor_top = 0.0
	close_btn.anchor_right = 1.0
	close_btn.anchor_bottom = 0.0
	close_btn.offset_left = -(right_off + CLOSE_BTN_SIZE)
	close_btn.offset_top = top_off
	close_btn.offset_right = -right_off
	close_btn.offset_bottom = top_off + CLOSE_BTN_SIZE
	close_btn.custom_minimum_size = Vector2(CLOSE_BTN_SIZE, CLOSE_BTN_SIZE)
	close_btn.size = Vector2(CLOSE_BTN_SIZE, CLOSE_BTN_SIZE)


## Construit l'arbre (noms / hiérarchie / styles / connexions identiques).
## `cbs` : face_resized, close_pressed, header_rule_draw, chips_rule_draw,
## desc_rule_draw, target_slot_gui_input, action_pressed, prev_pressed, next_pressed.
static func build(host: Control, cbs: Dictionary) -> Dictionary:
	var dim := ColorRect.new()
	dim.name = "DimBackdrop"
	dim.color = Color(0, 0, 0, 0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(dim)

	## Carte agrandie (gauche) — flottante, détachée du panneau description.
	## Contient uniquement ImageFrame / CardFaceHost / CardFace (pas de bloc nom).
	var card_preview := Control.new()
	card_preview.name = "CardPreview"
	card_preview.mouse_filter = Control.MOUSE_FILTER_STOP
	card_preview.visible = false
	host.add_child(card_preview)

	var image_frame := PanelContainer.new()
	image_frame.name = "ImageFrame"
	image_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	## Pas de bordure/fond : le cadre vient de card_frame.png via CardFace.
	var img_style := StyleBoxEmpty.new()
	image_frame.add_theme_stylebox_override("panel", img_style)
	card_preview.add_child(image_frame)

	## Host pour centrer CardFace 2:3 dans ImageFrame.
	var face_host := Control.new()
	face_host.name = "CardFaceHost"
	face_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_host.custom_minimum_size = Vector2(120, 160)
	face_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face_host.resized.connect(cbs["face_resized"] as Callable)
	image_frame.add_child(face_host)

	var card_face: Control = CardFaceScript.new()
	card_face.name = "CardFace"
	card_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_host.add_child(card_face)

	## Panneau description Système (droite) — Control libre (pas un Container)
	## pour que CloseButton reste ancré en haut à droite sans recentrage.
	var sheet := Control.new()
	sheet.name = "SheetPanel"
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.visible = false
	var sheet_style := StyleBoxFlat.new()
	sheet_style.bg_color = COLOR_BG
	sheet_style.set_border_width_all(0)
	sheet_style.set_corner_radius_all(2)
	## Marges internes ≥ filet intérieur ; droite alignée sur la gauche.
	sheet_style.content_margin_left = 32
	sheet_style.content_margin_top = 24
	sheet_style.content_margin_right = 32
	sheet_style.content_margin_bottom = 28 ## BottomBar au-dessus du filet doré bas
	## Style aussi sur SheetPanel pour les tests de translucidité.
	sheet.add_theme_stylebox_override("panel", sheet_style)
	sheet.clip_contents = false
	host.add_child(sheet)

	var sheet_body := PanelContainer.new()
	sheet_body.name = "SheetBody"
	sheet_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet_body.add_theme_stylebox_override("panel", sheet_style)
	sheet.add_child(sheet_body)

	var host_sheet := Control.new()
	host_sheet.name = "SheetHost"
	host_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet_body.add_child(host_sheet)

	## Plein rect SheetPanel ; FrameTex/GlowTex débordent en proportion dans system_frame.gd.
	var system_frame: Control = SystemFrameScript.new()
	system_frame.name = "SystemFrame"
	system_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	system_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	system_frame.offset_left = 0.0
	system_frame.offset_top = 0.0
	system_frame.offset_right = 0.0
	system_frame.offset_bottom = 0.0
	sheet.add_child(system_frame)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "SheetVBox"
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 12)
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host_sheet.add_child(root_vbox)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "×"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	close_btn.custom_minimum_size = Vector2(CLOSE_BTN_SIZE, CLOSE_BTN_SIZE)
	close_btn.pressed.connect(cbs["close_pressed"] as Callable)
	## Ancrage top-right libre (parent = Control, pas Container).
	close_btn.anchor_left = 1.0
	close_btn.anchor_top = 0.0
	close_btn.anchor_right = 1.0
	close_btn.anchor_bottom = 0.0
	close_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	close_btn.grow_vertical = Control.GROW_DIRECTION_END
	style_close_button(close_btn)
	sheet.add_child(close_btn)
	place_close_button(close_btn, sheet)

	var detail_area := VBoxContainer.new()
	detail_area.name = "DetailArea"
	detail_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_area.add_theme_constant_override("separation", 8)
	root_vbox.add_child(detail_area)

	## En-tête en deux lignes : badge de type, puis nom sur toute la largeur.
	var header_line := VBoxContainer.new()
	header_line.name = "HeaderLine"
	header_line.alignment = BoxContainer.ALIGNMENT_CENTER
	header_line.add_theme_constant_override("separation", 4)
	header_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_area.add_child(header_line)

	var badge_row := HBoxContainer.new()
	badge_row.name = "TypeBadgeRow"
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_theme_constant_override("separation", 4)
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_line.add_child(badge_row)

	var type_badge_icon := TextureRect.new()
	type_badge_icon.name = "HeaderTypeBadgeIcon"
	type_badge_icon.custom_minimum_size = Vector2(16, 16)
	type_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	type_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	type_badge_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type_badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_row.add_child(type_badge_icon)

	var type_badge := Label.new()
	type_badge.name = "TypeBadge"
	type_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	type_badge.add_theme_font_size_override("font_size", 15)
	type_badge.add_theme_color_override("font_color", COLOR_GOLD)
	badge_row.add_child(type_badge)

	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 26)
	name_label.add_theme_color_override("font_color", COLOR_GOLD)
	header_line.add_child(name_label)

	## Ancien en-tête assistants (conservé masqué pour compatibilité tests/scène).
	var guardian_header := VBoxContainer.new()
	guardian_header.name = "GuardianHeader"
	guardian_header.alignment = BoxContainer.ALIGNMENT_CENTER
	guardian_header.add_theme_constant_override("separation", 4)
	guardian_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guardian_header.visible = false
	detail_area.add_child(guardian_header)

	var guardian_prompt := Label.new()
	guardian_prompt.name = "GuardianPrompt"
	guardian_prompt.text = "Choose a guardian"
	guardian_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guardian_prompt.add_theme_font_size_override("font_size", 16)
	guardian_prompt.add_theme_color_override("font_color", COLOR_GOLD)
	guardian_header.add_child(guardian_prompt)

	## GuardianNameLabel est reconstruit dans EffectChips (EffectChip_Guardian).
	var guardian_name_label: Label = null

	var header_rule := Control.new()
	header_rule.name = "HeaderRule"
	header_rule.custom_minimum_size = Vector2(0, 12)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_rule.draw.connect(cbs["header_rule_draw"] as Callable)
	detail_area.add_child(header_rule)

	var effect_chips := HBoxContainer.new()
	effect_chips.name = "EffectChips"
	effect_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	effect_chips.add_theme_constant_override("separation", 10)
	effect_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_area.add_child(effect_chips)

	var chips_rule := Control.new()
	chips_rule.name = "ChipsRule"
	chips_rule.custom_minimum_size = Vector2(0, 12)
	chips_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips_rule.draw.connect(cbs["chips_rule_draw"] as Callable)
	detail_area.add_child(chips_rule)

	var description_label := Label.new()
	description_label.name = "DescriptionLabel"
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description_label.add_theme_color_override("font_color", COLOR_TEXT)
	description_label.add_theme_font_size_override("font_size", 18)
	detail_area.add_child(description_label)

	## Coût endurance : logo + « −N % » en bas à droite, juste au-dessus de DescRule.
	var stamina_cost_row := HBoxContainer.new()
	stamina_cost_row.name = "StaminaCostRow"
	stamina_cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamina_cost_row.alignment = BoxContainer.ALIGNMENT_END
	stamina_cost_row.add_theme_constant_override("separation", 6)
	stamina_cost_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stamina_cost_row.visible = false
	detail_area.add_child(stamina_cost_row)

	var stamina_cost_icon := TextureRect.new()
	stamina_cost_icon.name = "StaminaCostIcon"
	stamina_cost_icon.custom_minimum_size = Vector2(STAMINA_ICON_SIZE, STAMINA_ICON_SIZE)
	stamina_cost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stamina_cost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stamina_cost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamina_cost_icon.modulate = PortraitStatBars.STAMINA_FILL
	stamina_cost_icon.texture = load_stamina_icon_texture()
	stamina_cost_row.add_child(stamina_cost_icon)

	var stamina_cost_label := Label.new()
	stamina_cost_label.name = "StaminaCostLabel"
	stamina_cost_label.add_theme_color_override("font_color", COLOR_TEXT)
	stamina_cost_label.add_theme_font_size_override("font_size", 18)
	stamina_cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamina_cost_row.add_child(stamina_cost_label)

	var desc_rule := Control.new()
	desc_rule.name = "DescRule"
	desc_rule.custom_minimum_size = Vector2(0, 12)
	desc_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_rule.draw.connect(cbs["desc_rule_draw"] as Callable)
	detail_area.add_child(desc_rule)

	var cost_row := HBoxContainer.new()
	cost_row.name = "CostRow"
	cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_row.add_theme_constant_override("separation", 10)
	detail_area.add_child(cost_row)

	var gold_icon := TextureRect.new()
	gold_icon.name = "GoldIcon"
	gold_icon.custom_minimum_size = Vector2(26, 26)
	gold_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gold_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gold_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_icon.self_modulate = Color("#e8b931")
	var gold_path := "res://assets/icons/currencies/or.png"
	if ResourceLoader.exists(gold_path):
		gold_icon.texture = load(gold_path) as Texture2D
	cost_row.add_child(gold_icon)

	var cost_label := Label.new()
	cost_label.name = "CostLabel"
	cost_label.add_theme_color_override("font_color", COLOR_TEXT)
	cost_label.add_theme_font_size_override("font_size", 18)
	cost_row.add_child(cost_label)

	var status_label := Label.new()
	status_label.name = "StatusLabel"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 16)
	detail_area.add_child(status_label)

	var feedback_label := Label.new()
	feedback_label.name = "FeedbackLabel"
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_label.add_theme_color_override("font_color", COLOR_OK)
	feedback_label.add_theme_font_size_override("font_size", 16)
	detail_area.add_child(feedback_label)

	var action_spacer := Control.new()
	action_spacer.name = "ActionSpacer"
	action_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	action_spacer.custom_minimum_size = Vector2(0, 8)
	root_vbox.add_child(action_spacer)

	var bottom_bar := HBoxContainer.new()
	bottom_bar.name = "BottomBar"
	bottom_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_bar.add_theme_constant_override("separation", 14)
	bottom_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(bottom_bar)

	var target_row := HBoxContainer.new()
	target_row.name = "TargetRow"
	target_row.add_theme_constant_override("separation", 8)
	target_row.mouse_filter = Control.MOUSE_FILTER_STOP
	target_row.visible = false
	bottom_bar.add_child(target_row)

	var target_slots: Array[Control] = []
	var slot_input: Callable = cbs["target_slot_gui_input"] as Callable
	for i in range(TARGET_SLOT_COUNT):
		var slot := PanelContainer.new()
		slot.name = "TargetSlot_%d" % i
		slot.custom_minimum_size = Vector2(TARGET_SLOT_SIZE, TARGET_SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.set_meta("slot_index", i)
		slot.gui_input.connect(slot_input.bind(i))
		style_target_slot(slot, false, false)
		var portrait := TextureRect.new()
		portrait.name = "Portrait"
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.add_child(portrait)
		target_row.add_child(slot)
		target_slots.append(slot)

	var bottom_spacer := Control.new()
	bottom_spacer.name = "BottomSpacer"
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_bar.add_child(bottom_spacer)

	var action_button := Button.new()
	action_button.name = "ActionButton"
	action_button.focus_mode = Control.FOCUS_NONE
	action_button.custom_minimum_size = ACTION_BTN_SIZE
	action_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	action_button.pressed.connect(cbs["action_pressed"] as Callable)
	style_action_button(action_button)
	bottom_bar.add_child(action_button)

	## Espace sous BottomBar : bouton « Choisir » / « Activer » / « Utiliser » au-dessus du filet.
	var bottom_pad := Control.new()
	bottom_pad.name = "BottomPad"
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_pad.custom_minimum_size = Vector2(0, 12)
	root_vbox.add_child(bottom_pad)

	var glyphs: PackedStringArray = resolve_nav_glyphs()
	var nav_glyph_prev: String = glyphs[0]
	var nav_glyph_next: String = glyphs[1]
	var prev_btn := Button.new()
	prev_btn.name = "PrevCardButton"
	prev_btn.text = nav_glyph_prev
	prev_btn.focus_mode = Control.FOCUS_NONE
	prev_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	prev_btn.custom_minimum_size = Vector2(NAV_BTN_SIZE, NAV_BTN_SIZE)
	prev_btn.visible = false
	prev_btn.pressed.connect(cbs["prev_pressed"] as Callable)
	style_nav_button(prev_btn)
	host.add_child(prev_btn)

	var next_btn := Button.new()
	next_btn.name = "NextCardButton"
	next_btn.text = nav_glyph_next
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	next_btn.custom_minimum_size = Vector2(NAV_BTN_SIZE, NAV_BTN_SIZE)
	next_btn.visible = false
	next_btn.pressed.connect(cbs["next_pressed"] as Callable)
	style_nav_button(next_btn)
	host.add_child(next_btn)

	return {
		"dim": dim,
		"card_preview": card_preview,
		"sheet": sheet,
		"sheet_body": sheet_body,
		"system_frame": system_frame,
		"close_btn": close_btn,
		"prev_btn": prev_btn,
		"next_btn": next_btn,
		"image_frame": image_frame,
		"card_face": card_face,
		"detail_area": detail_area,
		"header_line": header_line,
		"badge_row": badge_row,
		"name_label": name_label,
		"type_badge_icon": type_badge_icon,
		"type_badge": type_badge,
		"guardian_header": guardian_header,
		"guardian_prompt": guardian_prompt,
		"guardian_name_label": guardian_name_label,
		"header_rule": header_rule,
		"effect_chips": effect_chips,
		"chips_rule": chips_rule,
		"description_label": description_label,
		"stamina_cost_row": stamina_cost_row,
		"stamina_cost_icon": stamina_cost_icon,
		"stamina_cost_label": stamina_cost_label,
		"desc_rule": desc_rule,
		"cost_row": cost_row,
		"cost_label": cost_label,
		"status_label": status_label,
		"feedback_label": feedback_label,
		"action_spacer": action_spacer,
		"bottom_bar": bottom_bar,
		"target_row": target_row,
		"target_slots": target_slots,
		"action_button": action_button,
		"sheet_style": sheet_style,
		"nav_glyph_prev": nav_glyph_prev,
		"nav_glyph_next": nav_glyph_next,
	}
