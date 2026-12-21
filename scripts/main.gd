extends Control

const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")
const GuardianAdvisorScript := preload("res://scripts/ui/guardian_advisor.gd")
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")
const DilemmaOverlayScript := preload("res://scripts/ui/dilemma_overlay.gd")
const CinematicOverlayScript := preload("res://scripts/ui/cinematic_overlay.gd")
const DialogueLinesLib := preload("res://scripts/ui/dialogue_lines.gd")

const STEP_SCENES: Dictionary = {
	GameState.Step.CHURCH: "res://scenes/church.tscn",
	GameState.Step.STAIRWAY: "res://scenes/stairway.tscn",
	GameState.Step.WATER_CHAMBER: "res://scenes/water_chamber.tscn",
	GameState.Step.SOUTERRAINS: "res://scenes/souterrains.tscn",
	GameState.Step.DOCKS: "res://scenes/docks.tscn",
}

const STEP_BACKGROUNDS: Dictionary = {
	GameState.Step.CHURCH: "res://assets/backgrounds/eglise.jpg",
	GameState.Step.STAIRWAY: "res://assets/backgrounds/escalier.jpg",
	GameState.Step.WATER_CHAMBER: "res://assets/backgrounds/salle_eau.jpg",
	## Fond des Souterrains (tunnels voûtés).
	GameState.Step.SOUTERRAINS: "res://assets/backgrounds/souterrains.jpg",
	GameState.Step.DOCKS: "res://assets/backgrounds/docks.jpg",
}

## Icônes statut groupe (rest.png web ≠ Zzz → Label « Zzz » pour idle).
const GROUP_STATUS_ICON_MOVING := "res://assets/icons/groupes/deplacement_24.png"
const GROUP_STATUS_ICON_COMBAT := "res://assets/icons/groupes/combat_24.png"
const GROUP_STATUS_ICON_SIZE := 16

## Pastille ronde du chef (heroes[0]) à gauche des boutons de groupe.
const LEADER_BADGE_SIZE := 40.0
const LEADER_BADGE_OVERHANG := 6.0
const LEADER_BADGE_TEXT_GAP := 6.0
const LEADER_BADGE_BORDER := Color(0.58, 0.58, 0.62, 1.0)
const LEADER_BADGE_EMPTY_BG := Color(0.11, 0.11, 0.13, 1.0)

@onready var group_column: VBoxContainer = %GroupColumn
@onready var step_host: Control = %StepHost
@onready var background_image: TextureRect = %BackgroundImage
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
@onready var dialogue_bubble: Control = %DialogueBubble
@onready var portrait_row: HBoxContainer = %PortraitRow
@onready var group_manage_button: Button = %GroupManageButton
@onready var group_drawer: Control = %GroupDrawer
@onready var character_detail: Control = %CharacterDetailPanel
@onready var next_turn_button: Button = %NextTurnButton
@onready var turn_label: Label = %TurnLabel

## Remplaçable par les tests (jamais écrire dans le vrai settings.cfg depuis un test).
var settings_path: String = "user://settings.cfg"
var skip_combat_animation: bool = false

var _current_scene: Node = null
var guardian_advisor: Control = null
var _combat_overlay: Control = null
var _dilemma_overlay: Control = null
var _cinematic_overlay: Control = null
## True while New Game intro is covering the first location.
var _intro_holds_location: bool = false
## True while the Church-end cinematic overlay is covering the Stairway.
var _church_end_cinematic_active: bool = false
## Changement de lieu différé tant que le dilemme obligatoire est ouvert.
var _dilemma_deferred_step_load: bool = false
## Changement de lieu différé tant que l'overlay de combat est ouvert.
var _combat_deferred_step_load: bool = false
## True entre la résolution du combat et l'affichage de l'overlay.
var _combat_hold_step_load: bool = false
## Lieu où le combat a démarré (avant une éventuelle sortie d'Escalier).
var _combat_origin_step: int = -1
## closed + tree_exited : un seul traitement de fin d'overlay.
var _combat_overlay_close_handled: bool = false
## Visibilité d'origine des CardHand masquées pendant le combat / cinématique.
var _card_hand_vis_backup: Dictionary = {}
## CardDropZone top_level STOP vole les clics du bouton Passer : IGNORE pendant le combat.
var _card_drop_zone_filter_backup: int = -1
## Pendant le combat, ⚙ / ✕ et le panneau Paramètres passent au-dessus de l'overlay.
var _combat_hud_z_elevated: bool = false
var _saved_top_right_z: int = 0
var _saved_settings_panel_z: int = 0
var _saved_top_right_index: int = -1
var _saved_settings_panel_index: int = -1
## Dialogue gameplay : suivi du gardien, dernière réplique, et anti-spam de tour.
var _seen_guardian_id: String = ""
var _last_gameplay_line: String = ""
var _location_dialogue_pending: bool = false
var _event_turn_comment_pending: bool = false
var _wizard_dialogue_queue: Array = []
## Bulle au-dessus du dilemme « wall is collapsing » pour que la réplique reste visible.
var _dialogue_z_elevated_for_dilemma: bool = false
var _saved_dialogue_z: int = 0


func _ready() -> void:
	_setup_audio_controls()
	_setup_ui_buttons()
	_style_turn_column_chrome()
	_wire_hero_clicks()
	_ensure_guardian_advisor()
	_ensure_cinematic_overlay()
	if dialogue_bubble.has_method("set_portrait_row"):
		dialogue_bubble.call("set_portrait_row", portrait_row)
	## Pastille chef + triangle bonus : léger débordement → parents sans clip.
	clip_contents = false
	group_column.clip_contents = false
	var upper: Control = group_column.get_parent() as Control
	if upper != null:
		upper.clip_contents = false
	var root_vbox: Control = upper.get_parent() as Control if upper != null else null
	if root_vbox != null:
		root_vbox.clip_contents = false
	var root_margin: Control = root_vbox.get_parent() as Control if root_vbox != null else null
	if root_margin != null:
		root_margin.clip_contents = false
	_disable_portrait_clip_ancestors()
	GameState.step_changed.connect(_on_step_changed)
	if GameState.has_signal("combat_started"):
		if not GameState.combat_started.is_connected(_on_combat_started):
			GameState.combat_started.connect(_on_combat_started)
	GameState.groups_changed.connect(_on_groups_changed)
	GameState.active_group_changed.connect(_on_active_group_changed)
	GameState.turn_ended.connect(_on_turn_ended)
	GameState.campaign_restarted.connect(_on_campaign_restarted)
	if GameState.has_signal("dilemma_requested"):
		GameState.dilemma_requested.connect(_on_dilemma_requested)
	if GameState.has_signal("night_watch_ui_requested"):
		GameState.night_watch_ui_requested.connect(_on_night_watch_ui_requested)
	if GameState.has_signal("church_end_cinematic_requested"):
		if not GameState.church_end_cinematic_requested.is_connected(_on_church_end_cinematic_requested):
			GameState.church_end_cinematic_requested.connect(_on_church_end_cinematic_requested)
	if GameState.has_signal("water_chamber_wizard_arrived"):
		if not GameState.water_chamber_wizard_arrived.is_connected(_on_water_chamber_wizard_arrived):
			GameState.water_chamber_wizard_arrived.connect(_on_water_chamber_wizard_arrived)
	if GameState.has_signal("stairway_monk_dialogue_requested"):
		if not GameState.stairway_monk_dialogue_requested.is_connected(_on_stairway_monk_dialogue_requested):
			GameState.stairway_monk_dialogue_requested.connect(_on_stairway_monk_dialogue_requested)
	if group_drawer.has_signal("open_changed"):
		group_drawer.open_changed.connect(_on_drawer_open_changed)
	_update_background_image(GameState.current_step)
	if not _try_begin_intro_cinematic():
		_load_step_scene(GameState.current_step)
	MusicManager.start_music_for_current_step()
	if _cinematic_overlay != null and _cinematic_overlay.has_method("is_playing_cinematic"):
		if bool(_cinematic_overlay.call("is_playing_cinematic")):
			MusicManager.pause_for_cinematic()
	_refresh_groups_ui()
	_refresh_portraits()
	_refresh_turn_label()
	_seen_guardian_id = GuardianBonusesLib.normalize(str(GameState.guardian_id))
	call_deferred("_wire_dialogue_skip_voice")
	call_deferred("_maybe_show_cmdline_test_bubble")
	call_deferred("_show_pending_night_watch_if_any")


