extends SceneTree

## Tests unitaires HeroStats + héros de départ (logique web).

const HeroStats := preload("res://scripts/stats/hero_stats.gd")
const GS_SCRIPT: GDScript = preload("res://scripts/autoload/game_state.gd")
const TEST_SAVE := "user://test_stats_hero_save.json"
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

	_check_class_bases()
	_check_growth()
	_check_start_heroes()
	_check_hp_max_from_vitalite()
	_check_race_plats()
	_check_starting_relations()
	_check_relation_clamp()
	_check_rm130_derived_from_effective()

	_finish()


func _finish() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(TEST_SAVE)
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


func _check_class_bases() -> void:
	var expect: Dictionary = {
		"tank": [40, 20, 20, 20, 0, 30],
		"mdps": [30, 30, 30, 20, 0, 10],
		"rdps": [10, 40, 40, 20, 0, 10],
		"assassin": [10, 20, 40, 20, 10, 10],
		"magicien": [10, 10, 10, 30, 50, 10],
		"support": [10, 10, 10, 40, 10, 50],
	}
	var keys: Array[String] = [
		"vitalite", "force", "dexterite", "intelligence", "magie", "charisme"
	]
	var all_ok := true
	for classe in expect.keys():
		var base: Dictionary = HeroStats.CLASS_BASE_STATS[classe] as Dictionary
		var vals: Array = expect[classe] as Array
		for i in range(keys.size()):
			if int(base[keys[i]]) != int(vals[i]):
				all_ok = false
				_fail(
					"CLASS_BASE_STATS.%s.%s = %s (got %s)"
					% [classe, keys[i], vals[i], base[keys[i]]]
				)
	if all_ok:
		_ok("bases des 6 classes")


func _check_growth() -> void:
	## mdps vert niveau 2 étoiles 1 : force = 30 × 1.08 × 1.2
	var result: Dictionary = HeroStats.compute("mdps", "humain", 2, "vert", 1)
	var effective: Dictionary = result["effective"] as Dictionary
	var want: float = 30.0 * 1.08 * 1.2
	if _approx(float(effective["force"]), want):
		_ok("croissance mdps vert niv2 ★1 force = 30×1.08×1.2")
	else:
		_fail(
			"croissance mdps vert niv2 ★1 force (got %s want %s)"
			% [effective["force"], want]
		)
	var base: Dictionary = result["base"] as Dictionary
	if int(base["force"]) == 30:
		_ok("base force mdps humain = 30")
	else:
		_fail("base force mdps humain = 30 (got %s)" % base["force"])


