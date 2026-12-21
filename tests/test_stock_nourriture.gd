extends SceneTree

## Stock de nourriture de groupe : init, end_turn, bornes, save/load, UI.

const WINDOW_SIZE := Vector2i(1280, 720)
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")
const HeroStats := preload("res://scripts/stats/hero_stats.gd")
const TEST_SAVE := "user://test_stock_nourriture_save.json"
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

	_check_initial_stock()
	_check_end_turn_consumption()
	_check_chouette_extra_food_next_turn()
	_check_clamp_on_composition()
	_check_cargo_bonus_does_not_raise_stock()
	_check_save_load()
	_check_legacy_and_invalid_save()
	await _check_ui_stock_and_color()

	_cleanup()
	_finish()


func _cleanup() -> void:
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


func _stock_of(group: Variant) -> int:
	if group == null:
		return -1
	if _gs.has_method("clamp_group_food"):
		_gs.call("clamp_group_food", group)
	return int(group.food_stock)


func _hero_snapshot(group: Variant) -> Array:
	var out: Array = []
	if group == null:
		return out
	for hero_entry in group.heroes:
		out.append(
			{
				"hp": int(hero_entry.hp),
				"max_hp": int(hero_entry.max_hp),
				"stamina": int(hero_entry.stamina),
				"cargo": int(hero_entry.stats.get("cargo", 0)),
				"nourriture": int(round(float(hero_entry.stats.get("nourriture", 0)))),
			}
		)
	return out


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _check_initial_stock() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var cargo: int = GroupFoodDisplay.sum_group_cargo(group)
	var stock: int = _stock_of(group)
	## Solo mdps : cargo/stock initial 36.
	if cargo == 36 and stock == 36:
		_ok("stock initial groupe de départ = 36 (= cargo)")
	else:
		_fail("stock initial groupe de départ = 36 (cargo=%d stock=%d)" % [cargo, stock])

	_gs.call("add_group")
	var groups: Array = _gs.get("player_groups") as Array
	var empty: Variant = null
	for entry in groups:
		if (entry.heroes as Array).is_empty():
			empty = entry
			break
	if empty != null and _stock_of(empty) == 0 and GroupFoodDisplay.sum_group_cargo(empty) == 0:
		_ok("groupe vide : stock = 0")
	else:
		_fail("groupe vide : stock = 0")