func _wire_hero_clicks() -> void:
	for i in range(portrait_row.get_child_count()):
		var slot: Node = portrait_row.get_child(i)
		if slot.has_signal("hero_clicked"):
			slot.connect("hero_clicked", _on_hero_clicked)
	if group_drawer.has_signal("hero_clicked"):
		group_drawer.connect("hero_clicked", _on_hero_clicked)


func _on_hero_clicked(hero: GameState.Hero) -> void:
	if character_detail != null and character_detail.has_method("toggle_hero"):
		character_detail.call("toggle_hero", hero)


func show_dialogue(
	speaker_slot_index: int, speaker_name: String, text: String, duration_sec: float = -1.0
) -> void:
	_hide_guardian_advice_bubble()
	dialogue_bubble.call("show_dialogue", speaker_slot_index, speaker_name, text, duration_sec)


func show_guardian_dialogue(text: String) -> void:
	## Même bulle unique que les personnages (emplacement, durée selon le texte, passer, un locuteur).
	if text.strip_edges() == "":
		return
	_hide_guardian_advice_bubble()
	var speaker: String = GuardianBonusesLib.display_name(str(GameState.guardian_id))
	if speaker == "":
		speaker = "Guardian"
	if dialogue_bubble.has_method("show_guardian_dialogue"):
		dialogue_bubble.call("show_guardian_dialogue", speaker, text)
	else:
		dialogue_bubble.call("show_dialogue", 0, speaker, text)


func hide_dialogue() -> void:
	dialogue_bubble.call("hide_dialogue")


func _hide_guardian_advice_bubble() -> void:
	if guardian_advisor != null and guardian_advisor.has_method("clear_advice"):
		guardian_advisor.call("clear_advice")


func _cmdline_has_test_bulle() -> bool:
	for arg in OS.get_cmdline_user_args():
		if str(arg) == "--test-bulle":
			return true
	for arg2 in OS.get_cmdline_args():
		if str(arg2) == "--test-bulle":
			return true
	return false


func _maybe_show_cmdline_test_bubble() -> void:
	## --test-bulle : conserve la réplique de test « yo to you ».
	if not _cmdline_has_test_bulle():
		return
	var speaker_name: String = ""
	var group: GameState.PlayerGroup = GameState.get_active_group()
	if group != null and not group.heroes.is_empty():
		var hero: GameState.Hero = group.heroes[0] as GameState.Hero
		if hero != null:
			speaker_name = hero.name
	show_dialogue(0, speaker_name, "yo to you")


func _setup_ui_buttons() -> void:
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	debug_restart_button.pressed.connect(_on_debug_restart_pressed)
	group_manage_button.pressed.connect(_on_group_manage_pressed)
	next_turn_button.pressed.connect(_on_next_turn_pressed)
	fullscreen_button.set_pressed_no_signal(DisplayManager.is_fullscreen())
	fullscreen_button.toggled.connect(_on_fullscreen_toggled)
	DisplayManager.fullscreen_changed.connect(_on_fullscreen_changed)
	_load_skip_combat_setting()
	skip_combat_check.set_pressed_no_signal(skip_combat_animation)
	skip_combat_check.toggled.connect(_on_skip_combat_toggled)


func _style_turn_column_chrome() -> void:
	## Next Turn : boîte sombre à coins arrondis + double cadre (bordure + cadre intérieur).
	## Plus grand que « Tour N » (info compacte) : action principale de la colonne.
	next_turn_button.custom_minimum_size = Vector2(120, 52)
	next_turn_button.add_theme_font_size_override("font_size", 15)
	var dark := Color(0.1, 0.11, 0.13, 0.96)
	var dark_hover := Color(0.14, 0.15, 0.17, 0.98)
	var dark_pressed := Color(0.08, 0.09, 0.1, 1.0)
	var border := Color(0.55, 0.57, 0.6, 1.0)
	for style_name: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = dark
		if style_name == "hover" or style_name == "hover_pressed":
			sb.bg_color = dark_hover
		elif style_name == "pressed":
			sb.bg_color = dark_pressed
		elif style_name == "disabled":
			sb.bg_color = Color(0.08, 0.08, 0.09, 0.85)
		sb.set_border_width_all(1)
		sb.border_color = border
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 8.0
		sb.content_margin_top = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_bottom = 8.0
		next_turn_button.add_theme_stylebox_override(style_name, sb)
	next_turn_button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	next_turn_button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	next_turn_button.add_theme_color_override("font_pressed_color", Color(0.92, 0.92, 0.94, 1.0))
	next_turn_button.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0, 1.0))
	next_turn_button.add_theme_color_override("font_disabled_color", Color(0.65, 0.65, 0.68, 1.0))

	if next_turn_button.get_node_or_null("InnerFrame") == null:
		var inner := Panel.new()
		inner.name = "InnerFrame"
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		## Inset ~proportionnel à la hauteur 52 (était 3 sur 40).
		inner.offset_left = 4.0
		inner.offset_top = 4.0
		inner.offset_right = -4.0
		inner.offset_bottom = -4.0
		var inner_sb := StyleBoxFlat.new()
		inner_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		inner_sb.set_border_width_all(1)
		inner_sb.border_color = Color(0.42, 0.44, 0.47, 0.75)
		inner_sb.set_corner_radius_all(4)
		inner.add_theme_stylebox_override("panel", inner_sb)
		next_turn_button.add_child(inner)

	## Tour N : info compacte (hauteur ~24).
	var turn_box: Control = turn_label.get_parent() as Control
	if turn_box is PanelContainer:
		turn_box.custom_minimum_size = Vector2(120, 24)
	turn_label.add_theme_font_size_override("font_size", 13)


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


