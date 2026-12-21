extends SceneTree

## Défaite combat / 0 PV : blessure grave, mort définitive, position inchangée.
## Sauvegarde isolée : n'écrit jamais dans user://save.json.

const CombatantScript := preload("res://scripts/combat/combatant.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const TEST_SAVE := "user://test_defaite_mort_heros.json"
const REAL_SAVE := "user://save.json"
const PRIMARY_KEYS: Array[String] = [
	"vitalite", "force", "dexterite", "intelligence", "magie", "charisme"
]

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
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

	_check_from_hero_null()
	_check_wound_with_living_ally()
	_check_solo_death()
	_check_defeat_keeps_position()
	_check_empty_group_combat()
	_check_stairway_victory_goes_to_water()
	_check_stairway_combat_flee_goes_to_water()
	_check_stairway_dilemma_flee_goes_to_water()

	_cleanup()
	_finish()


func _cleanup() -> void:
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


func _approx(a: float, b: float) -> bool:
	return absf(a - b) <= 0.05


func _group() -> Variant:
	return _gs.call("get_active_group")


func _hero_by_id(hero_id: String) -> Variant:
	var groups: Array = _gs.get("player_groups") as Array
	for entry in groups:
		if entry == null:
			continue
		for hero_entry in entry.heroes:
			if hero_entry != null and str(hero_entry.id) == hero_id:
				return hero_entry
	return null


func _blessure_count(hero: Variant) -> int:
	var n: int = 0
	if hero == null:
		return 0
	for entry in hero.get_permanent_traits():
		if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("id", "")) == "blessure_grave":
			n += 1
	return n


func _primaries(hero: Variant) -> Dictionary:
	var out := {}
	for key in PRIMARY_KEYS:
		out[key] = float((hero.stats as Dictionary).get(key, 0.0))
	return out


func _primaries_match_malus(before: Dictionary, after: Dictionary, stacks: int) -> bool:
	var mult: float = 1.0 - 0.05 * float(stacks)
	for key in PRIMARY_KEYS:
		if not _approx(float(after.get(key, 0.0)), float(before.get(key, 0.0)) * mult):
			return false
	return true


func _run_group_combat(card_id: String = "") -> Dictionary:
	var group: Variant = _group()
	return _gs.call("_run_card_combat", {"card_id": card_id, "group_id": str(group.id)}) as Dictionary


func _execute_group_combat(card_id: String) -> Dictionary:
	var group: Variant = _group()
	return _gs.call("_execute_card_combat", {"card_id": card_id, "group_id": str(group.id)}) as Dictionary


func _dilemma_card(card_id: String) -> Variant:
	for c in LocationDecks.make_stairway_dilemma_cards():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _open_stairway_dilemma() -> bool:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	_gs.set("stairway_wall_break_force", -1)
	return bool(_gs.call("has_pending_dilemma"))


func _buff_heroes_for_victory() -> void:
	var group: Variant = _group()
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = int(hero_entry.max_hp)
		if hero_entry.stats is Dictionary:
			hero_entry.stats["force"] = 400.0
			hero_entry.stats["initiative"] = 300.0
			hero_entry.stats["dexterite"] = 80.0


func _prep_heroes_for_flee() -> void:
	var group: Variant = _group()
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = 1
		if hero_entry.stats is Dictionary:
			hero_entry.stats["initiative"] = 400.0
			hero_entry.stats["dexterite"] = 90.0


func _party_fled(result: Dictionary) -> bool:
	var any_fled := false
	var any_active := false
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("team", "")) != "ally":
			continue
		if bool(snap.get("fled", false)):
			any_fled = true
		elif int(snap.get("hp", 0)) > 0 and bool(snap.get("alive", true)):
			any_active = true
	return any_fled and not any_active


func _check_from_hero_null() -> void:
	var c: Combatant = CombatantScript.from_hero(null, CombatantScript.TEAM_ALLY)
	if c != null and c.id == "" and c.team == CombatantScript.TEAM_ALLY:
		_ok("from_hero(null) ne crash pas")
	else:
		_fail("from_hero(null)")


