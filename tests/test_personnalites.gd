extends SceneTree

## Catalogue personnalités, icônes, persistance, héros de départ.

const HeroPersonalities := preload("res://scripts/stats/hero_personalities.gd")
const HeroSheetContent := preload("res://scripts/ui/hero_sheet_content.gd")

const TEST_SAVE := "user://test_personnalites_save.json"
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

	_check_catalog()
	_check_textures()
	_check_class_icon_paths()
	_check_start_heroes_pacifiste()
	_check_save_load_personnalite()
	_check_legacy_and_invalid()
	_check_restart_resets()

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


func _check_catalog() -> void:
	var expect_ids: Array[String] = [
		"pacifiste", "brute", "erudit", "garde", "psycho", "voleur"
	]
	var ids: Array[String] = HeroPersonalities.ids()
	var all_present := true
	for id in expect_ids:
		if not ids.has(id) or not HeroPersonalities.is_valid(id):
			all_present = false
	if all_present and ids.size() == 6:
		_ok("catalogue 6 personnalités")
	else:
		_fail("catalogue 6 personnalités (got %s)" % str(ids))

	if HeroPersonalities.DEFAULT_ID == "pacifiste" and HeroPersonalities.normalize("") == "pacifiste":
		_ok("DEFAULT_ID / normalize vide → pacifiste")
	else:
		_fail("DEFAULT_ID / normalize vide → pacifiste")

	if HeroPersonalities.normalize("zzz") == "pacifiste" and HeroPersonalities.label("pacifiste") == "Pacifist":
		_ok("normalize invalide + label Pacifiste")
	else:
		_fail("normalize invalide + label Pacifiste")


func _check_textures() -> void:
	var personality_ids: Array[String] = HeroPersonalities.ids()
	var all_ok := true
	for id in personality_ids:
		var path: String = HeroPersonalities.icon_path(id)
		if path == "" or not ResourceLoader.exists(path):
			all_ok = false
			_fail("texture personnalité existe (%s)" % id)
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null or tex.get_width() != 256 or tex.get_height() != 256:
			all_ok = false
			_fail("texture personnalité 256×256 (%s)" % id)
	if all_ok:
		_ok("6 textures personnalités 256×256")

	var class_ids: Array[String] = ["tank", "mdps", "rdps", "assassin", "magicien", "support"]
	var class_ok := true
	for cid in class_ids:
		var path: String = HeroSheetContent.class_icon_path(cid)
		if path == "" or not ResourceLoader.exists(path):
			class_ok = false
			_fail("texture classe existe (%s → %s)" % [cid, path])
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null or tex.get_width() != 256 or tex.get_height() != 256:
			class_ok = false
			_fail("texture classe 256×256 (%s)" % cid)
	if class_ok:
		_ok("6 textures classes 256×256")

	if HeroSheetContent.class_icon_path("") == "" and HeroSheetContent.class_icon_path("inconnue") == "":
		_ok("classe vide/inconnue → pas d'icône")
	else:
		_fail("classe vide/inconnue → pas d'icône")

	if HeroSheetContent.class_icon_path("magicien").ends_with("mage.png"):
		_ok("magicien → mage.png")
	else:
		_fail("magicien → mage.png")


