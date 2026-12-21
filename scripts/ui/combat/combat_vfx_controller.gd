extends Node

## Contrôleur VFX & projectiles du combat (iso-comportement CombatOverlay).
## Aucune référence à CombatOverlay : l'hôte est un Node injecté via setup().

const _CombatantSlot = preload("res://scripts/ui/combat/combatant_slot.gd")
const HeroSheetContentLib := preload("res://scripts/ui/hero_sheet_content.gd")
const VFXEffectScript := preload("res://scripts/vfx/vfx_effect.gd")

## Constantes VFX (dupliquées ; CombatOverlay conserve les siennes).
const SPARK_PATH := "res://assets/ui/gold_spark.png"
const CLASS_ATTACK_VFX_PATHS := {
	"tank": "res://assets/vfx/combat/vfx_tank.png",
	"mdps": "res://assets/vfx/combat/vfx_fighter.png",
	"fighter": "res://assets/vfx/combat/vfx_fighter.png",
	"assassin": "res://assets/vfx/combat/vfx_assassin.png",
	"rdps": "res://assets/vfx/combat/vfx_rdps.png",
	"magicien": "res://assets/vfx/combat/vfx_mage.png",
	"mage": "res://assets/vfx/combat/vfx_mage.png",
	"support": "res://assets/vfx/combat/vfx_support.png",
}
const BLOCK_SHIELD_VFX_PATH := "res://assets/vfx/combat/vfx_block_shield.png"
const DODGE_VFX_PATH := "res://assets/vfx/combat/vfx_dodge.png"
const IMPACT_DAGGER_VFX_PATH := "res://assets/vfx/combat/vfx_impact_dagger.png"
const VFX_FRAMES_ROOT := "res://assets/vfx/combat/frames/"
const VFX_FRAME_NATIVE := 256.0
const VFX_FRAME_STEP := 0.10
const ATTACK_VFX_SIZE := 76.0
const ATTACK_VFX_SIZE_LARGE := 100.0
const BLOCK_SHIELD_VFX_SIZE := 88.0
const DODGE_VFX_SIZE := 88.0
const IMPACT_DAGGER_VFX_MIN := 80.0
const IMPACT_DAGGER_VFX_MAX := 120.0
const HIT_FLASH_COLOR := Color(1.9, 1.95, 2.1, 1.0)
const HIT_KNOCKBACK_PX := 5.0
const ATTACK_VFX_NATURAL_ANGLE := -PI / 4.0
const TANK_VFX_IMPACT_ANGLE := PI / 2.0
const RDPS_VFX_NATURAL_ANGLE := 3.0 * PI / 4.0
const FIGHTER_VFX_CRESCENT_OFFSET := -2.0264
const PROJECTILE_TEX_PATHS := {
	"tank": "res://assets/vfx/combat/new_vfx_tank.png",
	"assassin": "res://assets/vfx/combat/vfx_assassin_v2.png",
	"rdps": "res://assets/vfx/combat/vfx_rdps_v2.png",
	"mdps": "res://assets/vfx/combat/vfx_fighter_v2.png",
	"fighter": "res://assets/vfx/combat/vfx_fighter_v2.png",
}
const PROJECTILE_TRAIL_PATHS := {
	"tank": "res://assets/vfx/combat/trail_tank.png",
	"mdps": "res://assets/vfx/combat/trail_fighter_v7.png",
	"fighter": "res://assets/vfx/combat/trail_fighter_v7.png",
	"magicien": "res://assets/vfx/combat/trail_mage.png",
	"mage": "res://assets/vfx/combat/trail_mage.png",
	"support": "res://assets/vfx/combat/beam_support.png",
}
const T_PROJECTILE_1 := 0.25
const T_PROJECTILE_2 := 0.20
const T_FLOAT_TEXT := 0.70

var _host: Node = null
var _fx_layer: Control = null
## RM-149 — restauration effet de frappe Assassin (id → état d'origine du portrait visible).
var _hit_reaction_backup: Dictionary = {}
var _hit_reaction_tweens: Array = []


func setup(host: Node, fx_layer: Control) -> void:
	_host = host
	_fx_layer = fx_layer


func _dur(base_sec: float) -> float:
	if _host != null and _host.has_method("_dur"):
		return float(_host.call("_dur", base_sec))
	var spd: float = 1.0
	if _host != null:
		spd = maxf(0.001, float(_host.get("playback_speed")))
	return maxf(0.0, base_sec / spd)


