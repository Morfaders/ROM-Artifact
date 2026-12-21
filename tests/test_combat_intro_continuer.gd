extends SceneTree

## Intro « Combat » avant le round 1 + bouton Continuer agrandi.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const CombatantScript := preload("res://scripts/combat/combatant.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")

const TEST_SAVE := "user://test_combat_intro_continuer_save.json"
const REAL_SAVE := "user://save.json"
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1)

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

	await _check_continue_button_style()
	await _check_intro_visible_after_start()
	await _check_intro_then_round_1()
	await _check_skip_during_intro()

	_cleanup_save()
	_finish()


func _cleanup_save() -> void:
	if _gs != null and _saved_path != "":
		_gs.set("save_path", _saved_path)
	elif _gs != null:
		_gs.set("save_path", REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)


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


func _wait_frames(n: int) -> void:
	for _i in range(mini(n, 30)):
		await process_frame


func _c(
	p_id: String,
	p_team: String,
	p_classe: String,
	p_hp: int,
	p_max_hp: int,
	p_init: float = 10.0,
	p_aggro: float = 100.0
) -> RefCounted:
	return CombatantScript.create(p_id, p_id, p_team, p_classe, p_hp, p_max_hp, p_init, p_aggro)


func _make_overlay(speed: float = 1.0) -> Control:
	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", speed)
	return overlay


func _base_result() -> Dictionary:
	return {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"rounds": [
			{
				"round": 1,
				"order": ["a1"],
				"initiative": {},
				"fled": [],
				"actions": [
					{
						"actor": "a1", "kind": "strike", "target": "e1", "damage": 10,
						"hp_before": 40, "hp_after": 30, "target_hp_after": 30,
						"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
						"aggro_segments": [{"id": "e1", "name": "e1", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
						"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
						"candidates_total_aggro": 50.0, "roll": null, "reason": "",
					}
				],
			}
		],
		"fled": [],
		"dead": ["e1"],
		"survivors": {"ally": ["a1"], "enemy": []},
		"combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 80, "max_hp": 100, "fled": false, "alive": true, "stamina": 70, "max_stamina": 100, "stamina_spent": 10},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 0, "max_hp": 40, "fled": false, "alive": false},
		],
		"initial_combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 100, "max_hp": 100, "portrait_path": "res://assets/portraits/pretre_vampire.png", "stamina": 80},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 40, "max_hp": 40, "portrait_path": "res://assets/cards/combat_fee.png", "important": false},
		],
		"rewards": {"a1": {"or": 12}},
		"global_rewards": {"or": 5},
	}


func _collect_rewards(node: Node, out: Array) -> void:
	if node == null:
		return
	if str(node.name).begins_with("Reward_"):
		out.append(node)
	for child in node.get_children():
		_collect_rewards(child, out)


func _color_near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.03 and absf(a.g - b.g) < 0.03 and absf(a.b - b.b) < 0.03


func _check_continue_button_style() -> void:
	var overlay: Control = _make_overlay(1000.0)
	overlay.call("start_combat", _base_result())
	await _wait_frames(2)
	overlay.call("skip_to_end")
	await _wait_frames(2)

	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if btn == null:
		_fail("ContinueButton absent en fin de combat")
		overlay.queue_free()
		await _wait_frames(1)
		return
	if str(btn.name) == "ContinueButton" and btn.visible:
		_ok("ContinueButton nommé et visible en fin")
	else:
		_fail("ContinueButton visible en fin (vis=%s)" % btn.visible)

	var min_sz: Vector2 = btn.custom_minimum_size
	var size_ok: bool = (min_sz.x >= 240.0 and min_sz.y >= 56.0) or (min_sz.x > 160.0 and min_sz.y > 36.0)
	if size_ok:
		_ok("ContinueButton taille min agrandie (%s)" % min_sz)
	else:
		_fail("ContinueButton taille min (%s, attendu >= 240x56 ou > 160x36)" % min_sz)

	var sb: StyleBox = btn.get_theme_stylebox("normal")
	var gold_ok := false
	if sb is StyleBoxFlat:
		var flat: StyleBoxFlat = sb as StyleBoxFlat
		gold_ok = (
			flat.get_border_width(SIDE_LEFT) > 0
			and _color_near(flat.border_color, COLOR_GOLD)
		)
	if gold_ok:
		_ok("ContinueButton stylebox bordure dorée")
	else:
		_fail("ContinueButton stylebox bordure dorée")

	overlay.queue_free()
	await _wait_frames(1)


