extends SceneTree

## Gardiens : textes panneau, bonus affichés, stats du porteur de l'item, save/load.

const WINDOW_SIZE := Vector2i(1280, 720)
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")
const StatBreakdownLib := preload("res://scripts/ui/stat_breakdown.gd")
const CardFace := preload("res://scripts/ui/card_face.gd")

const TEST_SAVE := "user://test_gardiens_save.json"
const REAL_SAVE := "user://save.json"

const CHOUETTE_TEXT := (
	"Hoot Hoot! (Wisdom, concise)\n"
	+ "[tap, tap] (and food!)"
)
const FEE_TEXT := (
	"Elegant, magical, and smart. The perfect guardian.\n"
	+ "Forget that bloodthirsty stuffed monster."
)
const CAILLOU_TEXT := (
	"O seems like a rock, magical?\n"
	+ "I may lose brain cell by thinking it is."
)
## Ligne ajoutée par CardData.panel_description() (ActionKind.COMBAT).
const COST_COMBAT_LINE := "Cost: −20% of max Stamina per member"

const COLOR_OK := Color(0.361, 0.729, 0.494, 1)
const COLOR_PENALTY := Color(0.941176, 0.376471, 0.376471, 1)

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
	_check_startup_solo_group()

	_check_card_descriptions()
	_check_catalogue()
	_check_stats_application()
	_check_caillou_croyance()
	_check_pending_no_bonus()
	_check_replace_and_no_stack()
	_check_card_effects_unchanged()
	_check_stat_breakdown()
	_check_save_load()
	await _check_guardian_combat_card()
	_check_guardian_combat_enemies()
	await _check_panel_ui()
	await _check_caillou_croyance_gauge()
	await _check_guardian_combat_card_ui()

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


func _check_startup_solo_group() -> void:
	## Au démarrage : groupe actif = 1 héros player_group ; combat gardien = 1 allié.
	var group: Variant = _gs.call("get_active_group")
	if (
		group != null
		and group.heroes.size() == 1
		and str(group.heroes[0].id) == "player_group"
	):
		_ok("restart_campaign : groupe actif = 1 héros player_group")
	else:
		_fail(
			"restart_campaign : groupe actif = 1 héros player_group (size=%s)"
			% [group.heroes.size() if group != null else "null"]
		)


func _other_heroes() -> Array:
	var out: Array = []
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return out
	for h in group.heroes:
		if str(h.id) != "player_group":
			out.append(h)
	return out


func _primary(hero: Variant, key: String) -> float:
	if hero == null or hero.stats == null:
		return 0.0
	return float(hero.stats.get(key, 0))


func _snapshot_primaries(hero: Variant) -> Dictionary:
	return {
		"vitalite": _primary(hero, "vitalite"),
		"force": _primary(hero, "force"),
		"dexterite": _primary(hero, "dexterite"),
		"intelligence": _primary(hero, "intelligence"),
		"magie": _primary(hero, "magie"),
		"charisme": _primary(hero, "charisme"),
	}


func _find_card(hand_cards: Array, card_id: String) -> Variant:
	for c in hand_cards:
		if c != null and str(c.id) == card_id:
			return c
	return null


func _church_hand() -> Array:
	return ChurchDeck.build_example_hand()


func _check_card_descriptions() -> void:
	var hand: Array = _church_hand()
	var cases: Array = [
		{"id": "veillee", "text": CHOUETTE_TEXT, "label": "Chouette"},
		{"id": "priere_collective", "text": FEE_TEXT, "label": "Fée"},
		{"id": "marche_forcee", "text": CAILLOU_TEXT, "label": "Caillou"},
	]
	for case in cases:
		var card: Variant = _find_card(hand, str(case["id"]))
		if card == null:
			_fail("description %s : carte absente" % case["label"])
			continue
		var got: String = str(card.panel_description())
		if got == str(case["text"]):
			_ok("description exacte %s" % case["label"])
		else:
			_fail("description exacte %s (got len=%d)" % [case["label"], got.length()])


func _check_catalogue() -> void:
	if (
		GuardianBonuses.guardian_id_for_card("veillee") == "chouette"
		and GuardianBonuses.guardian_id_for_card("priere_collective") == "fee"
		and GuardianBonuses.guardian_id_for_card("marche_forcee") == "caillou"
	):
		_ok("catalogue carte → gardien")
	else:
		_fail("catalogue carte → gardien")
	var chouette_parts: Array = GuardianBonuses.bonus_parts("chouette")
	var parts_ok := (
		chouette_parts.size() == 2
		and str(chouette_parts[0].get("text", "")) == "Charisma +10"
		and int(chouette_parts[0].get("amount", 0)) == 10
		and str(chouette_parts[1].get("text", "")) == "Food -1"
		and int(chouette_parts[1].get("amount", 0)) == -1
	)
	if (
		GuardianBonuses.bonus_label("chouette") == "Charisma +10 · Food -1"
		and GuardianBonuses.bonus_label("fee") == "Intelligence +10 · Magic +5"
		and GuardianBonuses.bonus_label("caillou") == "Intelligence -1 · Belief +10"
		and GuardianBonuses.croyance_bonus("caillou") == 10
		and GuardianBonuses.croyance_bonus("fee") == 0
		and GuardianBonuses.food_bonus("chouette") == -1
		and GuardianBonuses.food_bonus("fee") == 0
		and GuardianBonuses.food_bonus("caillou") == 0
		and parts_ok
	):
		_ok("catalogue libellés bonus")
	else:
		_fail("catalogue libellés bonus")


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
	var card: Variant = _find_card(_church_hand(), card_id)
	return _gs.call("activate_card", card, -1, []) as Dictionary


