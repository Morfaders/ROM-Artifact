extends SceneTree

## Test minimal bulle de dialogue « yo à toi » : zone large sous la carte, 3 s, passer, un locuteur.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_bulle_dialogue_yo_save.json"
const TEST_SETTINGS := "user://test_bulle_dialogue_yo_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const YO := "yo to you"
const POS_TOLERANCE := 8.0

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
	for _i in range(6):
		await process_frame

	await _check_display_and_no_tip()
	await _check_wide_dialogue_zone()
	await _check_one_speaker_at_a_time()
	await _check_skip_button()
	await _check_auto_hide_after_3s()
	await _check_duration_scales_with_length()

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


func _dialogue() -> Control:
	if _main == null:
		return null
	var bubble: Control = _main.get_node_or_null("%DialogueBubble") as Control
	if bubble == null:
		bubble = _main.find_child("DialogueBubble", true, false) as Control
	return bubble


func _advisor() -> Control:
	if _main == null:
		return null
	var advisor: Control = _main.get_node_or_null("GuardianAdvisor") as Control
	if advisor == null:
		advisor = _main.find_child("GuardianAdvisor", true, false) as Control
	return advisor


func _advice_bubble() -> Control:
	var advisor: Control = _advisor()
	if advisor == null:
		return null
	return advisor.find_child("GuardianAdviceBubble", true, false) as Control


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


func _visible_speech_bubbles() -> int:
	var n: int = 0
	var dialogue: Control = _dialogue()
	if dialogue != null and dialogue.visible:
		n += 1
	var advice: Control = _advice_bubble()
	if advice != null and advice.visible:
		n += 1
	return n


func _first_hero_name() -> String:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		return ""
	return str(group.heroes[0].name)


func _second_hero_name() -> String:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.size() < 2:
		return "Second"
	return str(group.heroes[1].name)


func _ensure_two_heroes() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group != null and group.heroes.size() >= 2:
		return
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))


func _wait_layout() -> void:
	for _i in range(4):
		await process_frame


func _check_display_and_no_tip() -> void:
	if _main.has_method("show_dialogue"):
		_main.call("show_dialogue", 0, _first_hero_name(), YO)
	else:
		_fail("main.show_dialogue")
		return
	await _wait_layout()
	var bubble: Control = _dialogue()
	if bubble != null and bubble.visible and _body_text() == YO:
		_ok("affichage texte exact yo à toi")
	else:
		_fail("affichage texte exact yo à toi (visible=%s text=%s)" % [
			str(bubble.visible) if bubble != null else "null",
			_body_text(),
		])
	var tip: CanvasItem = null
	if bubble != null:
		tip = bubble.get_node_or_null("BubbleTip") as CanvasItem
		if tip == null:
			tip = bubble.find_child("BubbleTip", true, false) as CanvasItem
	if tip == null or not tip.visible:
		_ok("absence de flèche BubbleTip")
	else:
		_fail("absence de flèche BubbleTip")
	var speaker_hidden: Label = null
	if bubble != null:
		speaker_hidden = bubble.find_child("SpeakerLabel", true, false) as Label
	if speaker_hidden != null and not speaker_hidden.visible:
		_ok("SpeakerLabel masqué (personnage)")
	else:
		_fail("SpeakerLabel masqué (personnage)")
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame


