extends SceneTree

## Pipeline resolve_turn : nourriture → action ; catalogue ActionKind ; gardien UI ; combat stub.

const WINDOW_SIZE := Vector2i(1280, 720)
const CardDataScript := preload("res://scripts/cards/card_data.gd")
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const TurnActionCatalog := preload("res://scripts/cards/turn_action_catalog.gd")
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")

const TEST_SAVE := "user://test_resolution_tour_save.json"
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
	_gs.set("stairway_wall_break_force", 0)

	_check_action_kinds_catalog()
	_check_action_priority()
	_check_resolve_order_and_food_before_action()
	_check_resolve_without_pending()
	_check_resolve_with_pending_effects()
	_check_end_turn_resolves_pending()
	_check_single_food_consumption()
	_check_chouette_food_next_turn()
	_check_combat_stub()
	_check_combat_fee_immediate()
	_check_combat_hp_persists()
	_check_deplacement_and_stats()
	await _check_launch_and_next_turn()
	await _check_guardian_unique_and_advisor()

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


func _kind_name(kind: int) -> String:
	return TurnActionCatalog.kind_label(kind)


func _card_kind(card: Variant) -> int:
	if card == null:
		return -1
	if card.has_method("get_action_kind"):
		return int(card.get_action_kind())
	return int(card.action_kind)


func _check_action_kinds_catalog() -> void:
	var report: PackedStringArray = PackedStringArray()
	var church: Array = ChurchDeck.build_example_hand()
	var expected_church: Dictionary = {
		"priere_collective": int(CardDataScript.ActionKind.GARDIEN),
		"marche_forcee": int(CardDataScript.ActionKind.GARDIEN),
		"veillee": int(CardDataScript.ActionKind.GARDIEN),
	}
	var church_ok := true
	for c in church:
		if c == null or int(c.type) != int(CardDataScript.CardType.GROUP_ACTION):
			continue
		var kind: int = _card_kind(c)
		report.append("%s → %s" % [c.id, _kind_name(kind)])
		if expected_church.has(str(c.id)) and int(expected_church[str(c.id)]) != kind:
			church_ok = false
		if str(c.id) in expected_church and not bool(c.action_kind_explicit):
			church_ok = false
	if church_ok:
		_ok("cartes gardiennes : action_kind GARDIEN explicite")
	else:
		_fail("cartes gardiennes : action_kind GARDIEN explicite")

	var expected_green: Dictionary = {
		"C00020": int(CardDataScript.ActionKind.COMBAT),
		"C00021": int(CardDataScript.ActionKind.DEPLACEMENT),
		"C00025": int(CardDataScript.ActionKind.STATS),
		"C00026": int(CardDataScript.ActionKind.STATS),
		"C00028": int(CardDataScript.ActionKind.DEPLACEMENT),
		"C00029": int(CardDataScript.ActionKind.STATS),
		"reperer_quais": int(CardDataScript.ActionKind.DEPLACEMENT),
		"negocier_passage": int(CardDataScript.ActionKind.STATS),
		"charger_provisions": int(CardDataScript.ActionKind.STATS),
		"voyage": int(CardDataScript.ActionKind.DEPLACEMENT),
	}
	var greens_ok := true
	## C00020 / C00021 : format dilemme Escalier (hors main normale).
	for dcard in LocationDecks.make_stairway_dilemma_cards():
		if dcard == null:
			continue
		var kd: int = _card_kind(dcard)
		report.append("%s → %s" % [dcard.id, _kind_name(kd)])
		if expected_green.has(str(dcard.id)) and int(expected_green[str(dcard.id)]) != kd:
			greens_ok = false
	for step in [
		_gs.Step.STAIRWAY, _gs.Step.WATER_CHAMBER, _gs.Step.SOUTERRAINS, _gs.Step.DOCKS
	]:
		for c2 in LocationDecks.build_hand(step):
			if c2 == null or int(c2.type) != int(CardDataScript.CardType.GROUP_ACTION):
				continue
			var k2: int = _card_kind(c2)
			report.append("%s → %s" % [c2.id, _kind_name(k2)])
			if expected_green.has(str(c2.id)) and int(expected_green[str(c2.id)]) != k2:
				greens_ok = false
	if greens_ok:
		_ok("vertes lieux : kinds déduits (COMBAT/DEPLACEMENT/STATS)")
	else:
		_fail("vertes lieux : kinds déduits (COMBAT/DEPLACEMENT/STATS)")
	print("CATALOGUE ActionKind: " + ", ".join(report))


