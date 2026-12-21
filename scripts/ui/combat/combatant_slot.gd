extends Control

## Slot portrait (ennemi = UI propre ; allié = chrome ancré sur PortraitSlot)

const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")

## Constantes visuelles du widget (dupliquées ; CombatOverlay conserve les siennes).
const SHIELD_ICON := "res://assets/icons/stats/bouclier.png"
const FLEE_ICON := "res://assets/icons/combat_fuite.png"
const DEATH_ICON := "res://assets/icons/combat_mort.png"
const FLEE_LOGO_RATIO := 0.50
const FLEE_LOGO_MIN := 52.0
const FLEE_LOGO_MAX := 56.0
const DEATH_LOGO_RATIO := FLEE_LOGO_RATIO
const DEATH_LOGO_MIN := FLEE_LOGO_MIN
const DEATH_LOGO_MAX := FLEE_LOGO_MAX
const BONUS_BADGE_SIZE := 24.0
const BONUS_TRI_GAP := 3.0
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1)
const COLOR_TEXT := Color(0.925, 0.91, 0.875, 1)
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1)
const COLOR_DEFEAT := Color(0.45, 0.45, 0.48, 1)
const HIBOU_CARD := "res://assets/cards/combat_fee_hibou.png"
const CAILLOU_CARD := "res://assets/cards/combat_caillou.png"
const FEE_CARD := "res://assets/cards/combat_fee.png"
const SQUELETTE_PORTRAIT := "res://assets/portraits/squelette.png"
const TALL_COMBAT_CARDS: PackedStringArray = [HIBOU_CARD, CAILLOU_CARD, FEE_CARD, SQUELETTE_PORTRAIT]
const COMBAT_PORTRAIT_CROPS: Dictionary = {
	"combat_caillou.png": Rect2(0, 138, 768, 768),
	"combat_fee_hibou.png": Rect2(0, 189, 768, 768),
	"combat_fee.png": Rect2(0, 39, 768, 768),
	"squelette.png": Rect2(0, 0, 768, 768),
}

var combatant_id: String = ""
var display_name: String = ""
var team: String = ""
var hp: int = 0
var max_hp: int = 0
var shield_max: float = 0.0
var shield_available: bool = false
var stunned: bool = false
var fled: bool = false
var defeated: bool = false
var portrait_path: String = ""
var has_texture: bool = false
var using_fallback: bool = false

var _frame: PanelContainer
var _portrait: TextureRect
var _fallback: Label
var _name_lbl: Label
var _hp_bar: ProgressBar
var _shield_icon: TextureRect
var _stun_badge: Label
var _status_lbl: Label
var _frame_style: StyleBoxFlat
var _grey_veil: ColorRect
var _flee_logo: TextureRect
var _death_logo: TextureRect
var _highlight_pulse: Tween
var _is_ally_overlay: bool = false
var _portrait_size: Vector2 = Vector2(96, 96)
var _turn_badge: TextureRect = null
var _turn_badge_host: Control = null


