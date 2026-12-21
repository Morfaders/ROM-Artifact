extends Control
## Curseur −100..+100 : barre d'énergie en 4 couches (architecture SystemFrame).
## BeamTex + BeamGlow + BeamBranches + BarSparks ; étoile texture dans Pill.

const EDGE_PAD := 5.0
const SLIDER_H := 28.0
const BEAM_H := 10.0
const STAR_SIZE := 28.0
const CORE_GLOW_SIZE := 14.0
const MENACE_CORE_SIZE := 7.0
const BRANCH_PAD_Y := 5.0

const BEAM_TEX_PATH := "res://assets/ui/energy_slider_beam.png"
const NODE_TEX_PATH := "res://assets/ui/energy_slider_node.png"
const SPARK_TEX_PATH := "res://assets/ui/gold_spark.png"
const GLOW_SHADER_PATH := "res://shaders/energy_slider.gdshader"
const BRANCH_SHADER_PATH := "res://shaders/energy_slider_branches.gdshader"

const SILVER := Color(0.784, 0.784, 0.816, 1.0) ## #c8c8d0
const MENACE_CORE := Color(0.047, 0.055, 0.071, 1.0) ## #0c0e12
const WHITE_GOLD := Color(1.0, 0.94, 0.72, 0.6)

var show_axis: bool = true
var _ratio: float = 0.5
var _value: Variant = null
var _pill_color: Color = Color(0.29, 0.557, 0.769, 1)
var _tint: Color = Color(0.29, 0.557, 0.769, 1)

var _beam_tex: TextureRect
var _fill_clip: Control
var _fill_tex: TextureRect
var _zero_mark: ColorRect
var _beam_glow: ColorRect
var _glow_mat: ShaderMaterial
var _beam_branches: ColorRect
var _branches_mat: ShaderMaterial
var _sparks: CPUParticles2D
var _pill: Control
var _star_tex: TextureRect
var _core_glow: TextureRect

var _beam_texture: Texture2D
var _node_texture: Texture2D
var _spark_texture: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	texture_filter = TEXTURE_FILTER_LINEAR
	custom_minimum_size = Vector2(40, SLIDER_H)
	_ensure_layers()
	_apply_wave_desync()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	_layout_all()
	_sync_layers()
	_sync_mouse_filter()


