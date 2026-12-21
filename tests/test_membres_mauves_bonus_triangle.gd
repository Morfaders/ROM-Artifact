extends SceneTree

## Membres mauve (affiliés temporaires) : pas d'action bonus, triangle masqué.
## Sauvegarde isolée : n'écrit jamais dans user://save.json.

const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const CardDataScript := preload("res://scripts/cards/card_data.gd")
const CombatantScript := preload("res://scripts/combat/combatant.gd")
const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")

const TEST_SAVE := "user://test_membres_mauves_bonus_triangle_save.json"
const REAL_SAVE := "user://save.json"
const AFFILIATE_BORDER := Color(0.65, 0.38, 0.85, 1.0)
const OCCUPIED_BORDER := Color(0.5, 0.52, 0.55, 1)
const REFUSAL_CONTROL := "Member is not controlled by the player"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame

	_gs = root.get_node_or_null("/root/GameState")
	if _gs == null:
		_fail("GameState autoload")
		_finish()
		return
	_ok("GameState autoload")

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)

	if str(_gs.get("save_path")) == REAL_SAVE:
		_fail("save_path de test distinct de user://save.json")
		_finish()
		return
	_ok("save_path de test distinct de user://save.json")

	_check_recruit_marks_affiliates()
	_check_control_helpers()
	_check_bonus_cards_refused_on_affiliates()
	await _check_portrait_slot_visuals()
	await _check_leave_affiliate_restores_control()
	await _check_combat_overlay_triangles()
	_check_save_load_affilie()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)


func _finish() -> void:
	_cleanup()
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _descend_to_stairway() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)


func _hero_by_id(hero_id: String) -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return null
	for hero_entry in group.heroes:
		if hero_entry != null and str(hero_entry.id) == hero_id:
			return hero_entry
	return null


func _hero_index(hero_id: String) -> int:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return -1
	for i in range(group.heroes.size()):
		var hero: Variant = group.heroes[i]
		if hero != null and str(hero.id) == hero_id:
			return i
	return -1


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate() as Control
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return _main


func _wait_frames(n: int) -> void:
	for _i in range(mini(n, 30)):
		await process_frame


func _slot_for_id(hero_id: String) -> Node:
	if _main == null:
		return null
	var row: HBoxContainer = _main.get_node_or_null("%PortraitRow") as HBoxContainer
	if row == null:
		return null
	for child in row.get_children():
		var hero: Variant = child.get("hero")
		if hero != null and str(hero.id) == hero_id:
			return child
	return null


func _slot_triangle(slot: Node) -> TextureRect:
	if slot == null:
		return null
	return slot.get_node_or_null("BonusReadyTriangle") as TextureRect


func _slot_border(slot: Node) -> Color:
	if slot == null:
		return Color.BLACK
	var frame: Control = slot.get_node_or_null("%CaseFrame") as Control
	if frame == null:
		frame = slot.find_child("CaseFrame", true, false) as Control
	if frame == null:
		return Color.BLACK
	var style: StyleBox = frame.get_theme_stylebox("panel")
	if style is StyleBoxFlat:
		return (style as StyleBoxFlat).border_color
	return Color.BLACK


func _colors_close(a: Color, b: Color) -> bool:
	return a.is_equal_approx(b)


func _make_untargeted_bonus() -> Variant:
	for card in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if card != null and str(card.id) == "B00010":
			return card
	var fallback: Variant = CardDataScript.new(
		"B00010",
		"Ask about the mission",
		CardDataScript.CardType.BONUS,
		"Ask about the mission.",
		"",
		0,
		"stairway_ask_mission",
		"Activate",
		CardDataScript.Category.MYSTERE
	)
	fallback.needs_target = false
	return fallback


