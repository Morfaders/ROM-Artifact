extends SceneTree

## Décomposition stats au survol (total en bas, sous-totaux, façon opération posée).

const WINDOW_SIZE := Vector2i(1280, 720)
const TEST_SAVE := "user://test_stat_breakdown_save.json"
const REAL_SAVE := "user://save.json"
const StatBreakdownLib := preload("res://scripts/ui/stat_breakdown.gd")
const StatDescriptions := preload("res://scripts/ui/stat_descriptions.gd")
const ChurchDeckScript := preload("res://scripts/cards/church_deck.gd")
const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")
const HeroSheetContentLib := preload("res://scripts/ui/hero_sheet_content.gd")

const STAT_ORDER_KEYS: Array[String] = [
	"vitalite",
	"dexterite",
	"force",
	"magie",
	"intelligence",
	"charisme",
	"armure",
	"bouclier",
	"aggro",
	"initiative",
	"nourriture",
	"cargo",
]

const AGGRO_SOURCES: Array[String] = [
	"(Strength)",
	"(Dexterity)",
	"(Vitality)",
	"(Intelligence)",
	"(Magic)",
	"(Charisma)",
]

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""
var _main: Control = null
var _detail: Control = null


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
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("instantiate main.tscn")
		_finish()
		return
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame

	_detail = _main.get_node_or_null("%CharacterDetailPanel") as Control
	if _detail == null:
		_fail("%CharacterDetailPanel exists")
		_finish()
		return
	_ok("%CharacterDetailPanel exists")

	_check_sums_all_stats_two_heroes()
	await _check_nourriture_structure_ui()
	await _check_chouette_nourriture_ui()
	await _check_cargo_no_modifier_ui()
	await _check_cargo_gourde_ui()
	await _check_cargo_group_bonus_ui()
	await _check_cargo_gourde_plus_group_ui()
	await _check_primary_growth_ui()
	await _check_aggro_structure_ui()
	await _check_initiative_structure_ui()
	await _check_rm130_famine_effective_terms()
	await _check_repas_and_passifs_no_fake_mods()
	await _check_item_and_passif_hover_unchanged()
	await _check_negative_mod_color_direct()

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


func _add_start_companions() -> void:
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _hero(index: int) -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null or index < 0 or index >= group.heroes.size():
		return null
	return group.heroes[index]


func _popup_nodes() -> Dictionary:
	var popup: Control = _detail.find_child("HoverDetailPopup", true, false) as Control
	var title: Label = null
	var body: Label = null
	var total_top: Label = null
	var final_total: Control = null
	var desc: Label = null
	var sep_top: Control = null
	var sep_bottom: Control = null
	var grid: Control = null
	var stat_block: Control = null
	if popup != null:
		title = popup.find_child("HoverDetailTitle", true, false) as Label
		body = popup.find_child("HoverDetailBody", true, false) as Label
		total_top = popup.find_child("StatTotal", true, false) as Label
		final_total = popup.find_child("StatFinalTotal", true, false) as Control
		desc = popup.find_child("StatDescription", true, false) as Label
		sep_top = popup.find_child("StatSepTop", true, false) as Control
		sep_bottom = popup.find_child("StatSepBottom", true, false) as Control
		grid = popup.find_child("StatBreakdownGrid", true, false) as Control
		stat_block = popup.find_child("StatBlock", true, false) as Control
	return {
		"popup": popup,
		"title": title,
		"body": body,
		"total_top": total_top,
		"final_total": final_total,
		"desc": desc,
		"sep_top": sep_top,
		"sep_bottom": sep_bottom,
		"grid": grid,
		"stat_block": stat_block,
	}


func _mod_rows(grid: Control) -> Array[Control]:
	var out: Array[Control] = []
	if grid == null:
		return out
	for child in grid.get_children():
		var n: String = str(child.name)
		if n.begins_with("StatTerm_mod_"):
			out.append(child as Control)
	return out


func _final_total_text(grid: Control) -> String:
	if grid == null:
		return ""
	var row: Control = grid.find_child("StatFinalTotal", true, false) as Control
	if row == null:
		return ""
	var amount: Label = row.find_child("StatAmount", true, false) as Label
	return amount.text if amount else ""


func _row_texts(grid: Control) -> Array[String]:
	var out: Array[String] = []
	if grid == null:
		return out
	for child in grid.get_children():
		var amount: Label = child.find_child("StatAmount", true, false) as Label
		var source: Label = child.find_child("StatSource", true, false) as Label
		if amount != null and source != null:
			var src: String = source.text.strip_edges()
			if src == "":
				out.append(amount.text)
			else:
				out.append("%s %s" % [amount.text, src])
	return out


