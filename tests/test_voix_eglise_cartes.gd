extends SceneTree

## Voix Église / cartes gardien : mapping, silence Fée/Caillou à l'accueil, C00020/C00021 intacts.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const TEST_SAVE := "user://test_voix_eglise_cartes_save.json"
const TEST_SETTINGS := "user://test_voix_eglise_cartes_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const WINDOW_SIZE := Vector2i(1280, 720)

const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const EXPECTED_CHOICE_VOICES: Dictionary = {
	"priere_collective": "res://assets/audio/voices/card_fee_intro_Eve.mp3",
	"marche_forcee": "res://assets/audio/voices/card_caillou_intro_Helios.mp3",
	"veillee": "res://assets/audio/voices/card_chouette_intro_Altair.mp3",
}

const EXPECTED_COMBAT_VOICES: Dictionary = {
	"fee": "res://assets/audio/voices/card_fee_combat_Eve.mp3",
	"chouette": "res://assets/audio/voices/card_chouette_combat_Altair.mp3",
	"caillou": "res://assets/audio/voices/card_caillou_combat_Helios.mp3",
}

const EXPECTED_REPAS_VOICES: Dictionary = {
	"fee": "res://assets/audio/voices/card_repas_Eve.mp3",
	"chouette": "res://assets/audio/voices/card_repas_Altair.mp3",
	"caillou": "res://assets/audio/voices/card_repas_Helios.mp3",
}

const EXPECTED_STAIRWAY_VOICES: Dictionary = {
	"C00020": {
		"chouette": "res://assets/audio/voices/C00020_combat_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/C00020_combat_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/C00020_combat_fee_Eve.mp3",
	},
	"C00021": {
		"chouette": "res://assets/audio/voices/C00021_flee_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/C00021_flee_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/C00021_flee_fee_Eve.mp3",
	},
}

const CHURCH_VOICE_FILES: Array[String] = [
	"res://assets/audio/voices/card_fee_intro_Eve.mp3",
	"res://assets/audio/voices/card_caillou_intro_Helios.mp3",
	"res://assets/audio/voices/card_chouette_intro_Altair.mp3",
	"res://assets/audio/voices/welcome_chouette_Altair.mp3",
	"res://assets/audio/voices/card_fee_combat_Eve.mp3",
	"res://assets/audio/voices/card_chouette_combat_Altair.mp3",
	"res://assets/audio/voices/card_caillou_combat_Helios.mp3",
	"res://assets/audio/voices/card_repas_Eve.mp3",
	"res://assets/audio/voices/card_repas_Altair.mp3",
	"res://assets/audio/voices/card_repas_Helios.mp3",
]

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _main: Control = null
var _real_save_before: Dictionary = {}
var _real_settings_before: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = WINDOW_SIZE
	DisplayServer.window_set_size(WINDOW_SIZE)
	await process_frame

	_real_save_before = _file_snapshot(REAL_SAVE)
	_real_settings_before = _file_snapshot(REAL_SETTINGS)

	_gs = root.get_node_or_null("/root/GameState")
	if _gs == null:
		_fail("GameState autoload")
		_finish()
		return
	_ok("GameState autoload")

	_mm = root.get_node_or_null("/root/MusicManager")
	if _mm == null:
		_fail("MusicManager autoload")
		_finish()
		return
	_ok("MusicManager autoload")

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	_saved_settings_path = str(_mm.get("settings_path"))
	_mm.set("settings_path", TEST_SETTINGS)

	_check_voice_mapping()
	_check_welcome_silence()
	_check_stairway_voices_intact()
	_check_voice_assets()
	_check_headless_playback()
	await _check_church_inspect_wires_voice()
	_check_real_files_untouched()
	_finish()


func _finish() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _file_snapshot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "mtime": -1.0}
	return {
		"exists": true,
		"mtime": FileAccess.get_modified_time(path),
	}


func _check_real_files_untouched() -> void:
	var save_after: Dictionary = _file_snapshot(REAL_SAVE)
	var settings_after: Dictionary = _file_snapshot(REAL_SETTINGS)
	if (
		_real_save_before["exists"] == save_after["exists"]
		and _real_save_before["mtime"] == save_after["mtime"]
	):
		_ok("real user://save.json untouched")
	else:
		_fail("real user://save.json untouched")
	if (
		_real_settings_before["exists"] == settings_after["exists"]
		and _real_settings_before["mtime"] == settings_after["mtime"]
	):
		_ok("real user://settings.cfg untouched")
	else:
		_fail("real user://settings.cfg untouched")


