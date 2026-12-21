extends SceneTree

## Malus temporaire Famine : stacks, stats, save/load, breakdown, UI fiche.

const WINDOW_SIZE := Vector2i(1280, 720)
const HeroStats := preload("res://scripts/stats/hero_stats.gd")
const StatBreakdownLib := preload("res://scripts/ui/stat_breakdown.gd")
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")

const TEST_SAVE := "user://test_famine_save.json"
const REAL_SAVE := "user://save.json"
const FAMINE_ICON := "res://assets/icons/status/icon_famine_white.png"
const PRIMARY_KEYS: Array[String] = [
	"vitalite", "force", "dexterite", "intelligence", "magie", "charisme"
]
const DERIVED_KEYS: Array[String] = ["nourriture", "cargo", "initiative", "aggro"]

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

	_check_icon()
	_check_famine_multiplier()
	_check_stock_then_famine_stacks()
	_check_primary_penalty_and_derived_from_effective()
	_check_recovery()
	_check_save_load()
	_check_stat_breakdown()
	_check_rm130_derived_consistency()
	await _check_ui_fiche()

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


func _approx(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps


func _active_group() -> Variant:
	return _gs.call("get_active_group")


func _stock_of(group: Variant) -> int:
	if group == null:
		return -1
	if _gs.has_method("clamp_group_food"):
		_gs.call("clamp_group_food", group)
	return int(group.food_stock)


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _check_icon() -> void:
	if not ResourceLoader.exists(FAMINE_ICON):
		_fail("icône Famine ResourceLoader.exists")
		return
	var tex: Texture2D = load(FAMINE_ICON) as Texture2D
	if tex == null:
		_fail("icône Famine chargeable")
		return
	var w: int = tex.get_width()
	var h: int = tex.get_height()
	var has_alpha := true
	var img: Image = tex.get_image()
	if img != null:
		has_alpha = img.detect_alpha() != Image.ALPHA_NONE
	elif tex is CompressedTexture2D:
		## Import VRAM : get_image peut être null en headless ; le .import force CompressMode=Lossless RGBA.
		has_alpha = true
	if w == 256 and h == 256 and has_alpha:
		_ok("icône Famine 256×256 alpha")
	else:
		_fail("icône Famine 256×256 alpha (got %dx%d alpha=%s)" % [w, h, str(has_alpha)])


func _check_famine_multiplier() -> void:
	var cases: Array = [
		[0, 1.0],
		[1, 0.95],
		[3, 0.85],
		[10, 0.5],
		[15, 0.5],
		[-3, 1.0],
	]
	var ok := true
	for entry in cases:
		var stacks: int = int(entry[0])
		var expect: float = float(entry[1])
		var got: float = HeroStats.famine_multiplier(stacks)
		if not _approx(got, expect):
			ok = false
			_fail("famine_multiplier(%d) = %s (got %s)" % [stacks, expect, got])
	if ok:
		_ok("famine_multiplier 0/1/3/10/15/négatif")


func _check_stock_then_famine_stacks() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	## Solo : stock 36, conso −3 → 12 tours jusqu'à 0.
	if _stock_of(group) != 36:
		_fail("prérequis stock 36")
		return

	## 12 tours : 36 → 33 → … → 3 → 0, sans famine (le 12e couvre encore -3).
	for i in range(12):
		_gs.call("end_turn")
		for hero_entry in group.heroes:
			if int(hero_entry.famine_stacks) != 0:
				_fail("pas de famine pendant 12 tours (tour %d stacks=%d)" % [i + 1, hero_entry.famine_stacks])
				return
	if _stock_of(group) == 0:
		_ok("12 tours : stock 36→0 sans Famine")
	else:
		_fail("12 tours : stock 36→0 (got %d)" % _stock_of(group))

	## 13e tour : stock 0, balance -3 → +1 stack.
	_gs.call("end_turn")
	var stacks1_ok := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 1:
			stacks1_ok = false
	if stacks1_ok and _stock_of(group) == 0:
		_ok("13e tour : Famine ×1, stock 0")
	else:
		_fail("13e tour : Famine ×1 (stock=%d)" % _stock_of(group))

	## Monter jusqu'à 10 sans dépasser.
	for _i in range(20):
		_gs.call("end_turn")
	var at_cap := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 10:
			at_cap = false
	if at_cap and _stock_of(group) == 0:
		_ok("plafond Famine ×10, stock reste 0")
	else:
		_fail("plafond Famine ×10 (got %d)" % int(group.heroes[0].famine_stacks))


func _expected_derived_from_hero(hero: Variant) -> Dictionary:
	## Formules RM-130 : dérivées depuis primaires effectives + armure/bouclier.
	var vit: float = float(hero.stats.get("vitalite", 0))
	var dex: float = float(hero.stats.get("dexterite", 0))
	var arm: float = float(hero.stats.get("armure", 0))
	var bou: float = float(hero.stats.get("bouclier", 0))
	var sum_p: float = 0.0
	for key in PRIMARY_KEYS:
		sum_p += float(hero.stats.get(key, 0))
	var aggro_mult: float = float(HeroStats.AGGRO_CLASS_MULTIPLIER.get(str(hero.classe), 1.0))
	var conso: int = HeroStats.food_consumption_per_hour(vit, arm, bou)
	return {
		"initiative": float(floor(vit + dex)),
		"aggro": sum_p * aggro_mult,
		"nourriture": float(HeroStats.TEMP_FOOD_PROD_PER_HOUR_BASE - conso),
		"cargo": float(HeroStats.cargo_base_from_stats(vit, arm, bou) + int(hero.cargo_bonus)),
	}


func _check_primary_penalty_and_derived_from_effective() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var baselines: Array = []
	for hero_entry in group.heroes:
		var snap := {
			"hp": int(hero_entry.hp),
			"stamina": int(hero_entry.stamina),
		}
		for key in PRIMARY_KEYS:
			snap[key] = float(hero_entry.stats.get(key, 0))
		for key in DERIVED_KEYS:
			snap[key] = float(hero_entry.stats.get(key, 0))
		baselines.append(snap)

	## Forcer 2 stacks puis vérifier.
	for hero_entry in group.heroes:
		hero_entry.set_famine_stacks(2)
		hero_entry.recompute_stats()
	var mult2: float = HeroStats.famine_multiplier(2)
	var ok2 := true
	for i in range(group.heroes.size()):
		var hero: Variant = group.heroes[i]
		var base: Dictionary = baselines[i] as Dictionary
		for key in PRIMARY_KEYS:
			var expect: float = float(base[key]) * mult2
			if not _approx(float(hero.stats.get(key, 0)), expect):
				ok2 = false
		var want: Dictionary = _expected_derived_from_hero(hero)
		for key in DERIVED_KEYS:
			if not _approx(float(hero.stats.get(key, 0)), float(want[key])):
				ok2 = false
		if int(hero.hp) != int(base["hp"]) or int(hero.stamina) != int(base["stamina"]):
			ok2 = false
	if ok2:
		_ok("×2 : primaires ×0.9, dérivées recalculées sur effectives, PV/endurance inchangés")
	else:
		_fail("×2 : primaires ×0.9, dérivées recalculées sur effectives, PV/endurance inchangés")

	for hero_entry in group.heroes:
		hero_entry.set_famine_stacks(10)
		hero_entry.recompute_stats()
	var mult10: float = HeroStats.famine_multiplier(10)
	var ok10 := true
	for i in range(group.heroes.size()):
		var hero: Variant = group.heroes[i]
		var base: Dictionary = baselines[i] as Dictionary
		for key in PRIMARY_KEYS:
			var expect: float = float(base[key]) * mult10
			if not _approx(float(hero.stats.get(key, 0)), expect):
				ok10 = false
		var want10: Dictionary = _expected_derived_from_hero(hero)
		for key in DERIVED_KEYS:
			if not _approx(float(hero.stats.get(key, 0)), float(want10[key])):
				ok10 = false
	if ok10:
		_ok("×10 : primaires ×0.5, dérivées recalculées sur effectives")
	else:
		_fail("×10 : primaires ×0.5, dérivées recalculées sur effectives")


func _check_recovery() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	for hero_entry in group.heroes:
		hero_entry.set_famine_stacks(3)
		hero_entry.recompute_stats()
	group.food_stock = GroupFoodDisplay.sum_group_cargo(group)

	_gs.call("end_turn")
	var after1 := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 2:
			after1 = false
	if after1:
		_ok("récupération : 3 → 2 avec nourriture")
	else:
		_fail("récupération : 3 → 2 (got %d)" % int(group.heroes[0].famine_stacks))

	## Remplir le stock à chaque tour pour forcer la récupération jusqu'à 0.
	for _i in range(5):
		group.food_stock = GroupFoodDisplay.sum_group_cargo(group)
		_gs.call("end_turn")
	var at_zero := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 0:
			at_zero = false
	if at_zero:
		_ok("récupération jusqu'à 0, jamais négatif")
	else:
		_fail("récupération jusqu'à 0 (got %d)" % int(group.heroes[0].famine_stacks))

	## Balance 0 (nourriture nette forcée à 0 sans recompute) : récupère aussi −1 stack.
	_gs.call("restart_campaign")
	group = _active_group()
	for hero_entry in group.heroes:
		hero_entry.set_famine_stacks(2)
		hero_entry.recompute_stats()
		hero_entry.stats["nourriture"] = 0.0
	group.food_stock = 10
	var rate: int = GroupFoodDisplay.sum_group_nourriture(group)
	if rate != 0:
		_fail("prérequis balance 0 pour test récupération (rate=%d)" % rate)
		return
	_gs.call("end_turn")
	var bal0_ok := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 1:
			bal0_ok = false
	if bal0_ok:
		_ok("balance 0 : récupération -1 stack")
	else:
		_fail("balance 0 : récupération -1 stack (got %d)" % int(group.heroes[0].famine_stacks))


func _check_save_load() -> void:
	_gs.call("restart_campaign")
	## Compagnons pour sérialiser plusieurs colonnes ; le load restaure tout le groupe.
	_add_start_companions()
	var group: Variant = _active_group()
	group.heroes[0].set_famine_stacks(4)
	group.heroes[1].set_famine_stacks(7)
	group.heroes[2].set_famine_stacks(0)
	for hero_entry in group.heroes:
		hero_entry.recompute_stats()
	_gs.call("save_campaign")

	group.heroes[0].set_famine_stacks(0)
	group.heroes[1].set_famine_stacks(0)
	var loaded: bool = bool(_gs.call("load_campaign"))
	if not loaded:
		_fail("load_campaign famine")
		return
	group = _active_group()
	if (
		group.heroes.size() == 3
		and int(group.heroes[0].famine_stacks) == 4
		and int(group.heroes[1].famine_stacks) == 7
		and int(group.heroes[2].famine_stacks) == 0
	):
		_ok("save/load conserve famine_stacks")
	else:
		_fail(
			"save/load famine (size=%d got %d/%d/%d)"
			% [
				group.heroes.size(),
				group.heroes[0].famine_stacks if group.heroes.size() > 0 else -1,
				group.heroes[1].famine_stacks if group.heroes.size() > 1 else -1,
				group.heroes[2].famine_stacks if group.heroes.size() > 2 else -1,
			]
		)

	## Ancienne sauvegarde sans champ → 0.
	var legacy := {"version": 1, "step": 0, "docks_theme": 0}
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	group.heroes[0].set_famine_stacks(9)
	_gs.call("load_campaign")
	group = _active_group()
	var legacy_ok := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 0:
			legacy_ok = false
	if legacy_ok:
		_ok("legacy sans famine_stacks → 0")
	else:
		_fail("legacy sans famine_stacks → 0")

	## Hors bornes → borné (solo : seule la 1re valeur s'applique).
	var oversized := {
		"version": 1,
		"step": 0,
		"docks_theme": 0,
		"famine_stacks": [[15, -2, 3]],
	}
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(oversized))
	file.close()
	_gs.call("load_campaign")
	group = _active_group()
	if group.heroes.size() == 1 and int(group.heroes[0].famine_stacks) == 10:
		_ok("famine_stacks hors bornes → clamp 0…10")
	else:
		_fail(
			"famine_stacks clamp (size=%d got %d)"
			% [
				group.heroes.size(),
				group.heroes[0].famine_stacks if group.heroes.size() > 0 else -1,
			]
		)

	_gs.call("restart_campaign")
	group = _active_group()
	var reset_ok := true
	for hero_entry in group.heroes:
		if int(hero_entry.famine_stacks) != 0:
			reset_ok = false
	if reset_ok:
		_ok("restart_campaign remet famine_stacks à 0")
	else:
		_fail("restart_campaign remet famine_stacks à 0")


