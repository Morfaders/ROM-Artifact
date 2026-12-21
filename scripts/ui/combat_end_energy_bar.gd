extends Control
## Barre d'énergie de fin de combat : fond opaque, reste 100 %, delta perdu à 20 %.

const BEAM_TEX_PATH := "res://assets/ui/energy_slider_beam.png"
const SPARK_TEX_PATH := "res://assets/ui/gold_spark.png"
const GLOW_SHADER_PATH := "res://shaders/energy_slider.gdshader"
const BRANCH_SHADER_PATH := "res://shaders/energy_slider_branches.gdshader"

const BAR_BG := Color(0.102, 0.102, 0.118, 1.0)
const LOST_ALPHA := 0.20
const BRANCH_PAD_Y := 4.0

var _remain_ratio: float = 0.0
var _initial_ratio: float = 0.0
var _tint: Color = Color(0.28, 0.78, 0.32, 1.0)

var _bg: ColorRect
var _lost_clip: Control
var _lost_beam: TextureRect
var _lost_glow: ColorRect
var _lost_glow_mat: ShaderMaterial
var _lost_branches: ColorRect
var _lost_branches_mat: ShaderMaterial
var _remain_clip: Control
var _remain_beam: TextureRect
var _remain_glow: ColorRect
var _remain_glow_mat: ShaderMaterial
var _remain_branches: ColorRect
var _remain_branches_mat: ShaderMaterial
var _sparks: CPUParticles2D

var _beam_texture: Texture2D
var _spark_texture: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	texture_filter = TEXTURE_FILTER_LINEAR
	_ensure_layers()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	_layout_all()
	_sync_emitting()


func configure(remain: float, initial: float, maximum: float, tint: Color) -> void:
	if _bg == null:
		_ensure_layers()
	var max_v: float = maxf(maximum, 0.0001)
	var init_v: float = clampf(initial, 0.0, max_v)
	var rem_v: float = clampf(remain, 0.0, init_v)
	_remain_ratio = rem_v / max_v
	_initial_ratio = init_v / max_v
	_tint = tint
	set_meta("remain_ratio", _remain_ratio)
	set_meta("initial_ratio", _initial_ratio)
	set_meta("lost_alpha", LOST_ALPHA)
	_layout_all()
	_sync_tint()
	_sync_emitting()


func _ensure_layers() -> void:
	if _beam_texture == null and ResourceLoader.exists(BEAM_TEX_PATH):
		_beam_texture = load(BEAM_TEX_PATH) as Texture2D
	if _spark_texture == null and ResourceLoader.exists(SPARK_TEX_PATH):
		_spark_texture = load(SPARK_TEX_PATH) as Texture2D

	_bg = get_node_or_null("BarBg") as ColorRect
	if _bg == null:
		_bg = ColorRect.new()
		_bg.name = "BarBg"
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.color = BAR_BG
		add_child(_bg)

	_lost_clip = _ensure_clip("LostFill")
	_lost_beam = _ensure_beam(_lost_clip, "LostBeam")
	_lost_glow = _ensure_glow(_lost_clip, "LostGlow")
	_lost_glow_mat = _ensure_glow_mat(_lost_glow, _lost_glow_mat)
	_lost_branches = _ensure_branches("LostBranches")
	_lost_branches_mat = _ensure_branch_mat(_lost_branches, _lost_branches_mat)

	_remain_clip = _ensure_clip("RemainFill")
	_remain_beam = _ensure_beam(_remain_clip, "RemainBeam")
	_remain_glow = _ensure_glow(_remain_clip, "RemainGlow")
	_remain_glow_mat = _ensure_glow_mat(_remain_glow, _remain_glow_mat)
	_remain_branches = _ensure_branches("RemainBranches")
	_remain_branches_mat = _ensure_branch_mat(_remain_branches, _remain_branches_mat)

	_sparks = get_node_or_null("BarSparks") as CPUParticles2D
	if _sparks == null:
		_sparks = _make_sparks()
		add_child(_sparks)

	_apply_wave_desync()
	_sync_tint()


func _ensure_clip(node_name: String) -> Control:
	var clip: Control = get_node_or_null(node_name) as Control
	if clip == null:
		clip = Control.new()
		clip.name = node_name
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.clip_contents = true
		add_child(clip)
	return clip


func _ensure_beam(parent: Control, node_name: String) -> TextureRect:
	var beam: TextureRect = parent.get_node_or_null(node_name) as TextureRect
	if beam == null:
		beam = TextureRect.new()
		beam.name = node_name
		beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
		beam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		beam.stretch_mode = TextureRect.STRETCH_SCALE
		beam.texture_filter = TEXTURE_FILTER_LINEAR
		parent.add_child(beam)
	beam.texture = _beam_texture
	return beam


func _ensure_glow(parent: Control, node_name: String) -> ColorRect:
	var glow: ColorRect = parent.get_node_or_null(node_name) as ColorRect
	if glow == null:
		glow = ColorRect.new()
		glow.name = node_name
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.color = Color(1, 1, 1, 1)
		parent.add_child(glow)
	return glow