func _ensure_layers() -> void:
	if _beam_texture == null and ResourceLoader.exists(BEAM_TEX_PATH):
		_beam_texture = load(BEAM_TEX_PATH) as Texture2D
	if _node_texture == null and ResourceLoader.exists(NODE_TEX_PATH):
		_node_texture = load(NODE_TEX_PATH) as Texture2D
	if _spark_texture == null and ResourceLoader.exists(SPARK_TEX_PATH):
		_spark_texture = load(SPARK_TEX_PATH) as Texture2D

	## Retirer l'ancien EnergyBar procédural s'il reste.
	var legacy_energy: Node = get_node_or_null("EnergyBar")
	if legacy_energy != null:
		remove_child(legacy_energy)
		legacy_energy.queue_free()

	_beam_tex = get_node_or_null("BeamTex") as TextureRect
	if _beam_tex == null:
		_beam_tex = TextureRect.new()
		_beam_tex.name = "BeamTex"
		_beam_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_beam_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_beam_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_beam_tex.texture_filter = TEXTURE_FILTER_LINEAR
		add_child(_beam_tex)
		move_child(_beam_tex, 0)
	_beam_tex.texture = _beam_texture

	_fill_clip = get_node_or_null("BeamFillClip") as Control
	if _fill_clip == null:
		_fill_clip = Control.new()
		_fill_clip.name = "BeamFillClip"
		_fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fill_clip.clip_contents = true
		add_child(_fill_clip)
	_fill_tex = _fill_clip.get_node_or_null("BeamFill") as TextureRect
	if _fill_tex == null:
		_fill_tex = TextureRect.new()
		_fill_tex.name = "BeamFill"
		_fill_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fill_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_fill_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_fill_tex.texture_filter = TEXTURE_FILTER_LINEAR
		_fill_clip.add_child(_fill_tex)
	_fill_tex.texture = _beam_texture

	_zero_mark = get_node_or_null("ZeroMark") as ColorRect
	if _zero_mark == null:
		_zero_mark = ColorRect.new()
		_zero_mark.name = "ZeroMark"
		_zero_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_zero_mark)

	_beam_glow = get_node_or_null("BeamGlow") as ColorRect
	if _beam_glow == null:
		_beam_glow = ColorRect.new()
		_beam_glow.name = "BeamGlow"
		_beam_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_beam_glow.color = Color(1, 1, 1, 1)
		add_child(_beam_glow)
	if _glow_mat == null:
		var glow_sh: Shader = load(GLOW_SHADER_PATH) as Shader
		## Matériau unique par instance (évite des uniforms partagés entre barres).
		var existing_glow: Material = _beam_glow.material
		if existing_glow is ShaderMaterial:
			_glow_mat = (existing_glow as ShaderMaterial).duplicate() as ShaderMaterial
		else:
			_glow_mat = ShaderMaterial.new()
			_glow_mat.shader = glow_sh
		_beam_glow.material = _glow_mat

	_beam_branches = get_node_or_null("BeamBranches") as ColorRect
	if _beam_branches == null:
		_beam_branches = ColorRect.new()
		_beam_branches.name = "BeamBranches"
		_beam_branches.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_beam_branches.color = Color(1, 1, 1, 1)
		add_child(_beam_branches)
	if _branches_mat == null:
		var br_sh: Shader = load(BRANCH_SHADER_PATH) as Shader
		var existing_br: Material = _beam_branches.material
		if existing_br is ShaderMaterial:
			_branches_mat = (existing_br as ShaderMaterial).duplicate() as ShaderMaterial
		else:
			_branches_mat = ShaderMaterial.new()
			_branches_mat.shader = br_sh
		_beam_branches.material = _branches_mat

	_sparks = get_node_or_null("BarSparks") as CPUParticles2D
	if _sparks == null:
		_sparks = _make_sparks()
		add_child(_sparks)

	_pill = get_node_or_null("Pill") as Control
	if _pill == null:
		_pill = Control.new()
		_pill.name = "Pill"
		_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pill.clip_contents = false
		add_child(_pill)
	var legacy_val: Node = _pill.get_node_or_null("PillValue")
	if legacy_val != null:
		_pill.remove_child(legacy_val)
		legacy_val.queue_free()
	for child in _pill.get_children():
		if child is Label:
			_pill.remove_child(child)
			child.queue_free()

	_star_tex = _pill.get_node_or_null("StarTex") as TextureRect
	if _star_tex == null:
		_star_tex = TextureRect.new()
		_star_tex.name = "StarTex"
		_star_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_star_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_star_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_star_tex.texture_filter = TEXTURE_FILTER_LINEAR
		_pill.add_child(_star_tex)
	_star_tex.texture = _node_texture

	_core_glow = _pill.get_node_or_null("CoreGlow") as TextureRect
	if _core_glow == null:
		_core_glow = TextureRect.new()
		_core_glow.name = "CoreGlow"
		_core_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_core_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_core_glow.stretch_mode = TextureRect.STRETCH_SCALE
		_core_glow.texture_filter = TEXTURE_FILTER_LINEAR
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_core_glow.material = add_mat
		_pill.add_child(_core_glow)
	_core_glow.texture = _node_texture
	## Nettoyage éventuels anciens marqueurs Menace rectangulaires.
	for obsolete_name in ["MenaceRing", "MenaceCore"]:
		var obsolete: Node = _pill.get_node_or_null(obsolete_name)
		if obsolete != null:
			_pill.remove_child(obsolete)
			obsolete.queue_free()

	_pill.custom_minimum_size = Vector2(STAR_SIZE, STAR_SIZE)


