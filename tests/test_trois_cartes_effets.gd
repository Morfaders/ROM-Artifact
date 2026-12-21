extends SceneTree

## Effets B00012 (bassin Nat), B00018 (snack 1 héros), C00027 (Voyage Docks après C00030).
## Sauvegarde isolée : n'écrit jamais dans user://save.json.

const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const TEST_SAVE := "user://test_trois_cartes_effets_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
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

	if str(_gs.get("save_path")) == REAL_SAVE:
		_fail("save_path de test distinct de user://save.json")
		_finish()
		return
	_ok("save_path de test distinct de user://save.json")

	_check_nat_relation_new_game_and_legacy()
	_check_b00012_requires_nat_and_bonus()
	_check_b00012_loyalty_and_loot()
	_check_b00012_clamp_and_unique()
	_check_b00018_target_food_and_heal()
	_check_b00018_empty_stock_and_gates()
	_check_c00027_unlock_and_travel()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _gs != null:
		_gs.set("combat_rng", null)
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


func _group() -> Variant:
	return _gs.call("get_active_group")


func _hero(hero_id: String) -> Variant:
	var group: Variant = _group()
	if group == null:
		return null
	for entry in group.heroes:
		if entry != null and str(entry.id) == hero_id:
			return entry
	return null


func _find(step: Variant, card_id: String) -> Variant:
	for c in LocationDecks.build_hand(step):
		if c != null and str(c.id) == card_id:
			return c
	return null


func _add_nat() -> void:
	if _hero("doublure") != null:
		return
	_gs.call(
		"add_hero_to_group",
		int(_gs.get("active_group_index")),
		_gs.call("make_doublure_hero")
	)


func _prepare_water_with_nat() -> void:
	_gs.call("restart_campaign")
	_add_nat()
	_gs.set("stairway_combat_fled", true)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)


func _seed_rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_gs.set("combat_rng", rng)
	return rng


func _check_nat_relation_new_game_and_legacy() -> void:
	_gs.call("restart_campaign")
	if int(_gs.get("nat_relation")) == 0:
		_ok("New Game : nat_relation = 0")
	else:
		_fail("New Game : nat_relation = 0 (got %s)" % str(_gs.get("nat_relation")))

	_gs.set("nat_relation", -12)
	_gs.call("save_campaign")
	_gs.set("nat_relation", 40)
	var loaded: bool = bool(_gs.call("load_campaign"))
	if loaded and int(_gs.get("nat_relation")) == -12:
		_ok("save/load : nat_relation persisté")
	else:
		_fail("save/load : nat_relation persisté (got %s)" % str(_gs.get("nat_relation")))

	_gs.call("restart_campaign")
	if int(_gs.get("nat_relation")) == 0:
		_ok("restart après save : nat_relation remis à 0")
	else:
		_fail("restart après save : nat_relation remis à 0")

	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "step": 0, "docks_theme": 0}))
	file = null
	_gs.set("nat_relation", 55)
	var legacy_ok: bool = bool(_gs.call("load_campaign"))
	if legacy_ok and int(_gs.get("nat_relation")) == 0:
		_ok("ancienne sauvegarde sans nat_relation → 0")
	else:
		_fail(
			"ancienne sauvegarde sans nat_relation → 0 (loaded=%s got=%s)"
			% [legacy_ok, str(_gs.get("nat_relation"))]
		)


func _check_b00012_requires_nat_and_bonus() -> void:
	_gs.call("restart_campaign")
	_gs.set("stairway_combat_fled", true)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var card: Variant = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var no_nat: Dictionary = _gs.call("activate_card", card) as Dictionary
	if card != null and not bool(no_nat.get("ok", true)):
		_ok("B00012 sans Nat : refusée")
	else:
		_fail("B00012 sans Nat : refusée (%s)" % str(no_nat))

	_prepare_water_with_nat()
	var nat: Variant = _hero("doublure")
	nat.hp = 0
	card = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var dead: Dictionary = _gs.call("activate_card", card) as Dictionary
	if not bool(dead.get("ok", true)):
		_ok("B00012 Nat à 0 PV : refusée")
	else:
		_fail("B00012 Nat à 0 PV : refusée")

	_prepare_water_with_nat()
	nat = _hero("doublure")
	nat.bonus_action_used_this_turn = true
	card = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var used_bonus: Dictionary = _gs.call("can_activate_card", card) as Dictionary
	if not bool(used_bonus.get("ok", true)):
		_ok("B00012 : action bonus de Nat déjà utilisée → refus")
	else:
		_fail("B00012 : action bonus de Nat déjà utilisée → refus")


