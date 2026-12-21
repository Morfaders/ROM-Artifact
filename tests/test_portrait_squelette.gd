extends SceneTree

## Portrait dédié du Squelette (C00020) : profil ennemi + fichier, carte action inchangée.

const EnemyProfilesScript := preload("res://scripts/combat/enemy_profiles.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")

const EXPECTED_PORTRAIT := "res://assets/portraits/squelette.png"
const EXPECTED_CARD_ART := "res://assets/cards/card_c00020.png"
const TEST_SAVE := "user://test_portrait_squelette_save.json"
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

	_check_profile_portrait_path()
	_check_portrait_file_exists()
	_check_card_art_unchanged()
	_check_combat_crop()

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


func _check_profile_portrait_path() -> void:
	var p: Dictionary = EnemyProfilesScript.profile("squelette")
	var got: String = str(p.get("portrait_path", ""))
	if got == EXPECTED_PORTRAIT:
		_ok("profil squelette portrait_path")
	else:
		_fail("profil squelette portrait_path (got %s)" % got)
	var vit: float = float(p.get("vitalite", 0.0))
	var hp_want: int = 162
	var c_hp: Combatant = EnemyProfilesScript.make_combatant("squelette", "enemy_squelette_hp")
	if vit == 54.0 and c_hp != null and int(c_hp.max_hp) == hp_want and int(c_hp.hp) == hp_want:
		_ok("squelette PV x3 : Vit 54 / 162 PV")
	else:
		_fail(
			"squelette PV x3 : Vit 54 / 162 PV (vit=%s hp=%s)"
			% [str(vit), str(c_hp.max_hp) if c_hp != null else "null"]
		)

	var c: Combatant = EnemyProfilesScript.make_combatant("squelette", "enemy_squelette")
	if c != null and c.portrait_path == EXPECTED_PORTRAIT:
		_ok("combatant squelette portrait_path")
	else:
		var got_c: String = c.portrait_path if c != null else "<null>"
		_fail("combatant squelette portrait_path (got %s)" % got_c)

	var enemies: Array = EnemyProfilesScript.enemies_for_combat_card("C00020")
	if (
		enemies.size() == 1
		and enemies[0] != null
		and str((enemies[0] as Combatant).portrait_path) == EXPECTED_PORTRAIT
	):
		_ok("enemies_for_combat_card C00020 portrait_path")
	else:
		_fail("enemies_for_combat_card C00020 portrait_path")


func _check_portrait_file_exists() -> void:
	var on_disk: bool = FileAccess.file_exists(EXPECTED_PORTRAIT)
	var in_res: bool = ResourceLoader.exists(EXPECTED_PORTRAIT)
	if on_disk or in_res:
		_ok("fichier portrait squelette existe")
	else:
		_fail("fichier portrait squelette existe")
		return
	var tex: Texture2D = load(EXPECTED_PORTRAIT) as Texture2D
	if tex != null and tex.get_width() == 768 and tex.get_height() == 1152:
		_ok("portrait squelette Texture2D 768x1152")
	else:
		var w: int = tex.get_width() if tex != null else -1
		var h: int = tex.get_height() if tex != null else -1
		_fail("portrait squelette Texture2D (got %dx%d)" % [w, h])


func _check_card_art_unchanged() -> void:
	if LocationDecks.ART_C00020 == EXPECTED_CARD_ART:
		_ok("illustration carte C00020 reste card_c00020.png")
	else:
		_fail("illustration carte C00020 (got %s)" % LocationDecks.ART_C00020)
	if ResourceLoader.exists(EXPECTED_CARD_ART) or FileAccess.file_exists(EXPECTED_CARD_ART):
		_ok("fichier card_c00020.png intact")
	else:
		_fail("fichier card_c00020.png intact")


func _check_combat_crop() -> void:
	var crop: Rect2 = CombatOverlayScript.combat_portrait_crop_region("squelette.png")
	var const_crop: Rect2 = CombatOverlayScript.COMBAT_PORTRAIT_CROPS.get(
		"squelette.png", Rect2()
	) as Rect2
	if crop == Rect2(0, 0, 768, 768) and const_crop == Rect2(0, 0, 768, 768):
		_ok("squelette.png cadrage Rect2(0, 0, 768, 768)")
	else:
		_fail("squelette.png cadrage (crop=%s const=%s)" % [crop, const_crop])
	if CombatOverlayScript._is_tall_combat_card(EXPECTED_PORTRAIT):
		_ok("squelette.png traité comme portrait combat 2:3")
	else:
		_fail("squelette.png traité comme portrait combat 2:3")
