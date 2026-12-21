extends SceneTree

## Écran de fin de combat v5 (headless).
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const CombatantScript := preload("res://scripts/combat/combatant.gd")
const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")

const TEST_SAVE := "user://test_fin_combat_v5_save.json"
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

	await _check_end_panel_v5()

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


func _make_overlay() -> Control:
	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", 1000.0)
	return overlay


func _count_named(parent: Node, prefix: String) -> int:
	var n: int = 0
	if parent == null:
		return 0
	for child in parent.get_children():
		if str(child.name).begins_with(prefix):
			n += 1
	return n


func _check_end_panel_v5() -> void:
	var ally_alive: RefCounted = _c("a1", "ally", "mdps", 80, 100, 20, 50)
	var ally_fled: RefCounted = _c("a2", "ally", "support", 40, 100, 15, 40)
	var ally_dead: RefCounted = _c("a3", "ally", "tank", 0, 100, 5, 30)
	ally_alive.set("portrait_path", "res://assets/portraits/pretre_vampire.png")
	ally_fled.set("portrait_path", "res://assets/portraits/pretre_vampire.png")
	ally_dead.set("portrait_path", "res://assets/portraits/pretre_vampire.png")
	ally_fled.set("fled", true)

	var enemy_dead: RefCounted = _c("e1", "enemy", "tank", 0, 80, 8, 40)
	var enemy_fled: RefCounted = _c("e2", "enemy", "mdps", 25, 80, 12, 35)
	var enemy_ok: RefCounted = _c("e3", "enemy", "rdps", 50, 80, 18, 20)
	enemy_dead.set("portrait_path", "res://assets/cards/combat_fee.png")
	enemy_fled.set("portrait_path", "res://assets/cards/combat_caillou.png")
	enemy_ok.set("portrait_path", "res://assets/cards/combat_fee_hibou.png")
	enemy_fled.set("fled", true)

	## Résultat synthétique (moteur non requis) pour contrôler morts / fuites / barres.
	var result: Dictionary = {
		"rounds_played": 4,
		"end_reason": "allies_won",
		"rounds": [],
		"fled": ["a2", "e2"],
		"dead": ["a3", "e1"],
		"survivors": {"ally": ["a1"], "enemy": ["e3"]},
		"combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 55, "max_hp": 100, "fled": false, "alive": true, "stamina": 60, "max_stamina": 100, "stamina_spent": 20},
			{"id": "a2", "name": "a2", "team": "ally", "classe": "support", "hp": 40, "max_hp": 100, "fled": true, "alive": true, "stamina": 50, "max_stamina": 100, "stamina_spent": 20},
			{"id": "a3", "name": "a3", "team": "ally", "classe": "tank", "hp": 0, "max_hp": 100, "fled": false, "alive": false, "stamina": 40, "max_stamina": 100, "stamina_spent": 20},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 0, "max_hp": 80, "fled": false, "alive": false},
			{"id": "e2", "name": "e2", "team": "enemy", "classe": "mdps", "hp": 25, "max_hp": 80, "fled": true, "alive": true},
			{"id": "e3", "name": "e3", "team": "enemy", "classe": "rdps", "hp": 50, "max_hp": 80, "fled": false, "alive": true},
		],
		"initial_combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 80, "max_hp": 100, "portrait_path": "res://assets/portraits/pretre_vampire.png"},
			{"id": "a2", "name": "a2", "team": "ally", "classe": "support", "hp": 40, "max_hp": 100, "portrait_path": "res://assets/portraits/pretre_vampire.png"},
			{"id": "a3", "name": "a3", "team": "ally", "classe": "tank", "hp": 60, "max_hp": 100, "portrait_path": "res://assets/portraits/pretre_vampire.png"},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 80, "max_hp": 80, "portrait_path": "res://assets/cards/combat_fee.png"},
			{"id": "e2", "name": "e2", "team": "enemy", "classe": "mdps", "hp": 80, "max_hp": 80, "portrait_path": "res://assets/cards/combat_caillou.png"},
			{"id": "e3", "name": "e3", "team": "enemy", "classe": "rdps", "hp": 80, "max_hp": 80, "portrait_path": "res://assets/cards/combat_fee_hibou.png"},
		],
	}

	var overlay: Control = _make_overlay()
	var closed_state: Dictionary = {"fired": false}
	overlay.connect("closed", func(): closed_state["fired"] = true)
	overlay.call("start_combat", result)
	overlay.set("_cancel_auto", true)
	await _wait_frames(2)
	overlay.call("skip_to_end")
	await _wait_frames(2)

	var banner: String = str(overlay.call("get_banner_text"))
	var title_lbl: CanvasItem = overlay.find_child("BannerLabel", true, false) as CanvasItem
	var end_banner: CanvasItem = overlay.find_child("EndBanner", true, false) as CanvasItem
	if banner != "" and end_banner != null and end_banner.visible:
		_ok("écran de fin visible")
	else:
		_fail("écran de fin visible (banner='%s')" % banner)
	if title_lbl == null or not title_lbl.visible:
		_ok("titre central non affiché")
	else:
		_fail("titre central encore affiché")
	if overlay.find_child("AllySideLabel", true, false) == null and overlay.find_child("EnemySideLabel", true, false) == null:
		_ok("aucune étiquette ENNEMIS / VOTRE GROUPE")
	else:
		_fail("étiquettes de camp encore présentes")

	var ally_row: Node = overlay.find_child("AllySlots", true, false)
	var enemy_row: Node = overlay.find_child("EnemySlots", true, false)
	if ally_row != null and ally_row.get_child_count() == 3:
		_ok("3 portraits alliés (pas de cases vides)")
	else:
		_fail("3 portraits alliés (count=%s)" % (ally_row.get_child_count() if ally_row else "null"))
	if enemy_row != null and enemy_row.get_child_count() == 3:
		_ok("3 portraits ennemis (pas de cases vides)")
	else:
		_fail("3 portraits ennemis (count=%s)" % (enemy_row.get_child_count() if enemy_row else "null"))

	var empty_allies: int = _count_named(ally_row, "AllyEmpty")
	var empty_enemies: int = _count_named(enemy_row, "EnemyEmpty")
	if empty_allies == 0:
		_ok("aucune case vide alliée")
	else:
		_fail("aucune case vide alliée (got %d)" % empty_allies)
	if empty_enemies == 0:
		_ok("aucune case vide ennemie")
	else:
		_fail("aucune case vide ennemie (got %d)" % empty_enemies)

	var a2: Node = overlay.find_child("AllySlot1", true, false)
	var a3: Node = overlay.find_child("AllySlot2", true, false)
	var e1: Node = overlay.find_child("EnemySlot0", true, false)
	var e2: Node = overlay.find_child("EnemySlot1", true, false)
	var flee_a2: Node = a2.find_child("FleeLogo", true, false) if a2 else null
	var death_a3: Node = a3.find_child("DeathLogo", true, false) if a3 else null
	var death_e1: Node = e1.find_child("DeathLogo", true, false) if e1 else null
	var flee_e2: Node = e2.find_child("FleeLogo", true, false) if e2 else null
	if flee_a2 != null and flee_a2.visible:
		_ok("logo fuite allié")
	else:
		_fail("logo fuite allié")
	if death_a3 != null and death_a3.visible:
		_ok("logo mort allié")
	else:
		_fail("logo mort allié")
	if death_e1 != null and death_e1.visible:
		_ok("logo mort ennemi")
	else:
		_fail("logo mort ennemi")
	if flee_e2 != null and flee_e2.visible:
		_ok("logo fuite ennemi")
	else:
		_fail("logo fuite ennemi")

	var a1: Node = overlay.find_child("AllySlot0", true, false)
	if a1 != null and a1.find_child("HpBar", true, false) != null and a1.find_child("StaminaBar", true, false) != null:
		_ok("barres PV + endurance allié")
	else:
		_fail("barres PV + endurance allié")
	if e1 != null and e1.find_child("HpBar", true, false) != null and e1.find_child("StaminaSpacer", true, false) != null:
		_ok("barre PV ennemi + spacer endurance")
	else:
		_fail("barre PV ennemi + spacer endurance")

	## Sans rewards → aucune pastille.
	var reward_nodes: Array = []
	_collect_rewards(overlay.find_child("EndBanner", true, false), reward_nodes)
	if reward_nodes.is_empty():
		_ok("aucune pastille sans rewards")
	else:
		_fail("aucune pastille sans rewards (got %d)" % reward_nodes.size())

	## Avec rewards → ordre or / gemmes / artefacts / items.
	overlay.queue_free()
	await _wait_frames(2)

	result["rewards"] = {
		"a1": {"items": 1, "or": 60, "gemmes": 1, "artefacts": 0},
		"a3": {"artefacts": 1, "or": 25},
	}
	result["global_rewards"] = {"or": 10, "gemmes": 0, "items": 2}

	overlay = _make_overlay()
	closed_state = {"fired": false}
	overlay.connect("closed", func(): closed_state["fired"] = true)
	overlay.call("start_combat", result)
	overlay.set("_cancel_auto", true)
	await _wait_frames(2)
	overlay.call("skip_to_end")
	await _wait_frames(2)

	var rewards_a1: Node = null
	a1 = overlay.find_child("AllySlot0", true, false)
	if a1 != null:
		rewards_a1 = a1.find_child("RewardsStack", true, false)
		if rewards_a1 == null:
			rewards_a1 = a1.find_child("Rewards", true, false)
	var order_ok: bool = false
	if rewards_a1 != null and rewards_a1.get_child_count() == 3:
		var n0: String = str(rewards_a1.get_child(0).name)
		var n1: String = str(rewards_a1.get_child(1).name)
		var n2: String = str(rewards_a1.get_child(2).name)
		order_ok = n0 == "Reward_or" and n1 == "Reward_gemmes" and n2 == "Reward_items"
	if order_ok:
		_ok("pastilles empilées or/gemmes/items")
	else:
		_fail("pastilles empilées or/gemmes/items")

	var reward_or: Node = overlay.find_child("Reward_or", true, false)
	var icon_first: bool = false
	if reward_or != null and reward_or.get_child_count() >= 2:
		var c0: Node = reward_or.get_child(0)
		var c1: Node = reward_or.get_child(1)
		var amount_txt: String = ""
		if c1 is Label:
			amount_txt = (c1 as Label).text
		icon_first = str(c0.name) == "Icon" and amount_txt.begins_with("+")
	if icon_first:
		_ok("récompense : icône puis +nombre")
	else:
		_fail("récompense : icône puis +nombre")

	var frame_a1: PanelContainer = a1.find_child("PortraitFrame", true, false) as PanelContainer if a1 else null
	var frame_e3: Node = overlay.find_child("EnemySlot2", true, false)
	var enemy_frame: PanelContainer = frame_e3.find_child("PortraitFrame", true, false) as PanelContainer if frame_e3 else null
	if frame_a1 != null:
		var ally_col: Color = frame_a1.get_meta("frame_color", Color.BLACK) as Color
		## a1 sans fiche : Neutre #4a8ec4
		if _color_near(ally_col, Color(0.29, 0.557, 0.769, 1)):
			_ok("cadre allié neutre (croyance absente)")
		else:
			_fail("cadre allié neutre (got %s)" % ally_col)
	else:
		_fail("PortraitFrame allié absent")
	if enemy_frame != null:
		var enemy_col: Color = enemy_frame.get_meta("frame_color", Color.BLACK) as Color
		if _color_near(enemy_col, Color(0.816, 0.314, 0.235, 1)):
			_ok("cadre ennemi rouge par défaut")
		else:
			_fail("cadre ennemi rouge (got %s)" % enemy_col)
	else:
		_fail("PortraitFrame ennemi absent")

	var hp_bar: Node = a1.find_child("HpBar", true, false) if a1 else null
	var lost_fill: CanvasItem = hp_bar.find_child("LostFill", true, false) as CanvasItem if hp_bar else null
	if lost_fill != null and absf(lost_fill.modulate.a - 0.20) < 0.02:
		_ok("delta PV perdu à 20 % d'opacité")
	else:
		_fail("delta PV perdu à 20 % (a=%s)" % (lost_fill.modulate.a if lost_fill else "null"))

	var global_row: Node = overlay.find_child("GlobalRewards", true, false)
	if (
		global_row != null
		and global_row.visible
		and global_row.get_child_count() == 2
		and str(global_row.get_child(0).name) == "Reward_or"
		and str(global_row.get_child(1).name) == "Reward_items"
	):
		_ok("récompenses globales or + items")
	else:
		_fail("récompenses globales or + items")

	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(3)
		if bool(closed_state.get("fired", false)) and not is_instance_valid(overlay):
			_ok("Continuer → closed + libération")
		else:
			_fail(
				"Continuer (closed=%s valid=%s)"
				% [closed_state.get("fired"), is_instance_valid(overlay)]
			)
	else:
		_fail("bouton Continuer absent")
		if is_instance_valid(overlay):
			overlay.queue_free()
	await _wait_frames(1)

	## Variantes de fin : écran visible, titre non affiché, Continuer présent.
	await _check_end_variant("enemies_won", 2)
	await _check_end_variant("max_rounds", 6)
	await _check_end_variant("no_one_left", 3)
	await _check_loyalty_frames()