func _assert_alignment(grid: Control) -> bool:
	if grid == null or grid.get_child_count() < 1:
		return false
	var amount_x := -1.0
	var source_x := -1.0
	var counted := 0
	for child in grid.get_children():
		var n: String = str(child.name)
		if n.begins_with("StatRule_"):
			continue
		var amount: Label = child.find_child("StatAmount", true, false) as Label
		var source: Label = child.find_child("StatSource", true, false) as Label
		if amount == null:
			return false
		if amount_x < 0.0:
			amount_x = amount.global_position.x
			if source != null:
				source_x = source.global_position.x
		else:
			if absf(amount.global_position.x - amount_x) > 1.0:
				return false
			if source != null and source_x >= 0.0 and absf(source.global_position.x - source_x) > 1.0:
				return false
		counted += 1
	return counted >= 1


func _assert_no_legacy_total_base(popup: Control) -> bool:
	if popup == null:
		return false
	for lbl in popup.find_children("*", "Label", true, false):
		var t: String = (lbl as Label).text
		if t.find("Total :") >= 0 or t.find("Base :") >= 0:
			return false
	return true


func _assert_total_at_bottom(grid: Control) -> bool:
	if grid == null or grid.get_child_count() < 2:
		return false
	var last: Node = grid.get_child(grid.get_child_count() - 1)
	if str(last.name) != "StatFinalTotal":
		return false
	var before: Node = grid.get_child(grid.get_child_count() - 2)
	return str(before.name).begins_with("StatRule_")


func _is_green_dominant(c: Color) -> bool:
	return c.g > c.r and c.g > c.b and c.g >= 0.45


func _is_red_dominant(c: Color) -> bool:
	return c.r > c.g and c.r > c.b and c.r >= 0.45


func _check_sums_all_stats_two_heroes() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var h0: Variant = _hero(0)
	var h1: Variant = _hero(1)
	if h0 == null or h1 == null:
		_fail("deux héros pour sommes StatBreakdown")
		return
	h1.niveau = 3
	h1.etoiles = 1
	h1.recompute_stats()
	var all_ok := true
	for hero in [h0, h1]:
		for key in STAT_ORDER_KEYS:
			var bd: Dictionary = StatBreakdownLib.for_hero(hero, key)
			if not StatBreakdownLib.sums_to_total(bd):
				all_ok = false
				_fail(
					"somme %s héros %s (base=%s total=%s mods=%s)"
					% [key, hero.id, bd.get("base"), bd.get("total"), str(bd.get("modifiers"))]
				)
			for m in bd.get("modifiers", []):
				if int(m.get("amount", 0)) == 0:
					all_ok = false
					_fail("modificateur +0 sur %s héros %s" % [key, hero.id])
			for m2 in bd.get("modifiers", []):
				if str(m2.get("source", "")) == "Other":
					all_ok = false
					_fail("(Autre) inattendu sur %s héros %s" % [key, hero.id])
			if (bd.get("lines", []) as Array).is_empty():
				all_ok = false
				_fail("lines vides sur %s héros %s" % [key, hero.id])
	if all_ok:
		_ok("STAT_ORDER : décomposition == Total (2 héros, dont niv3★1)")


func _await_hover(key: String) -> Dictionary:
	var row: Control = _detail.find_child("Stat_%s" % key, true, false) as Control
	var nodes: Dictionary = _popup_nodes()
	var popup: Control = nodes.get("popup") as Control
	var title: Label = nodes.get("title") as Label
	if row == null or popup == null or title == null:
		return {"ok": false}
	row.mouse_entered.emit()
	await process_frame
	await process_frame
	nodes = _popup_nodes()
	popup = nodes.get("popup") as Control
	title = nodes.get("title") as Label
	var total_top: Label = nodes.get("total_top") as Label
	var final_total: Control = nodes.get("final_total") as Control
	var desc: Label = nodes.get("desc") as Label
	var body: Label = nodes.get("body") as Label
	var sep_top: Control = nodes.get("sep_top") as Control
	var sep_bottom: Control = nodes.get("sep_bottom") as Control
	var grid: Control = nodes.get("grid") as Control
	var stat_block: Control = nodes.get("stat_block") as Control
	## Re-find final total inside grid after show.
	if grid != null:
		final_total = grid.find_child("StatFinalTotal", true, false) as Control
	var base_row: Control = grid.find_child("StatTerm_base", true, false) as Control if grid else null
	var final_amount: Label = (
		final_total.find_child("StatAmount", true, false) as Label if final_total else null
	)
	var out := {
		"ok": popup.visible,
		"title": title.text if title else "",
		"total": final_amount.text if final_amount else "",
		"total_top_visible": total_top.visible if total_top else false,
		"sep_top_visible": sep_top.visible if sep_top else false,
		"desc": desc.text if desc else "",
		"body": body.text if body else "",
		"body_visible": body.visible if body else false,
		"stat_block_visible": stat_block.visible if stat_block else false,
		"sep_bottom_visible": sep_bottom.visible if sep_bottom else false,
		"grid": grid,
		"base_row": base_row,
		"mod_rows": _mod_rows(grid),
		"row_texts": _row_texts(grid),
		"aligned": _assert_alignment(grid),
		"no_legacy": _assert_no_legacy_total_base(popup),
		"total_at_bottom": _assert_total_at_bottom(grid),
		"popup": popup,
		"final_total": final_total,
	}
	row.mouse_exited.emit()
	await process_frame
	return out


