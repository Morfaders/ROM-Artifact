extends SceneTree

## Dialogues Moine / Vampire après B00010–B00011 (et C00025–C00026).
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_dialogues_moine_escalier_save.json"
const TEST_SETTINGS := "user://test_dialogues_moine_escalier_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const MISSION_EXPECTED: Array[Dictionary] = [
	{"speaker": "monk", "text": "You must take them to the dock.", "voice": "res://assets/audio/voices/escalier_P1.mp3"},
	{"speaker": "vampire", "text": "Who is supposed to bring the prince?", "voice": "res://assets/audio/voices/escalier_P7.mp3"},
	{"speaker": "monk", "text": "Don't, don't pry on that.", "voice": "res://assets/audio/voices/escalier_P12_pry.mp3"},
]

const NAT_EXPECTED: Array[Dictionary] = [
	{"speaker": "monk", "text": "The young prince must hide.", "voice": "res://assets/audio/voices/escalier_E1_hide.mp3"},
	{"speaker": "monk", "text": "He will have a double. I found her myself, in the lower city.", "voice": "res://assets/audio/voices/escalier_E2.mp3"},
	{"speaker": "monk", "text": "She is a believer, and she'll follow the lord's voice through you.", "voice": "res://assets/audio/voices/escalier_E3.mp3"},
	{"speaker": "vampire", "text": "Them? Isn't the double supposed to replace him?", "voice": "res://assets/audio/voices/escalier_P2.mp3"},
	{"speaker": "monk", "text": "I only found her yesterday.", "voice": "res://assets/audio/voices/escalier_P3.mp3"},
	{"speaker": "monk", "text": "She needs to learn more about the prince, and she needs to learn the basics.", "voice": "res://assets/audio/voices/escalier_P4.mp3"},
	{"speaker": "monk", "text": "I'm counting on you for that.", "voice": "res://assets/audio/voices/escalier_P5_counting.mp3"},
]

const VOICE_FILES: Array[String] = [
	"res://assets/audio/voices/escalier_P1.mp3",
	"res://assets/audio/voices/escalier_P7.mp3",
	"res://assets/audio/voices/escalier_P12_pry.mp3",
	"res://assets/audio/voices/escalier_E1_hide.mp3",
	"res://assets/audio/voices/escalier_E2.mp3",
	"res://assets/audio/voices/escalier_E3.mp3",
	"res://assets/audio/voices/escalier_P2.mp3",
	"res://assets/audio/voices/escalier_P3.mp3",
	"res://assets/audio/voices/escalier_P4.mp3",
	"res://assets/audio/voices/escalier_P5_counting.mp3",
]

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _main: Control = null
var _got_effect: String = ""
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
	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)

	if _mm != null:
		_saved_settings_path = str(_mm.get("settings_path"))
		_mm.set("settings_path", TEST_SETTINGS)

	_check_mission_lines()
	_check_nat_lines()
	_check_helper()
	_check_voice_files()
	_check_game_state_signals()
	await _check_main_sequences()
	_check_real_files_untouched()
	_finish()


func _cleanup() -> void:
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


func _check_line_set(lines: Array, expected: Array[Dictionary], label: String) -> void:
	if lines.size() != expected.size():
		_fail("%s : %d répliques (got %d)" % [label, expected.size(), lines.size()])
		return
	_ok("%s : %d répliques" % [label, expected.size()])
	var all_ok: bool = true
	for i in range(expected.size()):
		var got: Variant = lines[i]
		if typeof(got) != TYPE_DICTIONARY:
			_fail("%s[%d] : dictionnaire" % [label, i])
			all_ok = false
			continue
		var entry: Dictionary = got as Dictionary
		var want: Dictionary = expected[i]
		var speaker_ok: bool = str(entry.get("speaker", "")) == str(want.get("speaker", ""))
		var text_ok: bool = str(entry.get("text", "")) == str(want.get("text", ""))
		var voice_ok: bool = str(entry.get("voice", "")) == str(want.get("voice", ""))
		if speaker_ok and text_ok and voice_ok:
			_ok("%s[%d] locuteur/texte/voix" % [label, i])
		else:
			all_ok = false
			_fail(
				"%s[%d] speaker=%s text=%s voice=%s"
				% [label, i, str(entry.get("speaker", "")), str(entry.get("text", "")), str(entry.get("voice", ""))]
			)
	if all_ok:
		_ok("%s : textes, locuteurs et chemins exacts" % label)


