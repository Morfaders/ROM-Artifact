extends SceneTree

## Overlay de dilemme obligatoire en cartes + dilemme Escalier (mur 50 %).

const WINDOW_SIZE := Vector2i(1280, 720)
const HD_SIZE := Vector2i(1920, 1080)
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const DilemmaOverlayScript := preload("res://scripts/ui/dilemma_overlay.gd")
const CardFaceScript := preload("res://scripts/ui/card_face.gd")

const TEST_SAVE := "user://test_dilemma_overlay_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _set_viewport_size(WINDOW_SIZE)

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

	await _check_overlay_blocks_and_inspect()
	await _check_card_size_and_fit(WINDOW_SIZE, 248.0)
	await _check_card_size_and_fit(HD_SIZE, 260.0)
	await _check_title_below_location_header(WINDOW_SIZE, 76.0)
	await _check_title_below_location_header(HD_SIZE, 88.0)
	await _check_two_card_spacing(WINDOW_SIZE, 248.0)
	await _check_two_card_spacing(HD_SIZE, 260.0)
	await _check_slide_animation()
	await _set_viewport_size(WINDOW_SIZE)
	await _check_inspect_flow_before_confirm()
	_check_stairway_dilemma_triggers()
	_check_stairway_dilemma_skipped()
	_check_voyage_interrupted_by_wall()
	_check_voyage_proceeds_when_wall_fails()
	_check_voyage_proceeds_when_b00009_played()
	await _check_choose_flee()
	await _check_choose_combat()
	await _check_stairway_combat_end_transitions()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
		_gs.set("stairway_wall_break_force", -1)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)


func _finish() -> void:
	_cleanup()
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _hand_ids(step: Variant) -> Array:
	var ids: Array = []
	for c in LocationDecks.build_hand(step):
		if c != null:
			ids.append(str(c.id))
	return ids


func _has_id(ids: Array, card_id: String) -> bool:
	return ids.has(card_id)


func _dilemma_card(card_id: String) -> Variant:
	for c in LocationDecks.make_stairway_dilemma_cards():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _voyage_card() -> Variant:
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null and str(c.id) == "voyage":
			return c
	return LocationDecks.make_voyage("water_chamber")


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return null
	_main = packed.instantiate() as Control
	if _main == null:
		return null
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return _main


func _has_close_button(node: Node) -> bool:
	if node == null:
		return false
	## CardDetailPanel : × ramène à l'éventail, sans fermer le dilemme obligatoire.
	if str(node.name) == "CardDetailPanel":
		return false
	if node is Button:
		var label: String = str((node as Button).text).strip_edges().to_lower()
		var n: String = str(node.name).to_lower()
		if label == "x" or label == "fermer" or label == "annuler" or n.contains("close") or n.contains("cancel"):
			return true
	for child in node.get_children():
		if _has_close_button(child):
			return true
	return false


func _emit_escape(overlay: Control) -> void:
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	if overlay.has_method("_input"):
		overlay.call("_input", esc)


func _click_slot(overlay: Control, card_id: String) -> void:
	var slot: Control = overlay.find_child("DilemmaCard_%s" % card_id, true, false) as Control
	if slot == null:
		return
	var mb := InputEventMouseButton.new()
	mb.pressed = true
	mb.button_index = MOUSE_BUTTON_LEFT
	slot.gui_input.emit(mb)


func _finish_anim(overlay: Control) -> void:
	if overlay != null and overlay.has_method("finish_animation_for_test"):
		overlay.call("finish_animation_for_test")


func _set_viewport_size(size: Vector2i) -> void:
	root.content_scale_size = size
	root.size = size
	DisplayServer.window_set_size(size)
	await process_frame
	await process_frame


func _make_overlay() -> Control:
	var overlay: Control = DilemmaOverlayScript.new() as Control
	if overlay == null:
		return null
	root.add_child(overlay)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.offset_left = 0.0
	overlay.offset_top = 0.0
	overlay.offset_right = 0.0
	overlay.offset_bottom = 0.0
	return overlay


func _show_stairway_dilemma(overlay: Control, chosen_box: Array = []) -> void:
	var cards: Array = LocationDecks.make_stairway_dilemma_cards()
	if chosen_box.is_empty():
		overlay.call("show_dilemma", "The wall is collapsing!", cards)
	else:
		overlay.call(
			"show_dilemma",
			"The wall is collapsing!",
			cards,
			func(card: Variant) -> void:
				chosen_box[0] = card
		)


func _card_aabb(node: Control) -> Rect2:
	var xf: Transform2D = node.get_global_transform()
	var size: Vector2 = node.size
	var corners: Array[Vector2] = [
		xf * Vector2.ZERO,
		xf * Vector2(size.x, 0.0),
		xf * Vector2(size.x, size.y),
		xf * Vector2(0.0, size.y),
	]
	var min_p: Vector2 = corners[0]
	var max_p: Vector2 = corners[0]
	for p in corners:
		min_p.x = minf(min_p.x, p.x)
		min_p.y = minf(min_p.y, p.y)
		max_p.x = maxf(max_p.x, p.x)
		max_p.y = maxf(max_p.y, p.y)
	return Rect2(min_p, max_p - min_p)


