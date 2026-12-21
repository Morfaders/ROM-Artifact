extends SceneTree

## Barres PV / stamina style énergie v5g sur fiches carrées + fiche détail.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const CombatEndEnergyBarScript := preload("res://scripts/ui/combat_end_energy_bar.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")

const TEST_SAVE := "user://test_barres_energie_fiches_save.json"
const REAL_SAVE := "user://save.json"
const WINDOW_SIZE := Vector2i(1280, 720)
const RATIO_TOL := 0.02
const ALPHA_TOL := 0.03

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = WINDOW_SIZE
	await process_frame

	_gs = root.get_node_or_null("/root/GameState")
	if _gs != null:
		_saved_path = str(_gs.get("save_path"))
		_gs.set("save_path", TEST_SAVE)
		if FileAccess.file_exists(TEST_SAVE):
			DirAccess.remove_absolute(TEST_SAVE)
		_gs.call("start_new_campaign")

	await _check_portrait_slot_energy_bars()
	await _check_combat_overlay_portrait_slot()
	await _check_character_detail_energy_bars()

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


func _approx(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


func _campaign_hero() -> Object:
	if _gs == null:
		return null
	var grp: Variant = _gs.call("get_active_group")
	if grp == null:
		return null
	var heroes_v: Variant = grp.get("heroes")
	if not (heroes_v is Array) or (heroes_v as Array).is_empty():
		return null
	return (heroes_v as Array)[0] as Object


func _prepare_hero(p_hp: int, p_max_hp: int, p_sta: int, p_max_sta: int) -> Object:
	var hero: Object = _campaign_hero()
	if hero == null:
		return null
	hero.set("max_hp", p_max_hp)
	hero.set("hp", p_hp)
	hero.set("max_stamina", p_max_sta)
	hero.set("stamina", p_sta)
	return hero


func _instantiate_portrait_slot() -> Control:
	var packed: PackedScene = load("res://scenes/ui/portrait_slot.tscn") as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as Control


func _instantiate_detail_panel() -> Control:
	var script: GDScript = load("res://scripts/ui/character_detail_panel.gd") as GDScript
	if script == null:
		return null
	return script.new() as Control


func _energy_of(bar: ProgressBar) -> Control:
	if bar == null:
		return null
	return bar.get_node_or_null("EnergyBar") as Control


func _bar_bg(energy: Control) -> ColorRect:
	if energy == null:
		return null
	return energy.get_node_or_null("BarBg") as ColorRect


func _lost_fill(energy: Control) -> CanvasItem:
	if energy == null:
		return null
	return energy.get_node_or_null("LostFill") as CanvasItem


func _assert_energy_bar_present(bar: ProgressBar, label: String) -> Control:
	var energy: Control = _energy_of(bar)
	if energy == null:
		_fail("%s EnergyBar absente" % label)
		return null
	var script: Script = energy.get_script() as Script
	if script == CombatEndEnergyBarScript:
		_ok("%s EnergyBar = CombatEndEnergyBar" % label)
	else:
		_fail("%s EnergyBar script inattendu" % label)
	if not bar.clip_contents:
		_ok("%s ProgressBar clip_contents = false" % label)
	else:
		_fail("%s ProgressBar clip_contents encore vrai" % label)
	var bg: ColorRect = _bar_bg(energy)
	if bg != null and bg.color.a >= 0.99 and _color_near(bg.color, CombatEndEnergyBarScript.BAR_BG):
		_ok("%s BarBg 100 %% opaque" % label)
	else:
		_fail("%s BarBg (a=%s color=%s)" % [label, bg.color.a if bg else "null", bg.color if bg else "null"])
	return energy


func _color_near(a: Color, b: Color) -> bool:
	return (
		absf(a.r - b.r) < 0.02
		and absf(a.g - b.g) < 0.02
		and absf(a.b - b.b) < 0.02
		and absf(a.a - b.a) < 0.02
	)


func _check_portrait_slot_energy_bars() -> void:
	var slot: Control = _instantiate_portrait_slot()
	if slot == null:
		_fail("instantiate portrait_slot.tscn")
		return
	root.add_child(slot)
	await _wait_frames(2)

	var hero: Object = _prepare_hero(60, 100, 40, 80)
	if hero == null:
		_fail("héros campagne pour PortraitSlot")
		slot.queue_free()
		return
	slot.call("set_hero", hero)
	await _wait_frames(2)

	var hp_bar: ProgressBar = slot.get_node_or_null("%HpBar") as ProgressBar
	var st_bar: ProgressBar = slot.get_node_or_null("%StaminaBar") as ProgressBar
	if hp_bar == null or st_bar == null:
		_fail("PortraitSlot HpBar/StaminaBar")
		slot.queue_free()
		return
	_ok("PortraitSlot HpBar/StaminaBar présentes")

	var hp_energy: Control = _assert_energy_bar_present(hp_bar, "PortraitSlot HpBar")
	var st_energy: Control = _assert_energy_bar_present(st_bar, "PortraitSlot StaminaBar")

	var want_hp: float = PortraitStatBars.ratio(float(hero.get("hp")), float(hero.get("max_hp")))
	var want_st: float = PortraitStatBars.ratio(float(hero.get("stamina")), float(hero.get("max_stamina")))
	if hp_energy != null:
		var rem: float = float(hp_energy.get_meta("remain_ratio", -1.0))
		var ini: float = float(hp_energy.get_meta("initial_ratio", -1.0))
		if _approx(rem, want_hp, RATIO_TOL) and _approx(ini, want_hp, RATIO_TOL):
			_ok("PortraitSlot HpBar ratios synchronisés hors combat")
		else:
			_fail("PortraitSlot HpBar ratios (remain=%s initial=%s want=%s)" % [rem, ini, want_hp])
		var lost: CanvasItem = _lost_fill(hp_energy)
		if lost != null and not lost.visible:
			_ok("PortraitSlot HpBar LostFill masqué hors combat")
		else:
			_fail("PortraitSlot HpBar LostFill hors combat (vis=%s)" % (lost.visible if lost else "null"))
	if st_energy != null:
		var rem_s: float = float(st_energy.get_meta("remain_ratio", -1.0))
		var ini_s: float = float(st_energy.get_meta("initial_ratio", -1.0))
		if _approx(rem_s, want_st, RATIO_TOL) and _approx(ini_s, want_st, RATIO_TOL):
			_ok("PortraitSlot StaminaBar ratios synchronisés hors combat")
		else:
			_fail("PortraitSlot StaminaBar ratios (remain=%s initial=%s want=%s)" % [rem_s, ini_s, want_st])
		var lost_s: CanvasItem = _lost_fill(st_energy)
		if lost_s != null and not lost_s.visible:
			_ok("PortraitSlot StaminaBar LostFill masqué hors combat")
		else:
			_fail("PortraitSlot StaminaBar LostFill hors combat")

	PortraitStatBars.set_combat_baseline(hp_bar, want_hp)
	hp_bar.value = 0.30
	await _wait_frames(1)
	if hp_energy != null:
		var rem2: float = float(hp_energy.get_meta("remain_ratio", -1.0))
		var ini2: float = float(hp_energy.get_meta("initial_ratio", -1.0))
		var lost2: CanvasItem = _lost_fill(hp_energy)
		var lost_ok: bool = (
			lost2 != null
			and lost2.visible
			and _approx(lost2.modulate.a, CombatEndEnergyBarScript.LOST_ALPHA, ALPHA_TOL)
			and ini2 > rem2
			and _approx(rem2, 0.30, RATIO_TOL)
			and _approx(ini2, want_hp, RATIO_TOL)
		)
		if lost_ok:
			_ok("PortraitSlot HpBar delta perdu visible à 20 % avec baseline")
		else:
			_fail(
				"PortraitSlot HpBar baseline (remain=%s initial=%s lost_vis=%s a=%s)"
				% [rem2, ini2, lost2.visible if lost2 else "null", lost2.modulate.a if lost2 else "null"]
			)
	PortraitStatBars.clear_combat_baseline(hp_bar)
	await _wait_frames(1)
	if hp_energy != null:
		var lost3: CanvasItem = _lost_fill(hp_energy)
		if lost3 != null and not lost3.visible:
			_ok("PortraitSlot HpBar LostFill masqué après clear_combat_baseline")
		else:
			_fail("PortraitSlot HpBar LostFill encore visible après clear")

	slot.call("clear")
	await _wait_frames(1)
	var sparks: CPUParticles2D = null
	if hp_energy != null:
		sparks = hp_energy.get_node_or_null("BarSparks") as CPUParticles2D
	var hidden_ok: bool = (not hp_bar.visible) or (slot.get_node_or_null("%BarsBox") != null and not (slot.get_node("%BarsBox") as CanvasItem).visible)
	var sparks_off: bool = sparks == null or not sparks.emitting
	if hidden_ok and sparks_off:
		_ok("PortraitSlot EnergyBar suit hero == null (pas de particules)")
	else:
		_fail("PortraitSlot EnergyBar cachée (hp.vis=%s sparks=%s)" % [hp_bar.visible, sparks.emitting if sparks else "null"])

	slot.queue_free()
	await _wait_frames(1)


func _combat_result_for(hero_id: String, hp: int, max_hp: int) -> Dictionary:
	return {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": hero_id, "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": hp, "max_hp": max_hp, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "e", "kind": "strike", "target": hero_id, "damage": 20,
				"hp_before": 50, "hp_after": 30, "target_hp_after": hp - 20,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": hero_id, "name": "A", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": [hero_id], "enemy": ["e"]}, "combatants": [],
	}