func _check_start_heroes() -> void:
	_gs.call("start_new_campaign")
	## Proposition 2 : nourriture = −ceil((V+A+B)/10) ; cargo = floor((V+A+B)×1,2).
	## Groupe départ = prêtre seul ; Prince / Doublure via fabriques (pas encore recrutés).
	var group: Variant = _gs.get("player_groups")[0]
	if group.heroes.size() == 1 and str(group.heroes[0].id) == "player_group":
		_ok("groupe départ = 1 héros player_group")
	else:
		_fail("groupe départ = 1 héros player_group (size=%d)" % group.heroes.size())
	var cases: Array[Dictionary] = [
		{"id": "player_group", "classe": "mdps", "init": 60, "nourriture": -3, "cargo": 36, "aggro": 240},
		{"id": "prince", "classe": "tank", "init": 60, "nourriture": -4, "cargo": 48, "aggro": 650},
		{"id": "doublure", "classe": "assassin", "init": 50, "nourriture": -1, "cargo": 12, "aggro": 55},
	]
	for case in cases:
		var hero: Variant = null
		if str(case["id"]) == "player_group":
			for h in group.heroes:
				if h.id == "player_group":
					hero = h
					break
		elif str(case["id"]) == "prince":
			hero = _gs.call("make_prince_hero")
		elif str(case["id"]) == "doublure":
			hero = _gs.call("make_doublure_hero")
		if hero == null:
			_fail("héros %s présent" % case["id"])
			continue
		if hero.classe != str(case["classe"]):
			_fail("%s classe %s (got %s)" % [case["id"], case["classe"], hero.classe])
		else:
			_ok("%s classe %s" % [case["id"], case["classe"]])
		var vit: float = float(hero.stats.get("vitalite", 0))
		var arm: float = float(hero.stats.get("armure", 0))
		var bou: float = float(hero.stats.get("bouclier", 0))
		var want_food: int = -HeroStats.food_consumption_per_hour(vit, arm, bou)
		var want_cargo: int = HeroStats.cargo_base_from_stats(vit, arm, bou)
		if (
			int(hero.stats.get("initiative", -1)) == int(case["init"])
			and int(hero.stats.get("nourriture", 999)) == int(case["nourriture"])
			and int(hero.stats.get("nourriture", 999)) == want_food
			and int(hero.stats.get("cargo", -1)) == int(case["cargo"])
			and int(hero.stats.get("cargo", -1)) == want_cargo
			and int(round(float(hero.stats.get("aggro", -1)))) == int(case["aggro"])
			and int(hero.stats.get("armure", -1)) == 0
			and int(hero.stats.get("bouclier", -1)) == 0
		):
			_ok(
				"%s init=%s nourriture=%s cargo=%s aggro=%s armure/bouclier 0"
				% [case["id"], case["init"], case["nourriture"], case["cargo"], case["aggro"]]
			)
		else:
			_fail(
				"%s secondaries (init=%s nourriture=%s cargo=%s aggro=%s arm=%s bou=%s)"
				% [
					case["id"],
					hero.stats.get("initiative", "?"),
					hero.stats.get("nourriture", "?"),
					hero.stats.get("cargo", "?"),
					hero.stats.get("aggro", "?"),
					hero.stats.get("armure", "?"),
					hero.stats.get("bouclier", "?"),
				]
			)
		if hero.croyance == 0 and hero.race == "humain" and hero.niveau == 1 and hero.etoiles == 0:
			_ok("%s croyance 0 / race humain / niv1 ★0" % case["id"])
		else:
			_fail(
				"%s départ (croyance=%s race=%s niv=%s ★=%s)"
				% [case["id"], hero.croyance, hero.race, hero.niveau, hero.etoiles]
			)
		if str(hero.personnalite) == "pacifiste":
			_ok("%s personnalite pacifiste" % case["id"])
		else:
			_fail("%s personnalite pacifiste (got %s)" % [case["id"], hero.personnalite])

	## Cargo / nourriture dérivés de V+A+B par classe (humain niv1 A=B=0).
	## Classe inconnue → fallback stats mdps (V=30).
	var cargo_cases: Array[Dictionary] = [
		{"classe": "tank", "vitalite": 40, "nourriture": -4, "cargo": 48},
		{"classe": "support", "vitalite": 10, "nourriture": -1, "cargo": 12},
		{"classe": "mdps", "vitalite": 30, "nourriture": -3, "cargo": 36},
		{"classe": "rdps", "vitalite": 10, "nourriture": -1, "cargo": 12},
		{"classe": "assassin", "vitalite": 10, "nourriture": -1, "cargo": 12},
		{"classe": "magicien", "vitalite": 10, "nourriture": -1, "cargo": 12},
		{"classe": "inconnue", "vitalite": 30, "nourriture": -3, "cargo": 36},
	]
	var cargo_ok := true
	for case in cargo_cases:
		var result: Dictionary = HeroStats.compute(str(case["classe"]), "humain", 1, "gris", 0)
		var effective: Dictionary = result["effective"] as Dictionary
		var vit_e: float = float(effective.get("vitalite", 0))
		var want_c: int = HeroStats.cargo_base_from_stats(vit_e, 0.0, 0.0)
		var want_n: int = -HeroStats.food_consumption_per_hour(vit_e, 0.0, 0.0)
		if int(effective.get("cargo", -1)) != int(case["cargo"]) or int(effective.get("cargo", -1)) != want_c:
			cargo_ok = false
			_fail(
				"cargo %s = %s (got %s)"
				% [case["classe"], case["cargo"], effective.get("cargo", "?")]
			)
		if (
			int(effective.get("nourriture", 999)) != int(case["nourriture"])
			or int(effective.get("nourriture", 999)) != want_n
		):
			cargo_ok = false
			_fail(
				"nourriture %s = %s (got %s)"
				% [case["classe"], case["nourriture"], effective.get("nourriture", "?")]
			)
	if cargo_ok:
		_ok("nourriture/cargo = ceil((V+A+B)/10) et floor((V+A+B)×1,2)")

	## Arrondi supérieur consommation : 0→0, 10→1, 11→2, 19→2, 20→2, 21→3.
	var food_ceil_cases: Array[Dictionary] = [
		{"sum": 0.0, "want": 0},
		{"sum": 10.0, "want": 1},
		{"sum": 11.0, "want": 2},
		{"sum": 19.0, "want": 2},
		{"sum": 20.0, "want": 2},
		{"sum": 21.0, "want": 3},
		{"sum": 30.0, "want": 3},
		{"sum": 40.0, "want": 4},
	]
	var food_ceil_ok := true
	for case in food_ceil_cases:
		var got: int = HeroStats.food_consumption_per_hour(float(case["sum"]), 0.0, 0.0)
		if got != int(case["want"]):
			food_ceil_ok = false
			_fail("food_consumption_per_hour(%s) = %s (got %s)" % [case["sum"], case["want"], got])
	if food_ceil_ok:
		_ok("food_consumption_per_hour : ceil ÷10 (0/10/11/19/20/21/30/40)")

	## Cas limites ×1,2 (flottant) : 35→42, 10→12.
	if HeroStats.floor_mul_safe(35.0, 1.2) == 42 and HeroStats.floor_mul_safe(10.0, 1.2) == 12:
		_ok("floor_mul_safe : 35×1,2=42 et 10×1,2=12")
	else:
		_fail(
			"floor_mul_safe (35→%s 10→%s)"
			% [HeroStats.floor_mul_safe(35.0, 1.2), HeroStats.floor_mul_safe(10.0, 1.2)]
		)

	## cargo_bonus ajouté au cargo de base (carte Gourde).
	var with_bonus: Dictionary = HeroStats.compute("mdps", "humain", 1, "gris", 0, 10)
	var eff_bonus: Dictionary = with_bonus["effective"] as Dictionary
	if int(eff_bonus.get("cargo", -1)) == 46:
		_ok("compute(..., cargo_bonus=10) → cargo mdps 46")
	else:
		_fail(
			"compute(..., cargo_bonus=10) → cargo mdps 46 (got %s)"
			% eff_bonus.get("cargo", "?")
		)
	var hero_cargo: Variant = GS_SCRIPT.Hero.new("c", "Cargo")
	hero_cargo.classe = "mdps"
	hero_cargo.race = "humain"
	hero_cargo.niveau = 1
	hero_cargo.rarete = "gris"
	hero_cargo.etoiles = 0
	hero_cargo.cargo_bonus = 10
	hero_cargo.recompute_stats()
	if int(hero_cargo.stats.get("cargo", -1)) == 46 and int(hero_cargo.cargo_bonus) == 10:
		_ok("Hero.cargo_bonus reflété dans stats.cargo")
	else:
		_fail(
			"Hero.cargo_bonus reflété dans stats.cargo (cargo=%s bonus=%s)"
			% [hero_cargo.stats.get("cargo", "?"), hero_cargo.cargo_bonus]
		)