func _check_recruit_marks_affiliates() -> void:
	_gs.call("restart_campaign")
	var factory_monk: Variant = _gs.call("make_monk_hero")
	var factory_nat: Variant = _gs.call("make_doublure_hero")
	if (
		factory_monk != null
		and factory_nat != null
		and not bool(factory_monk.affilie)
		and not bool(factory_nat.affilie)
	):
		_ok("make_monk_hero / make_doublure_hero : affilie false par défaut")
	else:
		_fail("fabriques alliés : affilie doit rester false hors recrutement")

	_gs.call("set_step", _gs.Step.STAIRWAY)
	var player: Variant = _hero_by_id("player_group")
	var monk: Variant = _hero_by_id("monk")
	var nat: Variant = _hero_by_id("doublure")
	var ok: bool = (
		player != null
		and monk != null
		and nat != null
		and not bool(player.affilie)
		and bool(monk.affilie)
		and bool(nat.affilie)
	)
	if ok:
		_ok("descente Escalier : monk et Nat affilie=true, héros principal affilie=false")
	else:
		_fail(
			"recrutement mauve (player=%s monk=%s nat=%s)"
			% [
				str(player.affilie) if player != null else "null",
				str(monk.affilie) if monk != null else "null",
				str(nat.affilie) if nat != null else "null",
			]
		)


func _check_control_helpers() -> void:
	_descend_to_stairway()
	var player: Variant = _hero_by_id("player_group")
	var monk: Variant = _hero_by_id("monk")
	var nat: Variant = _hero_by_id("doublure")
	var ok: bool = (
		player != null
		and monk != null
		and nat != null
		and not bool(_gs.call("is_hero_temporary_affiliate", player))
		and bool(_gs.call("is_hero_player_controlled", player))
		and bool(_gs.call("is_hero_bonus_ready", player))
		and bool(_gs.call("is_hero_temporary_affiliate", monk))
		and not bool(_gs.call("is_hero_player_controlled", monk))
		and not bool(_gs.call("is_hero_bonus_ready", monk))
		and bool(_gs.call("is_hero_temporary_affiliate", nat))
		and not bool(_gs.call("is_hero_player_controlled", nat))
		and not bool(_gs.call("is_hero_bonus_ready", nat))
		and not bool(_gs.call("is_hero_temporary_affiliate", null))
		and not bool(_gs.call("is_hero_player_controlled", null))
	)
	if ok:
		_ok("helpers contrôle / bonus : principal prêt, monk et Nat hors contrôle")
	else:
		_fail("helpers is_hero_temporary_affiliate / is_hero_player_controlled / is_hero_bonus_ready")