func _check_stats_application() -> void:
	## Chouette → Charisme +10 et Nourriture -1
	var before_others: Array = []
	_gs.call("restart_campaign")
	_add_start_companions()
	var player: Variant = _player()
	player.recompute_stats()
	var base_cha: float = _primary(player, "charisme")
	var base_food: float = float(player.stats.get("nourriture", 0))
	var base_aggro: float = float(player.stats.get("aggro", 0))
	for h in _other_heroes():
		before_others.append(
			{
				"id": h.id,
				"stats": _snapshot_primaries(h),
				"nourriture": float(h.stats.get("nourriture", 0)),
			}
		)
	var r1: Dictionary = _activate_guardian("veillee")
	player = _player()
	var cha_ok: bool = is_equal_approx(_primary(player, "charisme"), base_cha + 10.0)
	var food_ok: bool = is_equal_approx(float(player.stats.get("nourriture", 0)), base_food - 1.0)
	var aggro_ok: bool = is_equal_approx(float(player.stats.get("aggro", 0)), base_aggro + 20.0)
	var others_ok := before_others.size() > 0
	var others_now: Array = _other_heroes()
	for i in range(mini(before_others.size(), others_now.size())):
		var snap: Dictionary = before_others[i]["stats"]
		var h2: Variant = others_now[i]
		for key in snap.keys():
			if not is_equal_approx(_primary(h2, str(key)), float(snap[key])):
				others_ok = false
		if not is_equal_approx(
			float(h2.stats.get("nourriture", 0)), float(before_others[i]["nourriture"])
		):
			others_ok = false
	if (
		bool(r1.get("ok", false))
		and cha_ok
		and food_ok
		and aggro_ok
		and others_ok
		and str(_gs.get("guardian_id")) == "chouette"
	):
		_ok("Lancer Chouette : Charisme +10, Nourriture -1, autres héros inchangés")
	else:
		_fail(
			"Lancer Chouette (cha %.1f→%.1f food %.1f→%.1f gid=%s others=%s)"
			% [
				base_cha,
				_primary(player, "charisme"),
				base_food,
				float(player.stats.get("nourriture", 0)),
				_gs.get("guardian_id"),
				others_ok,
			]
		)

	## Fée → Intelligence +10, Magie +5
	_gs.call("restart_campaign")
	player = _player()
	player.recompute_stats()
	var base_int: float = _primary(player, "intelligence")
	var base_mag: float = _primary(player, "magie")
	var r2: Dictionary = _activate_guardian("priere_collective")
	player = _player()
	if (
		bool(r2.get("ok", false))
		and is_equal_approx(_primary(player, "intelligence"), base_int + 10.0)
		and is_equal_approx(_primary(player, "magie"), base_mag + 5.0)
		and str(_gs.get("guardian_id")) == "fee"
	):
		_ok("Lancer Fée : Intelligence +10, Magie +5")
	else:
		_fail("Lancer Fée : Intelligence +10, Magie +5")

	## Caillou → Intelligence -1 (+ Croyance dérivée testée à part)
	_gs.call("restart_campaign")
	player = _player()
	player.recompute_stats()
	base_int = _primary(player, "intelligence")
	var r3: Dictionary = _activate_guardian("marche_forcee")
	player = _player()
	if (
		bool(r3.get("ok", false))
		and is_equal_approx(_primary(player, "intelligence"), base_int - 1.0)
		and str(_gs.get("guardian_id")) == "caillou"
	):
		_ok("Lancer Caillou : Intelligence -1")
	else:
		_fail(
			"Lancer Caillou : Intelligence -1 (%.1f→%.1f)"
			% [base_int, _primary(player, "intelligence")]
		)


func _eff_croyance(hero: Variant) -> Variant:
	return _gs.call("effective_croyance", hero)


func _check_caillou_croyance() -> void:
	var r: Dictionary = _activate_guardian("marche_forcee")
	var player: Variant = _player()
	## Départ campagne : croyance brute 0 → effective 10 sous Caillou.
	var others_ok := true
	for h in _other_heroes():
		if _eff_croyance(h) != h.croyance:
			others_ok = false
	if (
		bool(r.get("ok", false))
		and str(_gs.get("guardian_id")) == "caillou"
		and int(player.croyance) == 0
		and int(_eff_croyance(player)) == 10
		and others_ok
	):
		_ok("Caillou : Croyance effective 0→10, brute inchangée, autres héros inchangés")
	else:
		_fail(
			"Caillou : Croyance effective (raw=%s eff=%s others=%s)"
			% [player.croyance, _eff_croyance(player), others_ok]
		)

	## Borne à 100 (brute 98 → effective 100)
	player.croyance = 98
	var eff_cap: Variant = _eff_croyance(player)
	if int(player.croyance) == 98 and int(eff_cap) == 100:
		_ok("Caillou : Croyance effective plafonnée à 100 (brute 98)")
	else:
		_fail("Caillou : plafond 100 (raw=%s eff=%s)" % [player.croyance, eff_cap])

	## Choix définitif : une autre carte gardienne est refusée ; Croyance Caillou reste.
	var group: Variant = _gs.call("get_active_group")
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	player.croyance = 0
	var fee: Variant = _find_card(_church_hand(), "priere_collective")
	var r_fee: Dictionary = _gs.call("activate_card", fee, -1, []) as Dictionary
	player = _player()
	if (
		not bool(r_fee.get("ok", true))
		and str(r_fee.get("message", "")) == "Guardian already chosen"
		and str(_gs.get("guardian_id")) == "caillou"
		and int(player.croyance) == 0
		and int(_eff_croyance(player)) == 10
	):
		_ok("gardien définitif : Fée refusée, Croyance Caillou conservée")
	else:
		_fail(
			"gardien définitif : Fée refusée (ok=%s msg=%s gid=%s eff=%s)"
			% [r_fee.get("ok"), r_fee.get("message"), _gs.get("guardian_id"), _eff_croyance(player)]
		)

	## Relancer Caillou : refusé (déjà choisi), pas de cumul
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	player.croyance = 10
	var marche: Variant = _find_card(_church_hand(), "marche_forcee")
	var r_c1: Dictionary = _gs.call("activate_card", marche, -1, []) as Dictionary
	player = _player()
	if (
		not bool(r_c1.get("ok", true))
		and str(r_c1.get("message", "")) == "Guardian already chosen"
		and str(_gs.get("guardian_id")) == "caillou"
		and int(player.croyance) == 10
		and int(_eff_croyance(player)) == 20
	):
		_ok("relancer Caillou : refusé, Croyance +10 sans cumul")
	else:
		_fail(
			"relancer Caillou : refus (raw=%s eff=%s msg=%s)"
			% [player.croyance, _eff_croyance(player), r_c1.get("message")]
		)

	## Save/load : gardien Caillou + effective +10
	_activate_guardian("marche_forcee")
	player = _player()
	player.croyance = 0
	_gs.call("save_campaign")
	if not bool(_gs.call("load_campaign")):
		_fail("Caillou save/load : load_campaign")
		return
	player = _player()
	if (
		str(_gs.get("guardian_id")) == "caillou"
		and int(player.croyance) == 0
		and int(_eff_croyance(player)) == 10
	):
		_ok("save/load Caillou : gardien et Croyance effective +10")
	else:
		_fail(
			"save/load Caillou (gid=%s raw=%s eff=%s)"
			% [_gs.get("guardian_id"), player.croyance, _eff_croyance(player)]
		)


func _check_pending_no_bonus() -> void:
	_gs.call("restart_campaign")
	var player: Variant = _player()
	player.recompute_stats()
	var before: Dictionary = _snapshot_primaries(player)
	var card: Variant = _find_card(_church_hand(), "veillee")
	var sel: Dictionary = _gs.call("select_pending_group_action", card) as Dictionary
	player.recompute_stats()
	var after_pending: Dictionary = _snapshot_primaries(player)
	var pending_same := true
	for key in before.keys():
		if not is_equal_approx(float(before[key]), float(after_pending[key])):
			pending_same = false
	var gid_empty: bool = str(_gs.get("guardian_id")) == ""
	if bool(sel.get("ok", false)) and pending_same and gid_empty:
		_ok("attente sans Lancer : aucun bonus gardien")
	else:
		_fail("attente sans Lancer : aucun bonus gardien")

	_gs.call("cancel_pending_group_action")
	player.recompute_stats()
	var after_cancel: Dictionary = _snapshot_primaries(player)
	var cancel_same := true
	for key in before.keys():
		if not is_equal_approx(float(before[key]), float(after_cancel[key])):
			cancel_same = false
	if cancel_same and str(_gs.get("guardian_id")) == "":
		_ok("annulation attente : aucun bonus gardien")
	else:
		_fail("annulation attente : aucun bonus gardien")


