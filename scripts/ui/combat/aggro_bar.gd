extends Control

## Barre d'aggro brève (segments énergie + point de tirage)

## Constantes visuelles du widget (dupliquées ; CombatOverlay conserve les siennes).
const AGGRO_BAR_HEIGHT := 7.5
const AGGRO_ROLL_NODE_SIZE := 30.0

const HeroSheetContentLib := preload("res://scripts/ui/hero_sheet_content.gd")

const BEAM_TEX_PATH := "res://assets/ui/energy_slider_beam.png"
const NODE_TEX_PATH := "res://assets/ui/energy_slider_node.png"
const AGGRO_SHADER_PATH := "res://shaders/aggro_energy_bar.gdshader"
const _HeroSheet := preload("res://scripts/ui/hero_sheet_content.gd")

var cursor_ratio: float = 0.0
var _segments: Array = []
var _segment_layer: Control
var _roll_node: TextureRect
var _beam_texture: Texture2D
var _node_texture: Texture2D
var _aggro_shader: Shader


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(0, AGGRO_BAR_HEIGHT)
	_ensure_energy_resources()
	_segment_layer = Control.new()
	_segment_layer.name = "SegmentLayer"
	_segment_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_segment_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_segment_layer.z_index = 0
	add_child(_segment_layer)
	_build_roll_node()
	_update_roll_node_pos()


func _ensure_energy_resources() -> void:
	if _beam_texture == null and ResourceLoader.exists(BEAM_TEX_PATH):
		_beam_texture = load(BEAM_TEX_PATH) as Texture2D
	if _node_texture == null and ResourceLoader.exists(NODE_TEX_PATH):
		_node_texture = load(NODE_TEX_PATH) as Texture2D
	if _aggro_shader == null and ResourceLoader.exists(AGGRO_SHADER_PATH):
		_aggro_shader = load(AGGRO_SHADER_PATH) as Shader


func _build_roll_node() -> void:
	_roll_node = TextureRect.new()
	_roll_node.name = "AggroRollNode"
	_roll_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_node.z_index = 3
	_roll_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_roll_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var side: float = AGGRO_ROLL_NODE_SIZE
	_roll_node.custom_minimum_size = Vector2(side, side)
	_roll_node.size = Vector2(side, side)
	if _node_texture != null:
		_roll_node.texture = _node_texture
	_roll_node.visible = false
	_roll_node.modulate = Color(1, 1, 1, 0)
	add_child(_roll_node)


func get_segments_public() -> Array:
	var out: Array = []
	for seg in _segments:
		var sd: Dictionary = seg as Dictionary
		var class_key: String = str(sd.get("class_key", sd.get("classe", "")))
		out.append({
			"id": str(sd.get("id", "")),
			"ratio_start": float(sd.get("ratio_start", 0.0)),
			"ratio_end": float(sd.get("ratio_end", 1.0)),
			"color": aggro_bar_class_color(class_key),
			"class_key": class_key,
		})
	return out


func set_segments(segs: Array) -> void:
	_segments = segs.duplicate(true)
	_rebuild()


func set_cursor_ratio(ratio: float) -> void:
	cursor_ratio = clampf(ratio, 0.0, 1.0)
	_update_roll_node_pos()


func hide_roll_node() -> void:
	if _roll_node == null:
		return
	_roll_node.visible = false
	_roll_node.modulate = Color(1, 1, 1, 0)


func prepare_roll_node_hidden() -> void:
	if _roll_node == null:
		return
	_update_roll_node_pos()
	_roll_node.visible = true
	_roll_node.modulate = Color(1, 1, 1, 0)


func fade_roll_node_in(tw: Tween, dur: float) -> void:
	if _roll_node == null or tw == null:
		return
	_roll_node.visible = true
	tw.tween_property(_roll_node, "modulate:a", 1.0, dur)


func fade_roll_node_out(tw: Tween, dur: float) -> void:
	if _roll_node == null or tw == null:
		return
	tw.tween_property(_roll_node, "modulate:a", 0.0, dur)


func _phase_for_segment(index: int, seg_id: String) -> float:
	var h: float = float(seg_id.hash() & 0xFFFF) / 65535.0
	return fmod(float(index) * 2.399963229728653 + h * TAU, TAU)


func _freq_for_segment(index: int) -> float:
	return 0.75 + fmod(float(index) * 0.41 + 0.17, 0.55)


func _clear_segment_children() -> void:
	if _segment_layer == null:
		return
	for c in _segment_layer.get_children():
		c.queue_free()