func _check_action_priority() -> void:
	var p_combat: int = int(_gs.call("action_priority", CardDataScript.ActionKind.COMBAT))
	var p_dep: int = int(_gs.call("action_priority", CardDataScript.ActionKind.DEPLACEMENT))
	var p_stats: int = int(_gs.call("action_priority", CardDataScript.ActionKind.STATS))
	if p_combat < p_dep and p_dep < p_stats:
		_ok("action_priority : combat < déplacement < stats")
	else:
		_fail("action_priority : combat < déplacement < stats (%d/%d/%d)" % [p_combat, p_dep, p_stats])


func _check_resolve_order_and_food_before_action() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.hp = 40
		h.max_hp = 100
	var card: Variant = _find_church("priere_collective")
	_gs.call("select_pending_group_action", card)
	var stock_before: int = int(group.food_stock)
	## Départ solo mdps : conso −3 / tour (formules adaptées au nombre de membres).
	var food_rate: int = int(GroupFoodDisplay.sum_group_nourriture(group))
	var result: Dictionary = _gs.call("resolve_turn") as Dictionary
	var steps: Array = _gs.get("last_turn_resolution_steps")
	var steps_ok: bool = steps.size() >= 2 and str(steps[0]) == "food" and str(steps[1]) == "action"
	var food_ok: bool = int(group.food_stock) == stock_before + food_rate
	var effect_ok: bool = int(group.heroes[0].hp) == 55
	var pending_cleared: bool = not bool(_gs.call("has_pending_group_action"))
	if steps_ok and food_ok and effect_ok and pending_cleared and bool(result.get("food_done", false)):
		_ok("ordre food→action ; nourriture avant effet carte")
	else:
		_fail(
			"ordre food→action (steps=%s stock=%d hp=%d)"
			% [str(steps), group.food_stock, group.heroes[0].hp]
		)


func _check_resolve_without_pending() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	var stock0: int = int(group.food_stock)
	var food_rate: int = int(GroupFoodDisplay.sum_group_nourriture(group))
	var turn0: int = int(_gs.get("turn"))
	var result: Dictionary = _gs.call("resolve_turn") as Dictionary
	var steps: Array = _gs.get("last_turn_resolution_steps")
	if (
		str(steps[0]) == "food"
		and str(steps[1]) == "action"
		and str(result.get("action", "x")) == ""
		and int(group.food_stock) == stock0 + food_rate
		and int(_gs.get("turn")) == turn0 + 1
	):
		_ok("resolve_turn sans verte : nourriture + clôture")
	else:
		_fail("resolve_turn sans verte : nourriture + clôture")


func _check_resolve_with_pending_effects() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.stamina = 30
		h.max_stamina = 100
	_gs.call("select_pending_group_action", _find_church("marche_forcee"))
	_gs.call("resolve_turn")
	## Gardien : +20 endurance, coût 0 % → tous 50.
	var stam_ok := true
	for i in range(group.heroes.size()):
		if int(group.heroes[i].stamina) != 50:
			stam_ok = false
	if stam_ok and str(_gs.get("guardian_id")) == "caillou" and not bool(_gs.call("has_pending_group_action")):
		_ok("resolve_turn Marche forcée : +20 endurance + gardien")
	else:
		_fail("resolve_turn Marche forcée : +20 endurance + gardien")


func _check_end_turn_resolves_pending() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.hp = 40
		h.max_hp = 100
	_gs.call("select_pending_group_action", _find_church("priere_collective"))
	_gs.call("end_turn")
	if (
		int(group.heroes[0].hp) == 55
		and str(_gs.get("guardian_id")) == "fee"
		and not bool(_gs.call("has_pending_group_action"))
	):
		_ok("end_turn résout la verte (n'annule plus)")
	else:
		_fail("end_turn résout la verte (n'annule plus)")


func _check_single_food_consumption() -> void:
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	## Solo mdps : cargo/stock initial 36 ; une résolution → 33 (conso −3).
	var stock0: int = int(group.food_stock)
	var rate0: int = int(GroupFoodDisplay.sum_group_nourriture(group))
	if stock0 != 36 or rate0 != -3:
		_fail("prérequis stock 36 / rate −3 (got stock=%d rate=%d)" % [stock0, rate0])
		return
	_gs.call("select_pending_group_action", _find_church("veillee"))
	_gs.call("resolve_turn")
	if int(group.food_stock) == stock0 + rate0:
		_ok("une seule conso nourriture par appui (36→33)")
	else:
		_fail("une seule conso nourriture par appui (got %d)" % group.food_stock)