func _check_nourriture_structure_ui() -> void:
	_gs.call("restart_campaign")
	var h0: Variant = _hero(0)
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover: Dictionary = await _await_hover("nourriture")
	var bd: Dictionary = StatBreakdownLib.for_hero(h0, "nourriture")
	var total: int = int(h0.stats.get("nourriture", 0))
	var rows: Array = hover.get("row_texts") as Array
	var vit: int = int(round(float(h0.stats.get("vitalite", 0))))
	var ok := (
		bool(hover.get("ok", false))
		and str(hover.get("title", "")) == "Food"
		and str(hover.get("total", "")) == str(total)
		and rows.has("%d (Vitality)" % vit)
		and rows.has("0 (Armor)")
		and rows.has("0 (Shield)")
		and rows.has("÷10 (round up)")
		and bool(hover.get("total_at_bottom", false))
		and (hover.get("mod_rows") as Array).is_empty()
		and StatBreakdownLib.sums_to_total(bd)
		and str(hover.get("desc", "")) == StatDescriptions.for_key("nourriture")
	)
	if ok:
		_ok("UI nourriture : V/A/B, sous-total, ÷10, total signé")
	else:
		_fail("UI nourriture (total=%s rows=%s)" % [hover.get("total"), str(rows)])
	_detail.call("close_panel")


func _check_chouette_nourriture_ui() -> void:
	## Porteur Chouette : ligne −1 (Chouette) rouge, total = fiche.
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var card: Variant = null
	for c in ChurchDeckScript.build_example_hand():
		if c != null and str(c.id) == "veillee":
			card = c
			break
	if card == null:
		_fail("UI nourriture Chouette : carte veillee absente")
		return
	_gs.call("activate_card", card, -1, [])
	var h0: Variant = _hero(0)
	h0.recompute_stats()
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover: Dictionary = await _await_hover("nourriture")
	var bd: Dictionary = StatBreakdownLib.for_hero(h0, "nourriture")
	var total: int = int(round(float(h0.stats.get("nourriture", 0))))
	var rows: Array = hover.get("row_texts") as Array
	var has_line := rows.has("-1 (Owl)")
	var mod_ok := false
	for m in bd.get("modifiers", []):
		if str(m.get("source", "")) == "Owl" and int(m.get("amount", 0)) == -1:
			mod_ok = true
	var ok := (
		str(h0.carried_guardian_id()) == "chouette"
		and has_line
		and mod_ok
		and str(hover.get("total", "")) == str(total)
		and int(bd.get("total", 0)) == total
		and StatBreakdownLib.sums_to_total(bd)
		and bool(hover.get("total_at_bottom", false))
	)
	if ok:
		_ok("UI nourriture Chouette : −1 (Chouette), total = fiche")
	else:
		_fail(
			"UI nourriture Chouette (total=%s rows=%s gid=%s)"
			% [hover.get("total"), str(rows), h0.carried_guardian_id()]
		)
	_detail.call("close_panel")