func _check_overlay_blocks_and_inspect() -> void:
	var overlay: Control = _make_overlay()
	if overlay == null:
		_fail("instantiate DilemmaOverlay")
		return
	await process_frame
	var chosen_box: Array = [null]
	_show_stairway_dilemma(overlay, chosen_box)
	await process_frame
	await process_frame

	var filter_ok: bool = overlay.mouse_filter == Control.MOUSE_FILTER_STOP
	var veil: ColorRect = overlay.get_node_or_null("Veil") as ColorRect
	var veil_ok: bool = veil != null and veil.mouse_filter == Control.MOUSE_FILTER_STOP
	var no_close: bool = not _has_close_button(overlay)
	var open_ok: bool = overlay.has_method("is_dilemma_open") and bool(overlay.call("is_dilemma_open"))
	var shown: Array = overlay.call("get_displayed_cards") as Array if overlay.has_method("get_displayed_cards") else []
	var faces: Array = overlay.find_children("CardFace", "", true, false)
	var face_ok: bool = faces.size() >= 2
	for face in faces:
		if face.get_script() != CardFaceScript and not face.has_method("get_card"):
			face_ok = false
	var title: Label = overlay.find_child("TitleLabel", true, false) as Label
	var subtitle: Label = overlay.find_child("SubtitleLabel", true, false) as Label
	var title_ok: bool = (
		title != null
		and title.text == "The wall is collapsing!"
		and subtitle != null
		and subtitle.text == "Mandatory choice"
	)
	if filter_ok and veil_ok and no_close and open_ok and shown.size() == 2 and face_ok and title_ok:
		_ok("overlay : bloque, sans fermeture, CardFace + titre")
	else:
		_fail(
			"overlay : bloque/fermeture/CardFace (filter=%s veil=%s close=%s open=%s cards=%d faces=%d title=%s)"
			% [filter_ok, veil_ok, no_close, open_ok, shown.size(), faces.size(), title_ok]
		)

	var left: Control = overlay.find_child("DilemmaCard_C00020", true, false) as Control
	var right: Control = overlay.find_child("DilemmaCard_C00021", true, false) as Control
	var rot_ok := false
	if left != null and right != null:
		rot_ok = (
			left.rotation_degrees < -1.0
			and right.rotation_degrees > 1.0
			and absf(left.rotation_degrees + right.rotation_degrees) < 0.5
		)
	if rot_ok:
		_ok("overlay : éventail (rotations opposées)")
	else:
		_fail(
			"overlay : éventail (rot L=%s R=%s)"
			% [
				str(left.rotation_degrees) if left != null else "null",
				str(right.rotation_degrees) if right != null else "null",
			]
		)

	_emit_escape(overlay)
	await process_frame
	if bool(overlay.call("is_dilemma_open")) and not bool(overlay.call("is_inspecting_card")):
		_ok("overlay : Escape / ui_cancel ne ferme pas l'éventail")
	else:
		_fail("overlay : Escape / ui_cancel ne ferme pas l'éventail")

	_click_slot(overlay, "C00021")
	await process_frame
	_finish_anim(overlay)
	await process_frame
	var inspected: Variant = overlay.call("get_inspected_card") if overlay.has_method("get_inspected_card") else null
	var inspecting: bool = overlay.has_method("is_inspecting_card") and bool(overlay.call("is_inspecting_card"))
	var desc: Label = overlay.find_child("DescriptionLabel", true, false) as Label
	var desc_ok: bool = desc != null and str(desc.text).strip_edges() != ""
	var still_open: bool = bool(overlay.call("is_dilemma_open"))
	var not_chosen: bool = chosen_box[0] == null
	if inspecting and inspected != null and str((inspected as CardData).id) == "C00021" and desc_ok and still_open and not_chosen:
		_ok("overlay : clic Fuite ouvre la fiche sans valider")
	else:
		_fail(
			"overlay : clic Fuite inspection (inspecting=%s id=%s desc=%s open=%s chosen=%s)"
			% [inspecting, str((inspected as CardData).id) if inspected != null else "null", desc_ok, still_open, chosen_box[0]]
		)

	if is_instance_valid(overlay):
		overlay.queue_free()
	await process_frame