func _check_wound_with_living_ally() -> void:
	_gs.call("restart_campaign")
	_gs.call("add_hero_to_group", 0, _gs.call("make_prince_hero"))
	var wounded: Variant = _hero_by_id("player_group")
	var ally: Variant = _hero_by_id("prince")
	if wounded == null or ally == null:
		_fail("prérequis blessure : vampire + prince")
		return
	var stats_before: Dictionary = _primaries(wounded)
	wounded.hp = 0
	ally.hp = maxi(1, int(ally.max_hp))

	var result: Dictionary = _run_group_combat("")
	wounded = _hero_by_id("player_group")
	ally = _hero_by_id("prince")
	var wounded_list: Array = result.get("wounded", []) as Array
	if (
		wounded != null
		and ally != null
		and int(wounded.hp) >= 1
		and _blessure_count(wounded) == 1
		and _primaries_match_malus(stats_before, _primaries(wounded), 1)
		and wounded_list.has("player_group")
		and (result.get("deaths", []) as Array).is_empty()
	):
		_ok("0 PV + allié vivant : survit hp>=1 + malus -5 %")
	else:
		_fail(
			"0 PV + allié vivant (hp=%s traits=%s wounded=%s deaths=%s)"
			% [
				wounded.hp if wounded != null else "absent",
				_blessure_count(wounded),
				str(wounded_list),
				str(result.get("deaths", [])),
			]
		)
		return

	_gs.call("_recompute_all_heroes_stats")
	wounded = _hero_by_id("player_group")
	if wounded != null and _blessure_count(wounded) == 1 and _primaries_match_malus(stats_before, _primaries(wounded), 1):
		_ok("malus -5 % persiste après _recompute_all_heroes_stats")
	else:
		_fail("malus après _recompute_all_heroes_stats")
		return

	_gs.call("save_campaign")
	var loaded: bool = bool(_gs.call("load_campaign"))
	wounded = _hero_by_id("player_group")
	var trait0: Dictionary = {}
	if wounded != null and not wounded.get_permanent_traits().is_empty():
		trait0 = wounded.get_permanent_traits()[0] as Dictionary
	if (
		loaded
		and wounded != null
		and int(wounded.hp) >= 1
		and _blessure_count(wounded) == 1
		and int(trait0.get("stat_malus_pct", 0)) == 5
		and _primaries_match_malus(stats_before, _primaries(wounded), 1)
	):
		_ok("malus -5 % persiste après save_campaign/load_campaign")
	else:
		_fail(
			"malus save/load (loaded=%s hp=%s traits=%s pct=%s)"
			% [loaded, wounded.hp if wounded != null else "absent", _blessure_count(wounded), trait0.get("stat_malus_pct", "?")]
		)
		return

	wounded.hp = 0
	ally = _hero_by_id("prince")
	if ally != null:
		ally.hp = maxi(1, int(ally.max_hp))
	_run_group_combat("")
	wounded = _hero_by_id("player_group")
	if (
		wounded != null
		and int(wounded.hp) >= 1
		and _blessure_count(wounded) == 2
		and _primaries_match_malus(stats_before, _primaries(wounded), 2)
	):
		_ok("2e occurrence : malus cumulé -10 %")
	else:
		_fail(
			"cumul 2e blessure (hp=%s traits=%s stats=%s)"
			% [wounded.hp if wounded != null else "absent", _blessure_count(wounded), str(_primaries(wounded) if wounded != null else {})]
		)


func _check_solo_death() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _group()
	var hero: Variant = group.heroes[0]
	hero.hp = 0
	var result: Dictionary = _run_group_combat("")
	group = _group()
	var player_hero: Variant = _gs.get("player_hero")
	var idx: int = int(_gs.get("active_group_index"))
	var deaths: Array = result.get("deaths", []) as Array
	if (
		group != null
		and group.heroes.is_empty()
		and player_hero == null
		and idx == 0
		and deaths.has("player_group")
	):
		_ok("0 PV seul : mort définitive, groupe vide, player_hero null")
	else:
		_fail(
			"0 PV seul (heroes=%s player_hero=%s idx=%s deaths=%s)"
			% [
				group.heroes.size() if group != null else -1,
				str(player_hero.id) if player_hero != null else "null",
				idx,
				str(deaths),
			]
		)
		return

	## Accès post-mortem : pas de crash.
	var _leader_ok := true
	if group != null and not group.heroes.is_empty():
		_leader_ok = group.heroes[0] != null
	_gs.call("get_active_group")
	_gs.call("_sync_player_hero_from_groups")
	if _leader_ok and int(_gs.get("active_group_index")) >= 0:
		_ok("groupe vide : player_hero / active_group_index cohérents, pas de crash")
	else:
		_fail("groupe vide incohérent")


