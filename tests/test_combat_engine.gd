extends SceneTree

## Tests unitaires Combatant + CombatEngine (RM-136 / RM-137).
## Déterministe ; n'écrit jamais dans user://save.json.

const CombatantScript := preload("res://scripts/combat/combatant.gd")
const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const EnemyProfilesScript := preload("res://scripts/combat/enemy_profiles.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")

const TEST_SAVE := "user://test_combat_engine_save.json"
const REAL_SAVE := "user://save.json"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node_or_null("/root/GameState")
	if _gs != null:
		_saved_path = str(_gs.get("save_path"))
		_gs.set("save_path", TEST_SAVE)
		if FileAccess.file_exists(TEST_SAVE):
			DirAccess.remove_absolute(TEST_SAVE)

	_check_flee_thresholds()
	_check_class_aliases()
	_check_effective_aggro()
	_check_pick_target_from_roll()
	_check_pick_target_single_no_rng()
	_check_pick_target_edge_cases()
	_check_pick_target_frequencies()
	_check_initiative_order()
	_check_initiative_recalc_across_rounds()
	_check_run_combat_one_strike_per_round()
	_check_stunned_skip_and_no_flee()
	_check_max_rounds_cap()
	_check_early_end()
	_check_flee_during_combat()
	_check_no_target_safe()
	_check_damage_inject()
	_check_dodge_percent_and_resolve()
	_check_base_damage_stat()
	_check_armor_and_shield()
	_check_assassin_ignores_shield()
	_check_flee_via_real_damage()
	_check_strike_journal_fields()
	_check_enemy_profiles()
	_check_journal_structure()
	_check_initial_combatants_and_aggro_journal()
	_check_from_hero()
	_check_ombre_du_ciel_integration()
	_check_fee_enemy_profile()
	_check_disarmed_effect_caillou()
	_check_static_effect()

	_cleanup_save()
	_finish()


func _cleanup_save() -> void:
	if _gs != null and _saved_path != "":
		_gs.set("save_path", _saved_path)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)


func _finish() -> void:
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


func _c(
	p_id: String,
	p_team: String,
	p_classe: String,
	p_hp: int,
	p_max_hp: int,
	p_init: float = 10.0,
	p_aggro: float = 100.0
) -> Combatant:
	return CombatantScript.create(p_id, p_id, p_team, p_classe, p_hp, p_max_hp, p_init, p_aggro)


## --- Seuils de fuite -------------------------------------------------------

func _check_flee_thresholds() -> void:
	## Pourcentages
	if CombatantScript.flee_threshold_percent("tank") == 20:
		_ok("flee_threshold_percent tank = 20")
	else:
		_fail("flee_threshold_percent tank = 20")
	if CombatantScript.flee_threshold_percent("mdps") == 30:
		_ok("flee_threshold_percent mdps/Fighter = 30")
	else:
		_fail("flee_threshold_percent mdps/Fighter = 30")
	for cl in ["assassin", "rdps", "magicien", "support", "inconnue"]:
		if CombatantScript.flee_threshold_percent(cl) == 40:
			_ok("flee_threshold_percent %s = 40" % cl)
		else:
			_fail("flee_threshold_percent %s = 40" % cl)

	## Bornes max_hp 100
	var tank100: Combatant = _c("t", CombatantScript.TEAM_ALLY, "tank", 20, 100)
	if not tank100.is_below_flee_threshold() and tank100.can_flee() == false:
		_ok("tank hp20/100 : pas sous seuil")
	else:
		_fail("tank hp20/100 : pas sous seuil")
	tank100.hp = 19
	if tank100.is_below_flee_threshold() and tank100.can_flee():
		_ok("tank hp19/100 : sous seuil, can_flee")
	else:
		_fail("tank hp19/100 : sous seuil, can_flee")

	var fighter: Combatant = _c("f", CombatantScript.TEAM_ALLY, "mdps", 30, 100)
	if not fighter.is_below_flee_threshold():
		_ok("mdps hp30/100 : pas sous seuil")
	else:
		_fail("mdps hp30/100 : pas sous seuil")
	fighter.hp = 29
	if fighter.is_below_flee_threshold() and fighter.can_flee():
		_ok("mdps hp29/100 : sous seuil, can_flee")
	else:
		_fail("mdps hp29/100 : sous seuil, can_flee")

	var other: Combatant = _c("a", CombatantScript.TEAM_ALLY, "assassin", 40, 100)
	if not other.is_below_flee_threshold():
		_ok("assassin hp40/100 : pas sous seuil")
	else:
		_fail("assassin hp40/100 : pas sous seuil")
	other.hp = 39
	if other.is_below_flee_threshold() and other.can_flee():
		_ok("assassin hp39/100 : sous seuil, can_flee")
	else:
		_fail("assassin hp39/100 : sous seuil, can_flee")

	## max_hp 50 tank : 10 ne fuit pas, 9 fuit
	var t50: Combatant = _c("t50", CombatantScript.TEAM_ALLY, "tank", 10, 50)
	if not t50.is_below_flee_threshold():
		_ok("tank hp10/50 : pas sous seuil")
	else:
		_fail("tank hp10/50 : pas sous seuil")
	t50.hp = 9
	if t50.is_below_flee_threshold() and t50.can_flee():
		_ok("tank hp9/50 : sous seuil, can_flee")
	else:
		_fail("tank hp9/50 : sous seuil, can_flee")

	## Étourdissement bloque la fuite
	t50.stunned = true
	if not t50.can_flee():
		_ok("étourdi → can_flee false")
	else:
		_fail("étourdi → can_flee false")


func _check_class_aliases() -> void:
	if CombatantScript.normalize_class("Fighter") == "mdps":
		_ok("alias Fighter → mdps")
	else:
		_fail("alias Fighter → mdps")
	if CombatantScript.normalize_class(" Mage ") == "magicien":
		_ok("alias Mage → magicien")
	else:
		_fail("alias Mage → magicien")
	if CombatantScript.normalize_class("R DPS") == "rdps" and CombatantScript.normalize_class("r_dps") == "rdps":
		_ok("alias R DPS / r_dps → rdps")
	else:
		_fail("alias R DPS / r_dps → rdps")
	if CombatantScript.flee_threshold_percent("fighter") == 30:
		_ok("flee_threshold alias fighter = 30")
	else:
		_fail("flee_threshold alias fighter = 30")


## --- Aggro effective -------------------------------------------------------