func _check_card_size_and_fit(vp: Vector2i, min_w: float) -> void:
	await _set_viewport_size(vp)
	var overlay: Control = _make_overlay()
	if overlay == null:
		_fail("taille cartes : instantiate")
		return
	await process_frame
	_show_stairway_dilemma(overlay)
	await process_frame
	await process_frame
	await process_frame
	var display: Vector2 = overlay.call("get_card_display_size") as Vector2 if overlay.has_method("get_card_display_size") else Vector2.ZERO
	var size_ok: bool = display.x + 0.01 >= min_w
	var fit_ok := true
	var bounds := Rect2(Vector2.ZERO, Vector2(vp))
	for card_id in ["C00020", "C00021"]:
		var slot: Control = overlay.find_child("DilemmaCard_%s" % card_id, true, false) as Control
		if slot == null:
			fit_ok = false
			continue
		if slot.size.x + 0.01 < min_w:
			size_ok = false
		var aabb: Rect2 = _card_aabb(slot)
		if (
			aabb.position.x < bounds.position.x - 1.0
			or aabb.position.y < bounds.position.y - 1.0
			or aabb.position.x + aabb.size.x > bounds.position.x + bounds.size.x + 1.0
			or aabb.position.y + aabb.size.y > bounds.position.y + bounds.size.y + 1.0
		):
			fit_ok = false
	if size_ok and fit_ok:
		_ok("overlay : cartes >= %.0f px en %dx%d sans dépassement" % [min_w, vp.x, vp.y])
	else:
		_fail(
			"overlay : taille/fit %dx%d (display=%.1fx%.1f size_ok=%s fit_ok=%s)"
			% [vp.x, vp.y, display.x, display.y, size_ok, fit_ok]
		)
	if is_instance_valid(overlay):
		overlay.queue_free()
	await process_frame


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _check_title_below_location_header(vp: Vector2i, min_title_y: float) -> void:
	await _set_viewport_size(vp)
	var overlay: Control = _make_overlay()
	if overlay == null:
		_fail("titre dilemme : instantiate")
		return
	await process_frame
	_show_stairway_dilemma(overlay)
	await process_frame
	await process_frame
	await process_frame
	var title: Label = overlay.find_child("TitleLabel", true, false) as Label
	var subtitle: Label = overlay.find_child("SubtitleLabel", true, false) as Label
	var title_y: float = title.position.y if title != null else -1.0
	var title_ok: bool = title != null and title_y + 0.01 >= min_title_y
	var cards_ok := true
	var header_bottom: float = 0.0
	if title != null:
		header_bottom = title.position.y + title.size.y
	if subtitle != null:
		header_bottom = maxf(header_bottom, subtitle.position.y + subtitle.size.y)
	for card_id in ["C00020", "C00021"]:
		var slot: Control = overlay.find_child("DilemmaCard_%s" % card_id, true, false) as Control
		if slot == null:
			cards_ok = false
			continue
		var aabb: Rect2 = _card_aabb(slot)
		if aabb.position.y + 0.5 < header_bottom:
			cards_ok = false
		if title != null and _rects_overlap(aabb, title.get_global_rect()):
			cards_ok = false
		if subtitle != null and _rects_overlap(aabb, subtitle.get_global_rect()):
			cards_ok = false
	if title_ok and cards_ok:
		_ok("overlay : titre sous l'en-tête lieu et au-dessus des cartes en %dx%d" % [vp.x, vp.y])
	else:
		_fail(
			"overlay : titre/cartes %dx%d (title_y=%.1f min=%.1f header_bottom=%.1f cards_ok=%s)"
			% [vp.x, vp.y, title_y, min_title_y, header_bottom, cards_ok]
		)
	if is_instance_valid(overlay):
		overlay.queue_free()
	await process_frame


func _check_two_card_spacing(vp: Vector2i, min_w: float) -> void:
	await _set_viewport_size(vp)
	var overlay: Control = _make_overlay()
	if overlay == null:
		_fail("écart cartes : instantiate")
		return
	await process_frame
	_show_stairway_dilemma(overlay)
	await process_frame
	await process_frame
	await process_frame
	var left: Control = overlay.find_child("DilemmaCard_C00020", true, false) as Control
	var right: Control = overlay.find_child("DilemmaCard_C00021", true, false) as Control
	var display: Vector2 = overlay.call("get_card_display_size") as Vector2 if overlay.has_method("get_card_display_size") else Vector2.ZERO
	var size_ok: bool = display.x + 0.01 >= min_w
	var gap_ok := false
	var portrait_ok := false
	var portrait_top: float = float(vp.y) - 110.0
	if left != null and right != null:
		if left.size.x + 0.01 < min_w or right.size.x + 0.01 < min_w:
			size_ok = false
		var aabb_l: Rect2 = _card_aabb(left)
		var aabb_r: Rect2 = _card_aabb(right)
		gap_ok = not aabb_l.intersects(aabb_r) and aabb_r.position.x + 0.5 >= aabb_l.position.x + aabb_l.size.x
		portrait_ok = (
			aabb_l.position.y + aabb_l.size.y <= portrait_top + 1.0
			and aabb_r.position.y + aabb_r.size.y <= portrait_top + 1.0
		)
	if size_ok and gap_ok and portrait_ok:
		_ok("overlay : 2 cartes écartées sans chevauchement en %dx%d" % [vp.x, vp.y])
	else:
		_fail(
			"overlay : écart 2 cartes %dx%d (size_ok=%s gap_ok=%s portrait_ok=%s display=%.1f)"
			% [vp.x, vp.y, size_ok, gap_ok, portrait_ok, display.x]
		)
	if is_instance_valid(overlay):
		overlay.queue_free()
	await process_frame