func _on_quit_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/start_menu.tscn")


func _on_debug_restart_pressed() -> void:
	settings_panel.visible = false
	GameState.restart_campaign()


func _on_group_manage_pressed() -> void:
	if group_drawer.has_method("is_open") and bool(group_drawer.call("is_open")):
		if group_drawer.has_method("close_drawer"):
			group_drawer.call("close_drawer")
		return
	if group_drawer.has_method("open_drawer"):
		group_drawer.call("open_drawer")


func _on_next_turn_pressed() -> void:
	if _combat_overlay != null and is_instance_valid(_combat_overlay):
		return
	if _is_dilemma_overlay_open():
		return
	if GameState.has_method("has_pending_dilemma") and bool(GameState.has_pending_dilemma()):
		_show_pending_dilemma_if_any()
		return
	if GameState.has_method("has_pending_night_watch_ui") and bool(GameState.has_pending_night_watch_ui()):
		_show_pending_night_watch_if_any()
		return
	_combat_hold_step_load = true
	var result: Dictionary = GameState.resolve_turn()
	var combat_result: Dictionary = result.get("combat_result", {}) as Dictionary
	if not combat_result.is_empty():
		_show_combat_overlay(combat_result)
	else:
		_combat_hold_step_load = false
		if _combat_deferred_step_load:
			_combat_deferred_step_load = false
			_load_step_scene(GameState.current_step)
	_show_pending_dilemma_if_any()
	_show_pending_night_watch_if_any()


## Instancie l'overlay de combat par-dessus le HUD (tests + Next Turn).
func _show_combat_overlay(combat_result: Dictionary) -> Control:
	return show_combat_overlay(combat_result)


func show_combat_overlay(combat_result: Dictionary) -> Control:
	if _combat_overlay != null and is_instance_valid(_combat_overlay):
		return _combat_overlay
	var overlay: Control = CombatOverlayScript.new() as Control
	_combat_overlay = overlay
	_combat_overlay_close_handled = false
	add_child(overlay)
	move_child(overlay, get_child_count() - 1)
	if overlay.has_signal("closed"):
		overlay.closed.connect(_on_combat_overlay_closed)
	if overlay.has_signal("tree_exited"):
		overlay.tree_exited.connect(_on_combat_overlay_tree_exited)
	_hide_card_hands_for_combat()
	if overlay.has_method("set_ally_anchors"):
		overlay.call("set_ally_anchors", _build_ally_anchors())
	if overlay.has_method("start_combat"):
		overlay.call("start_combat", combat_result)
	if overlay.has_method("set_skip_anchor_rect"):
		overlay.call("set_skip_anchor_rect", _card_action_zone_rect())
	if skip_combat_animation and overlay.has_method("skip_to_end"):
		overlay.call("skip_to_end")
	if overlay.has_method("refresh_skip_button"):
		overlay.call("refresh_skip_button")
	_set_card_drop_zone_combat_passthrough(true)
	_elevate_combat_hud()
	return overlay


## CombatOverlay est plein écran, z_index 80, MOUSE_FILTER_STOP, dernier enfant :
## le picking GUI suit l'ordre des enfants, donc z_index seul ne suffit pas.
func _elevate_combat_hud() -> void:
	if _combat_hud_z_elevated:
		return
	var top_right: Control = _top_right_buttons()
	## Sauver les index AVANT tout move_child (sinon le second index glisse).
	if top_right != null:
		_saved_top_right_z = top_right.z_index
		_saved_top_right_index = top_right.get_index()
	if settings_panel != null:
		_saved_settings_panel_z = settings_panel.z_index
		_saved_settings_panel_index = settings_panel.get_index()
	if top_right != null:
		## Au-dessus de l'overlay (80) et de ses enfants relatifs (bannière 5, VFX 12).
		top_right.z_index = CombatOverlayScript.Z_OVERLAY + 20
		move_child(top_right, get_child_count() - 1)
	if settings_panel != null:
		settings_panel.z_index = CombatOverlayScript.Z_OVERLAY + 20
		move_child(settings_panel, get_child_count() - 1)
	_combat_hud_z_elevated = true


func _restore_combat_hud() -> void:
	if not _combat_hud_z_elevated:
		return
	var top_right: Control = _top_right_buttons()
	if top_right != null:
		top_right.z_index = _saved_top_right_z
		if _saved_top_right_index >= 0:
			move_child(top_right, mini(_saved_top_right_index, get_child_count() - 1))
	if settings_panel != null:
		settings_panel.z_index = _saved_settings_panel_z
		if _saved_settings_panel_index >= 0:
			move_child(settings_panel, mini(_saved_settings_panel_index, get_child_count() - 1))
	_saved_top_right_index = -1
	_saved_settings_panel_index = -1
	_combat_hud_z_elevated = false


func _top_right_buttons() -> Control:
	if settings_button != null:
		return settings_button.get_parent() as Control
	return get_node_or_null("TopRightButtons") as Control


func _build_ally_anchors() -> Dictionary:
	var map: Dictionary = {}
	if portrait_row == null:
		return map
	for child in portrait_row.get_children():
		if child == null or not is_instance_valid(child):
			continue
		## portrait_slot.gd : var hero + set_hero.
		var hero: Variant = child.get("hero")
		if hero == null:
			continue
		var hid: String = str(hero.id)
		if hid != "":
			map[hid] = child
	return map


func _hide_card_hands_for_combat() -> void:
	_card_hand_vis_backup.clear()
	for hand in _find_card_hands():
		if hand == null or not is_instance_valid(hand):
			continue
		_card_hand_vis_backup[hand.get_instance_id()] = hand.visible
		hand.visible = false


func _restore_card_hands_after_combat() -> void:
	for hand in _find_card_hands():
		if hand == null or not is_instance_valid(hand):
			continue
		var iid: int = hand.get_instance_id()
		if _card_hand_vis_backup.has(iid):
			hand.visible = bool(_card_hand_vis_backup[iid])
		else:
			hand.visible = true
	_card_hand_vis_backup.clear()


func _card_drop_zone_node() -> Control:
	var drop_zone: Control = get_node_or_null("%CardDropZone") as Control
	if drop_zone == null:
		drop_zone = find_child("CardDropZone", true, false) as Control
	return drop_zone


