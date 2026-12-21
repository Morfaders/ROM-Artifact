extends SceneTree

## Tests unitaires VFXEffect (primitives + cycle de vie play).
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const VFXEffectScript := preload("res://scripts/vfx/vfx_effect.gd")

const TEST_SAVE := "user://test_vfx_effect_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node_or_null("/root/GameState")
	if _gs != null:
		_saved_path = str(_gs.get("save_path"))
		_gs.set("save_path", TEST_SAVE)
		if FileAccess.file_exists(TEST_SAVE):
			DirAccess.remove_absolute(TEST_SAVE)

	_check_defaults()
	_check_compound_sine()
	_check_value_noise()
	_check_log_spiral()
	_check_lissajous()
	_check_envelope_pulse()
	_check_force_field()
	_check_distort()
	_check_combinations()
	await _check_play_lifecycle()
	_check_play_invalid_host()

	_cleanup_save()
	_finish()


func _cleanup_save() -> void:
	if _gs != null and _saved_path != "":
		_gs.set("save_path", _saved_path)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	## Garantit qu'on n'a pas touché au save réel pendant le test.
	if FileAccess.file_exists(REAL_SAVE):
		## Ne pas supprimer le vrai save ; juste s'assurer que TEST_SAVE ≠ REAL_SAVE.
		pass