func _check_bonus_cards_refused_on_affiliates() -> void:
	_descend_to_stairway()
	_gs.call("mark_combat_ended_at_current_location")
	var monk_i: int = _hero_index("monk")
	var nat_i: int = _hero_index("doublure")
	var player_i: int = _hero_index("player_group")
	var monk: Variant = _hero_by_id("monk")
	var nat: Variant = _hero_by_id("doublure")
	var player: Variant = _hero_by_id("player_group")
	if monk_i < 0 or nat_i < 0 or player_i < 0 or monk == null or nat == null or player == null:
		_fail("index héros pour cartes BONUS")
		return

	var repas: Variant = ChurchDeck.make_repas()
	var gourde: Variant = ChurchDeck.make_gourde()
	var gate_repas_monk: Dictionary = _gs.call("can_activate_card", repas, -1, [monk_i]) as Dictionary
	var act_repas_monk: Dictionary = _gs.call("activate_card", repas, -1, [monk_i]) as Dictionary
	var gate_gourde_nat: Dictionary = _gs.call("can_activate_card", gourde, -1, [nat_i]) as Dictionary
	var act_gourde_nat: Dictionary = _gs.call("activate_card", gourde, -1, [nat_i]) as Dictionary
	var refused_targets: bool = (
		not bool(gate_repas_monk.get("ok", true))
		and str(gate_repas_monk.get("reason", "")) == REFUSAL_CONTROL
		and not bool(act_repas_monk.get("ok", true))
		and str(act_repas_monk.get("message", "")) == REFUSAL_CONTROL
		and not bool(gate_gourde_nat.get("ok", true))
		and str(gate_gourde_nat.get("reason", "")) == REFUSAL_CONTROL
		and not bool(act_gourde_nat.get("ok", true))
		and str(act_gourde_nat.get("message", "")) == REFUSAL_CONTROL
		and not bool(monk.bonus_action_used_this_turn)
		and not bool(nat.bonus_action_used_this_turn)
	)
	if refused_targets:
		_ok("Repas/Gourde refusés sur monk et Nat mauve, sans consommer leur bonus")
	else:
		_fail(
			"refus BONUS ciblé (repas=%s/%s gourde=%s/%s used_m=%s used_n=%s)"
			% [
				str(gate_repas_monk.get("reason", "")),
				str(act_repas_monk.get("message", "")),
				str(gate_gourde_nat.get("reason", "")),
				str(act_gourde_nat.get("message", "")),
				str(monk.bonus_action_used_this_turn),
				str(nat.bonus_action_used_this_turn),
			]
		)

	var act_player: Dictionary = _gs.call("activate_card", repas, -1, [player_i]) as Dictionary
	if bool(act_player.get("ok", false)) and bool(player.bonus_action_used_this_turn):
		_ok("héros principal : action bonus utilisable")
	else:
		_fail("héros principal bonus (ok=%s used=%s)" % [str(act_player.get("ok")), str(player.bonus_action_used_this_turn)])

	var untargeted: Variant = _make_untargeted_bonus()
	var gate_free: Dictionary = _gs.call("can_activate_card", untargeted, -1, []) as Dictionary
	var act_free: Dictionary = _gs.call("activate_card", untargeted, -1, []) as Dictionary
	var no_fallback: bool = (
		not bool(gate_free.get("ok", true))
		and not bool(act_free.get("ok", true))
		and not bool(monk.bonus_action_used_this_turn)
		and not bool(nat.bonus_action_used_this_turn)
	)
	if no_fallback:
		_ok("BONUS sans cible : pas de repli sur un membre mauve")
	else:
		_fail(
			"repli BONUS sans cible (gate=%s act=%s used_m=%s used_n=%s)"
			% [
				str(gate_free.get("reason", "")),
				str(act_free.get("message", "")),
				str(monk.bonus_action_used_this_turn),
				str(nat.bonus_action_used_this_turn),
			]
		)


func _check_portrait_slot_visuals() -> void:
	_descend_to_stairway()
	var main: Control = _ensure_main()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await _wait_frames(8)

	var player_slot: Node = _slot_for_id("player_group")
	var monk_slot: Node = _slot_for_id("monk")
	var nat_slot: Node = _slot_for_id("doublure")
	if player_slot == null or monk_slot == null or nat_slot == null:
		_fail("PortraitRow : slots player / monk / Nat")
		return

	var player_tri: TextureRect = _slot_triangle(player_slot)
	var monk_tri: TextureRect = _slot_triangle(monk_slot)
	var nat_tri: TextureRect = _slot_triangle(nat_slot)
	var player_ok: bool = (
		player_tri != null
		and player_tri.visible
		and str(player_slot.get("bonus_state")) == "ready"
		and _colors_close(_slot_border(player_slot), OCCUPIED_BORDER)
	)
	if player_ok:
		_ok("PortraitSlot principal : triangle ready, bordure normale")
	else:
		_fail(
			"PortraitSlot principal (vis=%s state=%s border=%s)"
			% [
				str(player_tri.visible) if player_tri != null else "null",
				str(player_slot.get("bonus_state")),
				str(_slot_border(player_slot)),
			]
		)

	var mauve_ok: bool = true
	for pair in [[monk_slot, monk_tri, "monk"], [nat_slot, nat_tri, "doublure"]]:
		var slot: Node = pair[0] as Node
		var tri: TextureRect = pair[1] as TextureRect
		var hid: String = str(pair[2])
		var hidden: bool = (
			tri != null
			and not tri.visible
			and str(slot.get("bonus_state")) == ""
			and _colors_close(_slot_border(slot), AFFILIATE_BORDER)
		)
		if not hidden:
			mauve_ok = false
			_fail(
				"PortraitSlot %s mauve (vis=%s state=%s border=%s)"
				% [
					hid,
					str(tri.visible) if tri != null else "null",
					str(slot.get("bonus_state")),
					str(_slot_border(slot)),
				]
			)
	if mauve_ok:
		_ok("PortraitSlot monk / Nat : triangle masqué, bonus_state vide, bordure mauve")