func _playback_speed() -> float:
	if _host == null:
		return 1.0
	return float(_host.get("playback_speed"))


func _track_tween(tw: Tween) -> void:
	if _host == null:
		return
	var bag: Variant = _host.get("_active_tweens")
	if bag is Array:
		(bag as Array).append(tw)


func _sync_ally_overlays() -> void:
	if _host != null and _host.has_method("_sync_ally_overlays"):
		_host.call("_sync_ally_overlays")


func _host_slots() -> Dictionary:
	if _host == null:
		return {}
	var bag: Variant = _host.get("_slots")
	if bag is Dictionary:
		return bag as Dictionary
	return {}


func _classe_for(id: String) -> String:
	if _host == null:
		return ""
	var bag: Variant = _host.get("_id_to_classe")
	if bag is Dictionary:
		return str((bag as Dictionary).get(id, ""))
	return ""


func _ally_anchors() -> Dictionary:
	if _host == null:
		return {}
	var bag: Variant = _host.get("ally_anchors")
	if bag is Dictionary:
		return bag as Dictionary
	return {}


func _host_size() -> Vector2:
	if _host is Control:
		return (_host as Control).size
	return Vector2.ZERO


## RM-144 — chemin VFX d'attaque pour une classe (normalisée ; fallback étincelle).
func attack_vfx_path_for_class(classe: String) -> String:
	var raw: String = classe.strip_edges().to_lower()
	if CLASS_ATTACK_VFX_PATHS.has(raw):
		return str(CLASS_ATTACK_VFX_PATHS[raw])
	var key: String = Combatant.normalize_class(classe)
	if CLASS_ATTACK_VFX_PATHS.has(key):
		return str(CLASS_ATTACK_VFX_PATHS[key])
	return SPARK_PATH


## RM-156 — chemin texture du projectile (override séparé des impacts).
func _projectile_texture_path_for_class(classe: String) -> String:
	var raw: String = classe.strip_edges().to_lower()
	if PROJECTILE_TEX_PATHS.has(raw):
		return str(PROJECTILE_TEX_PATHS[raw])
	var key: String = Combatant.normalize_class(classe)
	if PROJECTILE_TEX_PATHS.has(key):
		return str(PROJECTILE_TEX_PATHS[key])
	return attack_vfx_path_for_class(classe)


## RM-156 — charge une texture même sans .import (headless / PNG frais).
func _load_projectile_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			return loaded as Texture2D
	if FileAccess.file_exists(path):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			return ImageTexture.create_from_image(img)
	return null


## RM-151 — dossier frames (5 PNG) pour un PNG VFX statique.
func vfx_frames_dir_for_png(png_path: String) -> String:
	var stem: String = png_path.get_file().get_basename()
	if stem.is_empty():
		return ""
	return "%s%s/" % [VFX_FRAMES_ROOT, stem]


func _load_vfx_frame_textures(stem: String) -> Array:
	var frames: Array = []
	if stem.is_empty():
		return frames
	var dir: String = "%s%s/" % [VFX_FRAMES_ROOT, stem]
	for i in range(5):
		var p: String = "%s%s_%02d.png" % [dir, stem, i]
		if not ResourceLoader.exists(p):
			return []
		var tex: Texture2D = load(p) as Texture2D
		if tex == null:
			return []
		frames.append(tex)
	return frames


func _vfx_unit_scale_for(tex: Texture2D, side: float) -> float:
	var native: float = VFX_FRAME_NATIVE
	if tex != null and tex.get_width() > 0:
		native = float(tex.get_width())
	if native < 1.0:
		native = VFX_FRAME_NATIVE
	return side / native


## RM-151 / RM-153 — Sprite2D centré ; scale = taille voulue / 256. Démarre sur _02 si frames présentes.
func _make_vfx_sprite(p_name: String, side: float, frames: Array, fallback: Texture2D) -> Sprite2D:
	var tex: Texture2D = fallback
	if frames.size() > 2:
		tex = frames[2] as Texture2D
	elif frames.size() > 1:
		tex = frames[1] as Texture2D
	elif frames.size() == 1:
		tex = frames[0] as Texture2D
	if tex == null:
		return null
	var node := Sprite2D.new()
	node.name = p_name
	node.centered = true
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	node.texture = tex
	node.modulate = Color.WHITE
	var unit: float = _vfx_unit_scale_for(tex, side)
	node.scale = Vector2(unit, unit)
	node.set_meta("vfx_side", side)
	node.set_meta("vfx_unit_scale", unit)
	return node