func _check_replace_and_no_stack() -> void:
	_activate_guardian("veillee")
	var player: Variant = _player()
	var cha_with: float = _primary(player, "charisme")
	var group: Variant = _gs.call("get_active_group")
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var fee: Variant = _find_card(_church_hand(), "priere_collective")
	var r: Dictionary = _gs.call("activate_card", fee, -1, []) as Dictionary
	var sel: Dictionary = _gs.call("select_pending_group_action", fee) as Dictionary
	player = _player()
	var blocked: bool = (
		not bool(r.get("ok", true))
		and str(r.get("message", "")) == "Guardian already chosen"
		and not bool(sel.get("ok", true))
		and str(sel.get("reason", "")) == "Guardian already chosen"
		and str(_gs.get("guardian_id")) == "chouette"
		and is_equal_approx(_primary(player, "charisme"), cha_with)
	)
	if blocked:
		_ok("gardien unique : Fée refusée, Chouette conservée")
	else:
		_fail(
			"gardien unique : Fée refusée (gid=%s cha=%.1f msg=%s)"
			% [_gs.get("guardian_id"), _primary(player, "charisme"), r.get("message")]
		)

	## Même carte gardienne : aussi refusée (pas de rejouabilité).
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var veillee: Variant = _find_card(_church_hand(), "veillee")
	var r2: Dictionary = _gs.call("activate_card", veillee, -1, []) as Dictionary
	if (
		not bool(r2.get("ok", true))
		and str(r2.get("message", "")) == "Guardian already chosen"
		and str(_gs.get("guardian_id")) == "chouette"
	):
		_ok("même gardien : plus rejouable")
	else:
		_fail("même gardien : plus rejouable")


func _check_card_effects_unchanged() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.hp = 40
		h.max_hp = 100
		h.stamina = 30
		h.max_stamina = 100
	group.heroes[0].croyance = 20
	group.group_action_used_this_turn = false

	var priere: Variant = _find_card(_church_hand(), "priere_collective")
	var r1: Dictionary = _gs.call("activate_card", priere, -1, []) as Dictionary
	var hp_ok: bool = true
	for h in group.heroes:
		if int(h.hp) != 55:
			hp_ok = false
	if bool(r1.get("ok", false)) and hp_ok:
		_ok("effet Prière : +15 PV groupe")
	else:
		_fail("effet Prière : +15 PV groupe")

	_gs.call("restart_campaign")
	group = _gs.call("get_active_group")
	for h in group.heroes:
		h.stamina = 30
		h.max_stamina = 100
	group.group_action_used_this_turn = false
	var marche: Variant = _find_card(_church_hand(), "marche_forcee")
	var r2: Dictionary = _gs.call("activate_card", marche, -1, []) as Dictionary
	var stam_ok: bool = true
	for h in group.heroes:
		if int(h.stamina) != 50:
			stam_ok = false
	if bool(r2.get("ok", false)) and stam_ok:
		_ok("effet Marche : +20 endurance groupe")
	else:
		_fail("effet Marche : +20 endurance groupe")

	_gs.call("restart_campaign")
	group = _gs.call("get_active_group")
	group.heroes[0].croyance = 20
	group.group_action_used_this_turn = false
	var veillee: Variant = _find_card(_church_hand(), "veillee")
	var r3: Dictionary = _gs.call("activate_card", veillee, -1, []) as Dictionary
	if bool(r3.get("ok", false)) and int(group.heroes[0].croyance) == 30:
		_ok("effet Veillée : +10 croyance chef")
	else:
		_fail("effet Veillée : +10 croyance chef")


func _check_stat_breakdown() -> void:
	_activate_guardian("veillee")
	var player: Variant = _player()
	var bd: Dictionary = StatBreakdownLib.for_hero(player, "charisme")
	var has_chouette := false
	for m in bd.get("modifiers", []):
		if str(m.get("source", "")) == "Owl" and int(m.get("amount", 0)) == 10:
			has_chouette = true
	var lines_ok := false
	for line in bd.get("lines", []):
		if str(line.get("source", "")) == "(Owl)" and str(line.get("amount_text", "")) == "+10":
			lines_ok = true
	if has_chouette and lines_ok and StatBreakdownLib.breakdown_is_consistent(bd):
		_ok("breakdown Charisme : +10 (Chouette) cohérent")
	else:
		_fail("breakdown Charisme : +10 (Chouette) cohérent")

	var bd_food: Dictionary = StatBreakdownLib.for_hero(player, "nourriture")
	var food_line := false
	var food_mod := false
	for m_f in bd_food.get("modifiers", []):
		if str(m_f.get("source", "")) == "Owl" and int(m_f.get("amount", 0)) == -1:
			food_mod = true
	for line_f in bd_food.get("lines", []):
		if (
			str(line_f.get("source", "")) == "(Owl)"
			and str(line_f.get("amount_text", "")) == "-1"
			and str(line_f.get("kind", "")) == "negative"
		):
			food_line = true
	var food_total: int = int(round(float(player.stats.get("nourriture", 0))))
	if (
		food_mod
		and food_line
		and int(bd_food.get("total", 0)) == food_total
		and StatBreakdownLib.breakdown_is_consistent(bd_food)
	):
		_ok("breakdown Nourriture : -1 (Chouette) cohérent")
	else:
		_fail("breakdown Nourriture : -1 (Chouette) cohérent")

	_activate_guardian("priere_collective")
	player = _player()
	var bd_int: Dictionary = StatBreakdownLib.for_hero(player, "intelligence")
	var bd_mag: Dictionary = StatBreakdownLib.for_hero(player, "magie")
	var fee_int := false
	var fee_mag := false
	for m in bd_int.get("modifiers", []):
		if str(m.get("source", "")) == "Fairy" and int(m.get("amount", 0)) == 10:
			fee_int = true
	for m in bd_mag.get("modifiers", []):
		if str(m.get("source", "")) == "Fairy" and int(m.get("amount", 0)) == 5:
			fee_mag = true
	if (
		fee_int
		and fee_mag
		and StatBreakdownLib.breakdown_is_consistent(bd_int)
		and StatBreakdownLib.breakdown_is_consistent(bd_mag)
	):
		_ok("breakdown Fée : Int +10 / Mag +5 cohérents")
	else:
		_fail("breakdown Fée : Int +10 / Mag +5 cohérents")

	_activate_guardian("marche_forcee")
	player = _player()
	var bd_c: Dictionary = StatBreakdownLib.for_hero(player, "intelligence")
	var has_caillou := false
	for m in bd_c.get("modifiers", []):
		if str(m.get("source", "")) == "Magic Stone" and int(m.get("amount", 0)) == -1:
			has_caillou = true
	var line_neg := false
	for line in bd_c.get("lines", []):
		if str(line.get("source", "")) == "(Magic Stone)" and str(line.get("amount_text", "")) == "-1":
			line_neg = true
	if has_caillou and line_neg and StatBreakdownLib.breakdown_is_consistent(bd_c):
		_ok("breakdown Caillou : -1 (Caillou) cohérent")
	else:
		_fail("breakdown Caillou : -1 (Caillou) cohérent")

	## Autre héros : pas de ligne gardien.
	var others: Array = _other_heroes()
	if others.is_empty():
		_fail("breakdown autres héros : pas de ligne gardien")
	else:
		var bd_o: Dictionary = StatBreakdownLib.for_hero(others[0], "intelligence")
		var no_g := true
		for m in bd_o.get("modifiers", []):
			var src: String = str(m.get("source", ""))
			if src == "Fairy" or src == "Owl" or src == "Magic Stone":
				no_g = false
		if no_g:
			_ok("breakdown autres héros : pas de ligne gardien")
		else:
			_fail("breakdown autres héros : pas de ligne gardien")


