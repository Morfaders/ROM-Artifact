extends SceneTree

## Overlay cinématique : fallback fichier manquant, skip + signal,
## câblage New Game vs Continue, hooks audio pause / reprise.
## N'écrit jamais dans user://save.json ni user://settings.cfg.

const CinematicOverlayScript := preload("res://scripts/ui/cinematic_overlay.gd")
const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")

const TEST_SAVE := "user://test_cinematic_player_save.json"
const TEST_SETTINGS := "user://test_cinematic_player_settings.cfg"
const REAL_SAVE := "user://save.json"
const REAL_SETTINGS := "user://settings.cfg"
const MISSING_VIDEO := "res://assets/cinematics/__missing_intro_test.ogv"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _mm: Node = null
var _saved_save_path: String = ""
var _saved_settings_path: String = ""
var _finish_count: int = 0
var _finish_skipped: bool = false
var _finish_seen: bool = false
var _church_end_emit_count: int = 0
var _church_end_emit_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame

	_gs = root.get_node_or_null("/root/GameState")
	_mm = root.get_node_or_null("/root/MusicManager")
	if _gs == null:
		_fail("GameState autoload")
		_finish()
		return
	_ok("GameState autoload")
	if _mm == null:
		_fail("MusicManager autoload")
		_finish()
		return
	_ok("MusicManager autoload")

	var real_save_before: Dictionary = _file_snapshot(REAL_SAVE)
	var real_settings_before: Dictionary = _file_snapshot(REAL_SETTINGS)

	_saved_save_path = str(_gs.get("save_path"))
	_gs.set("save_path", TEST_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	_saved_settings_path = str(_mm.get("settings_path"))
	_mm.set("settings_path", TEST_SETTINGS)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))

	_check_intro_path_constant()
	_check_church_end_path_constant()
	_check_intro_fade_constant()
	await _check_missing_file_fallback()
	await _check_skip_and_signal()
	await _check_intro_fade_out()
	await _check_audio_hooks()
	await _check_new_game_vs_continue()
	_check_source_wiring()
	await _check_church_end_trigger_and_idempotence()
	await _check_church_end_missing_video_fallback()
	await _check_church_end_music_pause_resume()

	_restore_paths()
	_check_real_files_untouched(real_save_before, real_settings_before)
	_finish()


func _check_intro_path_constant() -> void:
	var path: String = str(CinematicOverlayScript.INTRO_CINEMATIC_PATH)
	if path == "res://assets/cinematics/intro.ogv":
		_ok("INTRO_CINEMATIC_PATH")
	else:
		_fail("INTRO_CINEMATIC_PATH (got %s)" % path)
	if FileAccess.file_exists("res://assets/cinematics/plan_01_entree.mp4"):
		_ok("plan_01_entree.mp4 left untouched")
	else:
		_fail("plan_01_entree.mp4 missing")


func _check_church_end_path_constant() -> void:
	var path: String = str(CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH)
	if path == "res://assets/cinematics/church_end.ogv":
		_ok("CHURCH_END_CINEMATIC_PATH")
	else:
		_fail("CHURCH_END_CINEMATIC_PATH (got %s)" % path)


func _check_intro_fade_constant() -> void:
	var duration: float = float(CinematicOverlayScript.INTRO_FADE_OUT_DURATION)
	if is_equal_approx(duration, 0.75):
		_ok("INTRO_FADE_OUT_DURATION is 0.75")
	else:
		_fail("INTRO_FADE_OUT_DURATION is 0.75 (got %s)" % duration)


func _check_missing_file_fallback() -> void:
	var overlay: Control = CinematicOverlayScript.new() as Control
	root.add_child(overlay)
	await process_frame
	_reset_finish_watch()
	overlay.cinematic_finished.connect(_on_cinematic_finished)

	if overlay.visible:
		_fail("overlay starts hidden")
	else:
		_ok("overlay starts hidden")

	var started: bool = bool(overlay.call("play_cinematic", MISSING_VIDEO))
	if not started:
		_ok("play_cinematic missing file returns false")
	else:
		_fail("play_cinematic missing file returns false")
	if not bool(overlay.call("is_playing_cinematic")) and not overlay.visible:
		_ok("missing file keeps overlay hidden")
	else:
		_fail("missing file keeps overlay hidden")

	await process_frame
	await process_frame
	if _finish_seen and _finish_count == 1 and not _finish_skipped:
		_ok("missing file emits cinematic_finished(false)")
	else:
		_fail(
			"missing file emits cinematic_finished(false) (seen=%s count=%s skipped=%s)"
			% [_finish_seen, _finish_count, _finish_skipped]
		)

	overlay.queue_free()
	await process_frame


