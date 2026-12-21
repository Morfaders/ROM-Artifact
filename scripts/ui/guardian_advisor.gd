extends Control
class_name GuardianAdvisor

## Conseiller gardien : image seule en bas à gauche (pas de cadre / nom / infobulle).
## Conseils contextuels : API show_advice / clear_advice prête ;
## Anthony n'a pas encore fourni de textes — n'appeler show_advice qu'avec un texte fourni.

const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")

const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const COLOR_TEXT := Color(0.925, 0.91, 0.875, 1)
const MARGIN_PX := 14.0
const PORTRAIT_MIN := 160.0
const PORTRAIT_MAX := 260.0
const PORTRAIT_VH_RATIO := 0.22

var _portrait: TextureRect
var _advice_bubble: PanelContainer
var _advice_label: Label
var _current_gid: String = ""
var _portrait_px: float = PORTRAIT_MIN
var _left_reserve: Control = null


func _ready() -> void:
	name = "GuardianAdvisor"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	_build()
	visible = false
	var gs: Node = _game_state()
	if gs != null:
		if gs.has_signal("groups_changed") and not gs.groups_changed.is_connected(_refresh):
			gs.groups_changed.connect(_refresh)
		if gs.has_signal("cards_state_changed") and not gs.cards_state_changed.is_connected(_refresh):
			gs.cards_state_changed.connect(_refresh)
		if gs.has_signal("campaign_restarted") and not gs.campaign_restarted.is_connected(_refresh):
			gs.campaign_restarted.connect(_refresh)
		if gs.has_signal("step_changed") and not gs.step_changed.is_connected(_on_step_changed):
			gs.step_changed.connect(_on_step_changed)
		if gs.has_signal("turn_ended") and not gs.turn_ended.is_connected(_on_turn_ended):
			gs.turn_ended.connect(_on_turn_ended)
		if gs.has_signal("water_chamber_wizard_arrived") and not gs.water_chamber_wizard_arrived.is_connected(_refresh):
			gs.water_chamber_wizard_arrived.connect(_refresh)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	call_deferred("_refresh")


func _game_state() -> Node:
	return get_node_or_null("/root/GameState")


func _on_step_changed(_step: Variant) -> void:
	_refresh()


func _on_turn_ended(_turn: Variant) -> void:
	_refresh()


func _on_viewport_resized() -> void:
	_ensure_permanent_left_reserve()
	if visible:
		_layout_portrait_and_reserve()


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)

	_portrait = TextureRect.new()
	_portrait.name = "GuardianPortrait"
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait)

	_advice_bubble = PanelContainer.new()
	_advice_bubble.name = "GuardianAdviceBubble"
	_advice_bubble.visible = false
	_advice_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var advice_style := StyleBoxFlat.new()
	advice_style.bg_color = Color(0.09, 0.09, 0.11, 0.94)
	advice_style.set_border_width_all(1)
	advice_style.border_color = COLOR_GOLD
	advice_style.set_corner_radius_all(4)
	advice_style.set_content_margin_all(8)
	_advice_bubble.add_theme_stylebox_override("panel", advice_style)
	_advice_bubble.custom_minimum_size = Vector2(160.0, 0.0)
	add_child(_advice_bubble)

	_advice_label = Label.new()
	_advice_label.name = "GuardianAdviceLabel"
	_advice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_advice_label.custom_minimum_size = Vector2(150.0, 0.0)
	_advice_label.add_theme_color_override("font_color", COLOR_TEXT)
	_advice_label.add_theme_font_size_override("font_size", 12)
	_advice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_advice_bubble.add_child(_advice_label)


func _preferred_portrait_size() -> float:
	var h: float = float(get_viewport().get_visible_rect().size.y)
	if h <= 1.0:
		h = 1080.0
	return clampf(h * PORTRAIT_VH_RATIO, PORTRAIT_MIN, PORTRAIT_MAX)