## Séquence lisible : _02 tenue puis _03 en fin. Jamais _00/_01/_04 (transparentes).
## Cadence _dur(VFX_FRAME_STEP) ; extra sur _02 ; si trop long, on comprime.
func _start_vfx_frame_sequence(node: Sprite2D, frames: Array, total_dur: float) -> void:
	if node == null or frames.is_empty():
		return
	var seq: Array = []
	if frames.size() >= 5:
		seq = [frames[2], frames[3]]
	elif frames.size() > 2:
		seq = [frames[2]]
		if frames.size() > 3:
			seq.append(frames[3])
	else:
		seq = frames.duplicate()
	node.texture = seq[0] as Texture2D
	if seq.size() <= 1 or total_dur <= 0.0:
		return
	if _host == null:
		return
	var n: int = seq.size()
	var step: float = _dur(VFX_FRAME_STEP)
	var needed: float = step * float(n)
	if needed > total_dur:
		step = total_dur / float(n)
		needed = total_dur
	var extra: float = maxf(0.0, total_dur - needed)
	var tw := _host.create_tween()
	_track_tween(tw)
	tw.set_parallel(false)
	for i in range(n):
		var hold: float = step
		if i == 0:
			hold += extra
		tw.tween_interval(hold)
		if i + 1 < n:
			tw.tween_callback(_apply_vfx_frame.bind(node, seq[i + 1] as Texture2D))


func _apply_vfx_frame(node: Sprite2D, tex: Texture2D) -> void:
	if is_instance_valid(node) and tex != null:
		node.texture = tex


## RM-144 — VFX bouclier de blocage visible (optionnellement pour une cible).
func is_block_shield_vfx_visible(id: String = "") -> bool:
	if _fx_layer == null:
		return false
	for child in _fx_layer.get_children():
		if str(child.name) != "BlockShieldVfx":
			continue
		if not is_instance_valid(child):
			continue
		if id != "" and child.has_meta("target_id") and str(child.get_meta("target_id")) != id:
			continue
		var ci := child as CanvasItem
		if ci != null and ci.visible:
			return true
	return false


## RM-147 — VFX d'esquive visible (optionnellement pour une cible).
func is_dodge_vfx_visible(id: String = "") -> bool:
	if _fx_layer == null:
		return false
	for child in _fx_layer.get_children():
		if str(child.name) != "DodgeVfx":
			continue
		if not is_instance_valid(child):
			continue
		if id != "" and child.has_meta("target_id") and str(child.get_meta("target_id")) != id:
			continue
		var ci := child as CanvasItem
		if ci != null and ci.visible:
			return true
	return false


## RM-149 — VFX impact de dague Assassin visible (optionnellement pour une cible).
func is_impact_dagger_vfx_visible(id: String = "") -> bool:
	if _fx_layer == null:
		return false
	for child in _fx_layer.get_children():
		if str(child.name) != "ImpactDaggerVfx":
			continue
		if not is_instance_valid(child):
			continue
		if id != "" and child.has_meta("target_id") and str(child.get_meta("target_id")) != id:
			continue
		var ci := child as CanvasItem
		if ci != null and ci.visible:
			return true
	return false


## RM-153 — VFX d'impact générique (classes non-assassin).
func is_impact_hit_vfx_visible(id: String = "") -> bool:
	if _fx_layer == null:
		return false
	for child in _fx_layer.get_children():
		if str(child.name) != "ImpactHitVfx":
			continue
		if not is_instance_valid(child):
			continue
		if id != "" and child.has_meta("target_id") and str(child.get_meta("target_id")) != id:
			continue
		var ci := child as CanvasItem
		if ci != null and ci.visible:
			return true
	return false


