extends Control

## Fiche détail carte — animation 2 temps + panneau Système doré translucide.

const SystemFrameScript := preload("res://scripts/ui/system_frame.gd")
const CardFaceScript := preload("res://scripts/ui/card_face.gd")
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")
const CardDetailUiBuilder := preload("res://scripts/ui/card_detail/card_detail_ui_builder.gd")
const CardDetailContentHelpers := preload("res://scripts/ui/card_detail/card_detail_content_helpers.gd")

const COLOR_BG := Color(0.055, 0.045, 0.035, 0.72) ## fumé translucide
const COLOR_BORDER := Color(0.973, 0.847, 0.471, 0.55) ## #f8d878 soft
const COLOR_TEXT := Color(0.945, 0.910, 0.835, 1) ## ivoire chaud
const COLOR_GOLD := Color(0.973, 0.847, 0.471, 1) ## #f8d878
const COLOR_GOLD_DIM := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1)
const COLOR_OK := Color(0.361, 0.729, 0.494, 1)
const COLOR_WARN := Color(0.878, 0.478, 0.165, 1)
const COLOR_BONUS_ORANGE := Color(0.90, 0.55, 0.18, 1)
const COLOR_GUARDIAN_PENALTY := Color(0.941176, 0.376471, 0.376471, 1) ## #F06060
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const BADGE_GROUP_PATH := "res://assets/cards/badge_action_green.png"
const STAMINA_ICON_PATH := "res://assets/icons/stats/endurance.png"
const STAMINA_ICON_SIZE := 18.0
const BADGE_BONUS_PATH := "res://assets/cards/badge_bonus_orange.png"
const TARGET_SLOT_SIZE := 56.0 ## cible ~60 ; 56 pour tenir avec × + ActionButton
const TARGET_SLOT_COUNT := 5
const ACTION_BTN_SIZE := Vector2(190.0, 48.0) ## cible ~200×50 ; légèrement réduit anti-débord

const TIME1_SEC := 0.28
const TIME2_SEC := 0.26
const RETURN_SHEET_SEC := 0.12
const RETURN_CARD_SEC := 0.22
const CARD_GAP := 28.0 ## écart CardPreview ↔ SheetPanel (~24–30)
const CLOSE_BTN_SIZE := 30.0
const NAV_BTN_SIZE := 44.0
const NAV_GAP := 14.0
const MIN_PORTRAIT_GAP := 116.0 ## bande libre sous la fiche (> 115 px)
## Ratio débord haut TextureRect : inset doré 71 / hauteur intérieure 698 (frame_ethere_2).
const SYSTEM_FRAME_OVERHANG_Y_RATIO := 71.0 / 698.0 ## ≈ 0.10172
## Haut visible (alpha > 10, y = 36) vs ligne dorée (y = 71) → 35 / 698 ; clearance titre.
const SYSTEM_FRAME_VISIBLE_TOP_FRAC := 35.0 / 698.0 ## ≈ 0.05014

signal open_changed(is_open: bool)
signal card_navigated(card: CardData)
## Émis après sélection OK d'une action verte (avant fermeture) pour animer vers le slot.
signal pending_action_selected(card: CardData, source_rect: Rect2)
## Mode choix obligatoire (dilemme / surprise) : « Choisir » confirme, × revient à l'éventail.
signal choice_confirmed(card: CardData)
signal return_started

var _open: bool = false
var _built: bool = false
var _card: CardData = null
var _open_tween: Tween = null
var _card_in_place: bool = false
var _desc_shown: bool = false
var _source_rect: Rect2 = Rect2()
var _source_rotation: float = 0.0
var _target_card_rect: Rect2 = Rect2()
var _target_sheet_rect: Rect2 = Rect2()
var _animating: bool = false
var _returning: bool = false
var _hand: Node = null
var _nav_glyph_prev: String = "←"
var _nav_glyph_next: String = "→"

var _dim: ColorRect
var _card_preview: Control
var _sheet: Control
var _sheet_body: PanelContainer
var _system_frame: Control
var _close_btn: Button
var _prev_btn: Button
var _next_btn: Button
var _image_frame: PanelContainer
var _card_face: Control
var _detail_area: VBoxContainer
var _header_line: VBoxContainer
var _badge_row: HBoxContainer
var _name_label: Label
var _type_badge_icon: TextureRect
var _type_badge: Label
var _guardian_header: VBoxContainer
var _guardian_prompt: Label
var _guardian_name_label: Label
var _guardian_bonus_label: Control
var _header_rule: Control
var _effect_chips: HBoxContainer
var _chips_rule: Control
var _description_label: Label
var _stamina_cost_row: HBoxContainer
var _stamina_cost_icon: TextureRect
var _stamina_cost_label: Label
var _desc_rule: Control
var _cost_row: HBoxContainer
var _cost_label: Label
var _status_label: Label
var _feedback_label: Label
var _action_spacer: Control
var _bottom_bar: HBoxContainer
var _target_row: HBoxContainer
var _target_slots: Array[Control] = []
var _action_button: Button
var _sheet_style: StyleBoxFlat
var _selected_targets: Array[int] = []
var _choice_mode: bool = false


func _ready() -> void:
	name = "CardDetailPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 30
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_ui()
	if GameState.has_signal("turn_ended"):
		GameState.turn_ended.connect(_on_state_refresh)
	if GameState.has_signal("groups_changed"):
		GameState.groups_changed.connect(_on_state_refresh)
	if GameState.has_signal("active_group_changed"):
		GameState.active_group_changed.connect(_on_active_group_changed)
	if GameState.has_signal("cards_state_changed"):
		GameState.cards_state_changed.connect(_on_state_refresh)
	if GameState.has_signal("campaign_restarted"):
		GameState.campaign_restarted.connect(close_panel)
	get_viewport().size_changed.connect(_relayout)