func setup_enemy(data: Dictionary, p_size: Vector2) -> void:
	_is_ally_overlay = false
	_portrait_size = p_size
	_apply_common(data)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Hauteur complète (triangle bonus + portrait + nom + PV + statut) pour que le
	## VBox parent réserve la place — sinon EnemyRow reste à h=0 et la barre coupe.
	var slot_h: float = (
		BONUS_BADGE_SIZE
		+ BONUS_TRI_GAP
		+ _portrait_size.y
		+ 2.0 + 14.0 ## nom
		+ 2.0 + float(PortraitStatBars.HP_BAR_HEIGHT)
		+ 2.0 + 18.0 ## icônes
		+ 2.0 + 14.0 ## statut
	)
	custom_minimum_size = Vector2(_portrait_size.x + 8.0, slot_h)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 0)
	root_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(root_col)

	## Triangle « joué ce round » centré au-dessus du cadre (même gap que PortraitSlot).
	_turn_badge_host = Control.new()
	_turn_badge_host.name = "TurnBadgeHost"
	_turn_badge_host.custom_minimum_size = Vector2(
		_portrait_size.x, BONUS_BADGE_SIZE
	)
	_turn_badge_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(_turn_badge_host)

	_turn_badge = TextureRect.new()
	_turn_badge.name = "TurnBonusTriangle"
	_turn_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_turn_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_turn_badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_turn_badge.custom_minimum_size = Vector2(
		BONUS_BADGE_SIZE, BONUS_BADGE_SIZE
	)
	_turn_badge.size = Vector2(BONUS_BADGE_SIZE, BONUS_BADGE_SIZE)
	_turn_badge.position = Vector2(
		(_portrait_size.x - BONUS_BADGE_SIZE) * 0.5,
		0.0
	)
	_turn_badge.visible = false
	_turn_badge_host.add_child(_turn_badge)

	var tri_gap := Control.new()
	tri_gap.name = "TurnBadgeGap"
	tri_gap.custom_minimum_size = Vector2(0, BONUS_TRI_GAP)
	tri_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(tri_gap)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.add_child(col)

	_frame = PanelContainer.new()
	_frame.custom_minimum_size = _portrait_size
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color(0.08, 0.08, 0.10, 0.9)
	_frame_style.border_color = Color(0.55, 0.55, 0.58, 1)
	_frame_style.set_border_width_all(1)
	_frame_style.set_corner_radius_all(2)
	_frame.add_theme_stylebox_override("panel", _frame_style)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_frame)

	var portrait_host := Control.new()
	portrait_host.custom_minimum_size = Vector2(
		maxf(8.0, _portrait_size.x - 4.0), maxf(8.0, _portrait_size.y - 4.0)
	)
	portrait_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(portrait_host)

	_portrait = TextureRect.new()
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_host.add_child(_portrait)

	_fallback = Label.new()
	_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fallback.add_theme_font_size_override("font_size", 32)
	_fallback.add_theme_color_override("font_color", COLOR_TEXT)
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_host.add_child(_fallback)

	_load_portrait()
	_build_flee_logo(portrait_host)
	_build_death_logo(portrait_host)

	_name_lbl = Label.new()
	_name_lbl.text = display_name
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_name_lbl.add_theme_font_size_override("font_size", 10)
	_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_name_lbl)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0
	_hp_bar.max_value = maxi(1, max_hp)
	_hp_bar.value = hp
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(_portrait_size.x, float(PortraitStatBars.HP_BAR_HEIGHT))
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = PortraitStatBars.HP_BG
	bg.set_content_margin_all(0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = PortraitStatBars.HP_FILL
	fill.set_content_margin_all(0)
	_hp_bar.add_theme_stylebox_override("background", bg)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	col.add_child(_hp_bar)

	_build_status_icons(col)
	_refresh_visuals()


func setup_ally(data: Dictionary) -> void:
	_is_ally_overlay = true
	_apply_common(data)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	has_texture = false
	using_fallback = false

	_frame = PanelContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color(0, 0, 0, 0)
	_frame_style.border_color = Color(0, 0, 0, 0)
	_frame_style.set_border_width_all(0)
	_frame_style.set_corner_radius_all(2)
	_frame.add_theme_stylebox_override("panel", _frame_style)
	add_child(_frame)

	_grey_veil = ColorRect.new()
	_grey_veil.color = Color(0.02, 0.02, 0.04, 0.55)
	_grey_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grey_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grey_veil.visible = false
	add_child(_grey_veil)

	## Pas de ProgressBar alliée : on pilote la vraie %HpBar du PortraitSlot.
	_hp_bar = null

	_build_flee_logo(self)
	_build_death_logo(self)

	_shield_icon = TextureRect.new()
	_shield_icon.custom_minimum_size = Vector2(16, 16)
	_shield_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shield_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shield_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHIELD_ICON):
		_shield_icon.texture = load(SHIELD_ICON) as Texture2D
	add_child(_shield_icon)

	_stun_badge = Label.new()
	_stun_badge.text = "Stunned"
	_stun_badge.add_theme_color_override("font_color", COLOR_GOLD)
	_stun_badge.add_theme_font_size_override("font_size", 10)
	_stun_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stun_badge)

	## Bas du portrait : ne chevauche pas le logo de fuite centré.
	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_status_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_status_lbl)

	_refresh_visuals()