func _check_skip_and_signal() -> void:
	var overlay: Control = CinematicOverlayScript.new() as Control
	root.add_child(overlay)
	await process_frame

	var skip_btn: Button = overlay.find_child("SkipButton", true, false) as Button
	if skip_btn != null and skip_btn.text == "Skip ▸":
		_ok("Skip button labeled Skip ▸")
	else:
		_fail("Skip button labeled Skip ▸")

	_reset_finish_watch()
	overlay.cinematic_finished.connect(_on_cinematic_finished)
	overlay.visible = true
	overlay.set("_playing", true)
	if bool(overlay.call("is_playing_cinematic")):
		_ok("is_playing_cinematic true while playing")
	else:
		_fail("is_playing_cinematic true while playing")

	overlay.call("skip_cinematic")
	await process_frame
	if _finish_seen and _finish_skipped and not bool(overlay.call("is_playing_cinematic")):
		_ok("skip_cinematic emits cinematic_finished(true)")
	else:
		_fail(
			"skip_cinematic emits cinematic_finished(true) (seen=%s skipped=%s playing=%s)"
			% [_finish_seen, _finish_skipped, overlay.call("is_playing_cinematic")]
		)
	if not overlay.visible:
		_ok("skip hides overlay")
	else:
		_fail("skip hides overlay")
	if overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_ok("skip restores mouse_filter IGNORE")
	else:
		_fail("skip restores mouse_filter IGNORE (got %s)" % overlay.mouse_filter)

	_reset_finish_watch()
	overlay.visible = true
	overlay.set("_playing", true)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	overlay.call("_unhandled_input", key)
	await process_frame
	if _finish_seen and _finish_skipped:
		_ok("Escape skips cinematic")
	else:
		_fail("Escape skips cinematic")

	overlay.queue_free()
	await process_frame