func _check_mission_lines() -> void:
	_check_line_set(DialogueLines.stairway_ask_mission_lines(), MISSION_EXPECTED, "stairway_ask_mission_lines")


func _check_nat_lines() -> void:
	_check_line_set(DialogueLines.stairway_ask_nat_lines(), NAT_EXPECTED, "stairway_ask_nat_lines")


func _check_helper() -> void:
	var mission: Array = DialogueLines.stairway_monk_dialogue_lines("stairway_ask_mission")
	var nat: Array = DialogueLines.stairway_monk_dialogue_lines("stairway_ask_nat")
	var other: Array = DialogueLines.stairway_monk_dialogue_lines("other")
	if mission.size() == 3 and str((mission[0] as Dictionary).get("text", "")) == "You must take them to the dock.":
		_ok("helper stairway_ask_mission")
	else:
		_fail("helper stairway_ask_mission")
	if nat.size() == 7 and str((nat[0] as Dictionary).get("text", "")) == "The young prince must hide.":
		_ok("helper stairway_ask_nat")
	else:
		_fail("helper stairway_ask_nat")
	if other.is_empty():
		_ok("helper effect_id inconnu → []")
	else:
		_fail("helper effect_id inconnu → []")


func _check_voice_files() -> void:
	var all_ok: bool = true
	for path in VOICE_FILES:
		if not FileAccess.file_exists(path):
			_fail("fichier voix absent : %s" % path)
			all_ok = false
			continue
		var stream: Resource = load(path)
		if stream is AudioStream:
			_ok("AudioStream %s" % path.get_file())
		else:
			_fail("AudioStream invalide : %s" % path)
			all_ok = false
	if all_ok:
		_ok("10 MP3 présents et chargés en AudioStream")


func _on_stairway_monk_dialogue_requested(effect_id: String) -> void:
	_got_effect = effect_id


func _find_card(step: int, card_id: String) -> Variant:
	for card in LocationDecks.build_hand(step):
		if card != null and str(card.id) == card_id:
			return card
	return null


func _play_card_and_expect_signal(step: int, card_id: String, effect_id: String) -> void:
	_got_effect = ""
	var card: Variant = _find_card(step, card_id)
	if card == null:
		_fail("%s : carte introuvable" % card_id)
		return
	var result: Dictionary = _gs.call("activate_card", card) as Dictionary
	var message: String = str(result.get("message", ""))
	if bool(result.get("ok", false)) and message.ends_with("question asked"):
		_ok("%s : message question asked" % card_id)
	else:
		_fail("%s : message (ok=%s msg=%s)" % [card_id, str(result.get("ok", false)), message])
	if _got_effect == effect_id:
		_ok("%s : signal %s" % [card_id, effect_id])
	else:
		_fail("%s : signal %s (got=%s)" % [card_id, effect_id, _got_effect])


func _check_game_state_signals() -> void:
	if not _gs.has_signal("stairway_monk_dialogue_requested"):
		_fail("signal stairway_monk_dialogue_requested")
		return
	_ok("signal stairway_monk_dialogue_requested")
	if not _gs.stairway_monk_dialogue_requested.is_connected(_on_stairway_monk_dialogue_requested):
		_gs.stairway_monk_dialogue_requested.connect(_on_stairway_monk_dialogue_requested)

	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_play_card_and_expect_signal(_gs.Step.STAIRWAY, "B00010", "stairway_ask_mission")

	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_play_card_and_expect_signal(_gs.Step.STAIRWAY, "B00011", "stairway_ask_nat")

	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	_play_card_and_expect_signal(_gs.Step.WATER_CHAMBER, "C00025", "stairway_ask_mission")

	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	_play_card_and_expect_signal(_gs.Step.WATER_CHAMBER, "C00026", "stairway_ask_nat")

	if _gs.stairway_monk_dialogue_requested.is_connected(_on_stairway_monk_dialogue_requested):
		_gs.stairway_monk_dialogue_requested.disconnect(_on_stairway_monk_dialogue_requested)