func _apply_common(data: Dictionary) -> void:
	combatant_id = str(data.get("id", ""))
	display_name = str(data.get("name", combatant_id))
	team = str(data.get("team", ""))
	hp = int(data.get("hp", 0))
	max_hp = int(data.get("max_hp", 1))
	shield_max = float(data.get("shield", 0.0))
	shield_available = shield_max > 0.0
	stunned = bool(data.get("stunned", false))
	portrait_path = str(data.get("portrait_path", ""))


func _build_status_icons(parent: Control) -> void:
	var icons := HBoxContainer.new()
	icons.alignment = BoxContainer.ALIGNMENT_CENTER
	icons.add_theme_constant_override("separation", 6)
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icons)

	_shield_icon = TextureRect.new()
	_shield_icon.custom_minimum_size = Vector2(16, 16)
	_shield_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shield_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shield_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHIELD_ICON):
		_shield_icon.texture = load(SHIELD_ICON) as Texture2D
	icons.add_child(_shield_icon)

	_stun_badge = Label.new()
	_stun_badge.text = "Stunned"
	_stun_badge.add_theme_color_override("font_color", COLOR_GOLD)
	_stun_badge.add_theme_font_size_override("font_size", 10)
	_stun_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons.add_child(_stun_badge)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_status_lbl)


func apply_anchor_rect(rect: Rect2) -> void:
	if not _is_ally_overlay:
		return
	position = rect.position
	size = rect.size
	custom_minimum_size = rect.size
	_portrait_size = rect.size
	if _shield_icon != null:
		_shield_icon.position = Vector2(2, 2)
		_shield_icon.size = Vector2(16, 16)
	if _stun_badge != null:
		_stun_badge.position = Vector2(rect.size.x - 48, 2)
	_layout_flee_logo()
	_layout_death_logo()


func _load_portrait() -> void:
	has_texture = false
	using_fallback = true
	_portrait.texture = null
	_fallback.text = display_name.substr(0, 1).to_upper() if display_name != "" else "?"
	_fallback.visible = true
	if portrait_path == "" or not ResourceLoader.exists(portrait_path):
		return
	var base_name: String = portrait_path.get_file()
	## Cartes combat 2:3 — cadrages Anthony si connus, sinon haut/centre.
	if (
		COMBAT_PORTRAIT_CROPS.has(base_name)
		or _is_tall_combat_card(portrait_path)
	):
		var tex: Texture2D = load(portrait_path) as Texture2D
		if tex == null:
			return
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		if COMBAT_PORTRAIT_CROPS.has(base_name):
			atlas.region = combat_portrait_crop_region(
				base_name, Vector2(tw, th)
			)
		else:
			var side: float = minf(tw, th * 0.55)
			var x: float = (tw - side) * 0.5
			var y: float = th * 0.08
			atlas.region = Rect2(x, y, side, side)
		atlas.filter_clip = true
		_portrait.texture = atlas
	else:
		var cropped: AtlasTexture = PortraitCrop.atlas_for(portrait_path)
		if cropped != null:
			_portrait.texture = cropped
		else:
			var tex2: Texture2D = load(portrait_path) as Texture2D
			if tex2 == null:
				return
			_portrait.texture = tex2
	has_texture = true
	using_fallback = false
	_fallback.visible = false


func is_active_for_aggro() -> bool:
	return not fled and not defeated and hp > 0


func get_hp_text() -> String:
	return "%d / %d" % [hp, max_hp]


func get_portrait_center_global() -> Vector2:
	if _frame != null and _frame.size.x > 0.0:
		return _frame.global_position + _frame.size * 0.5
	return global_position + size * 0.5


func set_hp(value: int) -> void:
	hp = maxi(0, value)
	_refresh_visuals()


func set_shield_available(on: bool) -> void:
	shield_available = on and shield_max > 0.0
	_refresh_visuals()


func set_stunned(on: bool) -> void:
	stunned = on
	_refresh_visuals()


func set_fled(on: bool) -> void:
	fled = on
	_refresh_visuals()


func set_defeated(on: bool) -> void:
	defeated = on
	if on:
		hp = 0
	_refresh_visuals()


func is_flee_logo_visible() -> bool:
	return _flee_logo != null and _flee_logo.visible


func is_death_logo_visible() -> bool:
	return _death_logo != null and _death_logo.visible


