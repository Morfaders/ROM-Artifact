extends SceneTree

## Audit exhaustif des voix (cartes + répliques dialogue_lines.gd).
## N'écrit jamais dans user://save.json ni user://settings.cfg.
## Se termine toujours par quit(0) après affichage.

const TEST_SAVE := "user://test_audit_voix_partout_save.json"
const TEST_SETTINGS := "user://test_audit_voix_partout_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")

const GUARDIANS: Array[String] = ["fee", "chouette", "caillou"]
const GUARDIANS_AND_NONE: Array[String] = ["", "fee", "chouette", "caillou"]

const STATUS_OK := "OK"
const STATUS_SILENCE := "SILENCE_VOLONTAIRE"
const STATUS_MISSING := "SANS_VOIX"

var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _real_save_before: Dictionary = {}
var _real_settings_before: Dictionary = {}

var _total: int = 0
var _avec_voix: int = 0
var _silence: int = 0
var _sans_voix: int = 0
var _sans_by_group: Dictionary = {}
var _group_order: Array[String] = []
var _seen_card_keys: Dictionary = {}
var _all_cards: Array = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_real_save_before = _file_snapshot(REAL_SAVE)
	_real_settings_before = _file_snapshot(REAL_SETTINGS)

	_gs = root.get_node_or_null("/root/GameState")
	_mm = root.get_node_or_null("/root/MusicManager")
	if _gs != null:
		_saved_path = str(_gs.get("save_path"))
		_gs.set("save_path", TEST_SAVE)
		if FileAccess.file_exists(TEST_SAVE):
			DirAccess.remove_absolute(TEST_SAVE)
	if _mm != null:
		_saved_settings_path = str(_mm.get("settings_path"))
		_mm.set("settings_path", TEST_SETTINGS)

	print("=== AUDIT VOIX PARTOUT ===")
	_print_bus()
	_collect_all_cards()
	_audit_cards()
	_audit_dialogues()
	_print_report()
	_finish()


func _print_bus() -> void:
	var bus := ""
	if _mm != null and _mm.has_method("guardian_voice_bus"):
		bus = str(_mm.call("guardian_voice_bus"))
	elif _mm != null:
		bus = str(_mm.get("BUS_PAROLES"))
	print("BUS_PAROLES: %s" % bus)
	if _mm != null:
		var player: AudioStreamPlayer = _mm.get("_voice_player") as AudioStreamPlayer
		if player != null:
			print("VOICE_PLAYER_BUS: %s" % player.bus)