func _check_cargo_no_modifier_ui() -> void:
	_gs.call("restart_campaign")
	var h0: Variant = _hero(0)
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover: Dictionary = await _await_hover("cargo")
	var total: int = int(h0.stats.get("cargo", 0))
	var bd: Dictionary = StatBreakdownLib.for_hero(h0, "cargo")
	var rows: Array = hover.get("row_texts") as Array
	var vit: int = int(round(float(h0.stats.get("vitalite", 0))))
	var ok := (
		bool(hover.get("ok", false))
		and str(hover.get("title", "")) == "Cargo"
		and str(hover.get("total", "")) == str(total)
		and not bool(hover.get("total_top_visible", true))
		and not bool(hover.get("sep_top_visible", true))
		and bool(hover.get("sep_bottom_visible", false))
		and bool(hover.get("stat_block_visible", false))
		and not bool(hover.get("body_visible", true))
		and bool(hover.get("total_at_bottom", false))
		and rows.has("%d (Vitality)" % vit)
		and rows.has("0 (Armor)")
		and rows.has("0 (Shield)")
		and rows.has("×1.2")
		and (hover.get("mod_rows") as Array).is_empty()
		and int(bd.get("base", -1)) == total
		and StatBreakdownLib.sums_to_total(bd)
		and str(hover.get("desc", "")).find(StatDescriptions.for_key("cargo").substr(0, 12)) >= 0
		and bool(hover.get("no_legacy", false))
	)
	if ok:
		_ok("UI cargo sans mod : V/A/B ×1,2, total en bas")
	else:
		_fail(
			"UI cargo sans mod (total=%s rows=%s top=%s bottom=%s)"
			% [
				hover.get("total"),
				str(hover.get("row_texts")),
				hover.get("total_top_visible"),
				hover.get("total_at_bottom"),
			]
		)
	_detail.call("close_panel")


func _check_cargo_gourde_ui() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var h1: Variant = _hero(1)
	var h0: Variant = _hero(0)
	var gourde: CardData = ChurchDeckScript.make_gourde()
	var r: Dictionary = _gs.call("activate_card", gourde, -1, [1]) as Dictionary
	if not bool(r.get("ok", false)):
		_fail("Gourde activée pour test hover cargo")
		return

	_detail.call("open_hero", h1)
	await process_frame
	await process_frame
	var hover1: Dictionary = await _await_hover("cargo")
	var base1: int = int(StatBreakdownLib.for_hero(h1, "cargo").get("base", 0))
	var total1: int = int(h1.stats.get("cargo", 0))
	var rows1: Array = hover1.get("row_texts") as Array
	var grid1: Control = hover1.get("grid") as Control
	var mod0: Control = (
		grid1.find_child("StatTerm_mod_0", true, false) as Control if grid1 else null
	)
	var mod_amount: Label = mod0.find_child("StatAmount", true, false) as Label if mod0 else null
	var mod_source: Label = mod0.find_child("StatSource", true, false) as Label if mod0 else null
	var green_ok := false
	if mod_amount != null:
		green_ok = _is_green_dominant(mod_amount.get_theme_color("font_color"))
	var ok1 := (
		bool(hover1.get("ok", false))
		and str(hover1.get("total", "")) == str(total1)
		and str(hover1.get("title", "")) == "Cargo"
		and not bool(hover1.get("total_top_visible", true))
		and bool(hover1.get("total_at_bottom", false))
		and rows1.has("×1.2")
		and rows1.has(str(base1))
		and rows1.has(str(total1))
		and rows1.has("+10 (Flask)")
		and mod_amount != null
		and mod_amount.text == "+10"
		and mod_source != null
		and mod_source.text == "(Flask)"
		and green_ok
		and total1 == base1 + 10
		and bool(hover1.get("aligned", false))
		and bool(hover1.get("no_legacy", false))
		and StatBreakdownLib.sums_to_total(StatBreakdownLib.for_hero(h1, "cargo"))
	)
	if ok1:
		_ok("UI cargo + Gourde : sous-total base +10 vert, total en bas")
	else:
		_fail(
			"UI cargo + Gourde (total=%s rows=%s green=%s)"
			% [hover1.get("total"), str(rows1), green_ok]
		)

	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover0: Dictionary = await _await_hover("cargo")
	var rows0: Array = hover0.get("row_texts") as Array
	var joined0 := " ".join(PackedStringArray(rows0))
	var ok0 := joined0.find("Flask") < 0 and (hover0.get("mod_rows") as Array).is_empty()
	if ok0:
		_ok("UI cargo autre héros : pas de ligne Gourde")
	else:
		_fail("UI cargo autre héros sans Gourde (rows=%s)" % str(rows0))
	_detail.call("close_panel")


func _check_cargo_group_bonus_ui() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.DOCKS)
	var hand: Array = LocationDecksScript.build_hand(_gs.Step.DOCKS)
	var debris: CardData = null
	for c in hand:
		if str(c.id) == "charger_provisions":
			debris = c
			break
	if debris == null:
		_fail("carte Charger les provisions")
		return
	var r: Dictionary = _gs.call("activate_card", debris) as Dictionary
	if not bool(r.get("ok", false)):
		_fail("cargo_group_5 activé")
		return
	var h0: Variant = _hero(0)
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover: Dictionary = await _await_hover("cargo")
	var rows: Array = hover.get("row_texts") as Array
	var bd: Dictionary = StatBreakdownLib.for_hero(h0, "cargo")
	var ok := (
		rows.has("+5 (Group bonus)")
		and int(bd.get("total", -1)) == int(bd.get("base", 0)) + 5
		and StatBreakdownLib.sums_to_total(bd)
		and bool(hover.get("total_at_bottom", false))
	)
	if ok:
		_ok("UI cargo cargo_group_5 : +5 (Group bonus)")
	else:
		_fail("UI cargo cargo_group_5 (rows=%s)" % str(rows))
	_detail.call("close_panel")


