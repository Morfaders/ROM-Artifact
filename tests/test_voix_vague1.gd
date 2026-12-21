extends SceneTree

## Voix Vague 1 : Gourde, Voyage Église, Squelette mur, B00009, B00010, B00011.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const TEST_SAVE := "user://test_voix_vague1_save.json"
const TEST_SETTINGS := "user://test_voix_vague1_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const WINDOW_SIZE := Vector2i(1280, 720)

const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const EXPECTED_LINES: Dictionary = {
	"gourde": {
		"chouette": "Food stock.",
		"caillou": "I can store extra food in this.",
		"fee": "You can expand your food reserves with this.",
	},
	"fin_du_tour": {
		"chouette": "Flap.",
		"fee": "You should keep walking.",
		"caillou": "Travel. Next location.",
	},
	"skeleton_wall": {
		"chouette": "Magic bones, fight.",
		"fee": "A skeleton hidden inside a wall. Careful, prepare for combat.",
		"caillou": "Should I break this skeleton up?",
	},
	"fouille_niches": {
		"chouette": "Small human seeking shiny trinket in frail stone wall. Might fall.",
		"caillou": "This small girl following the father priest is trying to find something in the wall. Maybe I should stop her.",
		"fee": "The small girl climbing the wall for shiny thing might fall. But be careful, maybe do something. Maybe stop her.",
	},
	"B00010": {
		"chouette": "Where do we go ?",
		"caillou": "Maybe I should know why, where we're going.",
		"fee": "You should ask where we're going. Aren't you curious where we're going? Because I am.",
	},
	"B00011": {
		"chouette": "Hoot. Small human follows the priest. Who is she?",
		"caillou": "Who is that little girl following us? Maybe I should ask.",
		"fee": "You should ask who the little one is. It helps to know who travels with you.",
	},
}

const EXPECTED_VOICES: Dictionary = {
	"gourde": {
		"chouette": "res://assets/audio/voices/card_gourde_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/card_gourde_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/card_gourde_fee_Eve.mp3",
	},
	"fin_du_tour": {
		"chouette": "res://assets/audio/voices/voyage_eglise_chouette_Altair.mp3",
		"fee": "res://assets/audio/voices/voyage_eglise_fee_Eve.mp3",
		"caillou": "",
	},
	"skeleton_wall": {
		"chouette": "res://assets/audio/voices/skeleton_wall_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/skeleton_wall_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/skeleton_wall_fee_Eve.mp3",
	},
	"fouille_niches": {
		"chouette": "res://assets/audio/voices/B00009_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/B00009_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/B00009_fee_Eve.mp3",
	},
	"B00010": {
		"chouette": "res://assets/audio/voices/B00010_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/B00010_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/B00010_fee_Eve.mp3",
	},
	"B00011": {
		"chouette": "res://assets/audio/voices/B00011_chouette_Altair.mp3",
		"caillou": "res://assets/audio/voices/B00011_caillou_Helios.mp3",
		"fee": "res://assets/audio/voices/B00011_fee_Eve.mp3",
	},
}

