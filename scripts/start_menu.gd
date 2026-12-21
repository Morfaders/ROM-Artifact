extends Control

@onready var continue_button: Button = %ContinueButton
@onready var restart_button: Button = %RestartButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton
@onready var settings_panel: PanelContainer = %SettingsPanel
@onready var volume_slider: HSlider = %VolumeSlider
@onready var music_bus_slider: HSlider = %MusicBusSlider
@onready var voice_bus_slider: HSlider = %VoiceBusSlider
@onready var vfx_bus_slider: HSlider = %VfxBusSlider
@onready var mute_check: CheckButton = %MuteCheck
@onready var fullscreen_button: CheckButton = %FullscreenButton
@onready var skip_combat_check: CheckButton = %SkipCombatCheck
@onready var debug_restart_button: Button = %DebugRestartButton

## Remplaçable par les tests (jamais écrire dans le vrai settings.cfg depuis un test).
var settings_path: String = "user://settings.cfg"
var skip_combat_animation: bool = false


func _ready() -> void:
	continue_button.disabled = not GameState.has_save()
	continue_button.pressed.connect(_on_continue_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	_setup_ui_buttons()
	_setup_audio_controls()


func _setup_ui_buttons() -> void:
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	debug_restart_button.pressed.connect(_on_debug_restart_pressed)
	fullscreen_button.set_pressed_no_signal(DisplayManager.is_fullscreen())
	fullscreen_button.toggled.connect(_on_fullscreen_toggled)
	DisplayManager.fullscreen_changed.connect(_on_fullscreen_changed)
	_load_skip_combat_setting()
	skip_combat_check.set_pressed_no_signal(skip_combat_animation)
	skip_combat_check.toggled.connect(_on_skip_combat_toggled)


func _setup_audio_controls() -> void:
	_configure_bus_slider(volume_slider, MusicManager.get_bus_volume(MusicManager.BUS_MASTER))
	_configure_bus_slider(music_bus_slider, MusicManager.get_bus_volume(MusicManager.BUS_MUSIQUE))
	_configure_bus_slider(voice_bus_slider, MusicManager.get_bus_volume(MusicManager.BUS_PAROLES))
	_configure_bus_slider(vfx_bus_slider, MusicManager.get_bus_volume(MusicManager.BUS_VFX))
	mute_check.set_pressed_no_signal(MusicManager.muted)
	volume_slider.value_changed.connect(_on_master_volume_changed)
	music_bus_slider.value_changed.connect(_on_volume_changed)
	voice_bus_slider.value_changed.connect(_on_voice_volume_changed)
	vfx_bus_slider.value_changed.connect(_on_vfx_volume_changed)
	mute_check.toggled.connect(_on_mute_toggled)
	MusicManager.volume_changed.connect(_on_music_volume_changed)


func _configure_bus_slider(slider: HSlider, value: float) -> void:
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.set_value_no_signal(value)


func _on_settings_pressed() -> void:
	settings_panel.visible = not settings_panel.visible
	if settings_panel.visible:
		skip_combat_check.set_pressed_no_signal(skip_combat_animation)


func _input(event: InputEvent) -> void:
	if not settings_panel.visible:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos: Vector2 = mb.global_position
	if settings_panel.get_global_rect().has_point(pos):
		return
	if settings_button.get_global_rect().has_point(pos):
		return
	settings_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not settings_panel.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		settings_panel.visible = false
		get_viewport().set_input_as_handled()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_debug_restart_pressed() -> void:
	settings_panel.visible = false
	GameState.start_new_campaign()
	continue_button.disabled = not GameState.has_save()


func _on_continue_pressed() -> void:
	if not GameState.load_campaign():
		continue_button.disabled = true
		return
	GameState.pending_intro_cinematic = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_restart_pressed() -> void:
	GameState.start_new_campaign()
	GameState.pending_intro_cinematic = true
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_master_volume_changed(value: float) -> void:
	MusicManager.set_bus_volume(MusicManager.BUS_MASTER, value)


func _on_volume_changed(value: float) -> void:
	MusicManager.set_volume(value)


func _on_voice_volume_changed(value: float) -> void:
	MusicManager.set_bus_volume(MusicManager.BUS_PAROLES, value)


func _on_vfx_volume_changed(value: float) -> void:
	MusicManager.set_bus_volume(MusicManager.BUS_VFX, value)


func _on_mute_toggled(pressed: bool) -> void:
	MusicManager.set_muted(pressed)


func _on_fullscreen_toggled(pressed: bool) -> void:
	DisplayManager.set_fullscreen(pressed)


func _on_fullscreen_changed(enabled: bool) -> void:
	fullscreen_button.set_pressed_no_signal(enabled)


func _on_skip_combat_toggled(pressed: bool) -> void:
	skip_combat_animation = pressed
	_save_skip_combat_setting()


func _load_skip_combat_setting() -> void:
	skip_combat_animation = false
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		skip_combat_animation = bool(cfg.get_value("gameplay", "skip_combat_animation", false))


func _save_skip_combat_setting() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("gameplay", "skip_combat_animation", skip_combat_animation)
	cfg.save(settings_path)


func _on_music_volume_changed() -> void:
	music_bus_slider.set_value_no_signal(MusicManager.volume)
	mute_check.set_pressed_no_signal(MusicManager.muted)
	volume_slider.set_value_no_signal(MusicManager.get_bus_volume(MusicManager.BUS_MASTER))
	voice_bus_slider.set_value_no_signal(MusicManager.get_bus_volume(MusicManager.BUS_PAROLES))
	vfx_bus_slider.set_value_no_signal(MusicManager.get_bus_volume(MusicManager.BUS_VFX))