func _animate_projectile(
	actor: _CombatantSlot,
	target: _CombatantSlot
) -> void:
	if actor == null or target == null:
		return
	var actor_id: String = actor.combatant_id
	var classe: String = _classe_for(actor_id)
	var class_key: String = Combatant.normalize_class(classe)
	var class_col: Color = HeroSheetContentLib.class_color(class_key)

	var to_g: Vector2 = target.get_portrait_center_global()
	var from_g: Vector2 = _actor_card_edge_toward(actor, to_g)
	var from_l: Vector2 = _fx_layer.get_global_transform().affine_inverse() * from_g
	var to_l: Vector2 = _fx_layer.get_global_transform().affine_inverse() * to_g
	var flight: float = _dur(T_PROJECTILE_1) + _dur(T_PROJECTILE_2)
	var dir: Vector2 = to_l - from_l
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
	else:
		dir = Vector2.RIGHT

	var png_path: String = _projectile_texture_path_for_class(classe)
	var tex: Texture2D = null
	if png_path != SPARK_PATH:
		tex = _load_projectile_texture(png_path)
	if tex != null:
		var trail: Sprite2D = _spawn_projectile_trail(class_key, from_l, dir)

		var spr := Sprite2D.new()
		spr.name = "Projectile"
		spr.centered = true
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		spr.texture = tex
		spr.modulate = Color.WHITE
		var side: float = ATTACK_VFX_SIZE
		if class_key == "tank" or class_key == "mdps" or class_key == "fighter":
			side = ATTACK_VFX_SIZE_LARGE
		var unit: float = _vfx_unit_scale_for(tex, side)
		spr.scale = Vector2(unit, unit)
		spr.set_meta("vfx_side", side)
		spr.set_meta("vfx_unit_scale", unit)
		spr.set_meta("vfx_png_path", png_path)
		spr.set_meta("projectile_from_global", from_g)
		spr.set_meta("projectile_to_global", to_g)
		spr.position = from_l
		_set_projectile_orientation(spr, from_l, to_l, class_key)
		if (
			class_key == "assassin"
			or class_key == "rdps"
			or class_key == "mdps"
			or class_key == "fighter"
		):
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			spr.material = mat
		_fx_layer.add_child(spr)
		## Couche de traînée procédurale (indépendante de RM-156).
		_spawn_procedural_trail_vfx(from_l, to_l, flight, class_col)

		var tw := _host.create_tween()
		_track_tween(tw)
		tw.set_parallel(true)
		tw.tween_property(spr, "position", to_l, flight)
		var fade_dur: float = flight * 0.28
		var fade_delay: float = maxf(0.0, flight - fade_dur)
		tw.tween_property(spr, "modulate:a", 0.0, fade_dur).set_delay(fade_delay)
		if trail != null:
			tw.tween_method(
				_update_projectile_trail.bind(trail, from_l, to_l, class_key, dir),
				0.0,
				1.0,
				flight
			)
		await tw.finished
		if is_instance_valid(trail):
			trail.queue_free()
		if is_instance_valid(spr):
			spr.queue_free()
		return

	## Repli : trainee Line2D si texture absente.
	var line := Line2D.new()
	line.name = "Projectile"
	line.width = 5.0
	line.default_color = class_col
	line.antialiased = true
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.points = PackedVector2Array([from_l, from_l])

	var halo := Line2D.new()
	halo.name = "Halo"
	halo.width = 12.0
	halo.default_color = Color(class_col.r, class_col.g, class_col.b, 0.28)
	halo.antialiased = true
	halo.begin_cap_mode = Line2D.LINE_CAP_ROUND
	halo.end_cap_mode = Line2D.LINE_CAP_ROUND
	halo.joint_mode = Line2D.LINE_JOINT_ROUND
	halo.show_behind_parent = true
	halo.points = PackedVector2Array([from_l, from_l])
	line.add_child(halo)
	_fx_layer.add_child(line)
	_spawn_procedural_trail_vfx(from_l, to_l, flight, class_col)

	var tw_line := _host.create_tween()
	_track_tween(tw_line)
	tw_line.set_parallel(false)
	tw_line.tween_method(_update_projectile_beam.bind(line, from_l, to_l), 0.0, 1.0, flight)
	await tw_line.finished
	if is_instance_valid(line):
		line.queue_free()


## p ∈ [0,1] : extension ~70 %, puis queue + fondu sur le reste.
func _update_projectile_beam(p: float, line: Line2D, from_l: Vector2, to_l: Vector2) -> void:
	if line == null or not is_instance_valid(line):
		return
	var head_t: float = clampf(p / 0.7, 0.0, 1.0)
	var tail_t: float = 0.0
	var alpha: float = 1.0
	if p > 0.7:
		tail_t = clampf((p - 0.7) / 0.3, 0.0, 1.0)
		alpha = 1.0 - tail_t
	var tail: Vector2 = from_l.lerp(to_l, tail_t)
	var head: Vector2 = from_l.lerp(to_l, head_t)
	var pts := PackedVector2Array([tail, head])
	line.points = pts
	line.modulate = Color(1, 1, 1, alpha)
	if line.get_child_count() > 0:
		var halo_n: Node = line.get_child(0)
		if halo_n is Line2D and is_instance_valid(halo_n):
			(halo_n as Line2D).points = pts