func _set_card_drop_zone_combat_passthrough(enabled: bool) -> void:
	var drop_zone: Control = _card_drop_zone_node()
	if drop_zone == null or not is_instance_valid(drop_zone):
		return
	if enabled:
		if _card_drop_zone_filter_backup < 0:
			_card_drop_zone_filter_backup = int(drop_zone.mouse_filter)
		drop_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif _card_drop_zone_filter_backup >= 0:
		drop_zone.mouse_filter = _card_drop_zone_filter_backup as Control.MouseFilter
		_card_drop_zone_filter_backup = -1


func _card_action_zone_rect() -> Rect2:
	## Slot carte bas-droite (CardDropZone, coins en L) au-dessus de Tour / Next Turn.
	var drop_zone: Control = _card_drop_zone_node()
	if drop_zone != null and is_instance_valid(drop_zone):
		var rect: Rect2 = drop_zone.get_global_rect()
		if rect.size.x > 8.0 and rect.size.y > 8.0:
			return rect
	return Rect2()


func _find_card_hands() -> Array:
	var out: Array = []
	_collect_card_hands(self, out)
	return out


func _collect_card_hands(node: Node, out: Array) -> void:
	if node == null:
		return
	if str(node.name) == "CardHand" or (node.get_script() != null and str(node.get_script().resource_path).ends_with("card_hand.gd")):
		out.append(node)
	for child in node.get_children():
		_collect_card_hands(child, out)


func _on_combat_overlay_closed() -> void:
	_on_combat_overlay_finished()


func _on_combat_overlay_tree_exited() -> void:
	_on_combat_overlay_finished()


func _on_combat_started(_info: Dictionary) -> void:
	_combat_origin_step = int(GameState.current_step)


func _on_combat_overlay_finished() -> void:
	## closed + tree_exited : un seul traitement.
	if _combat_overlay_close_handled:
		return
	_combat_overlay_close_handled = true
	## Un vrai combat (overlay) s'est terminé → Repas / Voyage débloqués dans ce lieu.
	## Si le groupe a déjà quitté l'Escalier, ne pas marquer le nouveau lieu.
	var stayed_in_combat_location: bool = (
		_combat_origin_step < 0
		or int(GameState.current_step) == _combat_origin_step
	)
	if stayed_in_combat_location and GameState.has_method("mark_combat_ended_at_current_location"):
		GameState.mark_combat_ended_at_current_location()
	_restore_card_hands_after_combat()
	_set_card_drop_zone_combat_passthrough(false)
	_restore_combat_hud()
	_combat_overlay = null
	_combat_origin_step = -1
	_combat_hold_step_load = false
	## Victoire / fuite Escalier : charger WATER_CHAMBER après fermeture de l'overlay.
	if _combat_deferred_step_load:
		_combat_deferred_step_load = false
		_load_step_scene(GameState.current_step)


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


func _on_step_changed(step: GameState.Step) -> void:
	if _intro_holds_location:
		return
	## Tant que le dilemme obligatoire est ouvert / en attente, ne pas quitter l'Escalier.
	if _is_dilemma_overlay_open():
		_dilemma_deferred_step_load = true
		return
	if GameState.has_method("has_pending_dilemma") and bool(GameState.has_pending_dilemma()):
		_dilemma_deferred_step_load = true
		return
	## Combat encore à l'écran : garder l'Escalier jusqu'à la fermeture de l'overlay.
	if _combat_hold_step_load or _is_combat_overlay_open():
		_combat_deferred_step_load = true
		return
	_dilemma_deferred_step_load = false
	_combat_deferred_step_load = false
	_stop_guardian_voice()
	_load_step_scene(step)


func _on_active_group_changed(_index: int) -> void:
	_refresh_groups_ui()
	_refresh_portraits()


func _on_groups_changed() -> void:
	_refresh_groups_ui()
	_refresh_portraits()
	_maybe_show_guardian_chosen()


func _on_drawer_open_changed(_is_open: bool) -> void:
	_refresh_portraits()


func _on_turn_ended(new_turn: int) -> void:
	turn_label.text = "Turn %d" % new_turn
	_maybe_show_guardian_chosen()
	_maybe_show_turn_dialogue()


func _is_dilemma_overlay_open() -> bool:
	return (
		_dilemma_overlay != null
		and is_instance_valid(_dilemma_overlay)
		and _dilemma_overlay.has_method("is_dilemma_open")
		and bool(_dilemma_overlay.call("is_dilemma_open"))
	)


func _on_dilemma_requested(title: String, cards: Array) -> void:
	show_dilemma_overlay(title, cards)
	_maybe_show_stairway_wall_dialogue(title)


func show_dilemma_overlay(
	title: String,
	cards: Array,
	subtitle: String = "Mandatory choice",
	on_choice: Callable = Callable()
) -> Control:
	var choice_cb: Callable = on_choice if on_choice.is_valid() else Callable(self, "_on_dilemma_card_chosen")
	if _dilemma_overlay != null and is_instance_valid(_dilemma_overlay):
		if _dilemma_overlay.has_signal("dilemma_card_inspected"):
			if not _dilemma_overlay.dilemma_card_inspected.is_connected(_on_dilemma_card_inspected):
				_dilemma_overlay.dilemma_card_inspected.connect(_on_dilemma_card_inspected)
		if _dilemma_overlay.has_method("show_dilemma"):
			_dilemma_overlay.call("show_dilemma", title, cards, choice_cb, subtitle)
		return _dilemma_overlay
	var overlay: Control = DilemmaOverlayScript.new() as Control
	_dilemma_overlay = overlay
	add_child(overlay)
	move_child(overlay, get_child_count() - 1)
	if overlay.has_signal("closed"):
		overlay.closed.connect(_on_dilemma_overlay_closed)
	if overlay.has_signal("dilemma_card_inspected"):
		if not overlay.dilemma_card_inspected.is_connected(_on_dilemma_card_inspected):
			overlay.dilemma_card_inspected.connect(_on_dilemma_card_inspected)
	if overlay.has_method("show_dilemma"):
		overlay.call("show_dilemma", title, cards, choice_cb, subtitle)
	_hide_card_hands_for_combat()
	_elevate_combat_hud()
	return overlay


func _show_pending_dilemma_if_any() -> void:
	if not GameState.has_method("has_pending_dilemma") or not bool(GameState.has_pending_dilemma()):
		return
	var pending: Dictionary = {}
	if GameState.has_method("get_pending_dilemma"):
		pending = GameState.get_pending_dilemma() as Dictionary
	var title: String = str(pending.get("title", "The wall is collapsing!"))
	var cards: Array = pending.get("cards", []) as Array
	var subtitle: String = str(pending.get("subtitle", "Mandatory choice"))
	show_dilemma_overlay(title, cards, subtitle)
	_maybe_show_stairway_wall_dialogue(title)


func _on_night_watch_ui_requested() -> void:
	_show_pending_night_watch_if_any()


