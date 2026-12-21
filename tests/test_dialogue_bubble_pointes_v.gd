extends SceneTree

## Pointes V de DialogueBubble : 6 variantes + mode neutre, SpeakerLabel masqué.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_dialogue_bubble_pointes_v_save.json"
const TEST_SETTINGS := "user://test_dialogue_bubble_pointes_v_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const LINE := "Les marches sont glissantes... reste sur tes gardes."
const ALIGN_TOLERANCE := 10.0

const DialogueBubbleScript := preload("res://scripts/ui/dialogue_bubble.gd")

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
	for _i in range(8):
		await process_frame

	await _check_api_and_node()
	await _check_guardian_pointer()
	await _check_slot_pointers()
	await _check_neutral_pointer()
	await _check_colors()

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


func _portrait_row() -> Control:
	if _main == null:
		return null
	var row: Control = _main.get_node_or_null("%PortraitRow") as Control
	if row == null:
		row = _main.find_child("PortraitRow", true, false) as Control
	return row


func _speaker_label() -> Label:
	var bubble: Control = _dialogue()
	if bubble == null:
		return null
	return bubble.find_child("SpeakerLabel", true, false) as Label


func _first_hero_name() -> String:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		return "Hero"
	return str(group.heroes[0].name)


func _wait_layout() -> void:
	for _i in range(5):
		await process_frame


func _check_api_and_node() -> void:
	var bubble: Control = _dialogue()
	if bubble == null:
		_fail("DialogueBubble présente")
		return
	_ok("DialogueBubble présente")
	var methods: PackedStringArray = PackedStringArray([
		"set_pointer_target",
		"get_pointer_mode",
		"get_pointer_slot_index",
		"get_pointer_tip_local",
		"is_pointer_visible",
		"show_guardian_dialogue",
		"show_dialogue",
	])
	var api_ok := true
	for method_name in methods:
		if not bubble.has_method(method_name):
			api_ok = false
			_fail("API DialogueBubble.%s" % method_name)
	if api_ok:
		_ok("API pointe V testable")
	var pointer: Control = bubble.get_node_or_null("BubblePointer") as Control
	if pointer == null:
		pointer = bubble.find_child("BubblePointer", true, false) as Control
	if pointer != null and pointer.mouse_filter == Control.MOUSE_FILTER_IGNORE and not pointer.top_level:
		_ok("nœud BubblePointer présent")
	else:
		_fail("nœud BubblePointer présent")
	if not bubble.clip_contents:
		_ok("DialogueBubble.clip_contents = false")
	else:
		_fail("DialogueBubble.clip_contents = false")
	var speaker: Label = _speaker_label()
	if speaker != null:
		_ok("nœud SpeakerLabel conservé")
	else:
		_fail("nœud SpeakerLabel conservé")


func _check_guardian_pointer() -> void:
	var bubble: Control = _dialogue()
	if bubble == null:
		_fail("gardien : DialogueBubble")
		return
	if _main.has_method("show_guardian_dialogue"):
		_main.call("show_guardian_dialogue", LINE)
	else:
		_fail("main.show_guardian_dialogue")
		return
	await _wait_layout()
	var speaker: Label = _speaker_label()
	if speaker != null and not speaker.visible:
		_ok("SpeakerLabel masqué (dialogue gardien)")
	else:
		_fail("SpeakerLabel masqué (dialogue gardien)")
	var mode: String = str(bubble.call("get_pointer_mode")) if bubble.has_method("get_pointer_mode") else ""
	var visible_ptr: bool = bubble.has_method("is_pointer_visible") and bool(bubble.call("is_pointer_visible"))
	var tip: Vector2 = bubble.call("get_pointer_tip_local") as Vector2 if bubble.has_method("get_pointer_tip_local") else Vector2.ZERO
	if mode == "guardian" and visible_ptr and tip.x < 0.0:
		_ok("gardien : pointe V visible sur le bord gauche")
	else:
		_fail("gardien : pointe V (mode=%s vis=%s tip=%s)" % [mode, str(visible_ptr), str(tip)])
	if tip.y > tip.x and tip.y > bubble.size.y * 0.35 and tip.y < bubble.size.y:
		_ok("gardien : pointe orientée bas-gauche")
	else:
		_fail("gardien : pointe orientée bas-gauche (tip=%s size=%s)" % [str(tip), str(bubble.size)])
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame


func _check_slot_pointers() -> void:
	var bubble: Control = _dialogue()
	var row: Control = _portrait_row()
	if bubble == null or row == null:
		_fail("cases : DialogueBubble / PortraitRow")
		return
	var prev_x: float = -INF
	var xs: Array[float] = []
	for i in range(5):
		_main.call("show_dialogue", i, _first_hero_name(), LINE)
		await _wait_layout()
		var speaker: Label = _speaker_label()
		if speaker != null and not speaker.visible:
			_ok("SpeakerLabel masqué (case %d)" % i)
		else:
			_fail("SpeakerLabel masqué (case %d)" % i)
		var mode: String = str(bubble.call("get_pointer_mode"))
		var slot_index: int = int(bubble.call("get_pointer_slot_index"))
		var visible_ptr: bool = bool(bubble.call("is_pointer_visible"))
		var tip: Vector2 = bubble.call("get_pointer_tip_local") as Vector2
		xs.append(tip.x)
		if mode == "slot" and slot_index == i and visible_ptr and tip.y > bubble.size.y:
			_ok("case %d : pointe V visible sur le bord inférieur" % i)
		else:
			_fail(
				"case %d : pointe V (mode=%s idx=%d vis=%s tip=%s size=%s)"
				% [i, mode, slot_index, str(visible_ptr), str(tip), str(bubble.size)]
			)
		if tip.x > prev_x:
			_ok("case %d : abscisse croissante" % i)
		else:
			_fail("case %d : abscisse croissante (x=%s prev=%s)" % [i, str(tip.x), str(prev_x)])
		prev_x = tip.x
		var slot: Control = null
		if i < row.get_child_count():
			slot = row.get_child(i) as Control
		if slot != null and slot.size.x >= 8.0:
			var slot_cx: float = slot.get_global_rect().position.x + slot.size.x * 0.5
			var tip_gx: float = bubble.global_position.x + tip.x
			var half_base: float = float(DialogueBubbleScript.POINTER_SLOT_BASE) * 0.5
			var min_x: float = float(DialogueBubbleScript.CORNER_RADIUS) + half_base + float(DialogueBubbleScript.POINTER_CLAMP_PAD)
			var max_x: float = bubble.size.x - float(DialogueBubbleScript.CORNER_RADIUS) - half_base - float(DialogueBubbleScript.POINTER_CLAMP_PAD)
			var expected_local: float = clampf(slot_cx - bubble.global_position.x, min_x, max_x)
			if absf(tip.x - expected_local) <= ALIGN_TOLERANCE:
				_ok("case %d : pointe alignée sur PortraitSlot%d" % [i, i])
			else:
				_fail(
					"case %d : alignement (tip.x=%.1f expected=%.1f slot_cx=%.1f tip_gx=%.1f)"
					% [i, tip.x, expected_local, slot_cx, tip_gx]
				)
		else:
			_fail("case %d : PortraitSlot rect valide" % i)
	if xs.size() == 5 and xs[0] < xs[1] and xs[1] < xs[2] and xs[2] < xs[3] and xs[3] < xs[4]:
		_ok("cases 0..4 : abscisses strictement croissantes")
	else:
		_fail("cases 0..4 : abscisses strictement croissantes (xs=%s)" % str(xs))
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame


func _check_neutral_pointer() -> void:
	var bubble: Control = _dialogue()
	if bubble == null:
		_fail("neutre : DialogueBubble")
		return
	bubble.call("show_dialogue", -1, "", LINE)
	await _wait_layout()
	var mode: String = str(bubble.call("get_pointer_mode"))
	var visible_ptr: bool = bool(bubble.call("is_pointer_visible"))
	if mode == "none" and not visible_ptr:
		_ok("show_dialogue(-1) : mode neutre, aucune pointe")
	else:
		_fail("show_dialogue(-1) : mode=%s vis=%s" % [mode, str(visible_ptr)])
	bubble.call("set_pointer_target", "none")
	await process_frame
	mode = str(bubble.call("get_pointer_mode"))
	visible_ptr = bool(bubble.call("is_pointer_visible"))
	if mode == "none" and not visible_ptr:
		_ok("set_pointer_target(none) : aucune pointe")
	else:
		_fail("set_pointer_target(none) : mode=%s vis=%s" % [mode, str(visible_ptr)])
	if bubble.has_method("show_neutral_dialogue"):
		bubble.call("show_neutral_dialogue", LINE)
		await _wait_layout()
		mode = str(bubble.call("get_pointer_mode"))
		visible_ptr = bool(bubble.call("is_pointer_visible"))
		if mode == "none" and not visible_ptr:
			_ok("show_neutral_dialogue : aucune pointe")
		else:
			_fail("show_neutral_dialogue : mode=%s vis=%s" % [mode, str(visible_ptr)])
	if _main.has_method("hide_dialogue"):
		_main.call("hide_dialogue")
	await process_frame


func _check_colors() -> void:
	var bubble: Control = _dialogue()
	if bubble == null:
		_fail("couleurs : DialogueBubble")
		return
	var fill: Color = DialogueBubbleScript.COLOR_BUBBLE_BG
	var edge: Color = DialogueBubbleScript.COLOR_BUBBLE_BORDER
	var fill_ok: bool = fill.is_equal_approx(Color(0.05, 0.04, 0.035, 0.90))
	var edge_ok: bool = edge.is_equal_approx(Color(0.75, 0.62, 0.34, 0.75))
	if bubble.has_method("get_pointer_fill_color"):
		fill_ok = fill_ok and (bubble.call("get_pointer_fill_color") as Color).is_equal_approx(fill)
	if bubble.has_method("get_pointer_edge_color"):
		edge_ok = edge_ok and (bubble.call("get_pointer_edge_color") as Color).is_equal_approx(edge)
	if fill_ok:
		_ok("pointe : fond identique à COLOR_BUBBLE_BG")
	else:
		_fail("pointe : fond identique à COLOR_BUBBLE_BG")
	if edge_ok:
		_ok("pointe : arêtes identiques à COLOR_BUBBLE_BORDER")
	else:
		_fail("pointe : arêtes identiques à COLOR_BUBBLE_BORDER")