## Bord de la carte (_frame) du lanceur, côté cible (intersection segment centres / rect).
func _actor_card_edge_toward(actor: _CombatantSlot, to_g: Vector2) -> Vector2:
	if actor == null:
		return to_g
	var from_g: Vector2 = actor.get_portrait_center_global()
	if actor._frame == null or actor._frame.size.x <= 0.0 or actor._frame.size.y <= 0.0:
		return from_g
	var rect := Rect2(actor._frame.global_position, actor._frame.size)
	return _ray_rect_boundary(from_g, to_g, rect)


func _ray_rect_boundary(origin: Vector2, target: Vector2, rect: Rect2) -> Vector2:
	var d: Vector2 = target - origin
	if d.length_squared() < 0.0001:
		return origin
	var t_hit: float = INF
	if absf(d.x) > 0.0001:
		var t_l: float = (rect.position.x - origin.x) / d.x
		if t_l > 0.0:
			var y_l: float = origin.y + t_l * d.y
			if y_l >= rect.position.y - 0.5 and y_l <= rect.position.y + rect.size.y + 0.5:
				t_hit = minf(t_hit, t_l)
		var t_r: float = (rect.position.x + rect.size.x - origin.x) / d.x
		if t_r > 0.0:
			var y_r: float = origin.y + t_r * d.y
			if y_r >= rect.position.y - 0.5 and y_r <= rect.position.y + rect.size.y + 0.5:
				t_hit = minf(t_hit, t_r)
	if absf(d.y) > 0.0001:
		var t_t: float = (rect.position.y - origin.y) / d.y
		if t_t > 0.0:
			var x_t: float = origin.x + t_t * d.x
			if x_t >= rect.position.x - 0.5 and x_t <= rect.position.x + rect.size.x + 0.5:
				t_hit = minf(t_hit, t_t)
		var t_b: float = (rect.position.y + rect.size.y - origin.y) / d.y
		if t_b > 0.0:
			var x_b: float = origin.x + t_b * d.x
			if x_b >= rect.position.x - 0.5 and x_b <= rect.position.x + rect.size.x + 0.5:
				t_hit = minf(t_hit, t_b)
	if t_hit == INF:
		return origin
	return origin + d * t_hit


func _projectile_natural_angle_for_class(class_key: String) -> float:
	match class_key:
		"tank":
			return TANK_VFX_IMPACT_ANGLE
		"rdps":
			return RDPS_VFX_NATURAL_ANGLE
		"mage", "magicien":
			return 0.0
		_:
			return ATTACK_VFX_NATURAL_ANGLE


func _set_projectile_orientation(
	node: Node2D,
	from_l: Vector2,
	to_l: Vector2,
	class_key: String
) -> void:
	if node == null:
		return
	if class_key == "mage" or class_key == "magicien":
		node.rotation = 0.0
		return
	var dir: Vector2 = to_l - from_l
	if dir.length_squared() < 0.0001:
		return
	## RM-156 — croissant fighter : offset fixe (remplace PI/4 / natural angle).
	if class_key == "mdps" or class_key == "fighter":
		node.rotation = dir.angle() + FIGHTER_VFX_CRESCENT_OFFSET
		return
	node.rotation = dir.angle() - _projectile_natural_angle_for_class(class_key)


## RM-156 — couche de traînée sous le projectile (null si pas de texture / classe sans trail).
func _spawn_projectile_trail(class_key: String, from_l: Vector2, dir: Vector2) -> Sprite2D:
	if _fx_layer == null:
		return null
	if not PROJECTILE_TRAIL_PATHS.has(class_key):
		return null
	var trail_path: String = str(PROJECTILE_TRAIL_PATHS[class_key])
	var trail_tex: Texture2D = _load_projectile_texture(trail_path)
	if trail_tex == null:
		return null
	var trail := Sprite2D.new()
	trail.name = "ProjectileTrail"
	trail.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	trail.texture = trail_tex
	trail.modulate = Color(1, 1, 1, 0)
	var tex_w: float = float(trail_tex.get_width())
	var tex_h: float = float(trail_tex.get_height())
	if tex_w < 1.0:
		tex_w = 1.0
	if tex_h < 1.0:
		tex_h = 1.0
	match class_key:
		"mdps", "fighter":
			trail.centered = false
			trail.offset = Vector2(-90.0, -82.0)
			trail.scale = Vector2.ONE
			trail.rotation = dir.angle() + deg_to_rad(63.8995)
			trail.position = from_l
		"tank":
			trail.centered = true
			trail.scale = Vector2(152.34 / 512.0, 120.0 / 60.0)
			trail.rotation = dir.angle()
			trail.position = from_l - dir * 9.77
		"mage", "magicien":
			trail.centered = false
			trail.offset = Vector2(-tex_w, -tex_h / 2.0)
			trail.rotation = dir.angle()
			trail.position = from_l
			trail.scale = Vector2(1.0 / tex_w, 64.0 / tex_h)
			trail.visible = false
			trail.modulate = Color.WHITE
		"support":
			trail.centered = false
			trail.offset = Vector2(-tex_w, -tex_h / 2.0)
			trail.rotation = dir.angle()
			trail.position = from_l
			trail.scale = Vector2(1.0 / tex_w, 26.0 / tex_h)
			trail.visible = false
			trail.modulate = Color.WHITE
		_:
			trail.queue_free()
			return null
	_fx_layer.add_child(trail)
	return trail