func _show_pending_night_watch_if_any() -> void:
	if not GameState.has_method("has_pending_night_watch_ui") or not bool(GameState.has_pending_night_watch_ui()):
		return
	var pending: Dictionary = {}
	if GameState.has_method("get_night_watch_ui"):
		pending = GameState.get_night_watch_ui() as Dictionary
	var title: String = str(pending.get("title", "Choose who stays on watch."))
	var cards: Array = pending.get("cards", []) as Array
	var subtitle: String = str(pending.get("subtitle", "Mandatory choice"))
	if cards.is_empty():
		return
	show_dilemma_overlay(title, cards, subtitle, Callable(self, "_on_night_watch_card_chosen"))


func _on_night_watch_card_chosen(card: Variant) -> void:
	if GameState.has_method("resolve_night_watch_ui_choice"):
		GameState.resolve_night_watch_ui_choice(card)


func _on_dilemma_card_chosen(card: Variant) -> void:
	if GameState.has_method("resolve_dilemma_choice"):
		_combat_hold_step_load = true
		var result: Dictionary = GameState.resolve_dilemma_choice(card) as Dictionary
		var combat_result: Dictionary = result.get("combat_result", {}) as Dictionary
		if not combat_result.is_empty():
			## DilemmaOverlay (z 90) au-dessus de CombatOverlay (z 80) : fermer d'abord.
			## choose_card appellera hide_dilemma ensuite (no-op si déjà fermé).
			if _dilemma_overlay != null and is_instance_valid(_dilemma_overlay):
				if _dilemma_overlay.has_method("hide_dilemma"):
					_dilemma_overlay.call("hide_dilemma")
			_show_combat_overlay(combat_result)
		else:
			_combat_hold_step_load = false
			## Choix sans combat (ex. C00021) : libérer un report armé si le dilemme est déjà fermé.
			if (
				_combat_deferred_step_load
				and not _is_dilemma_overlay_open()
				and not (
					GameState.has_method("has_pending_dilemma")
					and bool(GameState.has_pending_dilemma())
				)
			):
				_combat_deferred_step_load = false
				_load_step_scene(GameState.current_step)


func _on_dilemma_card_inspected(card: Variant) -> void:
	if card == null:
		return
	var card_id: String = str(card.id)
	if card_id != "C00020" and card_id != "C00021":
		return
	var gid: String = str(GameState.guardian_id)
	var line: String = DialogueLinesLib.stairway_dilemma_guardian_line(card_id, gid)
	if line.strip_edges() != "":
		_speak_gameplay_line(line)
		_elevate_dialogue_for_dilemma()
	var voice_path: String = DialogueLinesLib.stairway_dilemma_voice_path(card_id, gid)
	if MusicManager.has_method("play_guardian_voice"):
		MusicManager.play_guardian_voice(voice_path)


func _on_dilemma_overlay_closed() -> void:
	if MusicManager.has_method("stop_guardian_voice"):
		MusicManager.stop_guardian_voice()
	## Veilleur vampire : second choix obligatoire sur le même overlay.
	if GameState.has_method("has_pending_night_watch_ui") and bool(GameState.has_pending_night_watch_ui()):
		_show_pending_night_watch_if_any()
		return
	_dilemma_overlay = null
	_restore_dialogue_z_after_dilemma()
	if _combat_overlay == null or not is_instance_valid(_combat_overlay):
		_restore_card_hands_after_combat()
		_restore_combat_hud()
	## Si le choix a fait avancer le lieu pendant l'overlay, charger la scène maintenant.
	## Combat C00020 : attendre la fermeture de l'écran de fin de combat.
	if _dilemma_deferred_step_load:
		_dilemma_deferred_step_load = false
		## C00020 : le dilemme se ferme avant l'affichage du combat.
		if _combat_hold_step_load or _is_combat_overlay_open():
			_combat_deferred_step_load = true
		else:
			_load_step_scene(GameState.current_step)


func _on_campaign_restarted() -> void:
	_wizard_dialogue_queue.clear()
	hide_dialogue()
	_seen_guardian_id = ""
	_last_gameplay_line = ""
	_event_turn_comment_pending = false
	if character_detail != null and character_detail.has_method("close_panel"):
		character_detail.call("close_panel")
	if _dilemma_overlay != null and is_instance_valid(_dilemma_overlay):
		_dilemma_overlay.queue_free()
		_dilemma_overlay = null
	_restore_dialogue_z_after_dilemma()
	_church_end_cinematic_active = false
	if _cinematic_overlay != null and is_instance_valid(_cinematic_overlay):
		if _cinematic_overlay.has_method("is_playing_cinematic") and bool(_cinematic_overlay.call("is_playing_cinematic")):
			if _cinematic_overlay.has_method("skip_cinematic"):
				_cinematic_overlay.call("skip_cinematic")
	_combat_hold_step_load = false
	_combat_deferred_step_load = false
	_combat_origin_step = -1
	_combat_overlay_close_handled = true
	if _combat_overlay != null and is_instance_valid(_combat_overlay):
		_combat_overlay.queue_free()
		_combat_overlay = null
		_restore_card_hands_after_combat()
		_restore_combat_hud()
	elif _card_hand_vis_backup.size() > 0 or _combat_hud_z_elevated:
		_restore_card_hands_after_combat()
		_restore_combat_hud()
	_update_background_image(GameState.current_step)
	_refresh_groups_ui()
	_refresh_portraits()
	_refresh_turn_label()
	if guardian_advisor != null and guardian_advisor.has_method("refresh_from_state"):
		guardian_advisor.call("refresh_from_state")


func _ensure_guardian_advisor() -> void:
	if guardian_advisor != null and is_instance_valid(guardian_advisor):
		return
	guardian_advisor = GuardianAdvisorScript.new()
	guardian_advisor.name = "GuardianAdvisor"
	add_child(guardian_advisor)


func _ensure_cinematic_overlay() -> void:
	if _cinematic_overlay != null and is_instance_valid(_cinematic_overlay):
		move_child(_cinematic_overlay, get_child_count() - 1)
		return
	_cinematic_overlay = CinematicOverlayScript.new() as Control
	_cinematic_overlay.name = "CinematicOverlay"
	add_child(_cinematic_overlay)
	_cinematic_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(_cinematic_overlay, get_child_count() - 1)


func _try_begin_intro_cinematic() -> bool:
	_ensure_cinematic_overlay()
	var wants_intro: bool = bool(GameState.pending_intro_cinematic)
	GameState.pending_intro_cinematic = false
	if not wants_intro or _cinematic_overlay == null:
		return false
	if not _cinematic_overlay.cinematic_finished.is_connected(_on_intro_cinematic_finished):
		_cinematic_overlay.cinematic_finished.connect(_on_intro_cinematic_finished)
	var started: bool = false
	if _cinematic_overlay.has_method("play_cinematic"):
		started = bool(_cinematic_overlay.call("play_cinematic", CinematicOverlayScript.INTRO_CINEMATIC_PATH))
	if not started:
		if _cinematic_overlay.cinematic_finished.is_connected(_on_intro_cinematic_finished):
			_cinematic_overlay.cinematic_finished.disconnect(_on_intro_cinematic_finished)
		return false
	_intro_holds_location = true
	## Church is loaded under the overlay so the intro fade reveals gameplay, not a black cut.
	_load_step_scene(GameState.current_step)
	move_child(_cinematic_overlay, get_child_count() - 1)
	return true


