extends SceneTree

## Playtest 12 points : dialogue, gardiens, end of turn, cinématique, Escalier, Squelette, Salle d'eau.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_playtest_12_points_save.json"
const TEST_SETTINGS := "user://test_playtest_12_points_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"

const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")
const DialogueLines := preload("res://scripts/ui/dialogue_lines.gd")
const DialogueBubbleScript := preload("res://scripts/ui/dialogue_bubble.gd")
const EnemyProfiles := preload("res://scripts/combat/enemy_profiles.gd")
const CinematicOverlayScript := preload("res://scripts/ui/cinematic_overlay.gd")

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_path: String = ""
var _saved_settings_path: String = ""
var _main: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = WINDOW_SIZE
	DisplayServer.window_set_size(WINDOW_SIZE)
	await process_frame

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
	_gs.set("stairway_wall_break_force", 0)

	_check_point_1_dialogue_zone()
	_check_point_9_skeleton_hp()
	_check_point_10_stop_nat_after_skeleton()
	_check_point_11_water_wait_card()
	_check_point_6_church_cinematic_wiring()
	_check_point_8_wall_before_next_turn_card()
	_check_point_12_wait_wizard_prince()

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		_finish()
		return
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("instantiate main.tscn")
		_finish()
		return
	_main.set("settings_path", TEST_SETTINGS)
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main.set_size(Vector2(WINDOW_SIZE))
	await _wait_layout()

	await _check_point_2_start_no_generic_dialogue()
	await _check_point_3_guardian_no_duplicate_dialogue()
	await _check_point_4_guardian_combat_not_large()
	await _check_point_5_single_end_of_turn_pending()
	await _check_point_7_stairway_preselect_keep_walking()
	await _check_point_8_guardian_combat_does_not_replace_keep_walking()
	await _check_point_12_wizard_dialogue_and_advisor()

	_finish()


func _cleanup() -> void:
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


func _wait_layout() -> void:
	for _i in range(8):
		await process_frame


func _location_screen() -> Control:
	if _main == null:
		return null
	var host: Control = _main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() <= 0:
		return null
	return host.get_child(0) as Control


func _hand_ids_visible(loc: Control) -> Array:
	var ids: Array = []
	if loc == null:
		return ids
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	if hand == null or not hand.has_method("get_cards"):
		return ids
	for c in hand.call("get_cards") as Array:
		if c != null:
			ids.append(str(c.id))
	return ids


func _pending_id() -> String:
	if not _gs.has_method("get_pending_group_action"):
		return ""
	var pending: Variant = _gs.call("get_pending_group_action")
	if pending == null:
		return ""
	return str(pending.id)


func _dialogue_active() -> bool:
	if _main == null:
		return false
	var bubble: Control = _main.get_node_or_null("%DialogueBubble") as Control
	if bubble == null:
		bubble = _main.find_child("DialogueBubble", true, false) as Control
	if bubble == null:
		return false
	if bubble.has_method("is_active"):
		return bool(bubble.call("is_active"))
	return bubble.visible


func _body_text() -> String:
	if _main == null:
		return ""
	var bubble: Control = _main.get_node_or_null("%DialogueBubble") as Control
	if bubble == null:
		bubble = _main.find_child("DialogueBubble", true, false) as Control
	if bubble == null:
		return ""
	var body: Label = bubble.get_node_or_null("%BodyLabel") as Label
	if body == null:
		body = bubble.find_child("BodyLabel", true, false) as Label
	return str(body.text) if body != null else ""


func _hero_ids() -> Array:
	var ids: Array = []
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return ids
	for hero in group.heroes:
		if hero != null:
			ids.append(str(hero.id))
	return ids


func _check_point_1_dialogue_zone() -> void:
	var zone_ok: bool = (
		is_equal_approx(float(DialogueBubbleScript.ZONE_LEFT_FRAC), 0.16)
		and is_equal_approx(float(DialogueBubbleScript.ZONE_RIGHT_FRAC), 0.87)
		and is_equal_approx(float(DialogueBubbleScript.ZONE_TOP_FRAC), 0.72)
		and is_equal_approx(float(DialogueBubbleScript.ZONE_BOTTOM_FRAC), 0.85)
		and int(DialogueBubbleScript.BODY_FONT_SIZE) == 26
	)
	if zone_ok:
		_ok("P1 : bulle large, police 26, zone sous la carte au-dessus des portraits")
	else:
		_fail(
			"P1 : bulle large (L=%s R=%s T=%s B=%s font=%s)"
			% [
				str(DialogueBubbleScript.ZONE_LEFT_FRAC),
				str(DialogueBubbleScript.ZONE_RIGHT_FRAC),
				str(DialogueBubbleScript.ZONE_TOP_FRAC),
				str(DialogueBubbleScript.ZONE_BOTTOM_FRAC),
				str(DialogueBubbleScript.BODY_FONT_SIZE),
			]
		)