## RM-156 — maj traînée chaque frame (même tween parallèle que le projectile).
func _update_projectile_trail(
	p: float,
	trail: Sprite2D,
	from_l: Vector2,
	to_l: Vector2,
	class_key: String,
	dir: Vector2
) -> void:
	if trail == null or not is_instance_valid(trail):
		return
	var pos: Vector2 = from_l.lerp(to_l, p)
	var fade_out: float = 1.0 if p <= 0.72 else maxf(0.0, 1.0 - (p - 0.72) / 0.28)
	var grow: float = 1.0
	if class_key == "tank" or class_key == "mdps" or class_key == "fighter":
		grow = clampf(p / 0.12, 0.0, 1.0)
	trail.modulate.a = fade_out * grow
	match class_key:
		"mdps", "fighter":
			trail.position = pos
			trail.rotation = dir.angle() + deg_to_rad(63.8995)
		"tank":
			trail.position = pos - dir * 9.77
			trail.rotation = dir.angle()
		"mage", "magicien":
			var tex_w: float = 1.0
			var tex_h: float = 1.0
			if trail.texture != null:
				tex_w = maxf(float(trail.texture.get_width()), 1.0)
				tex_h = maxf(float(trail.texture.get_height()), 1.0)
			var L: float = maxf(from_l.distance_to(pos), 1.0)
			trail.position = pos
			trail.rotation = dir.angle()
			trail.scale = Vector2(L / tex_w, 64.0 / tex_h)
			trail.visible = L >= 6.0
		"support":
			var tex_w2: float = 1.0
			var tex_h2: float = 1.0
			if trail.texture != null:
				tex_w2 = maxf(float(trail.texture.get_width()), 1.0)
				tex_h2 = maxf(float(trail.texture.get_height()), 1.0)
			var L2: float = maxf(from_l.distance_to(pos), 1.0)
			trail.position = pos
			trail.rotation = dir.angle()
			trail.scale = Vector2(L2 / tex_w2, 26.0 / tex_h2)
			trail.visible = L2 >= 6.0


func _spawn_centered_vfx_sprite(
	p_name: String,
	png_path: String,
	target: _CombatantSlot,
	side: float,
	start_scale_mul: float,
	start_modulate: Color
) -> Sprite2D:
	if target == null or _fx_layer == null:
		return null
	var stem: String = png_path.get_file().get_basename()
	var frames: Array = _load_vfx_frame_textures(stem)
	var static_tex: Texture2D = null
	if ResourceLoader.exists(png_path):
		static_tex = load(png_path) as Texture2D
	if frames.is_empty() and static_tex == null:
		return null
	var node: Sprite2D = _make_vfx_sprite(p_name, side, frames, static_tex)
	if node == null:
		return null
	node.set_meta("target_id", target.combatant_id)
	node.set_meta("vfx_frames", frames)
	node.modulate = start_modulate
	var unit: float = float(node.get_meta("vfx_unit_scale", 1.0))
	node.scale = Vector2(unit, unit) * start_scale_mul
	var center_g: Vector2 = target.get_portrait_center_global()
	var center_l: Vector2 = _fx_layer.get_global_transform().affine_inverse() * center_g
	node.position = center_l
	_fx_layer.add_child(node)
	return node


func _spawn_block_shield_vfx(target: _CombatantSlot) -> Sprite2D:
	if target == null:
		return null
	var side: float = BLOCK_SHIELD_VFX_SIZE
	if target._frame != null and target._frame.size.x > 1.0:
		side = clampf(target._frame.size.x * 0.92, 72.0, 96.0)
	return _spawn_centered_vfx_sprite("BlockShieldVfx", BLOCK_SHIELD_VFX_PATH, target, side, 0.85, Color.WHITE)