func _check_end_turn_consumption() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var before_snap: Array = _hero_snapshot(group)
	## Solo : stock 36, conso −3 / tour.
	if _stock_of(group) != 36:
		_fail("end_turn prérequis stock 36")
		return

	_gs.call("end_turn")
	if _stock_of(group) == 33:
		_ok("end_turn : 36 → 33")
	else:
		_fail("end_turn : 36 → 33 (got %d)" % _stock_of(group))

	_gs.call("end_turn")
	if _stock_of(group) == 30:
		_ok("end_turn : 33 → 30")
	else:
		_fail("end_turn : 33 → 30 (got %d)" % _stock_of(group))

	## Descendre jusqu'à 0 (30 / 3 = 10 tours).
	for _i in range(20):
		_gs.call("end_turn")
		if _stock_of(group) == 0:
			break
	if _stock_of(group) == 0:
		_ok("end_turn : stock atteint 0")
	else:
		_fail("end_turn : stock atteint 0 (got %d)" % _stock_of(group))

	_gs.call("end_turn")
	_gs.call("end_turn")
	if _stock_of(group) == 0:
		_ok("end_turn supplémentaires : reste 0 (jamais négatif)")
	else:
		_fail("end_turn supplémentaires : reste 0 (got %d)" % _stock_of(group))

	var out_of_food: bool = bool(_gs.call("is_group_out_of_food", group))
	if out_of_food:
		_ok("état à sec vrai (stock 0 + bilan < 0)")
	else:
		_fail("état à sec vrai (stock 0 + bilan < 0)")

	var after_snap: Array = _hero_snapshot(group)
	var stats_ok := before_snap.size() == after_snap.size() and before_snap.size() > 0
	for i in range(before_snap.size()):
		var b: Dictionary = before_snap[i] as Dictionary
		var a: Dictionary = after_snap[i] as Dictionary
		if (
			int(a["hp"]) != int(b["hp"])
			or int(a["max_hp"]) != int(b["max_hp"])
			or int(a["stamina"]) != int(b["stamina"])
		):
			stats_ok = false
	## À sec : Famine baisse les primaires ; cargo/nourriture suivent les effectives (RM-130).
	## PV / endurance restent inchangés.
	if stats_ok:
		_ok("à 0 : PV/endurance inchangés (Famine → dérivées via effectives)")
	else:
		_fail("à 0 : PV/endurance inchangés (Famine → dérivées via effectives)")
	var derived_follow := true
	for hero_entry in group.heroes:
		var vit: float = float(hero_entry.stats.get("vitalite", 0))
		var arm: float = float(hero_entry.stats.get("armure", 0))
		var bou: float = float(hero_entry.stats.get("bouclier", 0))
		var want_food: int = 0 - HeroStats.food_consumption_per_hour(vit, arm, bou)
		var want_cargo: int = (
			HeroStats.cargo_base_from_stats(vit, arm, bou) + int(hero_entry.cargo_bonus)
		)
		if int(round(float(hero_entry.stats.get("nourriture", 0)))) != want_food:
			derived_follow = false
		if int(hero_entry.stats.get("cargo", 0)) != want_cargo:
			derived_follow = false
	if derived_follow:
		_ok("à 0 + Famine : cargo/nourriture suivent les primaires effectives")
	else:
		_fail("à 0 + Famine : cargo/nourriture suivent les primaires effectives")
	var famine_ok := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) < 1:
			famine_ok = false
	if famine_ok:
		_ok("à 0 + tours : stacks Famine ≥ 1")
	else:
		_fail("à 0 + tours : stacks Famine ≥ 1")


func _check_chouette_extra_food_next_turn() -> void:
	## Après Chouette : le tour suivant consomme 1 de plus (bilan −4 en solo).
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var ChurchDeck := preload("res://scripts/cards/church_deck.gd")
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var card: Variant = null
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == "veillee":
			card = c
			break
	if card == null:
		_fail("Chouette stock : carte veillee absente")
		return
	## resolve_turn : conso d'abord (−3 → 33), puis gardien (−1 nourriture).
	_gs.call("select_pending_group_action", card)
	_gs.call("resolve_turn")
	if _stock_of(group) != 33:
		_fail("Chouette stock : après 1er tour attendu 33 (got %d)" % _stock_of(group))
		return
	var rate: int = GroupFoodDisplay.sum_group_nourriture(group)
	if rate != -4:
		_fail("Chouette stock : bilan après gardien attendu −4 (got %d)" % rate)
		return
	_gs.call("end_turn")
	if _stock_of(group) == 29:
		_ok("Chouette : tour suivant food_stock 33 → 29 (−4)")
	else:
		_fail("Chouette : tour suivant food_stock 33 → 29 (got %d)" % _stock_of(group))


func _check_clamp_on_composition() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	_gs.set("allow_new_group_from_leader", true)
	var groups: Array = _gs.get("player_groups") as Array
	var group0: Variant = groups[0]
	## Descendre un peu le stock pour voir le clamp (pas plein).
	group0.food_stock = 90
	var assassin_id: String = str(group0.heroes[2].id)
	var new_gi: int = int(_gs.call("create_group_from_hero", 0, assassin_id))
	groups = _gs.get("player_groups") as Array
	var src: Variant = groups[0]
	var dst: Variant = groups[new_gi] if new_gi >= 0 and new_gi < groups.size() else null
	var src_cargo: int = GroupFoodDisplay.sum_group_cargo(src)
	var dst_cargo: int = GroupFoodDisplay.sum_group_cargo(dst)
	var src_stock: int = _stock_of(src)
	var dst_stock: int = _stock_of(dst)
	if src_stock <= src_cargo and src_stock == mini(90, src_cargo):
		_ok("scission : stock source borné au cargo max")
	else:
		_fail(
			"scission : stock source borné (stock=%d cargo=%d)" % [src_stock, src_cargo]
		)
	if dst_stock == dst_cargo and dst_cargo > 0:
		_ok("scission : stock nouveau groupe = son cargo")
	else:
		_fail(
			"scission : stock nouveau groupe = cargo (stock=%d cargo=%d)" % [dst_stock, dst_cargo]
		)