func _check_point_9_skeleton_hp() -> void:
	var p: Dictionary = EnemyProfiles.profile("squelette")
	var c: Combatant = EnemyProfiles.make_combatant("squelette", "p9")
	if float(p.get("vitalite", 0.0)) == 54.0 and c != null and int(c.max_hp) == 162 and int(c.hp) == 162:
		_ok("P9 : Squelette Vit 54 / 162 PV")
	else:
		_fail("P9 : Squelette Vit 54 / 162 PV (vit=%s hp=%s)" % [str(p.get("vitalite", 0.0)), str(c.max_hp) if c != null else "null"])


func _check_point_10_stop_nat_after_skeleton() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var before: Array = []
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null:
			before.append(str(c.id))
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		group.used_card_ids["C00020"] = true
	var after: Array = []
	for c2 in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c2 != null:
			after.append(str(c2.id))
	if before.has("fouille_niches") and not after.has("fouille_niches"):
		_ok("P10 : Stop Nat retiré après C00020")
	else:
		_fail("P10 : Stop Nat retiré après C00020 (before=%s after=%s)" % [str(before), str(after)])


func _check_point_11_water_wait_card() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var wait_card: CardData = null
	var ids: Array = []
	for c in LocationDecks.build_hand(_gs.Step.WATER_CHAMBER):
		if c != null:
			ids.append(str(c.id))
			if str(c.id) == "water_wait":
				wait_card = c as CardData
	var wait_file: bool = (
		FileAccess.file_exists("res://assets/cards/card_wait.png")
		or ResourceLoader.exists("res://assets/cards/card_wait.png")
	)
	if (
		wait_card != null
		and wait_card.name == "Wait"
		and str(wait_card.art_path) == "res://assets/cards/card_fin_du_tour.png"
		and ids[0] == "water_wait"
	):
		_ok("P11 : carte Wait en Salle d'eau (art Fin du tour, pas d'art Wait dédié=%s)" % str(not wait_file))
	else:
		_fail("P11 : carte Wait (ids=%s art=%s)" % [str(ids), str(wait_card.art_path) if wait_card != null else "null"])


func _check_point_6_church_cinematic_wiring() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var emit_count: Array = [0, ""]
	var cb := func(path: String) -> void:
		emit_count[0] = int(emit_count[0]) + 1
		emit_count[1] = path
	if not _gs.church_end_cinematic_requested.is_connected(cb):
		_gs.church_end_cinematic_requested.connect(cb)
	var card: Variant = LocationDecks.make_fin_du_tour()
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	var church_end_ok: bool = (
		int(emit_count[0]) == 1
		and str(emit_count[1]) == CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and bool(_gs.get("church_end_cinematic_played"))
	)
	if church_end_ok:
		_ok("P6 : fin tour Église émet church_end une fois, avance Escalier")
	else:
		_fail(
			"P6 : fin tour Église (count=%s path=%s step=%s played=%s)"
			% [
				str(emit_count[0]),
				str(emit_count[1]),
				str(_gs.get("current_step")),
				str(_gs.get("church_end_cinematic_played")),
			]
		)

	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	var combat: Variant = null
	for entry in LocationDecks.make_stairway_dilemma_cards():
		if entry != null and str(entry.id) == "C00020":
			combat = entry
			break
	var combat_ok: bool = false
	if combat != null and bool(_gs.call("has_pending_dilemma")):
		var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
		combat_ok = bool(resolved.get("ok", false)) and bool(_gs.call("was_card_used", "C00020"))
	if combat_ok and int(emit_count[0]) == 1:
		_ok("P6 : combat Squelette C00020 ne ré-émet pas church_end")
	else:
		_fail(
			"P6 : combat C00020 (ok=%s count=%s pending=%s)"
			% [str(combat_ok), str(emit_count[0]), str(_gs.call("has_pending_dilemma"))]
		)

	_gs.call("resolve_turn")
	_gs.set("stairway_wall_break_force", 0)
	if _gs.church_end_cinematic_requested.is_connected(cb):
		_gs.church_end_cinematic_requested.disconnect(cb)
	if (
		int(emit_count[0]) == 1
		and str(emit_count[1]) == CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH
		and bool(_gs.get("church_end_cinematic_played"))
	):
		_ok("P6 : end of turn après C00020 ne ré-émet pas church_end")
	else:
		_fail(
			"P6 : cinématique après C00020 (count=%s path=%s played=%s)"
			% [str(emit_count[0]), str(emit_count[1]), str(_gs.get("church_end_cinematic_played"))]
		)