func _spawn_dodge_vfx(target: _CombatantSlot, _actor: _CombatantSlot = null) -> Sprite2D:
	if target == null:
		return null
	var side: float = DODGE_VFX_SIZE
	if target._frame != null and target._frame.size.x > 1.0:
		side = clampf(target._frame.size.x * 0.9, 76.0, 96.0)
	return _spawn_centered_vfx_sprite("DodgeVfx", DODGE_VFX_PATH, target, side, 0.85, Color(1, 1, 1, 0))


## RM-149 — impact physique de dague (Assassin), centré sur le portrait cible.
func _spawn_impact_dagger_vfx(target: _CombatantSlot) -> Sprite2D:
	if target == null:
		return null
	var side: float = 100.0
	if target._frame != null and target._frame.size.x > 1.0:
		side = clampf(target._frame.size.x * 1.0, IMPACT_DAGGER_VFX_MIN, IMPACT_DAGGER_VFX_MAX)
	elif target.size.x > 1.0:
		side = clampf(target.size.x * 1.0, IMPACT_DAGGER_VFX_MIN, IMPACT_DAGGER_VFX_MAX)
	return _spawn_centered_vfx_sprite("ImpactDaggerVfx", IMPACT_DAGGER_VFX_PATH, target, side, 0.6, Color.WHITE)


## RM-153 — impact générique (classes non-assassin), frames VFX de l'attaquant, ~96 px.
func _spawn_impact_hit_vfx(target: _CombatantSlot, classe: String) -> Sprite2D:
	if target == null:
		return null
	var png_path: String = attack_vfx_path_for_class(classe)
	if png_path == SPARK_PATH:
		return null
	var side: float = 96.0
	if target._frame != null and target._frame.size.x > 1.0:
		side = clampf(target._frame.size.x * 1.0, IMPACT_DAGGER_VFX_MIN, IMPACT_DAGGER_VFX_MAX)
	elif target.size.x > 1.0:
		side = clampf(target.size.x * 1.0, IMPACT_DAGGER_VFX_MIN, IMPACT_DAGGER_VFX_MAX)
	return _spawn_centered_vfx_sprite("ImpactHitVfx", png_path, target, side, 0.6, Color.WHITE)


## Portrait réellement visible : ancre PortraitSlot pour un allié, sinon le slot.
func _resolve_visible_hit_target(target: _CombatantSlot) -> Control:
	if target == null:
		return null
	if target.team == "ally":
		var anchor: Variant = _ally_anchors().get(target.combatant_id)
		if anchor is Control and is_instance_valid(anchor):
			return anchor as Control
	return target


## --- VFX procéduraux (scripts/vfx) — ajouts parallèles, jamais awaités -------

func _spawn_procedural_flash_vfx(target: _CombatantSlot) -> void:
	var host: Control = _resolve_visible_hit_target(target)
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	VFXEffectScript.new({
		"kind": "flash",
		"preset": "flash",
		"amplitude": 22.0,
		"frequency": 2.4,
		"phase": 0.0,
		"speed": maxf(0.001, _playback_speed()),
		"color": Color(1.0, 0.92, 0.65, 0.9),
		"duration": _dur(0.32),
	}).play(host)


func _spawn_procedural_trail_vfx(from_l: Vector2, to_l: Vector2, flight: float, col: Color) -> void:
	if _fx_layer == null or not is_instance_valid(_fx_layer) or not _fx_layer.is_inside_tree():
		return
	if flight <= 0.0:
		return
	VFXEffectScript.new({
		"kind": "trail",
		"preset": "trail",
		"amplitude": 5.5,
		"frequency": 3.2,
		"phase": 0.4,
		"speed": maxf(0.001, _playback_speed()),
		"color": Color(col.r, col.g, col.b, 0.42),
		"duration": maxf(0.05, flight),
		"from": from_l,
		"to": to_l,
		"z_index": 12,
	}).play(_fx_layer)