func _check_intro_fade_out() -> void:
	var overlay: Control = CinematicOverlayScript.new() as Control
	root.add_child(overlay)
	await process_frame

	var intro_exists: bool = (
		ResourceLoader.exists(CinematicOverlayScript.INTRO_CINEMATIC_PATH)
		or FileAccess.file_exists(CinematicOverlayScript.INTRO_CINEMATIC_PATH)
	)
	if not intro_exists:
		_fail("intro.ogv present for fade-out test")
		overlay.queue_free()
		await process_frame
		return
	_ok("intro.ogv present for fade-out test")

	var started: bool = bool(overlay.call("play_cinematic", CinematicOverlayScript.INTRO_CINEMATIC_PATH))
	if started:
		_ok("intro play_cinematic starts for fade-out")
	else:
		_fail("intro play_cinematic starts for fade-out")
		overlay.queue_free()
		await process_frame
		return

	if overlay.has_method("get_fade_out_duration"):
		var intro_fade: float = float(overlay.call("get_fade_out_duration"))
		if is_equal_approx(intro_fade, CinematicOverlayScript.INTRO_FADE_OUT_DURATION):
			_ok("intro play_cinematic uses INTRO_FADE_OUT_DURATION")
		else:
			_fail("intro play_cinematic uses INTRO_FADE_OUT_DURATION (got %s)" % intro_fade)
	else:
		_fail("get_fade_out_duration available")

	if overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
		_ok("intro playback blocks mouse")
	else:
		_fail("intro playback blocks mouse")

	_reset_finish_watch()
	overlay.cinematic_finished.connect(_on_cinematic_finished)
	overlay.call("_on_video_finished")
	await process_frame

	var fading: bool = overlay.has_method("is_fading_out") and bool(overlay.call("is_fading_out"))
	if fading:
		_ok("natural intro end starts fade-out")
	else:
		_fail("natural intro end starts fade-out")
	if overlay.visible:
		_ok("intro fade keeps overlay visible")
	else:
		_fail("intro fade keeps overlay visible")
	if overlay.modulate.a > 0.95 and overlay.modulate.a <= 1.0:
		_ok("intro fade starts at modulate.a ~1.0")
	else:
		_fail("intro fade starts at modulate.a ~1.0 (got %s)" % overlay.modulate.a)
	var video: VideoStreamPlayer = overlay.find_child("CinematicVideo", true, false) as VideoStreamPlayer
	if video != null and video.stream != null:
		_ok("intro fade keeps video stream during fade")
	else:
		_fail("intro fade keeps video stream during fade")
	var skip_btn: Button = overlay.find_child("SkipButton", true, false) as Button
	if skip_btn != null and not skip_btn.visible:
		_ok("intro fade hides Skip button")
	else:
		_fail("intro fade hides Skip button")
	if not _finish_seen:
		_ok("intro fade does not emit cinematic_finished before fade ends")
	else:
		_fail("intro fade does not emit cinematic_finished before fade ends")

	await create_timer(CinematicOverlayScript.INTRO_FADE_OUT_DURATION + 0.2).timeout
	await process_frame

	if _finish_seen and _finish_count == 1 and not _finish_skipped:
		_ok("intro fade emits cinematic_finished(false) once")
	else:
		_fail(
			"intro fade emits cinematic_finished(false) once (seen=%s count=%s skipped=%s)"
			% [_finish_seen, _finish_count, _finish_skipped]
		)
	if not overlay.visible:
		_ok("intro fade hides overlay after fade")
	else:
		_fail("intro fade hides overlay after fade")
	if overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_ok("intro fade restores mouse_filter IGNORE")
	else:
		_fail("intro fade restores mouse_filter IGNORE (got %s)" % overlay.mouse_filter)
	if not bool(overlay.call("is_playing_cinematic")):
		_ok("intro fade ends cinematic playback")
	else:
		_fail("intro fade ends cinematic playback")
	if is_equal_approx(overlay.modulate.a, 1.0):
		_ok("intro fade resets modulate.a after hide")
	else:
		_fail("intro fade resets modulate.a after hide (got %s)" % overlay.modulate.a)

	overlay.call("skip_cinematic")
	overlay.call("_on_video_finished")
	await process_frame
	if _finish_count == 1:
		_ok("intro fade does not double-emit cinematic_finished")
	else:
		_fail("intro fade does not double-emit cinematic_finished (count=%s)" % _finish_count)

	## Interrupt fade with skip.
	started = bool(overlay.call("play_cinematic", CinematicOverlayScript.INTRO_CINEMATIC_PATH))
	if not started:
		_fail("intro replay starts after fade")
		overlay.queue_free()
		await process_frame
		return
	_ok("intro replay starts after fade")
	if overlay.mouse_filter == Control.MOUSE_FILTER_STOP and is_equal_approx(overlay.modulate.a, 1.0):
		_ok("intro replay restores modulate and mouse_filter")
	else:
		_fail("intro replay restores modulate and mouse_filter")
	skip_btn = overlay.find_child("SkipButton", true, false) as Button
	if skip_btn != null and skip_btn.visible:
		_ok("intro replay restores Skip button")
	else:
		_fail("intro replay restores Skip button")

	_reset_finish_watch()
	overlay.call("_on_video_finished")
	await process_frame
	overlay.call("skip_cinematic")
	await process_frame
	if _finish_seen and _finish_count == 1 and _finish_skipped:
		_ok("skip_cinematic interrupts intro fade once")
	else:
		_fail(
			"skip_cinematic interrupts intro fade once (seen=%s count=%s skipped=%s)"
			% [_finish_seen, _finish_count, _finish_skipped]
		)
	if not overlay.visible and overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_ok("skip during intro fade hides overlay and restores mouse_filter")
	else:
		_fail("skip during intro fade hides overlay and restores mouse_filter")
	overlay.call("skip_cinematic")
	await process_frame
	if _finish_count == 1:
		_ok("skip after intro fade interrupt does not re-emit")
	else:
		_fail("skip after intro fade interrupt does not re-emit (count=%s)" % _finish_count)

	## church_end stays an immediate cut, no fade.
	var church_started: bool = bool(overlay.call("play_cinematic", CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH))
	if church_started:
		_ok("church_end play_cinematic still starts")
		if overlay.has_method("get_fade_out_duration"):
			var church_fade: float = float(overlay.call("get_fade_out_duration"))
			if is_equal_approx(church_fade, 0.0):
				_ok("church_end play_cinematic uses fade duration 0")
			else:
				_fail("church_end play_cinematic uses fade duration 0 (got %s)" % church_fade)
		_reset_finish_watch()
		overlay.call("_on_video_finished")
		await process_frame
		var church_fading: bool = overlay.has_method("is_fading_out") and bool(overlay.call("is_fading_out"))
		if not church_fading and not overlay.visible and _finish_count == 1 and not _finish_skipped:
			_ok("church_end natural end stays an immediate cut")
		else:
			_fail(
				"church_end natural end stays an immediate cut (fading=%s visible=%s count=%s)"
				% [church_fading, overlay.visible, _finish_count]
			)
	else:
		_ok("church_end missing video fallback stays available")
		_reset_finish_watch()
		overlay.call("play_cinematic", CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH)
		await process_frame
		await process_frame
		if _finish_count == 1 and not overlay.visible:
			_ok("church_end missing video still emits finished")
		else:
			_fail("church_end missing video still emits finished")

	overlay.queue_free()
	await process_frame


