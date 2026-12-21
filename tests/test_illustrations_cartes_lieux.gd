extends SceneTree

## Illustrations lieux (B00009–12, C00020–21, C00025–26, C00029, B00018, C00030, Docks) + art conditionnel C00026.

const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const TEST_SAVE := "user://test_illustrations_cartes_lieux_save.json"
const REAL_SAVE := "user://save.json"

const ART_FILES := [
	"res://assets/cards/card_b00009.png",
	"res://assets/cards/card_b00010.png",
	"res://assets/cards/card_b00011.png",
	"res://assets/cards/card_b00012.png",
	"res://assets/cards/card_c00020.png",
	"res://assets/cards/card_c00021.png",
	"res://assets/cards/card_c00025.png",
	"res://assets/cards/card_c00026.png",
	"res://assets/cards/card_c00029.png",
	"res://assets/cards/card_b00018.png",
	"res://assets/cards/card_c00030.png",
	"res://assets/cards/card_reperer_quais.png",
	"res://assets/cards/card_negocier_passage.png",
	"res://assets/cards/card_charger_provisions.png",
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

	_check_textures_exist()
	_check_art_paths_stairway_water_souterrains()
	_check_art_paths_docks()
	_check_c00026_before_b00012()
	_check_c00026_after_b00012()
	_check_c00026_without_initialized_state()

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


func _find(step: Variant, card_id: String) -> Variant:
	for c in LocationDecks.build_hand(step):
		if c != null and str(c.id) == card_id:
			return c
	return null


func _check_textures_exist() -> void:
	var all_ok := true
	for path in ART_FILES:
		if not ResourceLoader.exists(path):
			all_ok = false
			_fail("texture existe : %s" % path)
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			all_ok = false
			_fail("texture charge : %s" % path)
	if all_ok:
		_ok("14 illustrations existent et se chargent en Texture2D")


func _check_art_paths_docks() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.DOCKS)
	var quais: Variant = _find(_gs.Step.DOCKS, "reperer_quais")
	var nego: Variant = _find(_gs.Step.DOCKS, "negocier_passage")
	var charger: Variant = _find(_gs.Step.DOCKS, "charger_provisions")
	var voyage: Variant = _find(_gs.Step.DOCKS, "voyage")
	if (
		quais != null
		and str(quais.art_path) == LocationDecks.ART_REPERER_QUAIS
		and ResourceLoader.exists(LocationDecks.ART_REPERER_QUAIS)
		and (load(LocationDecks.ART_REPERER_QUAIS) as Texture2D) != null
		and nego != null
		and str(nego.art_path) == LocationDecks.ART_NEGOCIER_PASSAGE
		and ResourceLoader.exists(LocationDecks.ART_NEGOCIER_PASSAGE)
		and (load(LocationDecks.ART_NEGOCIER_PASSAGE) as Texture2D) != null
		and charger != null
		and str(charger.art_path) == LocationDecks.ART_CHARGER_PROVISIONS
		and ResourceLoader.exists(LocationDecks.ART_CHARGER_PROVISIONS)
		and (load(LocationDecks.ART_CHARGER_PROVISIONS) as Texture2D) != null
	):
		_ok("art Docks : reperer_quais / negocier_passage / charger_provisions")
	else:
		_fail(
			"art Docks : reperer_quais / negocier_passage / charger_provisions (q=%s n=%s c=%s)"
			% [
				str(quais.art_path) if quais != null else "null",
				str(nego.art_path) if nego != null else "null",
				str(charger.art_path) if charger != null else "null",
			]
		)
	if voyage == null and LocationDecks.next_destination_id(_gs.Step.DOCKS) == "":
		_ok("Docks : aucune carte voyage")
	else:
		_fail("Docks : aucune carte voyage")