func _check_leave_affiliate_restores_control() -> void:
	_descend_to_stairway()
	var main: Control = _ensure_main()
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await _wait_frames(4)

	var monk: Variant = _hero_by_id("monk")
	if monk == null:
		_fail("monk introuvable pour sortie d'état mauve")
		return
	monk.affilie = false
	var monk_slot: Node = _slot_for_id("monk")
	if monk_slot != null and monk_slot.has_method("refresh_bonus_triangle"):
		monk_slot.call("refresh_bonus_triangle")
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await _wait_frames(2)
	monk_slot = _slot_for_id("monk")
	var tri: TextureRect = _slot_triangle(monk_slot)
	var monk_i: int = _hero_index("monk")
	_gs.call("mark_combat_ended_at_current_location")
	var gate: Dictionary = _gs.call("can_activate_card", ChurchDeck.make_repas(), -1, [monk_i]) as Dictionary
	var restored: bool = (
		monk_slot != null
		and tri != null
		and tri.visible
		and str(monk_slot.get("bonus_state")) == "ready"
		and _colors_close(_slot_border(monk_slot), OCCUPIED_BORDER)
		and bool(_gs.call("is_hero_player_controlled", monk))
		and bool(_gs.call("is_hero_bonus_ready", monk))
		and bool(gate.get("ok", false))
	)
	if restored:
		_ok("sortie d'état mauve : bordure, triangle ready, éligibilité bonus")
	else:
		_fail(
			"restauration mauve (vis=%s state=%s border=%s gate=%s)"
			% [
				str(tri.visible) if tri != null else "null",
				str(monk_slot.get("bonus_state")) if monk_slot != null else "null",
				str(_slot_border(monk_slot)),
				str(gate.get("reason", gate.get("ok"))),
			]
		)


func _assert_affiliate_triangle_hidden(overlay: Control, hero_id: String, label: String) -> bool:
	var slot: Node = _slot_for_id(hero_id)
	var tri: TextureRect = _slot_triangle(slot)
	var state: String = str(overlay.call("get_turn_badge_state", hero_id))
	var ok: bool = (
		slot != null
		and tri != null
		and not tri.visible
		and str(slot.get("bonus_state")) == ""
		and (state == "hidden" or state == "")
	)
	if ok:
		_ok(label)
	else:
		_fail(
			"%s (state=%s vis=%s bonus=%s)"
			% [
				label,
				state,
				str(tri.visible) if tri != null else "null",
				str(slot.get("bonus_state")) if slot != null else "null",
			]
		)
	return ok


func _step_to_round_start(overlay: Control, round_n: int) -> bool:
	for _i in range(80):
		var flat: Array = overlay.get("_flat_actions") as Array
		var idx: int = int(overlay.get("current_action_index"))
		if idx >= flat.size():
			return false
		var entry: Dictionary = flat[idx] as Dictionary
		var action: Dictionary = entry.get("action", {}) as Dictionary
		if str(action.get("kind")) == "_round_start" and int(action.get("round", 0)) == round_n:
			overlay.call("step_once")
			return true
		overlay.call("step_once")
	return false


