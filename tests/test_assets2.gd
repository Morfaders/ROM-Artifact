extends SceneTree

const FONT_PATHS: Array[String] = [
	"res://assets/fonts/cinzel-latin-400-normal.woff2",
	"res://assets/fonts/cinzel-latin-700-normal.woff2",
	"res://assets/fonts/eb-garamond-latin-500-normal.woff2",
	"res://assets/fonts/source-sans-3-latin-400-normal.woff2",
	"res://assets/fonts/source-sans-3-latin-400-italic.woff2",
	"res://assets/fonts/source-sans-3-latin-600-normal.woff2",
	"res://assets/fonts/source-sans-3-latin-700-normal.woff2",
	"res://assets/fonts/Cinzel.ttf",
]

const GARAMOND_PATH := "res://assets/fonts/eb-garamond-latin-500-normal.woff2"

var _failed: int = 0
var _passed: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_fonts()
	_check_portraits_load()
	_check_main_theme_and_portraits()
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _font_path_matches(font: Font, expected_path: String) -> bool:
	if font == null:
		return false
	if font is FontFile:
		var path: String = (font as FontFile).resource_path
		if path == expected_path:
			return true
	var expected: FontFile = load(expected_path) as FontFile
	return font == expected


func _check_fonts() -> void:
	for path in FONT_PATHS:
		if not ResourceLoader.exists(path):
			_fail("font exists %s" % path)
			continue
		var font: FontFile = load(path) as FontFile
		if font != null:
			_ok("FontFile %s" % path.get_file())
		else:
			_fail("FontFile %s" % path.get_file())


func _check_portraits_load() -> void:
	var slot_script: GDScript = load("res://scripts/ui/portrait_slot.gd") as GDScript
	if slot_script == null:
		_fail("load portrait_slot.gd")
		return
	var paths: Array = slot_script.get_script_constant_map().get("PORTRAIT_PATHS", [])
	if paths.size() != 10:
		_fail("PORTRAIT_PATHS count == 10 (got %d)" % paths.size())
	else:
		_ok("PORTRAIT_PATHS count == 10")
	for path in paths:
		if not ResourceLoader.exists(path):
			_fail("portrait exists %s" % path)
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex != null:
			_ok("Texture2D %s" % String(path).get_file())
		else:
			_fail("Texture2D %s" % String(path).get_file())


func _check_main_theme_and_portraits() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return
	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		return
	root.add_child(main)

	if main.theme != null:
		_ok("main.theme set")
	else:
		_fail("main.theme set")

	if main.theme != null and _font_path_matches(main.theme.default_font, GARAMOND_PATH):
		_ok("theme default_font EB Garamond")
	else:
		_fail("theme default_font EB Garamond")

	var speaker: Label = main.get_node("%SpeakerLabel") as Label
	var body: Label = main.get_node("%BodyLabel") as Label
	if speaker != null and _font_path_matches(speaker.get_theme_font("font"), GARAMOND_PATH):
		_ok("SpeakerLabel EB Garamond")
	else:
		_fail("SpeakerLabel EB Garamond")
	if body != null and _font_path_matches(body.get_theme_font("font"), GARAMOND_PATH):
		_ok("BodyLabel EB Garamond")
	else:
		_fail("BodyLabel EB Garamond")

	var turn_label: Label = main.get_node("%TurnLabel") as Label
	var manage_btn: Button = main.get_node("%GroupManageButton") as Button
	var label_ok := turn_label != null and _font_path_matches(turn_label.get_theme_font("font"), GARAMOND_PATH)
	var button_ok := manage_btn != null and _font_path_matches(manage_btn.get_theme_font("font"), GARAMOND_PATH)
	if label_ok:
		_ok("TurnLabel EB Garamond via theme")
	else:
		_fail("TurnLabel EB Garamond via theme")
	if button_ok:
		_ok("GroupManageButton EB Garamond via theme")
	else:
		_fail("GroupManageButton EB Garamond via theme")

	var portrait_row: HBoxContainer = main.get_node("%PortraitRow") as HBoxContainer
	if portrait_row == null or portrait_row.get_child_count() != 5:
		_fail("PortraitRow has 5 slots")
	else:
		_ok("PortraitRow has 5 slots")

	var paths: Array[String] = []
	var slot_script: Script = load("res://scripts/ui/portrait_slot.gd")
	if slot_script != null:
		var const_map: Dictionary = slot_script.get_script_constant_map()
		var raw: Variant = const_map.get("PORTRAIT_PATHS", [])
		for p in raw:
			paths.append(String(p))

	if portrait_row != null and portrait_row.get_child_count() >= 1 and paths.size() == 10:
		var slot: Node = portrait_row.get_child(0)
		var img: TextureRect = slot.get_node("%PortraitImage") as TextureRect
		if img == null:
			_fail("%PortraitImage exists")
		else:
			_ok("%PortraitImage exists")
			var all_set_ok := true
			for path in paths:
				var tex: Texture2D = load(path) as Texture2D
				slot.call("set_portrait", tex)
				if not img.visible or img.texture != tex:
					all_set_ok = false
					_fail("set_portrait %s" % path.get_file())
				else:
					_ok("set_portrait %s" % path.get_file())
			slot.call("clear")
			if img.visible or img.texture != null:
				_fail("clear hides PortraitImage")
			else:
				_ok("clear hides PortraitImage")
			if not all_set_ok:
				pass

	main.queue_free()