func _flee_logo_side() -> float:
	var base: float = _portrait_size.x if _portrait_size.x > 1.0 else size.x
	if base < 1.0:
		base = 96.0
	return clampf(base * FLEE_LOGO_RATIO, FLEE_LOGO_MIN, FLEE_LOGO_MAX)


func _death_logo_side() -> float:
	var base: float = _portrait_size.x if _portrait_size.x > 1.0 else size.x
	if base < 1.0:
		base = 96.0
	return clampf(
		base * DEATH_LOGO_RATIO,
		DEATH_LOGO_MIN,
		DEATH_LOGO_MAX
	)


func _build_flee_logo(parent: Control) -> void:
	var side: float = _flee_logo_side()
	_flee_logo = TextureRect.new()
	_flee_logo.name = "FleeLogo"
	_flee_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flee_logo.visible = false
	_flee_logo.modulate = Color.WHITE
	_flee_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flee_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flee_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_flee_logo.custom_minimum_size = Vector2(side, side)
	_flee_logo.size = Vector2(side, side)
	if ResourceLoader.exists(FLEE_ICON):
		_flee_logo.texture = load(FLEE_ICON) as Texture2D
	parent.add_child(_flee_logo)
	if not parent.resized.is_connected(_layout_flee_logo):
		parent.resized.connect(_layout_flee_logo)
	_layout_flee_logo()


func _layout_flee_logo() -> void:
	if _flee_logo == null:
		return
	var side: float = _flee_logo_side()
	_flee_logo.custom_minimum_size = Vector2(side, side)
	_flee_logo.size = Vector2(side, side)
	var host_w: float = size.x
	var host_h: float = size.y
	if not _is_ally_overlay and _flee_logo.get_parent() != null:
		var p: Control = _flee_logo.get_parent() as Control
		if p != null and p.size.x > 1.0:
			host_w = p.size.x
			host_h = p.size.y
		elif _portrait_size.x > 1.0:
			host_w = maxf(8.0, _portrait_size.x - 4.0)
			host_h = maxf(8.0, _portrait_size.y - 4.0)
	_flee_logo.position = Vector2((host_w - side) * 0.5, (host_h - side) * 0.5)


func _build_death_logo(parent: Control) -> void:
	var side: float = _death_logo_side()
	_death_logo = TextureRect.new()
	_death_logo.name = "DeathLogo"
	_death_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_logo.visible = false
	_death_logo.modulate = Color.WHITE
	_death_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_death_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_death_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_death_logo.custom_minimum_size = Vector2(side, side)
	_death_logo.size = Vector2(side, side)
	if ResourceLoader.exists(DEATH_ICON):
		_death_logo.texture = load(DEATH_ICON) as Texture2D
	parent.add_child(_death_logo)
	if not parent.resized.is_connected(_layout_death_logo):
		parent.resized.connect(_layout_death_logo)
	_layout_death_logo()


func _layout_death_logo() -> void:
	if _death_logo == null:
		return
	var side: float = _death_logo_side()
	_death_logo.custom_minimum_size = Vector2(side, side)
	_death_logo.size = Vector2(side, side)
	var host_w: float = size.x
	var host_h: float = size.y
	if not _is_ally_overlay and _death_logo.get_parent() != null:
		var p: Control = _death_logo.get_parent() as Control
		if p != null and p.size.x > 1.0:
			host_w = p.size.x
			host_h = p.size.y
		elif _portrait_size.x > 1.0:
			host_w = maxf(8.0, _portrait_size.x - 4.0)
			host_h = maxf(8.0, _portrait_size.y - 4.0)
	_death_logo.position = Vector2((host_w - side) * 0.5, (host_h - side) * 0.5)


func set_turn_badge(state: String, ready_tex: Texture2D, used_tex: Texture2D) -> void:
	if _turn_badge == null:
		return
	match state:
		"ready":
			_turn_badge.visible = true
			if ready_tex != null:
				_turn_badge.texture = ready_tex
		"used":
			_turn_badge.visible = true
			if used_tex != null:
				_turn_badge.texture = used_tex
			elif ready_tex != null:
				_turn_badge.texture = ready_tex
		_:
			_turn_badge.visible = false