func _check_save_load() -> void:
	_activate_guardian("veillee")
	if str(_gs.get("guardian_id")) != "chouette":
		_fail("save/load : précondition Chouette")
		return
	var cha_saved: float = _primary(_player(), "charisme")
	_gs.call("save_campaign")
	## load sans restart (restart écraserait la sauvegarde avec guardian vide).
	if not bool(_gs.call("load_campaign")):
		_fail("save/load : load_campaign")
		return
	if str(_gs.get("guardian_id")) != "chouette":
		_fail("save/load : guardian_id restauré")
		return
	_player().recompute_stats()
	if is_equal_approx(_primary(_player(), "charisme"), cha_saved):
		_ok("save/load : gardien et bonus conservés")
	else:
		_fail("save/load : gardien et bonus conservés")

	_gs.call("restart_campaign")
	if str(_gs.get("guardian_id")) == "":
		_ok("restart campagne : gardien vide")
	else:
		_fail("restart campagne : gardien vide")

	## Ancienne sauvegarde sans champ.
	var legacy := {
		"version": 1,
		"step": 0,
		"docks_theme": 0,
	}
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		_fail("legacy save : écriture")
		return
	file.store_string(JSON.stringify(legacy))
	file = null
	if not bool(_gs.call("load_campaign")):
		_fail("legacy save : load")
		return
	if str(_gs.get("guardian_id")) == "":
		_ok("ancienne sauvegarde sans champ → aucun gardien")
	else:
		_fail("ancienne sauvegarde sans champ → aucun gardien")

	## Invalide → aucun.
	var bad := {
		"version": 1,
		"step": 0,
		"docks_theme": 0,
		"guardian_id": "dragon",
	}
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(bad))
	file = null
	_gs.call("load_campaign")
	if str(_gs.get("guardian_id")) == "":
		_ok("guardian_id invalide → aucun gardien")
	else:
		_fail("guardian_id invalide → aucun gardien")


func _find_location(main: Control) -> Control:
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null:
		return null
	if step_host.get_child_count() == 0:
		return null
	return step_host.get_child(0) as Control


func _find_hand(loc: Control) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_detail(main: Control) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _card_controls(hand: Control) -> Array[Control]:
	var out: Array[Control] = []
	if hand == null:
		return out
	if hand.has_method("get_card_controls"):
		for n in hand.call("get_card_controls") as Array:
			if n is Control:
				out.append(n as Control)
		return out
	for child in hand.get_children():
		if child is Control and str(child.name).begins_with("Card_"):
			out.append(child as Control)
	return out


func _find_card_index(hand: Control, card_id: String) -> int:
	var cards: Array[Control] = _card_controls(hand)
	for i in range(cards.size()):
		var data: CardData = cards[i].get_meta("card") as CardData
		if data != null and data.id == card_id:
			return i
	return -1


func _open_card(hand: Control, index: int) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if index < 0 or index >= cards.size():
		return
	var node: Control = cards[index]
	var data: CardData = node.get_meta("card") as CardData
	if data == null:
		return
	hand.emit_signal("card_clicked", data, node.get_global_rect())


func _await_open(detail: Control) -> void:
	for _i in range(12):
		await process_frame
		if detail != null and detail.has_method("is_open") and bool(detail.call("is_open")):
			break
	if detail != null and detail.has_method("finish_open_animation_for_test"):
		detail.call("finish_open_animation_for_test")
		await process_frame
		await process_frame


func _close_detail(detail: Control) -> void:
	if detail != null and detail.has_method("close_panel"):
		detail.call("close_panel")
	for _i in range(4):
		await process_frame


func _color_approx(a: Color, b: Color, eps: float = 0.02) -> bool:
	return (
		absf(a.r - b.r) <= eps
		and absf(a.g - b.g) <= eps
		and absf(a.b - b.b) <= eps
	)


func _bonus_row_text(bonus_row: Control) -> String:
	if bonus_row == null:
		return ""
	if bonus_row is Label:
		return (bonus_row as Label).text
	var bits: PackedStringArray = PackedStringArray()
	for child in bonus_row.get_children():
		if child is Label:
			bits.append((child as Label).text)
	return "".join(bits)


func _bonus_part_color(bonus_row: Control, part_index: int) -> Color:
	if bonus_row == null:
		return Color.BLACK
	var part: Label = bonus_row.get_node_or_null("BonusPart%d" % part_index) as Label
	if part == null:
		return Color.BLACK
	return part.get_theme_color("font_color")


func _hand_has_id(hand_arr: Array, card_id: String) -> bool:
	for c in hand_arr:
		if c != null and str(c.id) == card_id:
			return true
	return false


func _all_location_hands_have_base_and_combat(combat_id: String) -> bool:
	## Lieux avec set + carte combat gardien en fin de main.
	## C00020/C00021 : hors main Escalier (dilemme obligatoire).
	var prev_stairway_flag: bool = bool(_gs.get("stairway_turn_passed"))
	_gs.set("stairway_turn_passed", true)
	var base_by_step: Dictionary = {
		_gs.Step.CHURCH: [
			"priere_collective", "marche_forcee", "veillee", "repas", "gourde"
		],
		_gs.Step.STAIRWAY: [
			"fouille_niches", "B00010", "B00011", "voyage"
		],
		_gs.Step.WATER_CHAMBER: [
			"water_wait", "C00025", "C00026", "voyage"
		],
		_gs.Step.DOCKS: [
			"reperer_quais", "negocier_passage", "charger_provisions", "repas", "gourde"
		],
	}
	for step in base_by_step.keys():
		var hand: Array = LocationDecks.build_hand(step)
		var want: Array = base_by_step[step] as Array
		for id in want:
			if not _hand_has_id(hand, str(id)):
				_gs.set("stairway_turn_passed", prev_stairway_flag)
				return false
		if not _hand_has_id(hand, combat_id):
			_gs.set("stairway_turn_passed", prev_stairway_flag)
			return false
		## Une seule occurrence de la carte combat, en fin de main.
		var combat_count := 0
		for c in hand:
			if c != null and str(c.id) == combat_id:
				combat_count += 1
		if combat_count != 1:
			_gs.set("stairway_turn_passed", prev_stairway_flag)
			return false
		if hand.is_empty() or str(hand[hand.size() - 1].id) != combat_id:
			_gs.set("stairway_turn_passed", prev_stairway_flag)
			return false
	_gs.set("stairway_turn_passed", prev_stairway_flag)
	return true