func _check_combat_overlay_portrait_slot() -> void:
	var slot: Control = _instantiate_portrait_slot()
	if slot == null:
		_fail("instantiate portrait_slot.tscn (combat)")
		return
	slot.position = Vector2(400, 500)
	root.add_child(slot)
	await _wait_frames(2)

	var hero: Object = _prepare_hero(80, 100, 50, 100)
	if hero == null:
		_fail("héros campagne pour CombatOverlay")
		slot.queue_free()
		return
	slot.call("set_hero", hero)
	await _wait_frames(2)

	var hp_bar: ProgressBar = slot.get_node_or_null("%HpBar") as ProgressBar
	var hp_energy: Control = _energy_of(hp_bar)
	if hp_bar == null or hp_energy == null:
		_fail("CombatOverlay PortraitSlot HpBar/EnergyBar")
		slot.queue_free()
		return

	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", 1000.0)
	var hero_id: String = str(hero.get("id"))
	var hero_hp: int = int(hero.get("hp"))
	var hero_max_hp: int = int(hero.get("max_hp"))
	overlay.call("set_ally_anchors", {hero_id: slot})
	overlay.call("start_combat", _combat_result_for(hero_id, hero_hp, hero_max_hp))
	overlay.set("_cancel_auto", true)
	await _wait_frames(3)

	var start_ratio: float = PortraitStatBars.ratio(float(hero_hp), float(hero_max_hp))
	var damaged_hp: int = 40
	overlay.call("_drive_ally_hp_bar", hero_id, damaged_hp, hero_max_hp, false)
	await _wait_frames(2)

	var rem: float = float(hp_energy.get_meta("remain_ratio", -1.0))
	var ini: float = float(hp_energy.get_meta("initial_ratio", -1.0))
	var lost: CanvasItem = _lost_fill(hp_energy)
	var want_remain: float = PortraitStatBars.ratio(float(damaged_hp), float(hero_max_hp))
	if (
		lost != null
		and lost.visible
		and _approx(lost.modulate.a, CombatEndEnergyBarScript.LOST_ALPHA, ALPHA_TOL)
		and ini > rem
		and _approx(rem, want_remain, RATIO_TOL)
		and _approx(ini, start_ratio, RATIO_TOL)
	):
		_ok("CombatOverlay PortraitSlot delta perdu de CE combat à 20 %")
	else:
		_fail(
			"CombatOverlay delta perdu (remain=%s initial=%s lost_vis=%s a=%s)"
			% [rem, ini, lost.visible if lost else "null", lost.modulate.a if lost else "null"]
		)

	overlay.call("skip_to_end")
	await _wait_frames(2)
	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if btn != null:
		btn.emit_signal("pressed")
	else:
		overlay.queue_free()
	await _wait_frames(3)

	if is_instance_valid(hp_bar) and is_instance_valid(hp_energy):
		var lost_after: CanvasItem = _lost_fill(hp_energy)
		var baseline_cleared: bool = not hp_bar.has_meta("combat_baseline")
		if lost_after != null and not lost_after.visible and baseline_cleared:
			_ok("CombatOverlay restauration : baseline nettoyée, LostFill masqué")
		else:
			_fail(
				"CombatOverlay restauration (lost_vis=%s baseline=%s)"
				% [lost_after.visible if lost_after else "null", hp_bar.has_meta("combat_baseline")]
			)
	else:
		_fail("CombatOverlay PortraitSlot invalide après fermeture")

	if is_instance_valid(slot):
		slot.queue_free()
	await _wait_frames(1)