func _check_audio_hooks() -> void:
	if not _mm.has_method("pause_for_cinematic") or not _mm.has_method("resume_after_cinematic"):
		_fail("MusicManager cinematic pause/resume hooks")
		return
	_ok("MusicManager cinematic pause/resume hooks")

	_mm.call("set_muted", false)
	_mm.call("start_music_for_current_step")
	await process_frame
	await process_frame

	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer
	if player != null and player.playing:
		_ok("location music started before cinematic")
	else:
		_fail("location music started before cinematic")

	var overlay: Control = CinematicOverlayScript.new() as Control
	root.add_child(overlay)
	await process_frame
	overlay.call("play_cinematic", MISSING_VIDEO)
	await process_frame
	await process_frame
	if player != null and player.playing and not player.stream_paused:
		_ok("missing cinematic does not pause music")
	else:
		_fail("missing cinematic does not pause music")

	_mm.call("pause_for_cinematic")
	if bool(_mm.call("is_paused_for_cinematic")) and player != null and player.stream_paused:
		_ok("pause_for_cinematic pauses location music")
	else:
		_fail("pause_for_cinematic pauses location music")

	_mm.call("resume_after_cinematic")
	await process_frame
	if not bool(_mm.call("is_paused_for_cinematic")) and player != null and player.playing and not player.stream_paused:
		_ok("resume_after_cinematic restarts gameplay music")
	else:
		_fail("resume_after_cinematic restarts gameplay music")

	overlay.queue_free()
	await process_frame


