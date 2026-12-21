extends SceneTree

## RM130/RM132 — 1 action bonus / héros / tour ; logo médaillon doré ; réserve gardien permanente.

const BADGE_BONUS_PATH := "res://assets/cards/badge_bonus_orange.png"
const BADGE_BONUS_USED_PATH := "res://assets/cards/badge_bonus_orange_used.png"

const ChurchDeck := preload("res://scripts/cards/church_deck.gd")

const TEST_SAVE := "user://test_bonus_par_membre_save.json"
const REAL_SAVE := "user://save.json"
const REFUSAL := "Bonus action already used this turn"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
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

	_check_per_hero_bonus_limit()
	_check_reset_on_turn_and_restart()
	_check_save_load_and_legacy()
	await _check_triangles()
	await _check_guardian_reserve_stable()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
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


func _active_group() -> Variant:
	return _gs.call("get_active_group")


func _hero(index: int) -> Variant:
	var group: Variant = _active_group()
	if group == null or index < 0 or index >= group.heroes.size():
		return null
	return group.heroes[index]


func _make_repas() -> Variant:
	return ChurchDeck.make_repas()


func _unlock_post_combat_cards() -> void:
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs != null and _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _make_gourde() -> Variant:
	return ChurchDeck.make_gourde()


func _add_start_companions() -> void:
	_unlock_post_combat_cards()
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate() as Control
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return _main


func _check_per_hero_bonus_limit() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var h0: Variant = _hero(0)
	var h1: Variant = _hero(1)
	var h2: Variant = _hero(2)
	if h0 == null or h1 == null or h2 == null:
		_fail("trio de départ présent")
		return
	_ok("trio de départ présent")

	var r_repas: Dictionary = _gs.call("activate_card", _make_repas(), -1, [0]) as Dictionary
	if bool(r_repas.get("ok", false)) and bool(h0.bonus_action_used_this_turn):
		_ok("Repas sur héros 0 → ok, action bonus consommée")
	else:
		_fail(
			"Repas sur héros 0 (ok=%s used=%s)"
			% [str(r_repas.get("ok")), str(h0.bonus_action_used_this_turn)]
		)

	var gate_same: Dictionary = _gs.call("can_activate_card", _make_gourde(), -1, [0]) as Dictionary
	var refused_same: bool = (
		not bool(gate_same.get("ok", true))
		and str(gate_same.get("reason", "")) == REFUSAL
	)
	var r_same: Dictionary = _gs.call("activate_card", _make_gourde(), -1, [0]) as Dictionary
	if refused_same and not bool(r_same.get("ok", true)) and str(r_same.get("message", "")) == REFUSAL:
		_ok("Gourde sur héros 0 même tour → refusée « %s »" % REFUSAL)
	else:
		_fail(
			"Gourde sur héros 0 refusée (gate=%s reason=%s act=%s msg=%s)"
			% [
				str(gate_same.get("ok")),
				str(gate_same.get("reason", "")),
				str(r_same.get("ok")),
				str(r_same.get("message", "")),
			]
		)

	var r_h1: Dictionary = _gs.call("activate_card", _make_gourde(), -1, [1]) as Dictionary
	if (
		bool(r_h1.get("ok", false))
		and bool(h1.bonus_action_used_this_turn)
		and not bool(h2.bonus_action_used_this_turn)
	):
		_ok("Gourde sur héros 1 → ok ; héros 2 encore disponible")
	else:
		_fail(
			"Gourde sur héros 1 (ok=%s h1=%s h2=%s)"
			% [
				str(r_h1.get("ok")),
				str(h1.bonus_action_used_this_turn),
				str(h2.bonus_action_used_this_turn),
			]
		)


func _check_reset_on_turn_and_restart() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	_gs.call("activate_card", _make_repas(), -1, [0])
	_gs.call("activate_card", _make_gourde(), -1, [1])
	var h0: Variant = _hero(0)
	var h1: Variant = _hero(1)
	var h2: Variant = _hero(2)
	if not (bool(h0.bonus_action_used_this_turn) and bool(h1.bonus_action_used_this_turn)):
		_fail("précond reset : héros 0/1 consommés")
		return

	_gs.call("resolve_turn")
	h0 = _hero(0)
	h1 = _hero(1)
	h2 = _hero(2)
	var all_ready: bool = (
		h0 != null
		and h1 != null
		and h2 != null
		and not bool(h0.bonus_action_used_this_turn)
		and not bool(h1.bonus_action_used_this_turn)
		and not bool(h2.bonus_action_used_this_turn)
	)
	if all_ready:
		_ok("resolve_turn : toutes les actions bonus redeviennent disponibles")
	else:
		_fail("resolve_turn : actions bonus remises")

	_gs.call("activate_card", ChurchDeck.make_repas(), -1, [0])
	_gs.call("restart_campaign")
	h0 = _hero(0)
	if h0 != null and not bool(h0.bonus_action_used_this_turn):
		_ok("restart_campaign : actions bonus disponibles")
	else:
		_fail("restart_campaign : actions bonus disponibles")


