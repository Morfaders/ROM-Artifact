extends SceneTree

## Encart nourriture à droite des groupes (tiroir + rangée active).

const WINDOW_SIZE := Vector2i(1280, 720)
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")
const ChurchDeckScript := preload("res://scripts/cards/church_deck.gd")

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _temp_save: String = ""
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

	_temp_save = "user://test_groupe_nourriture_save.json"
	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	_gs.call("restart_campaign")
	_gs.set("allow_new_group_from_leader", true)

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

	var drawer: Control = main.get_node_or_null("%GroupDrawer") as Control
	if drawer == null:
		_fail("%GroupDrawer exists")
		main.queue_free()
		_finish()
		return
	_ok("%GroupDrawer exists")

	await _check_active_row_food(main)
	await _check_drawer_rows_and_placement(main, drawer)
	await _check_two_groups_own_values(main, drawer)
	await _check_transfer_updates(main, drawer)
	await _check_gourde_cargo_plus_10(main, drawer)
	await _check_empty_group_zero(main, drawer)
	await _check_no_food_on_create_or_banner(main, drawer)
	await _check_active_box_follows_active_group(main, drawer)
	_check_helper_sums()
	_check_chouette_food_rate()

	main.queue_free()
	_finish()


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else "user://save.json")
	if _temp_save != "" and FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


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


func _expected_for_group(group_index: int) -> Dictionary:
	var groups: Array = _gs.get("player_groups") as Array
	if group_index < 0 or group_index >= groups.size():
		return {"stock": 0, "cargo": 0, "rate": 0}
	var group: Variant = groups[group_index]
	if _gs.has_method("clamp_group_food"):
		_gs.call("clamp_group_food", group)
	return {
		"stock": int(group.food_stock),
		"cargo": GroupFoodDisplay.sum_group_cargo(group),
		"rate": GroupFoodDisplay.sum_group_nourriture(group),
	}


func _read_food_box(box: Control) -> Dictionary:
	if box == null:
		return {}
	var stock: Label = box.find_child("GroupFoodStockValue", true, false) as Label
	var rate: Label = box.find_child("GroupFoodRateValue", true, false) as Label
	var icon_stock: TextureRect = box.find_child("GroupFoodStockIcon", true, false) as TextureRect
	var icon_rate: TextureRect = box.find_child("GroupFoodRateIcon", true, false) as TextureRect
	var suffix: Label = box.find_child("GroupFoodRateSuffix", true, false) as Label
	var stock_path := ""
	var rate_path := ""
	if icon_stock != null and icon_stock.texture != null:
		stock_path = str(icon_stock.texture.resource_path)
	if icon_rate != null and icon_rate.texture != null:
		rate_path = str(icon_rate.texture.resource_path)
	return {
		"stock": stock.text if stock else "",
		"rate": rate.text if rate else "",
		"suffix": suffix.text if suffix else "",
		"has_icons": icon_stock != null and icon_stock.texture != null and icon_rate != null and icon_rate.texture != null,
		"stock_icon_path": stock_path,
		"rate_icon_path": rate_path,
		"box": box,
	}


func _drawer_group_rows(drawer: Control) -> Array[Control]:
	var out: Array[Control] = []
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	if hero_list == null:
		return out
	for child in hero_list.get_children():
		if child.has_meta("drawer_group_row"):
			out.append(child as Control)
	return out


func _food_box_of_row(row: Control) -> Control:
	if row == null:
		return null
	return row.find_child("GroupFoodBox", true, false) as Control


func _last_slot_of_row(row: Control) -> Control:
	var slots: HBoxContainer = row.get_node_or_null("SlotsRow") as HBoxContainer
	if slots == null:
		return null
	var last: Control = null
	for i in range(mini(slots.get_child_count(), int(_gs.MAX_HEROES_PER_GROUP))):
		var child: Control = slots.get_child(i) as Control
		if child != null and child.has_method("setup"):
			last = child
	return last


func _check_box_values(box: Control, want_stock: int, want_rate: int, label: String) -> void:
	var data: Dictionary = _read_food_box(box)
	var want_rate_txt: String = GroupFoodDisplay.format_nourriture_rate(want_rate)
	var want_icon := GroupFoodDisplay.FOOD_ICON_PATH
	var ok := (
		box != null
		and box.visible
		and str(data.get("stock", "")) == str(want_stock)
		and str(data.get("rate", "")) == want_rate_txt
		and str(data.get("suffix", "")) == "/t"
		and bool(data.get("has_icons", false))
		and str(data.get("stock_icon_path", "")) == want_icon
		and str(data.get("rate_icon_path", "")) == want_icon
	)
	if ok:
		_ok(label)
	else:
		_fail(
			"%s (stock=%s want=%d rate=%s want=%s suffix=%s icons=%s stock_icon=%s rate_icon=%s)"
			% [
				label,
				data.get("stock", "?"),
				want_stock,
				data.get("rate", "?"),
				want_rate_txt,
				data.get("suffix", "?"),
				data.get("has_icons", false),
				data.get("stock_icon_path", "?"),
				data.get("rate_icon_path", "?"),
			]
		)


