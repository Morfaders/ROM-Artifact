extends SceneTree

## Voix gardiens C00020 / C00021 : mapping textes, assets, bus Paroles.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const TEST_SAVE := "user://test_voix_escalier_c20_c21_save.json"
const TEST_SETTINGS := "user://test_voix_escalier_c20_c21_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const WINDOW_SIZE := Vector2i(1280, 720)

const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")

const EXPECTED_LINES: Dictionary = {
	"C00020": {
		"chouette": "Hoo! Hoo!",
		"caillou": "What's the sound of breaking bones?",
		"fee": "It's three versus one. The odds are in your favor.",
	},
	"C00021": {
		"chouette": "Hoo! Hoo! Hoo!?",
		"caillou": "We can just run? No?",
		"fee": "Pretty sure you're running faster than that skeleton.",
	},
}

const EXPECTED_VOICES: Dictionary = {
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
	_check_voice_assets()
	_check_voice_bus()
	_check_headless_playback()
	_check_skeleton_wall_unchanged()
	await _check_dilemma_inspect_wires_voice()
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


func _check_text_mapping() -> void:
	for card_id in ["C00020", "C00021"]:
		var by_guardian: Dictionary = EXPECTED_LINES[card_id] as Dictionary
		for gid in ["chouette", "fee", "caillou"]:
			var got: String = DialogueLines.stairway_dilemma_guardian_line(card_id, gid)
			var want: String = str(by_guardian[gid])
			if got == want:
				_ok("texte %s / %s" % [card_id, gid])
			else:
				_fail("texte %s / %s (got=%s want=%s)" % [card_id, gid, got, want])
	var skeleton_hand: Variant = LocationDecks._make_stairway_combat()
	if DialogueLines.inspect_card_line(skeleton_hand, "chouette").strip_edges() == "":
		_ok("inspect_card_line C00020 reste vide hors dilemme")
	else:
		_fail("inspect_card_line C00020 reste vide hors dilemme")


func _check_voice_assets() -> void:
	for card_id in ["C00020", "C00021"]:
		var by_guardian: Dictionary = EXPECTED_VOICES[card_id] as Dictionary
		for gid in ["chouette", "fee", "caillou"]:
			var path: String = DialogueLines.stairway_dilemma_voice_path(card_id, gid)
			var want: String = str(by_guardian[gid])
			if path != want:
				_fail("chemin voix %s / %s (got=%s want=%s)" % [card_id, gid, path, want])
				continue
			_ok("chemin voix %s / %s" % [card_id, gid])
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
	var idx: int = AudioServer.get_bus_index("Paroles")
	if idx >= 0:
		_ok("bus Paroles present")
	else:
		_fail("bus Paroles present")


func _check_headless_playback() -> void:
	if not _mm.has_method("play_guardian_voice"):
		_fail("play_guardian_voice exists")
		return
	_ok("play_guardian_voice exists")
	var path: String = DialogueLines.stairway_dilemma_voice_path("C00020", "chouette")
	_mm.call("play_guardian_voice", path)
	_mm.call("play_guardian_voice", DialogueLines.stairway_dilemma_voice_path("C00021", "fee"))
	if _mm.has_method("stop_guardian_voice"):
		_mm.call("stop_guardian_voice")
		_ok("stop_guardian_voice after play")
	else:
		_fail("stop_guardian_voice exists")
	var player: AudioStreamPlayer = _mm.get("_voice_player") as AudioStreamPlayer
	if player != null and not player.playing:
		_ok("headless : aucune lecture voix")
	else:
		_fail("headless : aucune lecture voix (playing=%s)" % str(player.playing if player != null else "null"))
	_mm.call("play_guardian_voice", "")
	_mm.call("play_guardian_voice", "res://assets/audio/voices/missing_clip.mp3")
	_ok("play_guardian_voice chemins vides/manquants : pas d'erreur")


func _check_skeleton_wall_unchanged() -> void:
	if DialogueLines.skeleton_wall_line("chouette") == "Magic bones, fight.":
		_ok("skeleton_wall_line chouette Vague 1")
	else:
		_fail("skeleton_wall_line chouette")
	if DialogueLines.skeleton_wall_line("fee") == "A skeleton hidden inside a wall. Careful, prepare for combat.":
		_ok("skeleton_wall_line fee Vague 1")
	else:
		_fail("skeleton_wall_line fee")
	if DialogueLines.skeleton_wall_line("caillou") == "Should I break this skeleton up?":
		_ok("skeleton_wall_line caillou Vague 1")
	else:
		_fail("skeleton_wall_line caillou")


func _check_dilemma_inspect_wires_voice() -> void:
	_gs.call("restart_campaign")
	_gs.set("guardian_id", "fee")
	_gs.call("set_step", _gs.Step.STAIRWAY)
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

	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	for _j in range(8):
		await process_frame

	var overlay: Control = _main.get("_dilemma_overlay") as Control
	if overlay == null or not overlay.has_method("inspect_card"):
		_fail("dilemme Escalier ouvert")
		return
	_ok("dilemme Escalier ouvert")

	var wall_line: String = DialogueLines.skeleton_wall_line("fee")
	var body: String = _body_text()
	if body == wall_line:
		_ok("mur qui tombe : réplique Squelette avant inspection")
	else:
		_fail("mur qui tombe : réplique Squelette avant inspection (got=%s)" % body)

	var combat: Variant = null
	var flee: Variant = null
	for card in LocationDecks.make_stairway_dilemma_cards():
		if card != null and str(card.id) == "C00020":
			combat = card
		elif card != null and str(card.id) == "C00021":
			flee = card
	overlay.call("inspect_card", combat)
	if overlay.has_method("finish_animation_for_test"):
		overlay.call("finish_animation_for_test")
	await process_frame
	var want_combat: String = DialogueLines.stairway_dilemma_guardian_line("C00020", "fee")
	if _body_text() == want_combat:
		_ok("inspection C00020 : réplique Fée")
	else:
		_fail("inspection C00020 : réplique Fée (got=%s want=%s)" % [_body_text(), want_combat])
	if str(_mm.get("_voice_path")) == "":
		_ok("inspection C00020 : pas de lecture en headless")
	else:
		_fail("inspection C00020 : pas de lecture en headless (path=%s)" % str(_mm.get("_voice_path")))

	overlay.call("inspect_card", flee)
	if overlay.has_method("finish_animation_for_test"):
		overlay.call("finish_animation_for_test")
	await process_frame
	var want_flee: String = DialogueLines.stairway_dilemma_guardian_line("C00021", "fee")
	if _body_text() == want_flee:
		_ok("inspection C00021 : réplique Fée")
	else:
		_fail("inspection C00021 : réplique Fée (got=%s want=%s)" % [_body_text(), want_flee])

	if _gs.has_method("has_pending_dilemma") and bool(_gs.call("has_pending_dilemma")) and flee != null:
		_gs.call("resolve_dilemma_choice", flee)
	_gs.set("stairway_wall_break_force", -1)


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