func open_card(card: CardData, from_rect: Rect2 = Rect2(), from_rotation: float = 0.0) -> void:
	if card == null:
		return
	_ensure_ui()
	_kill_tweens()
	_returning = false
	_card = card
	_open = true
	_card_in_place = false
	_desc_shown = false
	_animating = true
	_source_rect = from_rect
	_source_rotation = from_rotation
	visible = true
	_feedback_label.text = ""
	_sync_ephemeral_labels()
	_reset_target_selection()
	_refresh_content()
	_relayout()
	_play_open_animation()
	open_changed.emit(true)


func _sheet_inner_width(sheet_w: float) -> float:
	return CardDetailContentHelpers.sheet_inner_width(sheet_w, _sheet_style)


func _label_wrapped_height(lab: Label, wrap_w: float) -> float:
	return CardDetailContentHelpers.label_wrapped_height(lab, wrap_w)


func _stylebox_margins(style: StyleBox) -> Vector4:
	return CardDetailContentHelpers.stylebox_margins(style)


func _measure_visible_height(node: Node, width: float) -> float:
	return CardDetailContentHelpers.measure_visible_height(node, width)


func _fitted_sheet_height(sheet_w: float, max_h: float) -> float:
	return CardDetailContentHelpers.fitted_sheet_height(
		_sheet, _sheet_style, sheet_w, max_h, _sync_ephemeral_labels
	)


func _force_autowrap_measure_width(node: Node, width: float) -> void:
	CardDetailContentHelpers.force_autowrap_measure_width(node, width)


func _sync_ephemeral_labels() -> void:
	if _status_label != null:
		_status_label.visible = _status_label.text.strip_edges() != ""
	if _feedback_label != null:
		_feedback_label.visible = _feedback_label.text.strip_edges() != ""


func bind_hand(hand: Node) -> void:
	_hand = hand


func set_choice_mode(enabled: bool) -> void:
	_choice_mode = enabled
	if _close_btn != null:
		_close_btn.visible = true


func is_choice_mode() -> bool:
	return _choice_mode


func set_source(rect: Rect2, rotation_deg: float) -> void:
	_source_rect = rect
	_source_rotation = rotation_deg


func close_panel() -> void:
	## Fermeture immédiate (changement d'écran, tests, interruption).
	var was_open_or_returning: bool = _open or _returning
	_kill_tweens()
	_animating = false
	_returning = false
	_card_in_place = false
	_desc_shown = false
	_open = false
	_card = null
	visible = false
	_hide_nav_buttons()
	if _card_preview != null:
		_card_preview.visible = false
		_card_preview.modulate = Color(1, 1, 1, 1)
		_card_preview.rotation_degrees = 0.0
		_card_preview.scale = Vector2.ONE
	if _sheet != null:
		_sheet.visible = false
		_sheet.scale = Vector2.ONE
		_sheet.modulate = Color(1, 1, 1, 1)
	if _system_frame != null and _system_frame.has_method("stop_fx"):
		_system_frame.call("stop_fx")
	if _dim != null:
		_dim.color = Color(0, 0, 0, 0)
	if was_open_or_returning:
		open_changed.emit(false)


func close_with_return() -> void:
	## Fermeture joueur (×, Échap, clic extérieur) : retour animé vers la pile.
	if not _open:
		return
	if _returning:
		return
	_ensure_ui()
	_kill_tweens()
	_animating = false
	_returning = true
	return_started.emit()
	_play_return_animation()


func is_open() -> bool:
	return _open


func is_returning() -> bool:
	return _returning


func is_animating() -> bool:
	return _animating


func is_card_in_place() -> bool:
	return _open and _card_in_place and not _returning


func is_description_visible() -> bool:
	if not _open or _returning or _sheet == null:
		return false
	if not _sheet.visible:
		return false
	return _sheet.modulate.a > 0.9


func finish_open_animation_for_test() -> void:
	if not _open or _returning:
		return
	_kill_tweens()
	_snap_open_final()


func finish_return_animation_for_test() -> void:
	if not _returning:
		return
	_kill_tweens()
	_finish_return()


func switch_open_card(card: CardData) -> void:
	if card == null or not _open or _returning or not _desc_shown:
		return
	_card = card
	if _feedback_label != null:
		_feedback_label.text = ""
	_sync_ephemeral_labels()
	_reset_target_selection()
	_refresh_content()
	_relayout()
	if _header_rule != null:
		_header_rule.queue_redraw()
	card_navigated.emit(_card)


func current_card() -> CardData:
	return _card


func _on_state_refresh(_a: Variant = null) -> void:
	if not _open:
		return
	_refresh_content()
	_relayout()


## Si le deck du lieu a changé (ex. C00026 après B00012), reprendre l'objet carte à jour.

func _sync_open_card_from_location_deck() -> void:
	if _choice_mode or _card == null:
		return
	if not LocationDecksScript.has_defined_hand(GameState.current_step):
		return
	var live: CardData = _live_location_card(str(_card.id))
	if live != null:
		_card = live


func _live_location_card(card_id: String) -> CardData:
	if card_id == "":
		return null
	for entry in LocationDecksScript.build_hand(GameState.current_step):
		if entry != null and str(entry.id) == card_id:
			return entry as CardData
	return null


func _on_active_group_changed(_index: int) -> void:
	if _open:
		_reset_target_selection()
	_on_state_refresh()


func _kill_tweens() -> void:
	if _open_tween != null and is_instance_valid(_open_tween):
		_open_tween.kill()
	_open_tween = null


