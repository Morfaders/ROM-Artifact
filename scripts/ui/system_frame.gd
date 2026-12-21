extends Control

## Cadre « Système » doré — TextureRect Architectural romain + glow shader + particules.

const FRAME_TEX_PATH := "res://assets/ui/frame_ethere_2.png"
const SPARK_TEX_PATH := "res://assets/ui/gold_spark.png"
const GLOW_SHADER_PATH := "res://shaders/system_frame_glow.gdshader"
const BRANCH_SHADER_PATH := "res://shaders/system_frame_branches.gdshader"
const BRANCH_PAD := 28.0
const BRANCH_PAD_TOP := 24.0

## Mesures source frame_ethere_2.png (1164×840) :
## ligne dorée bord extérieur → rectangle 1012×698, inset 76 / 71.
const GOLD_INSET_X := 76.0
const GOLD_INSET_Y := 71.0
const GOLD_INNER_W := 1012.0
const GOLD_INNER_H := 698.0
## Ratios de débord hors SheetPanel pour coller la ligne dorée au bord du fond.
const OVERHANG_X_RATIO := GOLD_INSET_X / GOLD_INNER_W ## ≈ 0.07510
const OVERHANG_Y_RATIO := GOLD_INSET_Y / GOLD_INNER_H ## ≈ 0.10172
## Coin cristallin HD (emprise intérieure relative à SheetPanel).
const ORNAMENT_INNER_BOTTOM_FRAC := 123.0 / 698.0 ## ≈ 0.1762 ; 194 − 71
const ORNAMENT_INNER_WIDTH_FRAC := 97.0 / 1012.0 ## ≈ 0.0958 ; 1087 − 990
const LINE_THICKNESS_X_FRAC := 11.0 / 1012.0 ## ≈ 0.0109
## Glow : modulate opaque ; l'intensité est gérée par le shader.
const GLOW_MODULATE_A := 1.0

var glow_boost: float = 0.0

var _frame: TextureRect
var _glow: TextureRect
var _glow_mat: ShaderMaterial
var _branches: ColorRect
var _branches_mat: ShaderMaterial
var _particles: Node2D
var _fx_on: bool = false


func _ready() -> void:
	name = "SystemFrame"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_layers()
	set_process(false)
	resized.connect(_on_resized)
	_on_resized()


func start_fx() -> void:
	_fx_on = true
	set_process(true)
	if _particles != null:
		_particles.set("emitting", true)
	if _glow != null:
		_glow.visible = true
	if _branches != null:
		_branches.visible = true


func stop_fx() -> void:
	_fx_on = false
	set_process(false)
	glow_boost = 0.0
	if _particles != null:
		_particles.set("emitting", false)
	if _glow_mat != null:
		_glow_mat.set_shader_parameter("boost", 0.0)
	if _branches != null:
		_branches.visible = false
	if _branches_mat != null:
		_branches_mat.set_shader_parameter("boost", 0.0)


func pulse_once(amount: float = 0.55) -> void:
	glow_boost = maxf(glow_boost, amount)


func _process(delta: float) -> void:
	glow_boost = maxf(0.0, glow_boost - delta * 0.85)
	if _glow_mat != null:
		_glow_mat.set_shader_parameter("boost", glow_boost)
	if _branches_mat != null:
		_branches_mat.set_shader_parameter("boost", glow_boost)


func _build_layers() -> void:
	var frame_tex: Texture2D = load(FRAME_TEX_PATH) as Texture2D
	var spark_tex: Texture2D = load(SPARK_TEX_PATH) as Texture2D
	var glow_shader: Shader = load(GLOW_SHADER_PATH) as Shader
	var branch_shader: Shader = load(BRANCH_SHADER_PATH) as Shader

	_frame = _make_frame_tex("FrameTex", frame_tex)
	add_child(_frame)

	_glow = _make_frame_tex("GlowTex", frame_tex)
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = glow_shader
	_glow_mat.set_shader_parameter("boost", 0.0)
	_glow.material = _glow_mat
	_glow.modulate = Color(1.0, 1.0, 1.0, GLOW_MODULATE_A)
	_glow.visible = false
	add_child(_glow)

	_branches = ColorRect.new()
	_branches.name = "MagicBranches"
	_branches.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_branches.color = Color(1.0, 1.0, 1.0, 1.0)
	_branches_mat = ShaderMaterial.new()
	_branches_mat.shader = branch_shader
	_branches_mat.set_shader_parameter("boost", 0.0)
	_branches.material = _branches_mat
	_branches.visible = false
	add_child(_branches)

	_particles = _make_particles(spark_tex)
	if _particles != null:
		add_child(_particles)