func _check_food_icons(box: Control, label: String) -> void:
	var data: Dictionary = _read_food_box(box)
	var want_icon := GroupFoodDisplay.FOOD_ICON_PATH
	var ok := (
		box != null
		and bool(data.get("has_icons", false))
		and str(data.get("stock_icon_path", "")) == want_icon
		and str(data.get("rate_icon_path", "")) == want_icon
		and want_icon.ends_with("icon_food_white.png")
	)
	if ok:
		_ok("%s icônes = icon_food_white.png" % label)
	else:
		_fail(
			"%s icônes = icon_food_white.png (stock=%s rate=%s)"
			% [label, data.get("stock_icon_path", "?"), data.get("rate_icon_path", "?")]
		)


func _check_active_row_food(main: Control) -> void:
	_gs.call("restart_campaign")
	await _flush_ui(main, null)
	var box: Control = main.find_child("ActiveGroupFoodBox", true, false) as Control
	var exp: Dictionary = _expected_for_group(int(_gs.get("active_group_index")))
	_check_box_values(box, int(exp["stock"]), int(exp["rate"]), "ActiveGroupFoodBox valeurs groupe actif")
	_check_food_icons(box, "ActiveGroupFoodBox")
	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	if box != null and portrait_row != null:
		var last_slot: Control = portrait_row.get_child(mini(4, portrait_row.get_child_count() - 1)) as Control
		var box_rect: Rect2 = box.get_global_rect()
		var slot_rect: Rect2 = last_slot.get_global_rect()
		if box_rect.position.x >= slot_rect.end.x - 1.0:
			_ok("ActiveGroupFoodBox à droite du dernier portrait")
		else:
			_fail(
				"ActiveGroupFoodBox à droite du dernier portrait (box.x=%.1f last.end=%.1f)"
				% [box_rect.position.x, slot_rect.end.x]
			)
		var vp: Rect2 = main.get_viewport_rect()
		if box_rect.end.x <= vp.end.x + 1.0 and box_rect.position.x >= vp.position.x - 1.0:
			_ok("ActiveGroupFoodBox dans l'écran")
		else:
			_fail("ActiveGroupFoodBox dans l'écran")


func _check_drawer_rows_and_placement(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	## Deux groupes colocalisés : actif + un autre avec un héros.
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[2].id)
	_gs.call("create_group_from_hero", 0, hero_id)
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)

	var rows: Array[Control] = _drawer_group_rows(drawer)
	if rows.size() >= 1:
		_ok("tiroir : au moins une rangée de groupe (non active)")
	else:
		_fail("tiroir : au moins une rangée de groupe (got %d)" % rows.size())

	for row in rows:
		var gi: int = int(row.get_meta("drawer_group_row"))
		var food: Control = _food_box_of_row(row)
		var exp: Dictionary = _expected_for_group(gi)
		_check_box_values(
			food,
			int(exp["stock"]),
			int(exp["rate"]),
			"GroupFoodBox rangée gi=%d" % gi
		)
		var last_slot: Control = _last_slot_of_row(row)
		if food != null and last_slot != null:
			var fr: Rect2 = food.get_global_rect()
			var sr: Rect2 = last_slot.get_global_rect()
			var no_overlap := fr.position.x >= sr.end.x - 1.0
			if no_overlap:
				_ok("GroupFoodBox gi=%d à droite sans chevauchement" % gi)
			else:
				_fail(
					"GroupFoodBox gi=%d à droite (box.x=%.1f slot.end=%.1f)"
					% [gi, fr.position.x, sr.end.x]
				)

	var panel: Control = drawer.get_node_or_null("%DrawerPanel") as Control
	if panel != null:
		var pr: Rect2 = panel.get_global_rect()
		var host_w: float = drawer.get_global_rect().size.x
		if pr.end.x <= host_w + 2.0 and pr.position.x >= -2.0:
			_ok("panneau tiroir élargi reste dans l'écran")
		else:
			_fail("panneau tiroir élargi reste dans l'écran (right=%.1f host=%.1f)" % [pr.end.x, host_w])


