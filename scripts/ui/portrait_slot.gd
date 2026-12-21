extends PanelContainer

const DragPreviewHelper := preload("res://scripts/ui/drag_preview.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const PortraitItemSlots := preload("res://scripts/ui/portrait_item_slots.gd")
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")

const CLICK_DRAG_THRESHOLD := 8.0

## Chemins des 10 portraits copiés (aucun mapping héros→portrait inventé).
const PORTRAIT_PATHS: Array[String] = [
	"res://assets/portraits/contrebandier.png",
	"res://assets/portraits/doublure.png",
	"res://assets/portraits/magicien.png",
	"res://assets/portraits/marchand.png",
	"res://assets/portraits/mdps.webp",
	"res://assets/portraits/pretre.png",
	"res://assets/portraits/pretre_vampire.png",
	"res://assets/portraits/prince.png",
	"res://assets/portraits/support.webp",
	"res://assets/portraits/tank.webp",
]

signal hero_clicked(hero)

@onready var case_frame: PanelContainer = %CaseFrame
@onready var fill_area: Control = %FillArea
@onready var fill_rect: ColorRect = %FillRect
@onready var portrait_image: TextureRect = %PortraitImage
@onready var hp_bar: ProgressBar = %HpBar
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var bars_box: VBoxContainer = %BarsBox
@onready var item_slots: VBoxContainer = %ItemSlots

var hero: GameState.Hero = null
var slot_index: int = 0
var _creation_mode: bool = false
## Tiroir de gestion ouvert → cases vides à 20 % ; fermé → cases vides invisibles (alpha 0).
var _drawer_open: bool = false
## Drag héros en cours → vides à 0.3 ; survol droppable → 0.4.
var _hero_drag_active: bool = false
var _drop_hover: bool = false
var _click_press_pos: Vector2 = Vector2.ZERO
var _click_drag_started: bool = false

const EMPTY_FILL := Color(0.0, 0.0, 0.0, 1.0)
const CASE_FRAME_BG_OCCUPIED := Color(0.1, 0.11, 0.13, 1)
const CASE_FRAME_BORDER_OCCUPIED := Color(0.5, 0.52, 0.55, 1)
const CASE_FRAME_BORDER_AFFILIATE := Color(0.65, 0.38, 0.85, 1.0)
const CASE_FRAME_BG_EMPTY := Color(0.0, 0.0, 0.0, 1.0)
const CASE_FRAME_BORDER_EMPTY := Color(0.0, 0.0, 0.0, 1.0)
const EMPTY_ALPHA_REST_OPEN := 0.2
const EMPTY_ALPHA_DRAG := 0.3
const EMPTY_ALPHA_HOVER := 0.4
## Médaillon doré unifié (même asset que les cartes BONUS).
const BADGE_BONUS_PATH := "res://assets/cards/badge_bonus_orange.png"
const BADGE_BONUS_USED_PATH := "res://assets/cards/badge_bonus_orange_used.png"
const BONUS_BADGE_SIZE := 24.0
const BONUS_TRI_GAP := 3.0

var _bonus_triangle: TextureRect = null
var _badge_ready_tex: Texture2D = null
var _badge_used_tex: Texture2D = null
## "ready" | "used" | "" (masqué) — exposé pour les tests.
var bonus_state: String = ""


func _ready() -> void:
	custom_minimum_size = PortraitCrop.slot_size()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_configure_portrait_image()
	_style_item_slot_panels()
	_sync_item_strip_width()
	_ensure_bonus_triangle()
	_ensure_energy_bars()
	_force_descendants_ignore_mouse(self)
	_connect_bonus_signals()
	clear()
	## Position après premier layout (top_level + rect éventuellement nul au _ready).
	call_deferred("_deferred_bonus_refresh")


func _deferred_bonus_refresh() -> void:
	refresh_bonus_triangle()
	call_deferred("_position_bonus_triangle")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_DRAG_BEGIN:
			_click_drag_started = true
			_on_hero_drag_begin()
		NOTIFICATION_DRAG_END:
			_on_hero_drag_end()
		NOTIFICATION_MOUSE_EXIT:
			_clear_drop_hover()
		NOTIFICATION_RESIZED:
			_position_bonus_triangle()
		NOTIFICATION_ENTER_TREE:
			call_deferred("_deferred_bonus_refresh")

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_click_press_pos = mb.global_position
		_click_drag_started = false
	else:
		_try_emit_hero_click(mb.global_position)


func _try_emit_hero_click(release_pos: Vector2) -> void:
	if hero == null or _creation_mode:
		return
	if _click_drag_started:
		return
	var vp := get_viewport()
	if vp != null and vp.gui_is_dragging():
		return
	if _click_press_pos.distance_to(release_pos) >= CLICK_DRAG_THRESHOLD:
		return
	hero_clicked.emit(hero)


func set_drawer_open(is_open: bool) -> void:
	_drawer_open = is_open
	_apply_vacancy_modulate()


func _is_hero_drag_payload(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	return payload.has("group_index") and payload.has("hero_id")


func _on_hero_drag_begin() -> void:
	var vp := get_viewport()
	if vp == null or not _is_hero_drag_payload(vp.gui_get_drag_data()):
		return
	_hero_drag_active = true
	_drop_hover = false
	_apply_vacancy_modulate()


func _on_hero_drag_end() -> void:
	if not _hero_drag_active and not _drop_hover:
		return
	_hero_drag_active = false
	_drop_hover = false
	_apply_vacancy_modulate()


func _clear_drop_hover() -> void:
	if not _drop_hover:
		return
	_drop_hover = false
	_apply_vacancy_modulate()


func _try_set_drop_hover() -> void:
	## Uniquement pendant un vrai drag GUI (pas les appels directs des tests).
	var vp := get_viewport()
	if vp == null or not vp.gui_is_dragging() or not _hero_drag_active:
		return
	if hero != null:
		return
	if _drop_hover:
		return
	_drop_hover = true
	_apply_vacancy_modulate()


func _apply_vacancy_modulate() -> void:
	## Alpha sur la case entière (CaseFrame + bande ItemSlots) pour garder la géométrie
	## et le drop ; ne pas toucher à visible / mouse_filter.
	## Occupées : toujours 1.0. Vides : 0 / 0.2 au repos, 0.3 en drag, 0.4 au survol droppable.
	if hero != null:
		modulate.a = 1.0
		return
	if _drop_hover:
		modulate.a = EMPTY_ALPHA_HOVER
	elif _hero_drag_active:
		modulate.a = EMPTY_ALPHA_DRAG
	else:
		modulate.a = EMPTY_ALPHA_REST_OPEN if _drawer_open else 0.0


func _apply_case_frame_vacancy(empty: bool) -> void:
	if case_frame == null:
		return
	var base: StyleBox = case_frame.get_theme_stylebox("panel")
	if base == null or not (base is StyleBoxFlat):
		return
	var style: StyleBoxFlat = (base as StyleBoxFlat).duplicate() as StyleBoxFlat
	if empty:
		style.bg_color = CASE_FRAME_BG_EMPTY
		style.border_color = CASE_FRAME_BORDER_EMPTY
	else:
		style.bg_color = CASE_FRAME_BG_OCCUPIED
		if hero != null and _is_hero_temporary_affiliate(hero):
			style.border_color = CASE_FRAME_BORDER_AFFILIATE
		else:
			style.border_color = CASE_FRAME_BORDER_OCCUPIED
	case_frame.add_theme_stylebox_override("panel", style)


func _is_hero_temporary_affiliate(p_hero: Variant) -> bool:
	if p_hero == null:
		return false
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("is_hero_temporary_affiliate"):
		return bool(gs.call("is_hero_temporary_affiliate", p_hero))
	if typeof(p_hero) == TYPE_DICTIONARY:
		return bool((p_hero as Dictionary).get("affilie", false))
	var v: Variant = p_hero.get("affilie")
	return v != null and bool(v)


func _configure_portrait_image() -> void:
	if fill_area != null:
		fill_area.clip_contents = true
	portrait_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func _style_item_slot_panels() -> void:
	if item_slots == null:
		return
	## Bande toujours présente (largeur réservée) ; segments vides = StyleBoxEmpty.
	PortraitItemSlots.apply_hero(item_slots, null)


func _sync_item_strip_width() -> void:
	if item_slots == null:
		return
	var w: float = float(PortraitItemSlots.STRIP_WIDTH)
	item_slots.custom_minimum_size = Vector2(w, 0)
	for child in item_slots.get_children():
		if child is Control:
			(child as Control).custom_minimum_size = Vector2(w, 0)


func _force_descendants_ignore_mouse(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_force_descendants_ignore_mouse(child)


func set_slot_index(index: int) -> void:
	slot_index = index


func set_creation_mode(enabled: bool) -> void:
	_creation_mode = enabled
	if enabled:
		clear()


func is_creation_mode() -> bool:
	return _creation_mode


func set_hero(p_hero: GameState.Hero) -> void:
	if _creation_mode:
		clear()
		return
	hero = p_hero
	if hero == null:
		clear()
		return
	visible = true
	fill_rect.color = Color(0.28, 0.32, 0.36, 1)
	_apply_case_frame_vacancy(false)
	if hero.portrait_path != "" and ResourceLoader.exists(hero.portrait_path):
		var atlas: AtlasTexture = PortraitCrop.atlas_for(hero.portrait_path)
		set_portrait(atlas)
	else:
		_hide_portrait()
	refresh_bars()
	refresh_item_slots()
	_apply_vacancy_modulate()
	refresh_bonus_triangle()


func set_portrait(texture: Texture2D) -> void:
	if texture == null:
		_hide_portrait()
		return
	portrait_image.texture = texture
	portrait_image.visible = true
	fill_rect.visible = false


func clear() -> void:
	hero = null
	fill_rect.color = EMPTY_FILL
	_apply_case_frame_vacancy(true)
	_hide_portrait()
	refresh_bars()
	refresh_item_slots()
	visible = true
	_apply_vacancy_modulate()
	refresh_bonus_triangle()


func _connect_bonus_signals() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return
	if gs.has_signal("cards_state_changed") and not gs.cards_state_changed.is_connected(refresh_bonus_triangle):
		gs.cards_state_changed.connect(refresh_bonus_triangle)
	if gs.has_signal("groups_changed") and not gs.groups_changed.is_connected(refresh_bonus_triangle):
		gs.groups_changed.connect(refresh_bonus_triangle)
	if gs.has_signal("turn_ended") and not gs.turn_ended.is_connected(_on_turn_ended_bonus):
		gs.turn_ended.connect(_on_turn_ended_bonus)
	if gs.has_signal("campaign_restarted") and not gs.campaign_restarted.is_connected(refresh_bonus_triangle):
		gs.campaign_restarted.connect(refresh_bonus_triangle)


func _on_turn_ended_bonus(_turn: Variant) -> void:
	refresh_bonus_triangle()


func _load_bonus_textures() -> void:
	if _badge_ready_tex == null and ResourceLoader.exists(BADGE_BONUS_PATH):
		_badge_ready_tex = load(BADGE_BONUS_PATH) as Texture2D
	if _badge_used_tex == null and ResourceLoader.exists(BADGE_BONUS_USED_PATH):
		_badge_used_tex = load(BADGE_BONUS_USED_PATH) as Texture2D


func _ensure_bonus_triangle() -> void:
	_load_bonus_textures()
	if _bonus_triangle != null and is_instance_valid(_bonus_triangle):
		_configure_bonus_texture_rect(_bonus_triangle)
		return
	var existing: Node = get_node_or_null("BonusReadyTriangle")
	if existing is TextureRect:
		_bonus_triangle = existing as TextureRect
	elif existing is Control:
		existing.queue_free()
		_bonus_triangle = null
	if _bonus_triangle == null:
		_bonus_triangle = TextureRect.new()
		_bonus_triangle.name = "BonusReadyTriangle"
		add_child(_bonus_triangle)
	_configure_bonus_texture_rect(_bonus_triangle)


func _configure_bonus_texture_rect(tr: TextureRect) -> void:
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.custom_minimum_size = Vector2(BONUS_BADGE_SIZE, BONUS_BADGE_SIZE)
	tr.size = Vector2(BONUS_BADGE_SIZE, BONUS_BADGE_SIZE)
	## top_level : évite que PanelContainer écrase taille/position (ne décale pas le portrait).
	tr.top_level = true
	tr.z_index = 5
	if tr.texture == null and _badge_ready_tex != null:
		tr.texture = _badge_ready_tex


func refresh_bonus_triangle() -> void:
	_ensure_bonus_triangle()
	if hero == null or _creation_mode or _is_hero_temporary_affiliate(hero):
		bonus_state = ""
		_bonus_triangle.visible = false
		if hero != null and not _creation_mode:
			_apply_case_frame_vacancy(false)
		return
	_apply_case_frame_vacancy(false)
	var ready: bool = false
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("is_hero_bonus_ready"):
		ready = bool(gs.call("is_hero_bonus_ready", hero))
	else:
		ready = not bool(hero.bonus_action_used_this_turn)
	if ready:
		bonus_state = "ready"
		_bonus_triangle.texture = _badge_ready_tex
	else:
		bonus_state = "used"
		_bonus_triangle.texture = _badge_used_tex if _badge_used_tex != null else _badge_ready_tex
	_bonus_triangle.visible = true
	_position_bonus_triangle()


func _position_bonus_triangle() -> void:
	if _bonus_triangle == null or not is_instance_valid(_bonus_triangle):
		return
	## Centré au-dessus du CaseFrame (portrait), coords globales (top_level).
	var anchor: Control = case_frame if case_frame != null else self
	var gr: Rect2 = anchor.get_global_rect()
	if gr.size.x < 1.0 or gr.size.y < 1.0:
		## Layout pas encore prêt — réessayer au frame suivant.
		call_deferred("_position_bonus_triangle")
		return
	var side: float = BONUS_BADGE_SIZE
	_bonus_triangle.size = Vector2(side, side)
	_bonus_triangle.global_position = Vector2(
		gr.position.x + gr.size.x * 0.5 - side * 0.5,
		gr.position.y - side - BONUS_TRI_GAP
	)


func _ensure_energy_bars() -> void:
	if bars_box != null:
		bars_box.clip_contents = false
	if hp_bar != null:
		hp_bar.clip_contents = false
		PortraitStatBars.ensure_energy_bar(hp_bar, PortraitStatBars.HP_FILL)
	if stamina_bar != null:
		stamina_bar.clip_contents = false
		PortraitStatBars.ensure_energy_bar(stamina_bar, PortraitStatBars.STAMINA_FILL)


func refresh_bars() -> void:
	if hp_bar == null or stamina_bar == null:
		return
	if hero == null or _creation_mode:
		bars_box.visible = false
		PortraitStatBars.apply_hero(hp_bar, stamina_bar, null)
		return
	bars_box.visible = true
	PortraitStatBars.apply_hero(hp_bar, stamina_bar, hero)


func refresh_item_slots() -> void:
	if item_slots == null:
		return
	if hero == null or _creation_mode:
		PortraitItemSlots.apply_hero(item_slots, null)
		return
	PortraitItemSlots.apply_hero(item_slots, hero)


func _hide_portrait() -> void:
	portrait_image.texture = null
	portrait_image.visible = false
	fill_rect.visible = true


func _preview_size() -> Vector2:
	if case_frame != null and case_frame.size.x > 1.0:
		return case_frame.size
	return Vector2(PortraitCrop.CASE_SIZE, PortraitCrop.CASE_SIZE)


func _target_group_index() -> int:
	return GameState.active_group_index


func _target_hero_id() -> String:
	return hero.id if hero != null else ""


func _get_drag_data(_at_position: Vector2) -> Variant:
	if _creation_mode:
		return null
	if hero == null or hero.id.is_empty():
		return null
	var tex: Texture2D = null
	if portrait_image.visible and portrait_image.texture != null:
		tex = portrait_image.texture
	var preview: PanelContainer = DragPreviewHelper.make(
		_preview_size(), Color(0.28, 0.32, 0.36, 0.9), tex, hero.name
	)
	# set_drag_preview n'est valide que pendant un drag GUI actif.
	var vp := get_viewport()
	if vp != null and vp.gui_is_dragging():
		set_drag_preview(preview)
	else:
		# Appel direct (tests) : pas de preview, pas d'erreur moteur.
		preview.queue_free()
	return {"group_index": GameState.active_group_index, "hero_id": hero.id}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	if not payload.has("group_index") or not payload.has("hero_id"):
		return false
	var source_group: int = int(payload["group_index"])
	var source_hero_id: String = str(payload["hero_id"])
	var can := false
	if _creation_mode:
		var create_plan: String = GameState.plan_hero_drop(
			source_group, source_hero_id, GameState.NEW_GROUP_TARGET, ""
		)
		can = create_plan == "create"
	else:
		var target_group: int = _target_group_index()
		if GameState.are_groups_colocated(source_group, target_group):
			var plan: String = GameState.plan_hero_drop(
				source_group, source_hero_id, target_group, _target_hero_id()
			)
			can = plan != "noop"
	if can:
		_try_set_drop_hover()
	return can


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var payload: Dictionary = data
	if not payload.has("group_index") or not payload.has("hero_id"):
		return
	var source_group: int = int(payload["group_index"])
	var source_hero_id: String = str(payload["hero_id"])
	if _creation_mode:
		var create_plan: String = GameState.plan_hero_drop(
			source_group, source_hero_id, GameState.NEW_GROUP_TARGET, ""
		)
		if create_plan == "create":
			GameState.create_group_from_hero(source_group, source_hero_id)
		return
	var target_group: int = _target_group_index()
	var target_hero_id: String = _target_hero_id()
	var plan: String = GameState.plan_hero_drop(
		source_group, source_hero_id, target_group, target_hero_id
	)
	match plan:
		"reorder":
			GameState.move_hero_within_group(source_group, source_hero_id, slot_index)
		"transfer":
			GameState.transfer_hero(source_group, source_hero_id, target_group)
		"exchange":
			GameState.exchange_heroes(source_group, source_hero_id, target_group, target_hero_id)
		_:
			pass
