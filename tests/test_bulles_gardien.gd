extends SceneTree

## Bulles du gardien : une seule voix, durée selon le texte, passer, style / emplacement.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_bulles_gardien_save.json"
const TEST_SETTINGS := "user://test_bulles_gardien_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const YO := "yo to you"
const LONG := (
	"Réplique de test volontairement longue pour mesurer la fermeture automatique "
	+ "adaptée à la longueur du texte affiché dans la bulle du gardien."
)
const POS_TOLERANCE := 8.0

const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")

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
	for _i in range(6):
		await process_frame

	await _check_no_auto_speech()
	await _check_guardian_api_one_bubble()
	await _check_style_and_place()
	await _check_skip_bottom_right()
	await _check_duration_by_length()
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


func _speaker_text() -> String:
	var bubble: Control = _dialogue()
	if bubble == null:
		return ""
	var speaker: Label = bubble.find_child("SpeakerLabel", true, false) as Label
	if speaker == null:
		return ""
	return str(speaker.text)


func _speaker_hidden() -> bool:
	var bubble: Control = _dialogue()
	if bubble == null:
		return false
	var speaker: Label = bubble.find_child("SpeakerLabel", true, false) as Label
	return speaker != null and not speaker.visible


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


func _wait_layout() -> void:
	for _i in range(4):
		await process_frame


func _find_church_card(card_id: String) -> Variant:
	for card in ChurchDeck.build_example_hand():
		if card != null and str(card.id) == card_id:
			return card
	return null


func _check_no_auto_speech() -> void:
	var bubble: Control = _dialogue()
	var advice: Control = _advice_bubble()
	var start_text: String = _body_text()
	if bubble != null and not bubble.visible and (advice == null or not advice.visible):
		_ok("jeu normal : pas de bulle générique au démarrage")
	else:
		_fail(
			"jeu normal : pas de bulle générique au démarrage (vis=%s text=%s speaker=%s)"
			% [
				str(bubble.visible) if bubble != null else "null",
				start_text,
				_speaker_text(),
			]
		)

	## Choix du gardien : réplique d'accueil du gardien.
	var card: Variant = _find_church_card("veillee")
	if card == null:
		_fail("carte chouette pour choix gardien")
		return
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	await _wait_layout()
	bubble = _dialogue()
	advice = _advice_bubble()
	var gid: String = str(_gs.get("guardian_id"))
	var expected_speaker: String = GuardianBonuses.display_name(gid)
	if expected_speaker == "":
		expected_speaker = "Guardian"
	if (
		gid == "chouette"
		and bubble != null
		and bubble.visible
		and _body_text().strip_edges() != ""
		and _speaker_text() == expected_speaker
		and _speaker_hidden()
		and (advice == null or not advice.visible)
	):
		_ok("après choix gardien : bulle d'accueil visible")
	else:
		_fail(
			"après choix gardien (gid=%s dialogue=%s advice=%s speaker=%s text=%s)"
			% [
				gid,
				str(bubble.visible) if bubble != null else "null",
				str(advice.visible) if advice != null else "null",
				_speaker_text(),
				_body_text(),
			]
		)
	if _main != null and _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame


func _check_guardian_api_one_bubble() -> void:
	if not _main.has_method("show_guardian_dialogue"):
		_fail("main.show_guardian_dialogue")
		return
	_ok("main.show_guardian_dialogue")

	_main.call("show_dialogue", 0, _first_hero_name(), YO)
	await _wait_layout()
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	var expected_speaker: String = GuardianBonuses.display_name(str(_gs.get("guardian_id")))
	if expected_speaker == "":
		expected_speaker = "Guardian"
	if (
		_visible_speech_bubbles() == 1
		and _dialogue() != null
		and _dialogue().visible
		and _body_text() == YO
		and _speaker_text() == expected_speaker
		and _speaker_hidden()
	):
		_ok("gardien remplace le personnage : une seule bulle")
	else:
		_fail(
			"gardien remplace (n=%d speaker=%s text=%s)"
			% [_visible_speech_bubbles(), _speaker_text(), _body_text()]
		)

	var advisor: Control = _advisor()
	if advisor != null and advisor.has_method("show_advice"):
		advisor.call("show_advice", "conseil test")
		await _wait_layout()
		if _visible_speech_bubbles() == 1 and (_dialogue() == null or not _dialogue().visible):
			_ok("conseil masque la bulle de dialogue")
		else:
			_fail("conseil masque la bulle de dialogue (n=%d)" % _visible_speech_bubbles())
		_main.call("show_guardian_dialogue", YO)
		await _wait_layout()
		var advice: Control = _advice_bubble()
		if (
			_visible_speech_bubbles() == 1
			and _dialogue() != null
			and _dialogue().visible
			and (advice == null or not advice.visible)
		):
			_ok("dialogue gardien masque GuardianAdviceBubble")
		else:
			_fail("dialogue gardien masque GuardianAdviceBubble")
	else:
		_fail("show_advice indisponible")

	_main.call("hide_dialogue")
	await process_frame


