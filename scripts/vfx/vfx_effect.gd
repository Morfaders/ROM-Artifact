class_name VFXEffect
extends RefCounted

## Effets visuels procéduraux réutilisables (dessin / Tween / _process).
## API : VFXEffect.new(params).play(node)

const DEFAULT_AMPLITUDE := 1.0
const DEFAULT_FREQUENCY := 1.0
const DEFAULT_PHASE := 0.0
const DEFAULT_SPEED := 1.0
const DEFAULT_COLOR := Color(1.0, 0.95, 0.75, 0.85)
const DEFAULT_DURATION := 0.4
const DEFAULT_KIND := "flash"

var _params: Dictionary = {}


func _init(params: Dictionary = {}) -> void:
	_params = with_defaults(params)


static func with_defaults(params: Dictionary = {}) -> Dictionary:
	var out: Dictionary = params.duplicate(true)
	if not out.has("amplitude"):
		out["amplitude"] = DEFAULT_AMPLITUDE
	if not out.has("frequency"):
		out["frequency"] = DEFAULT_FREQUENCY
	if not out.has("phase"):
		out["phase"] = DEFAULT_PHASE
	if not out.has("speed"):
		out["speed"] = DEFAULT_SPEED
	if not out.has("color"):
		out["color"] = DEFAULT_COLOR
	if not out.has("duration"):
		out["duration"] = DEFAULT_DURATION
	var kind_val: String = str(out.get("kind", out.get("preset", DEFAULT_KIND)))
	if kind_val.strip_edges() == "":
		kind_val = DEFAULT_KIND
	out["kind"] = kind_val
	if not out.has("preset"):
		out["preset"] = kind_val
	return out


func get_params() -> Dictionary:
	return _params.duplicate(true)


## Attache un nœud d'effet à `host` et le démarre. Se libère seul à la fin.
## Retourne le nœud créé, ou null si host invalide / hors arbre (sans planter).
func play(host: Node) -> Node:
	if host == null or not is_instance_valid(host):
		return null
	if not host.is_inside_tree():
		return null
	var fx := _VFXPlayNode.new()
	fx.configure(_params)
	host.add_child(fx)
	if host is Control:
		var ctrl := host as Control
		fx.position = ctrl.size * 0.5
	fx.begin()
	return fx


# --- Primitives maths (statiques, pures) -------------------------------------

## Somme d'harmoniques : chaque entrée {frequency|freq, amplitude|amp, phase}.
static func compound_sine(t: float, harmonics: Array = []) -> float:
	if harmonics.is_empty():
		return sin(t)
	var acc: float = 0.0
	for h in harmonics:
		if typeof(h) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = h
		var freq: float = float(d.get("frequency", d.get("freq", 1.0)))
		var amp: float = float(d.get("amplitude", d.get("amp", 1.0)))
		var ph: float = float(d.get("phase", 0.0))
		acc += amp * sin(freq * t + ph)
	return acc


static func _hash_unit(n: int) -> float:
	## Hash déterministe → [0, 1].
	var x: int = n
	x = ((x >> 16) ^ x) * 0x45d9f3b
	x = ((x >> 16) ^ x) * 0x45d9f3b
	x = (x >> 16) ^ x
	return float(x & 0x7fffffff) / float(0x7fffffff)