func _check_slide_animation() -> void:
	root.size = WINDOW_SIZE
	await process_frame
	var overlay: Control = _make_overlay()
	if overlay == null:
		_fail("animation : instantiate")
		return
	await process_frame
	var chosen_box: Array = [null]
	_show_stairway_dilemma(overlay, chosen_box)
	await process_frame
	await process_frame

	_click_slot(overlay, "C00020")
	await process_frame
	var slide_out_started: bool = (
		bool(overlay.call("is_dilemma_open"))
		and bool(overlay.call("is_inspecting_card"))
		and overlay.has_method("is_animating")
		and bool(overlay.call("is_animating"))
		and overlay.has_method("is_description_visible")
		and not bool(overlay.call("is_description_visible"))
	)
	if slide_out_started:
		_ok("animation : clic carte démarre le slide-out (Temps 1, fiche encore masquée)")
	else:
		_fail(
			"animation : slide-out (open=%s inspect=%s anim=%s desc=%s)"
			% [
				str(overlay.call("is_dilemma_open")),
				str(overlay.call("is_inspecting_card")),
				str(overlay.call("is_animating")) if overlay.has_method("is_animating") else "na",
				str(overlay.call("is_description_visible")) if overlay.has_method("is_description_visible") else "na",
			]
		)

	_finish_anim(overlay)
	await process_frame
	var slide_out_done: bool = (
		bool(overlay.call("is_inspecting_card"))
		and overlay.has_method("is_card_in_place")
		and bool(overlay.call("is_card_in_place"))
		and bool(overlay.call("is_description_visible"))
		and chosen_box[0] == null
		and bool(overlay.call("is_dilemma_open"))
	)
	if slide_out_done:
		_ok("animation : finish_animation_for_test ouvre la fiche sans valider")
	else:
		_fail("animation : état ouvert après finish_animation_for_test")

	if overlay.has_method("back_to_fan"):
		overlay.call("back_to_fan")
	await process_frame
	var returning: bool = (
		bool(overlay.call("is_dilemma_open"))
		and overlay.has_method("is_returning")
		and bool(overlay.call("is_returning"))
	)
	if returning:
		_ok("animation : Retour démarre le slide-back")
	else:
		_fail("animation : Retour démarre le slide-back")

	_finish_anim(overlay)
	await process_frame
	var left: Control = overlay.find_child("DilemmaCard_C00020", true, false) as Control
	var fan_root: Control = overlay.get_node_or_null("FanRoot") as Control
	var restored: bool = (
		bool(overlay.call("is_dilemma_open"))
		and not bool(overlay.call("is_inspecting_card"))
		and not bool(overlay.call("is_returning"))
		and fan_root != null
		and fan_root.visible
		and left != null
		and left.visible
		and left.mouse_filter == Control.MOUSE_FILTER_STOP
		and chosen_box[0] == null
	)
	if restored:
		_ok("animation : slide-back restaure l'éventail et l'interaction")
	else:
		_fail("animation : slide-back restaure l'éventail et l'interaction")

	_click_slot(overlay, "C00021")
	await process_frame
	_finish_anim(overlay)
	_emit_escape(overlay)
	await process_frame
	var esc_returning: bool = bool(overlay.call("is_dilemma_open")) and bool(overlay.call("is_returning"))
	_finish_anim(overlay)
	await process_frame
	var esc_restored: bool = (
		esc_returning
		and bool(overlay.call("is_dilemma_open"))
		and not bool(overlay.call("is_inspecting_card"))
		and chosen_box[0] == null
	)
	if esc_restored:
		_ok("animation : Escape en fiche revient à l'éventail sans fermer le dilemme")
	else:
		_fail(
			"animation : Escape fiche (returning=%s open=%s inspect=%s)"
			% [esc_returning, str(overlay.call("is_dilemma_open")), str(overlay.call("is_inspecting_card"))]
		)

	_emit_escape(overlay)
	await process_frame
	if bool(overlay.call("is_dilemma_open")) and not bool(overlay.call("is_inspecting_card")):
		_ok("animation : Escape en éventail ne ferme pas le dilemme obligatoire")
	else:
		_fail("animation : Escape en éventail ne ferme pas le dilemme obligatoire")

	if is_instance_valid(overlay):
		overlay.queue_free()
	await process_frame


func _check_inspect_flow_before_confirm() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	var main: Control = _ensure_main()
	for _i in range(6):
		await process_frame
	_gs.call("resolve_turn")
	for _j in range(6):
		await process_frame
	var overlay: Control = main.get("_dilemma_overlay") as Control if main != null else null
	if overlay == null or not is_instance_valid(overlay):
		_fail("inspection : overlay dilemme absent")
		return

	_click_slot(overlay, "C00021")
	await process_frame
	_finish_anim(overlay)
	await process_frame
	var step_after_click: int = int(_gs.get("current_step"))
	var desc: Label = overlay.find_child("DescriptionLabel", true, false) as Label
	var click_ok: bool = (
		bool(overlay.call("is_dilemma_open"))
		and bool(overlay.call("is_inspecting_card"))
		and overlay.call("get_inspected_card") != null
		and str((overlay.call("get_inspected_card") as CardData).id) == "C00021"
		and desc != null
		and str(desc.text).find("alternative to combat") >= 0
		and not bool(_gs.get("stairway_combat_fled"))
		and step_after_click == int(_gs.Step.STAIRWAY)
	)
	if click_ok:
		_ok("inspection Fuite : fiche ouverte, STAIRWAY inchangé")
	else:
		_fail(
			"inspection Fuite (open=%s inspect=%s fled=%s step=%s desc=%s)"
			% [
				str(overlay.call("is_dilemma_open")),
				str(overlay.call("is_inspecting_card")),
				str(_gs.get("stairway_combat_fled")),
				str(step_after_click),
				str(desc.text) if desc != null else "null",
			]
		)

	if overlay.has_method("back_to_fan"):
		overlay.call("back_to_fan")
	_finish_anim(overlay)
	await process_frame
	var back_ok: bool = (
		bool(overlay.call("is_dilemma_open"))
		and not bool(overlay.call("is_inspecting_card"))
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
	)
	if back_ok:
		_ok("Retour : éventail, overlay ouvert, STAIRWAY")
	else:
		_fail("Retour : éventail / overlay / STAIRWAY")

	_click_slot(overlay, "C00021")
	await process_frame
	_finish_anim(overlay)
	_emit_escape(overlay)
	_finish_anim(overlay)
	await process_frame
	var esc_detail_ok: bool = (
		bool(overlay.call("is_dilemma_open"))
		and not bool(overlay.call("is_inspecting_card"))
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
	)
	if esc_detail_ok:
		_ok("Escape en vue détail : retour éventail, dilemme toujours ouvert")
	else:
		_fail("Escape en vue détail : retour éventail")

	_emit_escape(overlay)
	await process_frame
	if bool(overlay.call("is_dilemma_open")) and not bool(overlay.call("is_inspecting_card")):
		_ok("Escape en mode éventail : consommé, overlay ouvert")
	else:
		_fail("Escape en mode éventail : consommé, overlay ouvert")

	_click_slot(overlay, "C00021")
	await process_frame
	_finish_anim(overlay)
	await process_frame
	if overlay.has_method("confirm_inspected_card"):
		overlay.call("confirm_inspected_card")
	else:
		var choose: Button = overlay.find_child("ChooseButton", true, false) as Button
		if choose == null:
			choose = overlay.find_child("ActionButton", true, false) as Button
		if choose != null:
			choose.pressed.emit()
	for _k in range(8):
		await process_frame
	var overlay_after: Control = main.get("_dilemma_overlay") as Control if main != null else null
	var closed: bool = (
		overlay_after == null
		or not is_instance_valid(overlay_after)
		or (
			overlay_after.has_method("is_dilemma_open")
			and not bool(overlay_after.call("is_dilemma_open"))
		)
	)
	var confirm_ok: bool = (
		bool(_gs.get("stairway_combat_fled"))
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and closed
	)
	if confirm_ok:
		_ok("Choisir Fuite : fled + WATER_CHAMBER + overlay fermé")
	else:
		_fail(
			"Choisir Fuite (fled=%s step=%s closed=%s)"
			% [str(_gs.get("stairway_combat_fled")), str(_gs.get("current_step")), closed]
		)


