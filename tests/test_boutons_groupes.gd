extends SceneTree

const GARAMOND_PATH := "res://assets/fonts/eb-garamond-latin-500-normal.woff2"
const WINDOW_SIZE := Vector2i(1280, 720)
const MAX_GAP_PX := 24.0
const MIN_LEFT_EDGE_PX := 100.0
const TEST_SAVE := "user://test_boutons_groupes_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = WINDOW_SIZE
	await process_frame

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
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await process_frame

	_check_nodes_exist(main)
	_check_fonts(main)
	_check_layout(main)
	_check_drawer_no_fixed_add_remove(main)
	await _check_group_column_centering_and_status(main)
	await _check_leader_badges(main)
	_check_create_and_delete_empty(main)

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


func _resolve_font_path(font: Font) -> String:
	if font == null:
		return ""
	if font is FontVariation:
		return _resolve_font_path((font as FontVariation).base_font)
	var path: String = font.resource_path
	if path.is_empty() and font is FontFile:
		path = (font as FontFile).resource_path
	return path


func _check_nodes_exist(main: Control) -> void:
	if main.get_node_or_null("%GroupControls") != null:
		_ok("%GroupControls exists")
	else:
		_fail("%GroupControls exists")
	var manage: Button = main.get_node_or_null("%GroupManageButton") as Button
	if manage != null:
		_ok("%GroupManageButton exists")
	else:
		_fail("%GroupManageButton exists")
	if main.get_node_or_null("%AddGroupButton") == null:
		_ok("%AddGroupButton absent")
	else:
		_fail("%AddGroupButton absent")
	if main.get_node_or_null("%RemoveGroupButton") == null:
		_ok("%RemoveGroupButton absent")
	else:
		_fail("%RemoveGroupButton absent")
	var controls: Node = main.get_node_or_null("%GroupControls")
	if controls != null and manage != null and controls.get_child_count() == 1 and controls.get_child(0) == manage:
		_ok("%GroupManageButton unique dans %GroupControls")
	else:
		_fail("%GroupManageButton unique dans %GroupControls")


func _check_drawer_no_fixed_add_remove(main: Control) -> void:
	if main.get_node_or_null("%DrawerAddGroupButton") == null:
		_ok("%DrawerAddGroupButton absent")
	else:
		_fail("%DrawerAddGroupButton absent")
	if main.get_node_or_null("%DrawerRemoveGroupButton") == null:
		_ok("%DrawerRemoveGroupButton absent")
	else:
		_fail("%DrawerRemoveGroupButton absent")


func _check_create_and_delete_empty(main: Control) -> void:
	const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	_gs.call("add_hero_to_group", 0, GS_SCRIPT.Hero.new("btn_mate", "Mate"))
	var before: int = (_gs.get("player_groups") as Array).size()
	var new_idx: int = int(_gs.call("create_group_from_hero", 0, "btn_mate"))
	var after_create: int = (_gs.get("player_groups") as Array).size()
	if new_idx >= 0 and after_create == before + 1:
		_ok("création groupe via create_group_from_hero / demi-ligne (API) (%d -> %d)" % [before, after_create])
	else:
		_fail("création groupe via create_group_from_hero / demi-ligne (API) (%d -> %d)" % [before, after_create])

	_gs.call("add_group")
	var empty_index: int = (_gs.get("player_groups") as Array).size() - 1
	var refused_pop: bool = not bool(_gs.call("delete_empty_group", 0))
	var deleted: bool = bool(_gs.call("delete_empty_group", empty_index))
	if refused_pop and deleted:
		_ok("delete_empty_group : refuse peuplé, accepte vide")
	else:
		_fail("delete_empty_group : refuse peuplé, accepte vide")


func _check_fonts(main: Control) -> void:
	var btn: Button = main.get_node_or_null("%GroupManageButton") as Button
	if btn == null:
		_fail("%GroupManageButton font")
		return
	var path: String = _resolve_font_path(btn.get_theme_font("font"))
	if path == GARAMOND_PATH:
		_ok("%GroupManageButton font -> EB Garamond")
	else:
		_fail("%GroupManageButton font -> EB Garamond (got '%s')" % path)