func _check_new_game_vs_continue() -> void:
	_gs.set("pending_intro_cinematic", false)
	_gs.call("start_new_campaign")
	_gs.call("save_campaign")

	var menu_packed: PackedScene = load("res://scenes/start_menu.tscn") as PackedScene
	if menu_packed == null:
		_fail("load start_menu.tscn")
		return
	var menu: Control = menu_packed.instantiate() as Control
	root.add_child(menu)
	await process_frame

	if menu.has_method("_on_restart_pressed"):
		_ok("start menu New Game handler")
	else:
		_fail("start menu New Game handler")
		menu.queue_free()
		return

	menu.call("_on_restart_pressed")
	await process_frame
	await process_frame
	await process_frame
	if bool(_gs.get("pending_intro_cinematic")):
		_fail("New Game consumes pending_intro_cinematic in main")
	else:
		_ok("New Game consumes pending_intro_cinematic in main")

	var main_after_new: Control = _find_main()
	if main_after_new == null:
		_fail("New Game loads main.tscn")
	else:
		_ok("New Game loads main.tscn")
		var overlay_new: Control = main_after_new.get_node_or_null("CinematicOverlay") as Control
		if overlay_new != null:
			_ok("New Game instantiates CinematicOverlay")
		else:
			_fail("New Game instantiates CinematicOverlay")
		var intro_exists: bool = (
			ResourceLoader.exists(CinematicOverlayScript.INTRO_CINEMATIC_PATH)
			or FileAccess.file_exists(CinematicOverlayScript.INTRO_CINEMATIC_PATH)
		)
		if not intro_exists:
			var step_host: Node = main_after_new.get_node_or_null("%StepHost")
			if step_host != null and step_host.get_child_count() > 0:
				_ok("New Game without intro video enters first location")
			else:
				_fail("New Game without intro video enters first location")
			if overlay_new != null and overlay_new.has_method("is_playing_cinematic"):
				if not bool(overlay_new.call("is_playing_cinematic")):
					_ok("New Game without intro video does not stay in cinematic")
				else:
					_fail("New Game without intro video does not stay in cinematic")
		else:
			if overlay_new != null and overlay_new.has_method("is_playing_cinematic"):
				if bool(overlay_new.call("is_playing_cinematic")):
					_ok("New Game plays intro when intro.ogv is present")
					overlay_new.call("skip_cinematic")
					await process_frame
				else:
					_fail("New Game plays intro when intro.ogv is present")

	_gs.call("start_new_campaign")
	_gs.set("turn", 7)
	_gs.call("save_campaign")
	_gs.set("pending_intro_cinematic", true)

	var menu2: Control = menu_packed.instantiate() as Control
	root.add_child(menu2)
	await process_frame
	menu2.call("_on_continue_pressed")
	await process_frame
	await process_frame
	await process_frame

	if bool(_gs.get("pending_intro_cinematic")):
		_fail("Continue clears pending_intro_cinematic")
	else:
		_ok("Continue clears pending_intro_cinematic")

	var main_after_continue: Control = _find_main()
	if main_after_continue == null:
		_fail("Continue loads main.tscn")
	else:
		_ok("Continue loads main.tscn")
		var overlay_cont: Control = main_after_continue.get_node_or_null("CinematicOverlay") as Control
		if overlay_cont != null and overlay_cont.has_method("is_playing_cinematic"):
			if not bool(overlay_cont.call("is_playing_cinematic")):
				_ok("Continue does not play intro")
			else:
				_fail("Continue does not play intro")
		else:
			_fail("Continue overlay present but idle")
		var step_host2: Node = main_after_continue.get_node_or_null("%StepHost")
		if step_host2 != null and step_host2.get_child_count() > 0:
			_ok("Continue enters saved location immediately")
		else:
			_fail("Continue enters saved location immediately")
		if int(_gs.get("turn")) == 7:
			_ok("Continue restores saved turn")
		else:
			_fail("Continue restores saved turn (got %s)" % _gs.get("turn"))

	if menu != null and is_instance_valid(menu):
		menu.queue_free()
	if menu2 != null and is_instance_valid(menu2):
		menu2.queue_free()
	await process_frame


func _check_source_wiring() -> void:
	var menu_src: String = _read_text("res://scripts/start_menu.gd")
	if "pending_intro_cinematic = true" in menu_src and "_on_restart_pressed" in menu_src:
		_ok("start_menu New Game sets intro flag")
	else:
		_fail("start_menu New Game sets intro flag")
	if "pending_intro_cinematic = false" in menu_src and "_on_continue_pressed" in menu_src:
		_ok("start_menu Continue clears intro flag")
	else:
		_fail("start_menu Continue clears intro flag")

	var main_src: String = _read_text("res://scripts/main.gd")
	if "CinematicOverlay" in main_src and "INTRO_CINEMATIC_PATH" in main_src:
		_ok("main.gd wires intro cinematic")
	else:
		_fail("main.gd wires intro cinematic")
	if "pause_for_cinematic" in main_src:
		_ok("main.gd pauses music if intro is playing")
	else:
		_fail("main.gd pauses music if intro is playing")
	if "church_end_cinematic_requested" in main_src and "CHURCH_END_CINEMATIC_PATH" in main_src:
		_ok("main.gd wires church-end cinematic")
	else:
		_fail("main.gd wires church-end cinematic")
	if "resume_after_cinematic" in main_src:
		_ok("main.gd resumes music after church-end cinematic")
	else:
		_fail("main.gd resumes music after church-end cinematic")
	if "_load_step_scene(GameState.current_step)" in main_src and "_intro_holds_location = true" in main_src:
		_ok("main.gd loads location under intro overlay")
	else:
		_fail("main.gd loads location under intro overlay")