func _check_hp_max_from_vitalite() -> void:
	var formula_cases: Array[Dictionary] = [
		{"vit": 40.0, "want": 120},
		{"vit": 30.0, "want": 90},
		{"vit": 10.0, "want": 30},
		{"vit": 12.0, "want": 36},
	]
	var formula_ok := true
	for case in formula_cases:
		var got: int = HeroStats.hp_max_from_vitalite(float(case["vit"]))
		if got != int(case["want"]):
			formula_ok = false
			_fail("hp_max_from_vitalite(%s)=%s (got %s)" % [case["vit"], case["want"], got])
	if formula_ok:
		_ok("hp_max_from_vitalite : 40→120, 30→90, 10→30, 12→36")

	## compute() : hp_max = 3 × vitalité de croissance, indépendant de la Famine.
	var base_mdps: Dictionary = HeroStats.compute("mdps", "humain", 1, "gris", 0)
	var eff_mdps: Dictionary = base_mdps["effective"] as Dictionary
	var grown_vit: float = 30.0
	if int(eff_mdps.get("hp_max", -1)) == HeroStats.hp_max_from_vitalite(grown_vit):
		_ok("compute mdps hp_max = 3 × vitalité croissance (90)")
	else:
		_fail("compute mdps hp_max (got %s)" % eff_mdps.get("hp_max", "?"))

	var famine_mdps: Dictionary = HeroStats.compute("mdps", "humain", 1, "gris", 0, 0, 5)
	var eff_fam: Dictionary = famine_mdps["effective"] as Dictionary
	if int(eff_fam.get("hp_max", -1)) == int(eff_mdps.get("hp_max", -2)):
		_ok("hp_max indépendant de la Famine")
	else:
		_fail(
			"hp_max indépendant de la Famine (base=%s famine=%s)"
			% [eff_mdps.get("hp_max", "?"), eff_fam.get("hp_max", "?")]
		)

	## Plat de race (nain +2 vit) : mdps 32 → 96.
	var nain: Dictionary = HeroStats.compute("mdps", "nain", 1, "gris", 0)
	var eff_nain: Dictionary = nain["effective"] as Dictionary
	if int(eff_nain.get("hp_max", -1)) == 96:
		_ok("compute mdps nain hp_max = 96 (vit croissance 32)")
	else:
		_fail("compute mdps nain hp_max (got %s)" % eff_nain.get("hp_max", "?"))

	## Hero sans classe : défauts 100/100.
	var bare: Variant = GS_SCRIPT.Hero.new("t", "T")
	if bare.max_hp == 100 and bare.hp == 100:
		_ok("Hero sans classe : hp/max_hp 100")
	else:
		_fail("Hero sans classe (got %s/%s)" % [bare.hp, bare.max_hp])

	## Après recompute_stats : mdps 90, tank 120, assassin 30 (hp = max_hp).
	var class_hp: Array[Dictionary] = [
		{"classe": "mdps", "want": 90},
		{"classe": "tank", "want": 120},
		{"classe": "assassin", "want": 30},
	]
	var branch_ok := true
	for case in class_hp:
		var h: Variant = GS_SCRIPT.Hero.new("h_%s" % case["classe"], "H")
		h.classe = str(case["classe"])
		h.race = "humain"
		h.niveau = 1
		h.rarete = "gris"
		h.etoiles = 0
		h.recompute_stats()
		var want: int = int(case["want"])
		if int(h.max_hp) != want or int(h.hp) != want:
			branch_ok = false
			_fail(
				"Hero %s max_hp/hp=%s (got %s/%s)"
				% [case["classe"], want, h.max_hp, h.hp]
			)
	if branch_ok:
		_ok("recompute_stats branche max_hp : mdps 90 / tank 120 / assassin 30")