func _check_combat_overlay_triangles() -> void:
	_descend_to_stairway()
	var main: Control = _ensure_main()
	if main.get("skip_combat_animation") != null:
		main.set("skip_combat_animation", false)
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await _wait_frames(6)

	var group: Variant = _gs.call("get_active_group")
	if group == null:
		_fail("groupe actif pour combat")
		return
	var combatants: Array = []
	for hero_entry in group.heroes:
		combatants.append(CombatantScript.from_hero(hero_entry, CombatantScript.TEAM_ALLY))
	var enemy: RefCounted = CombatantScript.create(
		"enemy_mauve", "Enemy", CombatantScript.TEAM_ENEMY, "mdps", 400, 400, 1.0, 10.0
	)
	enemy.call("set_combat_stats", 1.0, 0.0, 0.0, 0.0, 0.0)
	combatants.append(enemy)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var result: Dictionary = CombatEngineScript.run_combat(combatants, rng)
	if not main.has_method("show_combat_overlay"):
		_fail("main.show_combat_overlay")
		return
	var overlay: Control = main.call("show_combat_overlay", result) as Control
	if overlay == null:
		_fail("overlay combat ouvert")
		return
	overlay.set("playback_speed", 1000.0)
	overlay.set("_cancel_auto", true)
	await _wait_frames(4)

	if not _step_to_round_start(overlay, 1):
		_fail("round 1 start introuvable")
		return

	var player_state: String = str(overlay.call("get_turn_badge_state", "player_group"))
	var player_slot: Node = _slot_for_id("player_group")
	var player_tri: TextureRect = _slot_triangle(player_slot)
	if (
		player_state == "ready"
		and player_slot != null
		and player_tri != null
		and player_tri.visible
		and str(player_slot.get("bonus_state")) == "ready"
	):
		_ok("combat round 1 : triangle héros principal ready")
	else:
		_fail(
			"combat round 1 principal (state=%s vis=%s bonus=%s)"
			% [
				player_state,
				str(player_tri.visible) if player_tri != null else "null",
				str(player_slot.get("bonus_state")) if player_slot != null else "null",
			]
		)

	_assert_affiliate_triangle_hidden(overlay, "monk", "combat round 1 : triangle monk masqué")
	_assert_affiliate_triangle_hidden(overlay, "doublure", "combat round 1 : triangle Nat masqué")

	var saw_player_used := false
	var saw_monk_act := false
	var saw_nat_act := false
	for _s in range(80):
		var flat: Array = overlay.get("_flat_actions") as Array
		var idx: int = int(overlay.get("current_action_index"))
		if idx >= flat.size():
			break
		var entry: Dictionary = flat[idx] as Dictionary
		var action: Dictionary = entry.get("action", {}) as Dictionary
		overlay.call("step_once")
		var actor: String = str(action.get("actor", ""))
		if actor == "player_group" and str(overlay.call("get_turn_badge_state", "player_group")) == "used":
			saw_player_used = true
		if actor == "monk":
			saw_monk_act = true
			_assert_affiliate_triangle_hidden(overlay, "monk", "après action monk : triangle toujours masqué")
		if actor == "doublure":
			saw_nat_act = true
			_assert_affiliate_triangle_hidden(overlay, "doublure", "après action Nat : triangle toujours masqué")
		if saw_player_used and saw_monk_act and saw_nat_act:
			break

	if saw_player_used:
		var pslot: Node = _slot_for_id("player_group")
		var ptri: TextureRect = _slot_triangle(pslot)
		if pslot != null and ptri != null and ptri.visible and str(pslot.get("bonus_state")) == "used":
			_ok("après attaque : triangle héros principal used")
		else:
			_fail("triangle principal après attaque")
	else:
		_fail("héros principal n'a pas joué (triangle used)")
	if not saw_monk_act:
		_fail("monk n'a pas agi pendant le round")
	if not saw_nat_act:
		_fail("Nat n'a pas agi pendant le round")

	if overlay.has_method("skip_to_end"):
		overlay.call("skip_to_end")
	await _wait_frames(2)
	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if btn != null:
		btn.emit_signal("pressed")
	elif overlay.has_signal("closed"):
		overlay.emit_signal("closed")
		overlay.queue_free()
	await _wait_frames(4)

	var after_player: Node = _slot_for_id("player_group")
	var after_ptri: TextureRect = _slot_triangle(after_player)
	if after_player != null and after_ptri != null and after_ptri.visible:
		_ok("après combat : triangle héros principal restauré")
	else:
		_fail("triangle principal après fermeture combat")
	var after_monk: Node = _slot_for_id("monk")
	var after_nat: Node = _slot_for_id("doublure")
	var after_mtri: TextureRect = _slot_triangle(after_monk)
	var after_ntri: TextureRect = _slot_triangle(after_nat)
	var closed_ok: bool = (
		after_monk != null
		and after_nat != null
		and after_mtri != null
		and after_ntri != null
		and not after_mtri.visible
		and not after_ntri.visible
		and str(after_monk.get("bonus_state")) == ""
		and str(after_nat.get("bonus_state")) == ""
	)
	if closed_ok:
		_ok("après fermeture combat : triangles monk / Nat toujours masqués")
	else:
		_fail("triangles mauve après fermeture combat")