func _prep_stairway() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)


func _check_stairway_dilemma_triggers() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	var result: Dictionary = _gs.call("resolve_turn") as Dictionary
	var ids: Array = _hand_ids(_gs.Step.STAIRWAY)
	var pending: Dictionary = {}
	if _gs.has_method("get_pending_dilemma"):
		pending = _gs.call("get_pending_dilemma") as Dictionary
	var cards: Array = pending.get("cards", []) as Array
	var card_ids: Array = []
	for c in cards:
		if c != null:
			card_ids.append(str(c.id))
	var ok := (
		bool(result.get("dilemma_pending", false))
		and bool(_gs.call("has_pending_dilemma"))
		and str(pending.get("title", "")) == "The wall is collapsing!"
		and card_ids.has("C00020")
		and card_ids.has("C00021")
		and not _has_id(ids, "C00020")
		and not _has_id(ids, "C00021")
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
	)
	if ok:
		_ok("Escalier : tirage 50 % réussi → dilemme C00020/C00021 hors main")
	else:
		_fail(
			"Escalier : dilemme déclenché (pending=%s title=%s cards=%s hand=%s step=%s)"
			% [str(result.get("dilemma_pending", false)), str(pending.get("title", "")), str(card_ids), str(ids), str(_gs.get("current_step"))]
		)
	var blocked: Dictionary = _gs.call("resolve_turn") as Dictionary
	if bool(blocked.get("dilemma_pending", false)) and not bool(blocked.get("food_done", true)):
		_ok("resolve_turn bloqué tant que le dilemme est ouvert")
	else:
		_fail("resolve_turn bloqué tant que le dilemme est ouvert (got %s)" % str(blocked))


func _check_stairway_dilemma_skipped() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 0)
	var r_fail: Dictionary = _gs.call("resolve_turn") as Dictionary
	if not bool(r_fail.get("dilemma_pending", false)) and not bool(_gs.call("has_pending_dilemma")):
		_ok("Escalier : tirage 50 % échoué → pas de dilemme")
	else:
		_fail("Escalier : tirage 50 % échoué → pas de dilemme")

	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	var niches: Variant = null
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null and str(c.id) == "fouille_niches":
			niches = c
			break
	_gs.call("activate_card", niches)
	var r_b09: Dictionary = _gs.call("resolve_turn") as Dictionary
	if not bool(r_b09.get("dilemma_pending", false)) and not bool(_gs.call("has_pending_dilemma")):
		_ok("Escalier : B00009 jouée → pas de dilemme")
	else:
		_fail("Escalier : B00009 jouée → pas de dilemme")


func _unlock_voyage() -> void:
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	else:
		_gs.set("combat_ended_at_current_location", true)


func _select_voyage() -> bool:
	_unlock_voyage()
	var voyage: Variant = _voyage_card()
	if voyage == null:
		return false
	var sel: Dictionary = _gs.call("select_pending_group_action", voyage) as Dictionary
	return bool(sel.get("ok", false))


func _check_voyage_interrupted_by_wall() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	if not _select_voyage():
		_fail("Voyage + mur : sélection Voyage")
		return
	var result: Dictionary = _gs.call("resolve_turn") as Dictionary
	var pending: Dictionary = _gs.call("get_pending_dilemma") as Dictionary
	var cards: Array = pending.get("cards", []) as Array
	var card_ids: Array = []
	for c in cards:
		if c != null:
			card_ids.append(str(c.id))
	var still_pending_voyage: bool = bool(_gs.call("has_pending_group_action"))
	var ok := (
		int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and bool(result.get("dilemma_pending", false))
		and bool(_gs.call("has_pending_dilemma"))
		and card_ids.has("C00020")
		and card_ids.has("C00021")
		and not still_pending_voyage
		and bool(_gs.get("stairway_turn_passed"))
	)
	if ok:
		_ok("Voyage + mur 50 % : départ interrompu, STAIRWAY, dilemme C00020/C00021")
	else:
		_fail(
			"Voyage + mur 50 % (step=%s dilemma=%s cards=%s pending_action=%s passed=%s)"
			% [
				str(_gs.get("current_step")),
				str(result.get("dilemma_pending", false)),
				str(card_ids),
				still_pending_voyage,
				str(_gs.get("stairway_turn_passed")),
			]
		)


