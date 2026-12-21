extends Node

signal volume_changed
signal guardian_voice_finished

const BUS_MASTER := "Master"
const BUS_MUSIQUE := "Musique"
const BUS_PAROLES := "Paroles"
const BUS_VFX := "VFX"

const DEFAULT_MASTER := 1.0
const DEFAULT_MUSIQUE := 0.7
const DEFAULT_PAROLES := 1.0
const DEFAULT_VFX := 1.0

## Remplaçable par les tests (jamais écrire dans le vrai fichier depuis un test).
var settings_path: String = "user://settings.cfg"

var volume: float = DEFAULT_MUSIQUE
var muted: bool = false

var _player: AudioStreamPlayer
var _current_path: String = ""
var _music_enabled: bool = false
var _voice_player: AudioStreamPlayer
var _voice_path: String = ""

## Musique de combat (piste choisie par Anthony, 2026-12-17).
const COMBAT_MUSIC_PATH := "res://assets/audio/music/combat_piano_heartbeat.mp3"
const COMBAT_MUSIC_VOLUME_DB := -6.0
const COMBAT_FADE_OUT_SEC := 1.2
const LOCATION_FADE_IN_SEC := 1.6
const LOCATION_FADE_IN_DELAY_SEC := 0.25

var _combat_player: AudioStreamPlayer
var _combat_active: bool = false
var _location_paused_for_combat: bool = false
var _paused_for_cinematic: bool = false
var _location_fade_linear: float = 1.0
var _combat_fade_linear: float = 1.0
var _combat_fading_out: bool = false
var _fade_tween: Tween = null


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = BUS_MUSIQUE
	add_child(_player)
	_combat_player = AudioStreamPlayer.new()
	_combat_player.bus = BUS_MUSIQUE
	add_child(_combat_player)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = BUS_PAROLES
	add_child(_voice_player)
	if not _voice_player.finished.is_connected(_on_guardian_voice_player_finished):
		_voice_player.finished.connect(_on_guardian_voice_player_finished)
	load_audio_settings()
	_apply_volume()
	GameState.step_changed.connect(_on_step_changed)
	GameState.campaign_restarted.connect(_on_campaign_restarted)


func start_music_for_current_step() -> void:
	_music_enabled = true
	_play_for_step(GameState.current_step, true)


func guardian_voice_bus() -> String:
	return BUS_PAROLES


func stop_guardian_voice() -> void:
	_voice_path = ""
	if _voice_player != null:
		_voice_player.stop()


func is_guardian_voice_playing() -> bool:
	return _voice_player != null and _voice_player.playing


func get_guardian_voice_length() -> float:
	if _voice_player == null or _voice_player.stream == null:
		return 0.0
	return float(_voice_player.stream.get_length())


func _on_guardian_voice_player_finished() -> void:
	guardian_voice_finished.emit()


## Lecture d'un clip voix sur le bus Paroles. En headless / sans audio : stoppe
## la voix en cours et ne joue rien, sans erreur.
func play_guardian_voice(path: String) -> void:
	stop_guardian_voice()
	var cleaned: String = path.strip_edges()
	if cleaned == "":
		return
	if not _can_play_voice_audio():
		return
	if _voice_player == null:
		return
	if not ResourceLoader.exists(cleaned) and not FileAccess.file_exists(cleaned):
		return
	var stream: Resource = load(cleaned)
	if stream == null or not (stream is AudioStream):
		return
	_voice_player.bus = BUS_PAROLES
	_voice_player.stream = stream
	_voice_path = cleaned
	_voice_player.play()


func _can_play_voice_audio() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if OS.has_feature("headless"):
		return false
	return true


func play_combat_music() -> void:
	if _combat_player == null:
		return
	if _combat_fading_out or _fade_tween != null:
		_kill_fade_tween()
		_combat_fading_out = false
		_combat_fade_linear = 1.0
		_location_fade_linear = 1.0
		if _player != null and _player.playing:
			_player.stream_paused = true
			_location_paused_for_combat = true
	if _combat_active and _combat_player.playing:
		return
	_combat_active = true
	if _player != null and _player.playing and not _player.stream_paused:
		_player.stream_paused = true
		_location_paused_for_combat = true
	var stream: Resource = load(COMBAT_MUSIC_PATH)
	if stream == null or not (stream is AudioStreamMP3):
		return
	var mp3: AudioStreamMP3 = (stream as AudioStreamMP3).duplicate() as AudioStreamMP3
	mp3.loop = true
	_combat_player.stream = mp3
	_apply_volume()
	_combat_player.play()