func _on_intro_cinematic_finished(_skipped: bool) -> void:
	if not _intro_holds_location:
		return
	_intro_holds_location = false
	if _current_scene == null:
		_load_step_scene(GameState.current_step)
	_refresh_groups_ui()
	_refresh_portraits()
	_refresh_turn_label()


func _on_church_end_cinematic_requested(video_path: String) -> void:
	## Overlay already covering (intro or previous church-end play): ignore a second request.
	if _church_end_cinematic_active:
		return
	if _intro_holds_location:
		return
	_ensure_cinematic_overlay()
	if _cinematic_overlay == null:
		return
	if _cinematic_overlay.has_method("is_playing_cinematic"):
		if bool(_cinematic_overlay.call("is_playing_cinematic")):
			return
	var path: String = video_path.strip_edges()
	if path == "":
		path = CinematicOverlayScript.CHURCH_END_CINEMATIC_PATH
	if not _cinematic_overlay.cinematic_finished.is_connected(_on_church_end_cinematic_finished):
		_cinematic_overlay.cinematic_finished.connect(_on_church_end_cinematic_finished)
	var started: bool = false
	if _cinematic_overlay.has_method("play_cinematic"):
		started = bool(_cinematic_overlay.call("play_cinematic", path))
	if not started:
		if _cinematic_overlay.cinematic_finished.is_connected(_on_church_end_cinematic_finished):
			_cinematic_overlay.cinematic_finished.disconnect(_on_church_end_cinematic_finished)
		return
	_church_end_cinematic_active = true
	move_child(_cinematic_overlay, get_child_count() - 1)
	if _cinematic_overlay.has_method("is_playing_cinematic"):
		if bool(_cinematic_overlay.call("is_playing_cinematic")):
			MusicManager.pause_for_cinematic()


func _on_church_end_cinematic_finished(_skipped: bool) -> void:
	if not _church_end_cinematic_active:
		return
	_church_end_cinematic_active = false
	if _cinematic_overlay != null and is_instance_valid(_cinematic_overlay):
		if _cinematic_overlay.cinematic_finished.is_connected(_on_church_end_cinematic_finished):
			_cinematic_overlay.cinematic_finished.disconnect(_on_church_end_cinematic_finished)
	MusicManager.resume_after_cinematic()


func _refresh_turn_label() -> void:
	turn_label.text = "Turn %d" % GameState.turn


func _refresh_groups_ui() -> void:
	## Pastille peut déborder : ne pas rogner la colonne ni ses parents proches.
	group_column.clip_contents = false
	var previous: Array[Node] = []
	for child in group_column.get_children():
		previous.append(child)
	for child in previous:
		group_column.remove_child(child)
		child.queue_free()
	for i in range(GameState.player_groups.size()):
		var group: GameState.PlayerGroup = GameState.player_groups[i] as GameState.PlayerGroup
		var button := Button.new()
		button.text = group.name
		button.toggle_mode = true
		button.button_pressed = i == GameState.active_group_index
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_contents = false
		button.custom_minimum_size = Vector2(0.0, LEADER_BADGE_SIZE)
		_reserve_leader_badge_text_space(button)
		var status: String = group.get_status()
		button.set_meta("status", status)
		_apply_group_status_visual(button, status)
		_attach_leader_badge(button, group)
		var index: int = i
		button.pressed.connect(func() -> void: GameState.select_group(index))
		group_column.add_child(button)


func _reserve_leader_badge_text_space(button: Button) -> void:
	## Marge gauche pour que « Groupe X » ne passe pas sous la pastille.
	var left_pad: float = LEADER_BADGE_SIZE - LEADER_BADGE_OVERHANG + LEADER_BADGE_TEXT_GAP
	for style_name: String in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
		var base: StyleBox = button.get_theme_stylebox(style_name)
		if base == null:
			continue
		var sb: StyleBox = base.duplicate()
		sb.content_margin_left = maxf(sb.content_margin_left, left_pad)
		button.add_theme_stylebox_override(style_name, sb)


func _attach_leader_badge(button: Button, group: GameState.PlayerGroup) -> void:
	var badge := PanelContainer.new()
	badge.name = "LeaderBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(LEADER_BADGE_SIZE, LEADER_BADGE_SIZE)
	badge.clip_children = Control.CLIP_CHILDREN_AND_DRAW

	var radius: int = int(round(LEADER_BADGE_SIZE * 0.5))
	var style := StyleBoxFlat.new()
	style.bg_color = LEADER_BADGE_EMPTY_BG
	style.set_border_width_all(1)
	style.border_color = LEADER_BADGE_BORDER
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(2)
	badge.add_theme_stylebox_override("panel", style)

	var portrait_path: String = ""
	var atlas: AtlasTexture = null
	if group != null and not group.heroes.is_empty():
		var leader: GameState.Hero = group.heroes[0] as GameState.Hero
		if leader != null:
			portrait_path = leader.portrait_path
			atlas = PortraitCrop.atlas_for(portrait_path)

	badge.set_meta("leader_portrait_path", portrait_path)

	var portrait := TextureRect.new()
	portrait.name = "LeaderPortrait"
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait.texture = atlas
	badge.add_child(portrait)

	## Ancrée à gauche, centrée verticalement, léger débordement hors du bouton.
	badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	badge.offset_left = -LEADER_BADGE_OVERHANG
	badge.offset_right = LEADER_BADGE_SIZE - LEADER_BADGE_OVERHANG
	badge.offset_top = -LEADER_BADGE_SIZE * 0.5
	badge.offset_bottom = LEADER_BADGE_SIZE * 0.5
	button.add_child(badge)


func _apply_group_status_visual(button: Button, status: String) -> void:
	button.icon = null
	button.expand_icon = false
	if status == GameState.PlayerGroup.STATUS_IDLE:
		# rest.png web n'est pas un Zzz : Label texte à la place.
		var zzz := Label.new()
		zzz.name = "StatusZzz"
		zzz.text = "Zzz"
		zzz.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zzz.add_theme_font_size_override("font_size", 12)
		zzz.add_theme_color_override("font_color", Color(0.9, 0.9, 0.92))
		zzz.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		zzz.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		zzz.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		zzz.offset_left = -36.0
		zzz.offset_right = -4.0
		button.add_child(zzz)
		return
	var path: String = GROUP_STATUS_ICON_MOVING
	if status == GameState.PlayerGroup.STATUS_COMBAT:
		path = GROUP_STATUS_ICON_COMBAT
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return
	button.icon = texture
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_theme_constant_override("icon_max_width", GROUP_STATUS_ICON_SIZE)