func _check_voyage_proceeds_when_wall_fails() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 0)
	if not _select_voyage():
		_fail("Voyage + mur échoué : sélection Voyage")
		return
	_gs.call("resolve_turn")
	if (
		int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and not bool(_gs.call("has_pending_dilemma"))
	):
		_ok("Voyage + tirage échoué → WATER_CHAMBER")
	else:
		_fail(
			"Voyage + tirage échoué (step=%s dilemma=%s)"
			% [str(_gs.get("current_step")), str(_gs.call("has_pending_dilemma"))]
		)


func _check_voyage_proceeds_when_b00009_played() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	var niches: Variant = null
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null and str(c.id) == "fouille_niches":
			niches = c
			break
	_gs.call("activate_card", niches)
	## Tour après B00009 : le mur ne se déclenche plus ; Voyage peut quitter.
	_gs.call("resolve_turn")
	if not _select_voyage():
		_fail("Voyage après B00009 : sélection Voyage")
		return
	_gs.call("resolve_turn")
	if (
		int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and not bool(_gs.call("has_pending_dilemma"))
	):
		_ok("Voyage après B00009 → WATER_CHAMBER")
	else:
		_fail(
			"Voyage après B00009 (step=%s dilemma=%s)"
			% [str(_gs.get("current_step")), str(_gs.call("has_pending_dilemma"))]
		)


func _check_choose_flee() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	var main: Control = _ensure_main()
	for _i in range(6):
		await process_frame
	_gs.call("resolve_turn")
	for _j in range(6):
		await process_frame
	var overlay: Control = main.get("_dilemma_overlay") as Control if main != null else null
	if overlay == null or not is_instance_valid(overlay):
		if main != null and main.has_method("show_dilemma_overlay"):
			overlay = main.call(
				"show_dilemma_overlay",
				"The wall is collapsing!",
				LocationDecks.make_stairway_dilemma_cards()
			) as Control
	var flee: Variant = _dilemma_card("C00021")
	if overlay != null and overlay.has_method("choose_card"):
		overlay.call("choose_card", flee)
	else:
		_gs.call("resolve_dilemma_choice", flee)
	for _k in range(6):
		await process_frame
	var overlay_after: Control = main.get("_dilemma_overlay") as Control if main != null else null
	var closed: bool = (
		overlay_after == null
		or not is_instance_valid(overlay_after)
		or (
			overlay_after.has_method("is_dilemma_open")
			and not bool(overlay_after.call("is_dilemma_open"))
		)
	)
	if (
		bool(_gs.get("stairway_combat_fled"))
		and closed
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
	):
		_ok("dilemme Fuite : stairway_combat_fled + WATER_CHAMBER + overlay fermé")
	else:
		_fail(
			"dilemme Fuite (fled=%s closed=%s overlay=%s step=%s)"
			% [
				str(_gs.get("stairway_combat_fled")),
				closed,
				overlay_after,
				str(_gs.get("current_step")),
			]
		)


func _check_choose_combat() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	var main: Control = _ensure_main()
	for _i in range(6):
		await process_frame
	var started_box: Array = [0, ""]
	var cb := func(info: Dictionary) -> void:
		started_box[0] = int(started_box[0]) + 1
		started_box[1] = str(info.get("card_id", ""))
	if not _gs.combat_started.is_connected(cb):
		_gs.combat_started.connect(cb)
	_gs.call("resolve_turn")
	for _j in range(6):
		await process_frame
	var overlay: Control = main.get("_dilemma_overlay") as Control if main != null else null
	var combat: Variant = _dilemma_card("C00020")
	if overlay != null and overlay.has_method("choose_card"):
		overlay.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	for _k in range(6):
		await process_frame
	if _gs.combat_started.is_connected(cb):
		_gs.combat_started.disconnect(cb)
	var overlay_after: Control = main.get("_dilemma_overlay") as Control if main != null else null
	var closed: bool = (
		overlay_after == null
		or not is_instance_valid(overlay_after)
		or (
			overlay_after.has_method("is_dilemma_open")
			and not bool(overlay_after.call("is_dilemma_open"))
		)
	)
	var used: bool = bool(_gs.call("was_card_used", "C00020"))
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var has_squelette: bool = _combat_has_enemy_named(last, "Skeleton")
	var pending_cleared: bool = not bool(_gs.call("has_pending_dilemma"))
	var combat_overlay: Control = main.get("_combat_overlay") as Control if main != null else null
	var combat_open: bool = (
		combat_overlay != null
		and is_instance_valid(combat_overlay)
		and combat_overlay.visible
	)
	var dilemma_still_open: bool = overlay_after != null and is_instance_valid(overlay_after) and (
		not overlay_after.has_method("is_dilemma_open")
		or bool(overlay_after.call("is_dilemma_open"))
	)
	var hands_hidden: bool = _card_hands_hidden(main)
	if (
		int(started_box[0]) >= 1
		and str(started_box[1]) == "C00020"
		and used
		and closed
		and pending_cleared
		and last != null
		and not last.is_empty()
		and has_squelette
		and combat_open
		and not dilemma_still_open
		and hands_hidden
	):
		_ok("dilemme Combat : combat_result Squelette + CombatOverlay, dilemme fermé")
	else:
		_fail(
			"dilemme Combat (started=%s id=%s used=%s closed=%s pending=%s last_empty=%s squelette=%s combat=%s dilemma_open=%s hands_hidden=%s)"
			% [
				str(started_box[0]),
				str(started_box[1]),
				used,
				closed,
				str(not pending_cleared),
				str(last == null or last.is_empty()),
				has_squelette,
				combat_open,
				dilemma_still_open,
				hands_hidden,
			]
		)

	## resolve_dilemma_choice : combat_result non vide + dilemme vidé.
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	var combat_card: Variant = _dilemma_card("C00020")
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat_card) as Dictionary
	var cr: Dictionary = resolved.get("combat_result", {}) as Dictionary
	var resolve_ok: bool = (
		bool(resolved.get("ok", false))
		and not cr.is_empty()
		and _combat_has_enemy_named(cr, "Skeleton")
		and not bool(_gs.call("has_pending_dilemma"))
	)
	if resolve_ok:
		_ok("resolve_dilemma_choice C00020 : combat_result Squelette, dilemme vidé")
	else:
		_fail(
			"resolve_dilemma_choice C00020 (ok=%s empty=%s squelette=%s pending=%s)"
			% [
				str(resolved.get("ok", false)),
				str(cr.is_empty()),
				_combat_has_enemy_named(cr, "Skeleton"),
				str(_gs.call("has_pending_dilemma")),
			]
		)


