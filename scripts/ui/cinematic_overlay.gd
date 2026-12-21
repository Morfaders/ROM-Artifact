class_name CinematicOverlay
extends Control

## Full-screen cinematic player. Hidden when idle; skip via button, Escape, Space, or Enter.

signal cinematic_finished(skipped: bool)

const INTRO_CINEMATIC_PATH := "res://assets/cinematics/intro.ogv"
const CHURCH_END_CINEMATIC_PATH := "res://assets/cinematics/church_end.ogv"
const INTRO_FADE_OUT_DURATION := 0.75
const Z_OVERLAY := 120
const SKIP_LABEL := "Skip ▸"
const SKIP_MARGIN := 16.0
const SKIP_SIZE := Vector2(92.0, 28.0)

var _bg: ColorRect = null
var _video: VideoStreamPlayer = null
var _skip_btn: Button = null
var _built: bool = false
var _playing: bool = false
var _finishing: bool = false
var _fading_out: bool = false
var _music_held: bool = false
var _finished_emitted: bool = false
var _fade_out_duration: float = 0.0
var _fade_tween: Tween = null


func _ready() -> void:
	_ensure_built()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_unhandled_input(true)


func play_cinematic(video_path: String, fade_out_duration: float = -1.0) -> bool:
	_ensure_built()
	_kill_fade_tween()
	_reset_playback_visuals()
	if _playing or _fading_out:
		skip_cinematic()
	_finished_emitted = false
	_fading_out = false
	_fade_out_duration = _resolve_fade_out_duration(video_path, fade_out_duration)
	if not _video_available(video_path):
		_fallback_missing()
		return false
	var stream: VideoStream = _load_video_stream(video_path)
	if stream == null:
		_fallback_missing()
		return false
	_video.stream = stream
	_video.expand = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_playing = true
	_layout_video()
	_hold_music()
	_video.play()
	if not _video.is_playing():
		_release_music()
		_playing = false
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_video.stream = null
		_fallback_missing()
		return false
	call_deferred("_layout_video")
	return true


func skip_cinematic() -> void:
	if not _playing and not _fading_out:
		return
	_finish(true)


func is_playing_cinematic() -> bool:
	return _playing or _fading_out


func is_fading_out() -> bool:
	return _fading_out


func get_fade_out_duration() -> float:
	return _fade_out_duration


func _resolve_fade_out_duration(video_path: String, fade_out_duration: float) -> float:
	if fade_out_duration >= 0.0:
		return fade_out_duration
	if video_path.strip_edges() == INTRO_CINEMATIC_PATH:
		return INTRO_FADE_OUT_DURATION
	return 0.0


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	name = "CinematicOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = Z_OVERLAY
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	visible = false

	_bg = ColorRect.new()
	_bg.name = "CinematicBackground"
	_bg.color = Color(0.02, 0.02, 0.03, 1.0)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bg)

	_video = VideoStreamPlayer.new()
	_video.name = "CinematicVideo"
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.finished.connect(_on_video_finished)
	add_child(_video)

	_skip_btn = Button.new()
	_skip_btn.name = "SkipButton"
	_skip_btn.text = SKIP_LABEL
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.flat = true
	_skip_btn.custom_minimum_size = SKIP_SIZE
	_skip_btn.add_theme_font_size_override("font_size", 13)
	_skip_btn.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78, 0.92))
	_skip_btn.add_theme_color_override("font_hover_color", Color(0.96, 0.92, 0.78, 1.0))
	_skip_btn.pressed.connect(skip_cinematic)
	add_child(_skip_btn)

	if not resized.is_connected(_layout_video):
		resized.connect(_layout_video)
	_layout_video()


func _video_available(video_path: String) -> bool:
	var path: String = video_path.strip_edges()
	if path == "":
		return false
	if ResourceLoader.exists(path):
		return true
	return FileAccess.file_exists(path)