func _check_point_8_wall_before_next_turn_card() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.set("stairway_wall_break_force", 1)
	var turn_before: int = int(_gs.get("turn"))
	var result: Dictionary = _gs.call("resolve_turn") as Dictionary
	var steps: Array = _gs.get("last_turn_resolution_steps") as Array
	var wall_idx: int = steps.find("wall")
	var ok: bool = (
		bool(result.get("dilemma_pending", false))
		and bool(_gs.call("has_pending_dilemma"))
		and wall_idx >= 0
		and int(_gs.get("turn")) == turn_before + 1
		and str(result.get("dilemma_title", "")) == "The wall is collapsing!"
	)
	if ok:
		_ok("P8 : dilemme Wall collapsing résolu dans le tour, étape wall avant clôture")
	else:
		_fail(
			"P8 : wall avant next turn (pending=%s steps=%s turn=%s title=%s)"
			% [
				str(result.get("dilemma_pending", false)),
				str(steps),
				str(_gs.get("turn")),
				str(result.get("dilemma_title", "")),
			]
		)
	_gs.set("stairway_wall_break_force", 0)
	if _gs.has_method("resolve_dilemma_choice"):
		var flee: Variant = null
		for d in LocationDecks.make_stairway_dilemma_cards():
			if d != null and str(d.id) == "C00021":
				flee = d
				break
		if flee != null:
			_gs.call("resolve_dilemma_choice", flee)


func _check_point_12_wait_wizard_prince() -> void:
	_gs.call("restart_campaign")
	_gs.call("recruit_church_allies")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var wait_card: Variant = null
	for c in LocationDecks.build_hand(_gs.Step.WATER_CHAMBER):
		if c != null and str(c.id) == "water_wait":
			wait_card = c
			break
	if wait_card == null:
		_fail("P12 : carte Wait absente")
		return
	_gs.call("select_pending_group_action", wait_card)
	_gs.call("resolve_turn")
	var ids: Array = _hero_ids()
	var wizard_ok: bool = bool(_gs.call("has_water_chamber_wizard_arrived"))
	var prince_ok: bool = ids.has(str(_gs.PRINCE_HERO_ID))
	var monk_gone: bool = not ids.has(str(_gs.MONK_HERO_ID))
	var portrait_ok: bool = (
		ResourceLoader.exists(DialogueLines.WIZARD_PORTRAIT)
		or FileAccess.file_exists(DialogueLines.WIZARD_PORTRAIT)
	)
	var lines: Array = DialogueLines.water_chamber_wizard_lines()
	if wizard_ok and prince_ok and monk_gone and portrait_ok and lines.size() > 0:
		_ok("P12 : Wait → sorcier, Prince à la place du Moine")
	else:
		_fail(
			"P12 : Wait (wizard=%s prince=%s monk_gone=%s portrait=%s lines=%d ids=%s)"
			% [str(wizard_ok), str(prince_ok), str(monk_gone), str(portrait_ok), lines.size(), str(ids)]
		)


func _check_point_2_start_no_generic_dialogue() -> void:
	_gs.call("restart_campaign")
	await _wait_layout()
	if not _dialogue_active():
		_ok("P2 : démarrage sans boîte de dialogue générique")
	else:
		_fail("P2 : démarrage sans boîte de dialogue générique (text=%s)" % _body_text())
	_gs.call("set_step", _gs.Step.STAIRWAY)
	await _wait_layout()
	if not _dialogue_active():
		_ok("P2 : entrée de lieu sans réplique générique")
	else:
		_fail("P2 : entrée de lieu sans réplique générique (text=%s)" % _body_text())