func _strip_affilie_from_save() -> bool:
	if not FileAccess.file_exists(TEST_SAVE):
		return false
	var file := FileAccess.open(TEST_SAVE, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = parsed as Dictionary
	var groups: Variant = data.get("player_groups", [])
	if not (groups is Array):
		return false
	for group_v in groups as Array:
		if typeof(group_v) != TYPE_DICTIONARY:
			continue
		var heroes: Variant = (group_v as Dictionary).get("heroes", [])
		if not (heroes is Array):
			continue
		for hero_v in heroes as Array:
			if typeof(hero_v) == TYPE_DICTIONARY:
				(hero_v as Dictionary).erase("affilie")
	var out := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if out == null:
		return false
	out.store_string(JSON.stringify(data))
	return true


func _check_save_load_affilie() -> void:
	_descend_to_stairway()
	_gs.call("save_campaign")
	var file := FileAccess.open(TEST_SAVE, FileAccess.READ)
	if file == null:
		_fail("lecture save affilie")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	var saved_ok := false
	if typeof(parsed) == TYPE_DICTIONARY:
		var groups: Array = (parsed as Dictionary).get("player_groups", []) as Array
		if groups.size() > 0:
			var heroes: Array = (groups[0] as Dictionary).get("heroes", []) as Array
			var by_id: Dictionary = {}
			for hero_v in heroes:
				if typeof(hero_v) == TYPE_DICTIONARY:
					by_id[str((hero_v as Dictionary).get("id", ""))] = hero_v
			saved_ok = (
				by_id.has("player_group")
				and by_id.has("monk")
				and by_id.has("doublure")
				and not bool((by_id["player_group"] as Dictionary).get("affilie", true))
				and bool((by_id["monk"] as Dictionary).get("affilie", false))
				and bool((by_id["doublure"] as Dictionary).get("affilie", false))
			)
	if saved_ok:
		_ok("sauvegarde : affilie sérialisé")
	else:
		_fail("sauvegarde affilie absente ou incorrecte")

	var loaded: bool = bool(_gs.call("load_campaign"))
	var player: Variant = _hero_by_id("player_group")
	var monk: Variant = _hero_by_id("monk")
	var nat: Variant = _hero_by_id("doublure")
	if (
		loaded
		and player != null
		and monk != null
		and nat != null
		and not bool(player.affilie)
		and bool(monk.affilie)
		and bool(nat.affilie)
	):
		_ok("chargement : affilie restauré")
	else:
		_fail("chargement affilie")

	if not _strip_affilie_from_save():
		_fail("écriture sauvegarde legacy sans affilie")
		return
	var loaded_legacy: bool = bool(_gs.call("load_campaign"))
	player = _hero_by_id("player_group")
	monk = _hero_by_id("monk")
	nat = _hero_by_id("doublure")
	if (
		loaded_legacy
		and player != null
		and monk != null
		and nat != null
		and not bool(player.affilie)
		and not bool(monk.affilie)
		and not bool(nat.affilie)
	):
		_ok("sauvegarde legacy sans clé affilie : défaut false")
	else:
		_fail("legacy affilie défaut false")