func _assert_in_dialogue_zone(label: String) -> void:
	var bubble: Control = _dialogue()
	if bubble == null:
		_fail("%s : DialogueBubble introuvable" % label)
		return
	var vp: Vector2 = Vector2(WINDOW_SIZE)
	var br: Rect2 = bubble.get_global_rect()
	var left_ok: bool = br.position.x >= vp.x * 0.12 and br.position.x <= vp.x * 0.28
	var right_ok: bool = br.end.x >= vp.x * 0.78 and br.end.x <= vp.x * 0.94
	var wide_ok: bool = br.size.x >= vp.x * 0.55
	var portraits: Control = _main.get_node_or_null("%PortraitLine") as Control
	if portraits == null:
		portraits = _main.find_child("PortraitLine", true, false) as Control
	var portrait_top: float = vp.y * 0.90
	if portraits != null and portraits.size.y > 1.0:
		portrait_top = portraits.get_global_rect().position.y
	var below_card: bool = br.position.y >= vp.y * 0.52
	var above_portraits: bool = br.end.y <= portrait_top + POS_TOLERANCE
	var modal_used := false
	var card_panel: Control = _main.get_node_or_null("CardDetailPanel") as Control
	if card_panel == null:
		card_panel = _main.find_child("CardDetailPanel", true, false) as Control
	if card_panel != null:
		var preview: Control = card_panel.find_child("CardPreview", true, false) as Control
		var sheet: Control = card_panel.find_child("SheetPanel", true, false) as Control
		if preview != null and preview.visible and preview.size.x > 8.0:
			modal_used = true
			left_ok = absf(br.position.x - preview.get_global_rect().position.x) <= POS_TOLERANCE + 2.0
			below_card = br.position.y + POS_TOLERANCE >= preview.get_global_rect().end.y
		if sheet != null and sheet.visible and sheet.size.x > 8.0:
			modal_used = true
			right_ok = absf(br.end.x - sheet.get_global_rect().end.x) <= POS_TOLERANCE + 2.0
			below_card = below_card and br.position.y + POS_TOLERANCE >= sheet.get_global_rect().end.y
	if not modal_used:
		var hand: Control = _main.find_child("CardHand", true, false) as Control
		var hand_bottom: float = -1.0
		if hand != null:
			for child in hand.get_children():
				var card: Control = child as Control
				if card == null or not card.visible or not str(card.name).begins_with("Card_"):
					continue
				hand_bottom = maxf(hand_bottom, card.get_global_rect().end.y)
		if hand_bottom >= 0.0:
			below_card = br.position.y + POS_TOLERANCE >= hand_bottom
	if left_ok and right_ok and wide_ok and below_card and above_portraits:
		_ok(label)
	else:
		_fail(
			"%s (rect=%s left=%s right=%s wide=%s below=%s above=%s portrait_top=%s)"
			% [
				label,
				str(br),
				str(left_ok),
				str(right_ok),
				str(wide_ok),
				str(below_card),
				str(above_portraits),
				str(portrait_top),
			]
		)


func _check_wide_dialogue_zone() -> void:
	_main.call("show_dialogue", 0, _first_hero_name(), YO)
	await _wait_layout()
	_assert_in_dialogue_zone("position personnage : zone large sous la carte")
	if _main.has_method("show_guardian_dialogue"):
		_main.call("show_guardian_dialogue", YO)
		await _wait_layout()
		_assert_in_dialogue_zone("position gardien : même zone large sous la carte")
	_main.call("hide_dialogue")
	await process_frame


func _check_one_speaker_at_a_time() -> void:
	_ensure_two_heroes()
	await _wait_layout()
	_main.call("show_dialogue", 0, _first_hero_name(), YO)
	await _wait_layout()
	_main.call("show_dialogue", 1, _second_hero_name(), "yo to you")
	await _wait_layout()
	var speaker: Label = null
	var bubble: Control = _dialogue()
	if bubble != null:
		speaker = bubble.find_child("SpeakerLabel", true, false) as Label
	var replaced: bool = (
		_visible_speech_bubbles() == 1
		and bubble != null
		and bubble.visible
		and _body_text() == YO
		and speaker != null
		and not speaker.visible
		and str(speaker.text) == _second_hero_name()
	)
	if replaced:
		_ok("2e personnage : une seule bulle, contenu remplacé")
	else:
		_fail(
			"2e personnage (n=%d speaker=%s text=%s)"
			% [
				_visible_speech_bubbles(),
				str(speaker.text) if speaker != null else "?",
				_body_text(),
			]
		)

	if _main.has_method("show_guardian_dialogue"):
		_main.call("show_guardian_dialogue", YO)
	else:
		_fail("main.show_guardian_dialogue")
		return
	await _wait_layout()
	bubble = _dialogue()
	speaker = bubble.find_child("SpeakerLabel", true, false) as Label if bubble != null else null
	var advice: Control = _advice_bubble()
	var guardian_ok: bool = (
		_visible_speech_bubbles() == 1
		and bubble != null
		and bubble.visible
		and _body_text() == YO
		and (advice == null or not advice.visible)
	)
	if guardian_ok:
		_ok("gardien : une seule bulle, GuardianAdviceBubble masquée")
	else:
		_fail(
			"gardien (n=%d dialogue=%s advice=%s text=%s)"
			% [
				_visible_speech_bubbles(),
				str(bubble.visible) if bubble != null else "null",
				str(advice.visible) if advice != null else "null",
				_body_text(),
			]
		)
	_main.call("hide_dialogue")
	await process_frame