func _check_save_load_and_legacy() -> void:
	_gs.call("restart_campaign")
	_unlock_post_combat_cards()
	_gs.call("activate_card", _make_repas(), -1, [0])
	var h0: Variant = _hero(0)
	if h0 == null or not bool(h0.bonus_action_used_this_turn):
		_fail("save/load précond")
		return
	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("save bonus_action_used_this_turn")
		return
	var loaded: bool = bool(_gs.call("load_campaign"))
	h0 = _hero(0)
	## Load recrée le groupe solo : flag h0 restauré.
	if loaded and h0 != null and bool(h0.bonus_action_used_this_turn):
		_ok("save→load : état consommé conservé")
	else:
		_fail("save→load : état consommé conservé")

	## Ancienne sauvegarde sans le champ → disponible.
	_gs.call("restart_campaign")
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"turn": 1,
			}
		)
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	h0 = _hero(0)
	var legacy_ok: bool = (
		loaded
		and h0 != null
		and not bool(h0.bonus_action_used_this_turn)
	)
	if legacy_ok:
		_ok("ancienne sauvegarde sans champ → disponible")
	else:
		_fail("ancienne sauvegarde sans champ → disponible")


func _slot_triangle(slot: Node) -> TextureRect:
	if slot == null:
		return null
	return slot.get_node_or_null("BonusReadyTriangle") as TextureRect


func _badge_path(tri: TextureRect) -> String:
	if tri == null or tri.texture == null:
		return ""
	return str(tri.texture.resource_path)


func _slot_bonus_state(slot: Node) -> String:
	if slot == null:
		return ""
	return str(slot.get("bonus_state"))


func _check_used_asset_pixels() -> void:
	if not ResourceLoader.exists(BADGE_BONUS_USED_PATH):
		_fail("badge_bonus_orange_used.png existe")
		return
	var ready_img: Image = (load(BADGE_BONUS_PATH) as Texture2D).get_image()
	var used_img: Image = (load(BADGE_BONUS_USED_PATH) as Texture2D).get_image()
	if ready_img == null or used_img == null:
		_fail("badge used/ready chargeables")
		return
	if ready_img.get_size() != used_img.get_size():
		_fail("badge used même taille que ready (%s vs %s)" % [str(used_img.get_size()), str(ready_img.get_size())])
		return
	_ok("badge_bonus_orange_used.png existe, même taille")
	var cx: int = used_img.get_width() / 2
	var cy: int = used_img.get_height() / 2
	var center: Color = used_img.get_pixel(cx, cy)
	var center_black: bool = center.r < 0.08 and center.g < 0.08 and center.b < 0.08 and center.a > 0.9
	## Bordure dorée près du sommet (y≈40 sur 256).
	var tip: Color = used_img.get_pixel(cx, 40)
	var tip_gold: bool = tip.r > 0.5 and tip.g > 0.35 and tip.b < 0.55 and tip.a > 0.9
	if center_black and tip_gold:
		_ok("badge used : centre noir, bordure dorée conservée")
	else:
		_fail(
			"badge used pixels (center=%s tip=%s)"
			% [str(center), str(tip)]
		)