func _check_cargo_bonus_does_not_raise_stock() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var stock_before: int = _stock_of(group)
	var cargo_before: int = GroupFoodDisplay.sum_group_cargo(group)
	var hero_n: int = group.heroes.size()
	## +5 cargo à tout le groupe via helper interne.
	_gs.call("_add_group_cargo_bonus", group, 5)
	var stock_after: int = _stock_of(group)
	var cargo_after: int = GroupFoodDisplay.sum_group_cargo(group)
	if cargo_after == cargo_before + 5 * hero_n and stock_after == stock_before:
		_ok("bonus cargo : max augmente, stock inchangé")
	else:
		_fail(
			"bonus cargo : max +%d stock inchangé (cargo %d→%d stock %d→%d)"
			% [5 * hero_n, cargo_before, cargo_after, stock_before, stock_after]
		)


func _check_save_load() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	_gs.call("end_turn")
	_gs.call("end_turn")
	## Solo : 36 − 3 − 3 = 30.
	if _stock_of(group) != 30:
		_fail("prérequis save stock 30")
		return
	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("fichier save test écrit")
		return
	var text: String = FileAccess.get_file_as_string(TEST_SAVE)
	if text.find("\"food_stock\"") >= 0:
		_ok("save contient food_stock")
	else:
		_fail("save contient food_stock")

	## Ne pas restart_campaign ici : il réécrit la save avec stock initial.
	## Modifier le stock en mémoire puis load pour vérifier la restauration.
	(_active_group() as Object).set("food_stock", 12)
	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load_campaign stock 30")
		return
	if _stock_of(_active_group()) == 30:
		_ok("load conserve stock 30")
	else:
		_fail("load conserve stock 30 (got %d)" % _stock_of(_active_group()))


func _check_legacy_and_invalid_save() -> void:
	## Legacy sans food_stock → fallback cargo.
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		_fail("écriture legacy food_stock")
		return
	file.store_string(JSON.stringify({"version": 1, "step": 0, "docks_theme": 0}))
	file = null
	_gs.call("restart_campaign")
	(_active_group() as Object).set("food_stock", 12)
	var loaded: bool = bool(_gs.call("load_campaign"))
	var cargo: int = GroupFoodDisplay.sum_group_cargo(_active_group())
	if loaded and _stock_of(_active_group()) == cargo:
		_ok("legacy sans food_stock → fallback cargo")
	else:
		_fail(
			"legacy sans food_stock → fallback cargo (stock=%d cargo=%d)"
			% [_stock_of(_active_group()), cargo]
		)

	## Invalide / négatif / trop grand.
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify({"version": 1, "step": 0, "docks_theme": 0, "food_stock": "nope"})
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	cargo = GroupFoodDisplay.sum_group_cargo(_active_group())
	if loaded and _stock_of(_active_group()) == cargo:
		_ok("food_stock invalide → fallback cargo")
	else:
		_fail("food_stock invalide → fallback cargo")

	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify({"version": 1, "step": 0, "docks_theme": 0, "food_stock": [-5, 999]})
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	cargo = GroupFoodDisplay.sum_group_cargo(_active_group())
	var stock: int = _stock_of(_active_group())
	if loaded and stock >= 0 and stock <= cargo:
		_ok("food_stock négatif/trop grand → borné [0, cargo]")
	else:
		_fail("food_stock négatif/trop grand → borné (stock=%d cargo=%d)" % [stock, cargo])


func _flush_ui(main: Control, drawer: Control) -> void:
	await process_frame
	await process_frame
	if drawer != null and drawer.has_method("open_drawer") and bool(drawer.call("is_open")):
		if drawer.has_method("_do_refresh"):
			drawer.call("_do_refresh")
	if main != null and main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame
	await process_frame