static func _smoothstep01(t: float) -> float:
	var u: float = clampf(t, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## Bruit de valeur 1D lissé, déterministe, plage [0, 1].
static func value_noise_1d(x: float, seed: int = 0) -> float:
	var i0: int = int(floor(x))
	var f: float = x - float(i0)
	var a: float = _hash_unit(i0 * 374761393 + seed * 668265263)
	var b: float = _hash_unit((i0 + 1) * 374761393 + seed * 668265263)
	return lerpf(a, b, _smoothstep01(f))


## Bruit de valeur 2D lissé, déterministe, plage [0, 1].
static func value_noise_2d(x: float, y: float, seed: int = 0) -> float:
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var sx: float = _smoothstep01(fx)
	var sy: float = _smoothstep01(fy)
	var n00: float = _hash_unit(ix * 374761393 + iy * 668265263 + seed * 1274126177)
	var n10: float = _hash_unit((ix + 1) * 374761393 + iy * 668265263 + seed * 1274126177)
	var n01: float = _hash_unit(ix * 374761393 + (iy + 1) * 668265263 + seed * 1274126177)
	var n11: float = _hash_unit((ix + 1) * 374761393 + (iy + 1) * 668265263 + seed * 1274126177)
	var nx0: float = lerpf(n00, n10, sx)
	var nx1: float = lerpf(n01, n11, sx)
	return lerpf(nx0, nx1, sy)


## Spirale logarithmique r = a * e^(b * theta), points échantillonnés.
static func log_spiral_points(
	a: float,
	b: float,
	theta_start: float,
	theta_end: float,
	count: int
) -> PackedVector2Array:
	var n: int = maxi(2, count)
	var pts := PackedVector2Array()
	pts.resize(n)
	var denom: float = float(n - 1)
	for i in range(n):
		var u: float = float(i) / denom
		var theta: float = lerpf(theta_start, theta_end, u)
		var r: float = a * exp(b * theta)
		pts[i] = Vector2(cos(theta), sin(theta)) * r
	return pts


## Champ vectoriel : attractor | repulsor | vortex, évalué en `point`.
static func force_field(
	point: Vector2,
	center: Vector2,
	kind: String,
	strength: float = 1.0
) -> Vector2:
	var delta: Vector2 = point - center
	var dist: float = delta.length()
	var safe: float = maxf(dist, 0.001)
	var dir: Vector2 = delta / safe
	var falloff: float = strength / (1.0 + safe)
	match kind:
		"attractor":
			return -dir * falloff
		"repulsor", "repeller":
			return dir * falloff
		"vortex":
			return Vector2(-dir.y, dir.x) * falloff
		_:
			return -dir * falloff


## Courbe de Lissajous : x = A sin(a t + d), y = B sin(b t).
static func lissajous(
	t: float,
	A: float = 1.0,
	B: float = 1.0,
	a: float = 3.0,
	b: float = 2.0,
	d: float = PI / 2.0
) -> Vector2:
	return Vector2(A * sin(a * t + d), B * sin(b * t))


## Déformation d'un point par onde ou bruit.
static func distort_point(
	p: Vector2,
	amount: float,
	mode: String = "wave",
	t: float = 0.0,
	seed: int = 0
) -> Vector2:
	match mode:
		"noise":
			var nx: float = value_noise_2d(p.x * 0.15 + t, p.y * 0.15, seed) * 2.0 - 1.0
			var ny: float = value_noise_2d(p.x * 0.15, p.y * 0.15 + t, seed + 17) * 2.0 - 1.0
			return p + Vector2(nx, ny) * amount
		_:
			## onde
			var w: float = compound_sine(t + p.x * 0.05, [
				{"freq": 1.0, "amp": 1.0, "phase": 0.0},
				{"freq": 2.3, "amp": 0.35, "phase": 1.1},
			])
			return p + Vector2(0.0, w) * amount


static func distort_points(
	points: PackedVector2Array,
	amount: float,
	mode: String = "wave",
	t: float = 0.0,
	seed: int = 0
) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(points.size())
	for i in range(points.size()):
		out[i] = distort_point(points[i], amount, mode, t, seed + i)
	return out


## Enveloppe attack/decay → [0, 1]. Pic (=1) à t == attack ; 0 après attack+decay.
static func envelope_pulse(t: float, attack: float, decay: float) -> float:
	if t < 0.0:
		return 0.0
	var atk: float = maxf(attack, 0.0001)
	var dec: float = maxf(decay, 0.0001)
	if t < atk:
		return clampf(t / atk, 0.0, 1.0)
	if t < atk + dec:
		return clampf(1.0 - (t - atk) / dec, 0.0, 1.0)
	return 0.0


## Spirale dont le rayon est modulé par une enveloppe pulse.
static func spiral_modulated_by_pulse(
	a: float,
	b: float,
	theta_start: float,
	theta_end: float,
	count: int,
	t: float,
	attack: float,
	decay: float
) -> PackedVector2Array:
	var pulse: float = envelope_pulse(t, attack, decay)
	var pts: PackedVector2Array = log_spiral_points(a, b, theta_start, theta_end, count)
	for i in range(pts.size()):
		pts[i] = pts[i] * pulse
	return pts


## Lissajous distordu par du bruit de valeur.
static func lissajous_distorted(
	t: float,
	A: float,
	B: float,
	a: float,
	b: float,
	d: float,
	noise_amount: float,
	seed: int = 0
) -> Vector2:
	var p: Vector2 = lissajous(t, A, B, a, b, d)
	return distort_point(p, noise_amount, "noise", t, seed)


## Avance une particule d'un pas de temps dans un champ de forces.
static func integrate_force_particle(
	point: Vector2,
	center: Vector2,
	field_kind: String,
	strength: float,
	dt: float
) -> Vector2:
	return point + force_field(point, center, field_kind, strength) * dt


# --- Nœud de lecture (interne) ----------------------------------------------

class _VFXPlayNode extends Node2D:
	## Accès runtime aux primitives (évite VFXEffect. dans la classe imbriquée).
	const _API_PATH := "res://scripts/vfx/vfx_effect.gd"
	var _api: GDScript = null
	var _p: Dictionary = {}
	var _age: float = 0.0
	var _duration: float = DEFAULT_DURATION
	var _kind: String = DEFAULT_KIND
	var _color: Color = DEFAULT_COLOR
	var _amplitude: float = DEFAULT_AMPLITUDE
	var _frequency: float = DEFAULT_FREQUENCY
	var _phase: float = DEFAULT_PHASE
	var _speed: float = DEFAULT_SPEED
	var _from: Vector2 = Vector2.ZERO
	var _to: Vector2 = Vector2.RIGHT * 40.0
	var _particles: PackedVector2Array = PackedVector2Array()
	var _tween: Tween = null
	var _finished: bool = false


	func configure(params: Dictionary) -> void:
		_api = load(_API_PATH) as GDScript
		_p = params.duplicate(true)
		_kind = str(_p.get("kind", _p.get("preset", DEFAULT_KIND))).to_lower()
		_duration = maxf(0.01, float(_p.get("duration", DEFAULT_DURATION)))
		_color = _p.get("color", DEFAULT_COLOR) as Color
		_amplitude = float(_p.get("amplitude", DEFAULT_AMPLITUDE))
		_frequency = float(_p.get("frequency", DEFAULT_FREQUENCY))
		_phase = float(_p.get("phase", DEFAULT_PHASE))
		_speed = maxf(0.001, float(_p.get("speed", DEFAULT_SPEED)))
		if _p.has("from"):
			_from = _p["from"] as Vector2
		if _p.has("to"):
			_to = _p["to"] as Vector2
		z_index = int(_p.get("z_index", 20))
		modulate = Color(1, 1, 1, 1)


	func begin() -> void:
		set_process(true)
		_init_particles()
		_tween = create_tween()
		_tween.tween_interval(_duration)
		_tween.tween_callback(_finish)


	func _init_particles() -> void:
		_particles = PackedVector2Array()
		match _kind:
			"trail":
				var n: int = 10
				_particles.resize(n)
				for i in range(n):
					var u: float = float(i) / float(maxi(n - 1, 1))
					_particles[i] = _from.lerp(_to, u * 0.05)
			"zone":
				_particles = _api.log_spiral_points(
					maxf(4.0, _amplitude * 0.35),
					0.18,
					0.0,
					TAU * 2.2,
					48
				)
			_:
				## flash : anneau de points
				var n2: int = 16
				_particles.resize(n2)
				for i in range(n2):
					var ang: float = TAU * float(i) / float(n2)
					_particles[i] = Vector2(cos(ang), sin(ang)) * maxf(8.0, _amplitude)


	func _process(delta: float) -> void:
		if _finished:
			return
		_age += delta
		var t: float = _age * _speed
		match _kind:
			"trail":
				_step_trail(t, delta)
			"zone":
				_step_zone(t)
			_:
				_step_flash(t)
		queue_redraw()


	func _step_flash(t: float) -> void:
		var pulse: float = _api.envelope_pulse(
			_age,
			_duration * 0.25,
			_duration * 0.75
		)
		var wave: float = _api.compound_sine(t * _frequency + _phase, [
			{"freq": 1.0, "amp": 1.0, "phase": 0.0},
			{"freq": 2.0, "amp": 0.25, "phase": 0.7},
		])
		var radius: float = maxf(8.0, _amplitude) * (0.55 + 0.45 * pulse) * (1.0 + 0.08 * wave)
		var n: int = _particles.size()
		for i in range(n):
			var ang: float = TAU * float(i) / float(maxi(n, 1))
			_particles[i] = Vector2(cos(ang), sin(ang)) * radius
		modulate.a = pulse


	func _step_trail(t: float, delta: float) -> void:
		var progress: float = clampf(_age / _duration, 0.0, 1.0)
		var head: Vector2 = _from.lerp(_to, progress)
		var n: int = _particles.size()
		for i in range(n):
			var lag: float = float(i) / float(maxi(n, 1)) * 0.35
			var u: float = clampf(progress - lag, 0.0, 1.0)
			var base: Vector2 = _from.lerp(_to, u)
			var along: Vector2 = (_to - _from)
			if along.length_squared() < 0.0001:
				along = Vector2.RIGHT
			else:
				along = along.normalized()
			var side: Vector2 = Vector2(-along.y, along.x)
			var wobble: float = _api.compound_sine(t * _frequency + float(i) * 0.4 + _phase, [
				{"freq": 1.0, "amp": 1.0, "phase": 0.0},
				{"freq": 2.7, "amp": 0.4, "phase": 1.2},
			])
			var noisy: Vector2 = _api.lissajous_distorted(
				t + float(i) * 0.05,
				_amplitude * 0.35,
				_amplitude * 0.25,
				3.0,
				2.0,
				_phase,
				_amplitude * 0.15,
				i
			)
			var p: Vector2 = base + side * wobble * _amplitude * 0.35 + noisy * 0.25
			## Légère advection vortex autour de la tête
			p = _api.integrate_force_particle(p, head, "vortex", 12.0, delta)
			_particles[i] = p
		var fade: float = _api.envelope_pulse(_age, _duration * 0.15, _duration * 0.85)
		modulate.a = 0.35 + 0.55 * fade
		## Dessin en coords parent : pas de décalage local
		position = Vector2.ZERO


	func _step_zone(t: float) -> void:
		var pulse: float = _api.envelope_pulse(
			_age,
			_duration * 0.3,
			_duration * 0.7
		)
		_particles = _api.spiral_modulated_by_pulse(
			maxf(6.0, _amplitude * 0.4),
			0.16,
			t * 0.35,
			t * 0.35 + TAU * 2.4,
			48,
			_age,
			_duration * 0.3,
			_duration * 0.7
		)
		_particles = _api.distort_points(
			_particles,
			_amplitude * 0.08 * pulse,
			"noise",
			t,
			3
		)
		modulate.a = 0.25 + 0.65 * pulse


	func _draw() -> void:
		if _particles.is_empty():
			return
		var col: Color = _color
		col.a *= modulate.a
		match _kind:
			"flash":
				_draw_flash(col)
			"trail":
				_draw_polyline_soft(col, 2.2)
			"zone":
				_draw_polyline_soft(col, 1.6)
			_:
				_draw_flash(col)


	func _draw_flash(col: Color) -> void:
		if _particles.size() < 2:
			return
		var pts := PackedVector2Array()
		pts.append_array(_particles)
		pts.append(_particles[0])
		draw_polyline(pts, col, 2.0, true)
		var core: Color = col
		core.a *= 0.35
		draw_circle(Vector2.ZERO, maxf(2.0, _amplitude * 0.15 * modulate.a), core)


	func _draw_polyline_soft(col: Color, width: float) -> void:
		if _particles.size() < 2:
			return
		draw_polyline(_particles, col, width, true)
		var tip: Color = col
		tip.a *= 0.7
		draw_circle(_particles[_particles.size() - 1], width * 1.2, tip)


	func _finish() -> void:
		if _finished:
			return
		_finished = true
		set_process(false)
		if _tween != null and is_instance_valid(_tween):
			_tween.kill()
		_tween = null
		queue_free()


	func _exit_tree() -> void:
		if _tween != null and is_instance_valid(_tween):
			_tween.kill()
		_tween = null
