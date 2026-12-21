extends SceneTree

## Round-trip complet de player_groups / héros via save_campaign / load_campaign.

const TEST_SAVE := "user://test_sauvegarde_complete.json"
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

	_check_round_trip()
	_check_legacy_minimal_save()
	_check_corrupt_fields()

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


func _groups() -> Array:
	return _gs.get("player_groups") as Array


func _hero_by_id(hero_id: String) -> Variant:
	for entry in _groups():
		for hero_entry in entry.heroes:
			if str(hero_entry.id) == hero_id:
				return hero_entry
	return null


func _make_item(item_id: String, item_name: String) -> Dictionary:
	return {
		"id": item_id,
		"name": item_name,
		"icon_path": "",
		"effect_text": "test",
		"lifetime": "persistent",
		"stat_bonuses": {"cargo": 3},
	}


func _write_save(data: Dictionary) -> bool:
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	return true


func _prepare_campaign() -> bool:
	_gs.call("restart_campaign")
	_gs.call("add_hero_to_group", 0, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", 0, _gs.call("make_doublure_hero"))
	var created: int = int(_gs.call("create_group_from_hero", 0, "prince"))
	if created < 0:
		_fail("préparation : scission du Prince")
		return false

	var groups: Array = _groups()
	if groups.size() < 2:
		_fail("préparation : au moins 2 groupes")
		return false

	var g0: Variant = groups[0]
	var g1: Variant = groups[1]
	g0.coordinate.region_id = "start"
	g0.coordinate.x = 2
	g0.coordinate.y = 4
	g0.is_moving = true
	g0.in_combat = false
	g0.group_action_used_this_turn = true
	g0.bonus_used_this_turn = {"repas": true}
	g0.consumed_group_action_id = "marche_forcee"
	g0.used_card_ids = {"gourde": true}
	g0.food_stock = 11

	g1.coordinate.region_id = "docks"
	g1.coordinate.x = 7
	g1.coordinate.y = 3
	g1.is_moving = false
	g1.in_combat = true
	g1.group_action_used_this_turn = false
	g1.bonus_used_this_turn = {"gourde": true}
	g1.consumed_group_action_id = "priere_collective"
	g1.used_card_ids = {"repas": true}
	g1.food_stock = 5

	var player: Variant = _hero_by_id("player_group")
	var nat: Variant = _hero_by_id("doublure")
	var prince: Variant = _hero_by_id("prince")
	if player == null or nat == null or prince == null:
		_fail("préparation : héros player_group / doublure / prince")
		return false

	player.coordinate.region_id = "start"
	player.coordinate.x = 2
	player.coordinate.y = 4
	player.hp = 17
	player.max_hp = maxi(int(player.max_hp), 40)
	player.stamina = 33
	player.max_stamina = 80
	player.gold = 77
	player.gems = 4
	player.artifacts = 2
	player.croyance = -35
	player.relations = [
		{"nom": "TEST_Elves", "value": 12},
		{"nom": "TEST_Goblins", "value": null},
	]
	player.classe = "mdps"
	player.race = "humain"
	player.niveau = 3
	player.rarete = "bleu"
	player.etoiles = 2
	player.item_slots = [_make_item("test_blade", "Lame"), "", ""]
	player.permanent_traits = [
		{
			"id": "perm_test",
			"name": "Trait permanent",
			"icon_path": "",
			"description": "desc",
		}
	]
	player.temporary_traits = [
		{
			"id": "temp_test",
			"name": "Trait temporaire",
			"icon_path": "",
			"description": "tmp",
		}
	]
	player.cargo_bonus = 8
	player.set_famine_stacks(3)
	player.personnalite = "brute"
	player.bonus_action_used_this_turn = true
	player.recompute_stats()
	player.hp = 17
	player.stamina = 33

	nat.hp = 22
	nat.stamina = 41
	nat.max_stamina = 90
	nat.gold = 5
	nat.gems = 1
	nat.artifacts = 0
	nat.croyance = null
	nat.personnalite = "erudit"
	nat.set_famine_stacks(1)
	nat.recompute_stats()
	nat.hp = 22
	nat.stamina = 41

	prince.hp = 28
	prince.stamina = 19
	prince.max_stamina = 70
	prince.gold = 9
	prince.gems = 6
	prince.artifacts = 1
	prince.croyance = 42
	prince.classe = "tank"
	prince.race = "humain"
	prince.niveau = 2
	prince.rarete = "vert"
	prince.etoiles = 1
	prince.cargo_bonus = 4
	prince.personnalite = "garde"
	prince.bonus_action_used_this_turn = false
	prince.recompute_stats()
	prince.hp = 28
	prince.stamina = 19

	_gs.call("select_group", 1)
	return int(_gs.get("active_group_index")) == 1


func _restore_snapshot_after_restart(snapshot: String) -> void:
	## restart_campaign() réécrit save.json : on remet le snapshot avant load.
	_gs.call("restart_campaign")
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file != null:
		file.store_string(snapshot)


func _check_round_trip() -> void:
	if not _prepare_campaign():
		return
	_ok("préparation campagne multi-groupes")

	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("save_campaign écrit le fichier de test")
		return
	_ok("save_campaign écrit le fichier de test")

	var saved_text: String = FileAccess.get_file_as_string(TEST_SAVE)
	if saved_text.find("\"player_groups\"") >= 0 and saved_text.find("\"food_stock\"") >= 0:
		_ok("save contient player_groups et les clés legacy")
	else:
		_fail("save contient player_groups et les clés legacy")

	_restore_snapshot_after_restart(saved_text)
	if _groups().size() != 1:
		_fail("restart_campaign remet un seul groupe avant load")
	else:
		_ok("restart_campaign remet un seul groupe avant load")

	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load_campaign round-trip")
		return
	_ok("load_campaign round-trip")

	var groups: Array = _groups()
	if groups.size() >= 2:
		_ok("round-trip : plusieurs groupes restaurés")
	else:
		_fail("round-trip : plusieurs groupes restaurés (size=%d)" % groups.size())
		return

	if int(_gs.get("active_group_index")) == 1:
		_ok("round-trip : active_group_index = 1")
	else:
		_fail("round-trip : active_group_index = 1 (got %s)" % str(_gs.get("active_group_index")))

	var g0: Variant = groups[0]
	var g1: Variant = groups[1]
	var groups_ok: bool = (
		str(g0.id) == "group_1"
		and str(g1.id) == "group_2"
		and str(g0.coordinate.region_id) == "start"
		and int(g0.coordinate.x) == 2
		and int(g0.coordinate.y) == 4
		and bool(g0.is_moving)
		and not bool(g0.in_combat)
		and bool(g0.group_action_used_this_turn)
		and bool(g0.bonus_used_this_turn.get("repas", false))
		and str(g0.consumed_group_action_id) == "marche_forcee"
		and bool(g0.used_card_ids.get("gourde", false))
		and int(g0.food_stock) == 11
		and str(g1.coordinate.region_id) == "docks"
		and int(g1.coordinate.x) == 7
		and int(g1.coordinate.y) == 3
		and not bool(g1.is_moving)
		and bool(g1.in_combat)
		and bool(g1.bonus_used_this_turn.get("gourde", false))
		and str(g1.consumed_group_action_id) == "priere_collective"
		and bool(g1.used_card_ids.get("repas", false))
		and int(g1.food_stock) == 5
	)
	if groups_ok:
		_ok("round-trip : structure des groupes")
	else:
		_fail("round-trip : structure des groupes")

	var player: Variant = _hero_by_id("player_group")
	var nat: Variant = _hero_by_id("doublure")
	var prince: Variant = _hero_by_id("prince")
	if player == null or nat == null or prince == null:
		_fail("round-trip : héros restaurés")
		return
	_ok("round-trip : héros restaurés")

	var player_ok: bool = (
		int(player.hp) == 17
		and int(player.stamina) == 33
		and int(player.max_stamina) == 80
		and int(player.gold) == 77
		and int(player.gems) == 4
		and int(player.artifacts) == 2
		and player.croyance != null
		and int(player.croyance) == -35
		and str(player.classe) == "mdps"
		and str(player.race) == "humain"
		and int(player.niveau) == 3
		and str(player.rarete) == "bleu"
		and int(player.etoiles) == 2
		and int(player.cargo_bonus) == 8
		and int(player.famine_stacks) == 3
		and str(player.personnalite) == "brute"
		and bool(player.bonus_action_used_this_turn)
		and typeof(player.item_slots[0]) == TYPE_DICTIONARY
		and str(player.item_slots[0].get("id", "")) == "test_blade"
		and player.permanent_traits.size() == 1
		and str(player.permanent_traits[0].get("id", "")) == "perm_test"
		and player.temporary_traits.size() == 1
		and str(player.temporary_traits[0].get("id", "")) == "temp_test"
		and player.relations.size() == 2
		and str(player.relations[0].get("nom", "")) == "TEST_Elves"
		and int(player.relations[0].get("value", 0)) == 12
		and player.relations[1].get("value", 1) == null
		and int(player.coordinate.x) == 2
	)
	if player_ok:
		_ok("round-trip : héros player_group (valeurs non défaut, croyance -35)")
	else:
		_fail(
			"round-trip : player_group (hp=%s stam=%s gold=%s croyance=%s)"
			% [player.hp, player.stamina, player.gold, str(player.croyance)]
		)

	if nat.croyance == null and int(nat.hp) == 22 and str(nat.personnalite) == "erudit":
		_ok("round-trip : croyance null préservée (Nat)")
	else:
		_fail("round-trip : croyance null préservée (Nat, got %s)" % str(nat.croyance))

	if prince.croyance != null and int(prince.croyance) == 42 and int(prince.hp) == 28:
		_ok("round-trip : Prince croyance 42")
	else:
		_fail("round-trip : Prince croyance 42 (got %s hp=%s)" % [str(prince.croyance), prince.hp])

	var player_hero: Variant = _gs.get("player_hero")
	if player_hero != null and str(player_hero.id) == "player_group" and player_hero == player:
		_ok("round-trip : player_hero cohérent")
	else:
		_fail("round-trip : player_hero cohérent")

	var ids_before: Dictionary = {}
	var size_before: int = groups.size()
	for entry in groups:
		ids_before[str(entry.id)] = true
	_gs.call("add_group")
	var groups_after: Array = _groups()
	var new_id: String = str(groups_after[groups_after.size() - 1].id)
	if groups_after.size() == size_before + 1 and not ids_before.has(new_id):
		_ok("round-trip : nouveau groupe sans collision d'id (%s)" % new_id)
	else:
		_fail("round-trip : collision d'id après reload (new=%s)" % new_id)


func _check_legacy_minimal_save() -> void:
	_gs.call("restart_campaign")
	var player: Variant = _gs.get("player_hero")
	player.stamina = 12
	player.gold = 1
	player.croyance = 9
	if not _write_save({"version": 1, "step": 0, "docks_theme": 0}):
		_fail("écriture sauvegarde legacy minimale")
		return

	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("legacy minimale : load_campaign == true")
		return
	_ok("legacy minimale : load_campaign == true")

	var groups: Array = _groups()
	player = _gs.get("player_hero")
	var defaults_ok: bool = (
		groups.size() == 1
		and int(_gs.get("active_group_index")) == 0
		and player != null
		and int(player.stamina) == 100
		and player.croyance != null
		and int(player.croyance) == 0
		and int(player.gold) == 30
		and int(player.gems) == 0
		and int(player.artifacts) == 0
	)
	if defaults_ok:
		_ok("legacy minimale : valeurs par défaut sûres")
	else:
		_fail(
			"legacy minimale : défauts (groups=%d idx=%s stam=%s croyance=%s gold=%s)"
			% [
				groups.size(),
				str(_gs.get("active_group_index")),
				str(player.stamina) if player != null else "null",
				str(player.croyance) if player != null else "null",
				str(player.gold) if player != null else "null",
			]
		)


func _check_corrupt_fields() -> void:
	_gs.call("restart_campaign")
	if not _write_save(
		{
			"version": 1,
			"step": 0,
			"docks_theme": 0,
			"player_groups": "invalide",
			"active_group_index": 99,
		}
	):
		_fail("écriture player_groups invalide")
		return
	var loaded: bool = bool(_gs.call("load_campaign"))
	if loaded and _groups().size() >= 1 and int(_gs.get("active_group_index")) == 0:
		_ok("player_groups invalide → fallback sans crash")
	else:
		_fail("player_groups invalide → fallback sans crash")

	if not _prepare_campaign():
		return
	_gs.call("save_campaign")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("relecture save pour corruption active_group_index")
		return
	var data: Dictionary = parsed as Dictionary
	data["active_group_index"] = 99
	if typeof(data.get("player_groups", null)) == TYPE_ARRAY:
		var groups_raw: Array = data["player_groups"] as Array
		if groups_raw.size() > 0 and typeof(groups_raw[0]) == TYPE_DICTIONARY:
			var heroes_raw: Variant = (groups_raw[0] as Dictionary).get("heroes", [])
			if typeof(heroes_raw) == TYPE_ARRAY and (heroes_raw as Array).size() > 0:
				var hero0: Dictionary = (heroes_raw as Array)[0] as Dictionary
				hero0["croyance"] = "oops"
				((heroes_raw as Array)[0]) = hero0
	if not _write_save(data):
		_fail("écriture champs corrompus")
		return
	loaded = bool(_gs.call("load_campaign"))
	var idx: int = int(_gs.get("active_group_index"))
	var size: int = _groups().size()
	if loaded and size >= 2 and idx >= 0 and idx < size:
		_ok("active_group_index hors bornes → clamp")
	else:
		_fail("active_group_index hors bornes → clamp (idx=%d size=%d)" % [idx, size])

	var player: Variant = _hero_by_id("player_group")
	if player != null and player.croyance == null:
		_ok("croyance corrompue → null sans crash")
	else:
		_fail("croyance corrompue → null sans crash (got %s)" % str(player.croyance if player else "null"))