func _check_character_detail_energy_bars() -> void:
	var detail: Control = _instantiate_detail_panel()
	if detail == null:
		_fail("instantiate CharacterDetailPanel")
		return
	root.add_child(detail)
	detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait_frames(2)

	var hero: Object = _prepare_hero(45, 90, 20, 50)
	if hero == null:
		_fail("héros campagne pour CharacterDetailPanel")
		detail.queue_free()
		return
	detail.call("open_hero", hero)
	await _wait_frames(3)

	var hp_row: Node = detail.find_child("HpRow", true, false)
	var st_row: Node = detail.find_child("StaminaRow", true, false)
	var hp_bar: ProgressBar = hp_row.find_child("Bar", true, false) as ProgressBar if hp_row else null
	var st_bar: ProgressBar = st_row.find_child("Bar", true, false) as ProgressBar if st_row else null
	if hp_bar == null or st_bar == null:
		_fail("CharacterDetailPanel HpRow/Bar et StaminaRow/Bar")
		detail.queue_free()
		return
	_ok("CharacterDetailPanel barres présentes")

	if hp_row is Control and not (hp_row as Control).clip_contents and st_row is Control and not (st_row as Control).clip_contents:
		_ok("CharacterDetailPanel HpRow/StaminaRow clip_contents = false")
	else:
		_fail("CharacterDetailPanel rows clip_contents")

	var hp_energy: Control = _assert_energy_bar_present(hp_bar, "CharacterDetailPanel Hp")
	var st_energy: Control = _assert_energy_bar_present(st_bar, "CharacterDetailPanel Stamina")

	var want_hp: float = PortraitStatBars.ratio(float(hero.get("hp")), float(hero.get("max_hp")))
	var want_st: float = PortraitStatBars.ratio(float(hero.get("stamina")), float(hero.get("max_stamina")))
	if hp_energy != null:
		var rem: float = float(hp_energy.get_meta("remain_ratio", -1.0))
		var ini: float = float(hp_energy.get_meta("initial_ratio", -1.0))
		if _approx(rem, want_hp, RATIO_TOL) and _approx(ini, want_hp, RATIO_TOL):
			_ok("CharacterDetailPanel Hp ratios synchronisés")
		else:
			_fail("CharacterDetailPanel Hp ratios (remain=%s initial=%s want=%s)" % [rem, ini, want_hp])
		var hp_tint_ok: bool = hp_bar.has_meta("energy_tint") and _color_near(
			hp_bar.get_meta("energy_tint") as Color, PortraitStatBars.HP_FILL
		)
		if hp_tint_ok:
			_ok("CharacterDetailPanel Hp teinte HP_FILL")
		else:
			_fail("CharacterDetailPanel Hp teinte")
	if st_energy != null:
		var rem_s: float = float(st_energy.get_meta("remain_ratio", -1.0))
		var ini_s: float = float(st_energy.get_meta("initial_ratio", -1.0))
		if _approx(rem_s, want_st, RATIO_TOL) and _approx(ini_s, want_st, RATIO_TOL):
			_ok("CharacterDetailPanel Stamina ratios synchronisés")
		else:
			_fail("CharacterDetailPanel Stamina ratios (remain=%s initial=%s want=%s)" % [rem_s, ini_s, want_st])
		var st_tint_ok: bool = st_bar.has_meta("energy_tint") and _color_near(
			st_bar.get_meta("energy_tint") as Color, PortraitStatBars.STAMINA_FILL
		)
		if st_tint_ok:
			_ok("CharacterDetailPanel Stamina teinte STAMINA_FILL")
		else:
			_fail("CharacterDetailPanel Stamina teinte")

	if hp_bar != null:
		PortraitStatBars.set_combat_baseline(hp_bar, want_hp)
		hp_bar.value = 0.20
		await _wait_frames(1)
		var rem2: float = float(hp_energy.get_meta("remain_ratio", -1.0)) if hp_energy else -1.0
		var ini2: float = float(hp_energy.get_meta("initial_ratio", -1.0)) if hp_energy else -1.0
		var lost2: CanvasItem = _lost_fill(hp_energy)
		if (
			lost2 != null
			and lost2.visible
			and _approx(lost2.modulate.a, CombatEndEnergyBarScript.LOST_ALPHA, ALPHA_TOL)
			and ini2 > rem2
		):
			_ok("CharacterDetailPanel delta perdu à 20 % avec baseline")
		else:
			_fail(
				"CharacterDetailPanel baseline (remain=%s initial=%s lost_vis=%s a=%s)"
				% [rem2, ini2, lost2.visible if lost2 else "null", lost2.modulate.a if lost2 else "null"]
			)
		PortraitStatBars.clear_combat_baseline(hp_bar)

	detail.queue_free()
	await _wait_frames(1)