func _check_triangles() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	_check_used_asset_pixels()
	var main: Control = _ensure_main()
	for _i in range(8):
		await process_frame

	var row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	if row == null or row.get_child_count() < 5:
		_fail("PortraitRow 5 slots")
		return

	var group: Variant = _active_group()
	var hero_count: int = group.heroes.size() if group != null else 0
	var all_tri_present: bool = true
	var all_ready_tex: bool = true
	for i in range(hero_count):
		var slot: Node = row.get_child(i)
		var tri: TextureRect = _slot_triangle(slot)
		if tri == null:
			all_tri_present = false
			break
		if _badge_path(tri) != BADGE_BONUS_PATH:
			all_ready_tex = false
	if all_tri_present and hero_count >= 3:
		_ok("BonusReadyTriangle présent sur chaque portrait visible")
	else:
		_fail("BonusReadyTriangle présent sur chaque portrait visible")
	if all_ready_tex and all_tri_present:
		_ok("logo portraits = badge_bonus_orange.png (même asset cartes)")
	else:
		_fail("logo portraits = badge_bonus_orange.png")

	## Visibles dès le démarrage / Tour 1 (ready).
	var ready_vis: bool = true
	for i in range(mini(hero_count, 3)):
		var slot_i: Node = row.get_child(i)
		var tri: TextureRect = _slot_triangle(slot_i)
		if tri == null or not tri.visible or _slot_bonus_state(slot_i) != "ready":
			ready_vis = false
	if ready_vis:
		_ok("logos visibles dès Tour 1 (état ready)")
	else:
		_fail("logos visibles dès Tour 1 (état ready)")

	var slot0: Control = row.get_child(0) as Control
	var case0: Control = slot0.get_node_or_null("%CaseFrame") as Control
	if case0 == null:
		case0 = slot0
	var portrait_rect_before: Rect2 = case0.get_global_rect()
	var tri0_before: TextureRect = _slot_triangle(slot0)
	var size_before: Vector2 = tri0_before.size if tri0_before != null else Vector2.ZERO
	var pos_before: Vector2 = tri0_before.global_position if tri0_before != null else Vector2.ZERO

	_gs.call("activate_card", _make_repas(), -1, [0])
	for _j in range(4):
		await process_frame

	var tri0: TextureRect = _slot_triangle(slot0)
	var tri1: TextureRect = _slot_triangle(row.get_child(1))
	var used_ok: bool = (
		tri0 != null
		and tri0.visible
		and _slot_bonus_state(slot0) == "used"
		and _badge_path(tri0) == BADGE_BONUS_USED_PATH
		and tri1 != null
		and tri1.visible
		and _slot_bonus_state(row.get_child(1)) == "ready"
		and _badge_path(tri1) == BADGE_BONUS_PATH
	)
	if used_ok:
		_ok("après conso héros 0 : logo used visible ; héros 1 ready")
	else:
		_fail(
			"après conso (t0 vis=%s state=%s tex=%s t1 vis=%s state=%s tex=%s)"
			% [
				str(tri0.visible) if tri0 != null else "null",
				_slot_bonus_state(slot0),
				_badge_path(tri0),
				str(tri1.visible) if tri1 != null else "null",
				_slot_bonus_state(row.get_child(1)),
				_badge_path(tri1),
			]
		)

	var size_pos_ok: bool = (
		tri0 != null
		and tri0.size.is_equal_approx(size_before)
		and tri0.global_position.is_equal_approx(pos_before)
	)
	if size_pos_ok:
		_ok("logo used : même taille et position")
	else:
		_fail("logo used : même taille et position")

	var portrait_rect_after: Rect2 = case0.get_global_rect()
	if portrait_rect_before.is_equal_approx(portrait_rect_after):
		_ok("logo ne décale pas le portrait (rect identique)")
	else:
		_fail(
			"logo ne décale pas le portrait (before=%s after=%s)"
			% [str(portrait_rect_before), str(portrait_rect_after)]
		)

	## Slot vide : pas de logo visible.
	var empty_slot: Node = row.get_child(4)
	var empty_tri: TextureRect = _slot_triangle(empty_slot)
	var empty_ok: bool = empty_tri == null or not empty_tri.visible
	if empty_ok:
		_ok("slot vide : pas de logo visible")
	else:
		_fail("slot vide : pas de logo visible")

	## Tour suivant : retour ready (orange).
	_gs.call("resolve_turn")
	for _k in range(4):
		await process_frame
	tri0 = _slot_triangle(slot0)
	if (
		tri0 != null
		and tri0.visible
		and _slot_bonus_state(slot0) == "ready"
		and _badge_path(tri0) == BADGE_BONUS_PATH
	):
		_ok("resolve_turn : logo ready (orange)")
	else:
		_fail("resolve_turn : logo ready (orange)")

	if tri0 != null and tri0.visible:
		var tri_rect: Rect2 = tri0.get_global_rect()
		var port_rect: Rect2 = case0.get_global_rect()
		var vp: Rect2 = root.get_visible_rect()
		var above: bool = tri_rect.end.y <= port_rect.position.y + 1.0
		var in_vp: bool = vp.encloses(tri_rect) or vp.intersects(tri_rect)
		if above and in_vp:
			_ok("logo au-dessus du portrait, non rogné")
		else:
			_fail(
				"logo au-dessus / non rogné (above=%s in_vp=%s tri=%s port=%s)"
				% [str(above), str(in_vp), str(tri_rect), str(port_rect)]
			)
	else:
		_fail("logo au-dessus du portrait, non rogné (absent)")

	## restart_campaign → ready.
	_gs.call("activate_card", _make_repas(), -1, [0])
	for _m in range(3):
		await process_frame
	_gs.call("restart_campaign")
	for _n in range(6):
		await process_frame
	## Portraits rechargés après restart.
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	for _p in range(4):
		await process_frame
	row = main.get_node_or_null("%PortraitRow") as HBoxContainer
	slot0 = row.get_child(0) as Control if row != null else null
	tri0 = _slot_triangle(slot0)
	if (
		tri0 != null
		and tri0.visible
		and _slot_bonus_state(slot0) == "ready"
		and _badge_path(tri0) == BADGE_BONUS_PATH
	):
		_ok("restart_campaign : logo ready (orange)")
	else:
		_fail(
			"restart_campaign : logo ready (vis=%s state=%s tex=%s)"
			% [
				str(tri0.visible) if tri0 != null else "null",
				_slot_bonus_state(slot0),
				_badge_path(tri0),
			]
		)