func _check_chouette_food_next_turn() -> void:
	## Après Chouette : le tour suivant consomme 1 de plus (33 → 29).
	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	var rate0: int = int(GroupFoodDisplay.sum_group_nourriture(group))
	_gs.call("select_pending_group_action", _find_church("veillee"))
	_gs.call("resolve_turn")
	var after1: int = int(group.food_stock)
	if str(_gs.get("guardian_id")) != "chouette" or after1 != 36 + rate0:
		_fail(
			"Chouette conso : prérequis (gid=%s stock=%d)"
			% [_gs.get("guardian_id"), group.food_stock]
		)
		return
	var carrier: Variant = _gs.call("find_guardian_item_carrier")
	if carrier == null or int(round(float(carrier.stats.get("nourriture", 0)))) >= -3:
		## mdps de départ −3 ; avec Chouette attendu −4.
		_fail(
			"Chouette conso : nourriture porteur (got %s)"
			% [carrier.stats.get("nourriture", "?") if carrier else "null"]
		)
		return
	var rate1: int = int(GroupFoodDisplay.sum_group_nourriture(group))
	_gs.call("resolve_turn")
	if int(group.food_stock) == after1 + rate1:
		_ok("Chouette : 2e tour food_stock 33→29 (−4)")
	else:
		_fail("Chouette : 2e tour food_stock 33→29 (got %d)" % group.food_stock)


func _find_stairway_card(card_id: String) -> Variant:
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null and str(c.id) == card_id:
			return c
	for d in LocationDecks.make_stairway_dilemma_cards():
		if d != null and str(d.id) == card_id:
			return d
	return null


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


func _check_combat_stub() -> void:
	_gs.call("restart_campaign")
	## Mécanique combat via C00020 Escalier (profil squelette → combat_result non vide).
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	var combat_card: Variant = _find_stairway_card("C00020")
	if combat_card == null:
		_fail("stub combat : carte C00020")
		return
	var group: Variant = _gs.call("get_active_group")
	_gs.call("select_pending_group_action", combat_card)
	## Compteur via Array : capture fiable dans le callable GDScript.
	var started_box: Array = [0, {}]
	var cb := func(info: Dictionary) -> void:
		started_box[0] = int(started_box[0]) + 1
		started_box[1] = info
	if not _gs.combat_started.is_connected(cb):
		_gs.combat_started.connect(cb)
	## RM-140 : combat immédiat dans le même resolve_turn (food → action → combat).
	var r1: Dictionary = _gs.call("resolve_turn") as Dictionary
	var sched: Dictionary = _gs.get("scheduled_combat") as Dictionary
	var steps: Array = _gs.get("last_turn_resolution_steps")
	var cr1: Dictionary = r1.get("combat_result", {}) as Dictionary
	var immediate_ok: bool = (
		sched.is_empty()
		and int(started_box[0]) == 1
		and str((started_box[1] as Dictionary).get("card_id", "")) == "C00020"
		and steps.size() >= 3
		and str(steps[0]) == "food"
		and str(steps[1]) == "action"
		and str(steps[2]) == "combat"
		and not cr1.is_empty()
		and _combat_has_enemy_named(cr1, "Skeleton")
	)
	## Tour suivant : pas de relance.
	var r2: Dictionary = _gs.call("resolve_turn") as Dictionary
	var no_relaunch: bool = (
		int(started_box[0]) == 1
		and (r2.get("combat_result") is Dictionary)
		and (r2["combat_result"] as Dictionary).is_empty()
		and (_gs.get("scheduled_combat") as Dictionary).is_empty()
	)
	## Ancienne sauvegarde : scheduled_combat encore honoré (food → combat → action).
	_gs.call("restart_campaign")
	group = _gs.call("get_active_group")
	var turn_n: int = int(_gs.get("turn"))
	_gs.set(
		"scheduled_combat",
		{"card_id": "C00020", "group_id": str(group.id), "scheduled_turn": turn_n}
	)
	started_box[0] = 0
	started_box[1] = {}
	var r_legacy: Dictionary = _gs.call("resolve_turn") as Dictionary
	var steps_legacy: Array = _gs.get("last_turn_resolution_steps")
	var cr_legacy: Dictionary = r_legacy.get("combat_result", {}) as Dictionary
	var legacy_ok: bool = (
		steps_legacy.size() >= 2
		and str(steps_legacy[0]) == "food"
		and str(steps_legacy[1]) == "combat"
		and (_gs.get("scheduled_combat") as Dictionary).is_empty()
		and int(started_box[0]) == 1
		and not cr_legacy.is_empty()
		and _combat_has_enemy_named(cr_legacy, "Skeleton")
	)
	if _gs.combat_started.is_connected(cb):
		_gs.combat_started.disconnect(cb)
	if immediate_ok and no_relaunch and legacy_ok:
		_ok("stub combat : immédiat même tour ; legacy scheduled encore honoré")
	else:
		_fail(
			"stub combat (imm=%s relaunch=%s legacy=%s steps=%s started=%s r1=%s r_legacy=%s)"
			% [immediate_ok, no_relaunch, legacy_ok, str(steps), started_box, r1, r_legacy]
		)


