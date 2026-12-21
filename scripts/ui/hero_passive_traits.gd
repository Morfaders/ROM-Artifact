extends RefCounted
class_name HeroPassiveTraits

## Zones d'icônes traits passifs (permanents / temporaires) — bas de Page_principal.

const HoverDetailPopupScript := preload("res://scripts/ui/hover_detail_popup.gd")
const HeroStatsLib := preload("res://scripts/stats/hero_stats.gd")

const ICON_PX := 36.0
const EMPTY_SLOT_COUNT := 3
const SECTION_MIN_H := 88.0
const ZONE_TITLE_SIZE := 16
const BADGE_FONT_SIZE := 14
const FAMINE_STACKS_FONT := 11
const FAMINE_ICON_PATH := "res://assets/icons/status/icon_famine_white.png"
const FAMINE_HOVER_BODY := (
	"-5% per stack on Vitality, Dexterity, Strength, Magic, Intelligence, and Charisma "
	+ "(max 10 stacks, -50%). +1 stack per turn without enough food; "
	+ "-1 stack per turn when the group can eat."
)

const COLOR_BG := Color(0.086, 0.086, 0.102, 1) ## #16161a
const COLOR_BORDER := Color(0.29, 0.29, 0.314, 1) ## ~#4a4a50
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1) ## #9a958c
const COLOR_ITEM_BG := Color(0.106, 0.106, 0.122, 1) ## #1b1b1f
const COLOR_GHOST_BG := Color(0.106, 0.106, 0.122, 0.35)
const COLOR_GHOST_BORDER := Color(0.29, 0.29, 0.314, 0.45)
const COLOR_TEXT := Color(0.925, 0.91, 0.875, 1) ## #ece8df
const COLOR_FAMINE_BORDER := Color(0.941176, 0.376471, 0.376471, 0.55) ## légère #F06060


static func build_section() -> Control:
	var section := PanelContainer.new()
	section.name = "PassiveTraitsSection"
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.custom_minimum_size = Vector2(0, SECTION_MIN_H)
	var section_style := StyleBoxFlat.new()
	section_style.bg_color = Color(0, 0, 0, 0)
	section_style.set_border_width_all(0)
	section_style.border_width_top = 1
	section_style.border_color = COLOR_BORDER
	section_style.set_content_margin_all(0)
	section_style.content_margin_top = 10
	section.add_theme_stylebox_override("panel", section_style)

	var row := HBoxContainer.new()
	row.name = "TraitsRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 0)
	section.add_child(row)

	row.add_child(_build_zone("PermanentTraitsZone", "Permanent passives", "PermanentTraitsIcons"))

	var sep := ColorRect.new()
	sep.name = "TraitsSeparator"
	sep.color = COLOR_BORDER
	sep.custom_minimum_size = Vector2(1, 0)
	sep.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sep)

	row.add_child(_build_zone("TemporaryTraitsZone", "Temporary passives", "TemporaryTraitsIcons"))

	refresh(section, [], [])
	return section


static func famine_hover_payload(stacks: int) -> Dictionary:
	var n: int = HeroStatsLib.clamp_famine_stacks(stacks)
	if n <= 0:
		return {}
	var pct: int = int(round(float(n) * HeroStatsLib.FAMINE_PENALTY_PER_STACK * 100.0))
	return {
		"title": "Starvation",
		"body": "%s\n\nCurrent stacks: ×%d (-%d%%)." % [FAMINE_HOVER_BODY, n, pct],
	}


static func refresh(
	section: Control,
	permanent: Array,
	temporary: Array,
	popup: Variant = null,
	famine_stacks: int = 0
) -> void:
	if section == null:
		return
	var perm_icons: HFlowContainer = section.find_child("PermanentTraitsIcons", true, false) as HFlowContainer
	var temp_icons: HFlowContainer = section.find_child("TemporaryTraitsIcons", true, false) as HFlowContainer
	_fill_icons(perm_icons, permanent, popup, 0)
	_fill_icons(temp_icons, temporary, popup, famine_stacks)


static func _build_zone(zone_name: String, title_text: String, icons_name: String) -> Control:
	var zone := VBoxContainer.new()
	zone.name = zone_name
	zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zone.size_flags_vertical = Control.SIZE_EXPAND_FILL
	zone.add_theme_constant_override("separation", 8)

	## Marges internes pour écarter le contenu du séparateur.
	var pad := MarginContainer.new()
	pad.name = "%sPad" % zone_name
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if zone_name == "PermanentTraitsZone":
		pad.add_theme_constant_override("margin_right", 12)
	else:
		pad.add_theme_constant_override("margin_left", 12)
	zone.add_child(pad)

	var inner := VBoxContainer.new()
	inner.name = "%sInner" % zone_name
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 8)
	pad.add_child(inner)

	var title := Label.new()
	title.name = "%sTitle" % zone_name
	title.text = title_text
	title.add_theme_color_override("font_color", COLOR_GOLD)
	title.add_theme_font_size_override("font_size", ZONE_TITLE_SIZE)
	inner.add_child(title)

	var icons := HFlowContainer.new()
	icons.name = icons_name
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icons.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icons.add_theme_constant_override("h_separation", 8)
	icons.add_theme_constant_override("v_separation", 8)
	inner.add_child(icons)
	return zone