func _play_open_animation() -> void:
	if _card_preview == null or _sheet == null:
		return
	_kill_tweens()

	## Temps 1 — carte avance ; description invisible.
	_hide_nav_buttons()
	_sheet.visible = false
	_sheet.modulate = Color(1, 1, 1, 0)
	_sheet.scale = Vector2(0.94, 0.94)
	_desc_shown = false
	_card_in_place = false

	var start_rect: Rect2 = _source_rect
	if start_rect.size.x < 8.0 or start_rect.size.y < 8.0:
		start_rect = _target_card_rect
		start_rect.position += Vector2(0, 40)
		start_rect.size *= 0.55

	var local_pos: Vector2 = _global_to_local_pos(start_rect.position)
	_card_preview.visible = true
	_card_preview.position = local_pos
	_card_preview.size = start_rect.size
	_card_preview.pivot_offset = start_rect.size * 0.5
	_card_preview.rotation_degrees = _source_rotation
	_card_preview.modulate = Color(1, 1, 1, 1)
	_card_preview.scale = Vector2.ONE
	_layout_card_face_in_frame()

	_dim.color = Color(0, 0, 0, 0)

	var target_pos: Vector2 = _target_card_rect.position
	var target_size: Vector2 = _target_card_rect.size

	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_card_preview, "position", target_pos, TIME1_SEC)
	_open_tween.tween_property(_card_preview, "size", target_size, TIME1_SEC)
	_open_tween.tween_property(_card_preview, "rotation_degrees", 0.0, TIME1_SEC)
	## DimBackdrop reste transparent (pas de voile sombre).
	if _dim != null:
		_dim.color = Color(0, 0, 0, 0)
	## pivot suit la taille pendant le tween — mis à jour en callback périodique via finished chain
	_open_tween.chain().tween_callback(_on_time1_finished)


func _on_time1_finished() -> void:
	if not _open or _returning:
		return
	_card_in_place = true
	if _card_preview != null:
		_card_preview.position = _target_card_rect.position
		_card_preview.size = _target_card_rect.size
		_card_preview.pivot_offset = _target_card_rect.size * 0.5
		_card_preview.rotation_degrees = 0.0
		_layout_card_face_in_frame()
	_play_time2_animation()


func _play_time2_animation() -> void:
	if _sheet == null or not _open or _returning:
		return
	_relayout()
	_apply_sheet_rect(_target_sheet_rect)
	_sheet.visible = true
	_sheet.modulate = Color(1, 1, 1, 0)
	_sheet.scale = Vector2(0.94, 0.94)
	_sheet.pivot_offset = Vector2(0.0, _sheet.size.y * 0.5)

	if _system_frame != null:
		if _system_frame.has_method("start_fx"):
			_system_frame.call("start_fx")
		if _system_frame.has_method("pulse_once"):
			_system_frame.call("pulse_once", 0.5)

	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_sheet, "modulate:a", 1.0, TIME2_SEC)
	_open_tween.tween_property(_sheet, "scale", Vector2.ONE, TIME2_SEC)
	_open_tween.chain().tween_callback(_on_time2_finished)


func _on_time2_finished() -> void:
	if not _open or _returning:
		return
	_desc_shown = true
	_animating = false
	if _sheet != null:
		_sheet.modulate = Color(1, 1, 1, 1)
		_sheet.scale = Vector2.ONE
		_sheet.pivot_offset = _sheet.size * 0.5
	_place_nav_buttons()
	_update_nav_visibility()


func _snap_open_final() -> void:
	_animating = false
	_card_in_place = true
	_desc_shown = true
	if _dim != null:
		_dim.color = Color(0, 0, 0, 0)
	if _card_preview != null:
		_card_preview.visible = true
		_card_preview.position = _target_card_rect.position
		_card_preview.size = _target_card_rect.size
		_card_preview.pivot_offset = _target_card_rect.size * 0.5
		_card_preview.rotation_degrees = 0.0
		_card_preview.modulate = Color(1, 1, 1, 1)
		_card_preview.scale = Vector2.ONE
		_layout_card_face_in_frame()
	if _sheet != null:
		_apply_sheet_rect(_target_sheet_rect)
		_sheet.visible = true
		_sheet.modulate = Color(1, 1, 1, 1)
		_sheet.scale = Vector2.ONE
		_sheet.pivot_offset = _sheet.size * 0.5
	_relayout()
	call_deferred("_relayout")
	if _system_frame != null and _system_frame.has_method("start_fx"):
		_system_frame.call("start_fx")
	_place_nav_buttons()
	_update_nav_visibility()


func _play_return_animation() -> void:
	_hide_nav_buttons()
	if _dim != null:
		_dim.color = Color(0, 0, 0, 0)
	if _system_frame != null and _system_frame.has_method("stop_fx"):
		_system_frame.call("stop_fx")

	## Étape 1 — SheetPanel fondu + légère rétraction.
	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if _sheet != null and _sheet.visible:
		_sheet.pivot_offset = _sheet.size * 0.5
		_open_tween.tween_property(_sheet, "modulate:a", 0.0, RETURN_SHEET_SEC)
		_open_tween.tween_property(_sheet, "scale", Vector2(0.94, 0.94), RETURN_SHEET_SEC)
	else:
		_open_tween.tween_interval(0.01)
	_open_tween.chain().tween_callback(_on_return_sheet_finished)


func _on_return_sheet_finished() -> void:
	if not _returning:
		return
	if _sheet != null:
		_sheet.visible = false
		_sheet.modulate = Color(1, 1, 1, 0)
		_sheet.scale = Vector2.ONE
	_play_return_card_slide()


func _play_return_card_slide() -> void:
	if not _returning:
		return
	if _card_preview == null or not _card_preview.visible:
		_finish_return()
		return

	var end_rect: Rect2 = _source_rect
	var end_rot: float = _source_rotation
	## Cible = slot de repos oblique dans l'éventail (pas la pose survolée droite).
	if (
		_hand != null
		and is_instance_valid(_hand)
		and _card != null
		and _hand.has_method("get_rest_rect_for")
		and _hand.has_method("get_rest_rotation_for")
	):
		var rest_rect: Rect2 = _hand.call("get_rest_rect_for", _card) as Rect2
		if rest_rect.size.x >= 8.0 and rest_rect.size.y >= 8.0:
			end_rect = rest_rect
			end_rot = float(_hand.call("get_rest_rotation_for", _card))
	if end_rect.size.x < 8.0 or end_rect.size.y < 8.0:
		end_rect = Rect2(
			_card_preview.get_global_rect().position + Vector2(0, 40),
			_card_preview.size * 0.55
		)
		end_rot = 0.0

	var local_pos: Vector2 = _global_to_local_pos(end_rect.position)
	_card_preview.pivot_offset = _card_preview.size * 0.5

	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_open_tween.tween_property(_card_preview, "position", local_pos, RETURN_CARD_SEC)
	_open_tween.tween_property(_card_preview, "size", end_rect.size, RETURN_CARD_SEC)
	_open_tween.tween_property(_card_preview, "rotation_degrees", end_rot, RETURN_CARD_SEC)
	_open_tween.chain().tween_callback(_finish_return)