func _check_cargo_gourde_plus_group_ui() -> void:
	_gs.call("restart_campaign")
	var gourde: CardData = ChurchDeckScript.make_gourde()
	var r1: Dictionary = _gs.call("activate_card", gourde, -1, [0]) as Dictionary
	if not bool(r1.get("ok", false)):
		_fail("Gourde+groupe : Gourde")
		return
	_gs.call("end_turn")
	await process_frame
	_gs.call("set_step", _gs.Step.DOCKS)
	var hand: Array = LocationDecksScript.build_hand(_gs.Step.DOCKS)
	var debris: CardData = null
	for c in hand:
		if str(c.id) == "charger_provisions":
			debris = c
			break
	var r2: Dictionary = _gs.call("activate_card", debris) as Dictionary
	if not bool(r2.get("ok", false)):
		_fail("Gourde+groupe : cargo_group_5")
		return
	var h0: Variant = _hero(0)
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover: Dictionary = await _await_hover("cargo")
	var rows: Array = hover.get("row_texts") as Array
	var bd: Dictionary = StatBreakdownLib.for_hero(h0, "cargo")
	var mods: Array = hover.get("mod_rows") as Array
	var ok := (
		rows.has("+10 (Flask)")
		and rows.has("+5 (Group bonus)")
		and mods.size() == 2
		and int(bd.get("total", -1)) == int(bd.get("base", 0)) + 15
		and StatBreakdownLib.sums_to_total(bd)
		and bool(hover.get("aligned", false))
		and bool(hover.get("total_at_bottom", false))
	)
	if ok:
		_ok("UI cargo Gourde + groupe : 2 lignes, somme exacte, total en bas")
	else:
		_fail("UI cargo Gourde + groupe (rows=%s mods=%d)" % [str(rows), mods.size()])
	_detail.call("close_panel")


func _check_primary_growth_ui() -> void:
	_gs.call("restart_campaign")
	var h0: Variant = _hero(0)
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover0: Dictionary = await _await_hover("force")
	var bd0: Dictionary = StatBreakdownLib.for_hero(h0, "force")
	var ok_flat := (
		(hover0.get("mod_rows") as Array).is_empty()
		and int(bd0.get("total", -1)) == int(bd0.get("base", -2))
		and str(hover0.get("total", "")) == str(int(bd0.get("total", 0)))
		and not bool(hover0.get("total_top_visible", true))
		and not bool(hover0.get("sep_top_visible", true))
		and bool(hover0.get("sep_bottom_visible", false))
		and bool(hover0.get("total_at_bottom", false))
		and hover0.get("base_row") != null
		and bool(hover0.get("no_legacy", false))
	)
	if ok_flat:
		_ok("UI force niv1★0 : pas de modificateur, total en bas")
	else:
		_fail("UI force niv1★0 (total=%s rows=%s)" % [hover0.get("total"), str(hover0.get("row_texts"))])

	h0.niveau = 3
	h0.etoiles = 1
	h0.rarete = "vert"
	h0.recompute_stats()
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover1: Dictionary = await _await_hover("force")
	var rows1: Array = hover1.get("row_texts") as Array
	var joined1 := " ".join(PackedStringArray(rows1))
	var bd1: Dictionary = StatBreakdownLib.for_hero(h0, "force")
	var has_niveau := joined1.find("(Level)") >= 0
	var has_etoiles := joined1.find("(Stars)") >= 0
	var ok_growth := (
		has_niveau
		and has_etoiles
		and StatBreakdownLib.sums_to_total(bd1)
		and str(hover1.get("total", "")) == str(int(bd1["total"]))
		and rows1.has("%d (base)" % int(bd1["base"]))
		and bool(hover1.get("total_at_bottom", false))
		and bool(hover1.get("no_legacy", false))
	)
	if ok_growth:
		_ok("UI force niv3★1 : lignes Niveau/Étoiles, total en bas")
	else:
		_fail("UI force niv3★1 (rows=%s bd=%s)" % [str(rows1), str(bd1)])

	var init_ok := StatBreakdownLib.sums_to_total(StatBreakdownLib.for_hero(h0, "initiative"))
	var aggro_ok := StatBreakdownLib.sums_to_total(StatBreakdownLib.for_hero(h0, "aggro"))
	if init_ok and aggro_ok:
		_ok("initiative/aggro croissance : sommes exactes")
	else:
		_fail("initiative/aggro croissance (init=%s aggro=%s)" % [init_ok, aggro_ok])
	_detail.call("close_panel")