func _church_card(card_id: String) -> Variant:
	for card in ChurchDeck.build_example_hand():
		if card != null and str(card.id) == card_id:
			return card
	return null


func _check_voice_mapping() -> void:
	for card_id in EXPECTED_CHOICE_VOICES.keys():
		var card: Variant = _church_card(str(card_id))
		var got: String = DialogueLines.inspect_card_voice_path(card, "")
		var want: String = str(EXPECTED_CHOICE_VOICES[card_id])
		if got == want:
			_ok("voix choix gardien %s" % card_id)
		else:
			_fail("voix choix gardien %s (got=%s want=%s)" % [card_id, got, want])

	for gid in ["fee", "chouette", "caillou"]:
		var combat: Variant = GuardianCards.make_combat_card_for_guardian(gid)
		var got_combat: String = DialogueLines.inspect_card_voice_path(combat, gid)
		var want_combat: String = str(EXPECTED_COMBAT_VOICES[gid])
		if got_combat == want_combat:
			_ok("voix combat gardien %s" % gid)
		else:
			_fail("voix combat gardien %s (got=%s want=%s)" % [gid, got_combat, want_combat])

		var repas: Variant = ChurchDeck.make_repas()
		var got_repas: String = DialogueLines.inspect_card_voice_path(repas, gid)
		var want_repas: String = str(EXPECTED_REPAS_VOICES[gid])
		if got_repas == want_repas:
			_ok("voix repas %s" % gid)
		else:
			_fail("voix repas %s (got=%s want=%s)" % [gid, got_repas, want_repas])

	var repas_none: String = DialogueLines.inspect_card_voice_path(ChurchDeck.make_repas(), "")
	if repas_none == "":
		_ok("voix repas sans gardien : silence")
	else:
		_fail("voix repas sans gardien : silence (got=%s)" % repas_none)

	var gourde: String = DialogueLines.inspect_card_voice_path(ChurchDeck.make_gourde(), "fee")
	if gourde == "res://assets/audio/voices/card_gourde_fee_Eve.mp3":
		_ok("voix gourde fee : Eve")
	else:
		_fail("voix gourde fee : Eve (got=%s)" % gourde)


func _check_welcome_silence() -> void:
	if DialogueLines.guardian_welcome_voice_path("chouette") == "res://assets/audio/voices/welcome_chouette_Altair.mp3":
		_ok("welcome chouette : voix Altair")
	else:
		_fail("welcome chouette : voix Altair (got=%s)" % DialogueLines.guardian_welcome_voice_path("chouette"))
	if DialogueLines.guardian_welcome_voice_path("fee") == "":
		_ok("welcome fee : silence")
	else:
		_fail("welcome fee : silence (got=%s)" % DialogueLines.guardian_welcome_voice_path("fee"))
	if DialogueLines.guardian_welcome_voice_path("caillou") == "":
		_ok("welcome caillou : silence")
	else:
		_fail("welcome caillou : silence (got=%s)" % DialogueLines.guardian_welcome_voice_path("caillou"))
	if DialogueLines.guardian_welcome("fee") == "":
		_ok("guardian_welcome fee texte inchangé (vide)")
	else:
		_fail("guardian_welcome fee texte (got=%s)" % DialogueLines.guardian_welcome("fee"))
	if DialogueLines.guardian_welcome("chouette") == "Hoot. I will keep watch with you.":
		_ok("guardian_welcome chouette texte inchangé")
	else:
		_fail("guardian_welcome chouette texte")
	if DialogueLines.guardian_welcome("caillou") == "":
		_ok("guardian_welcome caillou texte vide")
	else:
		_fail("guardian_welcome caillou texte (got=%s)" % DialogueLines.guardian_welcome("caillou"))


func _check_stairway_voices_intact() -> void:
	for card_id in ["C00020", "C00021"]:
		var by_guardian: Dictionary = EXPECTED_STAIRWAY_VOICES[card_id] as Dictionary
		for gid in ["chouette", "fee", "caillou"]:
			var path: String = DialogueLines.stairway_dilemma_voice_path(card_id, gid)
			var want: String = str(by_guardian[gid])
			if path == want:
				_ok("C00020/C00021 voix intacte %s / %s" % [card_id, gid])
			else:
				_fail("C00020/C00021 voix %s / %s (got=%s want=%s)" % [card_id, gid, path, want])
			if FileAccess.file_exists(want):
				_ok("asset Escalier existant %s" % want)
			else:
				_fail("asset Escalier existant %s" % want)
		var inspect_path: String = DialogueLines.inspect_card_voice_path(
			LocationDecks._make_stairway_combat() if card_id == "C00020" else LocationDecks._make_stairway_flee(),
			"fee"
		)
		if inspect_path == "":
			_ok("inspect_card_voice_path %s hors dilemme : vide" % card_id)
		else:
			_fail("inspect_card_voice_path %s hors dilemme : vide (got=%s)" % [card_id, inspect_path])


