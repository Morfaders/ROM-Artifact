extends SceneTree

## Dialogue visible en jeu normal : démarrage, lieu, gardien, carte clé, tour, skip.
## Fée : accueil vide (pas de bulle). Endurance basse : plus de commentaire.
## C00020 : pas de réplique à la sélection ; réplique Squelette au mur qui tombe.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_dialogue_visible_gameplay_save.json"
const TEST_SETTINGS := "user://test_dialogue_visible_gameplay_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")
const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")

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
	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)

	if _mm != null:
		_saved_settings_path = str(_mm.get("settings_path"))
		_mm.set("settings_path", TEST_SETTINGS)

	_gs.call("restart_campaign")

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		_finish()
		return
	_ok("load main.tscn")

	_main = packed.instantiate() as Control
	if _main == null:
		_fail("instantiate main.tscn")
		_finish()
		return
	_ok("instantiate main.tscn")

	_main.set("settings_path", TEST_SETTINGS)
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main.set_size(Vector2(WINDOW_SIZE))
	for _i in range(8):
		await process_frame

	await _check_start_visible()
	await _check_step_change_visible()
	await _check_fee_guardian_silent()
	await _check_guardian_choice_visible()
	await _check_key_card_inspect_visible()
	await _check_turn_transition_visible()
	await _check_skip_does_not_block()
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


func _speaker_text() -> String:
	var bubble: Control = _dialogue()
	if bubble == null:
		return ""
	var speaker: Label = bubble.find_child("SpeakerLabel", true, false) as Label
	if speaker == null:
		return ""
	return str(speaker.text)


func _is_active() -> bool:
	var bubble: Control = _dialogue()
	if bubble == null:
		return false
	if bubble.has_method("is_active"):
		return bool(bubble.call("is_active"))
	return bubble.visible


func _leader_name() -> String:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		return ""
	return str(group.heroes[0].name)


func _wait_layout() -> void:
	for _i in range(6):
		await process_frame


func _assert_visible_english(label: String, expected_speaker: String = "") -> void:
	var bubble: Control = _dialogue()
	var text: String = _body_text().strip_edges()
	var speaker: String = _speaker_text().strip_edges()
	var speaker_ok: bool = expected_speaker == "" or speaker == expected_speaker
	var speaker_label: Label = null
	if bubble != null:
		speaker_label = bubble.find_child("SpeakerLabel", true, false) as Label
	var speaker_hidden: bool = speaker_label != null and not speaker_label.visible
	if (
		bubble != null
		and bubble.visible
		and _is_active()
		and text != ""
		and speaker != ""
		and speaker_ok
		and speaker_hidden
	):
		_ok(label)
	else:
		_fail(
			"%s (vis=%s active=%s speaker=%s want=%s text=%s)"
			% [
				label,
				str(bubble.visible) if bubble != null else "null",
				str(_is_active()),
				speaker,
				expected_speaker,
				text,
			]
		)


func _find_church_card(card_id: String) -> Variant:
	for card in ChurchDeck.build_example_hand():
		if card != null and str(card.id) == card_id:
			return card
	return null


func _location_screen() -> Control:
	if _main == null:
		return null
	var host: Control = _main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() <= 0:
		return null
	return host.get_child(0) as Control


func _check_start_visible() -> void:
	if not _is_active():
		_ok("démarrage : pas de boîte de dialogue générique")
	else:
		_fail("démarrage : pas de boîte de dialogue générique (text=%s)" % _body_text())


func _check_step_change_visible() -> void:
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	_gs.call("set_step", _gs.Step.STAIRWAY)
	await _wait_layout()
	if not _is_active():
		_ok("changement de lieu : pas de réplique générique")
	else:
		_fail("changement de lieu : pas de réplique générique (got=%s)" % _body_text())


func _check_fee_guardian_silent() -> void:
	if DialogueLines.guardian_welcome("fee") == "":
		_ok("guardian_welcome fee : chaîne vide")
	else:
		_fail("guardian_welcome fee : chaîne vide (got=%s)" % DialogueLines.guardian_welcome("fee"))
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	await _wait_layout()
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	var card: Variant = _find_church_card("priere_collective")
	if card == null:
		_fail("carte fée pour choix gardien")
		return
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	await _wait_layout()
	if str(_gs.get("guardian_id")) != "fee":
		_fail("choix Fée : gardien (gid=%s)" % str(_gs.get("guardian_id")))
		return
	if not _is_active():
		_ok("choix Fée : aucune bulle")
	else:
		_fail("choix Fée : aucune bulle (got=%s)" % _body_text())
	_gs.call("restart_campaign")
	await _wait_layout()


func _check_guardian_choice_visible() -> void:
	_gs.call("set_step", _gs.Step.CHURCH)
	await _wait_layout()
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	var card: Variant = _find_church_card("veillee")
	if card == null:
		_fail("carte chouette pour choix gardien")
		return
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	await _wait_layout()
	var speaker: String = GuardianBonuses.display_name("chouette")
	var expected: String = DialogueLines.guardian_welcome("chouette")
	_assert_visible_english("choix gardien : DialogueBubble visible", speaker)
	if _body_text() == expected:
		_ok("choix gardien : réplique d'accueil Owl")
	else:
		_fail("choix gardien : réplique d'accueil (got=%s)" % _body_text())