func _check_defeat_keeps_position() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var group: Variant = _group()
	var step_before: int = int(_gs.get("current_step"))
	var coord_before: Dictionary = {
		"region_id": str(group.coordinate.region_id),
		"x": int(group.coordinate.x),
		"y": int(group.coordinate.y),
	}
	## Après la descente, le groupe n'est plus solo : 0 PV sur tous les membres.
	for hero_entry in group.heroes:
		hero_entry.hp = 0
	var result: Dictionary = _execute_group_combat("C00020")
	group = _group()
	var coord_after_ok: bool = (
		group != null
		and str(group.coordinate.region_id) == str(coord_before["region_id"])
		and int(group.coordinate.x) == int(coord_before["x"])
		and int(group.coordinate.y) == int(coord_before["y"])
	)
	if (
		str(result.get("end_reason", "")) == "enemies_won"
		and int(_gs.get("current_step")) == step_before
		and coord_after_ok
		and group.heroes.is_empty()
		and (result.get("deaths", []) as Array).has("player_group")
	):
		_ok("enemies_won : groupe reste sur place avec ses pertes")
	else:
		_fail(
			"enemies_won position (reason=%s step=%s heroes=%s coord_ok=%s)"
			% [
				result.get("end_reason", ""),
				_gs.get("current_step"),
				group.heroes.size() if group != null else -1,
				coord_after_ok,
			]
		)
		return

	_gs.call("save_campaign")
	var loaded: bool = bool(_gs.call("load_campaign"))
	group = _group()
	if (
		loaded
		and group != null
		and group.heroes.is_empty()
		and int(_gs.get("current_step")) == step_before
		and str(group.coordinate.region_id) == str(coord_before["region_id"])
	):
		_ok("enemies_won : pertes et position conservées après save/load")
	else:
		_fail("enemies_won save/load (loaded=%s heroes=%s)" % [loaded, group.heroes.size() if group != null else -1])


func _check_empty_group_combat() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _group()
	group.heroes.clear()
	_gs.set("player_hero", null)
	var result: Dictionary = _run_group_combat("C00020")
	if str(result.get("end_reason", "")) == "enemies_won" or str(result.get("end_reason", "")) == "no_one_left":
		_ok("combat groupe vide : enemies_won/no_one_left sans crash")
	else:
		_fail("combat groupe vide (reason=%s)" % result.get("end_reason", ""))


func _check_stairway_victory_goes_to_water() -> void:
	if not _open_stairway_dilemma():
		_fail("victoire Escalier : dilemme non ouvert")
		return
	_buff_heroes_for_victory()
	var combat: Variant = _dilemma_card("C00020")
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	var cr: Dictionary = resolved.get("combat_result", {}) as Dictionary
	var reason: String = str(cr.get("end_reason", ""))
	var blocked: Dictionary = _gs.call("resolve_turn") as Dictionary
	if (
		bool(resolved.get("ok", false))
		and (reason == "allies_won" or reason == "heroes_won")
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and bool(resolved.get("location_advanced", false))
		and not bool(_gs.call("has_pending_dilemma"))
		and bool(blocked.get("food_done", false))
	):
		_ok("victoire Escalier C00020 : WATER_CHAMBER, tour suivant jouable")
	else:
		_fail(
			"victoire Escalier (ok=%s reason=%s step=%s adv=%s pending=%s food=%s)"
			% [
				str(resolved.get("ok", false)),
				reason,
				str(_gs.get("current_step")),
				str(resolved.get("location_advanced", false)),
				str(_gs.call("has_pending_dilemma")),
				str(blocked.get("food_done", false)),
			]
		)


func _check_stairway_combat_flee_goes_to_water() -> void:
	if not _open_stairway_dilemma():
		_fail("fuite combat Escalier : dilemme non ouvert")
		return
	_prep_heroes_for_flee()
	var combat: Variant = _dilemma_card("C00020")
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	var cr: Dictionary = resolved.get("combat_result", {}) as Dictionary
	if (
		bool(resolved.get("ok", false))
		and _party_fled(cr)
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and bool(resolved.get("location_advanced", false))
	):
		_ok("fuite en combat Escalier : WATER_CHAMBER")
	else:
		_fail(
			"fuite combat Escalier (ok=%s fled=%s reason=%s step=%s)"
			% [
				str(resolved.get("ok", false)),
				str(_party_fled(cr)),
				str(cr.get("end_reason", "")),
				str(_gs.get("current_step")),
			]
		)


func _check_stairway_dilemma_flee_goes_to_water() -> void:
	if not _open_stairway_dilemma():
		_fail("fuite C00021 : dilemme non ouvert")
		return
	var flee: Variant = _dilemma_card("C00021")
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", flee) as Dictionary
	if (
		bool(resolved.get("ok", false))
		and bool(_gs.get("stairway_combat_fled"))
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and bool(resolved.get("location_advanced", false))
		and not bool(_gs.call("has_pending_dilemma"))
	):
		_ok("fuite dilemme C00021 : WATER_CHAMBER")
	else:
		_fail(
			"fuite C00021 (ok=%s fled=%s step=%s adv=%s pending=%s)"
			% [
				str(resolved.get("ok", false)),
				str(_gs.get("stairway_combat_fled")),
				str(_gs.get("current_step")),
				str(resolved.get("location_advanced", false)),
				str(_gs.call("has_pending_dilemma")),
			]
		)
