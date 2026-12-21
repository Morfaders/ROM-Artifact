extends RefCounted

## Construction de l'arborescence UI + styles / police Cinzel du dilemme.
## Aucune référence à dilemma_overlay.gd : l'hôte et les Callables sont injectés.

const CardFaceScript := preload("res://scripts/ui/card_face.gd")

## Constantes visuelles (dupliquées ; dilemma_overlay.gd conserve les siennes).
const Z_OVERLAY := 90
const VEIL_ALPHA := 0.62
const NAV_BTN_SIZE := 44.0
const ACTION_BTN_SIZE := Vector2(190.0, 48.0)
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1)
const COLOR_GOLD_BRIGHT := Color(0.973, 0.847, 0.471, 1)
const COLOR_MUTED := Color(0.72, 0.70, 0.64, 0.92)
const COLOR_TEXT := Color(0.945, 0.910, 0.835, 1)
const COLOR_BG := Color(0.055, 0.045, 0.035, 0.78)
const COLOR_OK := Color(0.361, 0.729, 0.494, 1)
const CINZEL_PATHS: Array[String] = [
	"res://assets/fonts/cinzel-latin-700-normal.woff2",
	"res://assets/fonts/Cinzel.ttf",
]


static func load_cinzel() -> Font:
	for path in CINZEL_PATHS:
		if ResourceLoader.exists(path):
			var font: Font = load(path) as Font
			if font != null:
				return font
	return null


static func style_action_button(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.08, 0.05, 0.82)
	normal.set_border_width_all(2)
	normal.border_color = COLOR_GOLD
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.18, 0.14, 0.06, 0.9)
	hover.border_color = Color(1.0, 0.945, 0.722, 1)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.14, 0.11, 0.05, 0.95)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.945, 0.722, 1))
	btn.add_theme_font_size_override("font_size", 20)


static func style_nav_button(btn: Button) -> void:
	style_action_button(btn)
	var radius: int = int(round(NAV_BTN_SIZE * 0.5))
	for style_name in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBox = btn.get_theme_stylebox(style_name)
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).set_corner_radius_all(radius)
	btn.add_theme_font_size_override("font_size", 22)


## Construit l'arbre éventail (noms / hiérarchie / styles / connexions identiques).
## La fiche en avant-plan est CardDetailPanel, ajoutée par DilemmaOverlay.
## `cbs` : veil_gui_input.
static func build(host: Control, cbs: Dictionary) -> Dictionary:
	host.name = "DilemmaOverlay"
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_STOP
	host.z_index = Z_OVERLAY
	host.visible = false
	host.focus_mode = Control.FOCUS_ALL
	host.clip_contents = false

	var veil := ColorRect.new()
	veil.name = "Veil"
	veil.color = Color(0.02, 0.02, 0.04, VEIL_ALPHA)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(cbs["veil_gui_input"] as Callable)
	host.add_child(veil)

	var fan_root := Control.new()
	fan_root.name = "FanRoot"
	fan_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fan_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(fan_root)

	var title_label := Label.new()
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_color_override("font_color", COLOR_GOLD)
	title_label.add_theme_font_size_override("font_size", 32)
	var cinzel: Font = load_cinzel()
	if cinzel != null:
		title_label.add_theme_font_override("font", cinzel)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan_root.add_child(title_label)

	var subtitle_label := Label.new()
	subtitle_label.name = "SubtitleLabel"
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.add_theme_color_override("font_color", COLOR_MUTED)
	subtitle_label.add_theme_font_size_override("font_size", 16)
	subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan_root.add_child(subtitle_label)

	var fan_host := Control.new()
	fan_host.name = "FanHost"
	fan_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan_root.add_child(fan_host)

	return {
		"veil": veil,
		"fan_root": fan_root,
		"title_label": title_label,
		"subtitle_label": subtitle_label,
		"fan_host": fan_host,
	}


## Recrée les slots d'éventail (noms / metas / connexions identiques).
## `on_hover` : Callable(slot, hovered) ; `on_gui_input` : Callable(event, card).
static func rebuild_cards(
	fan_host: Control,
	cards: Array,
	on_hover: Callable,
	on_gui_input: Callable
) -> Dictionary:
	var displayed_cards: Array = []
	var card_slots: Array[Control] = []
	if fan_host == null:
		return {"displayed_cards": displayed_cards, "card_slots": card_slots}
	for child in fan_host.get_children():
		fan_host.remove_child(child)
		child.queue_free()
	for entry in cards:
		var card: CardData = entry as CardData
		if card == null:
			continue
		displayed_cards.append(card)
		var slot := Control.new()
		slot.name = "DilemmaCard_%s" % str(card.id)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.set_meta("card", card)
		slot.set_meta("index", displayed_cards.size() - 1)
		var face: Control = CardFaceScript.new() as Control
		face.name = "CardFace"
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if face.has_method("setup"):
			face.call("setup", card)
		slot.add_child(face)
		slot.mouse_entered.connect(on_hover.bind(slot, true))
		slot.mouse_exited.connect(on_hover.bind(slot, false))
		slot.gui_input.connect(on_gui_input.bind(card))
		fan_host.add_child(slot)
		card_slots.append(slot)
	return {"displayed_cards": displayed_cards, "card_slots": card_slots}