func _no_location_hand_has_combat() -> bool:
	var combat_ids: Array[String] = [
		GuardianCards.COMBAT_CARD_ID_FEE,
		GuardianCards.COMBAT_CARD_ID_CHOUETTE,
		GuardianCards.COMBAT_CARD_ID_CAILLOU,
		GuardianCards.LEGACY_COMBAT_CARD_ID,
	]
	for step in [
		_gs.Step.CHURCH,
		_gs.Step.STAIRWAY,
		_gs.Step.WATER_CHAMBER,
		_gs.Step.SOUTERRAINS,
		_gs.Step.DOCKS,
	]:
		var hand: Array = LocationDecks.build_hand(step)
		for cid in combat_ids:
			if _hand_has_id(hand, cid):
				return false
	return true


func _granted_ids() -> Array:
	return _gs.get("granted_action_card_ids") as Array


func _check_guardian_combat_card() -> void:
	## Sélection id par gardien (RM135).
	var id_map_ok: bool = (
		GuardianCards.combat_card_id_for_guardian("fee") == GuardianCards.COMBAT_CARD_ID_FEE
		and GuardianCards.combat_card_id_for_guardian("chouette")
		== GuardianCards.COMBAT_CARD_ID_CHOUETTE
		and GuardianCards.combat_card_id_for_guardian("caillou")
		== GuardianCards.COMBAT_CARD_ID_CAILLOU
		and GuardianCards.combat_card_id_for_guardian("") == ""
		and GuardianCards.combat_card_id_for_guardian("inconnu") == ""
		and GuardianCards.guardian_id_for_card_id(GuardianCards.COMBAT_CARD_ID_FEE) == "fee"
		and GuardianCards.guardian_id_for_card_id(GuardianCards.COMBAT_CARD_ID_CHOUETTE)
		== "chouette"
		and GuardianCards.guardian_id_for_card_id(GuardianCards.COMBAT_CARD_ID_CAILLOU)
		== "caillou"
		and GuardianCards.guardian_id_for_card_id(GuardianCards.LEGACY_COMBAT_CARD_ID) == ""
		and GuardianCards.guardian_id_for_card_id("x") == ""
	)
	if id_map_ok:
		_ok("RM135 : combat_card_id_for_guardian / guardian_id_for_card_id")
	else:
		_fail("RM135 : combat_card_id_for_guardian / guardian_id_for_card_id")

	## Avant choix : resolve_turn ne crée rien.
	_gs.call("restart_campaign")
	var none_created := true
	for _i in range(3):
		var r0: Dictionary = _gs.call("resolve_turn") as Dictionary
		if bool(r0.get("guardian_card_created", true)):
			none_created = false
	var granted_empty: bool = _granted_ids().is_empty()
	if none_created and granted_empty and _no_location_hand_has_combat():
		_ok("RM135 : sans gardien, aucune carte combat créée")
	else:
		_fail("RM135 : sans gardien, aucune carte combat créée")

	## Fée : carte « L'Ombre du ciel » à la clôture.
	_gs.call("restart_campaign")
	_gs.call("select_pending_group_action", _find_card(_church_hand(), "priere_collective"))
	var r_fee: Dictionary = _gs.call("resolve_turn") as Dictionary
	var fee_cards: Array = _gs.call("get_granted_action_cards") as Array
	var fee_card: Variant = fee_cards[0] if not fee_cards.is_empty() else null
	var fee_art_ok := false
	if fee_card != null and str(fee_card.art_path) != "":
		fee_art_ok = ResourceLoader.exists(str(fee_card.art_path))
		if fee_art_ok:
			var tex: Texture2D = load(str(fee_card.art_path)) as Texture2D
			fee_art_ok = (
				tex != null
				and tex.get_width() == 768
				and tex.get_height() == 1152
				and is_equal_approx(float(tex.get_width()) / float(tex.get_height()), 2.0 / 3.0)
			)
	var fee_ok: bool = (
		str(_gs.get("guardian_id")) == "fee"
		and bool(r_fee.get("guardian_card_created", false))
		and _granted_ids().size() == 1
		and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_FEE
		and fee_card != null
		and str(fee_card.id) == GuardianCards.COMBAT_CARD_ID_FEE
		and str(fee_card.name) == GuardianCards.FEE_NAME
		and int(fee_card.type) == int(CardData.CardType.GROUP_ACTION)
		and int(fee_card.category) == int(CardData.Category.COMBAT)
		and int(fee_card.get_action_kind()) == int(CardData.ActionKind.COMBAT)
		and not bool(_gs.call("is_guardian_card", fee_card))
		and str(fee_card.description) == GuardianCards.FEE_DESCRIPTION
		and str(fee_card.detailed_description) == GuardianCards.FEE_COMBAT_DETAILED
		and str(fee_card.panel_description())
		== GuardianCards.FEE_COMBAT_DETAILED + "\n" + COST_COMBAT_LINE
		and fee_art_ok
		and _all_location_hands_have_base_and_combat(GuardianCards.COMBAT_CARD_ID_FEE)
	)
	if fee_ok:
		_ok("RM135 : Fée → L'Ombre du ciel (textes + art + tous lieux)")
	else:
		_fail("RM135 : Fée → L'Ombre du ciel (textes + art + tous lieux)")

	## CardFace : EventArt visible, PortraitArt masqué.
	if fee_card != null:
		var face := CardFace.new()
		root.add_child(face)
		face.setup(fee_card as CardData)
		await process_frame
		var event_art: TextureRect = face.get_node_or_null("EventArt") as TextureRect
		var portrait: TextureRect = face.get_node_or_null("PortraitArt") as TextureRect
		var face_ok: bool = (
			event_art != null
			and event_art.visible
			and event_art.texture != null
			and portrait != null
			and not portrait.visible
		)
		face.queue_free()
		if face_ok:
			_ok("RM135 : CardFace EventArt visible, PortraitArt masqué")
		else:
			_fail("RM135 : CardFace EventArt visible, PortraitArt masqué")
	else:
		_fail("RM135 : CardFace EventArt visible, PortraitArt masqué")

	## Pas de duplication après plusieurs tours (Fée).
	for _j in range(3):
		_gs.call("resolve_turn")
	if (
		_granted_ids().size() == 1
		and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_FEE
	):
		_ok("RM135 : pas de duplication après 3 tours (Fée)")
	else:
		_fail("RM135 : pas de duplication après 3 tours (Fée)")

	## Chouette : placeholder dédié, pas la carte Fée.
	_gs.call("restart_campaign")
	if not _granted_ids().is_empty() or not _no_location_hand_has_combat():
		_fail("RM135 : Chouette — aucune carte avant choix")
	else:
		_activate_guardian("veillee")
		if str(_gs.get("guardian_id")) != "chouette":
			_fail("RM135 : précondition Chouette")
			return
		if not _granted_ids().is_empty() or not _no_location_hand_has_combat():
			_fail("RM135 : Chouette — carte absente avant clôture")
		else:
			_ok("RM135 : Chouette — carte absente avant clôture")
		var r_chou: Dictionary = _gs.call("resolve_turn") as Dictionary
		var chou_cards: Array = _gs.call("get_granted_action_cards") as Array
		var chou_card: Variant = chou_cards[0] if not chou_cards.is_empty() else null
		var chou_ok: bool = (
			bool(r_chou.get("guardian_card_created", false))
			and _granted_ids().size() == 1
			and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_CHOUETTE
			and chou_card != null
			and str(chou_card.id) == GuardianCards.COMBAT_CARD_ID_CHOUETTE
			and str(chou_card.name) == "Combat"
			and str(chou_card.panel_description())
			== GuardianCards.CHOUETTE_COMBAT_DETAILED + "\n" + COST_COMBAT_LINE
			and str(chou_card.id) != GuardianCards.COMBAT_CARD_ID_FEE
			and _all_location_hands_have_base_and_combat(GuardianCards.COMBAT_CARD_ID_CHOUETTE)
		)
		if chou_ok:
			_ok("RM135 : Chouette → placeholder dédié")
		else:
			_fail("RM135 : Chouette → placeholder dédié")
		for _k in range(3):
			_gs.call("resolve_turn")
		if (
			_granted_ids().size() == 1
			and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_CHOUETTE
		):
			_ok("RM135 : pas de duplication après 3 tours (Chouette)")
		else:
			_fail("RM135 : pas de duplication après 3 tours (Chouette)")

	## Caillou : placeholder dédié, pas la carte Fée.
	_gs.call("restart_campaign")
	_gs.call("select_pending_group_action", _find_card(_church_hand(), "marche_forcee"))
	var r_cai: Dictionary = _gs.call("resolve_turn") as Dictionary
	var cai_cards: Array = _gs.call("get_granted_action_cards") as Array
	var cai_card: Variant = cai_cards[0] if not cai_cards.is_empty() else null
	var cai_ok: bool = (
		str(_gs.get("guardian_id")) == "caillou"
		and bool(r_cai.get("guardian_card_created", false))
		and _granted_ids().size() == 1
		and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_CAILLOU
		and cai_card != null
		and str(cai_card.id) == GuardianCards.COMBAT_CARD_ID_CAILLOU
		and str(cai_card.name) == "Combat"
		and str(cai_card.panel_description())
		== GuardianCards.CAILLOU_COMBAT_DETAILED + "\n" + COST_COMBAT_LINE
		and str(cai_card.id) != GuardianCards.COMBAT_CARD_ID_FEE
		and _all_location_hands_have_base_and_combat(GuardianCards.COMBAT_CARD_ID_CAILLOU)
	)
	if cai_ok:
		_ok("RM135 : Caillou → placeholder dédié")
	else:
		_fail("RM135 : Caillou → placeholder dédié")

	## Jouer la carte de la Fée → combat immédiat ; utilisée → hors main.
	_gs.call("restart_campaign")
	_gs.call("select_pending_group_action", _find_card(_church_hand(), "priere_collective"))
	_gs.call("resolve_turn")
	var combat: Variant = null
	for c in _gs.call("get_granted_action_cards") as Array:
		if c != null and str(c.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			combat = c
			break
	if combat == null:
		_fail("RM135 : carte Fée jouable (absente)")
		return
	_gs.call("select_pending_group_action", combat)
	var r_play: Dictionary = _gs.call("resolve_turn") as Dictionary
	var sched: Dictionary = _gs.get("scheduled_combat") as Dictionary
	var cr_play: Dictionary = r_play.get("combat_result", {}) as Dictionary
	var group: Variant = _gs.call("get_active_group")
	var play_ok: bool = (
		not bool(r_play.get("guardian_card_created", true))
		and sched.is_empty()
		and not cr_play.is_empty()
		and str(cr_play.get("card_id")) == GuardianCards.COMBAT_CARD_ID_FEE
		and group != null
		and bool(group.used_card_ids.get(GuardianCards.COMBAT_CARD_ID_FEE, false))
		and bool(_gs.call("is_card_held_out_of_hand", combat))
	)
	var still_in_build: bool = _hand_has_id(
		LocationDecks.build_hand(_gs.Step.CHURCH), GuardianCards.COMBAT_CARD_ID_FEE
	)
	if play_ok and still_in_build:
		_ok("RM135 : jouer Fée → combat immédiat, carte utilisée")
	else:
		_fail(
			"RM135 : jouer Fée → combat (sched=%s cr=%s used=%s held=%s)"
			% [sched, not cr_play.is_empty(), play_ok, bool(_gs.call("is_card_held_out_of_hand", combat))]
		)

	## Save/load conserve la carte de la Fée.
	_gs.call("restart_campaign")
	_gs.call("select_pending_group_action", _find_card(_church_hand(), "priere_collective"))
	_gs.call("resolve_turn")
	_gs.call("save_campaign")
	if not bool(_gs.call("load_campaign")):
		_fail("RM135 : save/load load_campaign")
		return
	if (
		str(_gs.get("guardian_id")) == "fee"
		and _granted_ids().size() == 1
		and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_FEE
		and _all_location_hands_have_base_and_combat(GuardianCards.COMBAT_CARD_ID_FEE)
	):
		_ok("RM135 : save/load conserve la carte Fée")
	else:
		_fail("RM135 : save/load conserve la carte Fée")

	## Migration legacy "combat_gardien" + guardian_id fee → combat_gardien_fee.
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"turn": 2,
				"guardian_id": "fee",
				"granted_action_card_ids": [GuardianCards.LEGACY_COMBAT_CARD_ID],
			}
		)
	)
	file = null
	_gs.call("load_campaign")
	if (
		str(_gs.get("guardian_id")) == "fee"
		and _granted_ids().size() == 1
		and str(_granted_ids()[0]) == GuardianCards.COMBAT_CARD_ID_FEE
	):
		_ok("RM135 : migration legacy combat_gardien → fee")
	else:
		_fail("RM135 : migration legacy combat_gardien → fee")

	## Carte d'un autre gardien ignorée.
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"turn": 2,
				"guardian_id": "fee",
				"granted_action_card_ids": [GuardianCards.COMBAT_CARD_ID_CHOUETTE],
			}
		)
	)
	file = null
	_gs.call("load_campaign")
	if str(_gs.get("guardian_id")) == "fee" and _granted_ids().is_empty():
		_ok("RM135 : carte d'un autre gardien ignorée")
	else:
		_fail("RM135 : carte d'un autre gardien ignorée")

	## Sauvegarde sans gardien → pas de carte (même si clé présente).
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"turn": 2,
				"guardian_id": "",
				"granted_action_card_ids": [GuardianCards.COMBAT_CARD_ID_FEE],
			}
		)
	)
	file = null
	_gs.call("load_campaign")
	if str(_gs.get("guardian_id")) == "" and _granted_ids().is_empty() and _no_location_hand_has_combat():
		_ok("RM135 : sauvegarde sans gardien → pas de carte")
	else:
		_fail("RM135 : sauvegarde sans gardien → pas de carte")

	_gs.call("restart_campaign")
	_gs.call("select_pending_group_action", _find_card(_church_hand(), "priere_collective"))
	_gs.call("resolve_turn")
	_gs.call("restart_campaign")
	if str(_gs.get("guardian_id")) == "" and _granted_ids().is_empty() and _no_location_hand_has_combat():
		_ok("RM135 : restart_campaign vide la carte")
	else:
		_fail("RM135 : restart_campaign vide la carte")