func _check_point_3_guardian_no_duplicate_dialogue() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	await _wait_layout()
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
	var card: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "veillee":
			card = c
			break
	var loc: Control = _location_screen()
	if loc != null and loc.has_method("_on_card_clicked"):
		loc.call("_on_card_clicked", card, Rect2())
	await _wait_layout()
	var inspect_line: String = DialogueLines.inspect_card_line(card, "")
	if not _dialogue_active() or _body_text() != inspect_line:
		_ok("P3 : sélection gardien sans dialogue doublon")
	else:
		_fail("P3 : sélection gardien sans dialogue doublon (text=%s)" % _body_text())
	if loc != null and loc.has_method("_close_card_detail"):
		loc.call("_close_card_detail")
	loc.set("selected_card", null)


func _check_point_4_guardian_combat_not_large() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	var vigil: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "veillee":
			vigil = c
			break
	_gs.call("select_pending_group_action", vigil)
	_gs.call("resolve_turn")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	await _wait_layout()
	_gs.call("resolve_turn")
	await _wait_layout()
	var loc: Control = _location_screen()
	var combat_id: String = GuardianCards.combat_card_id_for_guardian(str(_gs.get("guardian_id")))
	var detail: Control = _main.find_child("CardDetailPanel", true, false) as Control
	var open: bool = detail != null and detail.has_method("is_open") and bool(detail.call("is_open"))
	var selected: Variant = loc.get("selected_card") if loc != null else null
	var selected_id: String = str(selected.id) if selected != null else ""
	if combat_id != "" and not open and selected_id != combat_id and _pending_id() != combat_id:
		_ok("P4 : combat gardien non ouvert en grande fiche quasi vide")
	else:
		_fail(
			"P4 : combat gardien (open=%s selected=%s pending=%s combat=%s)"
			% [str(open), selected_id, _pending_id(), combat_id]
		)

	if loc != null:
		var niches: Variant = null
		for n in LocationDecks.build_hand(_gs.Step.STAIRWAY):
			if n != null and str(n.id) == "fouille_niches":
				niches = n
				break
		if niches != null and loc.has_method("_on_card_clicked"):
			loc.call("_on_card_clicked", niches, Rect2())
			await _wait_layout()
			if detail != null and detail.has_method("finish_open_animation_for_test"):
				detail.call("finish_open_animation_for_test")
			await process_frame
			await process_frame
			var sheet: Control = detail.find_child("SheetPanel", true, false) as Control if detail != null else null
			var preview: Control = detail.find_child("CardPreview", true, false) as Control if detail != null else null
			if sheet != null and preview != null and sheet.size.y + 8.0 < preview.size.y and sheet.size.y >= 180.0:
				_ok("P4 : SheetPanel redimensionnée au contenu (%.1f / carte %.1f)" % [sheet.size.y, preview.size.y])
			else:
				_fail(
					"P4 : SheetPanel hauteur (sheet=%s preview=%s)"
					% [
						str(sheet.size.y) if sheet != null else "null",
						str(preview.size.y) if preview != null else "null",
					]
				)
			if loc.has_method("_close_card_detail"):
				loc.call("_close_card_detail")
			loc.set("selected_card", null)

	await _check_combat_title_and_tight_sheet()


func _open_detail_card(detail: Control, card: Variant) -> void:
	if detail == null or card == null or not detail.has_method("open_card"):
		return
	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame
	detail.call("open_card", card, Rect2(80, 80, 165, 247), 0.0)
	if detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
	await process_frame
	await process_frame
	await process_frame