func _collect_all_cards() -> void:
	if _gs == null:
		_add_cards_from("Église", ChurchDeck.build_example_hand(), "hand")
		_add_card("Église", LocationDecks.make_fin_du_tour(), "hand")
		_add_cards_from("Escalier / dilemme", LocationDecks.make_stairway_dilemma_cards(), "dilemma")
		for gid in GUARDIANS:
			_add_card("Gardiens", GuardianCards.make_combat_card_for_guardian(gid), "combat")
		return

	_gs.call("restart_campaign")

	_gs.call("set_step", _gs.Step.CHURCH)
	_add_cards_from("Église", LocationDecks.build_hand(_gs.Step.CHURCH), "hand")
	_add_cards_from("Église", ChurchDeck.build_example_hand(), "hand")
	_add_card("Église", LocationDecks.make_fin_du_tour(), "hand")

	_gs.call("set_step", _gs.Step.STAIRWAY)
	_add_cards_from("Escalier", LocationDecks.build_hand(_gs.Step.STAIRWAY), "hand")
	_add_cards_from("Escalier / dilemme", LocationDecks.make_stairway_dilemma_cards(), "dilemma")

	_gs.set("stairway_combat_fled", true)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	_add_cards_from("Salle d'eau", LocationDecks.build_hand(_gs.Step.WATER_CHAMBER), "hand")
	_mark_card_used("B00012")
	_add_cards_from("Salle d'eau", LocationDecks.build_hand(_gs.Step.WATER_CHAMBER), "hand")

	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	_gs.set("souterrains_night_active", false)
	_add_cards_from("Souterrains", LocationDecks.build_hand(_gs.Step.SOUTERRAINS), "hand")
	_mark_card_used("C00030")
	_add_cards_from("Souterrains", LocationDecks.build_hand(_gs.Step.SOUTERRAINS), "hand")

	_gs.set("souterrains_night_active", true)
	_add_cards_from("Souterrains / nuit", LocationDecks.build_hand(_gs.Step.SOUTERRAINS), "hand")
	_add_cards_from("Souterrains / choix veille", LocationDecks.make_night_watch_choice_cards(), "night")
	_add_cards_from("Souterrains / choix vampire", LocationDecks.make_vampire_watch_choice_cards(), "night")

	_gs.set("souterrains_night_active", false)
	_gs.call("set_step", _gs.Step.DOCKS)
	_add_cards_from("Docks", LocationDecks.build_hand(_gs.Step.DOCKS), "hand")

	for gid in GUARDIANS:
		_add_card("Gardiens", GuardianCards.make_combat_card_for_guardian(gid), "combat")
		_gs.set("guardian_id", gid)
		_gs.set("granted_action_card_ids", [GuardianCards.combat_card_id_for_guardian(gid)])
		_gs.call("set_step", _gs.Step.CHURCH)
		_add_cards_from("Église", LocationDecks.build_hand(_gs.Step.CHURCH), "hand")
		_gs.call("set_step", _gs.Step.DOCKS)
		_add_cards_from("Docks", LocationDecks.build_hand(_gs.Step.DOCKS), "hand")

	_gs.set("guardian_id", "")
	_gs.set("granted_action_card_ids", [])


func _mark_card_used(card_id: String) -> void:
	if _gs == null:
		return
	var group: Variant = _gs.call("get_active_group") if _gs.has_method("get_active_group") else null
	if group == null:
		return
	var used: Variant = group.get("used_card_ids")
	if typeof(used) == TYPE_DICTIONARY:
		(used as Dictionary)[card_id] = true


func _add_cards_from(lieu: String, cards: Array, source: String) -> void:
	for entry in cards:
		_add_card(lieu, entry, source)


func _add_card(lieu: String, card: Variant, source: String) -> void:
	if card == null:
		return
	var card_id: String = str(card.get("id"))
	if card_id == "":
		return
	var key: String = "%s|%s|%s" % [lieu, card_id, source]
	if _seen_card_keys.has(key):
		return
	_seen_card_keys[key] = true
	_all_cards.append({
		"lieu": lieu,
		"card": card,
		"source": source,
		"id": card_id,
		"title": str(card.get("name")),
		"type": _card_type_label(card),
	})


func _card_type_label(card: Variant) -> String:
	var type_label := ""
	if card.has_method("type_label"):
		type_label = str(card.call("type_label"))
	var category: int = int(card.get("category"))
	var cat_name: String = _category_name(category)
	if type_label == "":
		return cat_name
	if cat_name == "":
		return type_label
	return "%s / %s" % [type_label, cat_name]


func _category_name(category: int) -> String:
	match category:
		0:
			return "MARCHAND"
		1:
			return "TRAVEL"
		2:
			return "COMBAT"
		3:
			return "UPGRADE"
		4:
			return "TRESOR"
		5:
			return "MYSTERE"
		6:
			return "INTERDICTION"
		_:
			return ""


func _audit_cards() -> void:
	for entry in _all_cards:
		var lieu: String = str(entry["lieu"])
		var card: Variant = entry["card"]
		var source: String = str(entry["source"])
		var card_id: String = str(entry["id"])
		var guardians: Array[String] = GUARDIANS_AND_NONE
		if source == "combat":
			guardians = GUARDIANS_AND_NONE
		for gid in guardians:
			var path: String = _card_voice_path(card, gid, source)
			var label: String = "carte %s | %s | %s | gardien=%s" % [
				card_id,
				str(entry["title"]),
				str(entry["type"]),
				_gid_label(gid),
			]
			_record(lieu, label, path, false)