func _check_skip_button() -> void:
	_main.call("show_dialogue", 0, _first_hero_name(), YO)
	await _wait_layout()
	var bubble: Control = _dialogue()
	var skip: Button = null
	if bubble != null:
		skip = bubble.find_child("SkipButton", true, false) as Button
	if skip == null:
		_fail("bouton passer présent")
		return
	_ok("bouton passer présent")
	if skip.visible and bubble.visible:
		_ok("bouton passer visible")
	else:
		_fail("bouton passer visible")
	var br: Rect2 = bubble.get_global_rect()
	var sr: Rect2 = skip.get_global_rect()
	var near_right: bool = sr.end.x >= br.end.x - 28.0 and sr.position.x >= br.position.x + br.size.x * 0.45
	var near_bottom: bool = sr.end.y >= br.end.y - 28.0 and sr.position.y >= br.position.y + br.size.y * 0.35
	if near_right and near_bottom:
		_ok("bouton passer en bas à droite de la bulle")
	else:
		_fail("bouton passer en bas à droite (bubble=%s skip=%s)" % [str(br), str(sr)])
	skip.pressed.emit()
	await process_frame
	await process_frame
	if bubble != null and not bubble.visible:
		_ok("bouton passer ferme la bulle")
	else:
		_fail("bouton passer ferme la bulle")


func _check_auto_hide_after_3s() -> void:
	_main.call("show_dialogue", 0, _first_hero_name(), YO)
	await _wait_layout()
	var bubble: Control = _dialogue()
	await create_timer(2.4).timeout
	if bubble != null and bubble.visible and _body_text() == YO:
		_ok("encore visible avant 3 s")
	else:
		_fail("encore visible avant 3 s")
	await create_timer(0.9).timeout
	if bubble != null and not bubble.visible:
		_ok("fermeture automatique après 3 s")
	else:
		_fail("fermeture automatique après 3 s")


func _check_duration_scales_with_length() -> void:
	var bubble: Control = _dialogue()
	if bubble == null or not bubble.has_method("auto_hide_seconds_for"):
		_fail("durée auto selon longueur (API)")
		return
	var yo_sec: float = float(bubble.call("auto_hide_seconds_for", YO))
	var long_text := (
		"Texte de test volontairement plus long que yo à toi, "
		+ "pour vérifier que la bulle reste lisible au-delà de trois secondes."
	)
	var long_sec: float = float(bubble.call("auto_hide_seconds_for", long_text))
	if is_equal_approx(yo_sec, 3.0) or (yo_sec >= 3.0 and yo_sec <= 3.05):
		_ok("yo à toi : durée auto ~3 s")
	else:
		_fail("yo à toi : durée auto ~3 s (got=%s)" % str(yo_sec))
	if long_sec > yo_sec + 0.2 and long_sec <= 10.0:
		_ok("texte long : durée auto plus longue, plafonnée")
	else:
		_fail("texte long : durée (yo=%s long=%s)" % [str(yo_sec), str(long_sec)])

	_main.call("show_dialogue", 0, _first_hero_name(), long_text)
	await _wait_layout()
	await create_timer(3.2).timeout
	if bubble != null and bubble.visible and _body_text() == long_text:
		_ok("texte long encore visible après 3 s")
	else:
		_fail("texte long encore visible après 3 s")
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame
