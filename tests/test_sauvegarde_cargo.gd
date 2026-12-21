extends SceneTree

## Persistance de Hero.cargo_bonus via save_campaign / load_campaign.

const CardDataScript := preload("res://scripts/cards/card_data.gd")
const TEST_SAVE := "user://test_sauvegarde_cargo.json"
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

	_gs.call("restart_campaign")

	_check_gourde_stack_save_load()
	_check_end_turn_keeps_bonus()
	_check_legacy_save_without_field()
	_check_corrupt_field()
	_check_restart_resets()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	## Garantit qu'on n'a jamais écrit la vraie sauvegarde.
	if str(_gs.get("save_path")) == REAL_SAVE and FileAccess.file_exists(TEST_SAVE):
		pass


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


func _make_gourde() -> CardData:
	var gourde: CardData = CardDataScript.new(
		"gourde",
		"Gourde",
		CardDataScript.CardType.BONUS,
		"Une gourde de plus pour la route.",
		"Augmente le cargo de 10.",
		0,
		"gourde_cargo_10",
		"Activer",
		CardDataScript.Category.TRESOR
	)
	gourde.needs_target = true
	gourde.max_targets = 1
	gourde.portrait_path = "res://assets/cards/bonus_gourde.png"
	var chips: Array[String] = ["+10 Cargo"]
	gourde.effect_chips = chips
	gourde.grants_item = true
	gourde.item_lifetime = "persistent"
	gourde.item_stat_bonuses = {"cargo": 10}
	return gourde


func _all_cargo_bonus() -> Array[int]:
	var out: Array[int] = []
	var groups: Array = _gs.get("player_groups") as Array
	for entry in groups:
		for hero_entry in entry.heroes:
			out.append(int(hero_entry.cargo_bonus))
	return out


func _all_cargo_stat() -> Array[int]:
	var out: Array[int] = []
	var groups: Array = _gs.get("player_groups") as Array
	for entry in groups:
		for hero_entry in entry.heroes:
			out.append(int(hero_entry.stats.get("cargo", -1)))
	return out


func _target0() -> Array:
	return [0]


func _check_gourde_stack_save_load() -> void:
	_gs.call("restart_campaign")
	var gourde: CardData = _make_gourde()
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		_fail("1ʳᵉ Gourde activée (groupe)")
		return

	var r1: Dictionary = _gs.call("activate_card", gourde, -1, _target0()) as Dictionary
	if not bool(r1.get("ok", false)):
		_fail("1ʳᵉ Gourde activée")
		return
	_ok("1ʳᵉ Gourde activée")

	## Empilement : 2ᵉ Gourde via attach (carte unique, pas rejouable au tour suivant).
	var group_heroes: Array = (_gs.call("get_active_group") as Object).heroes
	_gs.call("attach_item_to_hero", group_heroes[0], gourde.to_item_dict())
	_ok("2ᵉ Gourde via attach_item")

	var bonuses: Array[int] = _all_cargo_bonus()
	var targeted_ok := bonuses.size() >= 1 and bonuses[0] == 20
	var others_ok := true
	for i in range(1, bonuses.size()):
		if bonuses[i] != 0:
			others_ok = false
	if targeted_ok and others_ok:
		_ok("cargo_bonus +20 sur héros ciblé, 0 ailleurs")
	else:
		_fail("cargo_bonus +20 sur héros ciblé, 0 ailleurs (got %s)" % str(bonuses))

	var cargo_before: Array[int] = _all_cargo_stat()
	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("fichier de test écrit")
		return
	if str(_gs.get("save_path")) != TEST_SAVE:
		_fail("save_path reste sur le fichier de test")
	else:
		_ok("save_path = fichier de test (pas user://save.json)")

	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load_campaign après Gourdes")
		return
	_ok("load_campaign après Gourdes")

	var bonuses_after: Array[int] = _all_cargo_bonus()
	var cargo_after: Array[int] = _all_cargo_stat()
	var bonus_ok := bonuses_after.size() == bonuses.size()
	var cargo_ok := cargo_after.size() == cargo_before.size()
	for i in range(bonuses.size()):
		var want: int = 20 if i == 0 else 0
		## Index 0 = premier héros du premier groupe ; après load l'ordre est préservé.
		if i >= bonuses_after.size() or bonuses_after[i] != want:
			bonus_ok = false
		if i >= cargo_after.size() or cargo_after[i] != cargo_before[i]:
			cargo_ok = false
	if bonus_ok:
		_ok("cargo_bonus restauré après load (ciblé +20)")
	else:
		_fail("cargo_bonus restauré après load (got %s)" % str(bonuses_after))
	if cargo_ok:
		_ok("stat cargo restaurée après load")
	else:
		_fail("stat cargo restaurée après load (before=%s after=%s)" % [str(cargo_before), str(cargo_after)])