## RM-149 — flash acier + squash + recul sur le portrait visible ( Assassin, non esquivé ).
func _start_assassin_hit_reaction(actor: _CombatantSlot, target: _CombatantSlot) -> void:
	if target == null:
		return
	var node: Control = _resolve_visible_hit_target(target)
	if node == null or not is_instance_valid(node):
		return
	if _host == null:
		return
	var id: String = target.combatant_id
	if _hit_reaction_backup.has(id):
		_restore_hit_reaction_id(id)
		_hit_reaction_backup.erase(id)

	var origin_mod: Color = node.modulate
	var origin_pos: Vector2 = node.position
	var origin_scale: Vector2 = node.scale
	var origin_pivot: Vector2 = node.pivot_offset
	var origin_top: bool = node.top_level
	_hit_reaction_backup[id] = {
		"node": node,
		"position": origin_pos,
		"scale": origin_scale,
		"pivot_offset": origin_pivot,
		"modulate": origin_mod,
		"top_level": origin_top,
	}

	## Libère le layout Container le temps du recul (sinon position écrasée).
	var gpos: Vector2 = node.global_position
	if not node.top_level:
		node.top_level = true
		node.global_position = gpos
	var base_pos: Vector2 = node.position
	node.pivot_offset = node.size * 0.5

	var knock := Vector2(HIT_KNOCKBACK_PX, 0.0)
	if actor != null:
		var ac: Vector2 = actor.get_portrait_center_global()
		var tc: Vector2 = target.get_portrait_center_global()
		var away: Vector2 = tc - ac
		if away.length_squared() > 1.0:
			knock = away.normalized() * HIT_KNOCKBACK_PX

	node.modulate = HIT_FLASH_COLOR
	var tw := _host.create_tween()
	_hit_reaction_tweens.append(tw)
	_track_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(node, "modulate", origin_mod, _dur(0.06))
	tw.tween_property(node, "scale", Vector2(1.08, 0.90), _dur(0.07))
	tw.tween_property(node, "position", base_pos + knock, _dur(0.07))
	tw.set_parallel(false)
	tw.tween_property(node, "scale", Vector2(0.97, 1.04), _dur(0.08))
	tw.parallel().tween_property(node, "position", base_pos, _dur(0.22)).set_trans(
		Tween.TRANS_ELASTIC
	).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, _dur(0.08))
	tw.tween_callback(func() -> void:
		_restore_hit_reaction_id(id)
		_hit_reaction_backup.erase(id)
		_sync_ally_overlays()
	)


func _restore_hit_reaction_id(id: String) -> void:
	if not _hit_reaction_backup.has(id):
		return
	var bak: Dictionary = _hit_reaction_backup[id] as Dictionary
	var node: Control = bak.get("node") as Control
	if node == null or not is_instance_valid(node):
		return
	node.top_level = bool(bak.get("top_level", false))
	node.position = bak.get("position", node.position) as Vector2
	node.scale = bak.get("scale", Vector2.ONE) as Vector2
	node.pivot_offset = bak.get("pivot_offset", Vector2.ZERO) as Vector2
	node.modulate = bak.get("modulate", Color.WHITE) as Color


func _restore_all_hit_reactions() -> void:
	for tw in _hit_reaction_tweens:
		if tw is Tween and is_instance_valid(tw):
			(tw as Tween).kill()
	_hit_reaction_tweens.clear()
	var ids: Array = _hit_reaction_backup.keys()
	for id in ids:
		_restore_hit_reaction_id(str(id))
	_hit_reaction_backup.clear()
	_sync_ally_overlays()


func _clear_attack_vfx() -> void:
	_restore_all_hit_reactions()
	if _fx_layer == null:
		return
	for child in _fx_layer.get_children():
		if not is_instance_valid(child):
			continue
		var n: String = str(child.name)
		if (
			n == "Projectile"
			or n == "ProjectileTrail"
			or n == "BlockShieldVfx"
			or n == "DodgeVfx"
			or n == "ImpactDaggerVfx"
			or n == "ImpactHitVfx"
		):
			child.queue_free()


func _spawn_float(id: String, text: String, color: Color) -> void:
	if _host == null:
		return
	_sync_ally_overlays()
	var slot: _CombatantSlot = _host_slots().get(id) as _CombatantSlot
	var host_size: Vector2 = _host_size()
	var pos := Vector2(host_size.x * 0.5, host_size.y * 0.4)
	if slot != null and _fx_layer != null:
		pos = _fx_layer.get_global_transform().affine_inverse() * slot.get_portrait_center_global()
		pos.y -= 40.0
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = pos
	_fx_layer.add_child(lbl)
	var tw := _host.create_tween()
	_track_tween(tw)
	tw.tween_property(lbl, "position:y", pos.y - 36.0, _dur(T_FLOAT_TEXT))
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, _dur(T_FLOAT_TEXT))
	tw.tween_callback(lbl.queue_free)
