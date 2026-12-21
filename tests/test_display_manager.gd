extends SceneTree

var _failed: int = 0
var _passed: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_project_godot()
	_check_display_manager_source()
	_check_autoload_api()
	_check_ui_call_sites()
	_finish()


func _finish() -> void:
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	return file.get_as_text()


func _check_project_godot() -> void:
	var text: String = _read_text("res://project.godot")
	if text.is_empty():
		_fail("project.godot readable")
		return
	_ok("project.godot readable")

	if "window/size/mode=3" in text:
		_ok("project.godot window/size/mode=3")
	else:
		_fail("project.godot window/size/mode=3")

	if "window/size/mode=2" in text:
		_fail("project.godot no longer has window/size/mode=2")
	else:
		_ok("project.godot no longer has window/size/mode=2")


func _check_display_manager_source() -> void:
	var text: String = _read_text("res://scripts/autoload/display_manager.gd")
	if text.is_empty():
		_fail("display_manager.gd readable")
		return
	_ok("display_manager.gd readable")

	if "WINDOW_MODE_FULLSCREEN" in text:
		_ok("display_manager.gd contains WINDOW_MODE_FULLSCREEN")
	else:
		_fail("display_manager.gd contains WINDOW_MODE_FULLSCREEN")

	if "WINDOW_MODE_MAXIMIZED" in text:
		_fail("display_manager.gd no longer has WINDOW_MODE_MAXIMIZED")
	else:
		_ok("display_manager.gd no longer has WINDOW_MODE_MAXIMIZED")

	if "WINDOW_FLAG_BORDERLESS" in text:
		_ok("display_manager.gd contains WINDOW_FLAG_BORDERLESS")
	else:
		_fail("display_manager.gd contains WINDOW_FLAG_BORDERLESS")


func _check_autoload_api() -> void:
	var dm: Node = root.get_node_or_null("/root/DisplayManager")
	if dm == null:
		_fail("DisplayManager autoload exists")
		return
	_ok("DisplayManager autoload exists")

	if not dm.has_method("set_fullscreen"):
		_fail("DisplayManager.set_fullscreen exists")
		return
	if not dm.has_method("is_fullscreen"):
		_fail("DisplayManager.is_fullscreen exists")
		return
	if not dm.has_method("toggle_fullscreen"):
		_fail("DisplayManager.toggle_fullscreen exists")
		return
	_ok("DisplayManager API methods exist")

	dm.call("set_fullscreen", true)
	dm.call("set_fullscreen", false)
	dm.call("toggle_fullscreen")
	_ok("set_fullscreen / toggle_fullscreen no error")

	var fs_value: Variant = dm.call("is_fullscreen")
	if typeof(fs_value) == TYPE_BOOL:
		_ok("is_fullscreen returns bool")
	else:
		_fail("is_fullscreen returns bool (got %s)" % type_string(typeof(fs_value)))


func _check_ui_call_sites() -> void:
	for path in ["res://scripts/main.gd", "res://scripts/start_menu.gd"]:
		var text: String = _read_text(path)
		var short_name: String = path.get_file()
		if text.is_empty():
			_fail("%s readable" % short_name)
			continue
		if "DisplayManager.is_fullscreen" in text:
			_ok("%s uses DisplayManager.is_fullscreen" % short_name)
		else:
			_fail("%s uses DisplayManager.is_fullscreen" % short_name)
		if "DisplayManager.set_fullscreen" in text:
			_ok("%s uses DisplayManager.set_fullscreen" % short_name)
		else:
			_fail("%s uses DisplayManager.set_fullscreen" % short_name)
		if "fullscreen_changed" in text:
			_ok("%s uses fullscreen_changed" % short_name)
		else:
			_fail("%s uses fullscreen_changed" % short_name)
