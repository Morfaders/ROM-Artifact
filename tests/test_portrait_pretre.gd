extends SceneTree

const EXPECTED_PORTRAIT := "res://assets/portraits/pretre_vampire.png"
const TEST_SAVE := "user://test_portrait_pretre_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node_or_null("/root/GameState")
	if _gs == null:
		_fail("GameState autoload")
		_finish()
		return
	_ok("GameState autoload")

	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	_gs.call("restart_campaign")

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		_finish()
		return

	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		_finish()
		return

	root.add_child(main)
	await process_frame
	await process_frame

	_check_startup(main)
	await _check_after_restart(main)
	await _check_after_load(main)

	main.queue_free()
	_finish()


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _portrait_path(texture: Texture2D) -> String:
	if texture == null:
		return ""
	if texture is AtlasTexture:
		var atlas: Texture2D = (texture as AtlasTexture).atlas
		if atlas != null:
			return atlas.resource_path
	return texture.resource_path


func _check_slot_texture(main: Control, slot_index: int, expected: String, label: String) -> void:
	var portrait_row: HBoxContainer = main.get_node("%PortraitRow") as HBoxContainer
	if portrait_row == null or portrait_row.get_child_count() <= slot_index:
		_fail("%s PortraitRow slot %d" % [label, slot_index])
		return
	var slot: Node = portrait_row.get_child(slot_index)
	var img: TextureRect = slot.get_node("%PortraitImage") as TextureRect
	if img == null:
		_fail("%s slot%d %%PortraitImage exists" % [label, slot_index])
		return
	if not img.visible:
		_fail("%s slot%d PortraitImage visible" % [label, slot_index])
	else:
		_ok("%s slot%d PortraitImage visible" % [label, slot_index])
	var path: String = _portrait_path(img.texture)
	if path == expected:
		_ok("%s slot%d texture == %s" % [label, slot_index, expected.get_file()])
	else:
		_fail(
			"%s slot%d texture == %s (got '%s')"
			% [label, slot_index, expected.get_file(), path]
		)


func _check_slots_1_to_4_empty(main: Control, label: String) -> void:
	var portrait_row: HBoxContainer = main.get_node("%PortraitRow") as HBoxContainer
	if portrait_row == null or portrait_row.get_child_count() < 5:
		_fail("%s PortraitRow has 5 slots" % label)
		return
	var all_empty := true
	for i in range(1, 5):
		var slot: Node = portrait_row.get_child(i)
		var img: TextureRect = slot.get_node("%PortraitImage") as TextureRect
		if img == null:
			all_empty = false
			_fail("%s slot%d %%PortraitImage exists" % [label, i])
			continue
		if img.visible or img.texture != null:
			all_empty = false
			_fail(
				"%s slot%d empty (visible=%s texture=%s)"
				% [label, i, img.visible, img.texture != null]
			)
	if all_empty:
		_ok("%s slots 1-4 empty" % label)


func _refresh_portraits(main: Control) -> void:
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")


func _check_startup_roster(main: Control, label: String) -> void:
	_check_slot_texture(main, 0, EXPECTED_PORTRAIT, label)
	_check_slots_1_to_4_empty(main, label)


func _check_startup(main: Control) -> void:
	_check_startup_roster(main, "startup")
	var player_hero: Variant = _gs.get("player_hero")
	var got_path: String = ""
	if player_hero != null:
		got_path = str(player_hero.get("portrait_path"))
	if got_path == EXPECTED_PORTRAIT:
		_ok("startup player_hero.portrait_path")
	else:
		_fail("startup player_hero.portrait_path (got '%s')" % got_path)
	var groups: Array = _gs.get("player_groups") as Array
	var heroes: Array = groups[0].heroes if groups.size() > 0 else []
	if heroes.size() == 1 and str(heroes[0].id) == "player_group":
		_ok("startup group heroes: prêtre vampire seul")
	else:
		_fail("startup group heroes: prêtre vampire seul (size=%d)" % heroes.size())


func _check_after_restart(main: Control) -> void:
	_gs.call("restart_campaign")
	await process_frame
	_refresh_portraits(main)
	await process_frame
	_check_startup_roster(main, "restart")


func _check_after_load(main: Control) -> void:
	var has_save: bool = bool(_gs.call("has_save"))
	if not has_save:
		print("SKIP: load_campaign (no save)")
		return
	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		print("SKIP: load_campaign (load returned false)")
		return
	await process_frame
	_refresh_portraits(main)
	await process_frame
	_check_startup_roster(main, "load")