func _disable_portrait_clip_ancestors() -> void:
	## Triangle bonus au-dessus des portraits : ne pas rogner overflow négatif en y.
	for path in [
		"%PortraitRow",
		"%PortraitLine",
		"RootMargin/RootVBox/BottomHBox/BottomCenter",
		"RootMargin/RootVBox/BottomHBox",
	]:
		var node: Control = get_node_or_null(path) as Control
		if node != null:
			node.clip_contents = false
	if portrait_row != null:
		for child in portrait_row.get_children():
			if child is Control:
				(child as Control).clip_contents = false


func _refresh_portraits() -> void:
	# La rangée du bas affiche toujours le groupe actif (plus de mode création tiroir).
	var group: GameState.PlayerGroup = GameState.get_active_group()
	var heroes: Array[GameState.Hero] = []
	if group != null:
		heroes = group.heroes
	var drawer_open: bool = false
	if group_drawer != null and group_drawer.has_method("is_open"):
		drawer_open = bool(group_drawer.call("is_open"))
	_disable_portrait_clip_ancestors()
	for i in range(portrait_row.get_child_count()):
		var slot: Node = portrait_row.get_child(i)
		if not slot.has_method("set_hero"):
			continue
		if slot.has_method("set_creation_mode"):
			slot.call("set_creation_mode", false)
		if slot.has_method("set_slot_index"):
			slot.call("set_slot_index", i)
		elif "slot_index" in slot:
			slot.set("slot_index", i)
		if i < heroes.size():
			slot.call("set_hero", heroes[i])
		else:
			slot.call("clear")
		## Cases vides : alpha 0 (tiroir fermé) / 0.2 (ouvert) ; occupées : 1.0.
		if slot.has_method("set_drawer_open"):
			slot.call("set_drawer_open", drawer_open)
		if slot.has_method("refresh_bonus_triangle"):
			slot.call("refresh_bonus_triangle")
	_refresh_active_group_food_box(group)


func _refresh_active_group_food_box(group: GameState.PlayerGroup) -> void:
	## Encart nourriture à droite des 5 portraits du groupe actif (hors PortraitRow).
	var line: Control = get_node_or_null("%PortraitLine") as Control
	if line == null:
		return
	var food_box: VBoxContainer = GroupFoodDisplay.ensure_food_box(line, "ActiveGroupFoodBox")
	food_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	## Garder l'encart juste après PortraitRow (pas dans les 5 slots).
	var desired_index: int = portrait_row.get_index() + 1
	if food_box.get_index() != desired_index:
		line.move_child(food_box, desired_index)
	GroupFoodDisplay.update_food_box(food_box, group)


func _update_background_image(step: GameState.Step) -> void:
	if background_image == null:
		return
	if not STEP_BACKGROUNDS.has(step):
		background_image.texture = null
		return
	var path: String = STEP_BACKGROUNDS[step]
	if not ResourceLoader.exists(path):
		background_image.texture = null
		return
	var texture: Texture2D = load(path) as Texture2D
	background_image.texture = texture