func _card_voice_path(card: Variant, gid: String, source: String) -> String:
	var card_id: String = str(card.get("id"))
	if source == "dilemma" and (card_id == "C00020" or card_id == "C00021"):
		return DialogueLines.stairway_dilemma_voice_path(card_id, gid)
	return DialogueLines.inspect_card_voice_path(card, gid)


func _audit_dialogues() -> void:
	_audit_guardian_welcome()
	_audit_simple_gid_lines("skeleton_wall_line")
	_audit_location_lines()
	_audit_stairway_dilemma_lines()
	_audit_inspect_card_lines()
	_audit_wizard_lines()


func _audit_guardian_welcome() -> void:
	for gid in GUARDIANS:
		var text: String = DialogueLines.guardian_welcome(gid)
		var path: String = DialogueLines.guardian_welcome_voice_path(gid)
		var voluntary: bool = (gid == "fee" and text.strip_edges() == "") or gid == "caillou"
		var label: String = "guardian_welcome | gardien=%s | texte=%s" % [
			gid,
			_clip(text),
		]
		_record("Dialogues / guardian_welcome", label, path, voluntary)


func _audit_simple_gid_lines(fn_name: String) -> void:
	for gid in GUARDIANS_AND_NONE:
		var text: String = ""
		if fn_name == "skeleton_wall_line":
			text = DialogueLines.skeleton_wall_line(gid)
		if text.strip_edges() == "":
			continue
		var path: String = ""
		if fn_name == "skeleton_wall_line":
			path = DialogueLines.skeleton_wall_voice_path(gid)
		var label: String = "%s | gardien=%s | texte=%s" % [fn_name, _gid_label(gid), _clip(text)]
		_record("Dialogues / %s" % fn_name, label, path, false)


func _audit_location_lines() -> void:
	var steps: Array = []
	if _gs != null:
		steps = [
			[int(_gs.Step.CHURCH), "Église"],
			[int(_gs.Step.STAIRWAY), "Escalier"],
			[int(_gs.Step.WATER_CHAMBER), "Salle d'eau"],
			[int(_gs.Step.SOUTERRAINS), "Souterrains"],
			[int(_gs.Step.DOCKS), "Docks"],
			[-1, "Lieu inconnu"],
		]
	else:
		steps = [[0, "Église"], [1, "Escalier"], [2, "Salle d'eau"], [4, "Souterrains"], [3, "Docks"], [-1, "Lieu inconnu"]]
	for step_entry in steps:
		var step_i: int = int(step_entry[0])
		var lieu_name: String = str(step_entry[1])
		for gid in GUARDIANS_AND_NONE:
			var text: String = DialogueLines.location_line(step_i, gid)
			if text.strip_edges() == "":
				continue
			var label: String = "location_line(%s) | gardien=%s | texte=%s" % [
				lieu_name,
				_gid_label(gid),
				_clip(text),
			]
			_record("Dialogues / location_line", label, "", false)


func _audit_stairway_dilemma_lines() -> void:
	for card_id in ["C00020", "C00021"]:
		for gid in GUARDIANS_AND_NONE:
			var text: String = DialogueLines.stairway_dilemma_guardian_line(card_id, gid)
			if text.strip_edges() == "":
				continue
			var path: String = DialogueLines.stairway_dilemma_voice_path(card_id, gid)
			var label: String = "stairway_dilemma_guardian_line(%s) | gardien=%s | texte=%s" % [
				card_id,
				_gid_label(gid),
				_clip(text),
			]
			_record("Dialogues / stairway_dilemma_guardian_line", label, path, false)