func _combat_has_enemy_named(result: Dictionary, enemy_name: String) -> bool:
	if result == null or result.is_empty():
		return false
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("team", "")) == "enemy" and str(snap.get("name", "")) == enemy_name:
			return true
	return false


func _card_hands_hidden(main: Control) -> bool:
	if main == null:
		return false
	var found := false
	var hidden := true
	var stack: Array = [main]
	while not stack.is_empty():
		var node: Node = stack.pop_back() as Node
		if node == null:
			continue
		if str(node.name) == "CardHand" and node is CanvasItem:
			found = true
			if (node as CanvasItem).visible:
				hidden = false
		for child in node.get_children():
			stack.append(child)
	return found and hidden


func _current_location_script(main: Control) -> String:
	if main == null:
		return ""
	var host: Control = main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() <= 0:
		return ""
	var loc: Node = host.get_child(0)
	if loc == null or loc.get_script() == null:
		return ""
	return str(loc.get_script().resource_path)


func _background_path(main: Control) -> String:
	if main == null:
		return ""
	var bg: TextureRect = main.get_node_or_null("%BackgroundImage") as TextureRect
	if bg == null or bg.texture == null:
		return ""
	return str(bg.texture.resource_path)


func _buff_heroes_for_victory() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = int(hero_entry.max_hp)
		if hero_entry.stats is Dictionary:
			hero_entry.stats["force"] = 400.0
			hero_entry.stats["initiative"] = 300.0
			hero_entry.stats["dexterite"] = 80.0


func _prep_heroes_for_flee() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = 1
		if hero_entry.stats is Dictionary:
			hero_entry.stats["initiative"] = 400.0
			hero_entry.stats["dexterite"] = 90.0


func _party_fled(result: Dictionary) -> bool:
	var any_fled := false
	var any_active := false
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("team", "")) != "ally":
			continue
		if bool(snap.get("fled", false)):
			any_fled = true
		elif int(snap.get("hp", 0)) > 0 and bool(snap.get("alive", true)):
			any_active = true
	return any_fled and not any_active


func _close_combat_overlay(main: Control) -> void:
	var overlay: Control = main.get("_combat_overlay") as Control if main != null else null
	if overlay == null or not is_instance_valid(overlay):
		return
	if overlay.has_method("skip_to_end"):
		overlay.call("skip_to_end")
	for _i in range(8):
		await process_frame
	var cont: Button = overlay.find_child("ContinueButton", true, false) as Button
	if cont != null:
		cont.pressed.emit()
	for _j in range(8):
		await process_frame


func _open_stairway_dilemma_ui(main: Control) -> Control:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	for _i in range(6):
		await process_frame
	var overlay: Control = main.get("_dilemma_overlay") as Control if main != null else null
	if overlay == null or not is_instance_valid(overlay):
		if main != null and main.has_method("show_dilemma_overlay"):
			overlay = main.call(
				"show_dilemma_overlay",
				"The wall is collapsing!",
				LocationDecks.make_stairway_dilemma_cards()
			) as Control
	return overlay


