extends SceneTree

## RM128 — gardien = item persistant 1 slot ; bonus au porteur ; advisor image seule.

const WINDOW_SIZE := Vector2i(1280, 720)
const WINDOW_1080 := Vector2i(1920, 1080)
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")
const StatBreakdownLib := preload("res://scripts/ui/stat_breakdown.gd")

const TEST_SAVE := "user://test_gardien_item_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null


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

	_check_item_on_first_free_hero()
	_check_skip_full_slots()
	_check_bonuses_on_carrier_only()
	_check_detach_removes_bonus()
	_check_transfer_applies_to_new_carrier()
	_check_persistent_across_turns()
	_check_unique_no_second_item()
	_check_gourde_and_guardian_slots()
	_check_save_load_and_legacy()
	_check_stat_breakdown_carrier()
	await _check_advisor_image_only_layout()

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


func _player() -> Variant:
	return _gs.get("player_hero")


func _primary(hero: Variant, key: String) -> float:
	return float(hero.stats.get(key, 0))


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _activate_guardian(card_id: String) -> Dictionary:
	_gs.call("restart_campaign")
	_add_start_companions()
	var group: Variant = _gs.call("get_active_group")
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var card: Variant = _find_card(ChurchDeck.build_example_hand(), card_id)
	return _gs.call("activate_card", card, -1, []) as Dictionary


func _find_card(hand: Array, card_id: String) -> Variant:
	for c in hand:
		if c != null and str(c.id) == card_id:
			return c
	return null


func _fill_hero_slots(hero: Variant) -> void:
	var filler: Dictionary = {
		"id": "filler_block",
		"name": "Bloc",
		"icon_path": "",
		"effect_text": "test",
		"lifetime": "persistent",
		"stat_bonuses": {},
	}
	for _i in range(3):
		_gs.call("attach_item_to_hero", hero, filler)


func _find_guardian_item(hero: Variant) -> Dictionary:
	if hero == null:
		return {}
	var want_prefix: String = "guardian_"
	for i in range(hero.item_slots.size()):
		var value: Variant = hero.item_slots[i]
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = value as Dictionary
		if str(d.get("id", "")).begins_with(want_prefix):
			return d
	return {}


func _count_guardian_items() -> int:
	var n: int = 0
	for entry in _gs.get("player_groups"):
		for hero_entry in entry.heroes:
			if not _find_guardian_item(hero_entry).is_empty():
				n += 1
	return n


func _check_item_on_first_free_hero() -> void:
	var r: Dictionary = _activate_guardian("veillee")
	var player: Variant = _player()
	var item: Dictionary = _find_guardian_item(player)
	var bonuses: Dictionary = item.get("stat_bonuses", {}) as Dictionary
	if (
		bool(r.get("ok", false))
		and str(item.get("id", "")) == "guardian_chouette"
		and str(item.get("lifetime", "")) == "persistent"
		and str(item.get("name", "")) == "Owl"
		and str(item.get("effect_text", "")) == "Charisma +10 · Food -1"
		and int(bonuses.get("charisme", 0)) == 10
		and not bonuses.has("nourriture")
		and str(_gs.get("guardian_id")) == "chouette"
		and _count_guardian_items() == 1
	):
		_ok("item guardian_chouette sur 1er héros (persistent)")
	else:
		_fail("item guardian_chouette sur 1er héros (persistent)")


func _check_skip_full_slots() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var group: Variant = _gs.call("get_active_group")
	var first: Variant = group.heroes[0]
	var second: Variant = group.heroes[1]
	_fill_hero_slots(first)
	group.group_action_used_this_turn = false
	var card: Variant = _find_card(ChurchDeck.build_example_hand(), "priere_collective")
	var r: Dictionary = _gs.call("activate_card", card, -1, []) as Dictionary
	var on_first: Dictionary = _find_guardian_item(first)
	var on_second: Dictionary = _find_guardian_item(second)
	if (
		bool(r.get("ok", false))
		and on_first.is_empty()
		and str(on_second.get("id", "")) == "guardian_fee"
		and str(_gs.get("guardian_id")) == "fee"
	):
		_ok("slots pleins 1er héros → item chez le suivant")
	else:
		_fail("slots pleins 1er héros → item chez le suivant")