func _check_aggro_structure_ui() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	## Prince = tank (×5), Doublure = assassin (×0,5) d'après la campagne de test.
	var tank: Variant = null
	var assassin: Variant = null
	for i in range(4):
		var h: Variant = _hero(i)
		if h == null:
			continue
		if str(h.classe) == "tank":
			tank = h
		elif str(h.classe) == "assassin":
			assassin = h
	if tank == null:
		_fail("héros tank pour aggro")
		return

	_detail.call("open_hero", tank)
	await process_frame
	await process_frame
	var hover_t: Dictionary = await _await_hover("aggro")
	var rows_t: Array = hover_t.get("row_texts") as Array
	var grid_t: Control = hover_t.get("grid") as Control
	var bd_t: Dictionary = StatBreakdownLib.for_hero(tank, "aggro")
	var subtotal_t: int = int(bd_t.get("subtotal", 0))
	var mult_t: float = float(bd_t.get("multiplier", 0))
	var total_t: int = int(tank.stats.get("aggro", 0))
	var class_label_t: String = HeroSheetContentLib.classe_label(str(tank.classe))
	var sources_ok := true
	for src in AGGRO_SOURCES:
		var found := false
		for rt in rows_t:
			if str(rt).ends_with(src) or str(rt).find(src) >= 0:
				found = true
				break
		if not found:
			sources_ok = false
	var has_sub := rows_t.has(str(subtotal_t))
	var has_mult := rows_t.has("×5 (%s)" % class_label_t) or rows_t.has("×5 (%s)" % tank.classe)
	var has_final := str(hover_t.get("total", "")) == str(total_t)
	var mult_node: Control = (
		grid_t.find_child("StatMultiplier_0", true, false) as Control if grid_t else null
	)
	var sub_node: Control = (
		grid_t.find_child("StatSubtotal_0", true, false) as Control if grid_t else null
	)
	var ok_tank := (
		sources_ok
		and has_sub
		and has_mult
		and has_final
		and mult_node != null
		and sub_node != null
		and is_equal_approx(mult_t, 5.0)
		and int(round(float(subtotal_t) * mult_t)) == total_t
		and not bool(hover_t.get("total_top_visible", true))
		and bool(hover_t.get("total_at_bottom", false))
		and bool(hover_t.get("aligned", false))
	)
	if ok_tank:
		_ok("UI aggro tank : 6 termes, sous-total, ×5, total en bas")
	else:
		_fail(
			"UI aggro tank (rows=%s total=%s sub=%s mult=%s)"
			% [str(rows_t), hover_t.get("total"), subtotal_t, mult_t]
		)
	_detail.call("close_panel")

	if assassin == null:
		_fail("héros assassin pour aggro ×0,5")
		return
	_detail.call("open_hero", assassin)
	await process_frame
	await process_frame
	var hover_a: Dictionary = await _await_hover("aggro")
	var rows_a: Array = hover_a.get("row_texts") as Array
	var bd_a: Dictionary = StatBreakdownLib.for_hero(assassin, "aggro")
	var mult_a: float = float(bd_a.get("multiplier", 0))
	var class_label_a: String = HeroSheetContentLib.classe_label(str(assassin.classe))
	var has_half := false
	for rt in rows_a:
		if str(rt).begins_with("×0,5") or str(rt).begins_with("×0.5"):
			has_half = true
			break
	var ok_ass := (
		is_equal_approx(mult_a, 0.5)
		and has_half
		and str(hover_a.get("total", "")) == str(int(assassin.stats.get("aggro", 0)))
		and bool(hover_a.get("total_at_bottom", false))
		and (
			" ".join(PackedStringArray(rows_a)).find(class_label_a) >= 0
			or " ".join(PackedStringArray(rows_a)).find("Assassin") >= 0
		)
	)
	if ok_ass:
		_ok("UI aggro assassin : ×0,5, total en bas")
	else:
		_fail("UI aggro assassin (rows=%s mult=%s)" % [str(rows_a), mult_a])
	_detail.call("close_panel")


