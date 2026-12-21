extends SceneTree

## Dialogue gardiens (bulles) : enchaînement, timer, passer, conseil, lieu / restart, locuteurs.
## Chaînes de test uniquement. N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_dialogue_gardiens_bulles_save.json"
const TEST_SETTINGS := "user://test_dialogue_gardiens_bulles_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const YO := "yo to you"
const LINE_A := "réplique test A gardien"
const LINE_B := "réplique test B gardien"
const LINE_C := "réplique test C gardien"
const CHAR_LINE := "réplique test personnage"
const CHAR_LINE_2 := "réplique test personnage 2"
const ADVICE := "conseil test unique"
const LONG := (
	"Réplique de test volontairement longue pour mesurer le relancement du timer "
	+ "quand une autre réplique remplace la bulle du gardien."
)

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

	await _select_guardian()
	await _check_successive_guardian_lines()
	await _check_timer_restarted_on_replace()
	await _check_skip_during_guardian_line()
	await _check_advice_after_auto_hide_and_skip()
	await _check_advice_dialogue_alternation()
	await _check_step_change_and_campaign_restart()
	await _check_character_guardian_character()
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


func _hide_timer() -> Timer:
	var bubble: Control = _dialogue()
	if bubble == null:
		return null
	return bubble.get_node_or_null("AutoHideTimer") as Timer


func _count_named(from_node: Node, node_name: String) -> int:
	if from_node == null:
		return 0
	var n: int = 0
	if str(from_node.name) == node_name:
		n += 1
	for child in from_node.get_children():
		n += _count_named(child, node_name)
	return n


func _dialogue_bubble_count() -> int:
	return _count_named(root, "DialogueBubble")


func _auto_hide_timer_count() -> int:
	return _count_named(root, "AutoHideTimer")


func _visible_speech_bubbles() -> int:
	var n: int = 0
	var dialogue: Control = _dialogue()
	if dialogue != null and dialogue.visible:
		n += 1
	var advice: Control = _advice_bubble()
	if advice != null and advice.visible:
		n += 1
	return n


func _advice_visible() -> bool:
	var advice: Control = _advice_bubble()
	return advice != null and advice.visible


func _dialogue_visible() -> bool:
	var bubble: Control = _dialogue()
	return bubble != null and bubble.visible


func _never_both_visible() -> bool:
	return not (_dialogue_visible() and _advice_visible())


func _first_hero_name() -> String:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		return ""
	return str(group.heroes[0].name)


func _guardian_speaker() -> String:
	var speaker: String = GuardianBonuses.display_name(str(_gs.get("guardian_id")))
	if speaker == "":
		return "Guardian"
	return speaker


func _wait_layout() -> void:
	for _i in range(4):
		await process_frame


func _find_church_card(card_id: String) -> Variant:
	for card in ChurchDeck.build_example_hand():
		if card != null and str(card.id) == card_id:
			return card
	return null


func _select_guardian() -> void:
	var card: Variant = _find_church_card("veillee")
	if card == null:
		_fail("carte chouette pour choix gardien")
		return
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	await _wait_layout()
	if str(_gs.get("guardian_id")) == "chouette":
		_ok("gardien choisi pour les tests de bulles")
	else:
		_fail("gardien choisi pour les tests de bulles (gid=%s)" % str(_gs.get("guardian_id")))


func _hide_now() -> void:
	if _main != null and _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")


func _timer_running() -> bool:
	var timer: Timer = _hide_timer()
	return timer != null and not timer.is_stopped()


func _check_successive_guardian_lines() -> void:
	if not _main.has_method("show_guardian_dialogue"):
		_fail("main.show_guardian_dialogue")
		return
	_ok("main.show_guardian_dialogue")

	var lines: PackedStringArray = PackedStringArray([LINE_A, LINE_B, LINE_C, YO])
	var last: String = ""
	var one_voice := true
	for line in lines:
		_main.call("show_guardian_dialogue", line)
		await _wait_layout()
		last = line
		if not (
			_visible_speech_bubbles() == 1
			and _dialogue_visible()
			and _body_text() == last
			and _dialogue_bubble_count() == 1
			and _auto_hide_timer_count() == 1
		):
			one_voice = false
	if one_voice and _body_text() == YO and _speaker_text() == _guardian_speaker() and _speaker_hidden():
		_ok("répliques gardien successives : une seule bulle, dernière réplique")
	else:
		_fail(
			"répliques gardien successives (n=%d bubbles=%d timers=%d text=%s speaker=%s)"
			% [
				_visible_speech_bubbles(),
				_dialogue_bubble_count(),
				_auto_hide_timer_count(),
				_body_text(),
				_speaker_text(),
			]
		)
	if _dialogue_bubble_count() == 1:
		_ok("un seul nœud DialogueBubble après enchaînement")
	else:
		_fail("un seul nœud DialogueBubble après enchaînement (n=%d)" % _dialogue_bubble_count())
	if _auto_hide_timer_count() == 1:
		_ok("un seul Timer AutoHideTimer après enchaînement")
	else:
		_fail("un seul Timer AutoHideTimer après enchaînement (n=%d)" % _auto_hide_timer_count())
	_hide_now()
	await process_frame