func _check_layout(main: Control) -> void:
	var group_controls: Control = main.get_node_or_null("%GroupControls") as Control
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var next_turn: Control = main.get_node_or_null("%NextTurnButton") as Control
	if group_controls == null or portrait_row == null or next_turn == null:
		_fail("layout nodes present")
		return
	if portrait_row.get_child_count() < 1:
		_fail("PortraitSlot0 present")
		return

	var slot0: Control = portrait_row.get_child(0) as Control
	if slot0 == null or not slot0.visible:
		_fail("PortraitSlot0 visible at startup")
		return
	_ok("PortraitSlot0 visible at startup")

	var gc_rect: Rect2 = group_controls.get_global_rect()
	var slot_rect: Rect2 = slot0.get_global_rect()
	var row_rect: Rect2 = portrait_row.get_global_rect()
	var next_rect: Rect2 = next_turn.get_global_rect()

	var gap: float = slot_rect.position.x - (gc_rect.position.x + gc_rect.size.x)
	if gc_rect.position.x + gc_rect.size.x <= slot_rect.position.x and gap >= 0.0:
		_ok("GroupControls à gauche de PortraitSlot0 sans chevauchement")
	else:
		_fail(
			"GroupControls à gauche de PortraitSlot0 sans chevauchement (gc.right=%.1f slot.left=%.1f)"
			% [gc_rect.position.x + gc_rect.size.x, slot_rect.position.x]
		)

	if gap <= MAX_GAP_PX:
		_ok("écart horizontal GroupControls↔PortraitSlot0 <= %d px (%.1f)" % [int(MAX_GAP_PX), gap])
	else:
		_fail("écart horizontal GroupControls↔PortraitSlot0 <= %d px (got %.1f)" % [int(MAX_GAP_PX), gap])

	var gc_top: float = gc_rect.position.y
	var gc_bottom: float = gc_rect.position.y + gc_rect.size.y
	var slot_top: float = slot_rect.position.y
	var slot_bottom: float = slot_rect.position.y + slot_rect.size.y
	var overlap_top: float = maxf(gc_top, slot_top)
	var overlap_bottom: float = minf(gc_bottom, slot_bottom)
	var vertical_overlap: float = overlap_bottom - overlap_top
	var min_height: float = minf(gc_rect.size.y, slot_rect.size.y)
	if vertical_overlap >= min_height * 0.5:
		_ok("bande verticale GroupControls ∩ PortraitSlot0 (overlap=%.1f)" % vertical_overlap)
	else:
		_fail(
			"bande verticale GroupControls ∩ PortraitSlot0 (overlap=%.1f min_h=%.1f)"
			% [vertical_overlap, min_height]
		)

	if gc_rect.position.x > MIN_LEFT_EDGE_PX:
		_ok("GroupControls pas collé au bord gauche (left=%.1f)" % gc_rect.position.x)
	else:
		_fail("GroupControls pas collé au bord gauche (left=%.1f)" % gc_rect.position.x)

	if next_rect.position.x >= row_rect.position.x + row_rect.size.x:
		_ok("NextTurnButton à droite de PortraitRow")
	else:
		_fail(
			"NextTurnButton à droite de PortraitRow (next.left=%.1f row.right=%.1f)"
			% [next_rect.position.x, row_rect.position.x + row_rect.size.x]
		)


func _group_buttons(main: Control) -> Array[Button]:
	var out: Array[Button] = []
	var col: VBoxContainer = main.get_node_or_null("%GroupColumn") as VBoxContainer
	if col == null:
		return out
	for child in col.get_children():
		if child is Button:
			out.append(child as Button)
	return out


func _button_shows_zzz(button: Button) -> bool:
	for child in button.get_children():
		if child is Label and (child as Label).text == "Zzz":
			return true
	return false


func _await_layout() -> void:
	await process_frame
	await process_frame
	await process_frame