func pause_for_cinematic() -> void:
	_paused_for_cinematic = true
	if _player != null and _player.playing:
		_player.stream_paused = true
	if _combat_player != null and _combat_player.playing:
		_combat_player.stream_paused = true


func resume_after_cinematic() -> void:
	_paused_for_cinematic = false
	if _combat_player != null and _combat_active:
		_combat_player.stream_paused = false
	if _player != null:
		if _location_paused_for_combat or _combat_active:
			_player.stream_paused = true
		else:
			_player.stream_paused = false
	start_music_for_current_step()
	if _player != null and not _location_paused_for_combat and not _combat_active:
		_player.stream_paused = false


func is_paused_for_cinematic() -> bool:
	return _paused_for_cinematic


func stop_combat_music() -> void:
	if not _combat_active and not _combat_fading_out:
		return
	_kill_fade_tween()
	_combat_active = false
	_combat_fading_out = false
	if _combat_player != null:
		_combat_player.stop()
	_combat_fade_linear = 1.0
	_location_fade_linear = 1.0
	if _location_paused_for_combat and _player != null:
		_player.stream_paused = false
	_location_paused_for_combat = false
	_apply_volume()


func stop_combat_music_with_fade(fade_out_sec: float = COMBAT_FADE_OUT_SEC, fade_in_sec: float = LOCATION_FADE_IN_SEC) -> void:
	if not _combat_active:
		return
	if fade_out_sec <= 0.0 and fade_in_sec <= 0.0:
		stop_combat_music()
		return
	_combat_active = false
	_combat_fading_out = true
	_kill_fade_tween()
	var resume_location: bool = _location_paused_for_combat and _player != null
	_location_paused_for_combat = false

	var has_tweens: bool = false
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)

	if _combat_player != null and _combat_player.playing and fade_out_sec > 0.0:
		_fade_tween.tween_method(_set_combat_fade_linear, _combat_fade_linear, 0.0, fade_out_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_fade_tween.tween_callback(_on_combat_fade_out_done).set_delay(fade_out_sec)
		has_tweens = true
	elif _combat_player != null:
		_combat_player.stop()
		_combat_fade_linear = 1.0

	if resume_location:
		_location_fade_linear = 0.0
		_apply_volume()
		_player.stream_paused = false
		if fade_in_sec > 0.0:
			var delay: float = minf(LOCATION_FADE_IN_DELAY_SEC, fade_out_sec * 0.5) if fade_out_sec > 0.0 else 0.0
			_fade_tween.tween_method(_set_location_fade_linear, 0.0, 1.0, fade_in_sec).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			has_tweens = true
		else:
			_location_fade_linear = 1.0
			_apply_volume()

	if not has_tweens:
		_kill_fade_tween()
		_on_combat_fade_tween_finished()
		return
	_fade_tween.finished.connect(_on_combat_fade_tween_finished, CONNECT_ONE_SHOT)


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _set_combat_fade_linear(value: float) -> void:
	_combat_fade_linear = value
	_apply_volume()


func _set_location_fade_linear(value: float) -> void:
	_location_fade_linear = value
	_apply_volume()


func _on_combat_fade_out_done() -> void:
	if _combat_player != null:
		_combat_player.stop()
	_combat_fade_linear = 1.0


func _on_combat_fade_tween_finished() -> void:
	if not _combat_fading_out:
		_fade_tween = null
		return
	_combat_fading_out = false
	_fade_tween = null
	if not _combat_active and _combat_player != null:
		_combat_player.stop()
	_combat_fade_linear = 1.0
	_location_fade_linear = 1.0
	_apply_volume()


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	set_bus_volume(BUS_MUSIQUE, volume, false)
	_apply_volume()
	save_audio_settings()
	volume_changed.emit()


func set_muted(value: bool) -> void:
	muted = value
	_apply_volume()
	volume_changed.emit()


func get_bus_volume(bus_name: String) -> float:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return 0.0
	if AudioServer.is_bus_mute(idx):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(idx)), 0.0, 1.0)