func _check_guardian_combat_enemies() -> void:
	## RM-163 : chaque carte combat affronte les deux autres gardiens.
	const cases: Array = [
		{
			"guardian": "fee",
			"card_id": GuardianCards.COMBAT_CARD_ID_FEE,
			"enemies": ["enemy_hibou", "enemy_caillou"],
			"forbidden": ["enemy_fee"],
			"seed": 1111,
		},
		{
			"guardian": "caillou",
			"card_id": GuardianCards.COMBAT_CARD_ID_CAILLOU,
			"enemies": ["enemy_hibou", "enemy_fee"],
			"forbidden": ["enemy_caillou"],
			"seed": 2222,
		},
		{
			"guardian": "chouette",
			"card_id": GuardianCards.COMBAT_CARD_ID_CHOUETTE,
			"enemies": ["enemy_caillou", "enemy_fee"],
			"forbidden": ["enemy_hibou"],
			"seed": 3333,
		},
	]
	for case_v in cases:
		var case: Dictionary = case_v as Dictionary
		var gid: String = str(case["guardian"])
		var card_id: String = str(case["card_id"])
		_gs.call("restart_campaign")
		_gs.set("guardian_id", gid)
		_gs.call("_ensure_guardian_item")
		_gs.call("_maybe_grant_guardian_combat_card")
		var combat_card: Variant = null
		for c in _gs.call("get_granted_action_cards") as Array:
			if c != null and str(c.id) == card_id:
				combat_card = c
				break
		if combat_card == null:
			_fail("RM163 combat %s : carte absente" % gid)
			continue
		var group: Variant = _gs.call("get_active_group")
		var rng := RandomNumberGenerator.new()
		rng.seed = int(case["seed"])
		_gs.set("combat_rng", rng)
		_gs.call("select_pending_group_action", combat_card)
		var r: Dictionary = _gs.call("resolve_turn") as Dictionary
		var last: Dictionary = _gs.get("last_combat_result") as Dictionary
		var cr: Dictionary = r.get("combat_result", {}) as Dictionary
		var ally_ids: Array = []
		var enemy_ids: Array = []
		for snap in last.get("combatants", []) as Array:
			var sd: Dictionary = snap as Dictionary
			if str(sd.get("team")) == "ally":
				ally_ids.append(str(sd.get("id")))
			elif str(sd.get("team")) == "enemy":
				enemy_ids.append(str(sd.get("id")))
		var want_enemies: Array = case["enemies"] as Array
		var forbidden: Array = case["forbidden"] as Array
		## Combat du groupe ; au départ le groupe = le prêtre vampire seul.
		var allies_ok: bool = (
			ally_ids.size() == 1
			and str(ally_ids[0]) == "player_group"
			and not ("prince" in ally_ids)
			and not ("doublure" in ally_ids)
			and group.heroes.size() == 1
		)
		var enemies_ok: bool = enemy_ids.size() == 2
		for eid in want_enemies:
			if not (str(eid) in enemy_ids):
				enemies_ok = false
		for fid in forbidden:
			if str(fid) in enemy_ids:
				enemies_ok = false
		var ok: bool = (
			not cr.is_empty()
			and not last.is_empty()
			and str(last.get("card_id")) == card_id
			and str(last.get("group_id")) == str(group.id)
			and int(last.get("rounds_played", 0)) >= 1
			and allies_ok
			and enemies_ok
			and cr.hash() == last.hash()
		)
		if ok:
			_ok("RM163 : %s → alliés [player_group] ; ennemis %s" % [gid, want_enemies])
		else:
			_fail(
				"RM163 : %s (card=%s allies=%s enemies=%s rounds=%s)"
				% [gid, last.get("card_id"), ally_ids, enemy_ids, last.get("rounds_played")]
			)