func _check_stairway_combat_end_transitions() -> void:
	var main: Control = _ensure_main()
	for _ready_i in range(6):
		await process_frame

	## Victoire : overlay d'abord, puis Salle d'eau.
	var dilemma: Control = await _open_stairway_dilemma_ui(main)
	_buff_heroes_for_victory()
	var combat: Variant = _dilemma_card("C00020")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	for _k in range(8):
		await process_frame
	var combat_overlay: Control = main.get("_combat_overlay") as Control if main != null else null
	var overlay_open: bool = combat_overlay != null and is_instance_valid(combat_overlay)
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var reason: String = str(last.get("end_reason", "")) if last != null else ""
	var scene_during: String = _current_location_script(main)
	var bg_during: String = _background_path(main)
	if (
		overlay_open
		and (reason == "allies_won" or reason == "heroes_won")
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and scene_during.ends_with("stairway.gd")
		and bg_during == "res://assets/backgrounds/escalier.jpg"
	):
		_ok("victoire Escalier : overlay encore ouvert, état WATER_CHAMBER, scène Escalier")
	else:
		_fail(
			"victoire Escalier overlay (open=%s reason=%s step=%s scene=%s bg=%s)"
			% [overlay_open, reason, str(_gs.get("current_step")), scene_during, bg_during]
		)
	await _close_combat_overlay(main)
	var overlay_after: Control = main.get("_combat_overlay") as Control if main != null else null
	var closed: bool = overlay_after == null or not is_instance_valid(overlay_after)
	var scene_after: String = _current_location_script(main)
	var bg_after: String = _background_path(main)
	var next_turn: Dictionary = _gs.call("resolve_turn") as Dictionary
	if (
		closed
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and scene_after.ends_with("water_chamber.gd")
		and bg_after == "res://assets/backgrounds/salle_eau.jpg"
		and bool(next_turn.get("food_done", false))
		and not bool(_gs.call("has_pending_dilemma"))
	):
		_ok("victoire Escalier : overlay fermé, Salle d'eau affichée, tour jouable")
	else:
		_fail(
			"victoire Escalier après overlay (closed=%s step=%s scene=%s bg=%s food=%s pending=%s)"
			% [
				closed,
				str(_gs.get("current_step")),
				scene_after,
				bg_after,
				str(next_turn.get("food_done", false)),
				str(_gs.call("has_pending_dilemma")),
			]
		)

	## Fuite en combat : même sortie vers la Salle d'eau.
	dilemma = await _open_stairway_dilemma_ui(main)
	_prep_heroes_for_flee()
	combat = _dilemma_card("C00020")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	for _f in range(8):
		await process_frame
	last = _gs.get("last_combat_result") as Dictionary
	await _close_combat_overlay(main)
	scene_after = _current_location_script(main)
	bg_after = _background_path(main)
	if (
		last != null
		and _party_fled(last)
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and scene_after.ends_with("water_chamber.gd")
		and bg_after == "res://assets/backgrounds/salle_eau.jpg"
	):
		_ok("fuite en combat Escalier : overlay fermé, WATER_CHAMBER affichée")
	else:
		_fail(
			"fuite combat UI (fled=%s reason=%s step=%s scene=%s bg=%s)"
			% [
				str(last != null and _party_fled(last)),
				str(last.get("end_reason", "") if last != null else ""),
				str(_gs.get("current_step")),
				scene_after,
				bg_after,
			]
		)

	## Fuite C00021 : Salle d'eau sans overlay de combat.
	dilemma = await _open_stairway_dilemma_ui(main)
	var flee: Variant = _dilemma_card("C00021")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", flee)
	else:
		_gs.call("resolve_dilemma_choice", flee)
	for _c21 in range(8):
		await process_frame
	var combat_after_flee: Control = main.get("_combat_overlay") as Control if main != null else null
	scene_after = _current_location_script(main)
	bg_after = _background_path(main)
	if (
		bool(_gs.get("stairway_combat_fled"))
		and int(_gs.get("current_step")) == int(_gs.Step.WATER_CHAMBER)
		and scene_after.ends_with("water_chamber.gd")
		and bg_after == "res://assets/backgrounds/salle_eau.jpg"
		and (combat_after_flee == null or not is_instance_valid(combat_after_flee))
	):
		_ok("fuite dilemme C00021 : WATER_CHAMBER affichée, pas de combat")
	else:
		_fail(
			"fuite C00021 UI (fled=%s step=%s scene=%s bg=%s combat=%s)"
			% [
				str(_gs.get("stairway_combat_fled")),
				str(_gs.get("current_step")),
				scene_after,
				bg_after,
				combat_after_flee,
			]
		)

	## Défaite : rester dans l'Escalier avec les pertes.
	dilemma = await _open_stairway_dilemma_ui(main)
	var group: Variant = _gs.call("get_active_group")
	if group != null:
		for hero_entry in group.heroes:
			if hero_entry != null:
				hero_entry.hp = 0
	combat = _dilemma_card("C00020")
	if dilemma != null and dilemma.has_method("choose_card"):
		dilemma.call("choose_card", combat)
	else:
		_gs.call("resolve_dilemma_choice", combat)
	for _d in range(8):
		await process_frame
	last = _gs.get("last_combat_result") as Dictionary
	await _close_combat_overlay(main)
	group = _gs.call("get_active_group")
	scene_after = _current_location_script(main)
	bg_after = _background_path(main)
	if (
		last != null
		and str(last.get("end_reason", "")) == "enemies_won"
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and scene_after.ends_with("stairway.gd")
		and bg_after == "res://assets/backgrounds/escalier.jpg"
		and group != null
		and group.heroes.is_empty()
	):
		_ok("défaite Escalier enemies_won : reste STAIRWAY avec les pertes")
	else:
		_fail(
			"défaite Escalier UI (reason=%s step=%s scene=%s bg=%s heroes=%s)"
			% [
				str(last.get("end_reason", "") if last != null else ""),
				str(_gs.get("current_step")),
				scene_after,
				bg_after,
				group.heroes.size() if group != null else -1,
			]
		)