func _check_combat_title_and_tight_sheet() -> void:
	var detail: Control = _main.find_child("CardDetailPanel", true, false) as Control
	if detail == null:
		_fail("fiche : CardDetailPanel manquant")
		return

	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	await _wait_layout()

	var combat: CardData = GuardianCards.make_combat_card_for_guardian("fee") as CardData
	await _open_detail_card(detail, combat)
	var name_lbl: Label = detail.find_child("NameLabel", true, false) as Label
	if (
		combat != null
		and str(combat.name) == "The Shadow of the Sky"
		and name_lbl != null
		and name_lbl.text == "Combat"
	):
		_ok("fiche combat Fée : titre Combat")
	else:
		_fail(
			"fiche combat Fée : titre Combat (got=%s card=%s)"
			% [
				name_lbl.text if name_lbl != null else "null",
				str(combat.name) if combat != null else "null",
			]
		)

	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var preview: Control = detail.find_child("CardPreview", true, false) as Control
	var short_h: float = sheet.size.y if sheet != null else -1.0
	var card_h: float = preview.size.y if preview != null else -1.0
	if sheet != null and preview != null and short_h < card_h * 0.78:
		_ok("fiche courte : SheetPanel nettement plus bas que la carte (%.1f / %.1f)" % [short_h, card_h])
	else:
		_fail(
			"fiche courte : SheetPanel nettement plus bas que la carte (sheet=%s card=%s)"
			% [str(short_h), str(card_h)]
		)

	if action_btn != null and sheet != null:
		var br: Rect2 = action_btn.get_global_rect()
		var sr: Rect2 = sheet.get_global_rect()
		var inside: bool = (
			br.position.x >= sr.position.x - 0.5
			and br.position.y >= sr.position.y - 0.5
			and br.position.x + br.size.x <= sr.position.x + sr.size.x + 0.5
			and br.position.y + br.size.y <= sr.position.y + sr.size.y + 0.5
		)
		if inside:
			_ok("ActionButton entièrement dans SheetPanel")
		else:
			_fail("ActionButton entièrement dans SheetPanel (btn=%s sheet=%s)" % [str(br), str(sr)])
	else:
		_fail("ActionButton entièrement dans SheetPanel (nœuds manquants)")

	var travel: CardData = LocationDecks.make_voyage("water_chamber") as CardData
	await _open_detail_card(detail, travel)
	name_lbl = detail.find_child("NameLabel", true, false) as Label
	if travel != null and name_lbl != null and name_lbl.text == str(travel.name) and name_lbl.text != "Combat":
		_ok("fiche action non-combat : titre = nom de carte (%s)" % name_lbl.text)
	else:
		_fail(
			"fiche action non-combat : titre = nom de carte (got=%s want=%s)"
			% [name_lbl.text if name_lbl != null else "null", str(travel.name) if travel != null else "null"]
		)

	var guardian: CardData = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "priere_collective":
			guardian = c as CardData
			break
	await _open_detail_card(detail, guardian)
	name_lbl = detail.find_child("NameLabel", true, false) as Label
	if name_lbl != null and name_lbl.text == "Choose a guardian":
		_ok("fiche gardien : titre Choose a guardian")
	else:
		_fail(
			"fiche gardien : titre Choose a guardian (got=%s)"
			% (name_lbl.text if name_lbl != null else "null")
		)

	var long_card := CardData.new(
		"test_long_sheet",
		"Long Description Card",
		CardData.CardType.GROUP_ACTION,
		"Long description",
		"",
		0,
		"",
		"Use",
		CardData.Category.MYSTERE
	)
	long_card.detailed_description = (
		"Line one of a deliberately long description used to size the card sheet.\n"
		+ "Line two continues the same wrapped block of flavour text for measurement.\n"
		+ "Line three keeps adding vertical space so the sheet must grow with content.\n"
		+ "Line four is another full sentence that should occupy its own wrapped row.\n"
		+ "Line five repeats the pattern so the panel cannot stay at the short height.\n"
		+ "Line six makes the comparison against the compact combat card unmistakable.\n"
		+ "Line seven is still visible and must be counted in the fitted sheet height.\n"
		+ "Line eight closes the eight-line block required by the layout check."
	)
	await _open_detail_card(detail, long_card)
	sheet = detail.find_child("SheetPanel", true, false) as Control
	var long_h: float = sheet.size.y if sheet != null else -1.0
	if short_h > 0.0 and long_h > short_h + 24.0:
		_ok("fiche longue : SheetPanel plus haut que la carte courte (%.1f / %.1f)" % [long_h, short_h])
	else:
		_fail(
			"fiche longue : SheetPanel plus haut que la carte courte (long=%s short=%s)"
			% [str(long_h), str(short_h)]
		)

	if detail.has_method("close_panel"):
		detail.call("close_panel")
	await process_frame