func _check_initiative_structure_ui() -> void:
	_gs.call("restart_campaign")
	var h0: Variant = _hero(0)
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var hover: Dictionary = await _await_hover("initiative")
	var rows: Array = hover.get("row_texts") as Array
	var total: int = int(h0.stats.get("initiative", 0))
	var vit: int = int(round(float(h0.stats.get("vitalite", 0))))
	var dex: int = int(round(float(h0.stats.get("dexterite", 0))))
	var ok := (
		rows.has("%d (Vitality)" % vit)
		and rows.has("%d (Dexterity)" % dex)
		and str(hover.get("total", "")) == str(total)
		and not bool(hover.get("total_top_visible", true))
		and bool(hover.get("total_at_bottom", false))
		and bool(hover.get("aligned", false))
		and StatBreakdownLib.sums_to_total(StatBreakdownLib.for_hero(h0, "initiative"))
	)
	if ok:
		_ok("UI initiative : Vitalité + Dextérité, total en bas")
	else:
		_fail("UI initiative (rows=%s total=%s)" % [str(rows), hover.get("total")])
	_detail.call("close_panel")


func _check_rm130_famine_effective_terms() -> void:
	## RM-130 : popups dérivées affichent les primaires effectives (Famine ×2).
	_gs.call("restart_campaign")
	var h0: Variant = _hero(0)
	h0.set_famine_stacks(2)
	h0.recompute_stats()
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var vit: int = int(round(float(h0.stats.get("vitalite", 0))))
	var dex: int = int(round(float(h0.stats.get("dexterite", 0))))
	var init_total: int = int(round(float(h0.stats.get("initiative", 0))))
	var hover_i: Dictionary = await _await_hover("initiative")
	var rows_i: Array = hover_i.get("row_texts") as Array
	var init_ok := (
		rows_i.has("%d (Vitality)" % vit)
		and rows_i.has("%d (Dexterity)" % dex)
		and str(hover_i.get("total", "")) == str(init_total)
		and StatBreakdownLib.sums_to_total(StatBreakdownLib.for_hero(h0, "initiative"))
	)
	var hover_a: Dictionary = await _await_hover("aggro")
	var aggro_total: int = int(round(float(h0.stats.get("aggro", 0))))
	var aggro_ok := (
		str(hover_a.get("total", "")) == str(aggro_total)
		and StatBreakdownLib.sums_to_total(StatBreakdownLib.for_hero(h0, "aggro"))
	)
	var hover_n: Dictionary = await _await_hover("nourriture")
	var food_total: int = int(round(float(h0.stats.get("nourriture", 0))))
	var food_ok := (
		(hover_n.get("row_texts") as Array).has("%d (Vitality)" % vit)
		and str(hover_n.get("total", "")) == str(food_total)
	)
	var hover_c: Dictionary = await _await_hover("cargo")
	var cargo_total: int = int(round(float(h0.stats.get("cargo", 0))))
	var cargo_ok := (
		(hover_c.get("row_texts") as Array).has("%d (Vitality)" % vit)
		and str(hover_c.get("total", "")) == str(cargo_total)
	)
	if init_ok and aggro_ok and food_ok and cargo_ok:
		_ok("RM-130 UI : dérivées Famine ×2 = valeurs effectives fiche/popup")
	else:
		_fail(
			"RM-130 UI Famine ×2 (init=%s aggro=%s food=%s cargo=%s)"
			% [init_ok, aggro_ok, food_ok, cargo_ok]
		)
	_detail.call("close_panel")


func _check_repas_and_passifs_no_fake_mods() -> void:
	_gs.call("restart_campaign")
	## RM179 : Repas exige un combat terminé dans le lieu courant.
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var h0: Variant = _hero(0)
	var repas: CardData = ChurchDeckScript.make_repas()
	var r: Dictionary = _gs.call("activate_card", repas, -1, [0]) as Dictionary
	if not bool(r.get("ok", false)):
		_fail("Repas activé")
		return
	h0.permanent_traits = [
		{
			"id": "fake_passif",
			"name": "Passif Inventé",
			"icon_path": "",
			"description": "Ne doit pas modifier les stats.",
		}
	]
	h0.temporary_traits = [
		{
			"id": "fake_temp",
			"name": "Buff Inventé",
			"icon_path": "",
			"description": "Affichage seulement.",
		}
	]
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var fake_found := false
	for key in STAT_ORDER_KEYS:
		var hover: Dictionary = await _await_hover(key)
		var joined := " ".join(PackedStringArray(hover.get("row_texts") as Array))
		joined += " " + str(hover.get("desc", "")) + " " + str(hover.get("body", ""))
		if (
			joined.find("Passif Inventé") >= 0
			or joined.find("Buff Inventé") >= 0
			or joined.find("Meal") >= 0
		):
			fake_found = true
			_fail("modificateur inventé sur %s (rows=%s)" % [key, str(hover.get("row_texts"))])
		var bd: Dictionary = StatBreakdownLib.for_hero(h0, key)
		for m in bd.get("modifiers", []):
			var src: String = str(m.get("source", ""))
			if src.find("Passif") >= 0 or src.find("Buff") >= 0 or src.find("Meal") >= 0:
				fake_found = true
				_fail("StatBreakdown invente %s sur %s" % [src, key])
	if not fake_found:
		_ok("Repas/passifs : aucune ligne inventée sur les stats")
	_detail.call("close_panel")