func _bottom_layout_rects(main: Control) -> Dictionary:
	var gc: Control = main.get_node_or_null("%GroupControls") as Control
	var row: Control = main.get_node_or_null("%PortraitRow") as Control
	var turn: Control = main.get_node_or_null(
		"RootMargin/RootVBox/BottomHBox/TurnColumn"
	) as Control
	return {
		"gc": gc.get_global_rect() if gc != null else Rect2(),
		"row": row.get_global_rect() if row != null else Rect2(),
		"turn": turn.get_global_rect() if turn != null else Rect2(),
	}


func _check_guardian_reserve_stable() -> void:
	_gs.call("restart_campaign")
	var main: Control = _ensure_main()
	for _i in range(8):
		await process_frame

	var bottom: HBoxContainer = main.get_node_or_null(
		"RootMargin/RootVBox/BottomHBox"
	) as HBoxContainer
	var reserve: Control = null
	if bottom != null:
		reserve = bottom.get_node_or_null("GuardianLeftReserve") as Control
	if reserve != null and reserve.visible and reserve.custom_minimum_size.x > 1.0:
		_ok("GuardianLeftReserve présent avant choix gardien")
	else:
		_fail("GuardianLeftReserve présent avant choix gardien")

	var width_before: float = reserve.custom_minimum_size.x if reserve != null else -1.0
	var rects_before: Dictionary = _bottom_layout_rects(main)

	## Choisir un gardien (Chouette).
	var group: Variant = _active_group()
	if group != null:
		group.group_action_used_this_turn = false
		group.consumed_group_action_id = ""
	var veillee: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "veillee":
			veillee = c
			break
	var act: Dictionary = _gs.call("activate_card", veillee, -1, []) as Dictionary
	for _j in range(6):
		await process_frame
	var advisor: Control = main.get_node_or_null("GuardianAdvisor") as Control
	if advisor != null and advisor.has_method("refresh_from_state"):
		advisor.call("refresh_from_state")
	for _k in range(4):
		await process_frame

	reserve = bottom.get_node_or_null("GuardianLeftReserve") as Control if bottom != null else null
	var width_after: float = reserve.custom_minimum_size.x if reserve != null else -2.0
	var rects_after: Dictionary = _bottom_layout_rects(main)

	var gid_ok: bool = str(_gs.get("guardian_id")) == "chouette" and bool(act.get("ok", false))
	var width_ok: bool = is_equal_approx(width_before, width_after) and width_after > 1.0
	var layout_ok: bool = (
		(rects_before["gc"] as Rect2).is_equal_approx(rects_after["gc"] as Rect2)
		and (rects_before["row"] as Rect2).is_equal_approx(rects_after["row"] as Rect2)
		and (rects_before["turn"] as Rect2).is_equal_approx(rects_after["turn"] as Rect2)
	)
	if gid_ok and width_ok:
		_ok("GuardianLeftReserve même largeur avant/après choix gardien")
	else:
		_fail(
			"GuardianLeftReserve largeur (gid_ok=%s before=%.1f after=%.1f)"
			% [str(gid_ok), width_before, width_after]
		)
	if layout_ok:
		_ok("GroupControls / PortraitRow / TurnColumn identiques avant/après gardien")
	else:
		_fail(
			"layout bas stable (gc %s→%s row %s→%s turn %s→%s)"
			% [
				str(rects_before["gc"]),
				str(rects_after["gc"]),
				str(rects_before["row"]),
				str(rects_after["row"]),
				str(rects_before["turn"]),
				str(rects_after["turn"]),
			]
		)

	_gs.call("restart_campaign")
	for _m in range(4):
		await process_frame
	if advisor != null and advisor.has_method("refresh_from_state"):
		advisor.call("refresh_from_state")
	for _n in range(3):
		await process_frame
	reserve = bottom.get_node_or_null("GuardianLeftReserve") as Control if bottom != null else null
	if reserve != null and reserve.visible and reserve.custom_minimum_size.x > 1.0:
		_ok("GuardianLeftReserve toujours présent après restart_campaign")
	else:
		_fail("GuardianLeftReserve toujours présent après restart_campaign")