func _check_timer_restarted_on_replace() -> void:
	var bubble: Control = _dialogue()
	if bubble == null or not bubble.has_method("auto_hide_seconds_for"):
		_fail("timer relancé : API durée")
		return

	## Courte puis autre juste avant expiration : l'ancien délai ne doit pas fermer.
	var short_sec: float = float(bubble.call("auto_hide_seconds_for", YO))
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	var wait_before: float = maxf(0.4, short_sec - 0.45)
	await create_timer(wait_before).timeout
	if not _dialogue_visible() or _body_text() != YO:
		_fail("courte encore visible juste avant expiration")
		return
	_ok("courte encore visible juste avant expiration")
	_main.call("show_guardian_dialogue", LINE_B)
	await _wait_layout()
	var timer: Timer = _hide_timer()
	var restarted: bool = (
		timer != null
		and not timer.is_stopped()
		and timer.time_left > short_sec - 0.8
		and _body_text() == LINE_B
	)
	if restarted:
		_ok("timer relancé à la nouvelle réplique courte")
	else:
		_fail(
			"timer relancé à la nouvelle réplique courte (left=%s text=%s)"
			% [str(timer.time_left) if timer != null else "null", _body_text()]
		)
	## Attendre après l'expiration de la première courte.
	await create_timer(0.7).timeout
	if _dialogue_visible() and _body_text() == LINE_B:
		_ok("courte remplacée : pas fermée par l'ancien délai")
	else:
		_fail("courte remplacée : pas fermée par l'ancien délai (text=%s vis=%s)" % [
			_body_text(),
			str(_dialogue_visible()),
		])
	_hide_now()
	await process_frame

	## Inverse : longue puis courte juste avant expiration de la longue.
	var long_sec: float = float(bubble.call("auto_hide_seconds_for", LONG))
	var short_b_sec: float = float(bubble.call("auto_hide_seconds_for", YO))
	if long_sec <= short_b_sec + 0.3:
		_fail("texte long trop court pour le test timer (long=%s short=%s)" % [str(long_sec), str(short_b_sec)])
		return
	_main.call("show_guardian_dialogue", LONG)
	await _wait_layout()
	var wait_long: float = maxf(0.5, long_sec - 0.45)
	await create_timer(wait_long).timeout
	if not _dialogue_visible() or _body_text() != LONG:
		_fail("longue encore visible juste avant expiration")
		return
	_ok("longue encore visible juste avant expiration")
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	timer = _hide_timer()
	var long_then_short: bool = (
		timer != null
		and not timer.is_stopped()
		and timer.time_left > short_b_sec - 0.8
		and _body_text() == YO
	)
	if long_then_short:
		_ok("timer relancé après longue → courte")
	else:
		_fail(
			"timer relancé après longue → courte (left=%s text=%s)"
			% [str(timer.time_left) if timer != null else "null", _body_text()]
		)
	await create_timer(0.7).timeout
	if _dialogue_visible() and _body_text() == YO:
		_ok("longue puis courte : pas fermée par l'ancien délai")
	else:
		_fail("longue puis courte : pas fermée par l'ancien délai (text=%s vis=%s)" % [
			_body_text(),
			str(_dialogue_visible()),
		])
	## La courte doit encore suivre sa propre durée (pas l'ancienne longue).
	var left_after: float = 0.0
	timer = _hide_timer()
	if timer != null:
		left_after = timer.time_left
	await create_timer(maxf(0.3, left_after + 0.25)).timeout
	if not _dialogue_visible():
		_ok("longue puis courte : fermeture auto selon la courte")
	else:
		_fail("longue puis courte : fermeture auto selon la courte")
	_hide_now()
	await process_frame