func _check_combat_fee_immediate() -> void:
	## carte combat_gardien_fee en attente → UN resolve_turn → combat_result ; pas de relance.
	const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
	_gs.call("restart_campaign")
	_gs.set("guardian_id", "fee")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	var combat_card: Variant = null
	for c in _gs.call("get_granted_action_cards") as Array:
		if c != null and str(c.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			combat_card = c
			break
	if combat_card == null:
		_fail("combat Fée immédiat : carte absente")
		return
	var group: Variant = _gs.call("get_active_group")
	_gs.call("select_pending_group_action", combat_card)
	var r1: Dictionary = _gs.call("resolve_turn") as Dictionary
	var cr: Dictionary = r1.get("combat_result", {}) as Dictionary
	var ally_ids: Array = []
	var enemy_ids: Array = []
	for snap in cr.get("combatants", []) as Array:
		var sd: Dictionary = snap as Dictionary
		if str(sd.get("team")) == "ally":
			ally_ids.append(str(sd.get("id")))
		elif str(sd.get("team")) == "enemy":
			enemy_ids.append(str(sd.get("id")))
	var steps: Array = _gs.get("last_turn_resolution_steps") as Array
	var ok1: bool = (
		not cr.is_empty()
		and str(cr.get("card_id")) == GuardianCards.COMBAT_CARD_ID_FEE
		and ally_ids.size() == 1
		and str(ally_ids[0]) == "player_group"
		and not ("prince" in ally_ids)
		and not ("doublure" in ally_ids)
		and "enemy_hibou" in enemy_ids
		and "enemy_caillou" in enemy_ids
		and (_gs.get("scheduled_combat") as Dictionary).is_empty()
		and steps.size() >= 3
		and str(steps[0]) == "food"
		and str(steps[1]) == "action"
		and str(steps[2]) == "combat"
	)
	var r2: Dictionary = _gs.call("resolve_turn") as Dictionary
	var ok2: bool = (
		(r2.get("combat_result") is Dictionary)
		and (r2["combat_result"] as Dictionary).is_empty()
	)
	## Sans combat : étapes food + action seulement.
	_gs.call("restart_campaign")
	_gs.call("resolve_turn")
	var steps_plain: Array = _gs.get("last_turn_resolution_steps") as Array
	var plain_ok: bool = (
		steps_plain.size() == 2
		and str(steps_plain[0]) == "food"
		and str(steps_plain[1]) == "action"
	)
	if ok1 and ok2 and plain_ok:
		_ok("combat Fée : immédiat Hibou+Caillou ; pas de relance ; steps sans combat inchangés")
	else:
		_fail("combat Fée immédiat (ok1=%s ok2=%s plain=%s cr=%s)" % [ok1, ok2, plain_ok, cr.get("card_id")])


func _check_combat_hp_persists() -> void:
	## PV perdus en combat restent sur les Hero + save/load ; legacy sans hero_hp ; recompute.
	const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
	_gs.call("restart_campaign")
	_gs.set("guardian_id", "fee")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	var combat_card: Variant = null
	for c in _gs.call("get_granted_action_cards") as Array:
		if c != null and str(c.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			combat_card = c
			break
	if combat_card == null:
		_fail("PV persistants : carte Ombre du ciel absente")
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	_gs.set("combat_rng", rng)
	var group: Variant = _gs.call("get_active_group")
	_gs.call("select_pending_group_action", combat_card)
	var r1: Dictionary = _gs.call("resolve_turn") as Dictionary
	var cr: Dictionary = r1.get("combat_result", {}) as Dictionary
	if cr.is_empty():
		_fail("PV persistants : combat_result vide")
		_gs.set("combat_rng", null)
		return

	var snap_hp: Dictionary = {}
	for snap_v in cr.get("combatants", []) as Array:
		var sd: Dictionary = snap_v as Dictionary
		if str(sd.get("team")) == "ally":
			snap_hp[str(sd.get("id"))] = int(sd.get("hp", 0))

	## Combat du groupe ; au départ le groupe = le prêtre vampire seul.
	var match_ok: bool = (
		snap_hp.size() == 1
		and snap_hp.has("player_group")
		and not snap_hp.has("prince")
		and not snap_hp.has("doublure")
	)
	var any_hurt := false
	var hps_after: Array = []
	for h in group.heroes:
		var hid: String = str(h.id)
		hps_after.append(int(h.hp))
		if snap_hp.has(hid):
			if int(h.hp) != int(snap_hp[hid]):
				match_ok = false
			if int(h.hp) < int(h.max_hp):
				any_hurt = true
		elif int(h.hp) != int(h.max_hp):
			## Hors combat : PV inchangés (pleins au départ de campagne).
			match_ok = false
	if match_ok and any_hurt:
		_ok("après combat Ombre : hero.hp = snapshot combatants (au moins un blessé)")
	else:
		_fail(
			"après combat Ombre (match=%s hurt=%s hps=%s snap=%s)"
			% [match_ok, any_hurt, str(hps_after), str(snap_hp)]
		)

	## (b) save → load conserve les PV
	_gs.call("save_campaign")
	var loaded: bool = bool(_gs.call("load_campaign"))
	group = _gs.call("get_active_group")
	var load_ok: bool = loaded and group != null and group.heroes.size() == hps_after.size()
	for i in range(hps_after.size()):
		if i >= group.heroes.size() or int(group.heroes[i].hp) != int(hps_after[i]):
			load_ok = false
	if load_ok:
		_ok("save/load conserve hero_hp")
	else:
		_fail("save/load conserve hero_hp (want=%s)" % str(hps_after))

	## (c) sauvegarde sans hero_hp → charge sans erreur (PV pleins recrees)
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	if file == null:
		_fail("écriture legacy sans hero_hp")
		_gs.set("combat_rng", null)
		return
	file.store_string(JSON.stringify({"version": 1, "step": 0, "docks_theme": 0}))
	file = null
	var legacy_loaded: bool = bool(_gs.call("load_campaign"))
	group = _gs.call("get_active_group")
	var legacy_ok: bool = legacy_loaded and group != null and not group.heroes.is_empty()
	for h2 in group.heroes:
		if int(h2.hp) != int(h2.max_hp):
			legacy_ok = false
	if legacy_ok:
		_ok("legacy sans hero_hp : load sans erreur, PV pleins")
	else:
		_fail("legacy sans hero_hp")

	## (d) héros blessé + recompute_stats → pas remis au max
	group = _gs.call("get_active_group")
	var hero0: Variant = group.heroes[0]
	var max_before: int = int(hero0.max_hp)
	hero0.hp = maxi(1, max_before / 2)
	var wounded: int = int(hero0.hp)
	hero0.recompute_stats()
	if int(hero0.hp) == wounded and int(hero0.hp) < int(hero0.max_hp):
		_ok("recompute_stats : héros blessé garde ses PV")
	else:
		_fail(
			"recompute_stats blessé (hp=%s max=%s want=%s)"
			% [hero0.hp, hero0.max_hp, wounded]
		)

	_gs.set("combat_rng", null)


func _check_deplacement_and_stats() -> void:
	## DEPLACEMENT via Tour suivant : lieu suivant (C00021 Fuite).
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	var dep: Variant = _find_stairway_card("C00021")
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.stamina = 40
		h.max_stamina = 100
	_gs.call("select_pending_group_action", dep)
	var step_before: int = int(_gs.get("current_step"))
	var want_next: int = int(_gs.call("next_step_in_order", step_before))
	var r_dep: Dictionary = _gs.call("resolve_turn") as Dictionary
	## Coût voyage −10 % de max 100 → 30 chacun.
	var dep_stam_ok := true
	for h_dep in group.heroes:
		if int(h_dep.stamina) != 30:
			dep_stam_ok = false
	if (
		int(_gs.get("current_step")) == want_next
		and bool(r_dep.get("location_advanced", false))
		and dep_stam_ok
	):
		_ok("DEPLACEMENT via Tour suivant : lieu suivant + coût voyage")
	else:
		_fail("DEPLACEMENT via Tour suivant : lieu suivant + coût voyage")

	## STATS via Tour suivant : C00025, lieu inchangé
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var stats_card: Variant = null
	for c in LocationDecks.build_hand(_gs.Step.WATER_CHAMBER):
		if c != null and str(c.id) == "C00025":
			stats_card = c
			break
	group = _gs.call("get_active_group")
	_gs.call("select_pending_group_action", stats_card)
	step_before = int(_gs.get("current_step"))
	var r_stats: Dictionary = _gs.call("resolve_turn") as Dictionary
	if (
		int(_gs.get("current_step")) == step_before
		and not bool(r_stats.get("location_advanced", false))
		and bool(_gs.call("was_card_used", "C00025"))
	):
		_ok("STATS via Tour suivant : effet, lieu inchangé")
	else:
		_fail("STATS via Tour suivant : effet, lieu inchangé")


func _ensure_main() -> Control:
	if _main != null and is_instance_valid(_main):
		return _main
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate() as Control
	root.add_child(_main)
	return _main


func _find_location(main: Control) -> Control:
	var host: Control = main.get_node_or_null("%StepHost") as Control
	if host == null or host.get_child_count() == 0:
		return null
	return host.get_child(0) as Control


func _find_hand(loc: Control) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_church(card_id: String) -> Variant:
	for c in ChurchDeck.build_example_hand():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _choose_pending(card_id: String) -> bool:
	var card: Variant = _find_church(card_id)
	if card == null:
		## Cherche dans le deck du lieu courant, puis legacy Escalier.
		for c in LocationDecks.build_hand(_gs.get("current_step")):
			if c != null and str(c.id) == card_id:
				card = c
				break
	if card == null:
		card = _find_stairway_card(card_id)
	if card == null:
		return false
	var sel: Dictionary = _gs.call("select_pending_group_action", card) as Dictionary
	return bool(sel.get("ok", false))


func _check_launch_and_next_turn() -> void:
	_gs.call("restart_campaign")
	var main: Control = _ensure_main()
	for _i in range(8):
		await process_frame

	## resolve_turn : nourriture + carte + lieu ; DEPLACEMENT = étape suivante (STEP_ORDER).
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	for _i in range(6):
		await process_frame
	var group: Variant = _gs.call("get_active_group")
	for h in group.heroes:
		h.stamina = 40
		h.max_stamina = 100
	var stock0: int = int(group.food_stock)
	var food_rate: int = int(GroupFoodDisplay.sum_group_nourriture(group))
	var step0: int = int(_gs.get("current_step"))
	var want_next: int = int(_gs.call("next_step_in_order", step0))
	if not _choose_pending("C00021"):
		_fail("resolve_turn DEPLACEMENT : sélection")
		return
	_gs.call("resolve_turn")
	for _i in range(8):
		await process_frame
	var step1: int = int(_gs.get("current_step"))
	var stock1: int = int(group.food_stock)
	## Coût voyage −10 % de max 100 → 30 chacun.
	var launch_stam_ok := true
	for h_launch in group.heroes:
		if int(h_launch.stamina) != 30:
			launch_stam_ok = false
	if step1 == want_next and stock1 == stock0 + food_rate and launch_stam_ok:
		_ok("resolve_turn DEPLACEMENT : lieu suivant (pas double), nourriture une fois")
	else:
		_fail(
			"resolve_turn DEPLACEMENT (step %d→%d want %d stock %d→%d stam0=%d)"
			% [step0, step1, want_next, stock0, stock1, group.heroes[0].stamina]
		)

	## Tour suivant : nourriture + carte (STATS, lieu inchangé)
	_gs.call("restart_campaign")
	for _i in range(6):
		await process_frame
	main = _ensure_main()
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	for _i in range(6):
		await process_frame
	group = _gs.call("get_active_group")
	stock0 = int(group.food_stock)
	step0 = int(_gs.get("current_step"))
	_choose_pending("C00025")
	var next_btn: Button = main.get_node_or_null("%NextTurnButton") as Button
	if next_btn == null:
		_fail("Tour suivant : bouton")
		return
	next_btn.pressed.emit()
	for _i in range(6):
		await process_frame
	if (
		int(_gs.get("current_step")) == step0
		and int(group.food_stock) == stock0 - 3
		and bool(_gs.call("was_card_used", "C00025"))
	):
		_ok("Tour suivant : nourriture + carte STATS, lieu inchangé")
	else:
		_fail("Tour suivant : nourriture + carte STATS, lieu inchangé")

	## Next Turn avec carte Combat Fée → overlay ouvert.
	const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
	_gs.call("restart_campaign")
	for _i in range(6):
		await process_frame
	main = _ensure_main()
	_gs.set("guardian_id", "fee")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	var fee_card: Variant = null
	for c in _gs.call("get_granted_action_cards") as Array:
		if c != null and str(c.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			fee_card = c
			break
	if fee_card == null:
		_fail("Next Turn combat : carte Fée absente")
		return
	_gs.call("select_pending_group_action", fee_card)
	step0 = int(_gs.get("current_step"))
	next_btn = main.get_node_or_null("%NextTurnButton") as Button
	if next_btn == null:
		_fail("Next Turn combat : bouton")
		return
	next_btn.pressed.emit()
	for _i in range(6):
		await process_frame
	var overlay_nt: Control = main.get("_combat_overlay") as Control
	if overlay_nt != null and is_instance_valid(overlay_nt) and int(_gs.get("current_step")) == step0:
		_ok("Next Turn Combat : overlay ouvert, lieu inchangé")
	else:
		_fail("Next Turn Combat : overlay (ov=%s step=%s)" % [overlay_nt != null, _gs.get("current_step")])
	if overlay_nt != null and is_instance_valid(overlay_nt):
		overlay_nt.queue_free()
	for _i in range(4):
		await process_frame

	## resolve_turn avec carte Combat Fée → overlay + lieu inchangé (pas d'advance).
	_gs.call("restart_campaign")
	for _i in range(6):
		await process_frame
	main = _ensure_main()
	_gs.set("guardian_id", "fee")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	fee_card = null
	for c2 in _gs.call("get_granted_action_cards") as Array:
		if c2 != null and str(c2.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			fee_card = c2
			break
	_gs.call("set_step", _gs.Step.STAIRWAY)
	for _i in range(6):
		await process_frame
	_gs.call("select_pending_group_action", fee_card)
	step0 = int(_gs.get("current_step"))
	var next_combat: Button = main.get_node_or_null("%NextTurnButton") as Button
	if next_combat != null:
		next_combat.pressed.emit()
	else:
		_gs.call("resolve_turn")
	for _i in range(8):
		await process_frame
	var overlay_ln: Control = main.get("_combat_overlay") as Control
	if (
		overlay_ln != null
		and is_instance_valid(overlay_ln)
		and int(_gs.get("current_step")) == step0
	):
		_ok("Next Turn Combat (via resolve) : overlay ouvert, lieu inchangé")
	else:
		_fail(
			"Next Turn Combat (via resolve) : overlay (ov=%s step %s→%s)"
			% [overlay_ln != null, step0, _gs.get("current_step")]
		)
	if overlay_ln != null and is_instance_valid(overlay_ln):
		overlay_ln.queue_free()
	for _i in range(4):
		await process_frame


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _check_guardian_unique_and_advisor() -> void:
	_gs.call("restart_campaign")
	var main: Control = _ensure_main()
	for _i in range(8):
		await process_frame

	var advisor: Control = main.get_node_or_null("GuardianAdvisor") as Control
	if advisor == null:
		advisor = main.find_child("GuardianAdvisor", true, false) as Control
	if advisor == null:
		_fail("GuardianAdvisor présent")
		return
	if not advisor.visible and str(_gs.get("guardian_id")) == "":
		_ok("GuardianAdvisor masqué avant choix")
	else:
		_fail("GuardianAdvisor masqué avant choix")

	## Avant choix : 3 cartes en main
	var hand_ids: Array = []
	for c in ChurchDeck.build_example_hand():
		if c != null and bool(_gs.call("is_guardian_card", c)):
			hand_ids.append(str(c.id))
			if bool(_gs.call("is_card_held_out_of_hand", c)):
				_fail("gardien en main avant choix (%s)" % c.id)
				return
	if hand_ids.size() == 3:
		_ok("3 cartes gardiennes en main avant choix")
	else:
		_fail("3 cartes gardiennes en main avant choix")

	## Résoudre une carte gardienne
	var group: Variant = _gs.call("get_active_group")
	_gs.call("select_pending_group_action", _find_church("veillee"))
	_gs.call("resolve_turn")
	for _i in range(4):
		await process_frame
	if str(_gs.get("guardian_id")) != "chouette":
		_fail("guardian_id chouette après résolution")
		return
	if advisor.visible:
		_ok("GuardianAdvisor visible après choix")
	else:
		_fail("GuardianAdvisor visible après choix")

	var name_lbl: Label = advisor.find_child("GuardianName", true, false) as Label
	var panel: PanelContainer = advisor.find_child("GuardianPanel", true, false) as PanelContainer
	var hover: Control = advisor.find_child("GuardianHoverPopup", true, false) as Control
	var portrait: TextureRect = advisor.find_child("GuardianPortrait", true, false) as TextureRect
	var image_only: bool = (
		name_lbl == null
		and panel == null
		and hover == null
		and portrait != null
		and portrait.texture != null
		and portrait.mouse_filter == Control.MOUSE_FILTER_IGNORE
	)
	if image_only:
		_ok("Advisor Chouette : image seule (sans cadre/nom/hover)")
	else:
		_fail("Advisor Chouette : image seule (sans cadre/nom/hover)")

	## Portrait agrandi (≥ 160) en bas-gauche, sans chevauchement HUD
	for _i in range(4):
		await process_frame
	var vp: Vector2 = Vector2(WINDOW_SIZE)
	var adv_rect: Rect2 = advisor.get_global_rect()
	var min_side: float = mini(adv_rect.size.x, adv_rect.size.y)
	var size_ok: bool = min_side >= 160.0
	var in_bl: bool = (
		adv_rect.position.x < vp.x * 0.35
		and adv_rect.end.y > vp.y * 0.55
		and adv_rect.position.y > vp.y * 0.45
	)
	var group_controls: Control = main.get_node_or_null("%GroupControls") as Control
	var portrait_row: Control = main.get_node_or_null("%PortraitRow") as Control
	var turn_col: Control = main.get_node_or_null("RootMargin/RootVBox/BottomHBox/TurnColumn") as Control
	var dialogue: Control = main.get_node_or_null("%DialogueBubble") as Control
	var group_col: Control = main.get_node_or_null("%GroupColumn") as Control
	var overlap := false
	for node in [group_controls, portrait_row, turn_col]:
		if node != null and node.visible and _rects_overlap(adv_rect, node.get_global_rect()):
			overlap = true
	if dialogue != null and dialogue.visible and _rects_overlap(adv_rect, dialogue.get_global_rect()):
		overlap = true
	## GroupColumn : chevauchement possible à taille min — ne fait pas échouer seul.
	if group_col != null and group_col.visible:
		_rects_overlap(adv_rect, group_col.get_global_rect())
	if in_bl and size_ok and not overlap:
		_ok("Advisor bas-gauche agrandi sans chevauchement")
	else:
		_fail(
			"Advisor bas-gauche agrandi sans chevauchement (rect=%s size_ok=%s overlap=%s)"
			% [adv_rect, size_ok, overlap]
		)

	## Plus rejouables
	var all_locked := true
	for c2 in ChurchDeck.build_example_hand():
		if c2 == null or not bool(_gs.call("is_guardian_card", c2)):
			continue
		if not bool(_gs.call("is_card_held_out_of_hand", c2)):
			all_locked = false
		var gate: Dictionary = _gs.call("can_activate_card", c2) as Dictionary
		var sel: Dictionary = _gs.call("select_pending_group_action", c2) as Dictionary
		if bool(gate.get("ok", true)) or str(gate.get("reason", "")) != "Guardian already chosen":
			all_locked = false
		if bool(sel.get("ok", true)) or str(sel.get("reason", "")) != "Guardian already chosen":
			all_locked = false
	if all_locked:
		_ok("gardien unique : 3 cartes hors main / refusées")
	else:
		_fail("gardien unique : 3 cartes hors main / refusées")

	## Persiste lieu + tour
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	for _i in range(4):
		await process_frame
	_gs.call("resolve_turn")
	for _i in range(4):
		await process_frame
	if advisor.visible and str(_gs.get("guardian_id")) == "chouette":
		_ok("Advisor visible après lieu + tour")
	else:
		_fail("Advisor visible après lieu + tour")

	## Save/load
	_gs.call("save_campaign")
	_gs.call("load_campaign")
	for _i in range(4):
		await process_frame
	if advisor.has_method("refresh_from_state"):
		advisor.call("refresh_from_state")
	await process_frame
	if advisor.visible and str(_gs.get("guardian_id")) == "chouette":
		_ok("Advisor visible après save/load")
	else:
		_fail("Advisor visible après save/load")

	## show_advice / clear_advice ; aucun texte par défaut
	var bubble: Control = advisor.find_child("GuardianAdviceBubble", true, false) as Control
	if bubble != null and not bubble.visible:
		_ok("aucune bulle conseil par défaut")
	else:
		_fail("aucune bulle conseil par défaut")
	if advisor.has_method("show_advice"):
		advisor.call("show_advice", "x")
	if bubble != null and bubble.visible:
		_ok("show_advice affiche la bulle")
	else:
		_fail("show_advice affiche la bulle")
	if advisor.has_method("clear_advice"):
		advisor.call("clear_advice")
	if bubble != null and not bubble.visible:
		_ok("clear_advice masque la bulle")
	else:
		_fail("clear_advice masque la bulle")

	## Les 3 gardiens : portrait seul (texture correcte)
	var cases: Array = [
		{"id": "priere_collective", "gid": "fee"},
		{"id": "marche_forcee", "gid": "caillou"},
		{"id": "veillee", "gid": "chouette"},
	]
	var portraits_ok := true
	for case in cases:
		_gs.call("restart_campaign")
		for _i in range(4):
			await process_frame
		_gs.call("select_pending_group_action", _find_church(str(case["id"])))
		_gs.call("resolve_turn")
		for _i in range(4):
			await process_frame
		if advisor.has_method("refresh_from_state"):
			advisor.call("refresh_from_state")
		await process_frame
		portrait = advisor.find_child("GuardianPortrait", true, false) as TextureRect
		if (
			str(_gs.get("guardian_id")) != str(case["gid"])
			or portrait == null
			or portrait.texture == null
			or not advisor.visible
			or advisor.find_child("GuardianName", true, false) != null
			or advisor.find_child("GuardianPanel", true, false) != null
		):
			portraits_ok = false
	if portraits_ok:
		_ok("Advisor : portrait seul pour les 3 gardiens")
	else:
		_fail("Advisor : portrait seul pour les 3 gardiens")

	## Restart → masqué + cartes de nouveau dispo
	_gs.call("restart_campaign")
	for _i in range(4):
		await process_frame
	if advisor.has_method("refresh_from_state"):
		advisor.call("refresh_from_state")
	await process_frame
	var available_again := true
	for c3 in ChurchDeck.build_example_hand():
		if c3 == null or not bool(_gs.call("is_guardian_card", c3)):
			continue
		if bool(_gs.call("is_card_held_out_of_hand", c3)):
			available_again = false
		var gate2: Dictionary = _gs.call("can_activate_card", c3) as Dictionary
		if not bool(gate2.get("ok", false)):
			available_again = false
	if not advisor.visible and str(_gs.get("guardian_id")) == "" and available_again:
		_ok("restart : Advisor masqué, gardiens rejouables")
	else:
		_fail("restart : Advisor masqué, gardiens rejouables")