func _check_b00012_loyalty_and_loot() -> void:
	var gem_seed: int = -1
	var gold_seed: int = -1
	for s in range(1, 80):
		var preview := RandomNumberGenerator.new()
		preview.seed = s
		var gem: bool = (preview.randi() % 2) == 0
		if gem and gem_seed < 0:
			gem_seed = s
		if not gem and gold_seed < 0:
			gold_seed = s
		if gem_seed >= 0 and gold_seed >= 0:
			break

	_prepare_water_with_nat()
	_gs.set("nat_relation", 3)
	var nat: Variant = _hero("doublure")
	nat.gems = 2
	nat.gold = 4
	_seed_rng(gem_seed)
	var card: Variant = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var gem_act: Dictionary = _gs.call("activate_card", card) as Dictionary
	nat = _hero("doublure")
	if (
		bool(gem_act.get("ok", false))
		and int(_gs.get("nat_relation")) == -2
		and int(nat.gems) == 3
		and int(nat.gold) == 4
		and bool(nat.bonus_action_used_this_turn)
	):
		_ok("B00012 : −5 loyauté, +1 gemme à Nat")
	else:
		_fail(
			"B00012 : −5 loyauté, +1 gemme (ok=%s rel=%s gems=%s gold=%s msg=%s)"
			% [
				str(gem_act.get("ok")),
				str(_gs.get("nat_relation")),
				str(nat.gems) if nat else "?",
				str(nat.gold) if nat else "?",
				str(gem_act.get("message", "")),
			]
		)

	_prepare_water_with_nat()
	_gs.set("nat_relation", 0)
	nat = _hero("doublure")
	nat.gems = 1
	nat.gold = 7
	_seed_rng(gold_seed)
	card = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var gold_act: Dictionary = _gs.call("activate_card", card) as Dictionary
	nat = _hero("doublure")
	if (
		bool(gold_act.get("ok", false))
		and int(_gs.get("nat_relation")) == -5
		and int(nat.gems) == 1
		and int(nat.gold) == 22
	):
		_ok("B00012 : −5 loyauté, +15 or à Nat")
	else:
		_fail(
			"B00012 : −5 loyauté, +15 or (ok=%s rel=%s gems=%s gold=%s)"
			% [
				str(gold_act.get("ok")),
				str(_gs.get("nat_relation")),
				str(nat.gems) if nat else "?",
				str(nat.gold) if nat else "?",
			]
		)


func _check_b00012_clamp_and_unique() -> void:
	_prepare_water_with_nat()
	_gs.set("nat_relation", -98)
	_seed_rng(1)
	var card: Variant = _find(_gs.Step.WATER_CHAMBER, "B00012")
	_gs.call("activate_card", card)
	if int(_gs.get("nat_relation")) == -100:
		_ok("B00012 : nat_relation borné à −100")
	else:
		_fail("B00012 : nat_relation borné à −100 (got %s)" % str(_gs.get("nat_relation")))

	_gs.call("end_turn")
	card = _find(_gs.Step.WATER_CHAMBER, "B00012")
	var again: Dictionary = _gs.call("activate_card", card) as Dictionary
	if card == null or not bool(again.get("ok", true)):
		_ok("B00012 : usage unique")
	else:
		_fail("B00012 : usage unique")

	_gs.set("nat_relation", 140)
	_gs.call("save_campaign")
	_gs.call("load_campaign")
	if int(_gs.get("nat_relation")) == 100:
		_ok("load : nat_relation borné à 100")
	else:
		_fail("load : nat_relation borné à 100 (got %s)" % str(_gs.get("nat_relation")))