func _ensure_glow_mat(glow: ColorRect, existing: ShaderMaterial) -> ShaderMaterial:
	if existing != null:
		return existing
	var mat: ShaderMaterial
	if glow.material is ShaderMaterial:
		mat = (glow.material as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		mat = ShaderMaterial.new()
		mat.shader = load(GLOW_SHADER_PATH) as Shader
	glow.material = mat
	return mat


func _ensure_branches(node_name: String) -> ColorRect:
	var br: ColorRect = get_node_or_null(node_name) as ColorRect
	if br == null:
		br = ColorRect.new()
		br.name = node_name
		br.mouse_filter = Control.MOUSE_FILTER_IGNORE
		br.color = Color(1, 1, 1, 1)
		add_child(br)
	return br


func _ensure_branch_mat(br: ColorRect, existing: ShaderMaterial) -> ShaderMaterial:
	if existing != null:
		return existing
	var mat: ShaderMaterial
	if br.material is ShaderMaterial:
		mat = (br.material as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		mat = ShaderMaterial.new()
		mat.shader = load(BRANCH_SHADER_PATH) as Shader
	br.material = mat
	return mat


func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "BarSparks"
	p.texture = _spark_texture
	p.amount = 7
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
	p.scale_amount_max = 0.22
	p.color = Color(1, 1, 1, 0.55)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	return p


func _apply_wave_desync() -> void:
	var phase: float = randf() * TAU
	var freq: float = randf_range(0.7, 1.3)
	for mat in [_lost_glow_mat, _remain_glow_mat, _lost_branches_mat, _remain_branches_mat]:
		if mat != null:
			mat.set_shader_parameter("phase_offset", phase)
			mat.set_shader_parameter("freq_mult", freq)


func _on_resized() -> void:
	_layout_all()


func _on_visibility_changed() -> void:
	_sync_emitting()


func _layout_all() -> void:
	if _bg == null:
		return
	var w: float = maxf(size.x, 1.0)
	var h: float = maxf(size.y, 1.0)
	_bg.position = Vector2.ZERO
	_bg.size = Vector2(w, h)
	_bg.color = BAR_BG

	var remain_w: float = w * _remain_ratio
	var initial_w: float = w * _initial_ratio
	var lost_w: float = maxf(0.0, initial_w - remain_w)

	_place_fill(_lost_clip, _lost_beam, _lost_glow, remain_w, lost_w, w, h)
	_place_fill(_remain_clip, _remain_beam, _remain_glow, 0.0, remain_w, w, h)
	_place_branches(_lost_branches, _lost_branches_mat, remain_w, lost_w, h)
	_place_branches(_remain_branches, _remain_branches_mat, 0.0, remain_w, h)

	if _lost_clip != null:
		_lost_clip.modulate = Color(1, 1, 1, LOST_ALPHA)
		_lost_clip.visible = lost_w > 0.4
	if _lost_branches != null:
		_lost_branches.modulate = Color(1, 1, 1, LOST_ALPHA)
		_lost_branches.visible = lost_w > 0.4
	if _remain_clip != null:
		_remain_clip.modulate = Color(1, 1, 1, 1)
		_remain_clip.visible = remain_w > 0.4
	if _remain_branches != null:
		_remain_branches.modulate = Color(1, 1, 1, 1)
		_remain_branches.visible = remain_w > 0.4

	if _sparks != null:
		_sparks.position = Vector2(remain_w * 0.5, h * 0.5)
		_sparks.emission_rect_extents = Vector2(maxf(remain_w * 0.5, 6.0), 2.0)


func _place_fill(
	clip: Control, beam: TextureRect, glow: ColorRect, x: float, width: float, full_w: float, h: float
) -> void:
	if clip == null:
		return
	clip.position = Vector2(x, 0.0)
	clip.size = Vector2(maxf(width, 0.0), h)
	if beam != null:
		beam.position = Vector2(-x, 0.0)
		beam.size = Vector2(full_w, h)
	if glow != null:
		glow.position = Vector2(-x, 0.0)
		glow.size = Vector2(full_w, h)


func _place_branches(br: ColorRect, mat: ShaderMaterial, x: float, width: float, h: float) -> void:
	if br == null:
		return
	br.position = Vector2(x, -BRANCH_PAD_Y)
	br.size = Vector2(maxf(width, 0.0), h + BRANCH_PAD_Y * 2.0)
	if mat != null:
		mat.set_shader_parameter("rect_size", br.size)


func _sync_tint() -> void:
	if _lost_beam != null:
		_lost_beam.modulate = Color(_tint.r, _tint.g, _tint.b, 1.0)
	if _remain_beam != null:
		_remain_beam.modulate = Color(_tint.r, _tint.g, _tint.b, 1.0)
	if _lost_glow_mat != null:
		_lost_glow_mat.set_shader_parameter("tint_color", _tint)
	if _remain_glow_mat != null:
		_remain_glow_mat.set_shader_parameter("tint_color", _tint)
	if _lost_branches_mat != null:
		_lost_branches_mat.set_shader_parameter("tint_color", _tint)
	if _remain_branches_mat != null:
		_remain_branches_mat.set_shader_parameter("tint_color", _tint)
	if _sparks != null:
		_sparks.color = Color(_tint.r, _tint.g, _tint.b, 0.55)
		if _spark_texture != null:
			_sparks.texture = _spark_texture
	if _bg != null:
		_bg.color = BAR_BG


func _sync_emitting() -> void:
	if _sparks == null:
		return
	_sparks.emitting = visible and is_visible_in_tree() and _remain_ratio > 0.01