func _check_style_and_place() -> void:
	var advisor: Control = _advisor()
	if advisor != null and advisor.has_method("ensure_advice_anchor_layout"):
		advisor.call("ensure_advice_anchor_layout")
	await _wait_layout()
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	var bubble: Control = _dialogue()
	var advice: Control = _advice_bubble()
	if bubble == null or advice == null:
		_fail("position : DialogueBubble / GuardianAdviceBubble introuvable")
		return
	## Point 1 : bulle large, descendue sous la carte / panneau doré, au-dessus des portraits.
	var vp: Vector2 = Vector2(WINDOW_SIZE)
	var zone_top: float = vp.y * 0.72
	var portraits: Control = _main.get_node_or_null("%PortraitLine") as Control
	if portraits == null:
		portraits = _main.find_child("PortraitLine", true, false) as Control
	var portraits_top: float = portraits.get_global_rect().position.y if portraits != null else vp.y * 0.85
	var br: Rect2 = bubble.get_global_rect()
	var wide: bool = br.size.x >= vp.x * 0.55
	var lowered: bool = br.position.y + 1.0 >= zone_top - POS_TOLERANCE
	var above_portraits: bool = br.position.y + br.size.y <= portraits_top + POS_TOLERANCE
	if wide and lowered and above_portraits:
		_ok("bulle gardien large, sous la zone carte, au-dessus des portraits")
	else:
		_fail(
			"position bulle=%s size=%s zone_top=%.1f portraits_top=%.1f advice=%s"
			% [str(bubble.global_position), str(br.size), zone_top, portraits_top, str(advice.global_position)]
		)
	var tip: CanvasItem = null
	tip = bubble.get_node_or_null("BubbleTip") as CanvasItem
	if tip == null:
		tip = bubble.find_child("BubbleTip", true, false) as CanvasItem
	if tip == null or not tip.visible:
		_ok("bulle gardien sans flèche")
	else:
		_fail("bulle gardien sans flèche")
	if _speaker_hidden():
		_ok("SpeakerLabel masqué (gardien)")
	else:
		_fail("SpeakerLabel masqué (gardien)")
	_main.call("hide_dialogue")
	await process_frame


func _check_skip_bottom_right() -> void:
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	var bubble: Control = _dialogue()
	var skip: Button = null
	if bubble != null:
		skip = bubble.find_child("SkipButton", true, false) as Button
	if skip == null:
		_fail("bouton passer présent (gardien)")
		return
	_ok("bouton passer présent (gardien)")
	var br: Rect2 = bubble.get_global_rect()
	var sr: Rect2 = skip.get_global_rect()
	var near_right: bool = sr.end.x >= br.end.x - 28.0 and sr.position.x >= br.position.x + br.size.x * 0.45
	var near_bottom: bool = sr.end.y >= br.end.y - 28.0 and sr.position.y >= br.position.y + br.size.y * 0.35
	if near_right and near_bottom:
		_ok("bouton passer en bas à droite (gardien)")
	else:
		_fail("bouton passer en bas à droite (bubble=%s skip=%s)" % [str(br), str(sr)])
	skip.pressed.emit()
	await process_frame
	await process_frame
	if bubble != null and not bubble.visible:
		_ok("bouton passer ferme la bulle gardien")
	else:
		_fail("bouton passer ferme la bulle gardien")


func _check_duration_by_length() -> void:
	var bubble: Control = _dialogue()
	if bubble == null or not bubble.has_method("auto_hide_seconds_for"):
		_fail("durée auto API gardien")
		return
	var yo_sec: float = float(bubble.call("auto_hide_seconds_for", YO))
	var long_sec: float = float(bubble.call("auto_hide_seconds_for", LONG))
	var cap_text := "x".repeat(400)
	var cap_sec: float = float(bubble.call("auto_hide_seconds_for", cap_text))
	if yo_sec >= 3.0 and yo_sec <= 3.05:
		_ok("gardien yo à toi : durée ~3 s")
	else:
		_fail("gardien yo à toi : durée ~3 s (got=%s)" % str(yo_sec))
	if long_sec > yo_sec + 0.2:
		_ok("gardien texte long : durée plus longue")
	else:
		_fail("gardien texte long : durée (yo=%s long=%s)" % [str(yo_sec), str(long_sec)])
	if cap_sec <= 10.0 + 0.001 and cap_sec >= long_sec:
		_ok("gardien durée plafonnée")
	else:
		_fail("gardien durée plafonnée (got=%s)" % str(cap_sec))

	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	await create_timer(2.4).timeout
	if bubble != null and bubble.visible and _body_text() == YO:
		_ok("gardien encore visible avant 3 s")
	else:
		_fail("gardien encore visible avant 3 s")
	await create_timer(0.9).timeout
	if bubble != null and not bubble.visible:
		_ok("gardien fermeture automatique après 3 s")
	else:
		_fail("gardien fermeture automatique après 3 s")

	_main.call("show_guardian_dialogue", LONG)
	await _wait_layout()
	await create_timer(3.2).timeout
	if bubble != null and bubble.visible and _body_text() == LONG:
		_ok("gardien texte long encore visible après 3 s")
	else:
		_fail("gardien texte long encore visible après 3 s")
	_main.call("hide_dialogue")
	await process_frame