func _finish_return() -> void:
	if not _returning:
		return
	_returning = false
	_animating = false
	_card_in_place = false
	_desc_shown = false
	_open = false
	_card = null
	visible = false
	_hide_nav_buttons()
	if _card_preview != null:
		_card_preview.visible = false
		_card_preview.modulate = Color(1, 1, 1, 1)
		_card_preview.rotation_degrees = 0.0
		_card_preview.scale = Vector2.ONE
	if _sheet != null:
		_sheet.visible = false
		_sheet.scale = Vector2.ONE
		_sheet.modulate = Color(1, 1, 1, 1)
	if _dim != null:
		_dim.color = Color(0, 0, 0, 0)
	open_changed.emit(false)


func _global_to_local_pos(global_pos: Vector2) -> Vector2:
	return global_pos - global_position


func _input(event: InputEvent) -> void:
	if not _open or _returning:
		return
	## Dilemme : Escape / clic voile restent gérés par DilemmaOverlay.
	if _choice_mode:
		return
	if event.is_action_pressed("ui_cancel"):
		close_with_return()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ESCAPE:
				close_with_return()
				get_viewport().set_input_as_handled()
				return
			if _desc_shown and (key.keycode == KEY_LEFT or key.keycode == KEY_RIGHT):
				_navigate(-1 if key.keycode == KEY_LEFT else 1)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var pos: Vector2 = mb.global_position
			if _sheet != null and _sheet.visible and _sheet.get_global_rect().has_point(pos):
				return
			if _card_preview != null and _card_preview.visible and _card_preview.get_global_rect().has_point(pos):
				return
			if _prev_btn != null and _prev_btn.visible and _prev_btn.get_global_rect().has_point(pos):
				return
			if _next_btn != null and _next_btn.visible and _next_btn.get_global_rect().has_point(pos):
				return
			close_with_return()
			get_viewport().set_input_as_handled()


func _ensure_ui() -> void:
	if _built:
		return
	_built = true
	var built: Dictionary = CardDetailUiBuilder.build(self, {
		"face_resized": _layout_card_face_in_frame,
		"close_pressed": close_with_return,
		"header_rule_draw": _on_header_rule_draw,
		"chips_rule_draw": _on_chips_rule_draw,
		"desc_rule_draw": _on_desc_rule_draw,
		"target_slot_gui_input": _on_target_slot_gui_input,
		"action_pressed": _on_action_pressed,
		"prev_pressed": _on_prev_pressed,
		"next_pressed": _on_next_pressed,
	})
	_dim = built["dim"] as ColorRect
	_card_preview = built["card_preview"] as Control
	_sheet = built["sheet"] as Control
	_sheet_body = built["sheet_body"] as PanelContainer
	_system_frame = built["system_frame"] as Control
	_close_btn = built["close_btn"] as Button
	_prev_btn = built["prev_btn"] as Button
	_next_btn = built["next_btn"] as Button
	_image_frame = built["image_frame"] as PanelContainer
	_card_face = built["card_face"] as Control
	_detail_area = built["detail_area"] as VBoxContainer
	_header_line = built["header_line"] as VBoxContainer
	_badge_row = built["badge_row"] as HBoxContainer
	_name_label = built["name_label"] as Label
	_type_badge_icon = built["type_badge_icon"] as TextureRect
	_type_badge = built["type_badge"] as Label
	_guardian_header = built["guardian_header"] as VBoxContainer
	_guardian_prompt = built["guardian_prompt"] as Label
	_guardian_name_label = built["guardian_name_label"] as Label
	_header_rule = built["header_rule"] as Control
	_effect_chips = built["effect_chips"] as HBoxContainer
	_chips_rule = built["chips_rule"] as Control
	_description_label = built["description_label"] as Label
	_stamina_cost_row = built["stamina_cost_row"] as HBoxContainer
	_stamina_cost_icon = built["stamina_cost_icon"] as TextureRect
	_stamina_cost_label = built["stamina_cost_label"] as Label
	_desc_rule = built["desc_rule"] as Control
	_cost_row = built["cost_row"] as HBoxContainer
	_cost_label = built["cost_label"] as Label
	_status_label = built["status_label"] as Label
	_feedback_label = built["feedback_label"] as Label
	_action_spacer = built["action_spacer"] as Control
	_bottom_bar = built["bottom_bar"] as HBoxContainer
	_target_row = built["target_row"] as HBoxContainer
	_target_slots.clear()
	var slots: Array = built["target_slots"] as Array
	for slot_v in slots:
		_target_slots.append(slot_v as Control)
	_action_button = built["action_button"] as Button
	_sheet_style = built["sheet_style"] as StyleBoxFlat
	_nav_glyph_prev = str(built["nav_glyph_prev"])
	_nav_glyph_next = str(built["nav_glyph_next"])

func _resolve_nav_glyphs() -> void:
	var glyphs: PackedStringArray = CardDetailUiBuilder.resolve_nav_glyphs()
	_nav_glyph_prev = glyphs[0]
	_nav_glyph_next = glyphs[1]

func _style_close_button(btn: Button) -> void:
	CardDetailUiBuilder.style_close_button(btn)

func _style_nav_button(btn: Button) -> void:
	CardDetailUiBuilder.style_nav_button(btn)

func _style_action_button(btn: Button) -> void:
	CardDetailUiBuilder.style_action_button(btn)

func _on_header_rule_draw() -> void:
	_draw_gold_rule(_header_rule, true)


func _on_chips_rule_draw() -> void:
	_draw_gold_rule(_chips_rule, false)


func _on_desc_rule_draw() -> void:
	_draw_gold_rule(_desc_rule, false)


func _draw_gold_rule(rule: Control, with_diamond: bool) -> void:
	CardDetailUiBuilder.draw_gold_rule(rule, with_diamond)