func _check_b00018_target_food_and_heal() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	_add_nat()
	var card: Variant = _find(_gs.Step.SOUTERRAINS, "B00018")
	if (
		card != null
		and bool(card.needs_target)
		and int(card.max_targets) == 1
		and str(card.effect_id) == "souterrains_snack"
	):
		_ok("B00018 : needs_target, max_targets=1")
	else:
		_fail("B00018 : needs_target, max_targets=1")

	var no_target: Dictionary = _gs.call("activate_card", card) as Dictionary
	if not bool(no_target.get("ok", true)):
		_ok("B00018 sans cible : refusée")
	else:
		_fail("B00018 sans cible : refusée")

	var two: Dictionary = _gs.call("can_activate_card", card, -1, [0, 1]) as Dictionary
	if not bool(two.get("ok", true)):
		_ok("B00018 : pas le groupe entier (max 1 cible)")
	else:
		_fail("B00018 : pas le groupe entier (max 1 cible)")

	var group: Variant = _group()
	group.food_stock = 4
	var player: Variant = _hero("player_group")
	var nat: Variant = _hero("doublure")
	player.max_hp = 100
	player.hp = 40
	player.max_stamina = 100
	player.stamina = 20
	nat.max_hp = 80
	nat.hp = 50
	nat.max_stamina = 80
	nat.stamina = 30
	var snack: Dictionary = _gs.call("activate_card", card, -1, [0]) as Dictionary
	var heal_player: int = int(round(100.0 * 0.15))
	if (
		bool(snack.get("ok", false))
		and int(group.food_stock) == 3
		and int(player.hp) == 40 + heal_player
		and int(player.stamina) == 30
		and int(nat.hp) == 50
		and int(nat.stamina) == 30
	):
		_ok("B00018 : 1 ration, +15% PV et +10 endurance au héros ciblé seulement")
	else:
		_fail(
			"B00018 cible unique (ok=%s food=%s php=%s pst=%s nhp=%s nst=%s)"
			% [
				str(snack.get("ok")),
				str(group.food_stock),
				str(player.hp),
				str(player.stamina),
				str(nat.hp),
				str(nat.stamina),
			]
		)

	_gs.call("end_turn")
	card = _find(_gs.Step.SOUTERRAINS, "B00018")
	var again: Dictionary = _gs.call("activate_card", card, -1, [1]) as Dictionary
	if card == null or not bool(again.get("ok", true)):
		_ok("B00018 : usage unique")
	else:
		_fail("B00018 : usage unique")


func _check_b00018_empty_stock_and_gates() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	var group: Variant = _group()
	group.food_stock = 0
	var player: Variant = _hero("player_group")
	player.max_hp = 80
	player.hp = 10
	player.max_stamina = 50
	player.stamina = 5
	var card: Variant = _find(_gs.Step.SOUTERRAINS, "B00018")
	var locked_combat: bool = bool(_gs.call("is_card_locked_until_combat_ended", card))
	var snack: Dictionary = _gs.call("activate_card", card, -1, [0]) as Dictionary
	var heal: int = int(round(80.0 * 0.15))
	if (
		not locked_combat
		and bool(snack.get("ok", false))
		and int(group.food_stock) == 0
		and int(player.hp) == 10 + heal
		and int(player.stamina) == 15
	):
		_ok("B00018 stock vide : soin gratuit, sans verrou post-combat")
	else:
		_fail(
			"B00018 stock vide (ok=%s lock=%s food=%s hp=%s st=%s)"
			% [
				str(snack.get("ok")),
				str(locked_combat),
				str(group.food_stock),
				str(player.hp),
				str(player.stamina),
			]
		)

	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	_gs.call("activate_card", _find(_gs.Step.SOUTERRAINS, "C00029"))
	card = _find(_gs.Step.SOUTERRAINS, "B00018")
	## Pendant la nuit, B00018 n'est plus dans la main ; l'objet carte reste refusé.
	var night_card: Variant = LocationDecks.build_hand(_gs.Step.SOUTERRAINS)
	var still_in_hand := false
	for c in night_card:
		if c != null and str(c.id) == "B00018":
			still_in_hand = true
	var snack_src: Variant = card
	if snack_src == null:
		## Reconstruire hors main via un état jour temporaire pour l'objet, puis revenir.
		_gs.set("souterrains_night_active", false)
		snack_src = _find(_gs.Step.SOUTERRAINS, "B00018")
		_gs.set("souterrains_night_active", true)
	var night_gate: Dictionary = _gs.call("can_activate_card", snack_src, -1, [0]) as Dictionary
	if not still_in_hand and not bool(night_gate.get("ok", true)):
		_ok("B00018 : injouable de nuit")
	else:
		_fail(
			"B00018 : injouable de nuit (hand=%s gate=%s)"
			% [str(still_in_hand), str(night_gate)]
		)