func _check_intro_visible_after_start() -> void:
	var overlay: Control = _make_overlay(1.0)
	overlay.call("start_combat", _base_result())
	await _wait_frames(2)

	if overlay.has_method("is_intro_visible") and bool(overlay.call("is_intro_visible")):
		_ok("intro visible juste après start_combat")
	else:
		_fail("intro visible juste après start_combat")

	var title: String = str(overlay.call("get_intro_title_text")) if overlay.has_method("get_intro_title_text") else ""
	if title == "Combat":
		_ok("titre intro « Combat »")
	else:
		_fail("titre intro (got '%s')" % title)

	var ally_row: Node = overlay.find_child("AllySlots", true, false)
	var enemy_row: Node = overlay.find_child("EnemySlots", true, false)
	if ally_row != null and ally_row.get_child_count() >= 1 and overlay.find_child("AllySlot0", true, false) != null:
		_ok("portraits alliés présents pendant l'intro")
	else:
		_fail("portraits alliés intro")
	if enemy_row != null and enemy_row.get_child_count() >= 1 and overlay.find_child("EnemySlot0", true, false) != null:
		_ok("portraits ennemis présents pendant l'intro")
	else:
		_fail("portraits ennemis intro")

	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if btn == null or not btn.is_visible_in_tree():
		_ok("pas de ContinueButton visible pendant l'intro")
	else:
		_fail("ContinueButton visible pendant l'intro")

	var rewards: Array = []
	_collect_rewards(overlay.find_child("EndBanner", true, false), rewards)
	if rewards.is_empty():
		_ok("pas de récompenses pendant l'intro")
	else:
		_fail("récompenses pendant l'intro (n=%d)" % rewards.size())

	if str(overlay.call("get_banner_text")) == "":
		_ok("get_banner_text vide pendant l'intro (pas l'écran de fin)")
	else:
		_fail("get_banner_text pendant l'intro (got '%s')" % overlay.call("get_banner_text"))

	var banner_root: Node = overlay.find_child("EndBanner", true, false)
	var death: Node = banner_root.find_child("DeathLogo", true, false) if banner_root else null
	var flee: Node = banner_root.find_child("FleeLogo", true, false) if banner_root else null
	if death == null and flee == null:
		_ok("pas de logos mort/fuite pendant l'intro")
	else:
		_fail("logos mort/fuite pendant l'intro")

	var hp_bar: Node = null
	var a0: Node = overlay.find_child("AllySlot0", true, false)
	if a0 != null:
		hp_bar = a0.find_child("HpBar", true, false)
	if hp_bar != null and hp_bar.has_meta("remain_ratio") and hp_bar.has_meta("initial_ratio"):
		var rem: float = float(hp_bar.get_meta("remain_ratio"))
		var ini: float = float(hp_bar.get_meta("initial_ratio"))
		if absf(rem - ini) < 0.001 and rem > 0.99:
			_ok("barre PV intro à l'état initial (aucun delta)")
		else:
			_fail("barre PV intro (remain=%s initial=%s)" % [rem, ini])
	else:
		_fail("barre PV intro absente")

	overlay.queue_free()
	await _wait_frames(1)


func _check_intro_then_round_1() -> void:
	var overlay: Control = _make_overlay(1.0)
	overlay.call("start_combat", _base_result())
	await _wait_frames(2)
	if overlay.has_method("is_intro_visible") and bool(overlay.call("is_intro_visible")):
		_ok("intro encore visible au démarrage")
	else:
		_fail("intro encore visible au démarrage")

	var gone := false
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000:
		await process_frame
		if overlay.has_method("is_intro_visible") and not bool(overlay.call("is_intro_visible")):
			gone = true
			break
	if gone:
		_ok("intro disparaît")
	else:
		_fail("intro ne disparaît pas")

	var round_ok := false
	var t1: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 2000:
		await process_frame
		if int(overlay.get("current_round")) == 1:
			round_ok = true
			break
		if bool(overlay.get("_finished")):
			break
	if round_ok:
		_ok("round 1 démarre après l'intro")
	else:
		_fail("round 1 après intro (round=%s finished=%s)" % [overlay.get("current_round"), overlay.get("_finished")])

	overlay.call("skip_to_end")
	await _wait_frames(2)
	var end_banner: CanvasItem = overlay.find_child("EndBanner", true, false) as CanvasItem
	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if end_banner != null and end_banner.visible and btn != null and btn.visible and str(overlay.call("get_banner_text")) != "":
		_ok("écran de fin normal après l'intro")
	else:
		_fail("écran de fin après intro")
	if overlay.has_method("is_intro_visible") and not bool(overlay.call("is_intro_visible")):
		_ok("intro absente sur l'écran de fin")
	else:
		_fail("intro encore visible sur l'écran de fin")

	overlay.queue_free()
	await _wait_frames(1)


func _check_skip_during_intro() -> void:
	var overlay: Control = _make_overlay(1.0)
	overlay.call("start_combat", _base_result())
	await _wait_frames(2)
	if not (overlay.has_method("is_intro_visible") and bool(overlay.call("is_intro_visible"))):
		_fail("skip intro : intro absente avant skip")
		overlay.queue_free()
		await _wait_frames(1)
		return
	_ok("skip intro : intro visible avant skip_to_end")

	overlay.call("skip_to_end")
	await _wait_frames(2)

	if overlay.has_method("is_intro_visible") and not bool(overlay.call("is_intro_visible")):
		_ok("skip_to_end pendant l'intro : intro masquée")
	else:
		_fail("skip_to_end pendant l'intro : intro encore visible")

	var end_banner: CanvasItem = overlay.find_child("EndBanner", true, false) as CanvasItem
	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	var banner: String = str(overlay.call("get_banner_text"))
	if end_banner != null and end_banner.visible and banner != "" and btn != null and btn.is_visible_in_tree():
		_ok("skip_to_end pendant l'intro : écran de fin normal")
	else:
		_fail(
			"skip intro fin (banner='%s' vis=%s btn=%s)"
			% [banner, end_banner.visible if end_banner else null, btn != null and btn.is_visible_in_tree()]
		)

	var intro_title: CanvasItem = overlay.find_child("IntroTitle", true, false) as CanvasItem
	if intro_title == null or not intro_title.visible:
		_ok("titre intro masqué après skip")
	else:
		_fail("titre intro encore visible après skip")

	var death_e: Node = overlay.find_child("EnemySlot0", true, false)
	var death_logo: Node = death_e.find_child("DeathLogo", true, false) if death_e else null
	if death_logo != null:
		_ok("écran de fin : logo mort ennemi présent")
	else:
		_fail("écran de fin : logo mort ennemi absent")

	await _wait_frames(4)
	if overlay.has_method("is_intro_visible") and bool(overlay.call("is_intro_visible")):
		_fail("intro réapparue après skip")
	else:
		_ok("intro ne réapparaît pas après skip")

	overlay.queue_free()
	await _wait_frames(1)