func _layout_card_face_in_frame() -> void:
	## CardFace centré en ratio 2:3 dans ImageFrame / CardFaceHost.
	if _card_face == null or not is_instance_valid(_card_face):
		return
	var host: Control = _card_face.get_parent() as Control
	if host == null:
		return
	var avail: Vector2 = host.size
	if avail.x <= 1.0 or avail.y <= 1.0:
		return
	var face_w: float = avail.x
	var face_h: float = face_w * 1.5
	if face_h > avail.y:
		face_h = avail.y
		face_w = face_h * (2.0 / 3.0)
	_card_face.size = Vector2(face_w, face_h)
	_card_face.position = Vector2((avail.x - face_w) * 0.5, (avail.y - face_h) * 0.5)


func _relayout() -> void:
	if not _built or not visible:
		return
	## Pendant le retour vers la pile, ne pas recentrer CardPreview / SheetPanel.
	if _returning:
		if _dim != null:
			_dim.color = Color(0, 0, 0, 0)
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0:
		vp = size
	if vp.x <= 0.0:
		vp = Vector2(1280, 720)

	var left_pad: float = vp.x * 0.11
	var right_pad: float = maxf(vp.x * 0.08, 80.0)
	var top_pad: float = 48.0
	var bottom_pad: float = 120.0
	var portraits_top: float = vp.y - 110.0

	var group_col: Control = _find_main_node("%GroupColumn") as Control
	if group_col != null:
		var gr: Rect2 = group_col.get_global_rect()
		left_pad = maxf(left_pad, gr.position.x + gr.size.x + 12.0)

	var top_right: Control = _find_main_node("TopRightButtons") as Control
	if top_right != null:
		var tr: Rect2 = top_right.get_global_rect()
		right_pad = maxf(right_pad, vp.x - tr.position.x + 8.0)

	var title: Control = _find_main_node("Title") as Control
	var title_bottom: float = -1.0
	if title != null and title.is_visible_in_tree():
		var trc: Rect2 = title.get_global_rect()
		title_bottom = trc.position.y + trc.size.y
		## Clearance sur le haut visible (pas le TextureRect transparent) + ~1 px.
		var frame_top_overhang: float = 420.0 * SYSTEM_FRAME_VISIBLE_TOP_FRAC + 1.0
		top_pad = maxf(top_pad, title_bottom + frame_top_overhang)

	var portraits: Control = _find_main_node("%PortraitLine") as Control
	if portraits == null:
		portraits = _find_main_node("%PortraitRow") as Control
	if portraits != null:
		portraits_top = portraits.get_global_rect().position.y
		bottom_pad = maxf(vp.y - portraits_top + 10.0, 90.0)

	var next_turn: Control = _find_main_node("%NextTurnButton") as Control
	if next_turn != null:
		var nr: Rect2 = next_turn.get_global_rect()
		bottom_pad = maxf(bottom_pad, vp.y - nr.position.y + 10.0)
		right_pad = maxf(right_pad, vp.x - nr.position.x - nr.size.x + 12.0)

	var free_left: float = left_pad
	var free_right: float = vp.x - right_pad
	var free_top: float = top_pad
	var free_bottom: float = vp.y - bottom_pad
	var avail_w: float = free_right - free_left
	var avail_h: float = free_bottom - free_top

	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.offset_left = left_pad * 0.15
	_dim.offset_right = -right_pad * 0.15
	_dim.offset_top = top_pad * 0.35
	_dim.offset_bottom = -bottom_pad * 0.35
	_dim.color = Color(0, 0, 0, 0)

	## Hauteur max pour laisser ≥ MIN_PORTRAIT_GAP entre bas fiche et haut portraits.
	var max_h_for_band: float = maxf(portraits_top - free_top - MIN_PORTRAIT_GAP, 220.0)
	var height_cap: float = minf(435.0, minf(avail_h, max_h_for_band))

	## Cible 1280×720 : carte ~11–12 % large ; sheet large ~34–83 %.
	var card_h: float = clampf(vp.y * 0.59, 300.0, height_cap)
	var card_w: float = card_h * (2.0 / 3.0)
	## Si 2:3 pousse hors plage largeur, recentrer dans ~255–280.
	card_w = clampf(card_w, 255.0, 280.0)
	card_h = card_w * 1.5
	if card_h > height_cap:
		card_h = height_cap
		card_w = card_h * (2.0 / 3.0)

	## Affiner top_pad sur le haut visible (évite de pousser trop bas à cause de la marge transparente).
	if title_bottom >= 0.0:
		var real_oh: float = card_h * SYSTEM_FRAME_VISIBLE_TOP_FRAC + 1.0
		var clear_top: float = title_bottom + real_oh
		if clear_top < free_top:
			free_top = clear_top
			top_pad = clear_top
			avail_h = free_bottom - free_top
			max_h_for_band = maxf(portraits_top - free_top - MIN_PORTRAIT_GAP, 220.0)
			height_cap = minf(435.0, minf(avail_h, max_h_for_band))
			if card_h > height_cap:
				card_h = height_cap
				card_w = card_h * (2.0 / 3.0)
		elif clear_top > free_top:
			free_top = clear_top
			top_pad = clear_top
			avail_h = free_bottom - free_top
			max_h_for_band = maxf(portraits_top - free_top - MIN_PORTRAIT_GAP, 220.0)
			height_cap = minf(435.0, minf(avail_h, max_h_for_band))
			if card_h > height_cap:
				card_h = height_cap
				card_w = card_h * (2.0 / 3.0)

	## Carte alignée en haut de la zone libre ; la fiche se centre ensuite si plus courte.
	var card_y: float = free_top
	var sheet_h: float = card_h
	var sheet_y: float = card_y

	## Bloc [← carte gap fiche →] centré dans la zone libre.
	var nav_side: float = NAV_BTN_SIZE + NAV_GAP
	var min_card_x: float = left_pad + nav_side
	## Largeur fiche préférée (ancienne logique sans plafond 0,82).
	var preferred_sheet_w: float = clampf(avail_w - card_w - CARD_GAP - nav_side * 2.0, 320.0, 640.0)
	## Référence ancienne (~34 % → free_right) pour garder sheet_w proche si possible.
	var legacy_sheet_x: float = maxf(min_card_x + card_w + CARD_GAP, vp.x * 0.34)
	var legacy_sheet_w: float = clampf(free_right - legacy_sheet_x, 320.0, 640.0)
	var sheet_w: float = minf(preferred_sheet_w, legacy_sheet_w)
	sheet_w = clampf(sheet_w, 320.0, 640.0)

	var content_w: float = card_w + CARD_GAP + sheet_w
	var block_w: float = nav_side * 2.0 + content_w
	var free_w: float = free_right - free_left
	var block_left: float = free_left + maxf(0.0, (free_w - block_w) * 0.5)
	var card_x: float = block_left + nav_side
	card_x = maxf(card_x, min_card_x)
	var sheet_x: float = card_x + card_w + CARD_GAP

	## Si → dépasse free_right : réduire sheet_w de 40 px max (plancher 320).
	var next_right: float = sheet_x + sheet_w + nav_side
	if next_right > free_right:
		var need: float = next_right - free_right
		var reduce: float = minf(need, 40.0)
		sheet_w = maxf(320.0, sheet_w - reduce)
		next_right = sheet_x + sheet_w + nav_side
		if next_right > free_right:
			## Recentrer / glisser pour tenir.
			block_w = nav_side * 2.0 + card_w + CARD_GAP + sheet_w
			block_left = free_right - block_w
			block_left = maxf(block_left, free_left)
			card_x = maxf(block_left + nav_side, min_card_x)
			sheet_x = card_x + card_w + CARD_GAP
			if sheet_x + sheet_w + nav_side > free_right:
				sheet_w = maxf(320.0, free_right - sheet_x - nav_side)

	## Dernier filet anti-chevauchement droite (nav incluse).
	if sheet_x + sheet_w + nav_side > free_right:
		sheet_x = free_right - nav_side - sheet_w
		card_x = minf(card_x, sheet_x - CARD_GAP - card_w)
		card_x = maxf(card_x, min_card_x)

	_target_card_rect = Rect2(
		_global_to_local_pos(Vector2(card_x, card_y)),
		Vector2(card_w, card_h)
	)
	sheet_h = _fitted_sheet_height(sheet_w, card_h)
	if sheet_h < card_h:
		sheet_y = card_y + (card_h - sheet_h) * 0.5
	sheet_y = maxf(sheet_y, free_top)
	if sheet_y + sheet_h > free_bottom:
		sheet_y = free_bottom - sheet_h
	sheet_y = maxf(sheet_y, free_top)
	_target_sheet_rect = Rect2(
		_global_to_local_pos(Vector2(sheet_x, sheet_y)),
		Vector2(sheet_w, sheet_h)
	)

	if not _animating:
		if _card_in_place and _card_preview != null:
			_card_preview.position = _target_card_rect.position
			_card_preview.size = _target_card_rect.size
			_card_preview.pivot_offset = _target_card_rect.size * 0.5
		if _desc_shown and _sheet != null:
			_apply_sheet_rect(_target_sheet_rect)
	elif _card_in_place and not _desc_shown:
		## Temps 2 en cours : garder la carte en place, sheet suit la cible.
		if _card_preview != null:
			_card_preview.position = _target_card_rect.position
			_card_preview.size = _target_card_rect.size
		_apply_sheet_rect(_target_sheet_rect)

	_place_close_button()
	_place_nav_buttons()
	_update_nav_visibility()
	_layout_card_face_in_frame()

	if _header_rule != null:
		_header_rule.queue_redraw()