func _check_guardian_combat_card_ui() -> void:
	## Main UI : carte apparaît sans recharger l'écran après resolve_turn.
	if _main == null or not is_instance_valid(_main):
		var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
		if packed == null:
			_fail("RM134 UI : load main.tscn")
			return
		_main = packed.instantiate() as Control
		root.add_child(_main)
		_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for _i in range(6):
			await process_frame

	_gs.call("restart_campaign")
	for _i in range(6):
		await process_frame
	var loc: Control = _find_location(_main)
	var hand: Control = _find_hand(loc)
	if loc == null or hand == null:
		_fail("RM134 UI : setup")
		return
	var combat_id: String = GuardianCards.COMBAT_CARD_ID_CHOUETTE
	if _find_card_index(hand, combat_id) >= 0:
		_fail("RM134 UI : carte absente avant choix")
		return
	_gs.call("select_pending_group_action", _find_card(_church_hand(), "veillee"))
	_gs.call("resolve_turn")
	for _i in range(6):
		await process_frame
	var idx: int = _find_card_index(hand, combat_id)
	if idx >= 0 and str(_gs.get("guardian_id")) == "chouette":
		_ok("RM134 UI : carte en main sans recharger l'écran")
	else:
		_fail("RM134 UI : carte en main sans recharger l'écran (idx=%d)" % idx)

	## Jouable depuis la main UI → combat immédiat (Chouette : moteur Caillou+Fée).
	var rng_ui := RandomNumberGenerator.new()
	rng_ui.seed = 7777
	_gs.set("combat_rng", rng_ui)
	_open_card(hand, idx)
	var detail: Control = _find_detail(_main)
	await _await_open(detail)
	var combat_desc: Label = detail.find_child("DescriptionLabel", true, false) as Label if detail else null
	var combat_stam_row: Control = detail.find_child("StaminaCostRow", true, false) as Control if detail else null
	var combat_stam_icon: TextureRect = detail.find_child("StaminaCostIcon", true, false) as TextureRect if detail else null
	var combat_stam_lbl: Label = detail.find_child("StaminaCostLabel", true, false) as Label if detail else null
	var combat_stam_ok := (
		combat_desc != null
		and combat_desc.text.find("Cost:") < 0
		and combat_stam_row != null
		and combat_stam_row.visible
		and combat_stam_icon != null
		and combat_stam_icon.visible
		and combat_stam_icon.texture != null
		and combat_stam_lbl != null
		and combat_stam_lbl.text == "−20 %"
	)
	if combat_stam_ok:
		_ok("fiche combat : logo endurance + −20 % sans Coût :")
	else:
		_fail("fiche combat : logo endurance + −20 % sans Coût :")
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	if action_btn == null or action_btn.disabled:
		_fail("RM134 UI : bouton Choisir indisponible")
		return
	action_btn.pressed.emit()
	await process_frame
	await process_frame
	if loc.has_method("finish_pending_fly_for_test"):
		loc.call("finish_pending_fly_for_test")
	await process_frame
	if not bool(_gs.call("has_pending_group_action")):
		_fail("RM134 UI : carte non mise en attente")
		return
	var r_ui: Dictionary = _gs.call("resolve_turn") as Dictionary
	for _i in range(4):
		await process_frame
	## Après resolve_turn, step_changed peut reconstruire le lieu : reprendre la main.
	loc = _find_location(_main)
	hand = _find_hand(loc)
	var sched: Dictionary = _gs.get("scheduled_combat") as Dictionary
	var steps_ui: Array = _gs.get("last_turn_resolution_steps") as Array
	var last_ui: Dictionary = _gs.get("last_combat_result") as Dictionary
	var cr_ui: Dictionary = r_ui.get("combat_result", {}) as Dictionary
	var ui_enemy_ids: Array = []
	for snap_ui in last_ui.get("combatants", []) as Array:
		var sd_ui: Dictionary = snap_ui as Dictionary
		if str(sd_ui.get("team")) == "enemy":
			ui_enemy_ids.append(str(sd_ui.get("id")))
	var gone: bool = hand == null or _find_card_index(hand, combat_id) < 0
	if (
		sched.is_empty()
		and steps_ui.size() >= 3
		and str(steps_ui[0]) == "food"
		and str(steps_ui[1]) == "action"
		and str(steps_ui[2]) == "combat"
		and not cr_ui.is_empty()
		and not last_ui.is_empty()
		and str(last_ui.get("card_id")) == combat_id
		and ui_enemy_ids.size() == 2
		and "enemy_caillou" in ui_enemy_ids
		and "enemy_fee" in ui_enemy_ids
		and not ("enemy_hibou" in ui_enemy_ids)
		and gone
	):
		_ok("RM134 UI : jouer la carte lance le combat immédiat et la retire")
	else:
		_fail("RM134 UI : jouer la carte lance le combat immédiat et la retire")