func _load_video_stream(video_path: String) -> VideoStream:
	if ResourceLoader.exists(video_path):
		var loaded: Resource = load(video_path)
		if loaded is VideoStream:
			return loaded as VideoStream
	if FileAccess.file_exists(video_path) and video_path.get_extension().to_lower() == "ogv":
		var theora := VideoStreamTheora.new()
		theora.file = video_path
		return theora
	return null


func _layout_video() -> void:
	if _video == null:
		return
	var area: Vector2 = size
	if area.x < 2.0 or area.y < 2.0:
		area = get_viewport_rect().size
	var video_size := Vector2(16.0, 9.0)
	var tex: Texture2D = _video.get_video_texture()
	if tex != null:
		var tex_size: Vector2 = tex.get_size()
		if tex_size.x > 1.0 and tex_size.y > 1.0:
			video_size = tex_size
	var scale: float = minf(area.x / video_size.x, area.y / video_size.y)
	var fitted := video_size * scale
	_video.size = fitted
	_video.position = Vector2((area.x - fitted.x) * 0.5, (area.y - fitted.y) * 0.5)
	if _skip_btn != null:
		_skip_btn.size = SKIP_SIZE
		_skip_btn.position = Vector2(
			area.x - SKIP_SIZE.x - SKIP_MARGIN,
			area.y - SKIP_SIZE.y - SKIP_MARGIN
		)


func _fallback_missing() -> void:
	visible = false
	_playing = false
	_fading_out = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_playback_visuals()
	if is_inside_tree():
		call_deferred("_emit_fallback_finished")
	else:
		_emit_finished(false)


func _emit_fallback_finished() -> void:
	_emit_finished(false)


func _on_video_finished() -> void:
	if not _playing or _fading_out or _finishing:
		return
	if _fade_out_duration > 0.0 and is_inside_tree():
		_begin_fade_out()
		return
	_finish(false)


func _begin_fade_out() -> void:
	if _fading_out or _finishing:
		return
	_fading_out = true
	if _skip_btn != null:
		_skip_btn.visible = false
	modulate.a = 1.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_kill_fade_tween()
	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_SINE)
	_fade_tween.set_ease(Tween.EASE_IN_OUT)
	_fade_tween.tween_property(self, "modulate:a", 0.0, _fade_out_duration)
	_fade_tween.finished.connect(_on_fade_out_finished, CONNECT_ONE_SHOT)


func _on_fade_out_finished() -> void:
	if not _fading_out or _finishing:
		return
	_finish(false)


func _finish(skipped: bool) -> void:
	if _finishing:
		return
	_finishing = true
	## Allow a later playback (or a test that sets _playing again) to emit once.
	_finished_emitted = false
	_kill_fade_tween()
	_playing = false
	_fading_out = false
	if _video != null:
		_video.stop()
		_video.stream = null
	visible = false
	modulate.a = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _skip_btn != null:
		_skip_btn.visible = true
	_release_music()
	_emit_finished(skipped)
	_finishing = false


func _emit_finished(skipped: bool) -> void:
	if _finished_emitted:
		return
	_finished_emitted = true
	cinematic_finished.emit(skipped)


func _reset_playback_visuals() -> void:
	modulate.a = 1.0
	if _skip_btn != null:
		_skip_btn.visible = true
	if _bg != null:
		_bg.mouse_filter = Control.MOUSE_FILTER_STOP


func _kill_fade_tween() -> void:
	if _fade_tween != null and is_instance_valid(_fade_tween):
		_fade_tween.kill()
	_fade_tween = null


func _unhandled_input(event: InputEvent) -> void:
	if not _playing and not _fading_out:
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE or key.keycode == KEY_SPACE or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		skip_cinematic()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _hold_music() -> void:
	var mm: Node = get_node_or_null("/root/MusicManager")
	if mm == null:
		return
	if mm.has_method("pause_for_cinematic"):
		mm.call("pause_for_cinematic")
		_music_held = true


func _release_music() -> void:
	if not _music_held:
		return
	_music_held = false
	var mm: Node = get_node_or_null("/root/MusicManager")
	if mm == null:
		return
	if mm.has_method("resume_after_cinematic"):
		mm.call("resume_after_cinematic")