func _place_close_button() -> void:
	CardDetailUiBuilder.place_close_button(_close_btn, _sheet)

func _apply_sheet_rect(rect: Rect2) -> void:
	if _sheet == null:
		return
	_sheet.position = rect.position
	## Min d'abord : sinon l'ancienne hauteur mini empêche de rétrécir.
	_sheet.custom_minimum_size = rect.size
	_sheet.size = rect.size
	_sheet.pivot_offset = Vector2(0.0, rect.size.y * 0.5)
	if _sheet_body != null:
		_sheet_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_sheet_body.position = Vector2.ZERO
		_sheet_body.size = rect.size
		var host: Control = _sheet_body.get_node_or_null("SheetHost") as Control
		if host != null:
			var vbox: Control = host.get_node_or_null("SheetVBox") as Control
			if vbox != null:
				vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place_close_button()


func _place_nav_buttons() -> void:
	if _prev_btn == null or _next_btn == null:
		return
	if _target_card_rect.size.x < 1.0 or _target_sheet_rect.size.x < 1.0:
		return
	var cy: float = _target_card_rect.position.y + _target_card_rect.size.y * 0.5
	var prev_x: float = _target_card_rect.position.x - NAV_GAP - NAV_BTN_SIZE
	var next_x: float = (
		_target_sheet_rect.position.x + _target_sheet_rect.size.x + NAV_GAP
	)
	var top_y: float = cy - NAV_BTN_SIZE * 0.5
	_prev_btn.position = Vector2(prev_x, top_y)
	_prev_btn.size = Vector2(NAV_BTN_SIZE, NAV_BTN_SIZE)
	_prev_btn.custom_minimum_size = Vector2(NAV_BTN_SIZE, NAV_BTN_SIZE)
	_next_btn.position = Vector2(next_x, top_y)
	_next_btn.size = Vector2(NAV_BTN_SIZE, NAV_BTN_SIZE)
	_next_btn.custom_minimum_size = Vector2(NAV_BTN_SIZE, NAV_BTN_SIZE)


func _hand_card_count() -> int:
	if _hand == null or not is_instance_valid(_hand):
		return 0
	if not _hand.has_method("get_cards"):
		return 0
	var cards: Array = _hand.call("get_cards") as Array
	return cards.size()


func _can_show_nav() -> bool:
	return _open and _desc_shown and not _returning and _hand_card_count() >= 2