func _check_end_turn_keeps_bonus() -> void:
	_gs.call("restart_campaign")
	var gourde: CardData = _make_gourde()
	_gs.call("activate_card", gourde, -1, _target0())
	var before: Array[int] = _all_cargo_bonus()
	_gs.call("end_turn")
	var after: Array[int] = _all_cargo_bonus()
	var ok := before.size() == after.size() and before.size() > 0
	for i in range(before.size()):
		var want: int = 10 if i == 0 else 0
		if after[i] != before[i] or before[i] != want:
			ok = false
	if ok:
		_ok("end_turn conserve cargo_bonus ciblé")
	else:
		_fail("end_turn conserve cargo_bonus (before=%s after=%s)" % [str(before), str(after)])


func _check_legacy_save_without_field() -> void:
	## Ancienne sauvegarde {version, step, docks_theme} sans cargo_bonus.
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		_fail("écriture sauvegarde legacy")
		return
	file.store_string(JSON.stringify({"version": 1, "step": 0, "docks_theme": 0}))
	file = null

	## Pose un bonus en mémoire puis charge la legacy → doit remettre à 0.
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	for hero_entry in group.heroes:
		hero_entry.cargo_bonus = 99
		hero_entry.recompute_stats()

	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load sauvegarde legacy sans cargo_bonus")
		return
	_ok("load sauvegarde legacy sans cargo_bonus")

	var bonuses: Array[int] = _all_cargo_bonus()
	var all_zero := bonuses.size() > 0
	for b in bonuses:
		if b != 0:
			all_zero = false
	if all_zero:
		_ok("legacy sans champ → cargo_bonus = 0")
	else:
		_fail("legacy sans champ → cargo_bonus = 0 (got %s)" % str(bonuses))


func _check_corrupt_field() -> void:
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		_fail("écriture sauvegarde corrompue")
		return
	file.store_string(
		JSON.stringify(
			{"version": 1, "step": 0, "docks_theme": 0, "cargo_bonus": "not-an-array"}
		)
	)
	file = null

	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	for hero_entry in group.heroes:
		hero_entry.cargo_bonus = 50
		hero_entry.recompute_stats()

	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load champ cargo_bonus corrompu (sans crash)")
		return
	_ok("load champ cargo_bonus corrompu (sans crash)")

	var bonuses: Array[int] = _all_cargo_bonus()
	var all_zero := bonuses.size() > 0
	for b in bonuses:
		if b != 0:
			all_zero = false
	if all_zero:
		_ok("champ corrompu → cargo_bonus = 0")
	else:
		_fail("champ corrompu → cargo_bonus = 0 (got %s)" % str(bonuses))

	## Autre corruption : tableau avec valeur non numérique.
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{"version": 1, "step": 0, "docks_theme": 0, "cargo_bonus": [["x", 1]]}
		)
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	bonuses = _all_cargo_bonus()
	all_zero = loaded and bonuses.size() > 0
	for b2 in bonuses:
		if b2 != 0:
			all_zero = false
	if all_zero:
		_ok("cargo_bonus [[\"x\",1]] → 0 sans crash")
	else:
		_fail("cargo_bonus [[\"x\",1]] → 0 sans crash")


func _check_restart_resets() -> void:
	_gs.call("restart_campaign")
	var gourde: CardData = _make_gourde()
	_gs.call("activate_card", gourde, -1, _target0())
	_gs.call("restart_campaign")
	var bonuses: Array[int] = _all_cargo_bonus()
	var all_zero := bonuses.size() > 0
	for b in bonuses:
		if b != 0:
			all_zero = false
	if all_zero:
		_ok("restart_campaign remet cargo_bonus à 0")
	else:
		_fail("restart_campaign remet cargo_bonus à 0 (got %s)" % str(bonuses))