func _check_class_icon_paths() -> void:
	var expect: Dictionary = {
		"tank": "tank.png",
		"mdps": "mdps.png",
		"rdps": "rdps.png",
		"assassin": "assassin.png",
		"magicien": "mage.png",
		"support": "support.png",
	}
	var ok := true
	for cid in expect.keys():
		var path: String = HeroSheetContent.class_icon_path(str(cid))
		if not path.ends_with(str(expect[cid])):
			ok = false
	if ok:
		_ok("mapping icônes classes")
	else:
		_fail("mapping icônes classes")


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _check_start_heroes_pacifiste() -> void:
	_gs.call("start_new_campaign")
	var group: Variant = _gs.get("player_groups")[0]
	var ok := true
	if group.heroes.size() != 1 or str(group.heroes[0].id) != "player_group":
		ok = false
		_fail("départ : 1 héros player_group (size=%d)" % group.heroes.size())
	elif str(group.heroes[0].personnalite) != "pacifiste":
		ok = false
		_fail("player_group personnalite pacifiste (got %s)" % group.heroes[0].personnalite)
	## Fabriques : Prince / Doublure aussi pacifiste à la création.
	var prince: Variant = _gs.call("make_prince_hero")
	var doublure: Variant = _gs.call("make_doublure_hero")
	if str(prince.personnalite) != "pacifiste":
		ok = false
		_fail("prince fabriqué personnalite pacifiste (got %s)" % prince.personnalite)
	if str(doublure.personnalite) != "pacifiste":
		ok = false
		_fail("doublure fabriquée personnalite pacifiste (got %s)" % doublure.personnalite)
	if ok:
		_ok("héros départ + fabriques personnalite=pacifiste")


func _check_save_load_personnalite() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var group: Variant = _gs.get("player_groups")[0]
	var hero0: Variant = group.heroes[0]
	var hero1: Variant = group.heroes[1]
	hero0.personnalite = "brute"
	hero1.personnalite = "erudit"

	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("fichier test personnalites écrit")
		return
	if str(_gs.get("save_path")) != TEST_SAVE:
		_fail("save_path = fichier de test")
	else:
		_ok("save_path = fichier de test")

	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load_campaign personnalites")
		return
	_ok("load_campaign personnalites")

	group = _gs.get("player_groups")[0]
	if (
		group.heroes.size() == 3
		and str(group.heroes[0].personnalite) == "brute"
		and str(group.heroes[1].personnalite) == "erudit"
		and str(group.heroes[2].personnalite) == "pacifiste"
	):
		_ok("personnalités des héros restaurées")
	else:
		_fail(
			"personnalités restaurées (size=%d got %s/%s/%s)"
			% [
				group.heroes.size(),
				group.heroes[0].personnalite if group.heroes.size() > 0 else "?",
				group.heroes[1].personnalite if group.heroes.size() > 1 else "?",
				group.heroes[2].personnalite if group.heroes.size() > 2 else "?",
			]
		)


func _check_legacy_and_invalid() -> void:
	## Ancien save sans champ personnalites → pacifiste.
	var legacy := {
		"version": 1,
		"step": 0,
		"docks_theme": 0,
	}
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file = null
	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load legacy sans personnalites")
		return
	_ok("load legacy sans personnalites")
	var all_pacifiste := true
	for entry in _gs.get("player_groups") as Array:
		for h in entry.heroes:
			if str(h.personnalite) != "pacifiste":
				all_pacifiste = false
	if all_pacifiste:
		_ok("legacy → personnalite pacifiste")
	else:
		_fail("legacy → personnalite pacifiste")

	## Valeur invalide → pacifiste.
	var bad := {
		"version": 1,
		"step": 0,
		"docks_theme": 0,
		"personnalites": [["zzz", "brute", "garde"]],
	}
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(bad))
	file = null
	loaded = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load personnalite invalide")
		return
	var group: Variant = _gs.get("player_groups")[0]
	## Groupe départ = 1 héros : seule la 1re valeur s'applique ; les extras sont ignorées.
	if group.heroes.size() == 1 and str(group.heroes[0].personnalite) == "pacifiste":
		_ok("invalide → pacifiste, valeurs en trop ignorées")
	else:
		_fail(
			"invalide → pacifiste (size=%d got %s)"
			% [group.heroes.size(), group.heroes[0].personnalite if group.heroes.size() > 0 else "?"]
		)


func _check_restart_resets() -> void:
	var group: Variant = _gs.get("player_groups")[0]
	group.heroes[0].personnalite = "psycho"
	_gs.call("restart_campaign")
	group = _gs.get("player_groups")[0]
	var ok := true
	for h in group.heroes:
		if str(h.personnalite) != "pacifiste":
			ok = false
	if ok:
		_ok("restart → personnalite pacifiste")
	else:
		_fail("restart → personnalite pacifiste")