func _check_race_plats() -> void:
	var nain: Dictionary = HeroStats.compute_base_effective("mdps", "nain")
	if int(nain["vitalite"]) == 32 and int(nain["force"]) == 32:
		_ok("plat nain +2 vit +2 for")
	else:
		_fail("plat nain (vit=%s for=%s)" % [nain["vitalite"], nain["force"]])
	var demon: Dictionary = HeroStats.compute_base_effective("mdps", "démon")
	if int(demon["force"]) == 31 and int(demon["magie"]) == 2:
		_ok("plat démon +1 for +2 mag")
	else:
		_fail("plat démon (for=%s mag=%s)" % [demon["force"], demon["magie"]])
	var elfe: Dictionary = HeroStats.compute_base_effective("mdps", "elfe")
	if int(elfe["dexterite"]) == 32 and int(elfe["intelligence"]) == 21:
		_ok("plat elfe +2 dex +1 int")
	else:
		_fail("plat elfe (dex=%s int=%s)" % [elfe["dexterite"], elfe["intelligence"]])
	var gob: Dictionary = HeroStats.compute_base_effective("mdps", "gobelin")
	if int(gob["force"]) == 31 and int(gob["dexterite"]) == 31:
		_ok("plat gobelin +1 for +1 dex")
	else:
		_fail("plat gobelin (for=%s dex=%s)" % [gob["force"], gob["dexterite"]])
	var hum: Dictionary = HeroStats.compute_base_effective("mdps", "humain")
	if int(hum["vitalite"]) == 30 and int(hum["force"]) == 30:
		_ok("plat humain 0")
	else:
		_fail("plat humain")