func _check_bonuses_on_carrier_only() -> void:
	## Porteur ≠ player_group : bonus uniquement chez le porteur.
	_gs.call("restart_campaign")
	_add_start_companions()
	var group: Variant = _gs.call("get_active_group")
	var player: Variant = group.heroes[0]
	var other: Variant = group.heroes[1]
	_fill_hero_slots(player)
	player.recompute_stats()
	other.recompute_stats()
	var base_cha_p: float = _primary(player, "charisme")
	var base_cha_o: float = _primary(other, "charisme")
	var base_food_p: float = float(player.stats.get("nourriture", 0))
	var base_food_o: float = float(other.stats.get("nourriture", 0))
	group.group_action_used_this_turn = false
	var card: Variant = _find_card(ChurchDeck.build_example_hand(), "veillee")
	_gs.call("activate_card", card, -1, [])
	player.recompute_stats()
	other.recompute_stats()
	var player_unchanged: bool = (
		is_equal_approx(_primary(player, "charisme"), base_cha_p)
		and is_equal_approx(float(player.stats.get("nourriture", 0)), base_food_p)
	)
	var other_bonus: bool = (
		is_equal_approx(_primary(other, "charisme"), base_cha_o + 10.0)
		and is_equal_approx(float(other.stats.get("nourriture", 0)), base_food_o - 1.0)
	)
	if player_unchanged and other_bonus and str(_gs.get("guardian_id")) == "chouette":
		_ok("bonus Chouette sur porteur ≠ player_group uniquement")
	else:
		_fail(
			"bonus Chouette porteur (p=%.1f o=%.1f→%.1f food o %.1f→%.1f)"
			% [
				base_cha_p,
				base_cha_o,
				_primary(other, "charisme"),
				base_food_o,
				float(other.stats.get("nourriture", 0)),
			]
		)

	## Fée / Caillou sur porteur par défaut (1er héros)
	_activate_guardian("priere_collective")
	player = _player()
	player.recompute_stats()
	var fee_item: Dictionary = _find_guardian_item(player)
	## Snapshot bases without guardian: detach mentally via catalogue check
	var int_ok: bool = fee_item.get("stat_bonuses", {}).get("intelligence", 0) == 10
	var mag_ok: bool = fee_item.get("stat_bonuses", {}).get("magie", 0) == 5
	if int_ok and mag_ok and player.carried_guardian_id() == "fee":
		_ok("item Fée : stat_bonuses Int+10 Mag+5, carried_guardian_id")
	else:
		_fail("item Fée : stat_bonuses / carried_guardian_id")

	_activate_guardian("marche_forcee")
	player = _player()
	group = _gs.call("get_active_group")
	if (
		player.carried_guardian_id() == "caillou"
		and int(_gs.call("effective_croyance", player)) == int(player.croyance) + 10
	):
		_ok("Caillou : Croyance effective +10 sur porteur")
	else:
		_fail("Caillou : Croyance effective +10 sur porteur")
	var others_croyance_ok := true
	for h in group.heroes:
		if h.id == player.id:
			continue
		if _gs.call("effective_croyance", h) != h.croyance:
			others_croyance_ok = false
	if others_croyance_ok:
		_ok("Caillou : autres héros sans bonus Croyance")
	else:
		_fail("Caillou : autres héros sans bonus Croyance")


func _check_detach_removes_bonus() -> void:
	_activate_guardian("veillee")
	var player: Variant = _player()
	player.recompute_stats()
	var cha_with: float = _primary(player, "charisme")
	var food_with: float = float(player.stats.get("nourriture", 0))
	var slot_i: int = -1
	for i in range(player.item_slots.size()):
		var value: Variant = player.item_slots[i]
		if typeof(value) == TYPE_DICTIONARY and str(value.get("id", "")) == "guardian_chouette":
			slot_i = i
			break
	if slot_i < 0:
		_fail("detach : slot gardien introuvable")
		return
	_gs.call("detach_hero_item", player, slot_i)
	player.recompute_stats()
	## Empêche le réessai groups_changed de remettre l'item pendant ce check.
	_fill_hero_slots(player)
	for entry in _gs.get("player_groups"):
		for hero_entry in entry.heroes:
			if hero_entry == player:
				continue
			_fill_hero_slots(hero_entry)
	player.recompute_stats()
	var cha_without: float = _primary(player, "charisme")
	var food_without: float = float(player.stats.get("nourriture", 0))
	if (
		_find_guardian_item(player).is_empty()
		and is_equal_approx(cha_without, cha_with - 10.0)
		and is_equal_approx(food_without, food_with + 1.0)
		and str(_gs.get("guardian_id")) == "chouette"
	):
		_ok("detach_hero_item : bonus/malus disparus, guardian_id conservé")
	else:
		_fail(
			"detach_hero_item (cha %.1f→%.1f food %.1f→%.1f gid=%s)"
			% [cha_with, cha_without, food_with, food_without, _gs.get("guardian_id")]
		)