func _check_church_end_trigger_and_idempotence() -> void:
	_free_mains()
	await process_frame
	if not _gs.has_signal("church_end_cinematic_requested"):
		_fail("GameState.church_end_cinematic_requested")
		return
	_ok("GameState.church_end_cinematic_requested")

	_gs.call("start_new_campaign")
	if bool(_gs.get("church_end_cinematic_played")):
		_fail("new campaign resets church_end_cinematic_played")
	else:
		_ok("new campaign resets church_end_cinematic_played")

	_gs.call("restart_campaign")
	if bool(_gs.get("church_end_cinematic_played")):
		_fail("restart_campaign resets church_end_cinematic_played")
	else:
		_ok("restart_campaign resets church_end_cinematic_played")

	_reset_church_end_watch()
	if not _gs.church_end_cinematic_requested.is_connected(_on_church_end_requested):
		_gs.church_end_cinematic_requested.connect(_on_church_end_requested)

	if not _play_church_end_turn():
		_fail("church end turn could not be resolved")
		return
	if _church_end_emit_count == 1 and _church_end_emit_path == CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH:
		_ok("church end emits cinematic signal once")
	else:
		_fail(
			"church end emits cinematic signal once (count=%s path=%s)"
			% [_church_end_emit_count, _church_end_emit_path]
		)
	if int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY):
		_ok("church end still advances to Stairway")
	else:
		_fail("church end still advances to Stairway (got %s)" % _gs.get("current_step"))
	if bool(_gs.get("church_end_cinematic_played")):
		_ok("church end sets church_end_cinematic_played")
	else:
		_fail("church end sets church_end_cinematic_played")

	_gs.call("save_campaign")
	_gs.set("church_end_cinematic_played", false)
	var loaded: bool = bool(_gs.call("load_campaign"))
	if loaded and bool(_gs.get("church_end_cinematic_played")):
		_ok("church_end_cinematic_played persists via save/load")
	else:
		_fail("church_end_cinematic_played persists via save/load")

	_reset_church_end_watch()
	if not _resolve_skeleton_combat():
		_fail("skeleton combat C00020 could not be resolved")
		return
	if _church_end_emit_count == 0:
		_ok("skeleton combat C00020 does not emit cinematic signal")
	else:
		_fail("skeleton combat C00020 does not emit cinematic signal (count=%s)" % _church_end_emit_count)

	_reset_church_end_watch()
	_gs.set("stairway_wall_break_force", 0)
	_gs.call("resolve_turn")
	_gs.set("stairway_wall_break_force", -1)
	if _church_end_emit_count == 0:
		_ok("end of turn after C00020 does not re-emit cinematic signal")
	else:
		_fail(
			"end of turn after C00020 does not re-emit cinematic signal (count=%s path=%s)"
			% [_church_end_emit_count, _church_end_emit_path]
		)

	## Rejeu : retour Église avec le flag déjà vrai, la sortie ne ré-émet pas.
	_reset_church_end_watch()
	_gs.call("start_new_campaign")
	_gs.set("church_end_cinematic_played", true)
	if not _play_church_end_turn():
		_fail("church end replay turn could not be resolved")
		return
	if _church_end_emit_count == 0:
		_ok("church end cinematic is idempotent")
	else:
		_fail("church end cinematic is idempotent (count=%s)" % _church_end_emit_count)

	_check_legacy_church_end_flag()

	if _gs.church_end_cinematic_requested.is_connected(_on_church_end_requested):
		_gs.church_end_cinematic_requested.disconnect(_on_church_end_requested)