func _check_stat_breakdown() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var hero: Variant = group.heroes[0]

	hero.set_famine_stacks(0)
	hero.recompute_stats()
	var no_line := true
	for key in PRIMARY_KEYS:
		var bd: Dictionary = StatBreakdownLib.for_hero(hero, key)
		if not StatBreakdownLib.breakdown_is_consistent(bd):
			no_line = false
		for m in bd.get("modifiers", []):
			if str(m.get("source", "")).begins_with("Starvation"):
				no_line = false
	if no_line:
		_ok("breakdown : pas de ligne Famine à 0 stack")
	else:
		_fail("breakdown : pas de ligne Famine à 0 stack")

	hero.set_famine_stacks(3)
	hero.recompute_stats()
	var with_line := true
	for key in PRIMARY_KEYS:
		var bd: Dictionary = StatBreakdownLib.for_hero(hero, key)
		if not StatBreakdownLib.breakdown_is_consistent(bd):
			with_line = false
			_fail("breakdown incohérent %s avec Famine" % key)
		var found := false
		for m in bd.get("modifiers", []):
			if str(m.get("source", "")) == "Starvation ×3":
				found = true
				## Delta ≤ 0 (négatif, ou 0 si primaire grown nulle).
				if int(m.get("amount", 1)) > 0:
					with_line = false
					_fail("Famine ×3 doit être ≤ 0 sur %s" % key)
		if not found:
			with_line = false
			_fail("ligne Famine ×3 absente sur %s" % key)
		## Couleur #F06060 via kind negative dans lines.
		var kind_ok := false
		for line in bd.get("lines", []):
			if str(line.get("source", "")) == "(Starvation ×3)" and str(line.get("kind", "")) == "negative":
				kind_ok = true
		if not kind_ok:
			with_line = false
			_fail("ligne Famine kind=negative sur %s" % key)
	for key in DERIVED_KEYS:
		var bd2: Dictionary = StatBreakdownLib.for_hero(hero, key)
		for m in bd2.get("modifiers", []):
			if str(m.get("source", "")).begins_with("Starvation"):
				with_line = false
				_fail("pas de ligne Famine sur dérivée %s" % key)
		if not StatBreakdownLib.breakdown_is_consistent(bd2):
			with_line = false
			_fail("dérivée %s incohérente avec Famine" % key)
	if with_line:
		_ok("breakdown : ligne Famine ×3 rouge sur primaires, absente sur dérivées")
	else:
		_fail("breakdown : ligne Famine ×3 rouge sur primaires, absente sur dérivées")