func _audit_inspect_card_lines() -> void:
	var seen: Dictionary = {}
	for entry in _all_cards:
		var card: Variant = entry["card"]
		var card_id: String = str(entry["id"])
		if seen.has(card_id):
			continue
		seen[card_id] = true
		for gid in GUARDIANS_AND_NONE:
			var text: String = DialogueLines.inspect_card_line(card, gid)
			if text.strip_edges() == "":
				continue
			var path: String = DialogueLines.inspect_card_voice_path(card, gid)
			var label: String = "inspect_card_line(%s) | %s | %s | gardien=%s | texte=%s" % [
				card_id,
				str(entry["title"]),
				str(entry["type"]),
				_gid_label(gid),
				_clip(text),
			]
			_record("Dialogues / inspect_card_line", label, path, false)


func _audit_wizard_lines() -> void:
	var lines: Array = DialogueLines.water_chamber_wizard_lines()
	var idx: int = 0
	for raw in lines:
		idx += 1
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw as Dictionary
		var text: String = str(row.get("text", ""))
		if text.strip_edges() == "":
			continue
		var speaker: String = str(row.get("speaker", ""))
		var label: String = "water_chamber_wizard_lines[%d] | speaker=%s | texte=%s" % [
			idx,
			speaker,
			_clip(text),
		]
		_record("Dialogues / water_chamber_wizard_lines", label, "", false)


func _record(group: String, label: String, path: String, voluntary_silence: bool) -> void:
	_total += 1
	var status: String = _classify(path, voluntary_silence)
	if status == STATUS_OK:
		_avec_voix += 1
		return
	if status == STATUS_SILENCE:
		_silence += 1
		return
	_sans_voix += 1
	if not _sans_by_group.has(group):
		_sans_by_group[group] = []
		_group_order.append(group)
	(_sans_by_group[group] as Array).append(label)


func _classify(path: String, voluntary_silence: bool) -> String:
	if _voice_ok(path):
		return STATUS_OK
	if voluntary_silence:
		return STATUS_SILENCE
	return STATUS_MISSING


func _voice_ok(path: String) -> bool:
	var cleaned: String = path.strip_edges()
	if cleaned == "":
		return false
	var exists: bool = ResourceLoader.exists(cleaned) or FileAccess.file_exists(cleaned)
	if not exists:
		return false
	var stream: Resource = load(cleaned)
	return stream is AudioStream


func _print_report() -> void:
	print("TOTAL: %d" % _total)
	print("AVEC_VOIX: %d" % _avec_voix)
	print("SILENCE_VOLONTAIRE: %d" % _silence)
	print("SANS_VOIX: %d" % _sans_voix)
	print("")
	print("=== SANS_VOIX ===")
	if _sans_voix == 0:
		print("(aucune)")
		return
	for group in _group_order:
		print("")
		print("## %s" % group)
		var rows: Array = _sans_by_group[group] as Array
		for row in rows:
			print("  - %s" % str(row))


func _gid_label(gid: String) -> String:
	if gid.strip_edges() == "":
		return "sans"
	return gid


func _clip(text: String) -> String:
	var cleaned: String = text.strip_edges().replace("\n", " ")
	if cleaned == "":
		return "(vide)"
	if cleaned.length() > 72:
		return cleaned.substr(0, 69) + "..."
	return cleaned


func _file_snapshot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "mtime": -1.0}
	return {
		"exists": true,
		"mtime": FileAccess.get_modified_time(path),
	}


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	var save_after: Dictionary = _file_snapshot(REAL_SAVE)
	var settings_after: Dictionary = _file_snapshot(REAL_SETTINGS)
	if (
		_real_save_before["exists"] != save_after["exists"]
		or _real_save_before["mtime"] != save_after["mtime"]
	):
		print("WARN: user://save.json a changé pendant l'audit")
	if (
		_real_settings_before["exists"] != settings_after["exists"]
		or _real_settings_before["mtime"] != settings_after["mtime"]
	):
		print("WARN: user://settings.cfg a changé pendant l'audit")
	quit(0)