static func _fill_icons(
	container: HFlowContainer, traits: Array, popup: Variant = null, famine_stacks: int = 0
) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var stacks: int = HeroStatsLib.clamp_famine_stacks(famine_stacks)
	var has_famine: bool = stacks > 0
	var valid: Array = []
	var list: Array = traits if traits != null else []
	for entry in list:
		if typeof(entry) == TYPE_DICTIONARY:
			valid.append(entry)
	if not has_famine and valid.is_empty():
		for i in range(EMPTY_SLOT_COUNT):
			container.add_child(_make_ghost_slot(i))
		return
	var filled := 0
	if has_famine:
		container.add_child(_make_famine_slot(stacks, popup))
		filled += 1
	var index := 0
	for entry in valid:
		container.add_child(_make_trait_icon(entry as Dictionary, index, popup))
		index += 1
		filled += 1
	## Famine seule : compléter jusqu'à 3 ronds visibles (fantômes).
	if has_famine and valid.is_empty():
		var ghost_i := 0
		while filled < EMPTY_SLOT_COUNT:
			container.add_child(_make_ghost_slot(ghost_i))
			ghost_i += 1
			filled += 1


static func _make_famine_slot(stacks: int, popup: Variant = null) -> Control:
	var cell := PanelContainer.new()
	cell.name = "FamineSlot"
	cell.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.tooltip_text = ""
	cell.clip_contents = false

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_ITEM_BG
	style.set_border_width_all(1)
	style.border_color = COLOR_FAMINE_BORDER
	style.set_corner_radius_all(int(ICON_PX * 0.5))
	style.set_content_margin_all(3)
	cell.add_theme_stylebox_override("panel", style)

	var inner := Control.new()
	inner.name = "FamineSlotInner"
	inner.custom_minimum_size = Vector2(ICON_PX - 6.0, ICON_PX - 6.0)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.clip_contents = false
	cell.add_child(inner)

	var icon := TextureRect.new()
	icon.name = "FamineIcon"
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(FAMINE_ICON_PATH):
		icon.texture = load(FAMINE_ICON_PATH) as Texture2D
	inner.add_child(icon)

	var badge_wrap := PanelContainer.new()
	badge_wrap.name = "FamineStacksBadge"
	badge_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(0.05, 0.05, 0.06, 0.88)
	badge_style.set_corner_radius_all(3)
	badge_style.content_margin_left = 3
	badge_style.content_margin_right = 3
	badge_style.content_margin_top = 1
	badge_style.content_margin_bottom = 1
	badge_wrap.add_theme_stylebox_override("panel", badge_style)
	badge_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	badge_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	badge_wrap.offset_left = -2.0
	badge_wrap.offset_top = -2.0
	badge_wrap.offset_right = 4.0
	badge_wrap.offset_bottom = 4.0

	var stacks_lbl := Label.new()
	stacks_lbl.name = "FamineStacksLabel"
	stacks_lbl.text = "×%d" % stacks
	stacks_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	stacks_lbl.add_theme_font_size_override("font_size", FAMINE_STACKS_FONT)
	stacks_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stacks_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_wrap.add_child(stacks_lbl)
	inner.add_child(badge_wrap)

	if popup != null and popup is PanelContainer and popup.has_method("show_for"):
		var stacks_capture: int = stacks
		HoverDetailPopupScript.attach(
			cell,
			popup,
			func() -> Dictionary:
				return famine_hover_payload(stacks_capture)
		)
	return cell


static func _make_ghost_slot(index: int) -> Control:
	var cell := PanelContainer.new()
	cell.name = "TraitGhost%d" % index
	cell.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_GHOST_BG
	style.set_border_width_all(1)
	style.border_color = COLOR_GHOST_BORDER
	style.set_corner_radius_all(int(ICON_PX * 0.5))
	style.set_content_margin_all(0)
	cell.add_theme_stylebox_override("panel", style)
	return cell


static func _make_trait_icon(trait_data: Dictionary, index: int, popup: Variant = null) -> Control:
	var trait_name: String = str(trait_data.get("name", "")).strip_edges()
	var trait_id: String = str(trait_data.get("id", "")).strip_edges()
	var icon_path: String = str(trait_data.get("icon_path", "")).strip_edges()
	var description: String = str(trait_data.get("description", "")).strip_edges()
	var display_name: String = trait_name if trait_name != "" else (trait_id if trait_id != "" else "?")

	var cell := PanelContainer.new()
	cell.name = "TraitIcon%d" % index
	cell.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.tooltip_text = ""
	cell.set_meta("trait_title", display_name)
	cell.set_meta("trait_body", description)

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_ITEM_BG
	style.set_border_width_all(1)
	style.border_color = COLOR_BORDER
	style.set_corner_radius_all(int(ICON_PX * 0.5))
	style.set_content_margin_all(3)
	cell.add_theme_stylebox_override("panel", style)
	cell.clip_contents = true

	var tex: Texture2D = null
	if icon_path != "" and ResourceLoader.exists(icon_path):
		tex = load(icon_path) as Texture2D
	if tex != null:
		var icon := TextureRect.new()
		icon.name = "TraitTexture"
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(ICON_PX - 6.0, ICON_PX - 6.0)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
	else:
		var badge := Label.new()
		badge.name = "TraitBadge"
		badge.text = _initial_of(display_name)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_color_override("font_color", COLOR_TEXT)
		badge.add_theme_font_size_override("font_size", BADGE_FONT_SIZE)
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge.size_flags_vertical = Control.SIZE_EXPAND_FILL
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(badge)

	if popup != null and popup is PanelContainer and popup.has_method("show_for"):
		var title_capture: String = display_name
		var body_capture: String = description
		HoverDetailPopupScript.attach(
			cell,
			popup,
			func() -> Dictionary:
				return {"title": title_capture, "body": body_capture}
		)
	return cell


static func _initial_of(text: String) -> String:
	var cleaned: String = text.strip_edges()
	if cleaned.is_empty():
		return "?"
	return cleaned.substr(0, 1).to_upper()