func _check_starting_relations() -> void:
	var rels: Array = HeroStats.starting_relations_for_race("humain")
	if rels.size() != 4:
		_fail("relations départ humain size 4 (got %s)" % rels.size())
		return
	var expect_noms: Array[String] = [
		"TEST_Elves", "TEST_Goblins", "TEST_Demons", "TEST_Humans"
	]
	var ok_order := true
	for i in range(4):
		var d: Dictionary = rels[i] as Dictionary
		if str(d.get("nom", "")) != expect_noms[i]:
			ok_order = false
	if ok_order:
		_ok("ordre factions TEST_ ids 1..4")
	else:
		_fail("ordre factions TEST_")
	var vals: Array = []
	for e in rels:
		vals.append((e as Dictionary).get("value", null))
	if vals == [0, 0, 0, 50]:
		_ok("humain → TEST_Humains=50, autres 0")
	else:
		_fail("humain relations (got %s)" % [vals])

	var demon_rels: Array = HeroStats.starting_relations_for_race("démon")
	var demon_map := {}
	for e in demon_rels:
		var d: Dictionary = e as Dictionary
		demon_map[str(d["nom"])] = int(d["value"])
	if (
		int(demon_map.get("TEST_Elves", 0)) == -100
		and int(demon_map.get("TEST_Demons", 0)) == 50
	):
		_ok("démon → Elfes=-100, Démons=50")
	else:
		_fail("démon relations (got %s)" % [demon_map])

	var elfe_rels: Array = HeroStats.starting_relations_for_race("elfe")
	var elfe_hum: int = 0
	var elfe_own: int = 0
	for e in elfe_rels:
		var d: Dictionary = e as Dictionary
		if str(d["nom"]) == "TEST_Elves":
			elfe_own = int(d["value"])
		if str(d["nom"]) == "TEST_Humans":
			elfe_hum = int(d["value"])
	if elfe_own == 50 and elfe_hum == 0:
		_ok("elfe → TEST_Elfes=50")
	else:
		_fail("elfe relations")

	var nain_rels: Array = HeroStats.starting_relations_for_race("nain")
	var nain_all_zero := true
	for e in nain_rels:
		if int((e as Dictionary).get("value", 1)) != 0:
			nain_all_zero = false
	if nain_all_zero:
		_ok("nain → toutes relations 0 (pas de faction propre)")
	else:
		_fail("nain relations toutes 0")


func _check_relation_clamp() -> void:
	if HeroStats.clamp_relation_value(150) == 100:
		_ok("clamp relation 150→100")
	else:
		_fail("clamp relation 150→100 (got %s)" % HeroStats.clamp_relation_value(150))
	if HeroStats.clamp_relation_value(-150) == -100:
		_ok("clamp relation −150→−100")
	else:
		_fail("clamp relation −150→−100 (got %s)" % HeroStats.clamp_relation_value(-150))
	if HeroStats.clamp_relation_value(12.9) == 12:
		_ok("clamp trunc 12.9→12")
	else:
		_fail("clamp trunc 12.9→12 (got %s)" % HeroStats.clamp_relation_value(12.9))