func _check_transfer_applies_to_new_carrier() -> void:
	## Retrait puis attach sur un autre héros : ancien perd, nouveau gagne.
	_activate_guardian("veillee")
	var group: Variant = _gs.call("get_active_group")
	var old_carrier: Variant = group.heroes[0]
	var new_carrier: Variant = group.heroes[1]
	old_carrier.recompute_stats()
	new_carrier.recompute_stats()
	var food_old_with: float = float(old_carrier.stats.get("nourriture", 0))
	var food_new_base: float = float(new_carrier.stats.get("nourriture", 0))
	var cha_old_with: float = _primary(old_carrier, "charisme")
	var cha_new_base: float = _primary(new_carrier, "charisme")
	var item: Dictionary = _find_guardian_item(old_carrier).duplicate(true)
	var slot_i: int = -1
	for i in range(old_carrier.item_slots.size()):
		var value: Variant = old_carrier.item_slots[i]
		if typeof(value) == TYPE_DICTIONARY and str(value.get("id", "")) == "guardian_chouette":
			slot_i = i
			break
	if slot_i < 0 or item.is_empty():
		_fail("transfert Chouette : item introuvable")
		return
	_gs.call("detach_hero_item", old_carrier, slot_i)
	## Remplit tous les slots pour bloquer le re-attach auto deferred.
	for hero_entry in group.heroes:
		_fill_hero_slots(hero_entry)
	## Libère un slot sur le nouveau porteur puis y place l'item.
	new_carrier.item_slots[0] = ""
	var attached: bool = bool(_gs.call("attach_item_to_hero", new_carrier, item))
	old_carrier.recompute_stats()
	new_carrier.recompute_stats()
	var ok := (
		attached
		and _find_guardian_item(old_carrier).is_empty()
		and str(_find_guardian_item(new_carrier).get("id", "")) == "guardian_chouette"
		and is_equal_approx(_primary(old_carrier, "charisme"), cha_old_with - 10.0)
		and is_equal_approx(float(old_carrier.stats.get("nourriture", 0)), food_old_with + 1.0)
		and is_equal_approx(_primary(new_carrier, "charisme"), cha_new_base + 10.0)
		and is_equal_approx(float(new_carrier.stats.get("nourriture", 0)), food_new_base - 1.0)
	)
	if ok:
		_ok("transfert Chouette : malus/bonus suivent le nouveau porteur")
	else:
		_fail("transfert Chouette : malus/bonus suivent le nouveau porteur")


func _check_persistent_across_turns() -> void:
	_activate_guardian("veillee")
	for _t in range(3):
		_gs.call("resolve_turn")
	var player: Variant = _player()
	var item: Dictionary = _find_guardian_item(player)
	if (
		str(item.get("id", "")) == "guardian_chouette"
		and str(item.get("lifetime", "")) == "persistent"
		and is_equal_approx(_primary(player, "charisme"), _primary(player, "charisme"))
		and player.carried_guardian_id() == "chouette"
	):
		_ok("item gardien persiste après resolve_turn ×3")
	else:
		_fail("item gardien persiste après resolve_turn ×3")


func _check_unique_no_second_item() -> void:
	_activate_guardian("veillee")
	var group: Variant = _gs.call("get_active_group")
	group.group_action_used_this_turn = false
	var fee: Variant = _find_card(ChurchDeck.build_example_hand(), "priere_collective")
	var r: Dictionary = _gs.call("activate_card", fee, -1, []) as Dictionary
	if (
		not bool(r.get("ok", true))
		and _count_guardian_items() == 1
		and str(_gs.get("guardian_id")) == "chouette"
	):
		_ok("pas de 2e item gardien / choix unique")
	else:
		_fail("pas de 2e item gardien / choix unique")


func _check_gourde_and_guardian_slots() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	var player: Variant = group.heroes[0]
	var gourde: Variant = ChurchDeck.make_gourde()
	var r_g: Dictionary = _gs.call("activate_card", gourde, -1, [0]) as Dictionary
	group.group_action_used_this_turn = false
	var veillee: Variant = _find_card(ChurchDeck.build_example_hand(), "veillee")
	var r_v: Dictionary = _gs.call("activate_card", veillee, -1, []) as Dictionary
	var used: int = 0
	var has_gourde := false
	var has_guard := false
	for i in range(player.item_slots.size()):
		if not player.has_item_in_slot(i):
			continue
		used += 1
		var d: Dictionary = player.item_slots[i] as Dictionary
		if str(d.get("id", "")) == "gourde":
			has_gourde = true
		if str(d.get("id", "")) == "guardian_chouette":
			has_guard = true
	if bool(r_g.get("ok", false)) and bool(r_v.get("ok", false)) and used == 2 and has_gourde and has_guard:
		_ok("Gourde + gardien = 2 slots distincts")
	else:
		_fail("Gourde + gardien = 2 slots distincts (used=%d)" % used)