func _check_panel_ui() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("panneau UI : load main.tscn")
		return
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("panneau UI : instantiate")
		return
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _i in range(6):
		await process_frame

	_gs.call("restart_campaign")
	for _i in range(6):
		await process_frame

	var loc: Control = _find_location(_main)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(_main)
	if loc == null or hand == null or detail == null:
		_fail("panneau UI : setup")
		return

	var cases: Array = [
		{
			"id": "veillee",
			"text": CHOUETTE_TEXT,
			"bonus": "Charisma +10 · Food -1",
			"colors": [COLOR_OK, COLOR_PENALTY],
			"label": "Chouette",
			"stamina_pct": 0,
		},
		{
			"id": "priere_collective",
			"text": FEE_TEXT,
			"bonus": "Intelligence +10 · Magic +5",
			"colors": [COLOR_OK, COLOR_OK],
			"label": "Fée",
			"stamina_pct": 0,
		},
		{
			"id": "marche_forcee",
			"text": CAILLOU_TEXT,
			"bonus": "Intelligence -1 · Belief +10",
			"colors": [COLOR_PENALTY, COLOR_OK],
			"label": "Caillou",
			"stamina_pct": 0,
		},
	]
	for case in cases:
		var idx: int = _find_card_index(hand, str(case["id"]))
		if idx < 0:
			_fail("panneau %s : carte absente" % case["label"])
			continue
		_open_card(hand, idx)
		await _await_open(detail)
		for _i in range(3):
			await process_frame

		var desc: Label = detail.find_child("DescriptionLabel", true, false) as Label
		var bonus_lbl: Control = detail.find_child("GuardianBonusLabel", true, false) as Control
		var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
		if sheet == null:
			sheet = detail.find_child("SheetBody", true, false) as Control
		var stam_row: Control = detail.find_child("StaminaCostRow", true, false) as Control
		var stam_icon: TextureRect = detail.find_child("StaminaCostIcon", true, false) as TextureRect
		var stam_lbl: Label = detail.find_child("StaminaCostLabel", true, false) as Label
		var want_pct: int = int(case.get("stamina_pct", 0))
		var stam_ok := false
		if want_pct > 0:
			stam_ok = (
				stam_row != null
				and stam_row.visible
				and stam_icon != null
				and stam_icon.visible
				and stam_icon.texture != null
				and stam_lbl != null
				and stam_lbl.visible
				and stam_lbl.text == ("−%d %%" % want_pct)
				and desc != null
				and desc.text.find("Cost:") < 0
			)
		else:
			stam_ok = stam_row == null or not stam_row.visible

		var desc_ok: bool = (
			desc != null
			and desc.visible
			and desc.text == str(case["text"])
			and desc.autowrap_mode != TextServer.AUTOWRAP_OFF
		)
		var got_bonus: String = _bonus_row_text(bonus_lbl)
		var bonus_ok: bool = bonus_lbl != null and bonus_lbl.visible and got_bonus == str(case["bonus"])
		var color_ok := false
		if bonus_lbl != null:
			var want_colors: Array = case["colors"] as Array
			color_ok = true
			for ci in range(want_colors.size()):
				if not _color_approx(_bonus_part_color(bonus_lbl, ci), want_colors[ci] as Color):
					color_ok = false
					break

		var no_overflow := true
		if bonus_lbl != null and sheet != null:
			var br: Rect2 = bonus_lbl.get_global_rect()
			var sr: Rect2 = sheet.get_global_rect()
			## Tolérance légère (padding) : le label doit rester dans le panneau.
			if br.position.x < sr.position.x - 2.0 or br.end.x > sr.end.x + 2.0:
				no_overflow = false
			if br.position.y < sr.position.y - 2.0 or br.end.y > sr.end.y + 4.0:
				no_overflow = false

		if desc_ok and bonus_ok and color_ok and no_overflow and stam_ok:
			_ok("panneau %s : texte + bonus couleur + pas de débordement" % case["label"])
		else:
			_fail(
				"panneau %s : texte=%s bonus=%s color=%s overflow=%s stam=%s got_bonus=%s"
				% [case["label"], desc_ok, bonus_ok, color_ok, not no_overflow, stam_ok, got_bonus]
			)
		await _close_detail(detail)


func _check_caillou_croyance_gauge() -> void:
	## Jauge fiche du porteur = Croyance effective sous Caillou.
	if _main == null or not is_instance_valid(_main):
		var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
		if packed == null:
			_fail("jauge Caillou : load main.tscn")
			return
		_main = packed.instantiate() as Control
		root.add_child(_main)
		_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for _i in range(6):
			await process_frame

	_activate_guardian("marche_forcee")
	var player: Variant = _player()
	player.croyance = 0
	for _i in range(4):
		await process_frame

	var detail: Control = _main.get_node_or_null("%CharacterDetailPanel") as Control
	if detail == null:
		detail = _main.find_child("CharacterDetailPanel", true, false) as Control
	if detail == null or not detail.has_method("open_hero"):
		_fail("jauge Caillou : CharacterDetailPanel")
		return
	detail.call("open_hero", player)
	for _i in range(6):
		await process_frame

	var gauge: Control = detail.find_child("CroyanceGauge", true, false) as Control
	var hover_text := ""
	if gauge != null:
		var axis: Control = gauge.get_node_or_null("AxisSlider") as Control
		if axis != null and axis.has_method("hover_value_text"):
			hover_text = str(axis.call("hover_value_text"))
	if (
		gauge != null
		and hover_text == "10"
		and int(player.croyance) == 0
		and int(_eff_croyance(player)) == 10
	):
		_ok("jauge fiche : Croyance effective 10 (brute 0) sous Caillou")
	else:
		_fail(
			"jauge fiche Caillou (val=%s raw=%s eff=%s)"
			% [
				hover_text if hover_text != "" else "null",
				player.croyance,
				_eff_croyance(player),
			]
		)