func _check_two_groups_own_values(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	_gs.call("init_group_food_stock", (_gs.get("player_groups") as Array)[0])
	var groups: Array = _gs.get("player_groups") as Array
	## Assassin seul (cargo 12 / −1) vs mdps+tank (84 / −7) → valeurs distinctes.
	var assassin_id: String = str(groups[0].heroes[2].id)
	var new_gi: int = int(_gs.call("create_group_from_hero", 0, assassin_id))
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)

	var rows: Array[Control] = _drawer_group_rows(drawer)
	var seen: Dictionary = {}
	for row in rows:
		var gi: int = int(row.get_meta("drawer_group_row"))
		seen[gi] = _food_box_of_row(row)
	var exp_new: Dictionary = _expected_for_group(new_gi)
	## Rangée non active = new_gi (actif reste 0, bannière sans slots).
	if new_gi >= 0 and seen.has(new_gi):
		_check_box_values(
			seen[new_gi] as Control,
			int(exp_new["stock"]),
			int(exp_new["rate"]),
			"2 groupes : encart propre du groupe non actif"
		)
	else:
		_fail("2 groupes : rangée non active introuvable (new_gi=%d)" % new_gi)

	## Actif en bas.
	var active_box: Control = main.find_child("ActiveGroupFoodBox", true, false) as Control
	var exp_active: Dictionary = _expected_for_group(int(_gs.get("active_group_index")))
	_check_box_values(
		active_box,
		int(exp_active["stock"]),
		int(exp_active["rate"]),
		"2 groupes : ActiveGroupFoodBox = groupe actif"
	)
	if (
		int(exp_new["stock"]) != int(exp_active["stock"])
		and int(exp_new["rate"]) != int(exp_active["rate"])
	):
		_ok("2 groupes : stocks et bilans distincts entre actif et autre")
	else:
		_fail("2 groupes : stocks et bilans distincts entre actif et autre")


func _check_transfer_updates(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	_gs.call("init_group_food_stock", (_gs.get("player_groups") as Array)[0])
	_gs.call("add_group")
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[2].id)
	var stock_src_before: int = int(_expected_for_group(0)["stock"])
	var cargo_src_before: int = int(_expected_for_group(0)["cargo"])
	_gs.call("transfer_hero", 0, hero_id, 1)
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)

	var exp0: Dictionary = _expected_for_group(0)
	var exp1: Dictionary = _expected_for_group(1)
	var active_box: Control = main.find_child("ActiveGroupFoodBox", true, false) as Control
	_check_box_values(
		active_box,
		int(exp0["stock"]),
		int(exp0["rate"]),
		"après transfert : ActiveGroupFoodBox mis à jour"
	)
	## Source : stock borné au nouveau cargo ; cible vide → stock reste 0 (pas d'auto-remplissage).
	if (
		int(exp0["stock"]) <= int(exp0["cargo"])
		and int(exp0["cargo"]) < cargo_src_before
		and int(exp0["stock"]) <= stock_src_before
		and int(exp1["cargo"]) > 0
		and int(exp1["stock"]) == 0
	):
		_ok("après transfert : stock source borné, cible inchangée (0)")
	else:
		_fail(
			"après transfert : stock/cargo (src stock %d→%d cargo %d→%d dst stock=%d cargo=%d)"
			% [
				stock_src_before,
				int(exp0["stock"]),
				cargo_src_before,
				int(exp0["cargo"]),
				int(exp1["stock"]),
				int(exp1["cargo"]),
			]
		)

	var rows: Array[Control] = _drawer_group_rows(drawer)
	for row in rows:
		var gi: int = int(row.get_meta("drawer_group_row"))
		var exp: Dictionary = _expected_for_group(gi)
		_check_box_values(
			_food_box_of_row(row),
			int(exp["stock"]),
			int(exp["rate"]),
			"après transfert : encart tiroir gi=%d" % gi
		)


func _check_gourde_cargo_plus_10(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)
	var before_cargo: int = int(_expected_for_group(0)["cargo"])
	var before_stock: int = int(_expected_for_group(0)["stock"])
	var gourde: Variant = ChurchDeckScript.make_gourde()
	var result: Dictionary = _gs.call("activate_card", gourde, -1, [0]) as Dictionary
	if not bool(result.get("ok", false)):
		_fail("Gourde activée pour +10 cargo")
		return
	await _flush_ui(main, drawer)
	var after_cargo: int = int(_expected_for_group(0)["cargo"])
	var after_stock: int = int(_expected_for_group(0)["stock"])
	var active_box: Control = main.find_child("ActiveGroupFoodBox", true, false) as Control
	if after_cargo == before_cargo + 10:
		_ok("après Gourde : cargo groupe +10")
	else:
		_fail("après Gourde : cargo groupe +10 (before=%d after=%d)" % [before_cargo, after_cargo])
	if after_stock == before_stock:
		_ok("après Gourde : stock inchangé (pas d'auto-remplissage)")
	else:
		_fail("après Gourde : stock inchangé (before=%d after=%d)" % [before_stock, after_stock])
	_check_box_values(
		active_box, after_stock, int(_expected_for_group(0)["rate"]), "après Gourde : ActiveGroupFoodBox"
	)