func set_highlight(on: bool) -> void:
	if _frame_style == null:
		return
	if _highlight_pulse != null and is_instance_valid(_highlight_pulse):
		_highlight_pulse.kill()
		_highlight_pulse = null
	if on:
		_frame_style.border_color = COLOR_GOLD
		_frame_style.set_border_width_all(3 if _is_ally_overlay else 2)
		if _is_ally_overlay:
			_frame_style.bg_color = Color(0.788, 0.635, 0.153, 0.12)
			_highlight_pulse = create_tween()
			_highlight_pulse.set_loops()
			_highlight_pulse.tween_property(_frame, "modulate", Color(1.15, 1.1, 0.9, 1), 0.35)
			_highlight_pulse.tween_property(_frame, "modulate", Color.WHITE, 0.35)
	else:
		if _is_ally_overlay:
			_frame_style.border_color = Color(0, 0, 0, 0)
			_frame_style.set_border_width_all(0)
			_frame_style.bg_color = Color(0, 0, 0, 0)
			if _frame != null:
				_frame.modulate = Color.WHITE
		else:
			_frame_style.border_color = Color(0.55, 0.55, 0.58, 1)
			_frame_style.set_border_width_all(1)


func flash_hit() -> void:
	modulate = Color(1.4, 0.7, 0.7, 1)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color.WHITE, 0.25)


func _refresh_visuals() -> void:
	## Alliés : pas de _hp_bar locale (vraie barre PortraitSlot pilotée par l'overlay).
	if _hp_bar != null and not _is_ally_overlay:
		_hp_bar.max_value = maxi(1, max_hp)
		_hp_bar.value = hp
	if _shield_icon != null:
		_shield_icon.visible = shield_max > 0.0
		_shield_icon.modulate = Color.WHITE if shield_available else Color(0.35, 0.35, 0.38, 0.7)
	if _stun_badge != null:
		_stun_badge.visible = stunned
	if _grey_veil != null:
		_grey_veil.visible = fled or defeated
	if fled:
		if not _is_ally_overlay:
			modulate = Color(0.55, 0.55, 0.58, 0.85)
		if _status_lbl != null:
			_status_lbl.text = "Fleeing"
			_status_lbl.visible = true
	elif defeated:
		if not _is_ally_overlay:
			modulate = COLOR_DEFEAT
		if _status_lbl != null:
			_status_lbl.text = "Defeated"
			_status_lbl.visible = true
	else:
		if not stunned and not _is_ally_overlay:
			modulate = Color.WHITE
		if _status_lbl != null:
			_status_lbl.text = ""
			_status_lbl.visible = false
	if _flee_logo != null:
		_flee_logo.visible = fled and not defeated
		_flee_logo.modulate = Color.WHITE
		if _flee_logo.visible:
			_layout_flee_logo()
	if _death_logo != null:
		## Mort seulement : un fuyard garde le logo de fuite, jamais celui de mort.
		_death_logo.visible = defeated and not fled
		_death_logo.modulate = Color.WHITE
		if _death_logo.visible:
			_layout_death_logo()


static func _is_tall_combat_card(path: String) -> bool:
	if path in TALL_COMBAT_CARDS:
		return true
	var base: String = path.get_file()
	if COMBAT_PORTRAIT_CROPS.has(base):
		return true
	return (
		base == "combat_fee_hibou.png"
		or base == "combat_caillou.png"
		or base == "combat_fee.png"
		or base == "squelette.png"
	)


static func combat_portrait_crop_region(path: String, tex_size: Vector2 = Vector2.ZERO) -> Rect2:
	var base: String = path.get_file() if path.contains("/") or path.contains("\\") else path
	if not COMBAT_PORTRAIT_CROPS.has(base):
		return Rect2()
	var crop: Rect2 = COMBAT_PORTRAIT_CROPS[base] as Rect2
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return crop
	var x: float = clampf(crop.position.x, 0.0, maxf(0.0, tex_size.x - 1.0))
	var y: float = clampf(crop.position.y, 0.0, maxf(0.0, tex_size.y - 1.0))
	var w: float = minf(crop.size.x, tex_size.x - x)
	var h: float = minf(crop.size.y, tex_size.y - y)
	return Rect2(x, y, w, h)