func _update_nav_visibility() -> void:
	var show_nav: bool = _can_show_nav()
	if _prev_btn != null:
		_prev_btn.visible = show_nav
	if _next_btn != null:
		_next_btn.visible = show_nav


func _hide_nav_buttons() -> void:
	if _prev_btn != null:
		_prev_btn.visible = false
	if _next_btn != null:
		_next_btn.visible = false


func _on_prev_pressed() -> void:
	_navigate(-1)


func _on_next_pressed() -> void:
	_navigate(1)


func _navigate(step: int) -> void:
	if not _open or _returning or not _desc_shown:
		return
	if _hand == null or not is_instance_valid(_hand) or not _hand.has_method("get_cards"):
		return
	var cards: Array = _hand.call("get_cards") as Array
	var count: int = cards.size()
	if count < 2 or _card == null:
		return
	var index: int = -1
	for i in range(count):
		var data: CardData = cards[i] as CardData
		if data == null:
			continue
		if data == _card or data.id == _card.id:
			index = i
			break
	if index < 0:
		return
	var next_index: int = (index + step + count) % count
	var next_card: CardData = cards[next_index] as CardData
	if next_card == null:
		return
	_card = next_card
	if _feedback_label != null:
		_feedback_label.text = ""
	_sync_ephemeral_labels()
	_reset_target_selection()
	_refresh_content()
	_relayout()
	if _header_rule != null:
		_header_rule.queue_redraw()
	card_navigated.emit(_card)


func _find_main_node(path: String) -> Node:
	var key: String = path.trim_prefix("%")
	var walk: Node = get_parent()
	while walk != null:
		var n: Node = walk.get_node_or_null(path)
		if n != null:
			return n
		n = walk.find_child(key, true, false)
		if n != null:
			return n
		walk = walk.get_parent()
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var n2: Node = tree.current_scene.get_node_or_null(path)
		if n2 != null:
			return n2
		n2 = tree.current_scene.find_child(key, true, false)
		if n2 != null:
			return n2
	return null


func _is_guardian_card(card: CardData = null) -> bool:
	var c: CardData = card if card != null else _card
	return c != null and c.show_plus_badge and c.guardian_name.strip_edges() != ""


func _is_combat_card() -> bool:
	return (
		_card != null
		and not _is_guardian_card()
		and (
			_card.category == CardData.Category.COMBAT
			or _card.get_action_kind() == CardData.ActionKind.COMBAT
		)
	)


func _reset_target_selection() -> void:
	_selected_targets.clear()
	if _choice_mode or _card == null or not _card.needs_target:
		return
	var group: Variant = GameState.get_active_group()
	if group == null:
		return
	var heroes: Array = group.heroes
	var max_t: int = maxi(1, int(_card.max_targets))
	## Présélection : premiers héros éligibles (ordre du groupe), via can_activate_card.
	for i in range(heroes.size()):
		if _selected_targets.size() >= max_t:
			break
		var gate: Dictionary = GameState.can_activate_card(_card, -1, [i])
		if bool(gate.get("ok", false)):
			_selected_targets.append(i)


func _selected_targets_as_array() -> Array:
	var out: Array = []
	for t in _selected_targets:
		out.append(t)
	return out


func _make_effect_chip_style() -> StyleBoxFlat:
	return CardDetailUiBuilder.make_effect_chip_style()

func _rebuild_effect_chips() -> void:
	var rebuilt: Dictionary = CardDetailContentHelpers.rebuild_effect_chips(
		_effect_chips, _chips_rule, _card, _sheet
	)
	_guardian_name_label = rebuilt.get("guardian_name_label") as Label
	_guardian_bonus_label = rebuilt.get("guardian_bonus_label") as Control

func _style_target_slot(slot: PanelContainer, has_hero: bool, selected: bool) -> void:
	CardDetailUiBuilder.style_target_slot(slot, has_hero, selected)

func _refresh_target_row() -> void:
	CardDetailContentHelpers.refresh_target_row(
		_target_row, _bottom_bar, _target_slots, _card, _selected_targets
	)

func _on_target_slot_gui_input(event: InputEvent, slot_index: int) -> void:
	if _card == null or not _card.needs_target:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var group: Variant = GameState.get_active_group()
	if group == null or slot_index < 0 or slot_index >= group.heroes.size():
		return
	var max_t: int = maxi(1, int(_card.max_targets))
	if _selected_targets.has(slot_index):
		_selected_targets.erase(slot_index)
	else:
		if max_t <= 1:
			_selected_targets.clear()
		elif _selected_targets.size() >= max_t:
			_selected_targets.pop_front()
		_selected_targets.append(slot_index)
	_refresh_content()


func _refresh_type_badge_row() -> void:
	CardDetailContentHelpers.refresh_type_badge_row(_badge_row, _type_badge, _type_badge_icon)

func _load_stamina_icon_texture() -> Texture2D:
	return CardDetailContentHelpers.load_stamina_icon_texture()

func _stamina_cost_percent() -> int:
	return CardDetailContentHelpers.stamina_cost_percent(_card)

func _panel_description_without_stamina_cost() -> String:
	return CardDetailContentHelpers.panel_description_without_stamina_cost(_card)

func _refresh_stamina_cost_row() -> void:
	CardDetailContentHelpers.refresh_stamina_cost_row(
		_stamina_cost_row, _stamina_cost_label, _stamina_cost_icon, _card
	)