func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "BarSparks"
	p.texture = _spark_texture
	p.amount = 9
	p.lifetime = 1.6
	p.preprocess = 0.35
	p.explosiveness = 0.0
	p.randomness = 0.4
	p.emitting = false
	p.local_coords = true
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(40.0, 2.0)
	p.direction = Vector2(0.0, -1.0)
	p.spread = 15.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector2(0.0, -1.0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.10
	p.scale_amount_max = 0.24
	p.color = Color(1, 1, 1, 0.55)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	return p


func _apply_wave_desync() -> void:
	## Une seule fois : phase / fréquence propres à cette barre.
	var phase: float = randf() * TAU
	var freq: float = randf_range(0.7, 1.3)
	if _glow_mat != null:
		_glow_mat.set_shader_parameter("phase_offset", phase)
		_glow_mat.set_shader_parameter("freq_mult", freq)
	if _branches_mat != null:
		_branches_mat.set_shader_parameter("phase_offset", phase)
		_branches_mat.set_shader_parameter("freq_mult", freq)


func configure(value: Variant, pill_color: Color, axis_visible: bool) -> void:
	if _pill == null:
		_ensure_layers()
	_value = value
	show_axis = axis_visible
	_pill_color = pill_color
	_tint = _resolve_tint(pill_color)
	if value == null:
		_ratio = 0.5
	else:
		var v: int = clampi(int(value), -100, 100)
		_ratio = clampf((float(v) + 100.0) / 200.0, 0.0, 1.0)
	_layout_all()
	_sync_layers()
	_sync_mouse_filter()
	queue_redraw()


func hover_value_text() -> String:
	if not show_axis or _value == null:
		return ""
	return str(clampi(int(_value), -100, 100))


func _sync_mouse_filter() -> void:
	## Survol uniquement si la jauge est affichée (valeur non nulle).
	mouse_filter = (
		Control.MOUSE_FILTER_STOP if show_axis else Control.MOUSE_FILTER_IGNORE
	)


func pill_center_x() -> float:
	if _pill == null:
		return size.x * 0.5
	return _pill.position.x + _pill.size.x * 0.5


func useful_range() -> Vector2:
	## min_center, max_center (étoile ne déborde pas hors du contrôle).
	var half: float = _star_half()
	return Vector2(EDGE_PAD + half, size.x - EDGE_PAD - half)


func _star_half() -> float:
	if _pill != null and _pill.size.x > 1.0:
		return _pill.size.x * 0.5
	return STAR_SIZE * 0.5


func _is_menace_color(c: Color) -> bool:
	return (c.r + c.g + c.b) < 0.25


func _resolve_tint(pill_color: Color) -> Color:
	if _is_menace_color(pill_color):
		return SILVER
	return pill_color


func _soft_tint(c: Color) -> Color:
	return c.lerp(Color.WHITE, 0.15)


func _on_resized() -> void:
	_layout_all()
	_sync_layers()


func _on_visibility_changed() -> void:
	_sync_emitting()


func _beam_x_range() -> Vector2:
	return Vector2(EDGE_PAD, maxf(size.x - EDGE_PAD, EDGE_PAD + 1.0))


func _layout_all() -> void:
	if _beam_tex == null:
		return
	var h: float = maxf(size.y, SLIDER_H)
	var beam_y: float = (h - BEAM_H) * 0.5
	var xr: Vector2 = _beam_x_range()
	var beam_w: float = maxf(xr.y - xr.x, 1.0)

	_beam_tex.position = Vector2(xr.x, beam_y)
	_beam_tex.size = Vector2(beam_w, BEAM_H)

	var zero_x: float = lerpf(xr.x, xr.y, 0.5)
	var val_x: float = lerpf(xr.x, xr.y, _ratio)
	var seg_l: float = minf(zero_x, val_x)
	var seg_r: float = maxf(zero_x, val_x)
	var seg_w: float = maxf(seg_r - seg_l, 0.0)
	if _fill_clip != null:
		_fill_clip.position = Vector2(seg_l, beam_y)
		_fill_clip.size = Vector2(seg_w, BEAM_H)
		_fill_clip.visible = show_axis and seg_w > 0.5
	if _fill_tex != null:
		_fill_tex.position = Vector2(xr.x - seg_l, 0.0)
		_fill_tex.size = Vector2(beam_w, BEAM_H)

	if _zero_mark != null:
		var zh: float = BEAM_H * 0.55
		_zero_mark.position = Vector2(zero_x - 0.5, beam_y + (BEAM_H - zh) * 0.5)
		_zero_mark.size = Vector2(1.0, zh)

	if _beam_glow != null:
		_beam_glow.position = Vector2(xr.x, beam_y)
		_beam_glow.size = Vector2(beam_w, BEAM_H)

	if _beam_branches != null:
		_beam_branches.position = Vector2(xr.x, beam_y - BRANCH_PAD_Y)
		_beam_branches.size = Vector2(beam_w, BEAM_H + BRANCH_PAD_Y * 2.0)
		if _branches_mat != null:
			_branches_mat.set_shader_parameter("rect_size", _beam_branches.size)

	if _sparks != null:
		_sparks.position = Vector2(xr.x + beam_w * 0.5, h * 0.5)
		_sparks.emission_rect_extents = Vector2(maxf(beam_w * 0.5, 8.0), 2.0)

	_layout_pill()


func _layout_pill() -> void:
	if _pill == null:
		return
	var pw: float = STAR_SIZE
	var ph: float = STAR_SIZE
	_pill.custom_minimum_size = Vector2(pw, ph)
	_pill.size = Vector2(pw, ph)
	_pill.visible = show_axis
	var half: float = pw * 0.5
	var min_c: float = EDGE_PAD + half
	var max_c: float = size.x - EDGE_PAD - half
	if max_c < min_c:
		min_c = size.x * 0.5
		max_c = min_c
	var cx: float = lerpf(min_c, max_c, _ratio)
	var cy: float = (size.y - ph) * 0.5
	_pill.position = Vector2(cx - half, cy)

	if _star_tex != null:
		_star_tex.position = Vector2.ZERO
		_star_tex.size = Vector2(pw, ph)

	var menace: bool = _is_menace_color(_pill_color)
	if _core_glow != null:
		var gs: float = CORE_GLOW_SIZE
		_core_glow.position = Vector2((pw - gs) * 0.5, (ph - gs) * 0.5)
		_core_glow.size = Vector2(gs, gs)
		_core_glow.visible = show_axis and not menace


func _sync_layers() -> void:
	if _beam_tex == null:
		return
	var soft: Color = _soft_tint(_tint)
	## Barre de fond plus sombre ; segment 0→valeur en teinte pleine.
	_beam_tex.modulate = Color(soft.r * 0.55, soft.g * 0.55, soft.b * 0.55, 1.0)
	_beam_tex.visible = show_axis
	if _fill_tex != null:
		_fill_tex.modulate = Color(_tint.r, _tint.g, _tint.b, 1.0)
	if _zero_mark != null:
		_zero_mark.color = Color(_tint.r, _tint.g, _tint.b, 0.55)
		_zero_mark.visible = show_axis

	if _beam_glow != null:
		_beam_glow.visible = show_axis
		if _glow_mat != null:
			_glow_mat.set_shader_parameter("tint_color", _tint)

	if _beam_branches != null:
		_beam_branches.visible = show_axis
		if _branches_mat != null:
			_branches_mat.set_shader_parameter("tint_color", _tint)
			_branches_mat.set_shader_parameter("rect_size", _beam_branches.size)

	if _star_tex != null:
		_star_tex.modulate = Color(_tint.r, _tint.g, _tint.b, 1.0)
	if _core_glow != null:
		_core_glow.modulate = WHITE_GOLD

	if _sparks != null:
		_sparks.color = Color(_tint.r, _tint.g, _tint.b, 0.55)
		if _spark_texture != null:
			_sparks.texture = _spark_texture

	_sync_emitting()
	queue_redraw()


func _sync_emitting() -> void:
	if _sparks == null:
		return
	var on: bool = show_axis and visible and is_visible_in_tree()
	_sparks.emitting = on


func _draw() -> void:
	## Menace : cœur obsidienne + fin anneau argent (lisible sur #12141a).
	if not show_axis or _pill == null or not _pill.visible:
		return
	if not _is_menace_color(_pill_color):
		return
	var c := Vector2(
		_pill.position.x + _pill.size.x * 0.5,
		_pill.position.y + _pill.size.y * 0.5
	)
	var core_r: float = MENACE_CORE_SIZE * 0.5
	draw_circle(c, core_r, MENACE_CORE)
	draw_arc(c, core_r + 1.0, 0.0, TAU, 28, SILVER, 1.15, true)