func _load_step_scene(step: GameState.Step) -> void:
	## Fond et scène de lieu basculent ensemble (combat / dilemme : au chargement réel).
	_update_background_image(step)
	if _current_scene != null:
		_current_scene.queue_free()
		_current_scene = null
	if not STEP_SCENES.has(step):
		return
	var packed: PackedScene = load(STEP_SCENES[step]) as PackedScene
	if packed == null:
		return
	_current_scene = packed.instantiate()
	step_host.add_child(_current_scene)
	if _current_scene is Control:
		(_current_scene as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_queue_location_dialogue()


func _queue_location_dialogue() -> void:
	## Démarrage / entrée de lieu : pas de réplique générique.
	_location_dialogue_pending = false
	_event_turn_comment_pending = false


func _show_location_dialogue() -> void:
	_location_dialogue_pending = false


func _maybe_show_guardian_chosen() -> void:
	var gid: String = GuardianBonusesLib.normalize(str(GameState.guardian_id))
	if _seen_guardian_id == "" and gid != "":
		_seen_guardian_id = gid
		_event_turn_comment_pending = true
		if _cmdline_has_test_bulle():
			return
		var welcome: String = DialogueLinesLib.guardian_welcome(gid)
		if welcome.strip_edges() != "":
			_speak_gameplay_line(welcome)
		_play_guardian_welcome_voice(gid)
		return
	_seen_guardian_id = gid


func _maybe_show_stairway_wall_dialogue(title: String) -> void:
	if _cmdline_has_test_bulle():
		return
	if title.strip_edges() != "The wall is collapsing!":
		return
	var line: String = DialogueLinesLib.skeleton_wall_line(str(GameState.guardian_id))
	if line.strip_edges() == "":
		return
	if _last_gameplay_line == line and dialogue_bubble != null and dialogue_bubble.has_method("is_active"):
		if bool(dialogue_bubble.call("is_active")):
			_elevate_dialogue_for_dilemma()
			_play_skeleton_wall_voice()
			return
	_speak_gameplay_line(line)
	_elevate_dialogue_for_dilemma()
	_play_skeleton_wall_voice()


func _play_skeleton_wall_voice() -> void:
	var voice_path: String = DialogueLinesLib.skeleton_wall_voice_path(str(GameState.guardian_id))
	if voice_path.strip_edges() == "":
		_stop_guardian_voice()
		return
	if MusicManager.has_method("play_guardian_voice"):
		MusicManager.play_guardian_voice(voice_path)


func _elevate_dialogue_for_dilemma() -> void:
	if dialogue_bubble == null or _dialogue_z_elevated_for_dilemma:
		return
	_saved_dialogue_z = dialogue_bubble.z_index
	dialogue_bubble.z_index = DilemmaOverlayScript.Z_OVERLAY + 1
	move_child(dialogue_bubble, get_child_count() - 1)
	_dialogue_z_elevated_for_dilemma = true


func _restore_dialogue_z_after_dilemma() -> void:
	if not _dialogue_z_elevated_for_dilemma:
		return
	if dialogue_bubble != null:
		dialogue_bubble.z_index = _saved_dialogue_z
	_dialogue_z_elevated_for_dilemma = false


func _maybe_show_turn_dialogue() -> void:
	if _cmdline_has_test_bulle():
		return
	if _location_dialogue_pending:
		return
	if _is_combat_overlay_open() or _is_dilemma_overlay_open():
		return
	## Commentaire de tour / endurance basse retiré.
	_event_turn_comment_pending = false


func _on_water_chamber_wizard_arrived() -> void:
	_refresh_portraits()
	if guardian_advisor != null and guardian_advisor.has_method("refresh_from_state"):
		guardian_advisor.call("refresh_from_state")
	_wizard_dialogue_queue = DialogueLinesLib.water_chamber_wizard_lines()
	_show_next_wizard_dialogue_line()


func _on_stairway_monk_dialogue_requested(effect_id: String) -> void:
	var lines: Array = DialogueLinesLib.stairway_monk_dialogue_lines(effect_id)
	if lines.is_empty():
		return
	_refresh_portraits()
	_stop_guardian_voice()
	_wizard_dialogue_queue = lines
	_show_next_wizard_dialogue_line()


func _show_next_wizard_dialogue_line() -> void:
	if _wizard_dialogue_queue.is_empty():
		return
	var entry: Variant = _wizard_dialogue_queue.pop_front()
	if typeof(entry) != TYPE_DICTIONARY:
		_show_next_wizard_dialogue_line()
		return
	var line: Dictionary = entry as Dictionary
	var speaker_key: String = str(line.get("speaker", ""))
	var text: String = str(line.get("text", "")).strip_edges()
	if text == "":
		_show_next_wizard_dialogue_line()
		return
	var speaker_name: String = _wizard_line_speaker_name(speaker_key)
	var slot: int = _wizard_line_speaker_slot(speaker_key)
	var voice_path: String = str(line.get("voice", "")).strip_edges()
	var pause_ms: int = int(line.get("pause_ms", 0))
	_stop_guardian_voice()
	var duration_sec: float = -1.0
	if voice_path != "":
		if MusicManager.has_method("play_guardian_voice"):
			MusicManager.play_guardian_voice(voice_path)
		duration_sec = _queued_dialogue_hide_seconds(text, pause_ms)
	show_dialogue(slot, speaker_name, text, duration_sec)
	_last_gameplay_line = text
	if dialogue_bubble != null and dialogue_bubble.has_method("is_active"):
		if not dialogue_bubble.visibility_changed.is_connected(_on_wizard_dialogue_visibility_changed):
			dialogue_bubble.visibility_changed.connect(_on_wizard_dialogue_visibility_changed)


func _queued_dialogue_hide_seconds(text: String, pause_ms: int) -> float:
	## Voix effectivement jouée : garder la bulle jusqu'à fin audio + pause.
	## Headless / échec de lecture : durée texte (timer de secours).
	var text_sec: float = 3.0
	if dialogue_bubble != null and dialogue_bubble.has_method("auto_hide_seconds_for"):
		text_sec = float(dialogue_bubble.call("auto_hide_seconds_for", text))
	var playing: bool = false
	if MusicManager.has_method("is_guardian_voice_playing"):
		playing = bool(MusicManager.call("is_guardian_voice_playing"))
	if not playing:
		return -1.0
	var voice_sec: float = 0.0
	if MusicManager.has_method("get_guardian_voice_length"):
		voice_sec = float(MusicManager.call("get_guardian_voice_length"))
	if voice_sec <= 0.0:
		return -1.0
	return maxf(text_sec, voice_sec + float(pause_ms) / 1000.0)


func _on_wizard_dialogue_visibility_changed() -> void:
	if dialogue_bubble != null and dialogue_bubble.visible:
		return
	if _wizard_dialogue_queue.is_empty():
		_stop_guardian_voice()
		if dialogue_bubble != null and dialogue_bubble.visibility_changed.is_connected(_on_wizard_dialogue_visibility_changed):
			dialogue_bubble.visibility_changed.disconnect(_on_wizard_dialogue_visibility_changed)
		return
	call_deferred("_show_next_wizard_dialogue_line")


func _wizard_line_speaker_name(speaker_key: String) -> String:
	match speaker_key:
		"Wizard", "wizard", "magicien", "sorcier":
			return DialogueLinesLib.WIZARD_SPEAKER
		"doublure":
			return GameState.DOUBLURE_HERO_NAME
		"monk", "pretre":
			return GameState.MONK_HERO_NAME
		"vampire", "player_group":
			var group: GameState.PlayerGroup = GameState.get_active_group()
			if group != null:
				for hero_entry in group.heroes:
					var hero: GameState.Hero = hero_entry as GameState.Hero
					if hero != null and str(hero.id) == GameState.TEMP_PLAYER_HERO_ID:
						return hero.name
			return "Player Group"
		_:
			return speaker_key


func _wizard_line_speaker_slot(speaker_key: String) -> int:
	var want_id: String = ""
	match speaker_key:
		"Wizard", "wizard", "magicien", "sorcier":
			return -1
		"doublure":
			want_id = GameState.DOUBLURE_HERO_ID
		"monk", "pretre":
			want_id = GameState.MONK_HERO_ID
		"vampire", "player_group":
			want_id = GameState.TEMP_PLAYER_HERO_ID
		_:
			return 0
	var group: GameState.PlayerGroup = GameState.get_active_group()
	if group == null:
		return 0
	for i in range(group.heroes.size()):
		var hero: GameState.Hero = group.heroes[i] as GameState.Hero
		if hero != null and str(hero.id) == want_id:
			return i
	return 0


func _wire_dialogue_skip_voice() -> void:
	if dialogue_bubble == null:
		return
	var skip: Button = dialogue_bubble.find_child("SkipButton", true, false) as Button
	if skip == null:
		return
	if not skip.pressed.is_connected(_on_dialogue_skip_pressed):
		skip.pressed.connect(_on_dialogue_skip_pressed)


func _on_dialogue_skip_pressed() -> void:
	## Dilemme Escalier : la voix C00020/C00021 s'arrête à la fermeture de l'overlay.
	if _is_dilemma_overlay_open():
		return
	_stop_guardian_voice()


func _play_guardian_welcome_voice(gid: String) -> void:
	var voice_path: String = DialogueLinesLib.guardian_welcome_voice_path(gid)
	if voice_path.strip_edges() == "":
		_stop_guardian_voice()
		return
	if MusicManager.has_method("play_guardian_voice"):
		MusicManager.play_guardian_voice(voice_path)


func _stop_guardian_voice() -> void:
	if MusicManager.has_method("stop_guardian_voice"):
		MusicManager.stop_guardian_voice()


func _speak_gameplay_line(text: String) -> void:
	var cleaned: String = text.strip_edges()
	if cleaned == "":
		return
	var gid: String = GuardianBonusesLib.normalize(str(GameState.guardian_id))
	if gid != "":
		show_guardian_dialogue(cleaned)
	else:
		var speaker_name: String = ""
		var group: GameState.PlayerGroup = GameState.get_active_group()
		if group != null and not group.heroes.is_empty():
			var hero: GameState.Hero = group.heroes[0] as GameState.Hero
			if hero != null:
				speaker_name = hero.name
		show_dialogue(0, speaker_name, cleaned)
	_last_gameplay_line = cleaned


func _is_combat_overlay_open() -> bool:
	return _combat_overlay != null and is_instance_valid(_combat_overlay)