func _check_rm130_derived_consistency() -> void:
	## RM-130 : fiche = hero.stats = total popup ; lignes d'entrée = réelles arrondies ;
	## conso / cargo de groupe suivent les effectives (Famine 2 et 10).
	_gs.call("restart_campaign")
	var group: Variant = _active_group()
	var stacks_cases: Array[int] = [2, 10]
	var all_ok := true
	for stacks in stacks_cases:
		for hero_entry in group.heroes:
			hero_entry.set_famine_stacks(stacks)
			hero_entry.recompute_stats()
		var want_rate: int = 0
		var want_cargo: int = 0
		for hero_entry in group.heroes:
			var want: Dictionary = _expected_derived_from_hero(hero_entry)
			for key in DERIVED_KEYS:
				if not _approx(float(hero_entry.stats.get(key, 0)), float(want[key])):
					all_ok = false
					_fail("RM-130 Famine ×%d : %s stats ≠ formule" % [stacks, key])
			for key in DERIVED_KEYS:
				var bd: Dictionary = StatBreakdownLib.for_hero(hero_entry, key)
				if int(bd.get("total", -999)) != int(round(float(hero_entry.stats.get(key, 0)))):
					all_ok = false
					_fail("RM-130 Famine ×%d : popup %s total ≠ fiche" % [stacks, key])
				if not StatBreakdownLib.breakdown_is_consistent(bd):
					all_ok = false
					_fail("RM-130 Famine ×%d : popup %s incohérent" % [stacks, key])
				## Première ligne d'entrée = valeur réelle arrondie (Vitalité / Force…).
				var lines: Array = bd.get("lines", []) as Array
				if lines.is_empty() or str(lines[0].get("type", "")) != "term":
					all_ok = false
					_fail("RM-130 Famine ×%d : popup %s sans terme d'entrée" % [stacks, key])
			want_rate += int(round(float(hero_entry.stats.get("nourriture", 0))))
			want_cargo += int(hero_entry.stats.get("cargo", 0))
		if GroupFoodDisplay.sum_group_nourriture(group) != want_rate:
			all_ok = false
			_fail("RM-130 Famine ×%d : conso groupe ≠ somme effectives" % stacks)
		if GroupFoodDisplay.sum_group_cargo(group) != want_cargo:
			all_ok = false
			_fail("RM-130 Famine ×%d : cargo groupe ≠ somme effectives" % stacks)
	if all_ok:
		_ok("RM-130 : dérivées/fiche/popup/groupe cohérents sous Famine ×2 et ×10")