func _check_point_5_single_end_of_turn_pending() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		for cid in ["priere_collective", "marche_forcee", "veillee"]:
			group.used_card_ids[cid] = true
		group.group_action_used_this_turn = false
		group.consumed_group_action_id = ""
	if _gs.has_signal("cards_state_changed"):
		_gs.cards_state_changed.emit()
	await _wait_layout()
	var loc: Control = _location_screen()
	var visible: Array = _hand_ids_visible(loc)
	var detail: Control = _main.find_child("CardDetailPanel", true, false) as Control
	var open: bool = detail != null and detail.has_method("is_open") and bool(detail.call("is_open"))
	if _pending_id() == "fin_du_tour" and not visible.has("fin_du_tour") and not open:
		_ok("P5 : End of Turn seul choix → carte bas droite")
	else:
		_fail(
			"P5 : End of Turn seul choix (pending=%s hand=%s open=%s)"
			% [_pending_id(), str(visible), str(open)]
		)


func _check_point_7_stairway_preselect_keep_walking() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	if _gs.has_signal("cards_state_changed"):
		_gs.cards_state_changed.emit()
	await _wait_layout()
	var loc: Control = _location_screen()
	var visible: Array = _hand_ids_visible(loc)
	if _pending_id() == "voyage" and not visible.has("voyage"):
		_ok("P7 : Continuer à marcher (voyage) présélectionné bas droite")
	else:
		_fail("P7 : voyage présélectionné (pending=%s hand=%s)" % [_pending_id(), str(visible)])


func _check_point_8_guardian_combat_does_not_replace_keep_walking() -> void:
	_gs.call("restart_campaign")
	var vigil: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "veillee":
			vigil = c
			break
	_gs.call("select_pending_group_action", vigil)
	_gs.call("resolve_turn")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	_gs.call("resolve_turn")
	await _wait_layout()
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	if _gs.has_signal("cards_state_changed"):
		_gs.cards_state_changed.emit()
	await _wait_layout()
	var combat_id: String = GuardianCards.combat_card_id_for_guardian(str(_gs.get("guardian_id")))
	var loc: Control = _location_screen()
	var visible: Array = _hand_ids_visible(loc)
	if _pending_id() == "voyage" and combat_id != "" and visible.has(combat_id):
		_ok("P8 : combat gardien reste en main, voyage conservé en attente")
	else:
		_fail(
			"P8 : combat gardien vs voyage (pending=%s combat=%s hand=%s)"
			% [_pending_id(), combat_id, str(visible)]
		)


func _check_point_12_wizard_dialogue_and_advisor() -> void:
	_gs.call("restart_campaign")
	_gs.call("recruit_church_allies")
	var vigil: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "veillee":
			vigil = c
			break
	_gs.call("select_pending_group_action", vigil)
	_gs.call("resolve_turn")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	await _wait_layout()
	var wait_card: Variant = null
	for w in LocationDecks.build_hand(_gs.Step.WATER_CHAMBER):
		if w != null and str(w.id) == "water_wait":
			wait_card = w
			break
	_gs.call("select_pending_group_action", wait_card)
	_gs.call("resolve_turn")
	await _wait_layout()
	var first_line: String = ""
	var lines: Array = DialogueLines.water_chamber_wizard_lines()
	if not lines.is_empty() and typeof(lines[0]) == TYPE_DICTIONARY:
		first_line = str((lines[0] as Dictionary).get("text", ""))
	var advisor: Control = _main.find_child("GuardianAdvisor", true, false) as Control
	var advisor_tex: String = ""
	if advisor != null:
		var portrait: TextureRect = advisor.find_child("GuardianPortrait", true, false) as TextureRect
		if portrait != null and portrait.texture != null:
			advisor_tex = str(portrait.texture.resource_path)
	var ids: Array = _hero_ids()
	if (
		_dialogue_active()
		and _body_text() == first_line
		and ids.has(str(_gs.PRINCE_HERO_ID))
		and not ids.has(str(_gs.MONK_HERO_ID))
		and advisor_tex.ends_with("magicien.png")
	):
		_ok("P12 : sorcier parle, portrait magicien, Prince visible")
	else:
		_fail(
			"P12 UI (dlg=%s text=%s want=%s ids=%s advisor=%s)"
			% [str(_dialogue_active()), _body_text(), first_line, str(ids), advisor_tex]
		)