func _check_item_and_passif_hover_unchanged() -> void:
	_gs.call("restart_campaign")
	var h0: Variant = _hero(0)
	var gourde: CardData = ChurchDeckScript.make_gourde()
	_gs.call("activate_card", gourde, -1, [0])
	h0.permanent_traits = [
		{
			"id": "t1",
			"name": "Trait Test",
			"icon_path": "",
			"description": "Description du trait test.",
		}
	]
	_detail.call("open_hero", h0)
	await process_frame
	await process_frame

	var slot0: Control = _detail.find_child("ItemSlot0", true, false) as Control
	var nodes: Dictionary = _popup_nodes()
	var popup: Control = nodes.get("popup") as Control
	var title: Label = nodes.get("title") as Label
	var body: Label = nodes.get("body") as Label
	var sep_top: Control = nodes.get("sep_top") as Control
	var sep_bottom: Control = nodes.get("sep_bottom") as Control
	var stat_block: Control = nodes.get("stat_block") as Control
	var item_ok := false
	if slot0 != null and popup != null and title != null and body != null:
		slot0.mouse_entered.emit()
		await process_frame
		await process_frame
		item_ok = (
			popup.visible
			and title.text == "Flask"
			and body.text.find("+10 Cargo") >= 0
			and body.visible
			and (stat_block == null or not stat_block.visible)
		)
		slot0.mouse_exited.emit()
		await process_frame
	if item_ok:
		_ok("survol item : titre + texte inchangés (Gourde / +10 Cargo)")
	else:
		_fail("survol item inchangé")

	var trait_cell: Control = _detail.find_child("TraitIcon0", true, false) as Control
	var trait_ok := false
	if trait_cell != null and popup != null and title != null and body != null:
		trait_cell.mouse_entered.emit()
		await process_frame
		await process_frame
		stat_block = _popup_nodes().get("stat_block") as Control
		trait_ok = (
			popup.visible
			and title.text == "Trait Test"
			and body.text.find("Description du trait test") >= 0
			and body.visible
			and (stat_block == null or not stat_block.visible)
		)
		trait_cell.mouse_exited.emit()
		await process_frame
	if trait_ok:
		_ok("survol passif : titre + texte inchangés")
	else:
		_fail("survol passif inchangé (cell=%s)" % (trait_cell.name if trait_cell else "null"))
	_detail.call("close_panel")


func _check_negative_mod_color_direct() -> void:
	var nodes: Dictionary = _popup_nodes()
	var popup: Control = nodes.get("popup") as Control
	if popup == null or not popup.has_method("show_stat_for"):
		_fail("show_stat_for disponible pour couleur négative")
		return
	var lines: Array = [
		{"type": "term", "amount_text": "100", "source": "(base)", "kind": "base"},
		{"type": "term", "amount_text": "-5", "source": "(Malus)", "kind": "negative"},
		{"type": "rule"},
		{"type": "total", "amount_text": "95", "source": "", "kind": "base"},
	]
	popup.call("show_stat_for", _detail, "TestNeg", lines, "Description test négatif.")
	await process_frame
	await process_frame
	var grid: Control = popup.find_child("StatBreakdownGrid", true, false) as Control
	var mod0: Control = grid.find_child("StatTerm_mod_0", true, false) as Control if grid else null
	var amount: Label = mod0.find_child("StatAmount", true, false) as Label if mod0 else null
	var final_row: Control = (
		grid.find_child("StatFinalTotal", true, false) as Control if grid else null
	)
	var red_ok := amount != null and _is_red_dominant(amount.get_theme_color("font_color"))
	var bottom_ok := final_row != null and _assert_total_at_bottom(grid)
	if red_ok and amount.text == "-5" and bottom_ok:
		_ok("modificateur négatif : chiffre rouge, total en bas")
	else:
		_fail(
			"modificateur négatif rouge (amount=%s bottom=%s)"
			% [amount.text if amount else "?", bottom_ok]
		)
	if popup.has_method("hide_popup"):
		popup.call("hide_popup")