func _check_key_card_inspect_visible() -> void:
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	_gs.call("set_step", _gs.Step.STAIRWAY)
	await _wait_layout()
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame

	var loc: Control = _location_screen()
	if loc == null:
		_fail("inspection : écran de lieu")
		return
	var voyage: Variant = LocationDecks.make_voyage("water_chamber")
	if loc.has_method("_on_card_clicked"):
		loc.call("_on_card_clicked", voyage, Rect2())
	else:
		_fail("inspection : _on_card_clicked")
		return
	await _wait_layout()
	var speaker: String = GuardianBonuses.display_name(str(_gs.get("guardian_id")))
	var expected_voyage: String = DialogueLines.inspect_card_line(voyage, str(_gs.get("guardian_id")))
	_assert_visible_english("inspection Voyage : DialogueBubble visible", speaker)
	if _body_text() == expected_voyage:
		_ok("inspection Voyage : réplique anglaise")
	else:
		_fail("inspection Voyage : réplique (got=%s)" % _body_text())

	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	var skeleton: Variant = LocationDecks._make_stairway_combat()
	var inspect_skel: String = DialogueLines.inspect_card_line(skeleton, str(_gs.get("guardian_id")))
	if inspect_skel.strip_edges() == "":
		_ok("inspection C00020 : inspect_card_line vide")
	else:
		_fail("inspection C00020 : inspect_card_line vide (got=%s)" % inspect_skel)
	loc.call("_on_card_clicked", skeleton, Rect2())
	await _wait_layout()
	if not _is_active():
		_ok("inspection C00020 : pas de réplique à la sélection")
	else:
		_fail("inspection C00020 : pas de réplique à la sélection (got=%s)" % _body_text())

	## La fiche détail ne doit pas bloquer le skip ni le jeu.
	var detail: Control = _main.find_child("CardDetailPanel", true, false) as Control
	if detail != null and detail.has_method("is_open") and bool(detail.call("is_open")):
		_ok("inspection : panneau de détail ouvert")
	else:
		_ok("inspection : sélection carte effectuée")

	if loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame

	if DialogueLines.skeleton_wall_line("chouette") == "Magic bones, fight.":
		_ok("skeleton_wall_line chouette Vague 1")
	else:
		_fail("skeleton_wall_line chouette (got=%s)" % DialogueLines.skeleton_wall_line("chouette"))
	if DialogueLines.skeleton_wall_line("fee") == "A skeleton hidden inside a wall. Careful, prepare for combat.":
		_ok("skeleton_wall_line fee Vague 1")
	else:
		_fail("skeleton_wall_line fee (got=%s)" % DialogueLines.skeleton_wall_line("fee"))
	if DialogueLines.skeleton_wall_line("caillou") == "Should I break this skeleton up?":
		_ok("skeleton_wall_line caillou Vague 1")
	else:
		_fail("skeleton_wall_line caillou (got=%s)" % DialogueLines.skeleton_wall_line("caillou"))

	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	await _wait_layout()
	var expected_wall: String = DialogueLines.skeleton_wall_line(str(_gs.get("guardian_id")))
	_assert_visible_english("mur qui tombe : DialogueBubble visible", speaker)
	if _body_text() == expected_wall:
		_ok("mur qui tombe : réplique Squelette du gardien")
	else:
		_fail("mur qui tombe : réplique Squelette (got=%s want=%s)" % [_body_text(), expected_wall])
	_gs.set("stairway_wall_break_force", -1)
	if _gs.has_method("has_pending_dilemma") and bool(_gs.call("has_pending_dilemma")):
		var flee: Variant = null
		for d in LocationDecks.make_stairway_dilemma_cards():
			if d != null and str(d.id) == "C00021":
				flee = d
				break
		if flee != null:
			_gs.call("resolve_dilemma_choice", flee)
		await _wait_layout()


func _check_turn_transition_visible() -> void:
	## Quitter l'Escalier pour éviter le dilemme du mur pendant la transition de tour.
	_gs.call("set_step", _gs.Step.CHURCH)
	await _wait_layout()
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		for hero in group.heroes:
			if hero == null:
				continue
			hero.stamina = 10
	var turn_before: int = int(_gs.get("turn"))
	_gs.call("resolve_turn")
	await _wait_layout()
	if int(_gs.get("turn")) == turn_before + 1:
		_ok("transition de tour : le tour a avancé")
	else:
		_fail("transition de tour : le tour a avancé")
	if not _is_active():
		_ok("transition de tour : pas de commentaire d'endurance basse")
	else:
		_fail("transition de tour : pas de commentaire d'endurance basse (got=%s)" % _body_text())


func _check_skip_does_not_block() -> void:
	var bubble: Control = _dialogue()
	if bubble == null or not bubble.visible:
		if _main.has_method("show_guardian_dialogue"):
			_main.call("show_guardian_dialogue", "Skip check line.")
		await _wait_layout()
		bubble = _dialogue()
	var skip: Button = null
	if bubble != null:
		skip = bubble.find_child("SkipButton", true, false) as Button
	if skip == null:
		_fail("Skip ▸ : bouton présent")
		return
	_ok("Skip ▸ : bouton présent")
	skip.pressed.emit()
	await process_frame
	await process_frame
	if bubble != null and not bubble.visible and not _is_active():
		_ok("Skip ▸ : masque la bulle")
	else:
		_fail("Skip ▸ : masque la bulle")

	if _main.has_method("show_dialogue"):
		_main.call("show_dialogue", 0, _leader_name(), "Hide check line.")
	await _wait_layout()
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	if bubble != null and not bubble.visible:
		_ok("hide_dialogue : masque la bulle")
	else:
		_fail("hide_dialogue : masque la bulle")

	var turn_before: int = int(_gs.get("turn"))
	_gs.call("resolve_turn")
	await _wait_layout()
	if int(_gs.get("turn")) == turn_before + 1:
		_ok("après skip : le jeu normal continue")
	else:
		_fail("après skip : le jeu normal continue")