func _anchor_bottom_left(size_px: float) -> void:
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = MARGIN_PX
	offset_right = MARGIN_PX + size_px
	offset_top = -(MARGIN_PX + size_px)
	offset_bottom = -MARGIN_PX
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size = Vector2(size_px, size_px)
	_portrait.custom_minimum_size = Vector2(size_px, size_px)
	_portrait.size = Vector2(size_px, size_px)
	_portrait.position = Vector2.ZERO
	## Bulle à droite / au-dessus du portrait agrandi.
	_advice_bubble.position = Vector2(size_px + 12.0, -8.0)


func _hud_nodes_to_avoid(include_group_column: bool = false) -> Array:
	var main: Node = get_parent()
	if main == null:
		return []
	var nodes: Array = []
	var paths: Array = [
		"%GroupControls",
		"%PortraitRow",
		"%GroupManageButton",
		"%NextTurnButton",
		"%DialogueBubble",
	]
	if include_group_column:
		paths.append("%GroupColumn")
	for path in paths:
		var n: Control = main.get_node_or_null(path) as Control
		if n != null:
			nodes.append(n)
	var turn_col: Control = main.get_node_or_null(
		"RootMargin/RootVBox/BottomHBox/TurnColumn"
	) as Control
	if turn_col != null:
		nodes.append(turn_col)
	## Slots portraits visibles individuellement.
	var row: Control = main.get_node_or_null("%PortraitRow") as Control
	if row != null:
		for child in row.get_children():
			if child is Control and (child as Control).visible:
				nodes.append(child)
	return nodes


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _overlaps_hud(size_px: float) -> bool:
	_anchor_bottom_left(size_px)
	## Forcer une géométrie locale avant lecture globale.
	set_size(Vector2(size_px, size_px))
	var adv: Rect2 = get_global_rect()
	## Si pas encore dans l'arbre / taille nulle, construire le rect attendu.
	if adv.size.x < 1.0 or adv.size.y < 1.0:
		var vp: Rect2 = get_viewport().get_visible_rect()
		adv = Rect2(
			vp.position.x + MARGIN_PX,
			vp.position.y + vp.size.y - MARGIN_PX - size_px,
			size_px,
			size_px
		)
	## GroupColumn exclus : chevauchement vertical souvent inévitable avec un portrait ~240 px.
	for node in _hud_nodes_to_avoid(false):
		var ctrl: Control = node as Control
		if ctrl == null or not ctrl.visible:
			continue
		## DialogueBubble masquée : ignorer.
		if ctrl.name == "DialogueBubble" and not ctrl.visible:
			continue
		var r: Rect2 = ctrl.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		if _rects_overlap(adv, r):
			return true
	return false


func _ensure_left_reserve(width_px: float) -> void:
	var main: Node = get_parent()
	if main == null:
		return
	var bottom: HBoxContainer = main.get_node_or_null(
		"RootMargin/RootVBox/BottomHBox"
	) as HBoxContainer
	if bottom == null:
		return
	if _left_reserve == null or not is_instance_valid(_left_reserve):
		_left_reserve = bottom.get_node_or_null("GuardianLeftReserve") as Control
	if _left_reserve == null or not is_instance_valid(_left_reserve):
		_left_reserve = Control.new()
		_left_reserve.name = "GuardianLeftReserve"
		_left_reserve.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom.add_child(_left_reserve)
		bottom.move_child(_left_reserve, 0)
	_left_reserve.custom_minimum_size = Vector2(width_px, 0.0)
	## Toujours visible : l'espace gardien est réservé en permanence.
	_left_reserve.visible = true
	## Force un passage de layout pour que PortraitRow / GroupControls bougent tout de suite.
	bottom.queue_sort()


func _permanent_reserve_width() -> float:
	return _preferred_portrait_size() + MARGIN_PX


func _ensure_permanent_left_reserve() -> void:
	## Largeur fixe = portrait préféré + marge, avant/après choix gardien.
	_ensure_left_reserve(_permanent_reserve_width())