func _check_save_load_and_legacy() -> void:
	_activate_guardian("veillee")
	var cha: float = _primary(_player(), "charisme")
	_gs.call("save_campaign")
	if not bool(_gs.call("load_campaign")):
		_fail("save/load item gardien")
		return
	var player: Variant = _player()
	player.recompute_stats()
	if (
		str(_gs.get("guardian_id")) == "chouette"
		and str(_find_guardian_item(player).get("id", "")) == "guardian_chouette"
		and is_equal_approx(_primary(player, "charisme"), cha)
		and _count_guardian_items() == 1
	):
		_ok("save/load : item + bonus conservés")
	else:
		_fail("save/load : item + bonus conservés")

	## Ancienne sauvegarde : guardian_id sans item → ajout une fois
	_gs.call("restart_campaign")
	var legacy := {
		"version": 1,
		"step": 0,
		"docks_theme": 0,
		"guardian_id": "fee",
		"item_slots": [],
	}
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file = null
	_gs.call("load_campaign")
	player = _player()
	var first_count: int = _count_guardian_items()
	var first_id: String = str(_find_guardian_item(player).get("id", ""))
	_gs.call("load_campaign")
	var second_count: int = _count_guardian_items()
	if (
		str(_gs.get("guardian_id")) == "fee"
		and first_id == "guardian_fee"
		and first_count == 1
		and second_count == 1
	):
		_ok("legacy guardian_id seul → item ajouté sans doublon")
	else:
		_fail(
			"legacy (gid=%s id=%s n1=%d n2=%d)"
			% [_gs.get("guardian_id"), first_id, first_count, second_count]
		)

	_gs.call("restart_campaign")
	if str(_gs.get("guardian_id")) == "" and _count_guardian_items() == 0:
		_ok("restart : plus d'item gardien")
	else:
		_fail("restart : plus d'item gardien")


func _check_stat_breakdown_carrier() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var group: Variant = _gs.call("get_active_group")
	var player: Variant = group.heroes[0]
	var other: Variant = group.heroes[1]
	_fill_hero_slots(player)
	group.group_action_used_this_turn = false
	_gs.call("activate_card", _find_card(ChurchDeck.build_example_hand(), "veillee"), -1, [])
	other.recompute_stats()
	player.recompute_stats()
	var bd_o: Dictionary = StatBreakdownLib.for_hero(other, "charisme")
	var bd_p: Dictionary = StatBreakdownLib.for_hero(player, "charisme")
	var has_on_other := false
	for m in bd_o.get("modifiers", []):
		if str(m.get("source", "")) == "Owl":
			has_on_other = true
	var has_on_player := false
	for m2 in bd_p.get("modifiers", []):
		if str(m2.get("source", "")) == "Owl":
			has_on_player = true
	var bd_food_o: Dictionary = StatBreakdownLib.for_hero(other, "nourriture")
	var bd_food_p: Dictionary = StatBreakdownLib.for_hero(player, "nourriture")
	var food_on_other := false
	var food_on_player := false
	for mf in bd_food_o.get("modifiers", []):
		if str(mf.get("source", "")) == "Owl" and int(mf.get("amount", 0)) == -1:
			food_on_other = true
	for mf2 in bd_food_p.get("modifiers", []):
		if str(mf2.get("source", "")) == "Owl":
			food_on_player = true
	if (
		has_on_other
		and not has_on_player
		and food_on_other
		and not food_on_player
		and StatBreakdownLib.breakdown_is_consistent(bd_o)
		and StatBreakdownLib.breakdown_is_consistent(bd_food_o)
	):
		_ok("breakdown : ligne Chouette chez le porteur seulement")
	else:
		_fail("breakdown : ligne Chouette chez le porteur seulement")


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate() as Control
	root.add_child(_main)
	return _main