const VAGUE1_VOICE_FILES: Array[String] = [
	"res://assets/audio/voices/card_gourde_chouette_Altair.mp3",
	"res://assets/audio/voices/card_gourde_caillou_Helios.mp3",
	"res://assets/audio/voices/card_gourde_fee_Eve.mp3",
	"res://assets/audio/voices/voyage_eglise_chouette_Altair.mp3",
	"res://assets/audio/voices/voyage_eglise_fee_Eve.mp3",
	"res://assets/audio/voices/skeleton_wall_chouette_Altair.mp3",
	"res://assets/audio/voices/skeleton_wall_fee_Eve.mp3",
	"res://assets/audio/voices/skeleton_wall_caillou_Helios.mp3",
	"res://assets/audio/voices/B00009_chouette_Altair.mp3",
	"res://assets/audio/voices/B00009_caillou_Helios.mp3",
	"res://assets/audio/voices/B00009_fee_Eve.mp3",
	"res://assets/audio/voices/B00010_chouette_Altair.mp3",
	"res://assets/audio/voices/B00010_caillou_Helios.mp3",
	"res://assets/audio/voices/B00010_fee_Eve.mp3",
	"res://assets/audio/voices/B00011_chouette_Altair.mp3",
	"res://assets/audio/voices/B00011_caillou_Helios.mp3",
	"res://assets/audio/voices/B00011_fee_Eve.mp3",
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

	_check_text_mapping()
	_check_voice_mapping()
	_check_voice_assets()
	_check_voice_bus()
	_check_headless_playback()
	await _check_inspect_and_wall_wires()
	_check_real_files_untouched()
	_finish()


func _finish() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
		_gs.set("stairway_wall_break_force", -1)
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


func _card_for(card_id: String) -> Variant:
	match card_id:
		"gourde":
			return ChurchDeck.make_gourde()
		"fin_du_tour":
			return LocationDecks.make_fin_du_tour()
		"fouille_niches":
			return LocationDecks._make_stairway_fouille_niches()
		"B00010":
			return LocationDecks._make_stairway_question_mission()
		"B00011":
			return LocationDecks._make_stairway_question_nat()
		_:
			return null


func _inspect_line(card_id: String, gid: String) -> String:
	if card_id == "skeleton_wall":
		return DialogueLines.skeleton_wall_line(gid)
	return DialogueLines.inspect_card_line(_card_for(card_id), gid)


func _voice_path(card_id: String, gid: String) -> String:
	if card_id == "skeleton_wall":
		return DialogueLines.skeleton_wall_voice_path(gid)
	return DialogueLines.inspect_card_voice_path(_card_for(card_id), gid)


func _check_text_mapping() -> void:
	for card_id in EXPECTED_LINES.keys():
		var by_guardian: Dictionary = EXPECTED_LINES[card_id] as Dictionary
		for gid in ["chouette", "fee", "caillou"]:
			var got: String = _inspect_line(str(card_id), str(gid))
			var want: String = str(by_guardian[gid])
			if got == want:
				_ok("texte %s / %s" % [card_id, gid])
			else:
				_fail("texte %s / %s (got=%s want=%s)" % [card_id, gid, got, want])
	var stair_voyage: Variant = LocationDecks.make_voyage("water_chamber")
	if DialogueLines.inspect_card_line(stair_voyage, "chouette") == "Hoot. Travel to the next location.":
		_ok("voyage Escalier chouette : texte existant")
	else:
		_fail("voyage Escalier chouette : texte existant (got=%s)" % DialogueLines.inspect_card_line(stair_voyage, "chouette"))
	if DialogueLines.inspect_card_voice_path(stair_voyage, "chouette") == "":
		_ok("voyage Escalier : pas de voix Vague 1")
	else:
		_fail("voyage Escalier : pas de voix Vague 1 (got=%s)" % DialogueLines.inspect_card_voice_path(stair_voyage, "chouette"))
	if DialogueLines.skeleton_wall_line("") == "A skeleton. This means combat.":
		_ok("skeleton_wall_line sans gardien inchangée")
	else:
		_fail("skeleton_wall_line sans gardien (got=%s)" % DialogueLines.skeleton_wall_line(""))


func _check_voice_mapping() -> void:
	for card_id in EXPECTED_VOICES.keys():
		var by_guardian: Dictionary = EXPECTED_VOICES[card_id] as Dictionary
		for gid in ["chouette", "fee", "caillou"]:
			var got: String = _voice_path(str(card_id), str(gid))
			var want: String = str(by_guardian[gid])
			if got == want:
				_ok("voix %s / %s" % [card_id, gid])
			else:
				_fail("voix %s / %s (got=%s want=%s)" % [card_id, gid, got, want])
		var none_path: String = _voice_path(str(card_id), "")
		if none_path == "":
			_ok("voix %s sans gardien : silence" % card_id)
		else:
			_fail("voix %s sans gardien : silence (got=%s)" % [card_id, none_path])


func _load_voice_stream(path: String) -> Resource:
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is AudioStream:
			return loaded
	## Sans .import (éditeur interdit) : charger le MP3 depuis les octets.
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var mp3 := AudioStreamMP3.new()
	mp3.data = bytes
	return mp3


func _check_voice_assets() -> void:
	for path in VAGUE1_VOICE_FILES:
		if FileAccess.file_exists(path):
			_ok("asset voix existant %s" % path)
		else:
			_fail("asset voix existant %s" % path)
		var stream: Resource = _load_voice_stream(path)
		if stream is AudioStream:
			_ok("asset voix chargeable %s" % path)
		else:
			_fail("asset voix chargeable %s" % path)
		if FileAccess.file_exists(path + ".import"):
			_ok("import voix %s" % path)
		elif FileAccess.file_exists(path) and stream is AudioStream:
			_ok("import voix %s (absent, MP3 lisible sans éditeur)" % path)
		else:
			_fail("import voix %s" % path)


func _check_voice_bus() -> void:
	if str(_mm.get("BUS_PAROLES")) == "Paroles":
		_ok("MusicManager.BUS_PAROLES == Paroles")
	else:
		_fail("MusicManager.BUS_PAROLES == Paroles (got=%s)" % str(_mm.get("BUS_PAROLES")))
	if _mm.has_method("guardian_voice_bus") and str(_mm.call("guardian_voice_bus")) == "Paroles":
		_ok("guardian_voice_bus == Paroles")
	else:
		_fail("guardian_voice_bus == Paroles")
	var player: AudioStreamPlayer = _mm.get("_voice_player") as AudioStreamPlayer
	if player == null:
		_fail("MusicManager._voice_player exists")
		return
	_ok("MusicManager._voice_player exists")
	if player.bus == "Paroles":
		_ok("MusicManager._voice_player.bus == Paroles")
	else:
		_fail("MusicManager._voice_player.bus == Paroles (got '%s')" % player.bus)


func _check_headless_playback() -> void:
	if not _mm.has_method("play_guardian_voice"):
		_fail("play_guardian_voice exists")
		return
	_ok("play_guardian_voice exists")
	_mm.call("play_guardian_voice", DialogueLines.gourde_voice_path("fee"))
	_mm.call("play_guardian_voice", DialogueLines.skeleton_wall_voice_path("chouette"))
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
	_mm.call("play_guardian_voice", "")
	_mm.call("play_guardian_voice", "res://assets/audio/voices/missing_clip.mp3")
	_ok("play_guardian_voice chemins vides/manquants : pas d'erreur")


func _check_inspect_and_wall_wires() -> void:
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

	_gs.set("guardian_id", "fee")
	var loc: Control = _location_screen()
	if loc == null or not loc.has_method("_on_card_clicked"):
		_fail("écran Église / _on_card_clicked")
		return
	_ok("écran Église / _on_card_clicked")

	loc.call("_on_card_clicked", ChurchDeck.make_gourde(), Rect2())
	await process_frame
	if str(_mm.get("_voice_path")) == "":
		_ok("inspection Gourde : pas de lecture en headless")
	else:
		_fail("inspection Gourde : pas de lecture en headless (path=%s)" % str(_mm.get("_voice_path")))
	if _body_text() == DialogueLines.inspect_card_line(ChurchDeck.make_gourde(), "fee"):
		_ok("inspection Gourde : réplique Fée")
	else:
		_fail("inspection Gourde : réplique Fée (got=%s)" % _body_text())

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	await process_frame

	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	loc.call("_on_card_clicked", LocationDecks.make_fin_du_tour(), Rect2())
	await process_frame
	if _body_text() == "You should keep walking.":
		_ok("inspection Voyage Église : réplique Fée")
	else:
		_fail("inspection Voyage Église : réplique Fée (got=%s)" % _body_text())

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame

	_gs.set("guardian_id", "chouette")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	for _j in range(8):
		await process_frame
	loc = _location_screen()
	if loc == null or not loc.has_method("_on_card_clicked"):
		_fail("écran Escalier / _on_card_clicked")
		return
	_ok("écran Escalier / _on_card_clicked")

	var niches: Variant = LocationDecks._make_stairway_fouille_niches()
	loc.call("_on_card_clicked", niches, Rect2())
	await process_frame
	if _body_text() == DialogueLines.inspect_card_line(niches, "chouette"):
		_ok("inspection B00009 : réplique Chouette")
	else:
		_fail("inspection B00009 : réplique Chouette (got=%s)" % _body_text())

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	await process_frame

	var mission: Variant = LocationDecks._make_stairway_question_mission()
	loc.call("_on_card_clicked", mission, Rect2())
	await process_frame
	if _body_text() == DialogueLines.inspect_card_line(mission, "chouette"):
		_ok("inspection B00010 : réplique Chouette")
	else:
		_fail("inspection B00010 : réplique Chouette (got=%s)" % _body_text())

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	await process_frame

	var nat: Variant = LocationDecks._make_stairway_question_nat()
	loc.call("_on_card_clicked", nat, Rect2())
	await process_frame
	if _body_text() == DialogueLines.inspect_card_line(nat, "chouette"):
		_ok("inspection B00011 : réplique Chouette")
	else:
		_fail("inspection B00011 : réplique Chouette (got=%s)" % _body_text())

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame

	_gs.set("guardian_id", "fee")
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	for _k in range(8):
		await process_frame
	var overlay: Control = _main.get("_dilemma_overlay") as Control
	if overlay == null:
		_fail("dilemme Escalier ouvert")
		return
	_ok("dilemme Escalier ouvert")
	var wall_line: String = DialogueLines.skeleton_wall_line("fee")
	if _body_text() == wall_line:
		_ok("mur qui tombe : réplique Squelette Vague 1")
	else:
		_fail("mur qui tombe : réplique Squelette Vague 1 (got=%s want=%s)" % [_body_text(), wall_line])
	if str(_mm.get("_voice_path")) == "":
		_ok("mur qui tombe : pas de lecture en headless")
	else:
		_fail("mur qui tombe : pas de lecture en headless (path=%s)" % str(_mm.get("_voice_path")))

	if _gs.has_method("has_pending_dilemma") and bool(_gs.call("has_pending_dilemma")):
		var flee: Variant = null
		for card in LocationDecks.make_stairway_dilemma_cards():
			if card != null and str(card.id) == "C00021":
				flee = card
		if flee != null:
			_gs.call("resolve_dilemma_choice", flee)
	_gs.set("stairway_wall_break_force", -1)


func _location_screen() -> Control:
	if _main == null:
		return null
	var host: Control = _main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() <= 0:
		return null
	return host.get_child(0) as Control


func _body_text() -> String:
	if _main == null:
		return ""
	var bubble: Control = _main.get_node_or_null("%DialogueBubble") as Control
	if bubble == null:
		bubble = _main.find_child("DialogueBubble", true, false) as Control
	if bubble == null:
		return ""
	var body: Label = bubble.get("body_label") as Label
	if body == null:
		body = bubble.find_child("BodyLabel", true, false) as Label
	if body == null:
		return ""
	return str(body.text)