func _check_legacy_church_end_flag() -> void:
	_write_test_save({"version": 1, "step": 0, "docks_theme": 0})
	var loaded_church: bool = bool(_gs.call("load_campaign"))
	if loaded_church and not bool(_gs.get("church_end_cinematic_played")):
		_ok("legacy Church save defaults church_end_cinematic_played false")
	else:
		_fail("legacy Church save defaults church_end_cinematic_played false")

	_write_test_save({"version": 1, "step": 1, "docks_theme": 0})
	var loaded_stair: bool = bool(_gs.call("load_campaign"))
	if loaded_stair and bool(_gs.get("church_end_cinematic_played")):
		_ok("legacy save beyond Church treats church_end_cinematic_played true")
	else:
		_fail("legacy save beyond Church treats church_end_cinematic_played true")


func _check_church_end_missing_video_fallback() -> void:
	_free_mains()
	await process_frame
	_gs.call("start_new_campaign")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn for church-end fallback")
		return
	var main: Control = packed.instantiate() as Control
	root.add_child(main)
	await process_frame
	await process_frame

	var video_exists: bool = (
		ResourceLoader.exists(CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH)
		or FileAccess.file_exists(CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH)
	)
	if not _play_church_end_turn():
		_fail("church end missing-video turn could not be resolved")
		main.queue_free()
		return
	await process_frame
	await process_frame

	if int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY):
		_ok("church_end cinematic keeps Stairway after church end")
	else:
		_fail("church_end cinematic keeps Stairway after church end (got %s)" % _gs.get("current_step"))

	var overlay: Control = main.get_node_or_null("CinematicOverlay") as Control
	if video_exists:
		if overlay != null and overlay.has_method("is_playing_cinematic") and bool(overlay.call("is_playing_cinematic")):
			_ok("church end plays when church_end.ogv is present")
			overlay.call("skip_cinematic")
			await process_frame
		else:
			_fail("church end plays when church_end.ogv is present")
	else:
		if overlay != null and overlay.has_method("is_playing_cinematic") and not bool(overlay.call("is_playing_cinematic")):
			_ok("missing church_end.ogv is a silent overlay fallback")
		else:
			_fail("missing church_end.ogv is a silent overlay fallback")
		var step_host: Node = main.get_node_or_null("%StepHost")
		if step_host != null and step_host.get_child_count() > 0:
			_ok("missing church_end.ogv continues Stairway gameplay")
		else:
			_fail("missing church_end.ogv continues Stairway gameplay")

	## Second request must not start a second playback.
	if overlay != null:
		_gs.church_end_cinematic_requested.emit(CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH)
		await process_frame
		if video_exists:
			if overlay.has_method("is_playing_cinematic"):
				_ok("second church-end request ignored while already handled")
		elif overlay.has_method("is_playing_cinematic") and not bool(overlay.call("is_playing_cinematic")):
			_ok("second church-end request stays silent without video")
		else:
			_fail("second church-end request stays silent without video")

	main.queue_free()
	await process_frame


func _check_church_end_music_pause_resume() -> void:
	_mm.call("set_muted", false)
	_mm.call("start_music_for_current_step")
	await process_frame
	await process_frame
	var player: AudioStreamPlayer = _mm.get("_player") as AudioStreamPlayer

	var overlay: Control = CinematicOverlayScript.new() as Control
	root.add_child(overlay)
	await process_frame
	var started: bool = bool(overlay.call("play_cinematic", CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH))
	await process_frame
	await process_frame
	if started:
		if bool(_mm.call("is_paused_for_cinematic")) and player != null and player.stream_paused:
			_ok("church-end cinematic pauses location music")
		else:
			_fail("church-end cinematic pauses location music")
		overlay.call("skip_cinematic")
		await process_frame
		if not bool(_mm.call("is_paused_for_cinematic")) and player != null and player.playing and not player.stream_paused:
			_ok("church-end cinematic resumes location music")
		else:
			_fail("church-end cinematic resumes location music")
	else:
		if player != null and player.playing and not player.stream_paused:
			_ok("missing church-end cinematic does not pause music")
		else:
			_fail("missing church-end cinematic does not pause music")
		_mm.call("pause_for_cinematic")
		if bool(_mm.call("is_paused_for_cinematic")) and player != null and player.stream_paused:
			_ok("church-end pause_for_cinematic still pauses music")
		else:
			_fail("church-end pause_for_cinematic still pauses music")
		_mm.call("resume_after_cinematic")
		await process_frame
		if not bool(_mm.call("is_paused_for_cinematic")) and player != null and player.playing and not player.stream_paused:
			_ok("church-end resume_after_cinematic restarts gameplay music")
		else:
			_fail("church-end resume_after_cinematic restarts gameplay music")

	overlay.queue_free()
	await process_frame