func _layout_portrait_and_reserve() -> void:
	## Réserve permanente à la largeur préférée (ne pas réduire avec le portrait).
	_ensure_permanent_left_reserve()
	## Réduire le portrait seulement s'il reste un chevauchement (souvent GroupColumn).
	var preferred: float = _preferred_portrait_size()
	var size_px: float = preferred
	while size_px > PORTRAIT_MIN + 0.5 and _overlaps_hud(size_px):
		size_px = maxf(PORTRAIT_MIN, size_px - 10.0)
	_portrait_px = size_px
	_anchor_bottom_left(_portrait_px)
	_ensure_permanent_left_reserve()


func refresh_from_state() -> void:
	_refresh()


func _refresh() -> void:
	var gs: Node = _game_state()
	## Espace gardien toujours réservé, même sans gardien / sans GameState.
	_ensure_permanent_left_reserve()
	if gs == null:
		visible = false
		return
	## Salle d'eau après Wait : le sorcier remplace le gardien (plus visible en permanence).
	if gs.has_method("has_water_chamber_wizard_arrived") and bool(gs.call("has_water_chamber_wizard_arrived")):
		_current_gid = ""
		visible = true
		var wizard_path := "res://assets/portraits/magicien.png"
		if ResourceLoader.exists(wizard_path):
			_portrait.texture = load(wizard_path) as Texture2D
		else:
			_portrait.texture = null
		_portrait.flip_h = false
		_layout_portrait_and_reserve()
		call_deferred("_layout_portrait_and_reserve")
		return
	var gid: String = GuardianBonusesLib.normalize(str(gs.get("guardian_id")))
	_current_gid = gid
	if gid == "":
		visible = false
		clear_advice()
		return
	visible = true
	var path: String = GuardianBonusesLib.portrait_path(gid)
	if path != "" and ResourceLoader.exists(path):
		_portrait.texture = load(path) as Texture2D
	else:
		_portrait.texture = null
	## Chouette : miroir horizontal pour regarder vers les portraits (droite).
	_portrait.flip_h = gid == GuardianBonusesLib.ID_CHOUETTE
	_layout_portrait_and_reserve()
	## Second passage après flush layout (réserve → PortraitRow décalé).
	call_deferred("_layout_portrait_and_reserve")


## Layout de l'ancrage bulle même si le gardien n'est pas encore affiché.
func ensure_advice_anchor_layout() -> void:
	_ensure_permanent_left_reserve()
	_layout_portrait_and_reserve()
	if _advice_bubble != null and is_instance_valid(_advice_bubble):
		_advice_bubble.force_update_transform()
	force_update_transform()


## Position globale de GuardianAdviceBubble (à droite / au-dessus du portrait).
func advice_bubble_global_position() -> Vector2:
	ensure_advice_anchor_layout()
	if _advice_bubble != null and is_instance_valid(_advice_bubble):
		## Contrôle masqué : la position locale reste celle de _anchor_bottom_left.
		var local_pos: Vector2 = _advice_bubble.position
		return get_global_transform() * local_pos
	return get_global_transform() * Vector2(_portrait_px + 12.0, -8.0)


## Affiche un conseil fourni (aucun texte inventé côté jeu).
func show_advice(text: String) -> void:
	var cleaned: String = text.strip_edges()
	if cleaned == "":
		clear_advice()
		return
	## Une seule bulle à la fois : masquer la bulle de dialogue unique si elle est ouverte.
	var main: Node = get_parent()
	if main != null:
		var dialogue: Node = main.get_node_or_null("%DialogueBubble")
		if dialogue == null:
			dialogue = main.find_child("DialogueBubble", true, false)
		if dialogue != null and dialogue.has_method("hide_dialogue"):
			if dialogue.has_method("is_active") and bool(dialogue.call("is_active")):
				dialogue.call("hide_dialogue")
	_advice_label.text = cleaned
	_advice_bubble.visible = true


func clear_advice() -> void:
	_advice_label.text = ""
	_advice_bubble.visible = false