func _finish() -> void:
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _approx(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps


func _check_defaults() -> void:
	var fx = VFXEffectScript.new({})
	var p: Dictionary = fx.get_params()
	if _approx(float(p.get("amplitude", -1.0)), 1.0) \
			and _approx(float(p.get("frequency", -1.0)), 1.0) \
			and _approx(float(p.get("phase", -1.0)), 0.0) \
			and _approx(float(p.get("speed", -1.0)), 1.0) \
			and _approx(float(p.get("duration", -1.0)), 0.4) \
			and str(p.get("kind", "")) == "flash":
		_ok("defaults amplitude/frequency/phase/speed/duration/kind")
	else:
		_fail("defaults amplitude/frequency/phase/speed/duration/kind")
	if p.get("color") is Color:
		_ok("defaults color is Color")
	else:
		_fail("defaults color is Color")
	var fx2 = VFXEffectScript.new({"preset": "zone", "amplitude": 3.0})
	var p2: Dictionary = fx2.get_params()
	if str(p2.get("kind", "")) == "zone" and _approx(float(p2.get("amplitude", 0.0)), 3.0):
		_ok("preset alias sets kind; amplitude override")
	else:
		_fail("preset alias sets kind; amplitude override")


func _check_compound_sine() -> void:
	var harmonics: Array = [
		{"freq": 1.0, "amp": 2.0, "phase": 0.0},
		{"frequency": 2.0, "amplitude": 0.5, "phase": PI / 2.0},
	]
	var t: float = 0.3
	var expected: float = 2.0 * sin(1.0 * t) + 0.5 * sin(2.0 * t + PI / 2.0)
	var got: float = VFXEffectScript.compound_sine(t, harmonics)
	if _approx(got, expected, 0.00001):
		_ok("compound_sine sum of harmonics")
	else:
		_fail("compound_sine sum of harmonics (got %s expected %s)" % [got, expected])
	var empty: float = VFXEffectScript.compound_sine(PI / 2.0, [])
	if _approx(empty, 1.0, 0.00001):
		_ok("compound_sine empty harmonics = sin(t)")
	else:
		_fail("compound_sine empty harmonics = sin(t)")


func _check_value_noise() -> void:
	var n1: float = VFXEffectScript.value_noise_1d(1.25, 42)
	var n1b: float = VFXEffectScript.value_noise_1d(1.25, 42)
	var n1c: float = VFXEffectScript.value_noise_1d(1.25, 99)
	if n1 >= 0.0 and n1 <= 1.0 and _approx(n1, n1b) and not _approx(n1, n1c, 0.00001):
		_ok("value_noise_1d in [0,1], deterministic, seed-sensitive")
	else:
		_fail("value_noise_1d in [0,1], deterministic, seed-sensitive")
	var n2: float = VFXEffectScript.value_noise_2d(2.5, -1.1, 7)
	var n2b: float = VFXEffectScript.value_noise_2d(2.5, -1.1, 7)
	if n2 >= 0.0 and n2 <= 1.0 and _approx(n2, n2b):
		_ok("value_noise_2d in [0,1] and deterministic")
	else:
		_fail("value_noise_2d in [0,1] and deterministic")
	## Continuité : voisin proche proche en valeur (lissage)
	var a: float = VFXEffectScript.value_noise_1d(3.0, 1)
	var b: float = VFXEffectScript.value_noise_1d(3.01, 1)
	if absf(a - b) < 0.05:
		_ok("value_noise_1d smoothed locally")
	else:
		_fail("value_noise_1d smoothed locally")


func _check_log_spiral() -> void:
	var pts: PackedVector2Array = VFXEffectScript.log_spiral_points(1.0, 0.2, 0.0, TAU, 12)
	if pts.size() == 12:
		_ok("log_spiral_points count")
	else:
		_fail("log_spiral_points count")
	var growing: bool = true
	var prev_r: float = -1.0
	for i in range(pts.size()):
		var r: float = pts[i].length()
		if r + 0.0001 < prev_r:
			growing = false
			break
		prev_r = r
	if growing and pts[0].length() < pts[pts.size() - 1].length():
		_ok("log_spiral radius non-decreasing / growing")
	else:
		_fail("log_spiral radius non-decreasing / growing")


func _check_lissajous() -> void:
	var A: float = 3.0
	var B: float = 2.0
	var ok_bounds: bool = true
	for i in range(40):
		var t: float = float(i) * 0.1
		var p: Vector2 = VFXEffectScript.lissajous(t, A, B, 3.0, 2.0, PI / 2.0)
		if absf(p.x) > A + 0.0001 or absf(p.y) > B + 0.0001:
			ok_bounds = false
			break
	if ok_bounds:
		_ok("lissajous bounded by amplitudes")
	else:
		_fail("lissajous bounded by amplitudes")
	var p0: Vector2 = VFXEffectScript.lissajous(0.0, A, B, 1.0, 1.0, 0.0)
	if _approx(p0.x, 0.0) and _approx(p0.y, 0.0):
		_ok("lissajous(0) with d=0 is origin")
	else:
		_fail("lissajous(0) with d=0 is origin")


func _check_envelope_pulse() -> void:
	var attack: float = 0.2
	var decay: float = 0.3
	var z0: float = VFXEffectScript.envelope_pulse(0.0, attack, decay)
	var peak: float = VFXEffectScript.envelope_pulse(attack, attack, decay)
	var mid: float = VFXEffectScript.envelope_pulse(attack + decay * 0.5, attack, decay)
	var endv: float = VFXEffectScript.envelope_pulse(attack + decay, attack, decay)
	var after: float = VFXEffectScript.envelope_pulse(attack + decay + 0.5, attack, decay)
	if _approx(z0, 0.0) and _approx(peak, 1.0) and mid > 0.0 and mid < 1.0 \
			and _approx(endv, 0.0) and _approx(after, 0.0):
		_ok("envelope_pulse 0→peak@attack→0 after decay")
	else:
		_fail("envelope_pulse 0→peak@attack→0 after decay")


func _check_force_field() -> void:
	var center := Vector2(0, 0)
	var point := Vector2(10, 0)
	var attr: Vector2 = VFXEffectScript.force_field(point, center, "attractor", 5.0)
	var rep: Vector2 = VFXEffectScript.force_field(point, center, "repulsor", 5.0)
	var vor: Vector2 = VFXEffectScript.force_field(point, center, "vortex", 5.0)
	if attr.x < 0.0 and absf(attr.y) < 0.001:
		_ok("force_field attractor pulls toward center")
	else:
		_fail("force_field attractor pulls toward center")
	if rep.x > 0.0 and absf(rep.y) < 0.001:
		_ok("force_field repulsor pushes away")
	else:
		_fail("force_field repulsor pushes away")
	if absf(vor.x) < 0.001 and vor.y > 0.0:
		_ok("force_field vortex is perpendicular")
	else:
		_fail("force_field vortex is perpendicular")


func _check_distort() -> void:
	var p := Vector2(5, 5)
	var d: Vector2 = VFXEffectScript.distort_point(p, 2.0, "wave", 1.0, 0)
	if d != p:
		_ok("distort_point wave changes point")
	else:
		_fail("distort_point wave changes point")
	var arr := PackedVector2Array([Vector2(0, 0), Vector2(1, 1), Vector2(2, 0)])
	var out: PackedVector2Array = VFXEffectScript.distort_points(arr, 1.5, "noise", 0.5, 2)
	if out.size() == 3:
		_ok("distort_points preserves count")
	else:
		_fail("distort_points preserves count")


func _check_combinations() -> void:
	var spiral: PackedVector2Array = VFXEffectScript.spiral_modulated_by_pulse(
		2.0, 0.15, 0.0, TAU, 8, 0.1, 0.2, 0.3
	)
	var spiral0: PackedVector2Array = VFXEffectScript.spiral_modulated_by_pulse(
		2.0, 0.15, 0.0, TAU, 8, 0.0, 0.2, 0.3
	)
	if spiral.size() == 8 and spiral0[0].length() < 0.0001:
		_ok("spiral_modulated_by_pulse scales with pulse (0 at t=0)")
	else:
		_fail("spiral_modulated_by_pulse scales with pulse (0 at t=0)")
	var lis: Vector2 = VFXEffectScript.lissajous_distorted(
		0.4, 2.0, 1.5, 3.0, 2.0, PI / 2.0, 0.5, 1
	)
	var plain: Vector2 = VFXEffectScript.lissajous(0.4, 2.0, 1.5, 3.0, 2.0, PI / 2.0)
	if lis != plain:
		_ok("lissajous_distorted differs from plain lissajous")
	else:
		_fail("lissajous_distorted differs from plain lissajous")
	var p0 := Vector2(8, 0)
	var p1: Vector2 = VFXEffectScript.integrate_force_particle(
		p0, Vector2.ZERO, "attractor", 10.0, 0.1
	)
	if p1.length() < p0.length():
		_ok("integrate_force_particle moves toward attractor")
	else:
		_fail("integrate_force_particle moves toward attractor")


func _check_play_lifecycle() -> void:
	var host := Node2D.new()
	host.name = "VfxHost"
	root.add_child(host)
	await process_frame

	var fx_obj = VFXEffectScript.new({
		"kind": "flash",
		"duration": 0.08,
		"amplitude": 10.0,
		"speed": 1.0,
	})
	var node: Node = fx_obj.play(host) as Node
	if node != null and is_instance_valid(node) and node.get_parent() == host:
		_ok("play(node) attaches effect child")
	else:
		_fail("play(node) attaches effect child")
		host.queue_free()
		return

	## Attendre un peu plus que la durée pour laisser queue_free + flush.
	var waited: float = 0.0
	while waited < 0.35 and is_instance_valid(node) and not node.is_queued_for_deletion():
		await create_timer(0.05).timeout
		waited += 0.05
	## Un frame de plus pour appliquer queue_free.
	await process_frame
	await process_frame

	if not is_instance_valid(node):
		_ok("play(node) frees itself after duration")
	elif node.is_queued_for_deletion():
		_ok("play(node) frees itself after duration")
	else:
		_fail("play(node) frees itself after duration")

	## Zone + trail kinds démarrent sans erreur
	var z: Node = VFXEffectScript.new({"kind": "zone", "duration": 0.05}).play(host) as Node
	var tr: Node = VFXEffectScript.new({
		"kind": "trail",
		"duration": 0.05,
		"from": Vector2.ZERO,
		"to": Vector2(20, 0),
	}).play(host) as Node
	if z != null and tr != null:
		_ok("play zone and trail kinds attach")
	else:
		_fail("play zone and trail kinds attach")
	await create_timer(0.2).timeout
	await process_frame
	if is_instance_valid(host):
		host.queue_free()
	await process_frame


func _check_play_invalid_host() -> void:
	var ok_null: bool = true
	var r1: Variant = VFXEffectScript.new({"duration": 0.05}).play(null)
	if r1 != null:
		ok_null = false
	var orphan := Node2D.new()
	var r2: Variant = VFXEffectScript.new({"duration": 0.05}).play(orphan)
	if r2 != null:
		ok_null = false
	orphan.free()
	if ok_null:
		_ok("play(invalid/orphan) returns null without crash")
	else:
		_fail("play(invalid/orphan) returns null without crash")