func _dialogue() -> Control:
	if _main == null:
		return null
	var bubble: Control = _main.get_node_or_null("%DialogueBubble") as Control
	if bubble == null:
		bubble = _main.find_child("DialogueBubble", true, false) as Control
	return bubble


func _body_text() -> String:
	var bubble: Control = _dialogue()
	if bubble == null:
		return ""
	var body: Label = bubble.get_node_or_null("%BodyLabel") as Label
	if body == null:
		body = bubble.find_child("BodyLabel", true, false) as Label
	if body == null:
		return ""
	return str(body.text)


func _slot_for_hero_id(hero_id: String) -> int:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return -1
	var i: int = 0
	for hero_entry in group.heroes:
		if hero_entry != null and str(hero_entry.id) == hero_id:
			return i
		i += 1
	return -1


func _hero_id_for_speaker(speaker: String) -> String:
	if speaker == "monk":
		return str(_gs.MONK_HERO_ID)
	if speaker == "vampire":
		return str(_gs.TEMP_PLAYER_HERO_ID)
	return ""


func _wait_layout() -> void:
	for _i in range(4):
		await process_frame


func _skip_current_line() -> void:
	var bubble: Control = _dialogue()
	var skip: Button = null
	if bubble != null:
		skip = bubble.find_child("SkipButton", true, false) as Button
	if skip != null:
		skip.pressed.emit()
	elif _main != null and _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	for _i in range(4):
		await process_frame


func _assert_sequence(card_id: String, expected: Array[Dictionary]) -> void:
	for i in range(expected.size()):
		await _wait_layout()
		var bubble: Control = _dialogue()
		var want: Dictionary = expected[i]
		var want_slot: int = _slot_for_hero_id(_hero_id_for_speaker(str(want.get("speaker", ""))))
		var got_slot: int = -999
		if bubble != null and bubble.has_method("get_pointer_slot_index"):
			got_slot = int(bubble.call("get_pointer_slot_index"))
		var active: bool = false
		if bubble != null and bubble.has_method("is_active"):
			active = bool(bubble.call("is_active"))
		elif bubble != null:
			active = bubble.visible
		if active and _body_text() == str(want.get("text", "")) and got_slot == want_slot:
			_ok("%s réplique %d : bulle slot %d « %s »" % [card_id, i, want_slot, str(want.get("text", ""))])
		else:
			_fail(
				"%s réplique %d (active=%s text=%s slot=%s want_slot=%d)"
				% [card_id, i, str(active), _body_text(), str(got_slot), want_slot]
			)
			return
		await _skip_current_line()
	await _wait_layout()
	var bubble_end: Control = _dialogue()
	var still_on: bool = bubble_end != null and bubble_end.visible
	if not still_on:
		_ok("%s : file terminée" % card_id)
	else:
		_fail("%s : file terminée (text=%s)" % [card_id, _body_text()])


func _ensure_main() -> bool:
	if _main != null and is_instance_valid(_main):
		return true
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return false
	_ok("load main.tscn")
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("instantiate main.tscn")
		return false
	_ok("instantiate main.tscn")
	_main.set("settings_path", TEST_SETTINGS)
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main.set_size(Vector2(WINDOW_SIZE))
	await _wait_layout()
	await _wait_layout()
	return true


func _prepare_stairway() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)


func _check_main_sequences() -> void:
	_prepare_stairway()
	if not await _ensure_main():
		return
	await _wait_layout()
	var b10: Variant = _find_card(_gs.Step.STAIRWAY, "B00010")
	var r10: Dictionary = _gs.call("activate_card", b10) as Dictionary
	if bool(r10.get("ok", false)):
		_ok("Main : B00010 jouée")
	else:
		_fail("Main : B00010 jouée (%s)" % str(r10.get("message", "")))
		return
	await _assert_sequence("B00010", MISSION_EXPECTED)

	_prepare_stairway()
	await _wait_layout()
	await _wait_layout()
	var b11: Variant = _find_card(_gs.Step.STAIRWAY, "B00011")
	var r11: Dictionary = _gs.call("activate_card", b11) as Dictionary
	if bool(r11.get("ok", false)):
		_ok("Main : B00011 jouée")
	else:
		_fail("Main : B00011 jouée (%s)" % str(r11.get("message", "")))
		return
	await _assert_sequence("B00011", NAT_EXPECTED)