func _check_voice_assets() -> void:
	for path in CHURCH_VOICE_FILES:
		if FileAccess.file_exists(path):
			_ok("asset voix existant %s" % path)
		else:
			_fail("asset voix existant %s" % path)
		var stream: Resource = null
		if ResourceLoader.exists(path):
			stream = load(path)
		if stream is AudioStream:
			_ok("asset voix chargeable %s" % path)
		else:
			_fail("asset voix chargeable %s" % path)
		if FileAccess.file_exists(path + ".import"):
			_ok("import voix %s" % path)
		else:
			_fail("import voix %s" % path)


func _check_headless_playback() -> void:
	if not _mm.has_method("play_guardian_voice"):
		_fail("play_guardian_voice exists")
		return
	_ok("play_guardian_voice exists")
	_mm.call("play_guardian_voice", DialogueLines.inspect_card_voice_path(_church_card("veillee"), ""))
	_mm.call("play_guardian_voice", DialogueLines.guardian_welcome_voice_path("chouette"))
	if _mm.has_method("stop_guardian_voice"):
		_mm.call("stop_guardian_voice")
		_ok("stop_guardian_voice after play")
	else:
		_fail("stop_guardian_voice exists")
	var player: AudioStreamPlayer = _mm.get("_voice_player") as AudioStreamPlayer
	if player != null and not player.playing:
		_ok("headless : aucune lecture voix")
	else:
		_fail("headless : aucune lecture voix")
	if str(_mm.call("guardian_voice_bus")) == "Paroles":
		_ok("guardian_voice_bus == Paroles")
	else:
		_fail("guardian_voice_bus == Paroles")


func _check_church_inspect_wires_voice() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	await process_frame

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("instantiate main.tscn")
		return
	_main.set("settings_path", TEST_SETTINGS)
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main.set_size(Vector2(WINDOW_SIZE))
	for _i in range(8):
		await process_frame

	var loc: Control = _location_screen()
	if loc == null or not loc.has_method("_on_card_clicked"):
		_fail("écran Église / _on_card_clicked")
		return
	_ok("écran Église / _on_card_clicked")

	var fee_card: Variant = _church_card("priere_collective")
	loc.call("_on_card_clicked", fee_card, Rect2())
	await process_frame
	if str(_mm.get("_voice_path")) == "":
		_ok("inspection Fée : pas de lecture en headless")
	else:
		_fail("inspection Fée : pas de lecture en headless (path=%s)" % str(_mm.get("_voice_path")))

	var gourde: Variant = _church_card("gourde")
	loc.call("_on_card_clicked", gourde, Rect2())
	await process_frame
	if str(_mm.get("_voice_path")) == "":
		_ok("inspection Gourde : silence headless")
	else:
		_fail("inspection Gourde : silence headless")

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	await process_frame

	var owl: Variant = _church_card("veillee")
	_gs.call("select_pending_group_action", owl)
	_gs.call("resolve_turn")
	for _j in range(8):
		await process_frame
	if str(_gs.get("guardian_id")) != "chouette":
		_fail("choix Chouette (gid=%s)" % str(_gs.get("guardian_id")))
		return
	_ok("choix Chouette")
	if str(_mm.get("_voice_path")) == "":
		_ok("welcome chouette : pas de lecture en headless")
	else:
		_fail("welcome chouette : pas de lecture en headless (path=%s)" % str(_mm.get("_voice_path")))

	loc = _location_screen()
	if loc != null and loc.has_method("_on_card_clicked"):
		loc.call("_on_card_clicked", ChurchDeck.make_repas(), Rect2())
		await process_frame
		if str(_mm.get("_voice_path")) == "":
			_ok("inspection Repas chouette : pas de lecture en headless")
		else:
			_fail("inspection Repas chouette : pas de lecture en headless")
		var combat: Variant = GuardianCards.make_combat_card_for_guardian("chouette")
		if combat != null:
			loc.call("_on_card_clicked", combat, Rect2())
			await process_frame
			if str(_mm.get("_voice_path")) == "":
				_ok("inspection Combat chouette : pas de lecture en headless")
			else:
				_fail("inspection Combat chouette : pas de lecture en headless")


func _location_screen() -> Control:
	if _main == null:
		return null
	var host: Control = _main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() <= 0:
		return null
	return host.get_child(0) as Control