func _make_frame_tex(node_name: String, tex: Texture2D) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_particles(spark_tex: Texture2D) -> Node2D:
	## Préférer GPUParticles2D ; bascule CPU si création échoue.
	var gpu := _try_gpu_particles(spark_tex)
	if gpu != null:
		return gpu
	return _make_cpu_particles(spark_tex)


func _try_gpu_particles(spark_tex: Texture2D) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.name = "GoldParticles"
	p.texture = spark_tex
	p.amount = 22
	p.lifetime = 3.0
	p.preprocess = 0.4
	p.explosiveness = 0.0
	p.randomness = 0.35
	p.emitting = false
	p.visibility_rect = Rect2(-800, -800, 1600, 1600)
	p.local_coords = true

	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat

	var proc := ParticleProcessMaterial.new()
	proc.particle_flag_disable_z = true
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(120.0, 160.0, 1.0)
	proc.direction = Vector3(0.0, -1.0, 0.0)
	proc.spread = 28.0
	proc.initial_velocity_min = 6.0
	proc.initial_velocity_max = 18.0
	proc.gravity = Vector3(0.0, -12.0, 0.0)
	proc.damping_min = 1.0
	proc.damping_max = 4.0
	proc.scale_min = 0.25
	proc.scale_max = 0.55
	proc.color = Color(1.0, 0.94, 0.72, 0.55)
	p.process_material = proc
	return p


func _make_cpu_particles(spark_tex: Texture2D) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "GoldParticles"
	p.texture = spark_tex
	p.amount = 22
	p.lifetime = 3.0
	p.preprocess = 0.4
	p.explosiveness = 0.0
	p.randomness = 0.35
	p.emitting = false
	p.local_coords = true
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(120.0, 160.0)
	p.direction = Vector2(0.0, -1.0)
	p.spread = 28.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 18.0
	p.gravity = Vector2(0.0, -12.0)
	p.damping_min = 1.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.55
	p.color = Color(1.0, 0.94, 0.72, 0.55)

	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	return p


func _frame_overhang() -> Vector2:
	## Débord proportionnel : ligne dorée principale = bord du fond sombre.
	## Jamais de fond hors cadre (si doute, débord un poil plus grand, jamais plus petit).
	var w: float = maxf(size.x, 40.0)
	var h: float = maxf(size.y, 40.0)
	return Vector2(w * OVERHANG_X_RATIO, h * OVERHANG_Y_RATIO)


func _place_frame_layers() -> void:
	var oh: Vector2 = _frame_overhang()
	var rect := Rect2(-oh.x, -oh.y, size.x + oh.x * 2.0, size.y + oh.y * 2.0)
	if _frame != null:
		_frame.position = rect.position
		_frame.size = rect.size
	if _glow != null:
		_glow.position = rect.position
		_glow.size = rect.size


func _place_branches() -> void:
	if _branches == null:
		return
	_branches.position = Vector2(-BRANCH_PAD, -BRANCH_PAD_TOP)
	_branches.size = size + Vector2(2.0 * BRANCH_PAD, BRANCH_PAD_TOP + BRANCH_PAD)
	if _branches_mat != null:
		_branches_mat.set_shader_parameter("rect_size", size)
		_branches_mat.set_shader_parameter(
			"pad", Vector4(BRANCH_PAD, BRANCH_PAD_TOP, BRANCH_PAD, BRANCH_PAD)
		)


func _on_resized() -> void:
	var w: float = maxf(size.x, 40.0)
	var h: float = maxf(size.y, 40.0)
	var half := Vector2(w * 0.5, h * 0.5)
	_place_frame_layers()
	_place_branches()
	if _particles == null:
		return
	_particles.position = half
	if _particles is GPUParticles2D:
		var gpu := _particles as GPUParticles2D
		var proc: ParticleProcessMaterial = gpu.process_material as ParticleProcessMaterial
		if proc != null:
			## Légèrement inset pour coller au filet du cadre.
			proc.emission_box_extents = Vector3(maxf(half.x - 8.0, 20.0), maxf(half.y - 8.0, 20.0), 1.0)
		gpu.visibility_rect = Rect2(-half - Vector2(80, 80), Vector2(w, h) + Vector2(160, 160))
	elif _particles is CPUParticles2D:
		var cpu := _particles as CPUParticles2D
		cpu.emission_rect_extents = Vector2(maxf(half.x - 8.0, 20.0), maxf(half.y - 8.0, 20.0))