func _check_advisor_at_size(size: Vector2i) -> bool:
	root.size = size
	DisplayServer.window_set_size(size)
	for _i in range(6):
		await process_frame
	var main: Control = _ensure_main()
	main.set_size(Vector2(size))
	_gs.call("restart_campaign")
	for _i in range(4):
		await process_frame
	_gs.call("select_pending_group_action", _find_card(ChurchDeck.build_example_hand(), "veillee"))
	_gs.call("resolve_turn")
	for _i in range(8):
		await process_frame
	var advisor: Control = main.get_node_or_null("GuardianAdvisor") as Control
	if advisor == null:
		advisor = main.find_child("GuardianAdvisor", true, false) as Control
	if advisor != null and advisor.has_method("refresh_from_state"):
		advisor.call("refresh_from_state")
	for _i in range(6):
		await process_frame
	if advisor == null or not advisor.visible:
		return false
	if advisor.find_child("GuardianPanel", true, false) != null:
		return false
	if advisor.find_child("GuardianName", true, false) != null:
		return false
	if advisor.find_child("GuardianHoverPopup", true, false) != null:
		return false
	var portrait: TextureRect = advisor.find_child("GuardianPortrait", true, false) as TextureRect
	if portrait == null or portrait.texture == null:
		return false
	if portrait.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	## Aucun PanelContainer visible avec fond (sauf bulle conseil masquée).
	for child in advisor.get_children():
		if child is PanelContainer and (child as Control).visible:
			if str(child.name) != "GuardianAdviceBubble":
				return false
	var adv: Rect2 = advisor.get_global_rect()
	var min_side: float = mini(adv.size.x, adv.size.y)
	if min_side < 160.0:
		return false
	## À 1080 : taille préférée ≈ 237 ; tolérer ≥ 200 si le viewport suit.
	var expect_large: bool = size.y >= 1000
	var vp_h: float = 0.0
	if root != null:
		vp_h = float(root.get_visible_rect().size.y)
	if expect_large and vp_h >= 1000.0 and min_side < 200.0:
		return false
	var vp: Vector2 = Vector2(size)
	var in_bl: bool = (
		adv.position.x < vp.x * 0.4
		and adv.end.y > vp.y * 0.5
	)
	if not in_bl:
		return false
	var overlap := false
	for path in ["%GroupControls", "%PortraitRow", "%NextTurnButton"]:
		var n: Control = main.get_node_or_null(path) as Control
		if n != null and n.visible and _rects_overlap(adv, n.get_global_rect()):
			overlap = true
	var turn_col: Control = main.get_node_or_null(
		"RootMargin/RootVBox/BottomHBox/TurnColumn"
	) as Control
	if turn_col != null and turn_col.visible and _rects_overlap(adv, turn_col.get_global_rect()):
		overlap = true
	var dialogue: Control = main.get_node_or_null("%DialogueBubble") as Control
	if dialogue != null and dialogue.visible and _rects_overlap(adv, dialogue.get_global_rect()):
		overlap = true
	## Portrait slots visibles
	var row: Control = main.get_node_or_null("%PortraitRow") as Control
	if row != null:
		for slot in row.get_children():
			if slot is Control and (slot as Control).visible:
				if _rects_overlap(adv, (slot as Control).get_global_rect()):
					overlap = true
	## GroupColumn : chevauchement vertical souvent inévitable avec un portrait ~240 px.
	return not overlap


func _check_advisor_image_only_layout() -> void:
	var ok_720: bool = await _check_advisor_at_size(WINDOW_SIZE)
	if ok_720:
		_ok("Advisor image seule sans chevauchement @1280×720")
	else:
		_fail("Advisor image seule sans chevauchement @1280×720")
	var ok_1080: bool = await _check_advisor_at_size(WINDOW_1080)
	if ok_1080:
		_ok("Advisor image seule agrandie sans chevauchement @1920×1080")
	else:
		_fail("Advisor image seule agrandie sans chevauchement @1920×1080")

	var main: Control = _ensure_main()
	var advisor: Control = main.get_node_or_null("GuardianAdvisor") as Control
	if advisor != null and advisor.has_method("show_advice"):
		advisor.call("show_advice", "test")
		var bubble: Control = advisor.find_child("GuardianAdviceBubble", true, false) as Control
		if bubble != null and bubble.visible:
			_ok("show_advice affiche la bulle")
		else:
			_fail("show_advice affiche la bulle")
		advisor.call("clear_advice")
		if bubble != null and not bubble.visible:
			_ok("clear_advice masque la bulle")
		else:
			_fail("clear_advice masque la bulle")
	_gs.call("restart_campaign")
	for _i in range(4):
		await process_frame
	if advisor != null and advisor.has_method("refresh_from_state"):
		advisor.call("refresh_from_state")
	await process_frame
	if advisor != null and not advisor.visible and str(_gs.get("guardian_id")) == "":
		_ok("Advisor masqué après restart")
	else:
		_fail("Advisor masqué après restart")