func _check_skip_during_guardian_line() -> void:
	var bubble: Control = _dialogue()
	_main.call("show_guardian_dialogue", LONG)
	await _wait_layout()
	var skip: Button = null
	if bubble != null:
		skip = bubble.find_child("SkipButton", true, false) as Button
	if skip == null:
		_fail("passer gardien : bouton présent")
		return
	skip.pressed.emit()
	await process_frame
	await process_frame
	var timer: Timer = _hide_timer()
	if bubble != null and not bubble.visible:
		_ok("passer gardien : ferme immédiatement")
	else:
		_fail("passer gardien : ferme immédiatement")
	if timer != null and timer.is_stopped():
		_ok("passer gardien : timer arrêté")
	else:
		_fail("passer gardien : timer arrêté")

	_main.call("show_guardian_dialogue", LINE_A)
	await _wait_layout()
	var expected_sec: float = float(bubble.call("auto_hide_seconds_for", LINE_A))
	timer = _hide_timer()
	var shown_again: bool = (
		_dialogue_visible()
		and _body_text() == LINE_A
		and _speaker_text() == _guardian_speaker()
		and _visible_speech_bubbles() == 1
	)
	if shown_again:
		_ok("après passer : nouvelle réplique gardien réaffichée")
	else:
		_fail("après passer : nouvelle réplique gardien réaffichée (text=%s)" % _body_text())
	var duration_ok: bool = (
		timer != null
		and not timer.is_stopped()
		and timer.time_left > expected_sec - 0.8
		and timer.wait_time + 0.001 >= expected_sec
	)
	if duration_ok:
		_ok("après passer : durée correcte de la nouvelle réplique")
	else:
		_fail(
			"après passer : durée (left=%s wait=%s expected=%s)"
			% [
				str(timer.time_left) if timer != null else "null",
				str(timer.wait_time) if timer != null else "null",
				str(expected_sec),
			]
		)
	_hide_now()
	await process_frame


func _check_advice_after_auto_hide_and_skip() -> void:
	var advisor: Control = _advisor()
	if advisor == null or not advisor.has_method("show_advice"):
		_fail("conseil après fermeture : show_advice")
		return

	## Comportement actuel : le dialogue appelle clear_advice ; hide ne restaure pas le conseil.
	advisor.call("show_advice", ADVICE)
	await _wait_layout()
	if not _advice_visible():
		_fail("conseil visible avant dialogue (auto)")
		return
	_ok("conseil visible avant dialogue (auto)")
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	if _dialogue_visible() and not _advice_visible() and _never_both_visible():
		_ok("dialogue masque le conseil (clear_advice)")
	else:
		_fail("dialogue masque le conseil (clear_advice)")
	await create_timer(3.2).timeout
	if not _dialogue_visible() and not _advice_visible():
		_ok("après fermeture auto : conseil reste masqué (comportement actuel)")
	else:
		_fail(
			"après fermeture auto : conseil (dialogue=%s advice=%s)"
			% [str(_dialogue_visible()), str(_advice_visible())]
		)

	advisor.call("show_advice", ADVICE)
	await _wait_layout()
	if not _advice_visible():
		_fail("conseil visible avant dialogue (passer)")
		return
	_ok("conseil visible avant dialogue (passer)")
	_main.call("show_guardian_dialogue", LINE_C)
	await _wait_layout()
	var bubble: Control = _dialogue()
	var skip: Button = bubble.find_child("SkipButton", true, false) as Button if bubble != null else null
	if skip == null:
		_fail("passer après conseil : bouton")
		return
	skip.pressed.emit()
	await process_frame
	await process_frame
	if not _dialogue_visible() and not _advice_visible():
		_ok("après Passer : conseil reste masqué (comportement actuel)")
	else:
		_fail(
			"après Passer : conseil (dialogue=%s advice=%s)"
			% [str(_dialogue_visible()), str(_advice_visible())]
		)
	if advisor.has_method("clear_advice"):
		advisor.call("clear_advice")
	await process_frame


func _check_advice_dialogue_alternation() -> void:
	var advisor: Control = _advisor()
	if advisor == null or not advisor.has_method("show_advice"):
		_fail("alternance : show_advice")
		return
	var never_both := true
	var steps_ok := true
	for i in range(4):
		advisor.call("show_advice", ADVICE)
		await _wait_layout()
		if not _never_both_visible() or not _advice_visible() or _dialogue_visible():
			steps_ok = false
		if not _never_both_visible():
			never_both = false
		_main.call("show_guardian_dialogue", LINE_A if i % 2 == 0 else LINE_B)
		await _wait_layout()
		if not _never_both_visible() or not _dialogue_visible() or _advice_visible():
			steps_ok = false
		if not _never_both_visible():
			never_both = false
	if never_both:
		_ok("alternance conseil ↔ dialogue : jamais les deux visibles")
	else:
		_fail("alternance conseil ↔ dialogue : jamais les deux visibles")
	if steps_ok:
		_ok("alternance conseil ↔ dialogue : un seul locuteur à chaque étape")
	else:
		_fail("alternance conseil ↔ dialogue : un seul locuteur à chaque étape")
	_hide_now()
	if advisor.has_method("clear_advice"):
		advisor.call("clear_advice")
	await process_frame