func _check_ui_fiche() -> void:
	_gs.call("restart_campaign")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		return
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("instantiate main.tscn")
		return
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame

	var detail: Control = _main.get_node_or_null("%CharacterDetailPanel") as Control
	if detail == null:
		_fail("%CharacterDetailPanel exists")
		return
	_ok("%CharacterDetailPanel exists")

	var group: Variant = _active_group()
	var hero: Variant = group.heroes[0]
	detail.call("open_hero", hero)
	await process_frame
	await process_frame

	if detail.find_child("FamineRow", true, false) == null:
		_ok("FamineRow absent (déplacé vers Passifs temporaires)")
	else:
		_fail("FamineRow absent (déplacé vers Passifs temporaires)")

	var temp_zone: Control = detail.find_child("TemporaryTraitsZone", true, false) as Control
	var temp_icons: Control = detail.find_child("TemporaryTraitsIcons", true, false) as Control
	var perm_zone: Control = detail.find_child("PermanentTraitsZone", true, false) as Control
	if temp_zone == null or temp_icons == null or perm_zone == null:
		_fail("TemporaryTraitsZone / TemporaryTraitsIcons présents")
		return

	## 0 stack : aucun FamineSlot, 3 fantômes.
	var slot0: Control = temp_icons.find_child("FamineSlot", true, false) as Control
	var ghosts0 := 0
	for child in temp_icons.get_children():
		if str(child.name).begins_with("TraitGhost"):
			ghosts0 += 1
	if slot0 == null and ghosts0 == 3:
		_ok("0 stack : pas de FamineSlot, 3 fantômes")
	else:
		_fail("0 stack : pas de FamineSlot, 3 fantômes (slot=%s ghosts=%d)" % [slot0 != null, ghosts0])

	hero.set_famine_stacks(3)
	hero.recompute_stats()
	detail.call("_refresh_all")
	await process_frame
	await process_frame

	var slot: Control = temp_icons.get_child(0) as Control if temp_icons.get_child_count() > 0 else null
	var icon: TextureRect = null
	var stacks_lbl: Label = null
	if slot != null and slot.name == "FamineSlot":
		icon = slot.find_child("FamineIcon", true, false) as TextureRect
		stacks_lbl = slot.find_child("FamineStacksLabel", true, false) as Label
	var in_temp_zone := (
		slot != null
		and temp_zone.find_child("FamineSlot", true, false) == slot
		and perm_zone.find_child("FamineSlot", true, false) == null
	)
	var tex_ok := (
		in_temp_zone
		and icon != null
		and icon.texture != null
		and str(icon.texture.resource_path).ends_with("icon_famine_white.png")
		and stacks_lbl != null
		and stacks_lbl.text == "×3"
	)
	if tex_ok:
		_ok("FamineSlot 1er enfant TemporaryTraitsIcons ×3 avec icône")
	else:
		_fail(
			"FamineSlot 1er enfant TemporaryTraitsIcons ×3 (name=%s stacks=%s)"
			% [slot.name if slot else "null", stacks_lbl.text if stacks_lbl else "null"]
		)

	## Mise à jour du badge après changement de stacks.
	hero.set_famine_stacks(5)
	hero.recompute_stats()
	detail.call("_refresh_all")
	await process_frame
	await process_frame
	slot = temp_icons.get_child(0) as Control if temp_icons.get_child_count() > 0 else null
	stacks_lbl = slot.find_child("FamineStacksLabel", true, false) as Label if slot else null
	if slot != null and slot.name == "FamineSlot" and stacks_lbl != null and stacks_lbl.text == "×5":
		_ok("badge FamineStacksLabel se met à jour (×5)")
	else:
		_fail("badge FamineStacksLabel se met à jour (got %s)" % (stacks_lbl.text if stacks_lbl else "null"))

	## Avec un trait temporaire : Famine reste 1er, trait en 2e.
	hero.set_famine_stacks(3)
	hero.temporary_traits = [
		{
			"id": "test_temp_famine",
			"name": "Bénédiction",
			"icon_path": "",
			"description": "Trait temporaire de test famine",
		}
	]
	hero.recompute_stats()
	detail.call("_refresh_all")
	await process_frame
	await process_frame
	var first: Control = temp_icons.get_child(0) as Control if temp_icons.get_child_count() > 0 else null
	var second: Control = temp_icons.get_child(1) as Control if temp_icons.get_child_count() > 1 else null
	if (
		first != null
		and first.name == "FamineSlot"
		and second != null
		and second.name == "TraitIcon0"
	):
		_ok("Famine 1er + trait temporaire 2e")
	else:
		_fail(
			"Famine 1er + trait temporaire 2e (got %s / %s)"
			% [first.name if first else "null", second.name if second else "null"]
		)

	## Infobulle au survol du slot Famine.
	var popup: Control = detail.find_child("HoverDetailPopup", true, false) as Control
	var title_lbl: Label = popup.find_child("HoverDetailTitle", true, false) as Label if popup else null
	var body_lbl: Label = popup.find_child("HoverDetailBody", true, false) as Label if popup else null
	first.mouse_entered.emit()
	await process_frame
	await process_frame
	var tip_ok := (
		popup != null
		and popup.visible
		and title_lbl != null
		and title_lbl.text == "Starvation"
		and body_lbl != null
		and body_lbl.text.contains("-5%")
		and body_lbl.text.contains("×3")
	)
	if tip_ok:
		_ok("infobulle Famine ouvrable")
	else:
		_fail("infobulle Famine ouvrable")
	if first != null:
		first.mouse_exited.emit()

	## Retour à 0 : plus de FamineSlot, 3 fantômes (traits temporaires remis à vide).
	hero.set_famine_stacks(0)
	hero.temporary_traits = []
	hero.recompute_stats()
	detail.call("_refresh_all")
	await process_frame
	var gone: Control = temp_icons.find_child("FamineSlot", true, false) as Control
	var ghosts_end := 0
	for child in temp_icons.get_children():
		if str(child.name).begins_with("TraitGhost"):
			ghosts_end += 1
	if gone == null and ghosts_end == 3:
		_ok("0 stack : FamineSlot retiré, 3 fantômes")
	else:
		_fail("0 stack : FamineSlot retiré, 3 fantômes")

	detail.call("close_panel")