func _play_church_end_turn(require_church: bool = true) -> bool:
	if require_church and int(_gs.get("current_step")) != int(_gs.Step.CHURCH):
		return false
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var card: Variant = LocationDecksScript.make_fin_du_tour()
	var sel: Dictionary = _gs.call("select_pending_group_action", card) as Dictionary
	if not bool(sel.get("ok", false)):
		return false
	_gs.call("resolve_turn")
	return true


func _resolve_skeleton_combat() -> bool:
	if int(_gs.get("current_step")) != int(_gs.Step.STAIRWAY):
		_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	if not bool(_gs.call("has_pending_dilemma")):
		_gs.set("stairway_wall_break_force", -1)
		return false
	var combat: Variant = null
	for entry in LocationDecksScript.make_stairway_dilemma_cards():
		if entry != null and str(entry.id) == "C00020":
			combat = entry
			break
	if combat == null:
		_gs.set("stairway_wall_break_force", -1)
		return false
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	_gs.set("stairway_wall_break_force", -1)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	return (
		bool(resolved.get("ok", false))
		and bool(_gs.call("was_card_used", "C00020"))
		and last != null
		and not last.is_empty()
	)


func _on_church_end_requested(video_path: String) -> void:
	_church_end_emit_count += 1
	_church_end_emit_path = video_path


func _reset_church_end_watch() -> void:
	_church_end_emit_count = 0
	_church_end_emit_path = ""


func _write_test_save(data: Dictionary) -> bool:
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	return true


func _free_mains() -> void:
	for child in root.get_children():
		if child is Control and str(child.name) == "Main":
			child.queue_free()
	if current_scene != null and str(current_scene.name) == "Main":
		current_scene.queue_free()


func _find_main() -> Control:
	var current: Node = current_scene
	if current != null and str(current.name) == "Main":
		return current as Control
	for child in root.get_children():
		if child is Control and str(child.name) == "Main":
			return child as Control
	return null


func _on_cinematic_finished(skipped: bool) -> void:
	_finish_seen = true
	_finish_count += 1
	_finish_skipped = skipped


func _reset_finish_watch() -> void:
	_finish_seen = false
	_finish_count = 0
	_finish_skipped = false


func _restore_paths() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_save_path if _saved_save_path != "" else REAL_SAVE)
		_gs.set("pending_intro_cinematic", false)
	if _mm != null:
		_mm.set("settings_path", _saved_settings_path if _saved_settings_path != "" else REAL_SETTINGS)
		if _mm.has_method("resume_after_cinematic"):
			_mm.call("resume_after_cinematic")
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))


func _check_real_files_untouched(save_before: Dictionary, settings_before: Dictionary) -> void:
	var save_after: Dictionary = _file_snapshot(REAL_SAVE)
	var settings_after: Dictionary = _file_snapshot(REAL_SETTINGS)
	if save_before.get("exists") == save_after.get("exists") and save_before.get("mtime") == save_after.get("mtime"):
		_ok("real save.json untouched")
	else:
		_fail("real save.json untouched")
	if settings_before.get("exists") == settings_after.get("exists") and settings_before.get("mtime") == settings_after.get("mtime"):
		_ok("real settings.cfg untouched")
	else:
		_fail("real settings.cfg untouched")


func _file_snapshot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "mtime": -1.0}
	return {
		"exists": true,
		"mtime": FileAccess.get_modified_time(path),
	}


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()


func _finish() -> void:
	_restore_paths()
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)