func _check_c00027_unlock_and_travel() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	if _find(_gs.Step.SOUTERRAINS, "voyage") == null and _find(_gs.Step.SOUTERRAINS, "C00027") == null:
		_ok("Souterrains jour : ni voyage générique ni C00027")
	else:
		_fail("Souterrains jour : ni voyage générique ni C00027")

	## Carte C00027 fabriquée : refusée tant que C00030 n'a pas été jouée.
	var group: Variant = _group()
	group.used_card_ids["C00030"] = true
	var unlocked_card: Variant = _find(_gs.Step.SOUTERRAINS, "C00027")
	group.used_card_ids.erase("C00030")
	var early: Dictionary = _gs.call("can_activate_card", unlocked_card) as Dictionary
	if unlocked_card != null and not bool(early.get("ok", true)):
		_ok("C00027 avant C00030 : refusée")
	else:
		_fail("C00027 avant C00030 : refusée (%s)" % str(early))

	_gs.call("activate_card", _find(_gs.Step.SOUTERRAINS, "C00029"))
	_gs.call("end_turn")
	if _find(_gs.Step.SOUTERRAINS, "C00027") == null:
		_ok("Nuit : C00027 absente")
	else:
		_fail("Nuit : C00027 absente")
	_gs.call("activate_card", _find(_gs.Step.SOUTERRAINS, "C00030"))
	var after: Variant = _find(_gs.Step.SOUTERRAINS, "C00027")
	if after != null:
		_ok("Après C00030 : C00027 dans la main")
	else:
		_fail("Après C00030 : C00027 dans la main")
	## C00030 a consommé l'action de groupe : tour suivant pour jouer C00027.
	_gs.call("end_turn")
	after = _find(_gs.Step.SOUTERRAINS, "C00027")
	var combat_lock: bool = bool(_gs.call("is_card_locked_until_combat_ended", after))
	var gate: Dictionary = _gs.call("can_activate_card", after) as Dictionary
	if after != null and bool(gate.get("ok", false)) and not combat_lock:
		_ok("Après C00030 : C00027 jouable sans combat préalable")
	else:
		_fail("Après C00030 : C00027 jouable (gate=%s lock=%s)" % [gate, combat_lock])

	after = _find(_gs.Step.SOUTERRAINS, "C00027")
	group = _group()
	for h in group.heroes:
		h.max_stamina = 100
		h.stamina = 50
	var sel: Dictionary = _gs.call("select_pending_group_action", after) as Dictionary
	_gs.call("resolve_turn")
	var stam_ok := true
	for h2 in group.heroes:
		if int(h2.stamina) != 40:
			stam_ok = false
	if (
		bool(sel.get("ok", false))
		and int(_gs.get("current_step")) == int(_gs.Step.DOCKS)
		and stam_ok
	):
		_ok("C00027 : voyage Docks, −10% endurance par membre")
	else:
		_fail(
			"C00027 voyage (sel=%s step=%s stam_ok=%s)"
			% [str(sel.get("ok")), str(_gs.get("current_step")), str(stam_ok)]
		)