func _check_empty_group_zero(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)
	var empty_gi: int = -1
	var groups: Array = _gs.get("player_groups") as Array
	for i in range(groups.size()):
		if (groups[i].heroes as Array).is_empty():
			empty_gi = i
			break
	if empty_gi < 0:
		_fail("groupe vide créé")
		return
	var rows: Array[Control] = _drawer_group_rows(drawer)
	var found := false
	for row in rows:
		if int(row.get_meta("drawer_group_row")) != empty_gi:
			continue
		found = true
		_check_box_values(_food_box_of_row(row), 0, 0, "groupe vide → 0 et 0")
	if not found:
		## Groupe vide non actif : doit apparaître dans le tiroir.
		_fail("groupe vide : rangée tiroir introuvable")


func _check_no_food_on_create_or_banner(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_gs.call("add_group")
	if drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
	await _flush_ui(main, drawer)
	var hero_list: VBoxContainer = drawer.get_node_or_null("%DrawerHeroList") as VBoxContainer
	var create_ok := true
	var banner_ok := true
	for child in hero_list.get_children():
		if child.has_meta("drawer_create_row") or child.name == "CreateRow":
			if child.find_child("GroupFoodBox", true, false) != null:
				create_ok = false
		if child.has_meta("drawer_active_banner") or child.name == "ActiveGroupBanner":
			if child.find_child("GroupFoodBox", true, false) != null:
				banner_ok = false
	if create_ok:
		_ok("pas d'encart sur CreateRow")
	else:
		_fail("pas d'encart sur CreateRow")
	if banner_ok:
		_ok("pas d'encart sur ActiveGroupBanner")
	else:
		_fail("pas d'encart sur ActiveGroupBanner")


func _check_active_box_follows_active_group(main: Control, drawer: Control) -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var groups: Array = _gs.get("player_groups") as Array
	var hero_id: String = str(groups[0].heroes[1].id)
	var new_gi: int = int(_gs.call("create_group_from_hero", 0, hero_id))
	await _flush_ui(main, drawer)
	var box: Control = main.find_child("ActiveGroupFoodBox", true, false) as Control
	var exp0: Dictionary = _expected_for_group(0)
	_check_box_values(box, int(exp0["stock"]), int(exp0["rate"]), "avant select : actif = groupe 0")
	_gs.call("select_group", new_gi)
	await _flush_ui(main, drawer)
	var exp_new: Dictionary = _expected_for_group(new_gi)
	box = main.find_child("ActiveGroupFoodBox", true, false) as Control
	_check_box_values(
		box,
		int(exp_new["stock"]),
		int(exp_new["rate"]),
		"après select : ActiveGroupFoodBox suit le groupe actif"
	)


func _check_helper_sums() -> void:
	_gs.call("restart_campaign")
	var group: Variant = (_gs.get("player_groups") as Array)[0]
	var cargo: int = GroupFoodDisplay.sum_group_cargo(group)
	var rate: int = GroupFoodDisplay.sum_group_nourriture(group)
	## Solo mdps : 36 / −3
	if cargo == 36 and rate == -3:
		_ok("helper : cargo 36 et nourriture −3 (solo de départ)")
	else:
		_fail("helper : cargo 36 et nourriture −3 (got cargo=%d rate=%d)" % [cargo, rate])
	if GroupFoodDisplay.format_nourriture_rate(-3) == "-3":
		_ok("format nourriture négatif avec signe −")
	else:
		_fail("format nourriture négatif avec signe −")
	if GroupFoodDisplay.format_nourriture_rate(0) == "0":
		_ok("format nourriture zéro = 0")
	else:
		_fail("format nourriture zéro = 0")


func _check_chouette_food_rate() -> void:
	## Chouette sur le porteur : bilan groupe −4 en solo (un −1 de plus).
	_gs.call("restart_campaign")
	var group: Variant = (_gs.get("player_groups") as Array)[0]
	var rate_before: int = GroupFoodDisplay.sum_group_nourriture(group)
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var card: Variant = null
	for c in ChurchDeckScript.build_example_hand():
		if c != null and str(c.id) == "veillee":
			card = c
			break
	if card == null:
		_fail("Chouette nourriture : carte veillee absente")
		return
	_gs.call("activate_card", card, -1, [])
	for hero_entry in group.heroes:
		hero_entry.recompute_stats()
	var rate_after: int = GroupFoodDisplay.sum_group_nourriture(group)
	if rate_before == -3 and rate_after == -4:
		_ok("Chouette : sum_group_nourriture −3 → −4")
	else:
		_fail(
			"Chouette : sum_group_nourriture (avant=%d après=%d)"
			% [rate_before, rate_after]
		)