func _refresh_content() -> void:
	if _card == null:
		return
	_sync_open_card_from_location_deck()
	var is_guardian: bool = _is_guardian_card()
	var is_bonus: bool = _card.type == CardData.CardType.BONUS

	## Gardiens : même HeaderLine que les autres actions (badge puis « Choisir un gardien »).
	if _guardian_header != null:
		_guardian_header.visible = false
	if _header_line != null:
		_header_line.visible = true

	if is_guardian:
		_name_label.text = "Choose a guardian"
		_name_label.add_theme_font_size_override("font_size", 26)
		_type_badge.text = "Action"
		_type_badge.add_theme_color_override("font_color", COLOR_OK)
		if ResourceLoader.exists(BADGE_GROUP_PATH):
			_type_badge_icon.texture = load(BADGE_GROUP_PATH) as Texture2D
		else:
			_type_badge_icon.texture = null
	else:
		if _is_combat_card():
			_name_label.text = "Combat"
		else:
			_name_label.text = _card.name
		_name_label.add_theme_font_size_override("font_size", 26)
		_type_badge.text = _card.type_label()
		if is_bonus:
			_type_badge.add_theme_color_override("font_color", COLOR_BONUS_ORANGE)
			if ResourceLoader.exists(BADGE_BONUS_PATH):
				_type_badge_icon.texture = load(BADGE_BONUS_PATH) as Texture2D
			else:
				_type_badge_icon.texture = null
		else:
			_type_badge.add_theme_color_override("font_color", COLOR_OK)
			if ResourceLoader.exists(BADGE_GROUP_PATH):
				_type_badge_icon.texture = load(BADGE_GROUP_PATH) as Texture2D
			else:
				_type_badge_icon.texture = null
	_refresh_type_badge_row()

	_description_label.text = _panel_description_without_stamina_cost()
	_description_label.visible = true
	_rebuild_effect_chips()
	_refresh_stamina_cost_row()
	## Coût endurance : resserrer DescRule pour ne pas faire déborder BottomBar.
	var has_stam_cost: bool = _stamina_cost_percent() > 0
	if _desc_rule != null:
		_desc_rule.custom_minimum_size = Vector2(0, 2) if has_stam_cost else Vector2(0, 12)
	if _action_spacer != null:
		_action_spacer.custom_minimum_size = Vector2(0, 0) if has_stam_cost else Vector2(0, 8)

	_cost_row.visible = _card.gold_cost > 0
	if _cost_row.visible:
		var available: int = GameState.get_group_gold()
		_cost_label.text = "Cost: %d gold  ·  Available: %d gold" % [_card.gold_cost, available]

	_refresh_target_row()
	if _choice_mode and _target_row != null:
		_target_row.visible = false
		if _bottom_bar != null:
			_bottom_bar.alignment = BoxContainer.ALIGNMENT_CENTER
			var bottom_spacer: Control = _bottom_bar.get_node_or_null("BottomSpacer") as Control
			if bottom_spacer != null:
				bottom_spacer.visible = false

	if _choice_mode:
		_action_button.text = "Choose"
		_action_button.disabled = false
		_status_label.text = ""
		_sync_ephemeral_labels()
		if _card_face != null and _card_face.has_method("setup"):
			_card_face.call("setup", _card)
		_layout_card_face_in_frame()
		if _header_rule != null:
			_header_rule.queue_redraw()
		if _desc_rule != null:
			_desc_rule.queue_redraw()
		if _open and not _returning:
			call_deferred("_relayout")
		return

	if is_bonus:
		_action_button.text = _card.button_label if _card.button_label != "" else "Activate"
	else:
		_action_button.text = "Choose"

	var targets: Array = _selected_targets_as_array()
	var gate: Dictionary = GameState.can_activate_card(_card, -1, targets)
	var ok: bool = bool(gate.get("ok", false))
	var reason: String = str(gate.get("reason", ""))
	_action_button.disabled = not ok

	if _card.type == CardData.CardType.GROUP_ACTION:
		if ok:
			_status_label.text = ""
			_status_label.add_theme_color_override("font_color", COLOR_OK)
		else:
			_status_label.text = reason if reason != "" else "Group action already used this turn"
			_status_label.add_theme_color_override("font_color", COLOR_WARN)
	else:
		if ok:
			_status_label.text = ""
			_status_label.add_theme_color_override("font_color", COLOR_OK)
		else:
			_status_label.text = reason if reason != "" else "Choose a character"
			_status_label.add_theme_color_override("font_color", COLOR_WARN)
	_sync_ephemeral_labels()

	if _card_face != null and _card_face.has_method("setup"):
		_card_face.call("setup", _card)
	_layout_card_face_in_frame()
	if _header_rule != null:
		_header_rule.queue_redraw()
	if _desc_rule != null:
		_desc_rule.queue_redraw()
	if _open and not _returning:
		call_deferred("_relayout")


func _preview_source_rect() -> Rect2:
	if _card_preview != null and is_instance_valid(_card_preview) and _card_preview.visible:
		var r: Rect2 = _card_preview.get_global_rect()
		if r.size.x > 1.0 and r.size.y > 1.0:
			return r
	return _source_rect


func _on_action_pressed() -> void:
	if _card == null:
		return
	if _choice_mode:
		choice_confirmed.emit(_card)
		return
	## Vertes = sélection en attente (« Choisir ») ; bonus = activation immédiate puis retrait main.
	if _card.type == CardData.CardType.GROUP_ACTION:
		var gate: Dictionary = GameState.select_pending_group_action(_card)
		if bool(gate.get("ok", false)):
			var src: Rect2 = _preview_source_rect()
			var chosen: CardData = _card
			pending_action_selected.emit(chosen, src)
			close_panel()
		else:
			_feedback_label.text = str(gate.get("reason", "Impossible"))
			_feedback_label.add_theme_color_override("font_color", COLOR_WARN)
			_refresh_content()
		return

	if (
		str(_card.id) == "B00019"
		and GameState.has_method("night_watch_ui_needed")
		and bool(GameState.night_watch_ui_needed())
	):
		if GameState.has_method("request_night_watch_ui"):
			GameState.request_night_watch_ui(true)
		close_panel()
		return

	var targets: Array = _selected_targets_as_array()
	var result: Dictionary = GameState.activate_card(_card, -1, targets)
	if bool(result.get("ok", false)):
		_feedback_label.text = str(result.get("message", ""))
		_feedback_label.add_theme_color_override("font_color", COLOR_OK)
		## Bonus : effet immédiat puis fermeture ; la main retire la carte via bonus_used_this_turn.
		close_panel()
	else:
		_feedback_label.text = str(result.get("message", "Failed"))
		_feedback_label.add_theme_color_override("font_color", COLOR_WARN)
		_refresh_content()