func _rebuild() -> void:
	if _segment_layer == null:
		return
	_ensure_energy_resources()
	_clear_segment_children()
	var n: int = _segments.size()
	var bw: float = maxf(size.x, custom_minimum_size.x)
	var bh: float = maxf(AGGRO_BAR_HEIGHT, size.y)
	if n == 0:
		var empty := ColorRect.new()
		empty.name = "EmptyFill"
		empty.color = Color(0.15, 0.15, 0.18, 0.8)
		empty.position = Vector2.ZERO
		empty.size = Vector2(bw, bh)
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_segment_layer.add_child(empty)
		_update_roll_node_pos()
		return
	for i in range(n):
		var sd: Dictionary = _segments[i] as Dictionary
		var sr: float = float(sd.get("ratio_start", sd.get("start_ratio", 0.0)))
		var er: float = float(sd.get("ratio_end", sd.get("end_ratio", 1.0)))
		var sid: String = str(sd.get("id", "seg_%d" % i))
		var class_key: String = str(sd.get("class_key", sd.get("classe", "")))
		## Couleur barre d'aggro (RM-181 tank foncé) ; pas de variation ±8 % par rang ici.
		var col: Color = aggro_bar_class_color(class_key)
		var x: float = sr * bw
		var w: float = maxf(1.0, (er - sr) * bw)
		var fill := ColorRect.new()
		fill.name = "EnergyFill"
		fill.set_meta("seg_id", sid)
		fill.set_meta("class_key", class_key)
		fill.color = Color(1, 1, 1, 1)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.position = Vector2(x, 0.0)
		fill.size = Vector2(w, bh)
		fill.clip_contents = true
		if _aggro_shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = _aggro_shader
			mat.set_shader_parameter("tint_color", col)
			mat.set_shader_parameter("phase_offset", _phase_for_segment(i, sid))
			mat.set_shader_parameter("freq_mult", _freq_for_segment(i))
			mat.set_shader_parameter("rect_size", Vector2(w, bh))
			mat.set_shader_parameter("highlight", 0.0)
			if _beam_texture != null:
				mat.set_shader_parameter("beam_tex", _beam_texture)
			fill.material = mat
			fill.resized.connect(_on_fill_resized.bind(fill, mat))
		else:
			fill.color = Color(col.r, col.g, col.b, 0.96)
		_segment_layer.add_child(fill)
	_update_roll_node_pos()


func _on_fill_resized(fill: ColorRect, mat: ShaderMaterial) -> void:
	if mat == null or fill == null or not is_instance_valid(fill):
		return
	if fill.size.x < 1.0 or fill.size.y < 1.0:
		return
	mat.set_shader_parameter("rect_size", fill.size)


func _layout_existing_segments() -> void:
	if _segment_layer == null:
		return
	var bw: float = maxf(size.x, custom_minimum_size.x)
	var bh: float = maxf(AGGRO_BAR_HEIGHT, size.y)
	var fills: Array = []
	for c in _segment_layer.get_children():
		if c is ColorRect and str(c.name) == "EnergyFill":
			fills.append(c)
		elif c is ColorRect and str(c.name) == "EmptyFill":
			(c as ColorRect).position = Vector2.ZERO
			(c as ColorRect).size = Vector2(bw, bh)
	var n: int = mini(fills.size(), _segments.size())
	for i in range(n):
		var sd: Dictionary = _segments[i] as Dictionary
		var sr: float = float(sd.get("ratio_start", sd.get("start_ratio", 0.0)))
		var er: float = float(sd.get("ratio_end", sd.get("end_ratio", 1.0)))
		var fill: ColorRect = fills[i] as ColorRect
		var w: float = maxf(1.0, (er - sr) * bw)
		fill.position = Vector2(sr * bw, 0.0)
		fill.size = Vector2(w, bh)
		var mat := fill.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("rect_size", Vector2(w, bh))


func _update_roll_node_pos() -> void:
	if _roll_node == null:
		return
	var side: float = AGGRO_ROLL_NODE_SIZE
	var bw: float = maxf(size.x, 1.0)
	var bh: float = maxf(size.y, AGGRO_BAR_HEIGHT)
	var cx: float = clampf(bw * cursor_ratio, 0.0, bw)
	_roll_node.size = Vector2(side, side)
	_roll_node.position = Vector2(cx - side * 0.5, (bh - side) * 0.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_existing_segments()
		_update_roll_node_pos()


static func aggro_bar_class_color(classe: String) -> Color:
	var key: String = str(classe).strip_edges().to_lower()
	if key == "tank":
		return Color(0.12, 0.27, 0.60, 1.0)
	return HeroSheetContentLib.class_color(classe)