func _check_art_paths_stairway_water_souterrains() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")

	var b09: Variant = _find(_gs.Step.STAIRWAY, "fouille_niches")
	var b10: Variant = _find(_gs.Step.STAIRWAY, "B00010")
	var b11: Variant = _find(_gs.Step.STAIRWAY, "B00011")
	var c20: Variant = null
	var c21: Variant = null
	for dcard in LocationDecks.make_stairway_dilemma_cards():
		if dcard != null and str(dcard.id) == "C00020":
			c20 = dcard
		elif dcard != null and str(dcard.id) == "C00021":
			c21 = dcard
	if (
		b09 != null
		and str(b09.art_path) == LocationDecks.ART_B00009
		and b10 != null
		and str(b10.art_path) == LocationDecks.ART_B00010
		and b11 != null
		and str(b11.art_path) == LocationDecks.ART_B00011
	):
		_ok("art Escalier : B00009/10/11")
	else:
		_fail("art Escalier : B00009/10/11")

	if (
		c20 != null
		and str(c20.art_path) == LocationDecks.ART_C00020
		and ResourceLoader.exists(LocationDecks.ART_C00020)
		and (load(LocationDecks.ART_C00020) as Texture2D) != null
	):
		_ok("art Escalier : C00020 Combat")
	else:
		_fail(
			"art Escalier : C00020 Combat (got %s)"
			% (str(c20.art_path) if c20 != null else "null")
		)

	if (
		c21 != null
		and str(c21.art_path) == LocationDecks.ART_C00021
		and ResourceLoader.exists(LocationDecks.ART_C00021)
		and (load(LocationDecks.ART_C00021) as Texture2D) != null
	):
		_ok("art Escalier : C00021 Fuite")
	else:
		_fail(
			"art Escalier : C00021 Fuite (got %s)"
			% (str(c21.art_path) if c21 != null else "null")
		)

	## Fuite → B00012 disponible ; questions encore ouvertes → C00025.
	_gs.set("stairway_combat_fled", true)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var b12: Variant = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var c25: Variant = _find(_gs.Step.WATER_CHAMBER, "C00025")
	if (
		b12 != null
		and str(b12.art_path) == LocationDecks.ART_B00012
		and c25 != null
		and str(c25.art_path) == LocationDecks.ART_C00025
	):
		_ok("art Salle d'eau : B00012, C00025")
	else:
		_fail("art Salle d'eau : B00012, C00025")

	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	_gs.set("souterrains_night_active", false)
	var c29: Variant = _find(_gs.Step.SOUTERRAINS, "C00029")
	var b18: Variant = _find(_gs.Step.SOUTERRAINS, "B00018")
	if (
		c29 != null
		and str(c29.art_path) == LocationDecks.ART_C00029
		and b18 != null
		and str(b18.art_path) == LocationDecks.ART_B00018
	):
		_ok("art Souterrains jour : C00029, B00018")
	else:
		_fail("art Souterrains jour : C00029, B00018")

	_gs.set("souterrains_night_active", true)
	var c30: Variant = _find(_gs.Step.SOUTERRAINS, "C00030")
	if c30 != null and str(c30.art_path) == LocationDecks.ART_C00030:
		_ok("art Souterrains nuit : C00030")
	else:
		_fail("art Souterrains nuit : C00030")


func _check_c00026_before_b00012() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var c26: Variant = _find(_gs.Step.WATER_CHAMBER, "C00026")
	if c26 != null and str(c26.art_path) == LocationDecks.ART_B00011:
		_ok("C00026 avant B00012 → art B00011")
	else:
		_fail(
			"C00026 avant B00012 → art B00011 (got %s)"
			% (str(c26.art_path) if c26 != null else "null")
		)


func _check_c00026_after_b00012() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var groups: Array = _gs.get("player_groups") as Array
	if groups.is_empty():
		_fail("C00026 après B00012 → art C00026 (pas de groupe)")
		return
	var group = groups[0]
	group.used_card_ids["B00012"] = true
	var c26: Variant = _find(_gs.Step.WATER_CHAMBER, "C00026")
	if c26 != null and str(c26.art_path) == LocationDecks.ART_C00026:
		_ok("C00026 après B00012 → art C00026")
	else:
		_fail(
			"C00026 après B00012 → art C00026 (got %s)"
			% (str(c26.art_path) if c26 != null else "null")
		)


func _check_c00026_without_initialized_state() -> void:
	## Repli sûr via _was_card_used si GameState indisponible (pas de crash).
	var gs_node: Node = root.get_node_or_null("/root/GameState")
	if gs_node == null:
		_fail("C00026 sans état initialisé (GameState absent pour le test)")
		return
	root.remove_child(gs_node)
	## Appel hors GameState : _was_card_used → false → art B00011.
	var card: Variant = LocationDecks._make_water_question_nat()
	root.add_child(gs_node)
	gs_node.name = "GameState"
	_gs = gs_node
	if card != null and str(card.art_path) == LocationDecks.ART_B00011:
		_ok("C00026 sans état initialisé → repli B00011, pas de crash")
	else:
		_fail(
			"C00026 sans état initialisé → repli B00011 (got %s)"
			% (str(card.art_path) if card != null else "null")
		)