func _check_effective_aggro() -> void:
	var assassin: Combatant = _c("as", CombatantScript.TEAM_ALLY, "assassin", 100, 100, 10, 50)
	var tank: Combatant = _c("tk", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 100)
	var mage: Combatant = _c("mg", CombatantScript.TEAM_ENEMY, "magicien", 100, 100, 10, 100)
	var rdps: Combatant = _c("rd", CombatantScript.TEAM_ENEMY, "rdps", 100, 100, 10, 100)
	var support: Combatant = _c("su", CombatantScript.TEAM_ENEMY, "support", 100, 100, 10, 100)
	var mdps: Combatant = _c("md", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 10, 100)
	var ass2: Combatant = _c("as2", CombatantScript.TEAM_ENEMY, "assassin", 100, 100, 10, 100)

	if _approx(CombatEngineScript.effective_aggro(assassin, tank), 20.0):
		_ok("assassin vs tank aggro 100 → 20")
	else:
		_fail("assassin vs tank aggro 100 → 20 (got %s)" % CombatEngineScript.effective_aggro(assassin, tank))
	if _approx(CombatEngineScript.effective_aggro(assassin, mage), 500.0):
		_ok("assassin vs magicien ×5 → 500")
	else:
		_fail("assassin vs magicien ×5")
	if _approx(CombatEngineScript.effective_aggro(assassin, rdps), 500.0):
		_ok("assassin vs rdps ×5 → 500")
	else:
		_fail("assassin vs rdps ×5")
	if _approx(CombatEngineScript.effective_aggro(assassin, support), 500.0):
		_ok("assassin vs support ×5 → 500")
	else:
		_fail("assassin vs support ×5")
	if _approx(CombatEngineScript.effective_aggro(assassin, mdps), 100.0):
		_ok("assassin vs mdps inchangé")
	else:
		_fail("assassin vs mdps inchangé")
	if _approx(CombatEngineScript.effective_aggro(assassin, ass2), 100.0):
		_ok("assassin vs assassin inchangé")
	else:
		_fail("assassin vs assassin inchangé")

	var rdps_atk: Combatant = _c("rda", CombatantScript.TEAM_ALLY, "rdps", 100, 100, 10, 50)
	var tgt: Combatant = _c("tgt", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 100)
	if _approx(CombatEngineScript.effective_aggro(rdps_atk, tgt), 100.0):
		_ok("rdps vs non-étourdi inchangé")
	else:
		_fail("rdps vs non-étourdi inchangé")
	tgt.stunned = true
	if _approx(CombatEngineScript.effective_aggro(rdps_atk, tgt), 500.0):
		_ok("rdps vs étourdi ×5 → 500")
	else:
		_fail("rdps vs étourdi ×5")

	## Autres attaquants sans modificateur
	for cl in ["tank", "mdps", "magicien", "support"]:
		var atk: Combatant = _c("atk_" + cl, CombatantScript.TEAM_ALLY, cl, 100, 100, 10, 50)
		var t: Combatant = _c("t_" + cl, CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 100)
		t.stunned = true
		if _approx(CombatEngineScript.effective_aggro(atk, t), 100.0):
			_ok("%s sans modificateur (même stunned)" % cl)
		else:
			_fail("%s sans modificateur" % cl)

	## Aggro négative → 0
	var neg: Combatant = _c("neg", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, -50)
	var atk2: Combatant = _c("atk2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 10, 50)
	if _approx(CombatEngineScript.effective_aggro(atk2, neg), 0.0):
		_ok("aggro négative → 0")
	else:
		_fail("aggro négative → 0")


## --- Ciblage ---------------------------------------------------------------

func _check_pick_target_from_roll() -> void:
	var atk: Combatant = _c("atk", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 10, 50)
	var c1: Combatant = _c("c1", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 10)
	var c2: Combatant = _c("c2", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 30)
	var c3: Combatant = _c("c3", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 60)
	var cands: Array = [c1, c2, c3]
	## total = 100 ; bornes : [0,10) → c1, [10,40) → c2, [40,100) → c3
	var cases: Array = [
		{"roll": 0.0, "want": "c1"},
		{"roll": 9.99, "want": "c1"},
		{"roll": 10.0, "want": "c2"},
		{"roll": 39.99, "want": "c2"},
		{"roll": 40.0, "want": "c3"},
		{"roll": 99.99, "want": "c3"},
	]
	var all_ok := true
	for case in cases:
		var picked: Combatant = CombatEngineScript.pick_target_from_roll(atk, cands, float(case["roll"]))
		if picked == null or picked.id != str(case["want"]):
			all_ok = false
			_fail(
				"pick_target_from_roll roll=%s → %s (got %s)"
				% [case["roll"], case["want"], picked.id if picked else "null"]
			)
	if all_ok:
		_ok("pick_target_from_roll bornes 10/30/60")


func _check_pick_target_single_no_rng() -> void:
	var atk: Combatant = _c("atk", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	var only: Combatant = _c("only", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	var combatants: Array = [atk, only]
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var state_before: int = rng.state
	var picked: Combatant = CombatEngineScript.pick_target(atk, combatants, rng)
	var state_after: int = rng.state
	if picked != null and picked.id == "only" and state_before == state_after:
		_ok("un seul candidat → sans consommer RNG")
	else:
		_fail("un seul candidat → sans consommer RNG")


func _check_pick_target_edge_cases() -> void:
	var atk: Combatant = _c("atk", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	## Aucun candidat
	if CombatEngineScript.pick_target_from_roll(atk, [], 0.0) == null:
		_ok("candidats vides → null")
	else:
		_fail("candidats vides → null")
	if CombatEngineScript.pick_target(atk, [atk], RandomNumberGenerator.new()) == null:
		_ok("pick_target sans adversaire → null")
	else:
		_fail("pick_target sans adversaire → null")

	## Toutes aggro 0 → pas de crash, renvoie un candidat
	var z1: Combatant = _c("z1", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 0)
	var z2: Combatant = _c("z2", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 0)
	var zeroed: Combatant = CombatEngineScript.pick_target_from_roll(atk, [z1, z2], 0.5)
	if zeroed != null:
		_ok("toutes aggro 0 → candidat renvoyé")
	else:
		_fail("toutes aggro 0 → candidat renvoyé")

	## Morts et fuis jamais candidats ; étourdis ciblables
	var dead: Combatant = _c("dead", CombatantScript.TEAM_ENEMY, "tank", 0, 100, 10, 100)
	var fled: Combatant = _c("fled", CombatantScript.TEAM_ENEMY, "tank", 50, 100, 10, 100)
	fled.fled = true
	var stunned: Combatant = _c("stun", CombatantScript.TEAM_ENEMY, "tank", 80, 100, 10, 100)
	stunned.stunned = true
	var cands: Array = CombatEngineScript.target_candidates(atk, [atk, dead, fled, stunned])
	if cands.size() == 1 and (cands[0] as Combatant).id == "stun":
		_ok("morts/fuis exclus ; étourdis ciblables")
	else:
		_fail("morts/fuis exclus ; étourdis ciblables (got %s)" % cands.size())


func _check_pick_target_frequencies() -> void:
	var assassin: Combatant = _c("as", CombatantScript.TEAM_ALLY, "assassin", 100, 100)
	var tank: Combatant = _c("tk", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 100)
	var mage: Combatant = _c("mg", CombatantScript.TEAM_ENEMY, "magicien", 100, 100, 10, 100)
	var combatants: Array = [assassin, tank, mage]
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var n: int = 2000
	var mage_hits: int = 0
	for i in range(n):
		var picked: Combatant = CombatEngineScript.pick_target(assassin, combatants, rng)
		if picked != null and picked.id == "mg":
			mage_hits += 1
	## Assassin : tank 100/5=20, mage 100*5=500 → total 520 → mage ≈ 500/520 ≈ 96.15 %
	var ratio: float = float(mage_hits) / float(n)
	if ratio > 0.90 and ratio < 0.99:
		_ok("fréquence assassin vs tank/mage ~96%% mage (got %.1f%%)" % (ratio * 100.0))
	else:
		_fail("fréquence assassin vs tank/mage ~96%% mage (got %.1f%%)" % (ratio * 100.0))

	## Aggro plus haute = plus probable (mdps sans modif)
	var atk: Combatant = _c("atk", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	var low: Combatant = _c("low", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 10)
	var high: Combatant = _c("high", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10, 90)
	rng.seed = 7
	var high_hits: int = 0
	for i in range(n):
		var p: Combatant = CombatEngineScript.pick_target(atk, [atk, low, high], rng)
		if p != null and p.id == "high":
			high_hits += 1
	if high_hits > n / 2:
		_ok("aggro plus haute = plus probable")
	else:
		_fail("aggro plus haute = plus probable (high=%d/%d)" % [high_hits, n])


## --- Initiative ------------------------------------------------------------

func _check_initiative_order() -> void:
	var a: Combatant = _c("a", CombatantScript.TEAM_ALLY, "tank", 100, 100, 5.0)
	var b: Combatant = _c("b", CombatantScript.TEAM_ALLY, "tank", 100, 100, 20.0)
	var c: Combatant = _c("c", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 20.0)
	var d: Combatant = _c("d", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 10.0)
	var dead: Combatant = _c("dead", CombatantScript.TEAM_ENEMY, "tank", 0, 100, 99.0)
	var fled: Combatant = _c("fled", CombatantScript.TEAM_ALLY, "tank", 50, 100, 99.0)
	fled.fled = true
	var order: Array = CombatEngineScript.initiative_order([a, b, c, d, dead, fled], 1)
	var ids: Array = []
	for x in order:
		ids.append((x as Combatant).id)
	## b (20) avant c (20) car ordre d'entrée ; puis d (10), a (5)
	if ids == ["b", "c", "d", "a"]:
		_ok("initiative_order décroissant + égalité stable ; morts/fuis exclus")
	else:
		_fail("initiative_order (got %s)" % str(ids))


func _check_initiative_recalc_across_rounds() -> void:
	var a: Combatant = _c("a", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 10.0, 50)
	var e: Combatant = _c("e", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 5.0, 50)
	var provider := func(combatant: Combatant, round_number: int) -> float:
		if combatant.id == "a":
			return 10.0 if round_number == 1 else 1.0
		return 5.0 if round_number == 1 else 20.0
	var result: Dictionary = CombatEngineScript.run_combat(
		[a, e],
		RandomNumberGenerator.new(),
		{"initiative_provider": provider, "max_rounds": 2}
	)
	var rounds: Array = result["rounds"] as Array
	if rounds.size() >= 2:
		var o1: Array = (rounds[0] as Dictionary)["order"] as Array
		var o2: Array = (rounds[1] as Dictionary)["order"] as Array
		if o1 == ["a", "e"] and o2 == ["e", "a"]:
			_ok("initiative recalculée entre rounds (ordre différent)")
		else:
			_fail("initiative recalculée (o1=%s o2=%s)" % [str(o1), str(o2)])
	else:
		_fail("initiative recalculée (pas assez de rounds)")


## --- run_combat ------------------------------------------------------------

func _weak_damage(attacker: Combatant, _target: Combatant, _rng: RandomNumberGenerator) -> int:
	## 1 dégât : personne ne meurt sur 6 rounds avec 100 hp
	return 1


func _check_run_combat_one_strike_per_round() -> void:
	var a1: Combatant = _c("a1", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var a2: Combatant = _c("a2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 15, 50)
	var e1: Combatant = _c("e1", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 10, 50)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var result: Dictionary = CombatEngineScript.run_combat(
		[a1, a2, e1],
		rng,
		{"damage_fn": _weak_damage, "max_rounds": 3}
	)
	var ok := true
	for round_entry in result["rounds"] as Array:
		var rd: Dictionary = round_entry as Dictionary
		var strikes: Dictionary = {}
		for act in rd["actions"] as Array:
			var ad: Dictionary = act as Dictionary
			if str(ad["kind"]) == "strike":
				var actor: String = str(ad["actor"])
				strikes[actor] = int(strikes.get(actor, 0)) + 1
		for actor_id in ["a1", "a2", "e1"]:
			if int(strikes.get(actor_id, 0)) != 1:
				ok = false
				_fail("round %s : %s strikes=%s (want 1)" % [rd["round"], actor_id, strikes.get(actor_id, 0)])
	if ok:
		_ok("1 strike par combattant actif et par round")


func _check_stunned_skip_and_no_flee() -> void:
	var ally: Combatant = _c("ally", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var enemy: Combatant = _c("enemy", CombatantScript.TEAM_ENEMY, "tank", 15, 100, 10, 50)
	enemy.stunned = true
	## enemy sous seuil tank (15 < 20) mais étourdi → ne fuit pas, stunned_skip
	var result: Dictionary = CombatEngineScript.run_combat(
		[ally, enemy],
		RandomNumberGenerator.new(),
		{
			"damage_fn": func(_a, _t, _r): return 0,
			"max_rounds": 1,
		}
	)
	var actions: Array = ((result["rounds"] as Array)[0] as Dictionary)["actions"] as Array
	var kinds: Array = []
	for act in actions:
		kinds.append((act as Dictionary)["kind"])
	var has_skip := "stunned_skip" in kinds
	var has_flee := "flee" in kinds
	var enemy_strikes := 0
	for act in actions:
		var ad: Dictionary = act as Dictionary
		if str(ad["actor"]) == "enemy" and str(ad["kind"]) == "strike":
			enemy_strikes += 1
	if has_skip and not has_flee and enemy_strikes == 0 and not enemy.fled:
		_ok("étourdi : stunned_skip, pas de fuite, pas de strike")
	else:
		_fail("étourdi : stunned_skip / no flee (kinds=%s fled=%s)" % [str(kinds), enemy.fled])


func _check_max_rounds_cap() -> void:
	var a: Combatant = _c("a", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 10, 50)
	var e: Combatant = _c("e", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 10, 50)
	## damage_fn 0 pour forcer 6 rounds (sinon force=0 suffit aussi).
	var result: Dictionary = CombatEngineScript.run_combat(
		[a, e],
		RandomNumberGenerator.new(),
		{"max_rounds": 99, "damage_fn": func(_a, _t, _r): return 0}
	)
	if int(result["rounds_played"]) == 6 and str(result["end_reason"]) == "max_rounds":
		_ok("max_rounds borné à 6 même si options=99")
	else:
		_fail(
			"max_rounds borné (played=%s reason=%s)"
			% [result["rounds_played"], result["end_reason"]]
		)


func _check_early_end() -> void:
	## allies_won : dégâts élevés tuent l'ennemi round 1
	var a: Combatant = _c("a", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var e: Combatant = _c("e", CombatantScript.TEAM_ENEMY, "mdps", 10, 100, 5, 50)
	var result: Dictionary = CombatEngineScript.run_combat(
		[a, e],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return 50}
	)
	if str(result["end_reason"]) == "allies_won" and int(result["rounds_played"]) <= 2:
		_ok("fin anticipée allies_won")
	else:
		_fail("fin anticipée allies_won (got %s / %s)" % [result["end_reason"], result["rounds_played"]])

	## enemies_won
	var a2: Combatant = _c("a2", CombatantScript.TEAM_ALLY, "mdps", 10, 100, 5, 50)
	var e2: Combatant = _c("e2", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 20, 50)
	var result2: Dictionary = CombatEngineScript.run_combat(
		[a2, e2],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return 50}
	)
	if str(result2["end_reason"]) == "enemies_won":
		_ok("fin anticipée enemies_won")
	else:
		_fail("fin anticipée enemies_won (got %s)" % result2["end_reason"])


func _check_flee_during_combat() -> void:
	## Ally frappe enemy tank (hp 25) pour 10 → hp 15 < 20 → fuite immédiate.
	## Aggro enemy ≫ filler pour forcer le ciblage déterministe.
	var ally: Combatant = _c("ally", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var enemy: Combatant = _c("enemy", CombatantScript.TEAM_ENEMY, "tank", 25, 100, 10, 10000)
	var filler: Combatant = _c("filler", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 5, 1)
	var result: Dictionary = CombatEngineScript.run_combat(
		[ally, enemy, filler],
		RandomNumberGenerator.new(),
		{
			"damage_fn": func(attacker, target, _r):
				if str(attacker.id) == "ally" and str(target.id) == "enemy":
					return 10
				return 0,
			"max_rounds": 3,
		}
	)
	if not enemy.fled:
		_fail("fuite après dégâts sous seuil (enemy.fled)")
		return
	if "enemy" not in (result["fled"] as Array):
		_fail("enemy listé dans fled global")
		return
	## Round 1 : fuite ; rounds suivants : hors ordre et plus ciblé
	var rounds: Array = result["rounds"] as Array
	if rounds.is_empty():
		_fail("fuite : journal rounds vide")
		return
	var r1: Dictionary = rounds[0] as Dictionary
	var has_flee := false
	for act in r1["actions"] as Array:
		var ad: Dictionary = act as Dictionary
		if str(ad["kind"]) == "flee" and str(ad["actor"]) == "enemy":
			has_flee = true
			break
	if not has_flee:
		_fail("fuite absente des actions du round 1")
		return
	var ok_absent := true
	var targeted_after := false
	for i in range(1, rounds.size()):
		var rd: Dictionary = rounds[i] as Dictionary
		if "enemy" in (rd["order"] as Array):
			ok_absent = false
		for act2 in rd["actions"] as Array:
			var ad2: Dictionary = act2 as Dictionary
			if str(ad2.get("target", "")) == "enemy":
				targeted_after = true
	if ok_absent and not targeted_after and rounds.size() >= 2:
		_ok("fuite : quitte combat, hors ordres suivants, plus ciblé")
	elif ok_absent and not targeted_after and rounds.size() == 1:
		## Combat fini dès le round 1 (peu probable ici) : fuite quand même OK
		_ok("fuite : quitte combat (1 round)")
	else:
		_fail("fuite post-seuil (absent=%s targeted=%s rounds=%s)" % [ok_absent, targeted_after, rounds.size()])

	## Blocage fuite si étourdi (déjà couvert, re-vérif dedicated)
	var stunned: Combatant = _c("st", CombatantScript.TEAM_ENEMY, "tank", 10, 100, 10, 50)
	stunned.stunned = true
	var ally2: Combatant = _c("ally2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	CombatEngineScript.run_combat(
		[ally2, stunned],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return 0, "max_rounds": 1}
	)
	if not stunned.fled:
		_ok("blocage fuite si étourdi pendant run_combat")
	else:
		_fail("blocage fuite si étourdi pendant run_combat")


func _check_no_target_safe() -> void:
	var alone: Combatant = _c("alone", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 10, 50)
	## Un seul camp : fin avant round (no_one_left côté ennemis → allies_won) ou no_target
	var result: Dictionary = CombatEngineScript.run_combat([alone], RandomNumberGenerator.new())
	## Pas de crash ; end_reason allies_won (plus d'ennemis) et rounds_played 0
	if str(result["end_reason"]) == "allies_won" and int(result["rounds_played"]) == 0:
		_ok("camp ennemi vide → allies_won sans crash")
	else:
		## Si un round s'ouvre quand même avec no_target, aussi acceptable si pas de crash
		var safe := str(result["end_reason"]) in ["allies_won", "max_rounds", "no_one_left"]
		if safe:
			_ok("camp vide sans crash (reason=%s played=%s)" % [result["end_reason"], result["rounds_played"]])
		else:
			_fail("camp vide (reason=%s)" % result["end_reason"])


func _check_damage_inject() -> void:
	## damage_fn injecté
	var called: Array = []
	var a2: Combatant = _c("a2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var e2: Combatant = _c("e2", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 10, 50)
	var inj := func(attacker: Combatant, target: Combatant, rng: RandomNumberGenerator) -> int:
		called.append({"a": attacker.id, "t": target.id, "has_rng": rng != null})
		return 7
	CombatEngineScript.run_combat([a2, e2], RandomNumberGenerator.new(), {"damage_fn": inj, "max_rounds": 1})
	if called.size() >= 1 and str(called[0]["a"]) != "" and called[0]["has_rng"] and e2.hp == 93:
		_ok("damage_fn injecté appelé avec (attacker, target, rng) et appliqué")
	else:
		_fail("damage_fn injecté (calls=%s e2.hp=%s)" % [called.size(), e2.hp])

	## Négatifs clampés à 0
	var a3: Combatant = _c("a3", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var e3: Combatant = _c("e3", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 10, 50)
	CombatEngineScript.run_combat(
		[a3, e3],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return -5, "max_rounds": 1}
	)
	if e3.hp == 100 and a3.hp == 100:
		_ok("dégâts négatifs clampés à 0")
	else:
		_fail("dégâts négatifs clampés (hp e=%s a=%s)" % [e3.hp, a3.hp])


func _check_dodge_percent_and_resolve() -> void:
	var atk: Combatant = _c("atk", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	var tgt: Combatant = _c("tgt", CombatantScript.TEAM_ENEMY, "mdps", 100, 100)
	atk.set_combat_stats(10, 0, 10, 0, 0)
	tgt.set_combat_stats(0, 0, 40, 0, 5)
	if _approx(CombatEngineScript.dodge_percent(atk, tgt), 30.0):
		_ok("dodge_percent 40−10 = 30")
	else:
		_fail("dodge_percent 40−10")
	atk.dexterite = 40
	tgt.dexterite = 10
	if _approx(CombatEngineScript.dodge_percent(atk, tgt), 0.0):
		_ok("dodge_percent 10−40 = 0")
	else:
		_fail("dodge_percent 10−40")
	atk.dexterite = 0
	tgt.dexterite = 200
	if _approx(CombatEngineScript.dodge_percent(atk, tgt), 100.0):
		_ok("dodge_percent borné à 100")
	else:
		_fail("dodge_percent borné")

	## Esquive forcée 100 % → 0 dégât, bouclier non consommé
	atk.set_combat_stats(20, 0, 0, 0, 0)
	tgt.set_combat_stats(0, 0, 100, 0, 5)
	tgt.shield_used_this_round = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var hit: Dictionary = CombatEngineScript.resolve_hit(atk, tgt, rng)
	if (
		int(hit["damage"]) == 0
		and bool(hit["dodged"])
		and not bool(hit["shield_used"])
		and not tgt.shield_used_this_round
	):
		_ok("esquive 100 % → 0 dégât, bouclier non consommé")
	else:
		_fail("esquive 100 % (hit=%s used=%s)" % [hit, tgt.shield_used_this_round])

	## dodge 0 → RNG non consommé
	atk.dexterite = 50
	tgt.dexterite = 10
	tgt.bouclier = 0
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 7
	var state_before: int = rng2.state
	var hit2: Dictionary = CombatEngineScript.resolve_hit(atk, tgt, rng2)
	if int(hit2.get("dodge_pct", -1)) == 0 and hit2.get("dodge_roll") == null and rng2.state == state_before:
		_ok("dodge 0 → RNG non consommé")
	else:
		_fail("dodge 0 RNG (pct=%s roll=%s state_eq=%s)" % [
			hit2.get("dodge_pct"), hit2.get("dodge_roll"), rng2.state == state_before
		])


func _check_base_damage_stat() -> void:
	var ok := true
	for cl in ["tank", "mdps", "rdps", "assassin", "support"]:
		var a: Combatant = _c("a", CombatantScript.TEAM_ALLY, cl, 100, 100)
		a.set_combat_stats(17, 99, 0, 0, 0)
		if not _approx(CombatEngineScript.base_damage(a), 17.0):
			ok = false
			_fail("base_damage Force pour %s" % cl)
	var mage: Combatant = _c("m", CombatantScript.TEAM_ALLY, "magicien", 100, 100)
	mage.set_combat_stats(17, 99, 0, 0, 0)
	if not _approx(CombatEngineScript.base_damage(mage), 99.0):
		ok = false
		_fail("base_damage Magie pour magicien")
	var mage_alias: Combatant = _c("m2", CombatantScript.TEAM_ALLY, "mage", 100, 100)
	mage_alias.set_combat_stats(1, 55, 0, 0, 0)
	if not _approx(CombatEngineScript.base_damage(mage_alias), 55.0):
		ok = false
		_fail("base_damage Magie pour alias mage")
	if ok:
		_ok("base_damage : Force (autres) / Magie (magicien)")


func _check_armor_and_shield() -> void:
	var atk: Combatant = _c("atk", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	var tgt: Combatant = _c("tgt", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	atk.set_combat_stats(20, 0, 0, 0, 0)
	tgt.set_combat_stats(0, 0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1

	## Armure 0 → plein
	var h0: Dictionary = CombatEngineScript.resolve_hit(atk, tgt, rng)
	if int(h0["damage"]) != 20:
		_fail("armure 0 → 20 (got %s)" % h0["damage"])
		return
	## Armure 50 → moitié
	tgt.armure = 50
	tgt.shield_used_this_round = false
	var h50: Dictionary = CombatEngineScript.resolve_hit(atk, tgt, rng)
	if int(h50["damage"]) != 10:
		_fail("armure 50 → 10 (got %s)" % h50["damage"])
		return
	## Armure 100 → 0
	tgt.armure = 100
	tgt.shield_used_this_round = false
	var h100: Dictionary = CombatEngineScript.resolve_hit(atk, tgt, rng)
	if int(h100["damage"]) != 0:
		_fail("armure 100 → 0 (got %s)" % h100["damage"])
		return
	## >100 borné
	tgt.armure = 150
	if not _approx(CombatEngineScript.armor_percent(tgt), 100.0):
		_fail("armure >100 bornée")
		return
	## négatif → 0 %
	tgt.armure = -20
	if not _approx(CombatEngineScript.armor_percent(tgt), 0.0):
		_fail("armure négative → 0 %")
		return
	_ok("armure % : 0 / 50 / 100 / bornes")

	## Bouclier flat 1× / round via run_combat
	var ally: Combatant = _c("ally", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var enemy: Combatant = _c("enemy", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 5, 50)
	ally.set_combat_stats(20, 0, 0, 0, 0)
	enemy.set_combat_stats(0, 0, 0, 0, 5)
	## Ally frappe seul (enemy force 0) ; 2 rounds
	var r_shield: Dictionary = CombatEngineScript.run_combat(
		[ally, enemy],
		RandomNumberGenerator.new(),
		{"max_rounds": 2}
	)
	var rounds: Array = r_shield["rounds"] as Array
	if rounds.size() < 2:
		_fail("bouclier : besoin 2 rounds (got %s)" % rounds.size())
		return
	var dmg_r1 := -1
	var dmg_r2 := -1
	var shield_r1 := false
	var shield_r2 := false
	for act in (rounds[0] as Dictionary)["actions"] as Array:
		var ad: Dictionary = act as Dictionary
		if str(ad["kind"]) == "strike" and str(ad["actor"]) == "ally":
			dmg_r1 = int(ad["damage"])
			shield_r1 = bool(ad.get("shield_used", false))
	for act2 in (rounds[1] as Dictionary)["actions"] as Array:
		var ad2: Dictionary = act2 as Dictionary
		if str(ad2["kind"]) == "strike" and str(ad2["actor"]) == "ally":
			dmg_r2 = int(ad2["damage"])
			shield_r2 = bool(ad2.get("shield_used", false))
	## Round 1 : 20−5=15 ; round 2 : reset → encore 15
	if dmg_r1 == 15 and shield_r1 and dmg_r2 == 15 and shield_r2:
		_ok("bouclier flat 1×/round + reset round suivant")
	else:
		_fail("bouclier round (d1=%s s1=%s d2=%s s2=%s)" % [dmg_r1, shield_r1, dmg_r2, shield_r2])

	## 2e frappe même round (via resolve_hit manuel) : plus de réduction
	var t2: Combatant = _c("t2", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	var a2: Combatant = _c("a2", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	a2.set_combat_stats(20, 0, 0, 0, 0)
	t2.set_combat_stats(0, 0, 0, 0, 5)
	var rng_s := RandomNumberGenerator.new()
	rng_s.seed = 3
	var first: Dictionary = CombatEngineScript.resolve_hit(a2, t2, rng_s)
	var second: Dictionary = CombatEngineScript.resolve_hit(a2, t2, rng_s)
	if int(first["damage"]) == 15 and bool(first["shield_used"]) and int(second["damage"]) == 20 and not bool(second["shield_used"]):
		_ok("2e attaque même round : bouclier déjà consommé")
	else:
		_fail("2e attaque même round (1=%s 2=%s)" % [first, second])

	## Bouclier > dégâts → 0
	var t3: Combatant = _c("t3", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	var a3: Combatant = _c("a3", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	a3.set_combat_stats(3, 0, 0, 0, 0)
	t3.set_combat_stats(0, 0, 0, 0, 10)
	var h_abs: Dictionary = CombatEngineScript.resolve_hit(a3, t3, rng_s)
	if int(h_abs["damage"]) == 0 and bool(h_abs["shield_used"]):
		_ok("bouclier > dégâts → 0, consommé")
	else:
		_fail("bouclier absorbant (got %s)" % h_abs)

	## Ordre armure puis bouclier : force 20, armure 50 → 10, bouclier 5 → 5
	var t4: Combatant = _c("t4", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	var a4: Combatant = _c("a4", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	a4.set_combat_stats(20, 0, 0, 0, 0)
	t4.set_combat_stats(0, 0, 0, 50, 5)
	var h_ord: Dictionary = CombatEngineScript.resolve_hit(a4, t4, rng_s)
	if int(h_ord["damage"]) == 5 and _approx(float(h_ord["after_armor"]), 10.0):
		_ok("ordre armure puis bouclier → 5")
	else:
		_fail("ordre armure/bouclier (got %s)" % h_ord)

	## Arrondi final : 20 × 0.33 = 6.6 → 7, puis bouclier 0
	var t5: Combatant = _c("t5", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	var a5: Combatant = _c("a5", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	a5.set_combat_stats(20, 0, 0, 0, 0)
	t5.set_combat_stats(0, 0, 0, 67, 0) ## 20 × 0.33 = 6.6 → round 7
	var h_rnd: Dictionary = CombatEngineScript.resolve_hit(a5, t5, rng_s)
	if int(h_rnd["damage"]) == 7:
		_ok("arrondi final au plus proche")
	else:
		_fail("arrondi final (got %s after=%s)" % [h_rnd["damage"], h_rnd.get("after_armor")])


func _check_assassin_ignores_shield() -> void:
	var assassin: Combatant = _c("ass", CombatantScript.TEAM_ALLY, "assassin", 100, 100)
	var tank: Combatant = _c("tank", CombatantScript.TEAM_ENEMY, "tank", 100, 100)
	var mdps: Combatant = _c("mdps", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	assassin.set_combat_stats(20, 0, 0, 0, 0)
	mdps.set_combat_stats(20, 0, 0, 0, 0)
	tank.set_combat_stats(0, 0, 0, 0, 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var h_ass: Dictionary = CombatEngineScript.resolve_hit(assassin, tank, rng)
	if (
		int(h_ass["damage"]) == 20
		and bool(h_ass["shield_ignored_by_assassin"])
		and not bool(h_ass["shield_used"])
		and not tank.shield_used_this_round
	):
		_ok("assassin ignore bouclier et ne le consomme pas")
	else:
		_fail("assassin ignore (got %s used=%s)" % [h_ass, tank.shield_used_this_round])
	var h_mdps: Dictionary = CombatEngineScript.resolve_hit(mdps, tank, rng)
	if int(h_mdps["damage"]) == 15 and bool(h_mdps["shield_used"]):
		_ok("attaque non-assassin après assassin encore réduite")
	else:
		_fail("non-assassin après (got %s)" % h_mdps)


func _check_flee_via_real_damage() -> void:
	## Tank 25 hp, seuil 20 % → fuit sous 5. Ally force 20 sans armure/bouclier → 20 dégâts → hp 5, fuit.
	## max_hp 100, seuil 20 → fuit si hp < 20. hp 25 − 20 = 5 → fuit.
	var ally: Combatant = _c("ally", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var enemy: Combatant = _c("enemy", CombatantScript.TEAM_ENEMY, "tank", 25, 100, 10, 10000)
	ally.set_combat_stats(20, 0, 0, 0, 0)
	enemy.set_combat_stats(0, 0, 0, 0, 0)
	var result: Dictionary = CombatEngineScript.run_combat(
		[ally, enemy],
		RandomNumberGenerator.new(),
		{"max_rounds": 2}
	)
	if enemy.fled and "enemy" in (result["fled"] as Array):
		_ok("fuite après dégâts via vrai calcul (sans damage_fn)")
	else:
		_fail("fuite via vrai calcul (fled=%s hp=%s)" % [enemy.fled, enemy.hp])


func _check_strike_journal_fields() -> void:
	var ally: Combatant = _c("ally", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var enemy: Combatant = _c("enemy", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 5, 50)
	ally.set_combat_stats(20, 0, 0, 0, 0)
	enemy.set_combat_stats(0, 0, 0, 0, 5)
	var result: Dictionary = CombatEngineScript.run_combat(
		[ally, enemy],
		RandomNumberGenerator.new(),
		{"max_rounds": 1}
	)
	var strike: Dictionary = {}
	for act in ((result["rounds"] as Array)[0] as Dictionary)["actions"] as Array:
		var ad: Dictionary = act as Dictionary
		if str(ad["kind"]) == "strike" and str(ad["actor"]) == "ally":
			strike = ad
			break
	var keys_ok := true
	for k in [
		"hp_before", "hp_after", "dodged", "shield_used", "shield_ignored_by_assassin",
		"dodge_pct", "base_damage", "armor_pct", "damage_stat", "damage",
		"aggro_segments", "aggro_roll_ratio", "target_stunned", "target_fled",
	]:
		if not strike.has(k):
			keys_ok = false
			_fail("strike journal manque %s" % k)
	if (
		keys_ok
		and int(strike["hp_before"]) == 100
		and int(strike["hp_after"]) == 85
		and int(strike["damage"]) == 15
		and int(strike["hp_after"]) == int(strike["target_hp_after"])
		and not bool(strike["dodged"])
		and bool(strike["shield_used"])
		and not bool(strike["shield_ignored_by_assassin"])
		and str(strike["damage_stat"]) == "force"
	):
		_ok("journal strike : hp_before/after / dodged / shield / damage")
	else:
		_fail("journal strike valeurs (got %s)" % strike)


func _check_enemy_profiles() -> void:
	var hibou: Combatant = EnemyProfilesScript.make_combatant("hibou")
	var caillou: Combatant = EnemyProfilesScript.make_combatant("caillou")
	var hibou_ok: bool = (
		hibou != null
		and hibou.display_name == "Owl"
		and hibou.classe == "assassin"
		and hibou.max_hp == 60
		and hibou.hp == 60
		and hibou.team == CombatantScript.TEAM_ENEMY
		and _approx(hibou.force, 10.0)
		and _approx(hibou.dexterite, 40.0)
		and _approx(hibou.magie, 10.0)
		and _approx(hibou.armure, 0.0)
		and _approx(hibou.bouclier, 0.0)
		and _approx(hibou.initiative, 60.0)
		and _approx(hibou.aggro, 60.0)
	)
	var caillou_ok: bool = (
		caillou != null
		and caillou.display_name == "Magic Stone"
		and caillou.classe == "tank"
		and caillou.max_hp == 90
		and _approx(caillou.force, 0.0)
		and _approx(caillou.dexterite, 0.0)
		and _approx(caillou.armure, 0.0)
		and _approx(caillou.bouclier, 0.0)
		and _approx(caillou.initiative, 30.0)
		and _approx(caillou.aggro, 450.0)
	)
	var pair: Array = EnemyProfilesScript.ombre_du_ciel_enemies()
	var pair_ok: bool = (
		pair.size() == 2
		and str((pair[0] as Combatant).id) == "enemy_hibou"
		and str((pair[1] as Combatant).id) == "enemy_caillou"
	)
	if hibou_ok and caillou_ok and pair_ok:
		_ok("EnemyProfiles Hibou/Caillou + initiative/aggro dérivées")
	else:
		_fail(
			"EnemyProfiles (hibou_init=%s aggro=%s caillou_init=%s aggro=%s pair=%s)"
			% [
				hibou.initiative if hibou else -1,
				hibou.aggro if hibou else -1,
				caillou.initiative if caillou else -1,
				caillou.aggro if caillou else -1,
				pair.size(),
			]
		)


func _check_journal_structure() -> void:
	var a: Combatant = _c("a", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 10, 50)
	var e: Combatant = _c("e", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 10, 50)
	var result: Dictionary = CombatEngineScript.run_combat(
		[a, e],
		RandomNumberGenerator.new(),
		{"max_rounds": 2, "damage_fn": func(_a, _t, _r): return 0}
	)
	var required_top: Array = [
		"rounds_played", "end_reason", "rounds", "fled", "dead", "survivors", "combatants",
		"initial_combatants",
	]
	var ok := true
	for k in required_top:
		if not result.has(k):
			ok = false
			_fail("journal manque clé %s" % k)
	var survivors: Dictionary = result["survivors"] as Dictionary
	if not survivors.has("ally") or not survivors.has("enemy"):
		ok = false
		_fail("survivors.ally/enemy")
	var snaps: Array = result["combatants"] as Array
	if snaps.size() != 2:
		ok = false
		_fail("combatants snapshot size")
	else:
		for snap in snaps:
			var sd: Dictionary = snap as Dictionary
			for k2 in ["id", "name", "team", "classe", "hp", "max_hp", "fled", "alive"]:
				if not sd.has(k2):
					ok = false
					_fail("combatant snap manque %s" % k2)
	var rounds: Array = result["rounds"] as Array
	if rounds.is_empty():
		ok = false
		_fail("rounds non vide")
	else:
		var rd: Dictionary = rounds[0] as Dictionary
		for k in ["round", "order", "initiative", "actions", "fled"]:
			if not rd.has(k):
				ok = false
				_fail("round manque %s" % k)
		var actions: Array = rd["actions"] as Array
		if actions.is_empty():
			ok = false
			_fail("actions non vide")
		else:
			var act: Dictionary = actions[0] as Dictionary
			for k in ["actor", "kind", "target", "damage", "target_hp_after", "candidates_total_aggro", "roll", "reason"]:
				if not act.has(k):
					ok = false
					_fail("action manque %s" % k)
			if str(act["kind"]) == "strike":
				for k3 in [
					"hp_before", "hp_after", "dodged", "shield_used",
					"shield_ignored_by_assassin", "dodge_pct", "base_damage", "armor_pct", "damage_stat",
					"aggro_segments", "aggro_roll_ratio", "target_stunned", "target_fled",
				]:
					if not act.has(k3):
						ok = false
						_fail("strike injecté manque %s" % k3)
	if ok:
		_ok("structure journal complète")


func _check_initial_combatants_and_aggro_journal() -> void:
	## initial_combatants : clés + valeurs avant toute frappe.
	var ally: Combatant = _c("ally", CombatantScript.TEAM_ALLY, "assassin", 80, 100, 40, 50)
	var tank: Combatant = _c("tank", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 5, 100)
	var mage: Combatant = _c("mage", CombatantScript.TEAM_ENEMY, "magicien", 100, 100, 1, 100)
	ally.portrait_path = "res://assets/portraits/doublure.png"
	tank.portrait_path = "res://assets/cards/logo_assistant_caillou.png"
	mage.stunned = true
	ally.set_combat_stats(10, 0, 0, 0, 0)
	tank.set_combat_stats(0, 0, 0, 0, 0)
	mage.set_combat_stats(0, 0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var result: Dictionary = CombatEngineScript.run_combat(
		[ally, tank, mage],
		rng,
		{"max_rounds": 1, "damage_fn": func(_a, _t, _r): return 0}
	)
	var initial: Array = result.get("initial_combatants", []) as Array
	var init_keys: Array = [
		"id", "name", "team", "hero_class", "classe", "hp", "max_hp",
		"shield", "aggro", "portrait_path", "stunned",
	]
	var init_ok := initial.size() == 3
	if not init_ok:
		_fail("initial_combatants size (got %s)" % initial.size())
	else:
		for snap in initial:
			var sd: Dictionary = snap as Dictionary
			for k in init_keys:
				if not sd.has(k):
					init_ok = false
					_fail("initial_combatants manque %s" % k)
		var by_id: Dictionary = {}
		for snap2 in initial:
			by_id[str((snap2 as Dictionary)["id"])] = snap2
		var a0: Dictionary = by_id.get("ally", {}) as Dictionary
		var t0: Dictionary = by_id.get("tank", {}) as Dictionary
		var m0: Dictionary = by_id.get("mage", {}) as Dictionary
		if (
			int(a0.get("hp", -1)) != 80
			or int(a0.get("max_hp", -1)) != 100
			or str(a0.get("hero_class", "")) != "assassin"
			or str(a0.get("classe", "")) != "assassin"
			or str(a0.get("portrait_path", "")) != "res://assets/portraits/doublure.png"
			or not bool(m0.get("stunned", false))
			or bool(t0.get("stunned", true))
			or not _approx(float(t0.get("aggro", -1.0)), 100.0)
			or not _approx(float(t0.get("shield", -1.0)), 0.0)
		):
			init_ok = false
			_fail("initial_combatants valeurs avant combat (got %s)" % initial)
	if init_ok:
		_ok("initial_combatants : clés + valeurs avant combat")

	## aggro_segments : poids = effective_aggro, ratios cumulés ; assassin vs tank/mage.
	var strike: Dictionary = {}
	for act in ((result["rounds"] as Array)[0] as Dictionary)["actions"] as Array:
		var ad: Dictionary = act as Dictionary
		if str(ad.get("kind")) == "strike" and str(ad.get("actor")) == "ally":
			strike = ad
			break
	var segs: Array = strike.get("aggro_segments", []) as Array
	## Assassin : tank weight = 100/5 = 20 ; mage (stunned, non-rdps) weight = 100*5 = 500.
	var w_tank: float = CombatEngineScript.effective_aggro(ally, tank)
	var w_mage: float = CombatEngineScript.effective_aggro(ally, mage)
	var want_total: float = w_tank + w_mage
	var segs_ok := segs.size() == 2
	if segs_ok:
		var s0: Dictionary = segs[0] as Dictionary
		var s1: Dictionary = segs[1] as Dictionary
		## Ordre = target_candidates (tank puis mage dans le tableau combatants).
		if str(s0.get("id")) != "tank" or str(s1.get("id")) != "mage":
			segs_ok = false
			_fail("aggro_segments ordre (got %s / %s)" % [s0.get("id"), s1.get("id")])
		elif not _approx(float(s0.get("weight", -1.0)), w_tank) or not _approx(float(s1.get("weight", -1.0)), w_mage):
			segs_ok = false
			_fail("aggro_segments poids (got %s/%s want %s/%s)" % [
				s0.get("weight"), s1.get("weight"), w_tank, w_mage
			])
		else:
			var r0s: float = float(s0.get("start_ratio", -1.0))
			var r0e: float = float(s0.get("end_ratio", -1.0))
			var r1s: float = float(s1.get("start_ratio", -1.0))
			var r1e: float = float(s1.get("end_ratio", -1.0))
			if (
				not _approx(r0s, 0.0)
				or not _approx(r0e, w_tank / want_total)
				or not _approx(r1s, w_tank / want_total)
				or not _approx(r1e, 1.0)
			):
				segs_ok = false
				_fail("aggro_segments ratios cumulés")
	else:
		_fail("aggro_segments size (got %s)" % segs.size())
	if segs_ok:
		_ok("aggro_segments poids effective_aggro + ratios cumulés (assassin)")

	## aggro_roll_ratio dans le segment cible (tirage pondéré).
	var ratio: float = float(strike.get("aggro_roll_ratio", -1.0))
	var target_id: String = str(strike.get("target", ""))
	var target_seg: Dictionary = {}
	for seg in segs:
		if str((seg as Dictionary).get("id")) == target_id:
			target_seg = seg as Dictionary
			break
	var roll_ok := not target_seg.is_empty()
	if roll_ok:
		var rs: float = float(target_seg["start_ratio"])
		var re: float = float(target_seg["end_ratio"])
		var in_seg: bool = ratio >= rs - 1e-9 and (ratio < re or (re >= 1.0 - 1e-9 and ratio <= re + 1e-9))
		if not in_seg:
			roll_ok = false
			_fail("aggro_roll_ratio hors segment (ratio=%s seg=[%s,%s) cible=%s)" % [ratio, rs, re, target_id])
		## Vérifie cohérence roll/total si roll présent.
		if strike.get("roll") != null and float(strike.get("candidates_total_aggro", 0.0)) > 0.0:
			var expect_r: float = float(strike["roll"]) / float(strike["candidates_total_aggro"])
			if not _approx(ratio, expect_r, 1e-5):
				roll_ok = false
				_fail("aggro_roll_ratio != roll/total (got %s want %s)" % [ratio, expect_r])
	if roll_ok:
		_ok("aggro_roll_ratio dans le segment cible (tirage)")

	## Candidat unique → milieu du segment [0,1] = 0.5.
	var a2: Combatant = _c("a2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var e2: Combatant = _c("e2", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 1, 50)
	a2.set_combat_stats(1, 0, 0, 0, 0)
	e2.set_combat_stats(0, 0, 0, 0, 0)
	var r_single: Dictionary = CombatEngineScript.run_combat(
		[a2, e2],
		RandomNumberGenerator.new(),
		{"max_rounds": 1, "damage_fn": func(_a, _t, _r): return 0}
	)
	var strike_s: Dictionary = {}
	for act_s in ((r_single["rounds"] as Array)[0] as Dictionary)["actions"] as Array:
		var ads: Dictionary = act_s as Dictionary
		if str(ads.get("kind")) == "strike" and str(ads.get("actor")) == "a2":
			strike_s = ads
			break
	if _approx(float(strike_s.get("aggro_roll_ratio", -1.0)), 0.5) and strike_s.get("roll") == null:
		_ok("aggro_roll_ratio candidat unique = milieu (0.5)")
	else:
		_fail("aggro_roll_ratio unique (got %s roll=%s)" % [
			strike_s.get("aggro_roll_ratio"), strike_s.get("roll")
		])

	## Aggro 0 → segments égaux ; ratio = milieu du segment choisi.
	var a3: Combatant = _c("a3", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var e3a: Combatant = _c("e3a", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 1, 0)
	var e3b: Combatant = _c("e3b", CombatantScript.TEAM_ENEMY, "mdps", 100, 100, 1, 0)
	a3.set_combat_stats(1, 0, 0, 0, 0)
	e3a.set_combat_stats(0, 0, 0, 0, 0)
	e3b.set_combat_stats(0, 0, 0, 0, 0)
	var rng0 := RandomNumberGenerator.new()
	rng0.seed = 7
	var r0: Dictionary = CombatEngineScript.run_combat(
		[a3, e3a, e3b],
		rng0,
		{"max_rounds": 1, "damage_fn": func(_a, _t, _r): return 0}
	)
	var strike0: Dictionary = {}
	for act0 in ((r0["rounds"] as Array)[0] as Dictionary)["actions"] as Array:
		var ad0: Dictionary = act0 as Dictionary
		if str(ad0.get("kind")) == "strike" and str(ad0.get("actor")) == "a3":
			strike0 = ad0
			break
	var segs0: Array = strike0.get("aggro_segments", []) as Array
	var zero_ok := segs0.size() == 2
	if zero_ok:
		var z0: Dictionary = segs0[0] as Dictionary
		var z1: Dictionary = segs0[1] as Dictionary
		if (
			not _approx(float(z0.get("weight", -1.0)), 0.0)
			or not _approx(float(z1.get("weight", -1.0)), 0.0)
			or not _approx(float(z0.get("start_ratio", -1.0)), 0.0)
			or not _approx(float(z0.get("end_ratio", -1.0)), 0.5)
			or not _approx(float(z1.get("start_ratio", -1.0)), 0.5)
			or not _approx(float(z1.get("end_ratio", -1.0)), 1.0)
		):
			zero_ok = false
			_fail("aggro 0 segments égaux (got %s)" % segs0)
		else:
			var tid0: String = str(strike0.get("target", ""))
			var mid: float = 0.25 if tid0 == "e3a" else 0.75
			if not _approx(float(strike0.get("aggro_roll_ratio", -1.0)), mid):
				zero_ok = false
				_fail("aggro_roll_ratio aggro0 milieu (got %s want %s cible=%s)" % [
					strike0.get("aggro_roll_ratio"), mid, tid0
				])
	else:
		_fail("aggro 0 segments size")
	if zero_ok:
		_ok("aggro_roll_ratio aggro 0 = milieu du segment")

	## EnemyProfiles portrait_path
	var hibou: Combatant = EnemyProfilesScript.make_combatant("hibou")
	var caillou: Combatant = EnemyProfilesScript.make_combatant("caillou")
	var squelette: Combatant = EnemyProfilesScript.make_combatant("squelette")
	if (
		hibou != null
		and caillou != null
		and squelette != null
		and hibou.portrait_path == "res://assets/cards/combat_fee_hibou.png"
		and caillou.portrait_path == "res://assets/cards/combat_caillou.png"
		and squelette.portrait_path == "res://assets/portraits/squelette.png"
	):
		_ok("EnemyProfiles portrait_path Hibou/Caillou/Squelette")
	else:
		_fail("EnemyProfiles portrait_path")


func _check_from_hero() -> void:
	if _gs == null:
		_fail("from_hero : GameState indisponible")
		return
	_gs.call("start_new_campaign")
	var group: Variant = _gs.get("player_groups")[0]
	var hero: Variant = group.heroes[0]
	var hp_before: int = int(hero.hp)
	var max_before: int = int(hero.max_hp)
	var stats_before: Dictionary = (hero.stats as Dictionary).duplicate()
	var c: Combatant = CombatantScript.from_hero(hero, CombatantScript.TEAM_ALLY)
	var init_ok: bool = _approx(c.initiative, float(stats_before.get("initiative", 0.0)))
	var aggro_ok: bool = _approx(c.aggro, float(stats_before.get("aggro", 0.0)))
	var combat_stats_ok: bool = (
		_approx(c.force, float(stats_before.get("force", 0.0)))
		and _approx(c.magie, float(stats_before.get("magie", 0.0)))
		and _approx(c.dexterite, float(stats_before.get("dexterite", 0.0)))
		and _approx(c.armure, float(stats_before.get("armure", 0.0)))
		and _approx(c.bouclier, float(stats_before.get("bouclier", 0.0)))
		and _approx(c.agilite(), c.dexterite)
		and _approx(c.energie(), c.magie)
	)
	var hero_unchanged: bool = (
		int(hero.hp) == hp_before
		and int(hero.max_hp) == max_before
		and str(hero.id) == c.id
	)
	var portrait_ok: bool = c.portrait_path == str(hero.portrait_path)
	if (
		c.id == str(hero.id)
		and c.classe == CombatantScript.normalize_class(str(hero.classe))
		and c.hp == hp_before
		and c.max_hp == max_before
		and init_ok
		and aggro_ok
		and combat_stats_ok
		and portrait_ok
		and c.source == hero
		and hero_unchanged
	):
		_ok("from_hero reprend id/classe/hp/force/magie/dex/armure/bouclier/portrait ; hero inchangé")
	else:
		_fail(
			"from_hero (id=%s classe=%s force=%s magie=%s dex=%s portrait=%s)"
			% [c.id, c.classe, c.force, c.magie, c.dexterite, c.portrait_path]
		)


func _check_ombre_du_ciel_integration() -> void:
	if _gs == null:
		_fail("intégration Ombre : GameState indisponible")
		return
	_gs.set("save_path", TEST_SAVE)
	_gs.call("restart_campaign")

	## Choisir Fée via carte gardien (priere_collective n'est pas le gardien — select guardian).
	## restart → CHURCH ; carte Fée = gardien "fee" via choose_guardian / carte +.
	## Utilise le même chemin que test_gardiens : jouer la carte gardienne Fée.
	var church_hand: Array = []
	## Accès via LocationDecks serait lourd ; on force guardian + grant.
	_gs.set("guardian_id", "fee")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	var combat_card: Variant = null
	for c in _gs.call("get_granted_action_cards") as Array:
		if c != null and str(c.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			combat_card = c
			break
	if combat_card == null:
		_fail("intégration Ombre : carte Fée absente")
		return

	var group: Variant = _gs.call("get_active_group")
	var hero_hps: Array = []
	for h in group.heroes:
		hero_hps.append(int(h.hp))

	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	_gs.set("combat_rng", rng)
	_gs.call("select_pending_group_action", combat_card)
	## RM-140 : un seul resolve_turn lance le combat immédiatement.
	var r1: Dictionary = _gs.call("resolve_turn") as Dictionary
	var sched: Dictionary = _gs.get("scheduled_combat") as Dictionary
	var steps: Array = _gs.get("last_turn_resolution_steps") as Array
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var cr: Dictionary = r1.get("combat_result", {}) as Dictionary
	if not sched.is_empty():
		_fail("intégration Ombre : scheduled_combat doit être vide (sched=%s)" % sched)
		return
	if cr.is_empty() or last.is_empty():
		_fail("intégration Ombre : combat_result attendu au même tour (r1=%s)" % r1)
		return
	var ally_ids: Array = []
	var enemy_ids: Array = []
	for snap in last.get("combatants", []) as Array:
		var sd: Dictionary = snap as Dictionary
		if str(sd.get("team")) == "ally":
			ally_ids.append(str(sd.get("id")))
		elif str(sd.get("team")) == "enemy":
			enemy_ids.append(str(sd.get("id")))
	## Combat du groupe ; au départ le groupe = le prêtre vampire seul.
	var allies_solo_ok: bool = (
		ally_ids.size() == 1
		and str(ally_ids[0]) == "player_group"
		and not ("prince" in ally_ids)
		and not ("doublure" in ally_ids)
	)
	var fee_ok: bool = (
		steps.size() >= 3
		and str(steps[0]) == "food"
		and str(steps[1]) == "action"
		and str(steps[2]) == "combat"
		and str(last.get("card_id")) == GuardianCards.COMBAT_CARD_ID_FEE
		and str(last.get("group_id")) == str(group.id)
		and int(last.get("rounds_played", 0)) >= 1
		and allies_solo_ok
		and "enemy_hibou" in enemy_ids
		and "enemy_caillou" in enemy_ids
		and cr.hash() == last.hash()
	)
	## Tour suivant : pas de relance.
	var r_next: Dictionary = _gs.call("resolve_turn") as Dictionary
	var no_relaunch: bool = (
		(r_next.get("combat_result") is Dictionary)
		and (r_next["combat_result"] as Dictionary).is_empty()
	)
	## PV : seul le combattant solo reçoit le snapshot ; les autres gardent leurs PV.
	var snap_hp_by_id: Dictionary = {}
	for snap_v in last.get("combatants", []) as Array:
		var sd: Dictionary = snap_v as Dictionary
		if str(sd.get("team")) == "ally":
			snap_hp_by_id[str(sd.get("id"))] = int(sd.get("hp", 0))
	var hp_ok := true
	var any_hurt := false
	for i in range(group.heroes.size()):
		var hid: String = str(group.heroes[i].id)
		var want: int = int(snap_hp_by_id.get(hid, int(hero_hps[i])))
		if int(group.heroes[i].hp) != want:
			hp_ok = false
		if snap_hp_by_id.has(hid) and int(group.heroes[i].hp) < int(group.heroes[i].max_hp):
			any_hurt = true
	if not any_hurt:
		hp_ok = false

	## Même seed → même journal
	_gs.call("restart_campaign")
	_gs.set("guardian_id", "fee")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	var combat2: Variant = null
	for c2 in _gs.call("get_granted_action_cards") as Array:
		if c2 != null and str(c2.id) == GuardianCards.COMBAT_CARD_ID_FEE:
			combat2 = c2
			break
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 12345
	_gs.set("combat_rng", rng_b)
	_gs.call("select_pending_group_action", combat2)
	_gs.call("resolve_turn")
	var last_b: Dictionary = _gs.get("last_combat_result") as Dictionary
	var same_journal: bool = str(last.get("rounds")) == str(last_b.get("rounds"))

	## Chouette → moteur avec Caillou + Fée (pas Hibou).
	_gs.call("restart_campaign")
	_gs.set("guardian_id", "chouette")
	_gs.call("_ensure_guardian_item")
	_gs.call("_maybe_grant_guardian_combat_card")
	var chouette: Variant = null
	for c3 in _gs.call("get_granted_action_cards") as Array:
		if c3 != null and str(c3.id) == GuardianCards.COMBAT_CARD_ID_CHOUETTE:
			chouette = c3
			break
	var rng_ch := RandomNumberGenerator.new()
	rng_ch.seed = 4242
	_gs.set("combat_rng", rng_ch)
	_gs.call("select_pending_group_action", chouette)
	var r_ch: Dictionary = _gs.call("resolve_turn") as Dictionary
	var last_ch: Dictionary = _gs.get("last_combat_result") as Dictionary
	var cr_ch: Dictionary = r_ch.get("combat_result", {}) as Dictionary
	var ch_ally_ids: Array = []
	var ch_enemy_ids: Array = []
	for snap_ch in last_ch.get("combatants", []) as Array:
		var sd_ch: Dictionary = snap_ch as Dictionary
		if str(sd_ch.get("team")) == "ally":
			ch_ally_ids.append(str(sd_ch.get("id")))
		elif str(sd_ch.get("team")) == "enemy":
			ch_enemy_ids.append(str(sd_ch.get("id")))
	var ch_ok: bool = (
		not cr_ch.is_empty()
		and not last_ch.is_empty()
		and (_gs.get("scheduled_combat") as Dictionary).is_empty()
		and str(last_ch.get("card_id")) == GuardianCards.COMBAT_CARD_ID_CHOUETTE
		and int(last_ch.get("rounds_played", 0)) >= 1
		and ch_ally_ids.size() == 1
		and str(ch_ally_ids[0]) == "player_group"
		and ch_enemy_ids.size() == 2
		and "enemy_caillou" in ch_enemy_ids
		and "enemy_fee" in ch_enemy_ids
		and not ("enemy_hibou" in ch_enemy_ids)
		and cr_ch.hash() == last_ch.hash()
	)

	if fee_ok and hp_ok and same_journal and ch_ok and no_relaunch:
		_ok("intégration Ombre du ciel + combat Chouette (Caillou+Fée)")
	else:
		_fail(
			"intégration Ombre (fee=%s hp=%s journal=%s ch=%s relaunch=%s last_rounds=%s)"
			% [fee_ok, hp_ok, same_journal, ch_ok, no_relaunch, last.get("rounds_played")]
		)


func _check_fee_enemy_profile() -> void:
	var fee: Combatant = EnemyProfilesScript.make_combatant("fee", "enemy_fee")
	var p: Dictionary = EnemyProfilesScript.profile("fee")
	var primary_sum: float = 0.0
	for key in ["vitalite", "force", "dexterite", "intelligence", "magie", "charisme"]:
		primary_sum += float(p.get(key, 0.0))
	var fee_ok: bool = (
		fee != null
		and fee.display_name == "Fairy"
		and fee.classe == "magicien"
		and fee.max_hp == 30
		and fee.hp == 30
		and _approx(fee.initiative, 61.0)
		and _approx(fee.force, 5.0)
		and _approx(fee.magie, 10.0)
		and _approx(fee.aggro, 126.0)
		and _approx(fee.armure, 0.0)
		and _approx(fee.bouclier, 0.0)
		and fee.portrait_path == "res://assets/cards/combat_fee.png"
		and _approx(primary_sum, 126.0)
		and _approx(float(p.get("armure", -1.0)), 0.0)
		and _approx(float(p.get("bouclier", -1.0)), 0.0)
	)
	var fee_pair: Array = EnemyProfilesScript.enemies_for_combat_card(
		GuardianCards.COMBAT_CARD_ID_FEE
	)
	var cai_pair: Array = EnemyProfilesScript.enemies_for_combat_card(
		GuardianCards.COMBAT_CARD_ID_CAILLOU
	)
	var chou_pair: Array = EnemyProfilesScript.enemies_for_combat_card(
		GuardianCards.COMBAT_CARD_ID_CHOUETTE
	)
	var unknown: Array = EnemyProfilesScript.enemies_for_combat_card("carte_inconnue")
	var pairs_ok: bool = (
		fee_pair.size() == 2
		and str((fee_pair[0] as Combatant).id) == "enemy_hibou"
		and str((fee_pair[1] as Combatant).id) == "enemy_caillou"
		and cai_pair.size() == 2
		and str((cai_pair[0] as Combatant).id) == "enemy_hibou"
		and str((cai_pair[1] as Combatant).id) == "enemy_fee"
		and chou_pair.size() == 2
		and str((chou_pair[0] as Combatant).id) == "enemy_caillou"
		and str((chou_pair[1] as Combatant).id) == "enemy_fee"
		and unknown.is_empty()
	)
	## Profils hibou / caillou (valeurs Anthony).
	var hibou: Combatant = EnemyProfilesScript.make_combatant("hibou")
	var caillou: Combatant = EnemyProfilesScript.make_combatant("caillou")
	var legacy_ok: bool = (
		hibou != null
		and caillou != null
		and hibou.max_hp == 60
		and _approx(hibou.initiative, 60.0)
		and caillou.max_hp == 90
		and _approx(caillou.initiative, 30.0)
		and hibou.portrait_path == "res://assets/cards/combat_fee_hibou.png"
		and caillou.portrait_path == "res://assets/cards/combat_caillou.png"
	)
	if fee_ok and pairs_ok and legacy_ok:
		_ok("profil Fée + enemies_for_combat_card (3 cartes)")
	else:
		_fail(
			"profil Fée (fee=%s pairs=%s legacy=%s sum=%s init=%s)"
			% [
				fee_ok,
				pairs_ok,
				legacy_ok,
				primary_sum,
				fee.initiative if fee else -1,
			]
		)


func _check_disarmed_effect_caillou() -> void:
	## Profils : Caillou désarmé ; Hibou / Fée non.
	var caillou: Combatant = EnemyProfilesScript.make_combatant("caillou", "enemy_caillou")
	var hibou: Combatant = EnemyProfilesScript.make_combatant("hibou", "enemy_hibou")
	var fee: Combatant = EnemyProfilesScript.make_combatant("fee", "enemy_fee")
	var profiles_ok: bool = (
		caillou != null
		and hibou != null
		and fee != null
		and caillou.has_effect(CombatantScript.EFFECT_DISARMED)
		and not caillou.can_attack()
		and not hibou.has_effect(CombatantScript.EFFECT_DISARMED)
		and hibou.can_attack()
		and not fee.has_effect(CombatantScript.EFFECT_DISARMED)
		and fee.can_attack()
		and _approx(caillou.aggro, 450.0)
	)
	if profiles_ok:
		_ok("Caillou desarme permanent ; Hibou/Fée attaquent ; aggro tank ×5")
	else:
		_fail(
			"profils desarme (cai=%s hibou=%s fee=%s aggro=%s)"
			% [
				caillou.has_effect(CombatantScript.EFFECT_DISARMED) if caillou else false,
				hibou.can_attack() if hibou else false,
				fee.can_attack() if fee else false,
				caillou.aggro if caillou else -1,
			]
		)

	## Mécanisme effets : add / has / remove, pas de doublon.
	var unit: Combatant = _c("u", CombatantScript.TEAM_ALLY, "mdps", 100, 100)
	unit.add_effect(CombatantScript.EFFECT_DISARMED)
	unit.add_effect(CombatantScript.EFFECT_DISARMED)
	var dup_ok: bool = (
		unit.has_effect(CombatantScript.EFFECT_DISARMED)
		and unit.effects.size() == 1
		and not unit.can_attack()
	)
	unit.remove_effect(CombatantScript.EFFECT_DISARMED)
	var rem_ok: bool = (
		not unit.has_effect(CombatantScript.EFFECT_DISARMED)
		and unit.effects.is_empty()
		and unit.can_attack()
	)
	## Désarmé sous seuil de fuite → peut toujours fuir (priorité sur disarmed_skip).
	var flee_actor: Combatant = _c("flee_d", CombatantScript.TEAM_ENEMY, "tank", 10, 100, 5, 50)
	flee_actor.add_effect(CombatantScript.EFFECT_DISARMED)
	var can_flee_before: bool = flee_actor.can_flee() and not flee_actor.can_attack()
	var ally_f: Combatant = _c("ally_f", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	var flee_result: Dictionary = CombatEngineScript.run_combat(
		[ally_f, flee_actor],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return 0, "max_rounds": 1}
	)
	var flee_kinds: Array = []
	for act_f in (flee_result["rounds"] as Array)[0]["actions"] as Array:
		var adf: Dictionary = act_f as Dictionary
		if str(adf["actor"]) == "flee_d":
			flee_kinds.append(str(adf["kind"]))
	var flee_ok: bool = (
		can_flee_before
		and "flee" in flee_kinds
		and not ("disarmed_skip" in flee_kinds)
		and not ("strike" in flee_kinds)
		and flee_actor.fled
	)
	if dup_ok and rem_ok and flee_ok:
		_ok("effets add/has/remove sans doublon ; désarmé peut fuir")
	else:
		_fail("mécanisme effets (dup=%s rem=%s flee=%s kinds=%s)" % [dup_ok, rem_ok, flee_ok, flee_kinds])

	## Combats multi-seeds : Caillou ne strike jamais ; disarmed_skip ; reste ciblé.
	var no_caillou_strike := true
	var saw_disarmed_skip := false
	var saw_ally_target_caillou := false
	for seed_v in [11, 42, 99, 12345, 777]:
		var priest: Combatant = _c("priest", CombatantScript.TEAM_ALLY, "support", 80, 80, 25, 40)
		var mdps: Combatant = _c("mdps", CombatantScript.TEAM_ALLY, "mdps", 90, 90, 22, 60)
		var e_cai: Combatant = EnemyProfilesScript.make_combatant("caillou", "enemy_caillou")
		var e_hib: Combatant = EnemyProfilesScript.make_combatant("hibou", "enemy_hibou")
		var rng := RandomNumberGenerator.new()
		rng.seed = int(seed_v)
		var result: Dictionary = CombatEngineScript.run_combat(
			[priest, mdps, e_cai, e_hib],
			rng,
			{"max_rounds": 6}
		)
		for round_entry in result["rounds"] as Array:
			for act in (round_entry as Dictionary)["actions"] as Array:
				var ad: Dictionary = act as Dictionary
				var kind: String = str(ad["kind"])
				var actor: String = str(ad["actor"])
				var target: String = str(ad["target"])
				if actor == "enemy_caillou" and kind == "strike":
					no_caillou_strike = false
				if actor == "enemy_caillou" and kind == "disarmed_skip":
					saw_disarmed_skip = true
				if kind == "strike" and actor != "enemy_caillou" and actor != "enemy_hibou" and target == "enemy_caillou":
					saw_ally_target_caillou = true
	var combat_ok: bool = no_caillou_strike and saw_disarmed_skip and saw_ally_target_caillou
	if combat_ok:
		_ok("Caillou : disarmed_skip, jamais strike, toujours ciblable (aggro tank)")
	else:
		_fail(
			"combat desarme (no_strike=%s skip=%s cible=%s)"
			% [no_caillou_strike, saw_disarmed_skip, saw_ally_target_caillou]
		)


func _check_static_effect() -> void:
	## Profils : Caillou desarme + statique ; Squelette statique ; Hibou / Fée sans statique.
	var caillou: Combatant = EnemyProfilesScript.make_combatant("caillou", "enemy_caillou")
	var hibou: Combatant = EnemyProfilesScript.make_combatant("hibou", "enemy_hibou")
	var fee: Combatant = EnemyProfilesScript.make_combatant("fee", "enemy_fee")
	var squelette: Combatant = EnemyProfilesScript.make_combatant("squelette", "enemy_squelette")
	var profiles_ok: bool = (
		caillou != null
		and hibou != null
		and fee != null
		and squelette != null
		and caillou.has_effect(CombatantScript.EFFECT_DISARMED)
		and caillou.has_effect(CombatantScript.EFFECT_STATIC)
		and squelette.has_effect(CombatantScript.EFFECT_STATIC)
		and not squelette.has_effect(CombatantScript.EFFECT_DISARMED)
		and not hibou.has_effect(CombatantScript.EFFECT_STATIC)
		and not fee.has_effect(CombatantScript.EFFECT_STATIC)
	)
	if profiles_ok:
		_ok("Caillou desarme+statique ; Squelette statique ; Hibou/Fée sans statique")
	else:
		_fail(
			"profils statique (cai_d=%s cai_s=%s sq=%s hibou=%s fee=%s)"
			% [
				caillou.has_effect(CombatantScript.EFFECT_DISARMED) if caillou else false,
				caillou.has_effect(CombatantScript.EFFECT_STATIC) if caillou else false,
				squelette.has_effect(CombatantScript.EFFECT_STATIC) if squelette else false,
				hibou.has_effect(CombatantScript.EFFECT_STATIC) if hibou else false,
				fee.has_effect(CombatantScript.EFFECT_STATIC) if fee else false,
			]
		)

	## Squelette mdps sous seuil 30 % : statique → can_flee faux.
	if squelette != null:
		squelette.hp = 1
	var sq_flee_ok: bool = (
		squelette != null
		and squelette.is_below_flee_threshold()
		and not squelette.can_flee()
	)
	if sq_flee_ok:
		_ok("Squelette statique : can_flee false sous le seuil")
	else:
		_fail(
			"Squelette statique can_flee (hp=%s below=%s can_flee=%s)"
			% [
				squelette.hp if squelette else -1,
				squelette.is_below_flee_threshold() if squelette else false,
				squelette.can_flee() if squelette else true,
			]
		)

	## Tank sous seuil 20 % : sans effet fuit ; avec statique ne fuit pas (can_flee + tour).
	var tank_flee: Combatant = _c("tank_flee", CombatantScript.TEAM_ENEMY, "tank", 10, 100, 5, 50)
	var tank_static: Combatant = _c("tank_static", CombatantScript.TEAM_ENEMY, "tank", 10, 100, 5, 50)
	tank_static.add_effect(CombatantScript.EFFECT_STATIC)
	var can_flee_ok: bool = tank_flee.can_flee() and not tank_static.can_flee()
	var ally_turn: Combatant = _c("ally_turn", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	CombatEngineScript.run_combat(
		[ally_turn, tank_flee],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return 0, "max_rounds": 1}
	)
	var ally_turn2: Combatant = _c("ally_turn2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 20, 50)
	CombatEngineScript.run_combat(
		[ally_turn2, tank_static],
		RandomNumberGenerator.new(),
		{"damage_fn": func(_a, _t, _r): return 0, "max_rounds": 1}
	)
	var turn_flee_ok: bool = tank_flee.fled and not tank_static.fled
	if can_flee_ok and turn_flee_ok:
		_ok("statique bloque can_flee et fuite en début de tour")
	else:
		_fail(
			"statique tour (can_flee=%s flee=%s static_fled=%s)"
			% [can_flee_ok, tank_flee.fled, tank_static.fled]
		)

	## Fuite immédiate après coup : sans effet fuit ; avec statique reste.
	var ally_hit: Combatant = _c("ally_hit", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var enemy_hit: Combatant = _c("enemy_hit", CombatantScript.TEAM_ENEMY, "tank", 25, 100, 10, 10000)
	var result_hit: Dictionary = CombatEngineScript.run_combat(
		[ally_hit, enemy_hit],
		RandomNumberGenerator.new(),
		{
			"damage_fn": func(attacker, target, _r):
				if str(attacker.id) == "ally_hit" and str(target.id) == "enemy_hit":
					return 10
				return 0,
			"max_rounds": 1,
		}
	)
	var ally_hit2: Combatant = _c("ally_hit2", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 30, 50)
	var enemy_static: Combatant = _c("enemy_static", CombatantScript.TEAM_ENEMY, "tank", 25, 100, 10, 10000)
	enemy_static.add_effect(CombatantScript.EFFECT_STATIC)
	var result_static: Dictionary = CombatEngineScript.run_combat(
		[ally_hit2, enemy_static],
		RandomNumberGenerator.new(),
		{
			"damage_fn": func(attacker, target, _r):
				if str(attacker.id) == "ally_hit2" and str(target.id) == "enemy_static":
					return 10
				return 0,
			"max_rounds": 1,
		}
	)
	var immediate_ok: bool = (
		enemy_hit.fled
		and "enemy_hit" in (result_hit["fled"] as Array)
		and not enemy_static.fled
		and "enemy_static" not in (result_static["fled"] as Array)
		and enemy_static.hp == 15
	)
	if immediate_ok:
		_ok("statique bloque fuite immédiate après dégâts")
	else:
		_fail(
			"statique après coup (hit_fled=%s static_fled=%s hp=%s)"
			% [enemy_hit.fled, enemy_static.fled, enemy_static.hp]
		)

	## Unité statique (sans desarme) : ciblable et peut attaquer.
	var ally_tgt: Combatant = _c("ally_tgt", CombatantScript.TEAM_ALLY, "mdps", 100, 100, 5, 50)
	var static_atk: Combatant = _c("static_atk", CombatantScript.TEAM_ENEMY, "tank", 100, 100, 30, 10000)
	static_atk.add_effect(CombatantScript.EFFECT_STATIC)
	var result_atk: Dictionary = CombatEngineScript.run_combat(
		[ally_tgt, static_atk],
		RandomNumberGenerator.new(),
		{
			"damage_fn": func(attacker, _t, _r):
				if str(attacker.id) == "static_atk":
					return 5
				return 0,
			"max_rounds": 1,
		}
	)
	var saw_strike := false
	var saw_ally_hit := false
	for act in ((result_atk["rounds"] as Array)[0] as Dictionary)["actions"] as Array:
		var ad: Dictionary = act as Dictionary
		if str(ad["kind"]) == "strike" and str(ad["actor"]) == "static_atk":
			saw_strike = true
			if str(ad["target"]) == "ally_tgt":
				saw_ally_hit = true
	var targeted := false
	for c in CombatEngineScript.target_candidates(ally_tgt, [ally_tgt, static_atk]):
		if c == static_atk:
			targeted = true
			break
	var attack_ok: bool = (
		static_atk.can_attack()
		and not static_atk.can_flee()
		and targeted
		and saw_strike
		and saw_ally_hit
		and ally_tgt.hp == 95
	)
	if attack_ok:
		_ok("statique : ciblable et peut attaquer (sans desarme)")
	else:
		_fail(
			"statique attaque (can_atk=%s targeted=%s strike=%s hp=%s)"
			% [static_atk.can_attack(), targeted, saw_strike, ally_tgt.hp]
		)