func _check_group_column_centering_and_status(main: Control) -> void:
	const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
	const CENTER_TOLERANCE_PX := 24.0

	_gs.call("restart_campaign")
	await _await_layout()

	var col: VBoxContainer = main.get_node_or_null("%GroupColumn") as VBoxContainer
	var upper: Control = main.get_node_or_null("RootMargin/RootVBox/UpperHBox") as Control
	if col == null or upper == null:
		_fail("GroupColumn / UpperHBox présents pour centrage")
		return
	if int(col.alignment) == 1:
		_ok("GroupColumn.alignment = CENTER")
	else:
		_fail("GroupColumn.alignment = CENTER (got %d)" % int(col.alignment))

	var buttons: Array[Button] = _group_buttons(main)
	if buttons.is_empty():
		_fail("boutons GroupColumn après restart")
		return

	var first: Button = buttons[0]
	var last: Button = buttons[buttons.size() - 1]
	var first_rect: Rect2 = first.get_global_rect()
	var last_rect: Rect2 = last.get_global_rect()
	var col_rect: Rect2 = col.get_global_rect()
	var stack_top: float = first_rect.position.y
	var stack_bottom: float = last_rect.position.y + last_rect.size.y
	var stack_center_y: float = (stack_top + stack_bottom) * 0.5
	var col_center_y: float = col_rect.position.y + col_rect.size.y * 0.5
	var delta: float = absf(stack_center_y - col_center_y)
	if delta <= CENTER_TOLERANCE_PX:
		_ok("centrage vertical pile boutons ≈ centre GroupColumn (Δ=%.1f)" % delta)
	else:
		_fail("centrage vertical pile boutons ≈ centre GroupColumn (Δ=%.1f tol=%d)" % [delta, int(CENTER_TOLERANCE_PX)])

	var top_gap: float = stack_top - col_rect.position.y
	if top_gap > 40.0:
		_ok("1er bouton nettement sous le haut de GroupColumn (gap=%.1f)" % top_gap)
	else:
		_fail("1er bouton nettement sous le haut de GroupColumn (gap=%.1f)" % top_gap)

	# (b) groupe neuf / idle → Zzz
	var idle_btn: Button = buttons[0]
	var idle_status: String = str(idle_btn.get_meta("status", ""))
	if idle_status == GS_SCRIPT.PlayerGroup.STATUS_IDLE and _button_shows_zzz(idle_btn):
		_ok("statut idle : meta idle + Label Zzz")
	else:
		_fail("statut idle : meta idle + Label Zzz (meta=%s zzz=%s)" % [idle_status, str(_button_shows_zzz(idle_btn))])

	# (c) déplacement
	_gs.call("set_group_moving", 0, true)
	await _await_layout()
	buttons = _group_buttons(main)
	idle_btn = buttons[0] if not buttons.is_empty() else null
	if idle_btn != null and str(idle_btn.get_meta("status", "")) == GS_SCRIPT.PlayerGroup.STATUS_MOVING and idle_btn.icon != null:
		_ok("statut moving : meta moving + icon déplacement")
	else:
		_fail("statut moving : meta moving + icon déplacement")

	# (d) combat seul
	_gs.call("set_group_moving", 0, false)
	_gs.call("set_group_in_combat", 0, true)
	await _await_layout()
	buttons = _group_buttons(main)
	idle_btn = buttons[0] if not buttons.is_empty() else null
	if idle_btn != null and str(idle_btn.get_meta("status", "")) == GS_SCRIPT.PlayerGroup.STATUS_COMBAT and idle_btn.icon != null:
		_ok("statut combat : meta combat + icon combat")
	else:
		_fail("statut combat : meta combat + icon combat")

	# (e) combat prioritaire si moving + combat
	_gs.call("set_group_moving", 0, true)
	_gs.call("set_group_in_combat", 0, true)
	await _await_layout()
	buttons = _group_buttons(main)
	idle_btn = buttons[0] if not buttons.is_empty() else null
	if idle_btn != null and str(idle_btn.get_meta("status", "")) == GS_SCRIPT.PlayerGroup.STATUS_COMBAT:
		_ok("priorité combat > déplacement")
	else:
		_fail("priorité combat > déplacement")

	# (f) retour idle → Zzz
	_gs.call("set_group_moving", 0, false)
	_gs.call("set_group_in_combat", 0, false)
	await _await_layout()
	buttons = _group_buttons(main)
	idle_btn = buttons[0] if not buttons.is_empty() else null
	if idle_btn != null and str(idle_btn.get_meta("status", "")) == GS_SCRIPT.PlayerGroup.STATUS_IDLE and _button_shows_zzz(idle_btn):
		_ok("retour idle : Label Zzz")
	else:
		_fail("retour idle : Label Zzz")

	# (g) clic sélectionne toujours le groupe
	_gs.call("add_group")
	await _await_layout()
	buttons = _group_buttons(main)
	if buttons.size() < 2:
		_fail("clic sélection : au moins 2 boutons")
		return
	var target: Button = buttons[1]
	target.pressed.emit()
	await process_frame
	if int(_gs.get("active_group_index")) == 1:
		_ok("clic bouton groupe sélectionne le groupe")
	else:
		_fail("clic bouton groupe sélectionne le groupe (active=%d)" % int(_gs.get("active_group_index")))