func _check_step_change_and_campaign_restart() -> void:
	_main.call("show_guardian_dialogue", LINE_B)
	await _wait_layout()
	if not _dialogue_visible():
		_fail("changement de lieu : bulle active au départ")
		return
	var before_count: int = _dialogue_bubble_count()
	var before_text: String = _body_text()
	var step_ok := true
	_gs.call("set_step", _gs.Step.STAIRWAY)
	await _wait_layout()
	await _wait_layout()
	## Changement de lieu : pas de réplique générique, pas de doublon de bulle.
	var still_visible: bool = _dialogue_visible()
	var after_count: int = _dialogue_bubble_count()
	var timer: Timer = _hide_timer()
	if after_count != 1 or after_count != before_count:
		step_ok = false
	if still_visible and _body_text() != before_text:
		step_ok = false
	if after_count == 1:
		_ok("changement de lieu : pas de réplique générique supplémentaire")
	else:
		_fail("changement de lieu : pas de réplique générique supplémentaire")
	if timer != null:
		_ok("changement de lieu : timer unique conservé")
	else:
		_fail("changement de lieu : timer après set_step")
	if step_ok and after_count == 1 and _auto_hide_timer_count() == 1:
		_ok("changement de lieu : pas de doublon de bulle, pas d'erreur")
	else:
		_fail(
			"changement de lieu : pas de doublon (bubbles=%d timers=%d vis=%s text=%s)"
			% [after_count, _auto_hide_timer_count(), str(still_visible), _body_text()]
		)

	_gs.call("restart_campaign")
	await _wait_layout()
	await _wait_layout()
	timer = _hide_timer()
	var restart_ok: bool = (
		_dialogue_bubble_count() == 1
		and _auto_hide_timer_count() == 1
		and not _dialogue_visible()
	)
	if restart_ok:
		_ok("restart campagne : pas de bulle générique, pas de doublon")
	else:
		_fail(
			"restart campagne (vis=%s timer_stopped=%s bubbles=%d timers=%d text=%s)"
			% [
				str(_dialogue_visible()),
				str(timer.is_stopped() if timer != null else true),
				_dialogue_bubble_count(),
				_auto_hide_timer_count(),
				_body_text(),
			]
		)

	## Réafficher après restart : pas d'erreur, une seule bulle.
	_main.call("show_guardian_dialogue", YO)
	await _wait_layout()
	if _dialogue_visible() and _body_text() == YO and _dialogue_bubble_count() == 1:
		_ok("après restart : nouvelle réplique gardien sans erreur")
	else:
		_fail("après restart : nouvelle réplique gardien sans erreur")
	_hide_now()
	await process_frame


func _check_character_guardian_character() -> void:
	## Après restart le gardien est vide : locuteur attendu = « Gardien ».
	## Rechoisir la Chouette pour un nom de gardien réel.
	_gs.call("set_step", _gs.Step.CHURCH)
	await _wait_layout()
	var card: Variant = _find_church_card("veillee")
	if card != null:
		_gs.call("select_pending_group_action", card)
		_gs.call("resolve_turn")
		await _wait_layout()

	var hero: String = _first_hero_name()
	_main.call("show_dialogue", 0, hero, CHAR_LINE)
	await _wait_layout()
	var step1: bool = (
		_visible_speech_bubbles() == 1
		and _dialogue_visible()
		and _speaker_text() == hero
		and _speaker_hidden()
		and _body_text() == CHAR_LINE
		and _dialogue_bubble_count() == 1
	)
	if step1:
		_ok("personnage puis … : locuteur personnage")
	else:
		_fail("personnage : locuteur=%s text=%s" % [_speaker_text(), _body_text()])

	_main.call("show_guardian_dialogue", LINE_A)
	await _wait_layout()
	var step2: bool = (
		_visible_speech_bubbles() == 1
		and _dialogue_visible()
		and _speaker_text() == _guardian_speaker()
		and _speaker_hidden()
		and _body_text() == LINE_A
		and _dialogue_bubble_count() == 1
	)
	if step2:
		_ok("… dialogue gardien : locuteur gardien, une seule bulle")
	else:
		_fail("gardien : locuteur=%s want=%s text=%s" % [
			_speaker_text(),
			_guardian_speaker(),
			_body_text(),
		])

	_main.call("show_dialogue", 0, hero, CHAR_LINE_2)
	await _wait_layout()
	var step3: bool = (
		_visible_speech_bubbles() == 1
		and _dialogue_visible()
		and _speaker_text() == hero
		and _speaker_hidden()
		and _body_text() == CHAR_LINE_2
		and _dialogue_bubble_count() == 1
	)
	if step3:
		_ok("… puis personnage : locuteur personnage, une seule bulle")
	else:
		_fail("personnage retour : locuteur=%s text=%s" % [_speaker_text(), _body_text()])
	_hide_now()
	await process_frame