func _check_end_variant(reason: String, rounds_played: int) -> void:
	var result: Dictionary = {
		"rounds_played": rounds_played,
		"end_reason": reason,
		"rounds": [],
		"combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 10, "max_hp": 100, "fled": false, "alive": true},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 10, "max_hp": 80, "fled": false, "alive": true},
		],
		"initial_combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 100, "max_hp": 100, "portrait_path": ""},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 80, "max_hp": 80, "portrait_path": ""},
		],
	}
	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	overlay.set("_cancel_auto", true)
	await _wait_frames(1)
	overlay.call("skip_to_end")
	await _wait_frames(1)
	var end_banner: CanvasItem = overlay.find_child("EndBanner", true, false) as CanvasItem
	var title_lbl: CanvasItem = overlay.find_child("BannerLabel", true, false) as CanvasItem
	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if end_banner != null and end_banner.visible and (title_lbl == null or not title_lbl.visible) and btn != null:
		_ok("fin %s : écran v5g sans titre" % reason)
	else:
		_fail("fin %s : écran v5g" % reason)
	overlay.queue_free()
	await _wait_frames(1)


func _check_loyalty_frames() -> void:
	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"rounds": [],
		"combatants": [
			{"id": "hi", "name": "hi", "team": "ally", "classe": "mdps", "hp": 10, "max_hp": 100, "fled": false, "alive": true, "croyance": 90},
			{"id": "aff", "name": "aff", "team": "ally", "classe": "support", "hp": 10, "max_hp": 100, "fled": false, "alive": true, "affilie": true},
			{"id": "boss", "name": "boss", "team": "enemy", "classe": "tank", "hp": 0, "max_hp": 80, "fled": false, "alive": false},
			{"id": "minion", "name": "minion", "team": "enemy", "classe": "mdps", "hp": 0, "max_hp": 40, "fled": false, "alive": false, "important": false},
		],
		"initial_combatants": [
			{"id": "hi", "name": "hi", "team": "ally", "classe": "mdps", "hp": 100, "max_hp": 100, "portrait_path": "", "croyance": 90},
			{"id": "aff", "name": "aff", "team": "ally", "classe": "support", "hp": 100, "max_hp": 100, "portrait_path": "", "affilie": true},
			{"id": "boss", "name": "boss", "team": "enemy", "classe": "tank", "hp": 80, "max_hp": 80, "portrait_path": ""},
			{"id": "minion", "name": "minion", "team": "enemy", "classe": "mdps", "hp": 40, "max_hp": 40, "portrait_path": "", "important": false},
		],
	}
	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	overlay.set("_cancel_auto", true)
	await _wait_frames(1)
	overlay.call("skip_to_end")
	await _wait_frames(1)
	var hi: Node = overlay.find_child("AllySlot0", true, false)
	var aff: Node = overlay.find_child("AllySlot1", true, false)
	var boss: Node = overlay.find_child("EnemySlot0", true, false)
	var minion: Node = overlay.find_child("EnemySlot1", true, false)
	_assert_frame_color(hi, Color(0.788, 0.635, 0.153, 1), "cadre allié Haut doré")
	_assert_frame_color(aff, Color(0.65, 0.38, 0.85, 1), "cadre affilié temporaire mauve")
	_assert_frame_color(boss, Color(0.816, 0.314, 0.235, 1), "cadre ennemi important rouge")
	_assert_frame_color(minion, Color(0.478, 0.490, 0.522, 1), "cadre ennemi non important gris")
	overlay.queue_free()
	await _wait_frames(1)


func _assert_frame_color(slot: Node, expect: Color, label: String) -> void:
	var frame: PanelContainer = slot.find_child("PortraitFrame", true, false) as PanelContainer if slot else null
	if frame == null:
		_fail("%s (cadre absent)" % label)
		return
	var got: Color = frame.get_meta("frame_color", Color.BLACK) as Color
	if _color_near(got, expect):
		_ok(label)
	else:
		_fail("%s (got %s)" % [label, got])


func _color_near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.02 and absf(a.g - b.g) < 0.02 and absf(a.b - b.b) < 0.02


func _collect_rewards(node: Node, out: Array) -> void:
	if node == null:
		return
	if str(node.name).begins_with("Reward_"):
		out.append(node)
	for child in node.get_children():
		_collect_rewards(child, out)