func _check_leader_badges(main: Control) -> void:
	const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")

	_gs.call("restart_campaign")
	await _await_layout()

	var buttons: Array[Button] = _group_buttons(main)
	var groups: Array = _gs.get("player_groups") as Array
	if buttons.is_empty() or groups.is_empty():
		_fail("LeaderBadge : boutons / groupes après restart")
		return

	var all_have_badge := true
	var portraits_match := true
	var layout_ok := true
	for i in range(buttons.size()):
		var btn: Button = buttons[i]
		var badge: Control = btn.get_node_or_null("LeaderBadge") as Control
		if badge == null:
			all_have_badge = false
			continue
		if int(badge.mouse_filter) != int(Control.MOUSE_FILTER_IGNORE):
			all_have_badge = false
		var portrait: TextureRect = badge.get_node_or_null("LeaderPortrait") as TextureRect
		if portrait == null:
			all_have_badge = false
		elif int(portrait.mouse_filter) != int(Control.MOUSE_FILTER_IGNORE):
			all_have_badge = false

		var group: Variant = groups[i] if i < groups.size() else null
		var expected_path: String = ""
		if group != null:
			var heroes: Array = group.heroes as Array
			if not heroes.is_empty() and heroes[0] != null:
				expected_path = str(heroes[0].portrait_path)
		var meta_path: String = str(badge.get_meta("leader_portrait_path", "MISSING"))
		if meta_path != expected_path:
			portraits_match = false
		if expected_path != "":
			var expected_atlas: AtlasTexture = PortraitCrop.atlas_for(expected_path)
			if portrait == null or portrait.texture != expected_atlas:
				portraits_match = false
		elif portrait != null and portrait.texture != null:
			portraits_match = false

		## Pastille dans la moitié gauche ; réserve d'espace (bord droit pastille <= milieu bouton).
		var btn_rect: Rect2 = btn.get_global_rect()
		var badge_rect: Rect2 = badge.get_global_rect()
		var btn_mid_x: float = btn_rect.position.x + btn_rect.size.x * 0.5
		if badge_rect.position.x + badge_rect.size.x > btn_mid_x + 1.0:
			layout_ok = false
		if badge_rect.position.x > btn_rect.position.x + btn_rect.size.x * 0.35:
			layout_ok = false

	if all_have_badge:
		_ok("chaque bouton groupe a LeaderBadge + LeaderPortrait (ignore clics)")
	else:
		_fail("chaque bouton groupe a LeaderBadge + LeaderPortrait (ignore clics)")

	if portraits_match:
		_ok("portrait pastille = chef heroes[0] (meta + texture PortraitCrop)")
	else:
		_fail("portrait pastille = chef heroes[0] (meta + texture PortraitCrop)")

	if layout_ok:
		_ok("pastille à gauche du texte sans chevauchement (moitié gauche)")
	else:
		_fail("pastille à gauche du texte sans chevauchement (moitié gauche)")

	## Changement de chef → pastille mise à jour.
	var gi0: int = 0
	_gs.call("add_hero_to_group", gi0, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi0, _gs.call("make_doublure_hero"))
	await _await_layout()
	groups = _gs.get("player_groups") as Array
	var g0: Variant = groups[0] if not groups.is_empty() else null
	if g0 == null or (g0.heroes as Array).size() < 2:
		_fail("changement chef : groupe 0 a au moins 2 héros")
	else:
		var old_leader_id: String = str(g0.heroes[0].id)
		var new_leader_id: String = str(g0.heroes[1].id)
		var new_leader_path: String = str(g0.heroes[1].portrait_path)
		var moved: bool = bool(_gs.call("move_hero_within_group", 0, new_leader_id, 0))
		await _await_layout()
		buttons = _group_buttons(main)
		groups = _gs.get("player_groups") as Array
		g0 = groups[0] if not groups.is_empty() else null
		var badge2: Control = buttons[0].get_node_or_null("LeaderBadge") as Control if not buttons.is_empty() else null
		var meta2: String = str(badge2.get_meta("leader_portrait_path", "")) if badge2 != null else ""
		var portrait2: TextureRect = badge2.get_node_or_null("LeaderPortrait") as TextureRect if badge2 != null else null
		var atlas2: AtlasTexture = PortraitCrop.atlas_for(new_leader_path)
		var chef_ok: bool = (
			moved
			and g0 != null
			and str(g0.heroes[0].id) == new_leader_id
			and str(g0.heroes[0].id) != old_leader_id
			and meta2 == new_leader_path
			and portrait2 != null
			and portrait2.texture == atlas2
		)
		if chef_ok:
			_ok("après move_hero_within_group(…, 0) pastille = nouveau chef")
		else:
			_fail(
				"après move_hero_within_group(…, 0) pastille = nouveau chef (moved=%s meta='%s' want='%s')"
				% [str(moved), meta2, new_leader_path]
			)

	## Groupe vide : pastille neutre, pas de crash.
	_gs.call("add_group")
	await _await_layout()
	buttons = _group_buttons(main)
	groups = _gs.get("player_groups") as Array
	var empty_idx: int = groups.size() - 1
	if empty_idx < 0 or empty_idx >= buttons.size():
		_fail("groupe vide : bouton présent")
		return
	var empty_group: Variant = groups[empty_idx]
	var empty_btn: Button = buttons[empty_idx]
	var empty_badge: Control = empty_btn.get_node_or_null("LeaderBadge") as Control
	var empty_heroes: Array = empty_group.heroes as Array if empty_group != null else []
	var empty_meta: String = str(empty_badge.get_meta("leader_portrait_path", "MISSING")) if empty_badge != null else "MISSING"
	var empty_portrait: TextureRect = empty_badge.get_node_or_null("LeaderPortrait") as TextureRect if empty_badge != null else null
	var empty_ok: bool = (
		empty_heroes.is_empty()
		and empty_badge != null
		and empty_meta == ""
		and empty_portrait != null
		and empty_portrait.texture == null
	)
	if empty_ok:
		_ok("groupe vide : LeaderBadge neutre (meta vide, sans texture)")
	else:
		_fail(
			"groupe vide : LeaderBadge neutre (heroes=%d badge=%s meta='%s' tex=%s)"
			% [
				empty_heroes.size(),
				str(empty_badge != null),
				empty_meta,
				str(empty_portrait.texture) if empty_portrait != null else "null",
			]
		)

	## Clic sur le bouton (pastille mouse_filter ignore) sélectionne le groupe.
	_gs.call("select_group", 0)
	await _await_layout()
	buttons = _group_buttons(main)
	if empty_idx < 0 or empty_idx >= buttons.size():
		_fail("clic pastille : bouton groupe vide après refresh")
		return
	buttons[empty_idx].pressed.emit()
	await process_frame
	if int(_gs.get("active_group_index")) == empty_idx:
		_ok("clic bouton (zone pastille) sélectionne le groupe vide")
	else:
		_fail("clic bouton (zone pastille) sélectionne le groupe vide (active=%d)" % int(_gs.get("active_group_index")))
