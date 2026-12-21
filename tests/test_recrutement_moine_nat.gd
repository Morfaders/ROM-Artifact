extends SceneTree

## Recrutement du moine et de Nat à la descente Église → Escalier.
## Sauvegarde isolée : n'écrit jamais dans user://save.json.

const TEST_SAVE := "user://test_recrutement_moine_nat_save.json"
const REAL_SAVE := "user://save.json"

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

	_check_church_start_solo()
	_check_descend_recruits_monk_and_nat()
	_check_no_duplicate_on_repeat()
	_check_advance_from_church()
	_check_prince_not_recruited()
	_check_save_load_no_duplicate()
	_check_legacy_save_defaults()
	_check_other_step_does_not_recruit()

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


func _group() -> Variant:
	return _gs.call("get_active_group")


func _hero_ids() -> Array:
	var ids: Array = []
	var group: Variant = _group()
	if group == null:
		return ids
	for hero in group.heroes:
		if hero != null:
			ids.append(str(hero.id))
	return ids


func _count_id(hero_id: String) -> int:
	var n := 0
	for entry in _gs.get("player_groups") as Array:
		for hero in entry.heroes:
			if hero != null and str(hero.id) == hero_id:
				n += 1
	return n


func _hero_by_id(hero_id: String) -> Variant:
	var group: Variant = _group()
	if group == null:
		return null
	for hero in group.heroes:
		if hero != null and str(hero.id) == hero_id:
			return hero
	return null


func _write_save(data: Dictionary) -> bool:
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	return true


func _check_church_start_solo() -> void:
	_gs.call("restart_campaign")
	var ids: Array = _hero_ids()
	var ok: bool = (
		int(_gs.get("current_step")) == int(_gs.Step.CHURCH)
		and ids.size() == 1
		and str(ids[0]) == "player_group"
		and not bool(_gs.get("church_allies_recruited"))
		and _count_id("monk") == 0
		and _count_id("doublure") == 0
		and _count_id("prince") == 0
	)
	if ok:
		_ok("Église : groupe solo, moine / Nat / Prince absents")
	else:
		_fail("Église solo (ids=%s recruited=%s)" % [str(ids), str(_gs.get("church_allies_recruited"))])


func _check_descend_recruits_monk_and_nat() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var monk: Variant = _hero_by_id("monk")
	var nat: Variant = _hero_by_id("doublure")
	var ids: Array = _hero_ids()
	var ok: bool = (
		int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and bool(_gs.get("church_allies_recruited"))
		and ids.has("player_group")
		and ids.has("monk")
		and ids.has("doublure")
		and not ids.has("prince")
		and _count_id("monk") == 1
		and _count_id("doublure") == 1
		and monk != null
		and str(monk.name) == "The Monk"
		and str(monk.portrait_path).ends_with("pretre.png")
		and str(monk.classe) == "support"
		and nat != null
		and str(nat.name) == "Nat"
		and str(nat.id) == "doublure"
	)
	if ok:
		_ok("descente Escalier : moine + Nat recrutés, Prince absent")
	else:
		_fail(
			"descente Escalier (ids=%s monk=%s nat=%s prince=%s)"
			% [str(ids), str(monk), str(nat), str(ids.has("prince"))]
		)


func _check_no_duplicate_on_repeat() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("set_step", _gs.Step.STAIRWAY)
	if _gs.has_method("recruit_church_allies"):
		_gs.call("recruit_church_allies")
		_gs.call("recruit_church_allies")
	var ok: bool = (
		_count_id("monk") == 1
		and _count_id("doublure") == 1
		and _count_id("prince") == 0
		and _hero_ids().size() == 3
	)
	if ok:
		_ok("non-duplication : re-set_step / recruit_church_allies")
	else:
		_fail(
			"non-duplication (monk=%d nat=%d prince=%d size=%d)"
			% [_count_id("monk"), _count_id("doublure"), _count_id("prince"), _hero_ids().size()]
		)


func _check_advance_from_church() -> void:
	_gs.call("restart_campaign")
	_gs.call("advance")
	var ids: Array = _hero_ids()
	var ok: bool = (
		int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and ids.has("monk")
		and ids.has("doublure")
		and not ids.has("prince")
	)
	if ok:
		_ok("advance() Église → Escalier recrute moine + Nat")
	else:
		_fail("advance() recrutement (step=%s ids=%s)" % [str(_gs.get("current_step")), str(ids)])


func _check_prince_not_recruited() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	if _count_id("prince") == 0 and _hero_by_id("prince") == null:
		_ok("Prince non recruté à l'Escalier ni ensuite")
	else:
		_fail("Prince recruté trop tôt")


func _check_save_load_no_duplicate() -> void:
	_gs.call("restart_campaign")
	_gs.call("save_campaign")
	var loaded_church: bool = bool(_gs.call("load_campaign"))
	var church_ok: bool = (
		loaded_church
		and int(_gs.get("current_step")) == int(_gs.Step.CHURCH)
		and _hero_ids().size() == 1
		and _count_id("monk") == 0
		and not bool(_gs.get("church_allies_recruited"))
	)
	if church_ok:
		_ok("load Église : pas de recrutement")
	else:
		_fail("load Église (ids=%s recruited=%s)" % [str(_hero_ids()), str(_gs.get("church_allies_recruited"))])

	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("save_campaign")
	var loaded: bool = bool(_gs.call("load_campaign"))
	if _gs.has_method("recruit_church_allies"):
		_gs.call("recruit_church_allies")
	var ids: Array = _hero_ids()
	var ok: bool = (
		loaded
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and bool(_gs.get("church_allies_recruited"))
		and _count_id("monk") == 1
		and _count_id("doublure") == 1
		and _count_id("prince") == 0
		and ids.size() == 3
	)
	if ok:
		_ok("save/load Escalier : alliés restaurés sans duplication")
	else:
		_fail(
			"save/load Escalier (loaded=%s ids=%s monk=%d nat=%d)"
			% [loaded, str(ids), _count_id("monk"), _count_id("doublure")]
		)


func _check_legacy_save_defaults() -> void:
	_gs.call("restart_campaign")
	if not _write_save({"version": 1, "step": 0, "docks_theme": 0}):
		_fail("écriture sauvegarde legacy")
		return
	var loaded: bool = bool(_gs.call("load_campaign"))
	var ok: bool = (
		loaded
		and not bool(_gs.get("church_allies_recruited"))
		and _hero_ids().size() == 1
		and _count_id("monk") == 0
		and _count_id("doublure") == 0
	)
	if ok:
		_ok("sauvegarde legacy : church_allies_recruited défaut false")
	else:
		_fail(
			"legacy défaut (loaded=%s recruited=%s ids=%s)"
			% [loaded, str(_gs.get("church_allies_recruited")), str(_hero_ids())]
		)


func _check_other_step_does_not_recruit() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var ok: bool = (
		_count_id("monk") == 0
		and _count_id("doublure") == 0
		and not bool(_gs.get("church_allies_recruited"))
	)
	if ok:
		_ok("saut hors Escalier : pas de recrutement")
	else:
		_fail("saut hors Escalier a recruté (ids=%s)" % str(_hero_ids()))