func _check_rm130_derived_from_effective() -> void:
	## RM-130 : initiative/aggro/nourriture/cargo depuis primaires après Famine + gardien.
	var base: Dictionary = HeroStats.compute("mdps", "humain", 1, "gris", 0)
	var eff0: Dictionary = base["effective"] as Dictionary
	var famine2: Dictionary = (
		HeroStats.compute("mdps", "humain", 1, "gris", 0, 0, 2)["effective"] as Dictionary
	)
	var famine10: Dictionary = (
		HeroStats.compute("mdps", "humain", 1, "gris", 0, 0, 10)["effective"] as Dictionary
	)
	var vit2: float = float(famine2["vitalite"])
	var dex2: float = float(famine2["dexterite"])
	var arm: float = float(famine2["armure"])
	var bou: float = float(famine2["bouclier"])
	var sum2: float = 0.0
	for key in HeroStats.PRIMARY_KEYS:
		sum2 += float(famine2[key])
	var want_init2: float = float(floor(vit2 + dex2))
	var want_aggro2: float = sum2 * 2.0
	var want_food2: float = float(
		HeroStats.TEMP_FOOD_PROD_PER_HOUR_BASE
		- HeroStats.food_consumption_per_hour(vit2, arm, bou)
	)
	var want_cargo2: float = float(HeroStats.cargo_base_from_stats(vit2, arm, bou))
	var ok2 := (
		is_equal_approx(float(famine2["initiative"]), want_init2)
		and is_equal_approx(float(famine2["aggro"]), want_aggro2)
		and is_equal_approx(float(famine2["nourriture"]), want_food2)
		and is_equal_approx(float(famine2["cargo"]), want_cargo2)
		and not is_equal_approx(float(famine2["initiative"]), float(eff0["initiative"]))
	)
	if ok2:
		_ok("RM-130 Famine ×2 : dérivées mdps sur effectives")
	else:
		_fail("RM-130 Famine ×2 : dérivées mdps sur effectives")

	var vit10: float = float(famine10["vitalite"])
	var dex10: float = float(famine10["dexterite"])
	var sum10: float = 0.0
	for key in HeroStats.PRIMARY_KEYS:
		sum10 += float(famine10[key])
	var ok10 := (
		is_equal_approx(float(famine10["initiative"]), float(floor(vit10 + dex10)))
		and is_equal_approx(float(famine10["aggro"]), sum10 * 2.0)
		and is_equal_approx(float(famine10["vitalite"]), float(eff0["vitalite"]) * 0.5)
	)
	if ok10:
		_ok("RM-130 Famine ×10 : dérivées mdps sur effectives")
	else:
		_fail("RM-130 Famine ×10 : dérivées mdps sur effectives")

	## Gardiens : Chouette/Fée/Caillou touchent Charisme/Int/Magie → aggro ; Chouette aussi nourriture −1.
	var chouette: Dictionary = (
		HeroStats.compute(
			"mdps", "humain", 1, "gris", 0, 0, 0, {"charisme": 10}, -1
		)["effective"] as Dictionary
	)
	var fee: Dictionary = (
		HeroStats.compute(
			"mdps", "humain", 1, "gris", 0, 0, 0, {"intelligence": 10, "magie": 5}
		)["effective"] as Dictionary
	)
	var caillou: Dictionary = (
		HeroStats.compute(
			"mdps", "humain", 1, "gris", 0, 0, 0, {"intelligence": -1}
		)["effective"] as Dictionary
	)
	var base_aggro: float = float(eff0["aggro"])
	var guard_ok := (
		is_equal_approx(float(chouette["aggro"]), base_aggro + 20.0)
		and is_equal_approx(float(fee["aggro"]), base_aggro + 30.0)
		and is_equal_approx(float(caillou["aggro"]), base_aggro - 2.0)
		and is_equal_approx(float(chouette["initiative"]), float(eff0["initiative"]))
		and is_equal_approx(float(chouette["nourriture"]), float(eff0["nourriture"]) - 1.0)
		and is_equal_approx(float(chouette["cargo"]), float(eff0["cargo"]))
	)
	if guard_ok:
		_ok("RM-130 gardiens Chouette/Fée/Caillou : aggro suit bonus plats")
	else:
		_fail(
			"RM-130 gardiens (aggro %s/%s/%s vs base %s food %s)"
			% [
				chouette["aggro"],
				fee["aggro"],
				caillou["aggro"],
				base_aggro,
				chouette["nourriture"],
			]
		)

	## Famine + gardien : bonus plat après Famine, dérivées après les deux.
	var mixed: Dictionary = (
		HeroStats.compute(
			"mdps", "humain", 1, "gris", 0, 0, 2, {"charisme": 10}, -1
		)["effective"] as Dictionary
	)
	var sum_m: float = 0.0
	for key in HeroStats.PRIMARY_KEYS:
		sum_m += float(mixed[key])
	var want_food_mixed: float = (
		float(HeroStats.TEMP_FOOD_PROD_PER_HOUR_BASE)
		- float(
			HeroStats.food_consumption_per_hour(
				float(mixed["vitalite"]), float(mixed["armure"]), float(mixed["bouclier"])
			)
		)
		- 1.0
	)
	var mixed_ok := (
		is_equal_approx(float(mixed["charisme"]), float(famine2["charisme"]) + 10.0)
		and is_equal_approx(float(mixed["aggro"]), sum_m * 2.0)
		and is_equal_approx(float(mixed["nourriture"]), want_food_mixed)
	)
	if mixed_ok:
		_ok("RM-130 Famine ×2 + Chouette : ordre Famine puis gardien puis dérivées")
	else:
		_fail("RM-130 Famine ×2 + Chouette : ordre Famine puis gardien puis dérivées")