func _read_stock_label(box: Control) -> Label:
	if box == null:
		return null
	return box.find_child("GroupFoodStockValue", true, false) as Label


func _check_ui_stock_and_color() -> void:
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn UI stock")
		return
	var main: Control = packed.instantiate() as Control
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await process_frame

	var drawer: Control = main.get_node_or_null("%GroupDrawer") as Control
	await _flush_ui(main, drawer)

	var active_box: Control = main.find_child("ActiveGroupFoodBox", true, false) as Control
	var stock_lbl: Label = _read_stock_label(active_box)
	var rate_lbl: Label = (
		active_box.find_child("GroupFoodRateValue", true, false) as Label if active_box else null
	)
	var suffix: Label = (
		active_box.find_child("GroupFoodRateSuffix", true, false) as Label if active_box else null
	)
	if (
		stock_lbl != null
		and stock_lbl.text == "36"
		and rate_lbl != null
		and rate_lbl.text == "-3"
		and suffix != null
		and suffix.text == "/t"
	):
		_ok("UI actif : stock 36, bilan -3/t")
	else:
		_fail(
			"UI actif : stock 36, bilan -3/t (stock=%s rate=%s suffix=%s)"
			% [
				stock_lbl.text if stock_lbl else "?",
				rate_lbl.text if rate_lbl else "?",
				suffix.text if suffix else "?",
			]
		)

	var normal_color: Color = GroupFoodDisplay.TEXT_COLOR
	if stock_lbl != null and stock_lbl.get_theme_color("font_color") == normal_color:
		_ok("UI stock couleur normale quand non à sec")
	else:
		_fail("UI stock couleur normale quand non à sec")

	_gs.call("end_turn")
	await _flush_ui(main, drawer)
	stock_lbl = _read_stock_label(main.find_child("ActiveGroupFoodBox", true, false) as Control)
	if stock_lbl != null and stock_lbl.text == "33":
		_ok("UI actif : stock 33 après end_turn + refresh")
	else:
		_fail("UI actif : stock 33 après end_turn (got %s)" % (stock_lbl.text if stock_lbl else "?"))

	## Tiroir : scinder pour avoir une rangée non active.
	_add_start_companions()
	await _flush_ui(main, drawer)
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[2].id)
	_gs.call("create_group_from_hero", 0, hero_id)
	if drawer != null and drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	var drawer_ok := false
	if hero_list != null:
		for child in hero_list.get_children():
			if not child.has_meta("drawer_group_row"):
				continue
			var box: Control = child.find_child("GroupFoodBox", true, false) as Control
			var sl: Label = _read_stock_label(box)
			var rl: Label = box.find_child("GroupFoodRateValue", true, false) as Label if box else null
			var gi: int = int(child.get_meta("drawer_group_row"))
			var exp_stock: int = _stock_of((_gs.get("player_groups") as Array)[gi])
			var exp_rate: int = GroupFoodDisplay.sum_group_nourriture(
				(_gs.get("player_groups") as Array)[gi]
			)
			if (
				sl != null
				and sl.text == str(exp_stock)
				and rl != null
				and rl.text == GroupFoodDisplay.format_nourriture_rate(exp_rate)
			):
				drawer_ok = true
	if drawer_ok:
		_ok("UI tiroir : GroupFoodStockValue = stock du groupe")
	else:
		_fail("UI tiroir : GroupFoodStockValue = stock du groupe")

	## Mettre à sec pour la couleur rouge.
	_gs.call("restart_campaign")
	await _flush_ui(main, null)
	var g: Variant = _active_group()
	g.food_stock = 0
	await _flush_ui(main, null)
	stock_lbl = _read_stock_label(main.find_child("ActiveGroupFoodBox", true, false) as Control)
	var out_color: Color = GroupFoodDisplay.OUT_OF_FOOD_COLOR
	if (
		stock_lbl != null
		and stock_lbl.text == "0"
		and stock_lbl.get_theme_color("font_color") == out_color
		and bool(_gs.call("is_group_out_of_food", g))
	):
		_ok("UI stock rouge discret quand à sec")
	else:
		_fail("UI stock rouge discret quand à sec")

	main.queue_free()
	await process_frame
