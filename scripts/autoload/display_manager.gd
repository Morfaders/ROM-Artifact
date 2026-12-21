extends Node

signal fullscreen_changed(is_fullscreen: bool)

var _fullscreen: bool = true
var _windowed_size: Vector2i = Vector2i.ZERO


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	set_fullscreen(true)


func is_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return _fullscreen
	var mode: int = DisplayServer.window_get_mode()
	return (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)


func set_fullscreen(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		if _fullscreen == enabled:
			return
		_fullscreen = enabled
		fullscreen_changed.emit(_fullscreen)
		return

	var before: bool = is_fullscreen()

	if enabled:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
			_windowed_size = DisplayServer.window_get_size()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		var size: Vector2i = _windowed_size
		if size.x <= 0 or size.y <= 0:
			size = Vector2i(
				int(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
				int(ProjectSettings.get_setting("display/window/size/viewport_height", 720))
			)
		DisplayServer.window_set_size(size)
		var usable: Rect2i = DisplayServer.screen_get_usable_rect(
			DisplayServer.window_get_current_screen()
		)
		var pos: Vector2i = usable.position + Vector2i(
			(usable.size.x - size.x) / 2,
			(usable.size.y - size.y) / 2
		)
		DisplayServer.window_set_position(pos)

	_fullscreen = enabled
	var after: bool = is_fullscreen()
	if before != after:
		fullscreen_changed.emit(after)


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen())


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if key.alt_pressed and (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