func set_bus_volume(bus_name: String, value: float, persist: bool = true) -> void:
	var linear: float = clampf(value, 0.0, 1.0)
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	if linear <= 0.0:
		AudioServer.set_bus_mute(idx, true)
		AudioServer.set_bus_volume_db(idx, linear_to_db(0.0001))
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear))
	if bus_name == BUS_MUSIQUE:
		volume = linear
	if persist:
		save_audio_settings()
		if bus_name == BUS_MUSIQUE:
			volume_changed.emit()


func load_audio_settings() -> void:
	var master_v: float = DEFAULT_MASTER
	var musique_v: float = DEFAULT_MUSIQUE
	var paroles_v: float = DEFAULT_PAROLES
	var vfx_v: float = DEFAULT_VFX
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		master_v = float(cfg.get_value("audio", "master", DEFAULT_MASTER))
		musique_v = float(cfg.get_value("audio", "musique", DEFAULT_MUSIQUE))
		paroles_v = float(cfg.get_value("audio", "paroles", DEFAULT_PAROLES))
		vfx_v = float(cfg.get_value("audio", "vfx", DEFAULT_VFX))
	set_bus_volume(BUS_MASTER, master_v, false)
	set_bus_volume(BUS_MUSIQUE, musique_v, false)
	set_bus_volume(BUS_PAROLES, paroles_v, false)
	set_bus_volume(BUS_VFX, vfx_v, false)
	volume = get_bus_volume(BUS_MUSIQUE)
	_apply_volume()


func save_audio_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("audio", "master", get_bus_volume(BUS_MASTER))
	cfg.set_value("audio", "musique", get_bus_volume(BUS_MUSIQUE))
	cfg.set_value("audio", "paroles", get_bus_volume(BUS_PAROLES))
	cfg.set_value("audio", "vfx", get_bus_volume(BUS_VFX))
	cfg.save(settings_path)


func set_docks_theme(index: int) -> void:
	GameState.docks_theme = index
	if not _music_enabled:
		return
	if GameState.current_step == GameState.Step.DOCKS:
		_play_for_step(GameState.Step.DOCKS, true)


func _on_step_changed(step: GameState.Step) -> void:
	if not _music_enabled:
		return
	_play_for_step(step, false)


func _on_campaign_restarted() -> void:
	stop_guardian_voice()
	if _combat_active or _combat_fading_out:
		stop_combat_music()
	if not _music_enabled:
		return
	_play_for_step(GameState.Step.CHURCH, true)


func _apply_volume() -> void:
	if muted:
		if _player != null:
			_player.volume_db = -80.0
		if _combat_player != null:
			_combat_player.volume_db = -80.0
		return
	if _player != null:
		_player.volume_db = -80.0 if _location_fade_linear <= 0.0001 else linear_to_db(_location_fade_linear)
	if _combat_player != null:
		_combat_player.volume_db = -80.0 if _combat_fade_linear <= 0.0001 else (COMBAT_MUSIC_VOLUME_DB + linear_to_db(_combat_fade_linear))


func _path_for_step(step: GameState.Step) -> String:
	match step:
		GameState.Step.CHURCH:
			return "res://assets/audio/music/sanctuary_candlelight.mp3"
		GameState.Step.STAIRWAY:
			return "res://assets/audio/music/hidden_stairway.mp3"
		GameState.Step.WATER_CHAMBER:
			return "res://assets/audio/music/subterranean_aqueduct.mp3"
		GameState.Step.SOUTERRAINS:
			## Réutilise la piste aqueduc (souterrain) — pas de nouvelle musique.
			return "res://assets/audio/music/subterranean_aqueduct.mp3"
		GameState.Step.DOCKS:
			if GameState.docks_theme == 1:
				return "res://assets/audio/music/thieves_harp.mp3"
			return "res://assets/audio/music/smugglers_dock.mp3"
		_:
			return ""


func _play_for_step(step: GameState.Step, force_restart: bool) -> void:
	var path: String = _path_for_step(step)
	if path.is_empty():
		return
	if not force_restart and path == _current_path and _player.playing:
		return
	var stream: Resource = load(path)
	if stream == null or not (stream is AudioStreamMP3):
		return
	var mp3: AudioStreamMP3 = (stream as AudioStreamMP3).duplicate() as AudioStreamMP3
	mp3.loop = true
	_player.stream = mp3
	_current_path = path
	_player.play()
	if _combat_active:
		_player.stream_paused = true
		_location_paused_for_combat = true
	elif _paused_for_cinematic:
		_player.stream_paused = true
	elif not _combat_fading_out:
		_location_fade_linear = 1.0
		_apply_volume()
